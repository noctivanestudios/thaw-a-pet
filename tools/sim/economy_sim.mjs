// Economy simulation report for Thaw a Pet! (ECO-02, spec rev 39; retuned for rev 51; ECO-03: the rev 55 /
// 60 pet meta, gates G1-G6 of GAME_SPEC §6, crowds; OVH-03, rev 106 / 109: the power modes, overheats at
// the rates trace_sim measures and the tool rows). The play model lives in
// tools/sim/economy_model.mjs (unit tests: node --test tools/sim/); this file runs it and prints the
// report. Numbers come from src/shared/Config/EconomyData.json and the Luau config it cites; the
// overheat rates from tools/sim/out/overheat_rates.json (`lune run tools/sim/trace_sim.luau --only
// overheat --check` writes it; without it the run stops and fails).
//
//   node tools/sim/economy_sim.mjs                 -> report to stdout
//   node tools/sim/economy_sim.mjs --md FILE       -> also write a Markdown report
//   node tools/sim/economy_sim.mjs --check         -> exit 1 when a gate fails (pacing windows, balance,
//                                                     price checks, Spark, ECO-01-AC3 walks of at most
//                                                     60 s, rev 100; spec rev 168 removed the first-claim
//                                                     and Daily ceiling gates with the daily reward)
//   node tools/sim/economy_sim.mjs --runs N        -> N seeds per profile (default 200)
//   node tools/sim/economy_sim.mjs --hand ID       -> the trace_sim hand whose overheat rates the
//                                                     rev 106 runs use (default novice)
//   node tools/sim/economy_sim.mjs --rates FILE    -> another overheat rates file (relative to the
//                                                     repository root; attribution runs only)
//
// A model of active play, not player data: it says what the rules and prices imply for the modelled
// player, never what real players will do. The gates check the design; the pacing table's column (f)
// also reports the current build (the Field Notes the game pays today), ungated.

import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import {
	BALANCE_LIMIT,
	COIN_CAP,
	RUSH_GRANTS,
	NOTES,
	OD_CLASSES,
	OVERHEAT_SHARE,
	RATES_COMMAND,
	RATES_FILE,
	SINK_OF,
	overheatChance,
	notesReward,
	notesWaiting,
	overheatModel,
	readOverheatRates,
	toolLevel,
	WARM_SHARE,
	loadData,
	rarityCrossovers,
	metaOptions,
	readGeometry,
	simulate,
	simulateServer,
	sparkMean,
	sparkProblems,
	walkSpeed,
	withPrices,
	zoneRing,
} from "./economy_model.mjs";
import { milestoneTimes, rareCatchSummary } from "./milestones.mjs";
import { RARITY_ORDER, readCatalog } from "./petmeta_catalog.mjs";
import { LEGENDARY, SKILL_PREFERENCE, followSlot, huddleUnits, talentValue } from "./petmeta.mjs";
import { CORE_EVENT_MODEL, CORE_EVENT, CORE_WARMTH, CORE_ICE, coreTable } from "./core_event_options.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const D = loadData(root);
const geo = readGeometry(root);
const cat = readCatalog(root); // ECO-03: species, talents, skills and huddles from the Luau config
const args = process.argv.slice(2);
const argValue = (name) => {
	const i = args.indexOf(name);
	return i >= 0 ? args[i + 1] : undefined;
};
const RUNS = Number(argValue("--runs") || 200);
const HORIZON = 14 * 3600;
// The free profile runs longer so the Sanctuary's Field Notes (limit 1.5 x 7.4 h after its unlock at
// about 8 h) can be measured; its pacing, peak wallet and balance checks still use the first 14 h.
const F2P_HORIZON = 20 * 3600;
// OVH-03 (rev 106 R42-R45, rev 109): the overheat rates trace_sim measures for one modelled hand. The
// gated hand is the novice (the honest mouse plus two one-second sweeps off the lines per layer): the
// least accurate honest hand. Even precise hands can overheat in Overdrive.
// --hand ID models another trace_sim player. A missing file stops the run,
// overheats are measured, never assumed zero.
const HAND = argValue("--hand") || "novice";
const REPORT_HAND = "steady"; // reported next to the gated hand
let RATES;
let OHM;
let OHM_REPORT;
try {
	RATES = readOverheatRates(root, argValue("--rates") || undefined);
	OHM = overheatModel(D, RATES, HAND);
	OHM_REPORT = HAND === REPORT_HAND ? undefined : overheatModel(D, RATES, REPORT_HAND);
} catch (e) {
	console.error(`check FAILED (1):\n- OVH-03-AC6: ${e.message}`);
	process.exit(1);
}
// Every rev 106 run: overheats at the hand's measured rates, the tool rows bought (§6 rev 106)
const OVH = { overheat: OHM, tools: true };

// Prices before rev 51 (EconomyData.json at main 489615c, ECO-02 spec rev 43/44): the "rev 44 prices"
// columns. Rev 51 took size out of income, removed the season stamp and added the zone catch curve.
const PRICES_BEFORE = {
	zones: [0, 1500, 36000, 940000, 32000000, 1000000000, 31000000000, 950000000000],
	heaters: [0, 100, 900, 13000, 270000, 8700000, 370000000, 5400000000, 290000000000, 12000000000000, 300000000000000, 3600000000000000],
};
const REV44 = { sizeIncome: true, zoneCatch: false, firstFollows: false }; // the rev 44 rules: income x size, no zone catch terms
// Rev 63 (FTU-01-AC4): the first caught pet follows instead of going on show. The historical columns
// (a)-(c) keep the first pet on show as their rules had it; (d), (e) and every profile below use rev 63.
// The rev 51 medians before rev 63 (DECISIONS rev 63): first pet 27 s, Heat Gun 49 s, exhibit full
// 72 s, zone 2 5.9 min.
const REV51_PUBLISHED = { firstPet: 27, heater2: 49, slotsFull: 72, zone2: 5.9 * 60 };

// §1 pacing windows (rev 39; seconds of active play from control handoff). Median must fall inside.
const TARGETS = [
	{ key: "firstPet", lo: 15, hi: 35, label: "first pet" },
	{ key: "heater2", lo: 45, hi: 110, label: "Heat Gun (heater 2)" },
	{ key: "slotsFull", lo: 30, hi: 240, label: "exhibit full (4 slots)" },
	{ key: "zone2", lo: 240, hi: 360, label: "zone 2 Amber Quarry" },
	{ key: "zone3", lo: 720, hi: 1020, label: "zone 3 Coral Tide" },
	{ key: "zone4", lo: 1620, hi: 2280, label: "zone 4 Pine Gorge" },
	{ key: "zone5", lo: 3300, hi: 4800, label: "zone 5 Obsidian Forge" },
	{ key: "zone6", lo: 6480, hi: 9360, label: "zone 6 Mushroom Grotto" },
	{ key: "zone7", lo: 12960, hi: 18000, label: "zone 7 Polar Observatory" },
	{ key: "zone8", lo: 25200, hi: 34200, label: "zone 8 Sanctuary" },
];
// §3 Zone pacing: time in zone k = 5 min x 1.9^(k-1); longest-wait limits (reported, owner decides)
const timeInZone = (k) => 300 * Math.pow(1.9, k - 1);
const WAIT_LIMITS = [2, 2, 5, 5, 10, 10, 15, 15].map((m) => m * 60);
const NOTE_LIMIT = 1.5; // x the zone's time-in-zone target, measured from the zone's unlock

const CHECKPOINTS = [45, 60, 180, 300, 600, 1800, 3600, 4 * 3600, 8 * 3600];

const PROFILES = {
	f2p: { name: "Free to play", coinMult: 1, thawSpeed: 1, slots: 0 },
	allPasses: { name: "All passes (Double Coins, Double Heat, Twin Beam, Exhibit +3, VIP)", coinMult: 2, thawSpeed: 2 / 0.6, slots: 4 },
	// G4 (§6 rev 55): the income factor can reach x6 (coin multiplier cap) x 2 (Income talents and huddles
	// at their +100 % cap) x 2 (Income Rush) = x24. The run uses x12 as the coin multiplier and holds the
	// Income bonus at its cap (opts.incomeAtCap); Catch Coins talents as modelled; all-pass thaw and slots.
	x24: { name: "Income factor x24 stress (G4)", coinMult: 12, thawSpeed: 2 / 0.6, slots: 4 },
};

// SAFE-04. Observe the actual capped wallet credits, including collections of
// banked income. No extra RNG draws or changes to the progression decisions.
if (args.includes("--guard-windows")) {
	const path = argValue("--guard-windows");
	if (!path || !Number.isSafeInteger(RUNS) || RUNS < 1) throw new Error("Expected --guard-windows FILE --runs N");
	const rows = [];
	const meta = metaOptions(cat);
	for (const name of ["x24", "allPasses"]) {
		for (let seed = 1000; seed < 1000 + RUNS; seed++) {
			const windows = Array.from({ length: HORIZON / 60 }, () => ({}));
			const onCredit = (time, source, amount) => {
				if (time >= HORIZON || !amount) return;
				if (!source || !Number.isSafeInteger(amount) || amount < 0) throw new Error("Invalid credit");
				const row = windows[Math.floor(time / 60)];
				row[source] = (row[source] ?? 0) + amount;
			};
			simulate(D, geo, seed, PROFILES[name], HORIZON, {
				...OVH, meta, incomeAtCap: name === "x24", achBoosts: name !== "x24", onCredit,
			});
			rows.push({ name, seed, windows });
		}
	}
	writeFileSync(path, JSON.stringify(rows));
	console.log(rows.length, "guard runs at", HORIZON / 60, "minutes each");
	process.exit(0);
}

function pct(values, p) {
	const v = values.filter((x) => x !== undefined && !Number.isNaN(x)).sort((a, b) => a - b);
	if (v.length === 0) return undefined;
	return v[Math.min(v.length - 1, Math.floor(p * (v.length - 1)))];
}
// median where a missing value counts as "later than everything" (a run that never got there)
function medianOrNever(values) {
	const v = values.map((x) => (x === undefined ? Infinity : x)).sort((a, b) => a - b);
	const m = v[Math.floor(0.5 * (v.length - 1))];
	return m === Infinity ? undefined : m;
}
const fmtT = (sec) => {
	if (sec === Infinity) return "not reached";
	if (sec === undefined) return "never";
	if (sec < 120) return `${Math.round(sec)} s`;
	if (sec < 7200) return `${(sec / 60).toFixed(1)} min`;
	return `${(sec / 3600).toFixed(2)} h`;
};
const fmtN = (n) => {
	if (n === undefined) return "-";
	const units = ["", "K", "M", "B", "T", "Qa", "Qi"];
	let i = 0;
	while (Math.abs(n) >= 1000 && i < units.length - 1) {
		n /= 1000;
		i++;
	}
	return `${n >= 100 || i === 0 ? Math.round(n) : n.toFixed(1)}${units[i]}`;
};
const fmtSci = (n) => n.toExponential(2).replace("e+", "e");
const pctS = (x) => (x === undefined || Number.isNaN(x) ? "-" : `${(100 * x).toFixed(1)} %`);
const inWindow = (t, m) => m !== undefined && m >= t.lo && m <= t.hi;

const out = [];
const log = (line = "") => out.push(line);
const failures = rarityCrossovers(D);
const fail = (why) => failures.push(why);

const runLive = (data, profile, opts = {}, runs = RUNS, horizon = HORIZON) => {
	const results = [];
	for (let i = 0; i < runs; i++) results.push(simulate(data, geo, 1000 + i, profile, horizon, { checkpoints: CHECKPOINTS, ...opts }));
	return results;
};
const medianOf = (results, key) => pct(milestoneTimes(results, key), 0.5);

// ---------------------------------------------------------------------------------------------------
// AC6: price and table checks (before any run)

const priceProblems = [];
for (let i = 1; i < D.zones.length; i++) if (!(D.zones[i].unlock > D.zones[i - 1].unlock)) priceProblems.push(`zone ${i + 1} unlock does not rise`);
for (let i = 1; i < D.heaters.length; i++) if (!(D.heaters[i].price > D.heaters[i - 1].price)) priceProblems.push(`heater ${i + 1} price does not rise`);
const lastHeater = D.heaters[D.heaters.length - 1].price;
if (!(lastHeater < COIN_CAP)) priceProblems.push("the last heater is not below the Coins cap");
// the wallet clamps at Economy.MAX_COINS (2^53 - 1): a price above it could never be paid
if (!(lastHeater < geo.maxCoins)) priceProblems.push("the last heater is not below the wallet's 2^53 - 1 clamp");
if (Math.max(...D.zones.map((z) => z.unlock), ...D.heaters.map((h) => h.price)) !== lastHeater) priceProblems.push("the last heater is not the most expensive purchase (§6)");
priceProblems.push(...sparkProblems(D.spark));
if (!(D.notes && D.notes.share > 0 && D.notes.share < 1 && D.notes.lastStep > 0)) priceProblems.push("EconomyData notes.share / notes.lastStep missing or out of range");
// rev 106 (R42-R44): power modes, overheat capacities and the tool rows
const zoneIdx = (id) => D.zones.findIndex((z) => z.id === id);
if (D.overdrive !== undefined) priceProblems.push("EconomyData overdrive still present (rev 106 replaced it by `power`)");
const PW = D.power;
if (!(PW && ["low", "normal", "overdrive"].every((m) => PW.order.includes(m) && PW[m] && PW[m].melt > 0 && PW[m].corridor > 0 && PW[m].overheat > 0 && PW[m].burst > 0 && PW[m].burst <= 1))) priceProblems.push("EconomyData power modes missing or out of range");
else {
	if (!(PW.normal.melt === 1 && PW.normal.burst === 1 && PW.normal.opens === undefined)) priceProblems.push("power: Normal must be ×1, every line, always open");
	if (zoneIdx(PW.overdrive.opens) < 0 || (PW.low.opens !== undefined && zoneIdx(PW.low.opens) < 0)) priceProblems.push("power: a mode opens with an unknown zone");
}
const OC = D.overheat.capacity;
if (!(OC[D.zones[0].id] === 0 && D.zones.slice(1).every((z) => OC[z.id] > 0))) priceProblems.push("overheat: zone 1 must have no meter and zones 2-8 a capacity");
const TOOL = D.tool;
if (!(TOOL.rows.length === 2 && TOOL.rows[0] === "cooling" && TOOL.rows[1] === "capacity" && TOOL.prices.length === TOOL.max && TOOL.zones.length === TOOL.max)) priceProblems.push("tool: rows, prices or zones do not match max");
else {
	for (let i = 1; i < TOOL.max; i++) {
		if (!(TOOL.prices[i] > TOOL.prices[i - 1])) priceProblems.push(`tool level ${i + 1} price does not rise`);
		if (!(zoneIdx(TOOL.zones[i]) > zoneIdx(TOOL.zones[i - 1]))) priceProblems.push(`tool level ${i + 1} opens before level ${i}`);
	}
	if (zoneIdx(TOOL.zones[0]) !== zoneIdx(TOOL.opens)) priceProblems.push("tool: level 1 must open with the rows (tool.opens)");
	const STAT = { cooling: "cooling", capacity: "limit" };
	for (const r of TOOL.rows) if (!(TOOL.steps[r] > 0 && TOOL.steps[r] * TOOL.max <= D.overheat.caps[STAT[r]] + 1e-9)) priceProblems.push(`tool ${r}: step missing or the full row above its stat cap`);
}
for (const p of priceProblems) fail(`price check: ${p}`);

// ---------------------------------------------------------------------------------------------------
// Runs

const BEFORE = withPrices(D, PRICES_BEFORE);
// rev 44 catch times: rev 51 doubled every rarity's catch range (owner: "double all of them")
const BEFORE_CATCH = structuredClone(BEFORE);
for (const r of BEFORE_CATCH.rarities) r.catch = r.catch.map((x) => x / 2);
const rev44 = runLive(BEFORE_CATCH, PROFILES.f2p, REV44); // the rev 44 gate (docs/ECONOMY_SIM.md before rev 51)
const sizeOnly = runLive(BEFORE_CATCH, PROFILES.f2p, { zoneCatch: false, firstFollows: false }); // rev 44 prices and catch, size out of income
const rulesBefore = runLive(BEFORE, PROFILES.f2p, { firstFollows: false }); // rev 44 prices, all rev 51 rules
const liveNowOff = runLive(D, PROFILES.f2p, { spark: false });
// ECO-03: the rev 55 / 60 pet meta (talents, huddles, follower skills, rare rest, follow slots) on top
const META = metaOptions(cat);
const f2pOff = runLive(D, PROFILES.f2p, { peakUntil: HORIZON }); // (e) rev 55 off: the ECO-02 gate before ECO-03
// (g) the gate; rev 111 (ACH-01-AC4): with the achievement and Bestiary Income Rush grants (achBoosts); rev 106
// (OVH-03-AC6): the power modes, overheats at the measured rates and the tool rows (OVH)
const G_OPTS = { meta: META, peakUntil: HORIZON, achBoosts: true };
const f2p = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH }, RUNS, F2P_HORIZON);
// The current build: Field Notes (ZON-03; rev 111: the 36 Coins-paying zone achievements) are live
// except those waiting for a mechanic not built yet (Config/Achievements.luau `needs` with
// Achievements.MECHANICS false; Codex audit 2026-12-04 P3: the column used to turn every note off).
// Informational and never gated; the gate stays the design (g).
const NOTES_WAITING = notesWaiting(readFileSync(new URL("../../src/shared/Config/Achievements.luau", import.meta.url), "utf8"));
const currentBuild = runLive(D, PROFILES.f2p, { meta: META, notesOff: NOTES_WAITING, peakUntil: HORIZON, achBoosts: true, ...OVH }, RUNS, F2P_HORIZON);
// rev 51 rules and prices with the first pet on show (before rev 63), up to zone 3 for the FTUE table
const beforeFtu = runLive(D, PROFILES.f2p, { firstFollows: false, stopAtZone: 3 });
const passes = runLive(D, PROFILES.allPasses, { meta: META, achBoosts: true, ...OVH });
// ECO-03 report variants (same seeds; not gated)
const f2pNoFollow = runLive(D, PROFILES.f2p, { ...G_OPTS, meta: metaOptions(cat, { followSlots: false }), ...OVH }, RUNS, F2P_HORIZON);
const f2pNoMagnet = runLive(D, PROFILES.f2p, { ...G_OPTS, meta: metaOptions(cat, { magnet: false }), ...OVH }, RUNS, F2P_HORIZON);
const f2pNoKeen = runLive(D, PROFILES.f2p, { ...G_OPTS, meta: metaOptions(cat, { keenNose: false }), ...OVH }, RUNS, F2P_HORIZON);
const f2pPrune = runLive(D, PROFILES.f2p, { ...G_OPTS, meta: metaOptions(cat, { prune: true }), ...OVH }, RUNS, F2P_HORIZON);
const stress = runLive(D, PROFILES.x24, { meta: META, incomeAtCap: true, ...OVH }); // G4 (x24 already holds Income Rush on: the rev 111 grants extend the same boost)
const f2pRev89 = runLive(D, PROFILES.f2p, { meta: META, heatRules: "rev89", peakUntil: HORIZON, ...OVH }, RUNS, F2P_HORIZON); // rev 90 G6: heater heat only
// OVH-03 report variants (same seeds as (g); not gated): Overdrive everywhere from the Forge (AC6),
// Normal only, the tool rows not bought, rev 106 off (modes only: no overheats, no rows), the other hand
const f2pOdAll = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, modes: "everywhere" }, RUNS, F2P_HORIZON);
const f2pOdAllNoRows = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, modes: "everywhere", tools: false }, RUNS, F2P_HORIZON); // the rows' effect where overheats happen
const f2pNormal = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, modes: "normal" }, RUNS, F2P_HORIZON);
const f2pNoRows = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, tools: false }, RUNS, F2P_HORIZON);
const f2pNoOvh = runLive(D, PROFILES.f2p, { ...G_OPTS }, RUNS, F2P_HORIZON);
const f2pOtherHand = OHM_REPORT && OHM_REPORT.over > 0 ? runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, overheat: OHM_REPORT }, RUNS, F2P_HORIZON) : undefined;
const passesOdAll = runLive(D, PROFILES.allPasses, { meta: META, achBoosts: true, ...OVH, modes: "everywhere" });
// COR-02 (R12 rev 147 (f)) report variants (same seeds as (g); not gated): Core Warmth after every Core
// Ice the player joins, numbers read from Logic/CoreIceLogic.luau. Every event joined is the upper bound;
// one in three is a player who walks to the crater now and then.
const f2pWarmth = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: CORE_WARMTH }, RUNS, F2P_HORIZON);
const f2pWarmth3 = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: { ...CORE_WARMTH, attend: 3 } }, RUNS, F2P_HORIZON);
const passesWarmth = runLive(D, PROFILES.allPasses, { meta: META, achBoosts: true, ...OVH, coreWarmth: CORE_WARMTH });
// COR-03 (spec rev 156) variants (same seeds as (g), full rewards gated from R199): the Core Ice rewards themselves
// (Coins + a table pet of the best zone, the walk and the event's time spent) with Core Warmth, every
// event and one in three. The table and the Coin rule are read from Logic/CoreIceLogic.luau.
const f2pCore = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: CORE_WARMTH, coreIce: CORE_ICE }, RUNS, F2P_HORIZON);
const f2pCore3 = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: { ...CORE_WARMTH, attend: 3 }, coreIce: { ...CORE_ICE, attend: 3 } }, RUNS, F2P_HORIZON);
const f2pCoreCoins = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: CORE_WARMTH, coreIce: { ...CORE_ICE, pet: false } }, RUNS, F2P_HORIZON); // the split: Coins only
const f2pCoreNoFind = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, coreWarmth: CORE_WARMTH, coreIce: { ...CORE_ICE, found: false } }, RUNS, F2P_HORIZON); // the split: the pet without its species find
// Spec rev 161 (crack shapes) report variants (same seeds as (g); not gated): each class's thaw work x
// the hand's measured time over its class seconds (trace_sim ICE-07 active hand: the natural crack mix,
// and the costliest forced crack set of each class as a bound). The gate keeps the class seconds, which
// ICE-07 holds within 15 %. Without the file (`lune run tools/sim/trace_sim.luau --only ice07`, then
// `--only shapes`) the variants are skipped and the report says so.
const EFFORT_FILE = "tools/sim/out/thaw_effort.json";
const EFFORT = (() => {
	const path = join(root, EFFORT_FILE);
	if (!existsSync(path)) return undefined;
	const raw = JSON.parse(readFileSync(path, "utf8"));
	const ids = D.classes.map((c) => c.id);
	const ok = (m) => m && ids.every((id) => Number(m[id]) > 0);
	if (!ok(raw.natural) || !raw.shapes || !Object.values(raw.shapes).every(ok)) throw new Error(`${EFFORT_FILE}: a class ratio is missing`);
	const worst = Object.fromEntries(ids.map((id) => [id, Math.max(...Object.values(raw.shapes).map((m) => m[id]))]));
	const worstSet = Object.fromEntries(ids.map((id) => [id, Object.entries(raw.shapes).reduce((a, [k, m]) => (m[id] > (raw.shapes[a]?.[id] ?? 0) ? k : a), "")]));
	return { natural: raw.natural, worst, worstSet, sets: raw.shapes };
})();
const f2pEffort = EFFORT ? runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, effort: EFFORT.natural }, RUNS, F2P_HORIZON) : undefined;
const f2pEffortWorst = EFFORT ? runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, effort: EFFORT.worst }, RUNS, F2P_HORIZON) : undefined;
// Spec rev 150 report variants (same seeds as (g); not gated): the rev 149 model (no species gate, no
// active play, species conditions not modelled), the gate without active play, active play without the
// gate. (g) itself has both and the conditions (economy_model: on with the pet meta).
const f2pRev149 = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, zoneGate: false, activity: false, conditions: false }, RUNS, F2P_HORIZON);
const f2pCond = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, zoneGate: false, activity: false }, RUNS, F2P_HORIZON);
const f2pNoAct = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, activity: false }, RUNS, F2P_HORIZON);
const f2pNoGate = runLive(D, PROFILES.f2p, { ...G_OPTS, ...OVH, zoneGate: false }, RUNS, F2P_HORIZON);

// ---------------------------------------------------------------------------------------------------
// Header

log("A model of active play, not player data: every time below is what the rules and prices imply for the modelled player (200 seeds per profile unless stated). No player has played this build; the numbers are design targets to be checked against playtests and analytics.");
log("");
log("## Play model (ECO-02, Codex full audit 2026-12-04 items 2.3 and 2.7)");
log("");
log("- **Exhibit (R7):** a caught pet only takes a free active slot (Exhibit.autoFill / ExhibitLogic.fill); pets on show stay until **Best pets** (ExhibitLogic.best), which the modelled player presses on every pen visit and nowhere else. A bought slot fills with the strongest pet off show. Pets beyond the 14 strongest off show are released (free, R7).");
log(`- **Collector (R8):** exhibit income accrues into the pen collector, capped at ${geo.capSeconds / 60} min of the current income, and reaches the wallet only when collected at the pen. Catch rewards (15 s of the pet's income) and Field Notes go straight to the wallet (spec rev 168: no Daily reward).`);
log(`- **Trips:** the player walks to pen 1's collector pad when the collector is 95 % full, or when the wallet plus the collector pays for the next zone, the next heater, a useful exhibit slot, a follow slot or a tool row level and the walk there and back is shorter than earning the rest from catch rewards where it stands; there it collects and presses Best pets, then walks back. Purchases follow the old sim's order (zone, heater, then the cheapest of slot, follow slot, tool row level, Speed, Net, Beam, research) and its saving rule (no minor upgrade above a quarter of what the player has while the next zone or heater is within 2×). Route (ECO-01-AC3): pen 1 pad (${geo.collector.x}, ${geo.collector.z}) straight to the lobby gate (${geo.toGate.toFixed(0)} studs), then the chain's centre line; between trips the player stands in the middle of the zone it farms (${geo.zoneLength / 2} studs past its entry edge; blocks spread over the whole depth, §3 Placement). Speed = ${D.boots.walkSpeed} + ${D.boots.speedStep} × Speed level studs/s. Straight lines: real paths are longer.`);
log("- **Zones (R13, ZoneLogic.check):** a zone unlocks on chain order and Coins (no heater requirement), after the walk to its frost barrier's prompt; rev 150: with the pet meta also on its species gate (EconomyData `zoneGate`, the section below). Upgrades are bought anywhere from the wallet.");
log(`- **Blocks (R1, R2, rev 20 caps):** each zone holds ${D.blocksPerZone} visible prizes rolled as IceSpawnLogic does (class by spawn weight among the classes below their cap in that zone, then rarity, size, variant and Spark); a cracked slot rerolls at once (the 6 s respawn is ignored). The player farms the highest unlocked zone whose Small blocks it can thaw and takes the thawable block with the most estimated pet income per second of cycle (5 s walk and aim + R14 thaw + catch); an open class, warm, shell or Overdrive note takes the best such block first, also as a detour back to an earlier zone once the player can thaw it there. Spark is hidden until grant. Scoring uses a neutral factor and treats an unidentified species as an ordinary earner. The first block is the FTUE guide's (any thawable block). One player per zone: other players' cracks and takes are not modelled here (crowds: the ECO-03 section). With the rev 55 pet meta on (the gate) a prize's species is drawn as IceLogic.rollClass does, so the rev 38 size-class fallbacks (fitTier: Coral Large Legendary/Mythic, Amber Large Mythic and the like) apply; the rev 55 off columns roll the tier only, as before.`);
log("- **Pet income (§3, rev 51):** zone base × rarity × Spark factor (star 1). The rolled size is visual only and the season stamp is gone (the stamp was never modelled); rev 122: the variant is visual only too (still rolled for the notes and titles).");
log(`- **Catch time (R19, rev 51, owner: "double all of them, and add a per-zone multiplier"):** the gear factor (full advantage through ${D.catch.fullLead} levels ahead, at most ${D.catch.extraLead} more in the exponent) × the ratio of target to equipped Net rate × the ring seconds at the zone's gear: the rarity's catch midpoint (doubled in rev 51, Common 3 s) × ${(1 + D.catch.zoneTimeStep).toFixed(2)}^(zone − 1) + ${D.catch.zoneRunUp} s × (zone − 1) + the zone approach adjustment (CatchLogic.ringSeconds). This models the ring alone. Common ring times at matched gear are ${D.zones.map((z) => zoneRing(D, z, 3).toFixed(2)).join(" / ")} seconds from Birch to the Sanctuary.`);
log(`- **Spark (R26):** every catch rolls a grade from one integer 1–10,000 with the EconomyData \`spark\` weights; income × the grade's factor (mean ${sparkMean(D.spark).toFixed(4)}).`);
const OD_ZONE = zoneIdx(D.power.overdrive.opens);
log(`- **Power modes (R43, EconomyData \`power\`, rev 106 / rev 109; replace the rev 39/44 Overdrive meter):** a block's thaw time is the R14 work × the mode's burst ÷ min(×40, speed × its melt): Normal ×${D.power.normal.melt}; Overdrive ×${D.power.overdrive.melt} melt, and a layer melted entirely in Overdrive bursts at ${D.power.overdrive.burst * 100} % of its line length. *Assumption:* thaw time is proportional to the line length closed, so the burst is ${D.power.overdrive.burst * 100} % of the time, and the player keeps one mode for the whole block. The modelled player thaws in Normal everywhere, except Overdrive on ${OD_CLASSES.join(" and ")} blocks once the ${D.zones[OD_ZONE].id} (zone ${OD_ZONE + 1}) is unlocked (§6 rev 106 / rev 109); Low is never chosen. Overdrive everywhere (every thaw from then) is reported, not gated. **Warm vents (R30, EconomyData \`vents\`):** ${Math.round(WARM_SHARE * 100)} % of Forge blocks are warm (×${D.vents.mult}): an assumption (5 vents × π·${D.vents.radius}² studs over the block band of a 240 × 440 zone ≈ 4.2 %) until a placement run measures it.`);
log(`- **Overheats (R42, OVH-03-AC6):** per attempt the chance trace_sim measures for the **${HAND}** hand in the block's zone, class and mode (\`${RATES_FILE}\`, written by \`${RATES_COMMAND}\`; ${OHM.perCell} blocks per cell, neutral stats, P 1–3). No meter (chance 0) in zone 1, on Shatter and on brittle ice outside the Low tutorial zone (P = Heat ÷ full-speed heat ≥ ${D.overheat.brittle}); the sampled ratios stand in for all metered ice. *Cost (assumption):* an overheat loses ${OVERHEAT_SHARE * 100} % of the thaw's beam time, the ${D.overheat.cooldown} s cooldown and ${D.thaw.overheadSeconds} s of walk and aim, all added (conservative: they overlap in play); only progress is lost (R42), the player thaws the same block again and keeps its prize. Draws use their own random stream. The block choice prices the expected loss in (attempts are geometric: p ÷ (1 − p) overheats per crack); a block with chance 1 is not thawable for that player.`);
log(`- **Tool stats (R44):** Cooling c and Overheat Limit l widen the room to capacity × (1 + l) ÷ (1 − c); sustained Overdrive samples for the novice and steady hands are rechecked against this threshold in their own zone, including one Emergency Cooling vent and the Mastery heat discount. The same layouts are replayed at Beam levels 0, 5, 10, 15 and 20 with linear interpolation of failure rates in between. Additional width modifiers, the Mastery corridor and Heat ratios outside the sampled range may move the result in either direction. Other samples use the monotone class and mode curve across zone capacities, clamped to the neutral chance. Pets' tool talents, huddles and Frost aura count when the model happens to have them on show or following (OverheatLogic.stats: pets capped, row added, total capped); the player never seeks them.`);
log(`- **Tool rows (R44, EconomyData \`tool\`, sink \`Tool\`):** ${TOOL.rows.join(", ")}, ${TOOL.max} levels each at ${TOOL.prices.map(fmtN).join(", ")}; level n opens with ${TOOL.zones.join(", ")} (n = 1..${TOOL.max}). The modelled player buys each row's next level once its zone is unlocked, under the exhibit and follow slot policy (a minor purchase, cheapest first, a pen trip may pay for it, the same saving rule). Columns (a)–(e) and the rev 63 table predate rev 106: they use the modes but no overheats and no tool rows.`);
log(`- **Weather (R22, WTH-02):** one weather per server from Config/WeatherData (${geo.weather.list.map((w) => `${w.id} ${w.weight}`).join(", ")}), ${geo.weather.first} first, a new one every ${geo.weather.duration} s on the day clock's slots, never the same twice, Aurora Night only in a night slot; its own random stream. A thaw runs at the weather of its start (Warm Front ×1.15, Blizzard ×0.9 thaw speed, inside the ×40 cap); a catch pays in its weather (Blizzard ×1.4 catch Coins inside the ×${geo.weather.coinCap} coin cap); a prize rolls its variant in its weather (Aurora Night ×2 the Frost, Golden and Crystal chances). Snowfall's 4.5 s respawn changes nothing here (a cracked slot rerolls at once). Every column plays in it.`);
log(`- **Field Notes (R28):** a note counts only once its zone is unlocked and pays ${D.notes.share * 100} % of the next zone's unlock price once (the Sanctuary: its own price × ${D.notes.lastStep}), to the wallet; the player takes a visible block that an open note wants (class, rarity, variant, warm, shell, Overdrive) when it can thaw it. Species notes use the actual prize and its catalog traits. Evolution notes require the merge profile. The reference profile does not merge. Chase terrain and Heartwood are outside this simulation.`);
log("- **Pet meta (ECO-03, spec rev 55 R35–R38, rev 60 R40):** see the ECO-03 section below for the rules, assumptions and results. Columns and sections marked *rev 55 on* use it; the gate (g) and every section below the pacing tables use it.");
log("- **Not modelled:** offline income, Core Ice (outside its Core Warmth and Core Ice report sections, rev 147 / 156), comets (outside the Comets section, rev 110), the Great Ice (R47, rev 147 / 156b: the Heartwood opens at 70 % of the Overworld, see `node tools/sim/overworld_sim.mjs` for the current solo estimate; at most 2 rewards a UTC day of 300 s of exhibit income each), trading, evolution (every modelled pet stays ★1), Bestiary milestones and research, VIP daily, timed boosts, Hearth on other players, the R31 helper reward.");
log("");

// ---------------------------------------------------------------------------------------------------
// Prices

log("## Prices (EconomyData.json)");
log("");
log("| Step | Zone unlock, rev 44 | Zone unlock, rev 51 | Heater | Heater price, rev 44 | Heater price, rev 51 |");
log("|---|---|---|---|---|---|");
for (let i = 0; i < D.heaters.length; i++) {
	const z = D.zones[i];
	log(`| ${i + 1} | ${z ? fmtN(PRICES_BEFORE.zones[i]) : ""} | ${z ? `${fmtN(z.unlock)} (${z.id})` : ""} | ${D.heaters[i].name} | ${fmtN(PRICES_BEFORE.heaters[i])} | ${fmtN(D.heaters[i].price)} |`);
}
log("");
log(`Price checks (AC6): ${priceProblems.length ? priceProblems.join("; ") : "zone unlocks and heater prices rise at every step; the last heater " + fmtN(lastHeater) + " is the most expensive purchase and below the 1e18 Coins cap; Spark table valid (weights sum 10,000, factors rise, highest / lowest " + (Math.max(...D.spark.factors) / Math.min(...D.spark.factors)).toFixed(3) + " < 1.5); notes rewards present"}.`);
log("");

// ---------------------------------------------------------------------------------------------------
// Pacing side by side (AC1, AC3, AC4)

log("## Pacing, free to play (medians, 200 runs each)");
log("");
log("| Milestone | Window (§1, rev 39) | (a) Rev 44 rules and prices | (b) Rev 44, size out of income | (c) Rev 44 prices, rev 51 rules | (d) Rev 51 prices, Spark off | (e) Rev 51 prices, Spark on, rev 55 off | **(g) Rev 55 on (G1)** | (f) Current build, live Field Notes, info |");
log("|---|---|---|---|---|---|---|---|---|");
let windowsOk = 0;
const sideKeys = ["firstPet", "heater2", "slotsFull", "zone2", "zone3", "zone4", "zone5", "zone6", "zone7", "zone8"];
for (const k of sideKeys) {
	const t = TARGETS.find((x) => x.key === k);
	const cells = [rev44, sizeOnly, rulesBefore, liveNowOff, f2pOff, f2p].map((rs) => medianOf(rs, k));
	const ok = inWindow(t, cells[5]);
	if (ok) windowsOk += 1;
	else fail(`G1: free median ${t.label} ${fmtT(cells[5])} outside ${fmtT(t.lo)}–${fmtT(t.hi)} (rev 55 on)`);
	const cur = medianOf(currentBuild, k);
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | ${cells.slice(0, 5).map((c) => `${fmtT(c)}${inWindow(t, c) ? "" : " ✗"}`).join(" | ")} | **${fmtT(cells[5])} ${ok ? "OK" : "MISS"}** | ${fmtT(cur)}${inWindow(t, cur) ? "" : " ✗"} |`);
}
log("");
log(`(f) is informational and never gated: what the current build pays, the (g) model without the ${NOTES_WAITING.size} Field Notes still waiting for a mechanic (${[...NOTES_WAITING].join(", ")}).` + " The gate is (g), the design with the notes and the rev 55 pet meta (ECO-03 G1); ZON-03 keeps its planned rewards (coordinator 2026-12-04).");
log("");
log("✗ = outside the rev 39 window. Columns (a)–(e) are the full live model (Spark, Field Notes, the rev 106 power modes) without overheats or tool rows. (a) the rev 44 gate: income × size, rev 44 catch times, ECO-02 prices. (b) the same with size out of income (rev 51). (c) all rev 51 rules (no size in income, catch times doubled, the zone catch terms) at the old prices, before the retune. (d) and (e) are the rev 51 prices without the pet meta; (e) was the ECO-02 gate. (g) adds the rev 55 / 60 pet meta (ECO-03) and the rev 106 overheats and tool rows (OVH-03) and is the gate. The season stamp (×1.05, removed in rev 51) was never modelled. Rev 63: in (d), (e), (f) and (g) the first caught pet follows the player and is never on show; (a)–(c) keep it on show, as their rules had it.");
log("");

// ---------------------------------------------------------------------------------------------------
// Rev 63 FTUE (FTU-01-AC4): the first caught pet follows, the second starts the income

log("## Rev 63: the first pet follows (FTU-01-AC4)");
log("");
log("| Milestone | Window (§1) | Rev 51 published (before rev 63) | Model now, first pet on show | **Rev 63, first pet follows** | Change | Rev 55 on (g) |");
log("|---|---|---|---|---|---|---|");
for (const k of ["firstPet", "heater2", "slotsFull", "zone2"]) {
	const t = TARGETS.find((x) => x.key === k);
	const was = medianOf(beforeFtu, k);
	const now = medianOf(f2pOff, k);
	if (!inWindow(t, now)) fail(`FTU-01-AC4: first-follower median ${t.label} ${fmtT(now)} outside ${fmtT(t.lo)} to ${fmtT(t.hi)} (rev 55 off)`);
	const g = medianOf(f2p, k);
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | ${fmtT(REV51_PUBLISHED[k])} | ${fmtT(was)} | **${fmtT(now)} ${inWindow(t, now) ? "OK" : "MISS"}** | ${now - was >= 0 ? "+" : "−"}${fmtT(Math.abs(now - was))} | ${fmtT(g)} ${inWindow(t, g) ? "OK" : "MISS"} |`);
}
log(`| second pet (no window) | – | – | ${fmtT(medianOf(beforeFtu, "secondPet"))} | **${fmtT(medianOf(f2pOff, "secondPet"))}** | | ${fmtT(medianOf(f2p, "secondPet"))} |`);
log("");
log("All columns use the same seeds. The first two model columns have rev 55 off. A missed window in the first-follower column or the G1 column fails `--check`. Record misses in DECISIONS for the owner before changing the balance (FTU-01-AC4).");
log("");

// ---------------------------------------------------------------------------------------------------
// Free profile detail

const zoneUnlock = (r, k) => (k === 1 ? 0 : r.ev[`zone${k}`]);
function profileSection(key, results) {
	const P = PROFILES[key];
	log(`## ${P.name}, rev 51 prices, rev 55 on (${results.length} runs)`);
	log("");
	log("| Milestone | Median | P90 | Window |");
	log("|---|---|---|---|");
	const keys = ["firstPet", "slotsFull", "heater2", "firstRare", "firstEpic", "slotBought", "heater3", "zone2", "firstLegendary", "heater4", "zone3", "heater5", "zone4", "heater6", "zone5", "heater7", "zone6", "heater8", "zone7", "heater9", "zone8", "heater10", "heater11", "heater12"];
	for (const k of keys) {
		const vals = milestoneTimes(results, k);
		const t = TARGETS.find((x) => x.key === k);
		const med = pct(vals, 0.5);
		log(`| ${t ? t.label : k} | ${fmtT(med)} | ${fmtT(pct(vals, 0.9))} | ${t ? `${fmtT(t.lo)}–${fmtT(t.hi)} ${inWindow(t, med) ? "OK" : "MISS"}` : ""} |`);
	}
	log("");
	log("| Time | Income/s (median) | In collector | Zone | Heater | Pets caught |");
	log("|---|---|---|---|---|---|");
	for (const c of CHECKPOINTS) {
		const sm = results.map((r) => r.samples[c]).filter(Boolean);
		if (sm.length === 0) continue;
		log(`| ${fmtT(c)} | ${fmtN(pct(sm.map((x) => x.income), 0.5))} | ${fmtN(pct(sm.map((x) => x.stored), 0.5))} | ${pct(sm.map((x) => x.zone), 0.5)} | ${pct(sm.map((x) => x.heater), 0.5)} | ${pct(sm.map((x) => x.pets), 0.5)} |`);
	}
	log("");
	const peaks = results.map((r) => r.final.peak);
	const peakMax = Math.max(...peaks);
	const over = results.filter((r) => r.ev.overLimit !== undefined).length;
	const cap = Math.min(COIN_CAP, geo.maxCoins);
	log(`Peak wallet within ${fmtT(HORIZON)}: median ${fmtSci(pct(peaks, 0.5))}, max ${fmtSci(peakMax)}; runs above ${fmtSci(BALANCE_LIMIT)}: ${over}/${results.length}; wallet clamp ${fmtSci(cap)} ${peakMax >= cap ? "REACHED" : "never reached"}.`);
	log("");
	if (peakMax >= cap) fail(`${key}: the wallet clamp was reached`);
	if (key === "f2p" && over > 0) fail(`free profile: ${over} runs above ${fmtSci(BALANCE_LIMIT)}`);
	return { peakMax, over };
}
const f2pPeak = profileSection("f2p", f2p);

// trips, walking and blocks per zone
log("### Trips, walking and blocks per zone (free, medians per run)");
log("");
log("| Zone | Time in zone (target) | Pen trips | Walking | Walking share | Catches | Blocks thawed by class (mean share) |");
log("|---|---|---|---|---|---|---|");
for (let k = 1; k <= D.zones.length; k++) {
	const ins = f2p.map((r) => {
		const a = zoneUnlock(r, k);
		const b = k < D.zones.length ? zoneUnlock(r, k + 1) : undefined;
		return a === undefined ? undefined : (b === undefined ? r.final.t : b) - a;
	});
	const zs = f2p.map((r) => r.zoneStats[k - 1]);
	const shares = {};
	let total = 0;
	for (const z of zs) for (const [c, n] of Object.entries(z.classes)) {
		shares[c] = (shares[c] || 0) + n;
		total += n;
	}
	const cls = D.classes.map((c) => c.id).filter((c) => shares[c]).map((c) => `${c} ${Math.round((100 * shares[c]) / total)} %`).join(", ");
	const tin = pct(ins, 0.5);
	const walk = pct(zs.map((z) => z.walk), 0.5);
	log(`| ${k} ${D.zones[k - 1].id} | ${fmtT(tin)} (${k < D.zones.length ? fmtT(timeInZone(k)) : "open"}) | ${pct(zs.map((z) => z.trips), 0.5)} | ${fmtT(walk)} | ${tin ? Math.round((100 * walk) / tin) : "-"} % | ${pct(zs.map((z) => z.catches), 0.5)} | ${cls || "-"} |`);
}
log("");
log(`Zone 8 is open-ended: its row covers the time from its unlock to the ${fmtT(F2P_HORIZON)} horizon of the free runs (or the last heater).`);
log("");

// longest waits (AC5)
function longestWaits(purchases) {
	const res = {};
	for (let i = 1; i < purchases.length; i++) {
		const a = purchases[i - 1];
		const b = purchases[i];
		const wait = b.t - a.t;
		if (!res[a.zone] || wait > res[a.zone].wait) res[a.zone] = { wait, to: b.kind };
	}
	return res;
}
const label = (kind) => {
	let m = kind.match(/^heater(\d+)$/);
	if (m) return D.heaters[Number(m[1]) - 1].name;
	m = kind.match(/^zone(\d+)$/);
	if (m) return `zone ${m[1]} unlock`;
	m = kind.match(/^(cooling|capacity)(\d+)$/);
	if (m) return `${ROW_LABEL[m[1]]} ${m[2]}`;
	return { boots: "Speed level", net: "Net level", beam: "Beam level", slot: "exhibit slot" }[kind] || kind;
};
const ROW_LABEL = { cooling: "Cooling", capacity: "Overheat Limit" };
function mode(values) {
	const counts = new Map();
	for (const v of values) counts.set(v, (counts.get(v) || 0) + 1);
	let best;
	for (const [v, c] of counts) if (!best || c > best.c) best = { v, c };
	return best ? { value: best.v, share: best.c / values.length } : undefined;
}
const waitsOver = [];
function waitsTable(key, results) {
	log(`### Longest wait between two purchases or unlocks (${PROFILES[key].name.split(" (")[0].toLowerCase()})`);
	log("");
	log("A wait runs from one purchase or unlock (heater, Beam, Speed, Net, slot, zone; joining counts as the first) to the next and belongs to the zone the player is in when it starts. Per run the longest wait in each zone; median and P90 over the runs.");
	log("");
	log("| Zone | Median | P90 | Limit (§3, assumption) | Most often ends with | Over the limit |");
	log("|---|---|---|---|---|---|");
	for (let z = 1; z <= D.zones.length; z++) {
		const per = results.map((r) => longestWaits(r.purchases)[z]).filter(Boolean);
		if (per.length === 0) continue;
		const med = pct(per.map((w) => w.wait), 0.5);
		const ends = mode(per.map((w) => w.to));
		const over = med > WAIT_LIMITS[z - 1];
		if (over && key === "f2p") waitsOver.push(`zone ${z} ${fmtT(med)} (limit ${fmtT(WAIT_LIMITS[z - 1])}, ends with ${label(ends.value)})`);
		log(`| ${z} ${D.zones[z - 1].id} | ${fmtT(med)} | ${fmtT(pct(per.map((w) => w.wait), 0.9))} | ${fmtT(WAIT_LIMITS[z - 1])} | ${label(ends.value)} (${Math.round(ends.share * 100)} %) | ${over ? "**YES**" : "no"} |`);
	}
	log("");
}
waitsTable("f2p", f2p);
log(`Free-profile median waits over their limit: ${waitsOver.length ? waitsOver.join("; ") : "none"}.`);
log("");
// ECO-01-AC2 (research 2026-12-03): zones 1-3 against the 4-minute line, listed for the owner's call
const AC2_LIMIT = 4 * 60;
const ac2Rows = [1, 2, 3].map((z) => {
	const per = f2p.map((r) => longestWaits(r.purchases)[z]).filter(Boolean);
	return { z, med: per.length ? pct(per.map((w) => w.wait), 0.5) : undefined };
});
const ac2Over = ac2Rows.filter((r) => r.med !== undefined && r.med > AC2_LIMIT);
log(`ECO-01-AC2 (zones 1–3, median longest wait, free, ${RUNS} runs): ${ac2Rows.map((r) => `zone ${r.z} ${fmtT(r.med)}`).join(", ")}; over ${fmtT(AC2_LIMIT)}: ${ac2Over.length ? ac2Over.map((r) => `zone ${r.z} ${fmtT(r.med)}`).join(", ") : "none"}. Owner's call on waits over 4 min: accepted for now, prices retuned from playtest data in the polish round (DECISIONS 2026-12-05, spec revision 97, owner answers).`);
log("");

// Spark (AC4)
log("### Spark (R26)");
log("");
const allSum = f2p.reduce((a, r) => a + r.sparkStats.sum, 0);
const allN = f2p.reduce((a, r) => a + r.sparkStats.n, 0);
const meanAll = allSum / allN;
const sparkOk = Math.abs(meanAll - 1.027) <= 0.01;
if (!sparkOk) fail(`mean Spark factor of all catches ${meanAll.toFixed(4)} outside 1.027 ± 0.01`);
log(`Mean factor of all ${allN.toLocaleString("en-US")} free-profile catches: **${meanAll.toFixed(4)}** (table mean ${sparkMean(D.spark).toFixed(4)}; AC4 1.027 ± 0.01: ${sparkOk ? "OK" : "MISS"}).`);
log("");
log("| Zone | Mean factor of the exhibited pets (median run, sampled at each Best pets) | Zone unlocked at, Spark off (rev 55 off) | Spark on (rev 55 off) | Spark on / off |");
log("|---|---|---|---|---|");
for (let k = 1; k <= D.zones.length; k++) {
	const per = f2p.map((r) => {
		const v = r.zoneStats[k - 1].shownSpark;
		return v.length ? v.reduce((a, b) => a + b, 0) / v.length : undefined;
	});
	const off = k === 1 ? 0 : medianOf(liveNowOff, `zone${k}`);
	const on = k === 1 ? 0 : medianOf(f2pOff, `zone${k}`); // rev 55 off, like (d)
	log(`| ${k} ${D.zones[k - 1].id} | ${pct(per, 0.5)?.toFixed(3) ?? "-"} | ${k === 1 ? "start" : fmtT(off)} | ${k === 1 ? "start" : fmtT(on)} | ${k === 1 || !off || !on ? "-" : (on / off).toFixed(3)} |`);
}
log("");

// Power modes, overheats and tool rows (OVH-03-AC6; rev 106 R42-R44, rev 109)
log("### Power modes, overheats and tool rows (R42–R44, OVH-03-AC6)");
log("");
// measured rates of a hand, pooled over the classes of a zone and mode
const ratesOf = (M, zoneId, mode) => {
	let n = 0;
	let over = 0;
	for (const c of D.classes) {
		const x = M.cells.get(`${zoneId}/${c.id}/${mode}`);
		if (x) {
			n += x.n;
			over += x.over;
		}
	}
	return { n, over };
};
const fmtRate = (x) => (x.n ? `${x.over}/${x.n}` : "-");
const nonzero = (M) =>
	[...M.cells.values()]
		.filter((c) => c.over > 0)
		.map((c) => `${c.zone} ${c.cls} ${c.mode} ${c.over}/${c.n}`)
		.join(", ") || "none";
log(`**Measured overheat rates** (\`${RATES_FILE}\`, \`${RATES_COMMAND}\`; ${OHM.perCell} blocks per zone, class and mode, neutral stats, P 1–3). The gated hand is **${HAND}**${HAND === "novice" ? " (the honest mouse plus two one-second sweeps off the lines per layer: the clumsiest honest hand trace_sim measures)" : ""}: ${OHM.over}/${OHM.n} attempts overheat in all its cells. Cells with an overheat: ${nonzero(OHM)}.${OHM_REPORT ? ` Reported next to it, the ${REPORT_HAND} hand: ${OHM_REPORT.over}/${OHM_REPORT.n} (cells with an overheat: ${nonzero(OHM_REPORT)})${OHM_REPORT.over === 0 ? "; it never overheats, so its profile is (g) without overheats and is not run separately" : ""}.` : ""} Small samples: a cell of ${OHM.perCell} blocks with no overheat bounds the true chance only loosely; the playtest checks it.`);
log("");
log(`| Zone | Capacity (serious errors) | ${HAND}: Low | Normal | Overdrive |${OHM_REPORT ? ` ${REPORT_HAND}: Normal | Overdrive |` : ""}`);
log(`|---|---|---|---|---|${OHM_REPORT ? "---|---|" : ""}`);
for (const z of D.zones.slice(1)) {
	const r = ["low", "normal", "overdrive"].map((m) => fmtRate(ratesOf(OHM, z.id, m)));
	const o = OHM_REPORT ? ["normal", "overdrive"].map((m) => fmtRate(ratesOf(OHM_REPORT, z.id, m))) : [];
	log(`| ${z.id} | ${D.overheat.capacity[z.id]} | ${r.join(" | ")} |${o.length ? ` ${o.join(" | ")} |` : ""}`);
}
log("");
// the stat effect on the worst measured cell of the hand (an illustration of the room rule)
const worst = [...OHM.cells.values()].filter((c) => c.over > 0).sort((a, b) => b.over / b.n - a.over / a.n)[0];
if (worst) {
	const capW = D.overheat.capacity[worst.zone];
	const full = { cooling: TOOL.max * TOOL.steps.cooling, limit: TOOL.max * TOOL.steps.capacity };
	const room = (1 + full.limit) / (1 - full.cooling);
	log(`Tool stats on the hand's worst cell (${worst.zone} ${worst.cls} ${worst.mode}, ${worst.over}/${worst.n}): all ${TOOL.max} Cooling and Overheat Limit levels (+${full.cooling * 100} %, +${full.limit * 100} %) widen the room ×${room.toFixed(2)} to ${(capW * room).toFixed(1)} serious errors, where the model gives ${(100 * overheatChance(D, OHM, worst.zone, worst.cls, worst.mode, 1, full)).toFixed(0)} % (from ${((100 * worst.over) / worst.n).toFixed(0)} %).`);
	log("");
}

// per-zone overheat losses of a profile (pooled over runs)
const ohZones = (results) =>
	D.zones.map((_, zi) => {
		const a = { attempts: 0, overheats: 0, lost: 0, farm: 0, od: 0, thaws: 0, saved: 0, runs: 0 };
		for (const r of results) {
			const z = r.zoneStats[zi];
			a.attempts += z.attempts;
			a.overheats += z.overheats;
			a.lost += z.ohLost;
			a.farm += z.farm;
			a.od += z.modes.overdrive || 0;
			a.thaws += Object.values(z.modes).reduce((x, y) => x + y, 0);
			a.saved += z.odSaved;
			if (z.farm > 0) a.runs += 1;
		}
		return a;
	});
const OH_PROFILES = [
	["(g) gated, free", f2p],
	["Overdrive everywhere, free", f2pOdAll],
	["Overdrive everywhere, free, tool rows not bought", f2pOdAllNoRows],
	["(g) gated, all passes", passes],
	["Overdrive everywhere, all passes", passesOdAll],
	...(f2pOtherHand ? [[`(g) gated, free, ${REPORT_HAND} hand`, f2pOtherHand]] : []),
];
const ohStats = new Map(OH_PROFILES.map(([name, rs]) => [name, ohZones(rs)]));
log(`**Modes used and overheat losses per zone of the block** (all runs pooled; free ${fmtT(F2P_HORIZON)}, all passes ${fmtT(HORIZON)}). Overdrive share = thaws in Overdrive; saved = thaw time Overdrive saved against Normal per run that farmed the zone (mean); per 100 = overheats per 100 attempts; per hour = per hour of farm time in the zone (walk and aim, thaw, overheats, catch); lost = seconds per run that farmed the zone (mean); share = lost ÷ farm time.`);
log("");
for (const [name] of OH_PROFILES) {
	const rows = ohStats.get(name);
	log(`*${name}*`);
	log("");
	log("| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |");
	log("|---|---|---|---|---|---|---|---|---|");
	rows.forEach((a, zi) => {
		if (a.thaws === 0) return;
		const per = (x) => (a.runs ? x / a.runs : 0);
		log(`| ${zi + 1} ${D.zones[zi].id} | ${a.thaws} | ${pctS(a.od / a.thaws)} | ${fmtT(per(a.saved))} | ${a.attempts} | ${((100 * a.overheats) / Math.max(1, a.attempts)).toFixed(2)} | ${a.farm > 0 ? ((3600 * a.overheats) / a.farm).toFixed(2) : "-"} | ${fmtT(per(a.lost))} | ${pctS(a.farm > 0 ? a.lost / a.farm : 0)} |`);
	});
	log("");
}
const forgeAll = f2p.reduce((a, r) => ({ warm: a.warm + r.zoneStats[4].warm, forge: a.forge + r.zoneStats[4].forgeThaws }), { warm: 0, forge: 0 });
log(`Warm Forge thaws (free): ${pctS(forgeAll.warm / Math.max(1, forgeAll.forge))} of Forge thaws (the share plus the warm note's one chosen block). The Forge achievement \`forge.overdrive\` (a crack whose last layer burst in Overdrive) is done at the first Overdrive thaw: free median ${fmtT(medianOrNever(f2p.map((r) => r.notesDone["forge.overdrive"])))}.`);
log("");

// tool rows: when each level is bought, and the Tool sink
log("**Tool rows (R44, sink `Tool`).** Median time each level is bought (runs that bought it); a level bought after the next zone's unlock is marked.");
log("");
log(`| Level | Price | Price ÷ next unlock | Opens with | Zone unlocked (median) | ${TOOL.rows.map((r) => ROW_LABEL[r]).join(" | ")} | Runs (both) | After the next zone? |`);
log(`|---|---|---|---|---|${TOOL.rows.map(() => "---").join("|")}|---|---|`);
const toolLate = [];
for (let n = 1; n <= TOOL.max; n++) {
	const L = toolLevel(D, TOOL.rows[0], n - 1);
	const zoneAt = L.zone === 0 ? 0 : medianOf(f2p, `zone${L.zone + 1}`);
	const nextAt = L.zone + 2 <= D.zones.length ? medianOf(f2p, `zone${L.zone + 2}`) : undefined;
	const nextPrice = L.zone + 1 < D.zones.length ? D.zones[L.zone + 1].unlock : D.zones[L.zone].unlock * D.notes.lastStep;
	const meds = TOOL.rows.map((r) => medianOrNever(f2p.map((x) => x.ev[`${r}${n}`])));
	const all = f2p.filter((x) => TOOL.rows.every((r) => x.ev[`${r}${n}`] !== undefined)).length;
	const late = meds.some((m) => m === undefined || (nextAt !== undefined && m > nextAt));
	if (late) toolLate.push(`level ${n}`);
	log(`| ${n} | ${fmtN(L.price)} | ${pctS(L.price / nextPrice)} | ${D.zones[L.zone].id} | ${fmtT(zoneAt)} | ${meds.map(fmtT).join(" | ")} | ${all}/${f2p.length} | ${late ? "**YES**" : "no"} |`);
}
log("");
// Coins spent per sink: by run time (`until`) or while the player was in zone `zone` (1-based)
const spentOf = (r, keep) => {
	const by = {};
	for (const p of r.purchases) if (p.price && keep(p)) by[p.sink] = (by[p.sink] || 0) + p.price;
	return by;
};
const sinkShare = (results, keep) => {
	const tot = {};
	for (const r of results) for (const [k, v] of Object.entries(spentOf(r, keep))) tot[k] = (tot[k] || 0) + v;
	const all = Object.values(tot).reduce((a, b) => a + b, 0);
	const perRun = results.map((r) => {
		const by = spentOf(r, keep);
		const sum = Object.values(by).reduce((a, b) => a + b, 0);
		return sum > 0 ? (by.Tool || 0) / sum : undefined;
	});
	return { tot, all, share: all > 0 ? (tot.Tool || 0) / all : 0, median: pct(perRun, 0.5) };
};
const SINKS = [...new Set(Object.values(SINK_OF))];
const byTime = (t) => (p) => p.t <= t;
const sinkRows = [
	[`Free, ${fmtT(F2P_HORIZON)}`, sinkShare(f2p, byTime(Infinity))],
	[`Free, first ${fmtT(HORIZON)}`, sinkShare(f2p, byTime(HORIZON))],
	[`All passes, ${fmtT(HORIZON)}`, sinkShare(passes, byTime(Infinity))],
];
log("Coins spent per sink (all runs pooled; median run: the Tool share of each run's own spending). Late heaters dominate the totals, so the share is also given per zone (Coins spent from that zone's unlock, the unlock included, to the next) and by play time.");
log("");
log("| Profile | Tool share (pooled) | Median run | " + SINKS.join(" | ") + " |");
log("|---|---|---|" + SINKS.map(() => "---").join("|") + "|");
for (const [name, x] of sinkRows) log(`| ${name} | **${pctS(x.share)}** | ${pctS(x.median)} | ${SINKS.map((k) => pctS((x.tot[k] || 0) / x.all)).join(" | ")} |`);
log("");
log(`| Tool share of the Coins spent | ${D.zones.map((z, i) => `in ${i + 1} ${z.id}`).join(" | ")} | by 1 h | by 4 h | by 8 h |`);
log(`|---|${D.zones.map(() => "---").join("|")}|---|---|---|`);
for (const [name, rs] of [["Free (g)", f2p], ["All passes (g)", passes]]) {
	const zones = D.zones.map((_, i) => pctS(sinkShare(rs, (p) => p.zone === i + 1).share));
	const times = [3600, 4 * 3600, 8 * 3600].map((t) => pctS(sinkShare(rs, byTime(t)).share));
	log(`| ${name} | ${zones.join(" | ")} | ${times.join(" | ")} |`);
}
log("");
log(`Tool levels bought after the next zone's unlock: ${toolLate.length ? toolLate.join(", ") : "none"}.`);
log("");

// zone times with and without the rev 106 systems
log("**Zone times with the rev 106 systems (free, medians; reported, the gate is (g)).**");
log("");
const ZT = [
	["**(g) gated**", f2p],
	["Rev 106 off (modes only)", f2pNoOvh],
	["Tool rows not bought", f2pNoRows],
	["Normal only", f2pNormal],
	["Overdrive everywhere", f2pOdAll],
	["Overdrive everywhere, rows not bought", f2pOdAllNoRows],
	...(f2pOtherHand ? [[`${REPORT_HAND} hand`, f2pOtherHand]] : []),
	["All passes (g)", passes],
	["All passes, Overdrive everywhere", passesOdAll],
];
log(`| Milestone | Window | ${ZT.map((x) => x[0]).join(" | ")} |`);
log(`|---|---|${ZT.map(() => "---").join("|")}|`);
for (const k of sideKeys) {
	const t = TARGETS.find((x) => x.key === k);
	const cells = ZT.map(([name, rs], i) => {
		const m = medianOf(rs, k);
		const mark = !name.startsWith("All") && !inWindow(t, m) ? " ✗" : "";
		return i === 0 ? `**${fmtT(m)}${mark}**` : `${fmtT(m)}${mark}`;
	});
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | ${cells.join(" | ")} |`);
}
log("");
log("Same seeds in every column. Rev 106 off: the modes (Overdrive on Small and Medium from the Forge) without overheats or tool rows. Normal only and Overdrive everywhere keep the overheats and rows. ✗ = a free median outside its window (reported, not gated).");
log("");

// Field Notes (AC5)
log("### Field Notes (R28)");
log("");
log(`Minutes from joining and from the note's zone unlock (median over runs; a run that never finishes it within ${fmtT(F2P_HORIZON)} counts as later than all). Limit: ${NOTE_LIMIT} × the zone's time-in-zone target, from its unlock; a note over it fails \`--check\` (coordinator 2026-12-04). Reward: ${D.notes.share * 100} % of the next zone's unlock price (the Sanctuary: its own × ${D.notes.lastStep}), 2 significant digits.`);
log("");
log("| Note | Modelled | From join | From zone unlock | Limit | Runs done | Over the limit |");
log("|---|---|---|---|---|---|---|");
const notesOver = [];
for (const n of NOTES) {
	if (n.kind === "none" || n.kind === "evolve") {
		log(`| ${D.zones[n.zone].id}: ${n.text} | no (${n.why ?? "reference profile does not merge"}) | | | | | |`);
		continue;
	}
	const fromJoin = f2p.map((r) => r.notesDone[n.id]);
	const fromZone = f2p.map((r) => {
		const d = r.notesDone[n.id];
		const z = zoneUnlock(r, n.zone + 1);
		return d === undefined || z === undefined ? undefined : d - z;
	});
	const limit = NOTE_LIMIT * timeInZone(n.zone + 1);
	const mz = medianOrNever(fromZone);
	const over = mz === undefined || mz > limit;
	if (over) notesOver.push(`${D.zones[n.zone].id}: ${n.text} (${fmtT(mz)} after the unlock, limit ${fmtT(limit)})`);
	if (over) fail(`Field Note ${n.id} done ${fmtT(mz)} after its zone unlock (limit ${fmtT(limit)})`);
	log(`| ${D.zones[n.zone].id}: ${n.text} | yes | ${fmtT(medianOrNever(fromJoin))} | ${fmtT(mz)} | ${fmtT(limit)} | ${fromJoin.filter((x) => x !== undefined).length}/${f2p.length} | ${over ? "**YES**" : "no"} |`);
}
log("");
const notesCoinsShare = D.zones.map((_, i) => pct(f2p.map((r) => r.zoneStats[i].notesCoins), 0.5));
log(`Notes over their limit: ${notesOver.length ? notesOver.join("; ") : "none"}.`);
log("");
log(`Coins from notes per zone (median run, paid while in that zone): ${notesCoinsShare.map((c, i) => `${D.zones[i].id} ${fmtN(c)}`).join(", ")}.`);
log("");

// Rev 111 (ACH-01-AC4): the Field Notes are the 36 Coins-paying zone achievements (same ids and Coins);
// the achievement and Bestiary Income Rush grants are modelled in (f) and (g) at their goal's moment.
log("### Achievements (R28, rev 111)");
log("");
const achCoins = D.zones.map((_, i) => NOTES.filter((n) => n.zone === i).length * notesReward(D, i));
const boostCoins = D.zones.map((_, i) => pct(f2p.map((r) => r.zoneStats[i].boostCoins), 0.5));
const rushTimes = Object.keys(RUSH_GRANTS).map((id) => `${id} ${RUSH_GRANTS[id]} min at ${fmtT(medianOrNever(f2p.map((r) => r.rushAt[id])))} (${f2p.filter((r) => r.rushAt[id] !== undefined).length}/${f2p.length} runs)`);
log(`Income Rush grants (x2 exhibit income, boosts.incomeUntil; Full Gallery at 10 pets on show, Pack Leader at the 5th follow slot (spec rev 168: Week of Thaws went with the daily reward); rev 151: each zone's found12, Deep Research and the 140-found milestone, which gave Embers), median time in (g): ${rushTimes.join("; ")}.`);
log("");
log("| Zone | Achievement Coins (catalogue, unchanged from the Field Notes) | Income Rush extra Coins (median run, accrued in that zone) |");
log("|---|---|---|");
for (let i = 0; i < D.zones.length; i++) log(`| ${D.zones[i].id} | ${fmtN(achCoins[i])} | ${fmtN(boostCoins[i])} |`);
log("");

// ---------------------------------------------------------------------------------------------------
// ECO-03: the rev 55 / 60 pet meta (talents, huddles, follower skills, rare rest, follow slots)

const KIND_LABEL = { income: "Income", thaw: "Thaw speed", catch: "Catch speed", coins: "Catch Coins", collector: "Collector", heat: "Heat", cooling: "Cooling", capacity: "Overheat limit", emergency: "Emergency cooling", mastery: "Overdrive mastery" };
const SKILL_LABEL = { magnet: "Magnet", hearth: "Hearth", sureFoot: "Sure-foot", wideNet: "Wide net", steady: "Steady", keenNose: "Keen nose", frostAura: "Frost aura" };
const signed = (x) => (x === undefined ? "-" : `${x < 0 ? "−" : "+"}${fmtN(Math.abs(x))}`);
log("## Pet meta (ECO-03, spec rev 55 R35–R38, rev 60 R40)");
log("");
log(`Catalogues read from the Luau config (no copied tables): ${cat.species.length} species (${cat.species.filter((x) => x.rarity >= 3).length} Epic or rarer = ${cat.talents.size} talents + ${cat.skillOf.size} skill species), ${cat.huddles.length} huddles (\`Config/Pets\`, \`Config/Talents\`, \`Config/Abilities\`, \`server/PetMeta/Huddles\`). Numbers from EconomyData \`talents\`, \`huddles\`, \`skills\`, \`rare\`, \`follow\`.`);
log("");
log("**Model (rev 55 on).**");
log("");
log("- *Species:* a prize's species is drawn as IceLogic.rollClass does: the class's tier weights restricted to the zone's mix and to tiers the zone has species of, the rolled tier moved to the nearest tier with a species the class may hold (`minBlock`; the more common on a tie), the species equally likely inside it. Its own random stream, so class, rarity roll, size, variant and Spark use the same stream as the rev 55 off columns. Species eligibility includes time and weather at spawn. Initial fields fill in clear daylight.");
log(`- *Rare rest (R35):* per zone on the 30-prize field: resting Legendary-or-rarer tiers weigh 0 and fitTier skips them; a Legendary-or-rarer spawn starts the shared rest (${D.rare.sharedMinutes.join("–")} min) and its own tier's rest (Mythic ${D.rare.own.mythic.join("–")}, Celestial ${D.rare.own.celestial.join("–")}, Transcendent ${D.rare.own.transcendent.join("–")}, Divine ${D.rare.own.divine.join("–")} min). Clocks start resting (shared ${D.rare.startShared.join("–")} min, each tier 0 to its minimum), and a zone's first fill holds no Legendary-or-rarer block.`);
log(`- *Talents (R36):* step × rarity units × star factor (every modelled pet is ★1), counted once per species on show; per kind talents and active huddles add up and are capped (Income +${D.talents.caps.income * 100} %, Thaw +${D.talents.caps.thaw * 100} %, Catch +${D.talents.caps.catch * 100} %, Coins +${D.talents.caps.coins * 100} %, Collector +${D.talents.caps.collector} min). Income multiplies exhibit income and Catch Coins multiplies catch rewards, both after the coin multiplier (the ×6 cap); Collector raises the 60 min cap (to at most ${60 + D.talents.caps.collector} min); Catch speed divides the ring time; Thaw speed divides the R14 work by (1 + thaw), which is the same thaw time as rev 69's narrower trace lines (no ×40 cap applies to it).`);
log("- *Show best (R36, ExhibitAuto):* on every pen visit: keep every pet on show whose talent counts; Income talents, largest first, replace the lowest-income pet on show that is not kept while steady income rises (stop at the first that does not); fill the rest by income. Then the modelled player places Thaw and Catch talents with Base when the throughput estimate beats the income of the weakest earner they displace. *Throughput estimate (assumption):* Coins per second from catches only, a time average over about the last 30 min of play (walking included), scaled by how much the bonus shortens the block cycle (thaw and ring smoothed over the last blocks); finding better pets sooner is not valued, so it is conservative.");
log(`- *Followers (R38, R40, rev 60):* the first caught pet follows (rev 63). Follow slots ${D.follow.free + 1}–${D.follow.max} cost ${D.follow.prices.map(fmtN).join(", ")} and open with ${D.follow.zones.join(", ")}; each is bought once its zone is unlocked under the exhibit slot rule (a minor purchase, trip allowed, the same saving rule). Skills fill the slots in the order ${SKILL_PREFERENCE.map((x) => SKILL_LABEL[x]).join(", ")}, one pet per skill (the strongest), each only when its estimated gain beats what it costs on show; a complete huddle follows when its value beats its cost and the skills it displaces, best net first (rev 118: an Income huddle's value is its bonus on the exhibit income left once its members follow, the baseline of its cost; before, two Income huddles swapped places on every pen visit). *Cost (assumption):* the exhibit income the set of followers takes away (the best \`slots\` incomes of all other pets with and without the set, every member priced together, the cheapest copy of each species) plus a counting talent it removes. The first pet keeps following until the plan needs its slot. A follower is never on show. Followers are re-planned on each pen visit and when a new species is found.`);
log(`- *Skills:* Magnet pays the collector into the wallet every 12 ÷ s min (at least ${D.skills.magnet.minMinutes} min) wherever the player is, and the player then presses Show best from the Pets panel (assumption). Hearth (owner only, solo) divides the thaw work by (1 + ${D.skills.hearth.thawStep} × s). Sure-foot multiplies walk speed (+${D.skills.sureFoot.walkStep * 100} % × s, cap ${D.skills.sureFoot.walkCap * 100} %). *Wide net (assumption):* half of its radius gain becomes ring time (ring ÷ (1 + 0.5 × radius gain)). *Steady (assumption):* the owner loses the net for one 2 s gap per 10 s of ring; outside the net the ring drains 10 %/s after a 1 s grace, Steady drains × its factor after its grace. *Keen nose:* the player takes the rarest thawable block of the zone (then the best score); the model already sees all 30 prizes, so it only changes the choice towards rarity.`);
log("- *Crowds (AC2):* free players joining at random times in the server's first 2 h, each playing 8 h of active time; they share each zone's 30 prizes (a taken block is skipped until it cracks, then its slot rerolls) and its rest clocks, and the player whose clock is earliest moves next (first come). Simplifications: one block cycle with its walks and trips is one move; no co-thaw help, no Hearth on others, no Keen nose marks for others.");
log("");

// zone times: rev 55 off / on, follow purchases off / on, Show best prune variant
log("### Zone times: rev 55 off and on, follow slot purchases off and on (free, medians)");
log("");
log("| Milestone | Window | Rev 55 off (e) | **Rev 55 on (g)** | Rev 55 on, follow slots not bought | Rev 55 on, player takes off stale talents (variant) |");
log("|---|---|---|---|---|---|");
for (const k of ["zone2", "zone3", "zone4", "zone5", "zone6", "zone7", "zone8", "firstEpic", "firstLegendary"]) {
	const t = TARGETS.find((x) => x.key === k);
	const cells = [f2pOff, f2p, f2pNoFollow, f2pPrune].map((rs) => medianOf(rs, k));
	log(`| ${t ? t.label : k} | ${t ? `${fmtT(t.lo)}–${fmtT(t.hi)}` : "–"} | ${fmtT(cells[0])} | **${fmtT(cells[1])}** | ${fmtT(cells[2])} | ${fmtT(cells[3])} |`);
}
log("");
log("Same seeds in every column. (e) predates rev 106 (no overheats, no tool rows); the other columns have them. The last column is a report variant, not the spec: before Show best the player takes off a counting talent pet whose estimated gain is below the income of the best pet it keeps off show (R36 Show best keeps every counting talent forever, see the stale slots below).");
log("");

// follow slots
log("### Follow slots (rev 60)");
log("");
log("| Slot | Price | Opens with | Zone unlocked (median) | Bought (median) | P90 | Runs that bought it | After the next zone's unlock? |");
log("|---|---|---|---|---|---|---|---|");
const followLate = [];
for (let n = D.follow.free + 1; n <= D.follow.max; n++) {
	const fs = followSlot(D, n);
	const times = f2p.map((r) => r.meta.followAt[n]);
	const med = medianOrNever(times);
	const zoneAt = medianOf(f2p, `zone${fs.zone + 1}`);
	const nextAt = fs.zone + 2 <= D.zones.length ? medianOf(f2p, `zone${fs.zone + 2}`) : undefined;
	const late = med === undefined || (nextAt !== undefined && med > nextAt);
	if (late) followLate.push(`slot ${n}`);
	log(`| ${n} | ${fmtN(fs.price)} | ${D.zones[fs.zone].id} | ${fmtT(zoneAt)} | ${fmtT(med)} | ${fmtT(pct(times.map((x) => (x === undefined ? Infinity : x)), 0.9))} | ${times.filter((x) => x !== undefined).length}/${f2p.length} | ${late ? "**YES**" : "no"} |`);
}
log("");
log(`Follow slots bought after the next zone's unlock (the player left the slot's zone without it): ${followLate.length ? followLate.join(", ") : "none"}.`);
log("");
const everSkill = Object.fromEntries(SKILL_PREFERENCE.map((id) => [id, f2p.filter((r) => r.meta.skillsUsed.includes(id)).length]));
const everHuddle = cat.huddles.map((h) => ({ h, n: f2p.filter((r) => r.meta.huddlesActive.includes(h.id)).length })).filter((x) => x.n > 0);
log(`Runs that ever followed a skill (of ${f2p.length}, ${fmtT(F2P_HORIZON)}): ${SKILL_PREFERENCE.map((id) => `${SKILL_LABEL[id]} ${everSkill[id]}`).join(", ")}. Huddles ever active: ${everHuddle.length ? everHuddle.map((x) => `${x.h.name} (${KIND_LABEL[x.h.kind]}, ${huddleUnits(D, cat, x.h)} units) ${x.n}`).join(", ") : "none"}. Species found by ${fmtT(F2P_HORIZON)}: median ${pct(f2p.map((r) => r.meta.found), 0.5)} of ${cat.species.length}.`);
log("");

// talents and huddles in steady income, stale slots
log("### Talents and huddles at each checkpoint (free, medians)");
log("");
log("| Time | Income bonus | Its share of steady income | Thaw | Catch | Coins | Collector | Heat (pets) | Heat bonus (with research, rev 90) | Active huddles | Followers | Pets on show kept for a counting talent | Their share of exhibit income |");
log("|---|---|---|---|---|---|---|---|---|---|---|---|---|");
for (const c of CHECKPOINTS) {
	const m = f2p.map((r) => r.samples[c]?.meta).filter(Boolean);
	if (m.length === 0) continue;
	const md = (f) => pct(m.map(f), 0.5);
	log(`| ${fmtT(c)} | +${pctS(md((x) => x.totals.income))} | ${pctS(md((x) => x.incomeShare))} | +${pctS(md((x) => x.totals.thaw))} | +${pctS(md((x) => x.totals.catch))} | +${pctS(md((x) => x.totals.coins))} | +${md((x) => x.totals.collector)} min | +${pctS(md((x) => x.totals.heat || 0))} | +${pctS(pct(f2p.map((r) => r.samples[c]?.heatBonus).filter((x) => x !== undefined), 0.5))} | ${md((x) => x.active)} | ${md((x) => x.followers)} | ${md((x) => x.kept)} of ${md((x) => x.slots)} | ${pctS(md((x) => x.keptShare))} |`);
}
log("");
const stale8 = f2p.map((r) => r.samples[8 * 3600]?.meta).filter(Boolean);
const staleCount = (m) => {
	const top = Math.max(...m.shown.map((p) => p.income));
	return m.shown.filter((p) => p.kept && p.income < 0.01 * top).length;
};
log(`Stale slots at 8 h: Show best step 1 keeps every pet whose talent counts, so a talent pet put on show in an early zone (by the income fill or by Base) stays there for good. Median pets on show at 8 h that are kept and earn under 1 % of the best pet on show: **${pct(stale8.map(staleCount), 0.5)}** (P90 ${pct(stale8.map(staleCount), 0.9)}) of ${pct(stale8.map((m) => m.slots), 0.5)} slots.`);
log("");

// AC3 / G5
log("### Worth a slot (AC3, G5)");
log("");
log("A Legendary ★1 pet (normal, Spark ×1) with each kind's talent swapped in. *Weakest pet on show* (the AC wording) may be a kept talent pet, whose own talent is then lost too; *weakest earner* is the lowest-income pet on show that is not kept (Show best step 3). Gain: Income = the steady income change before the slot's cost; Thaw, Catch, Coins, Collector = the throughput estimate (Coins/s from catches). Cost: the income and talent the swap gives up. Medians over the runs with a full exhibit.");
log("");
log("| Time | Pet | Swapped for | Income | Thaw speed | Catch speed | Catch Coins | Collector | Heat | Slot cost |");
log("|---|---|---|---|---|---|---|---|---|---|");
const AC3_KINDS = ["income", "thaw", "catch", "coins", "collector", "heat"];
const ac3At = (c, which) => f2p.map((r) => r.samples[c]?.meta?.ac3?.[which]).filter(Boolean);
for (const c of [3600, 4 * 3600, 8 * 3600]) {
	for (const [which, pet, vs] of [
		["birch", "Birch Legendary", "weakest pet on show"],
		["birchEarner", "Birch Legendary", "weakest earner"],
		["zone", "farm-zone Legendary", "weakest pet on show"],
	]) {
		const rows = ac3At(c, which);
		if (rows.length === 0) continue;
		const cells = AC3_KINDS.map((k) => `${fmtN(pct(rows.map((x) => x[k].gain), 0.5))} (net ${signed(pct(rows.map((x) => x[k].net), 0.5))})`);
		log(`| ${fmtT(c)} | ${pet} | ${vs} | ${cells.join(" | ")} | ${signed(pct(rows.map((x) => x.income.cost), 0.5))} |`);
	}
}
log("");
const g5rows = ac3At(8 * 3600, "birch");
const g5net = pct(g5rows.map((x) => x.income.net), 0.5);
const g5ok = g5net !== undefined && g5net > 0;
if (!g5ok) fail(`G5: at 8 h a Birch Legendary ★1 Income talent swapped in for the weakest pet on show changes steady income by ${signed(g5net)} (median)`);
const g5earner = pct(ac3At(8 * 3600, "birchEarner").map((x) => x.income.net), 0.5);
const g5ips = pct(f2p.map((r) => r.samples[8 * 3600]?.income), 0.5);
log(`**G5:** at 8 h the Birch Legendary ★1 Income talent (+${(talentValue(D, "income", LEGENDARY) * 100).toFixed(0)} %) for the weakest pet on show changes steady income by **${signed(g5net)}/s** (median; ${g5rows.filter((x) => x.income.net > 0).length}/${g5rows.length} runs rise) — ${g5ok ? "OK" : "MISS"}. For the weakest earner that is not kept: ${signed(g5earner)}/s (${pctS(g5earner / g5ips)} of the median income), reported.`);
const neverEarns = AC3_KINDS.filter((k) => !(pct(g5rows.map((x) => x[k].net), 0.5) > 0));
const neverEarner = AC3_KINDS.filter((k) => !(pct(ac3At(8 * 3600, "birchEarner").map((x) => x[k].net), 0.5) > 0));
log("");
log(`Kinds whose Birch Legendary talent does not earn its slot at 8 h: against the weakest pet on show: ${neverEarns.length ? neverEarns.map((k) => KIND_LABEL[k]).join(", ") : "none"}; against the weakest earner: ${neverEarner.length ? neverEarner.map((k) => KIND_LABEL[k]).join(", ") : "none"}.`);
log("");

// Magnet and Keen nose
log("### Magnet and Keen nose (free)");
log("");
const pairs = f2p.map((r, i) => ({ on: r, off: f2pNoMagnet[i] })).filter((x) => x.on.meta.magnetPays > 0);
const walkSaved = pairs.map((x) => x.off.meta.penWalk - x.on.meta.penWalk);
const tripsSaved = pairs.map((x) => x.off.zoneStats.reduce((a, z) => a + z.trips, 0) - x.on.zoneStats.reduce((a, z) => a + z.trips, 0));
const magnetHours = pairs.map((x) => x.on.meta.magnetTime / 3600);
const savedPerHour = pairs.map((x, i) => (magnetHours[i] > 0 ? walkSaved[i] / magnetHours[i] : undefined));
log(`Magnet followed in ${pairs.length}/${f2p.length} runs (there: median ${fmtT(pct(magnetHours.map((h) => h * 3600), 0.5))} with Magnet following and ${pct(pairs.map((x) => x.on.meta.magnetPays), 0.5) ?? 0} payouts per run, ${fmtT(F2P_HORIZON)} runs). Walking to and from the pen saved against the same seed with Magnet's effect off (paired): median **${fmtT(pct(walkSaved, 0.5))}** per run (P90 ${fmtT(pct(walkSaved, 0.9))}), ${pct(tripsSaved, 0.5) ?? 0} pen trips, ${fmtT(pct(savedPerHour, 0.5))} per hour of Magnet. The runs diverge once Magnet follows, so the pair also carries what the player did differently afterwards.`);
log("");
const keenPairs = f2p.map((r, i) => ({ on: r, off: f2pNoKeen[i] })).filter((x) => x.on.meta.skillsUsed.includes("keenNose"));
const legOf = (r) => r.zoneStats.reduce((a, z) => a + z.legendary, 0);
log(`Keen nose followed in ${keenPairs.length}/${f2p.length} runs. What it adds there (same seed, Keen nose's choice off): Legendary-or-rarer catches per run ${pct(keenPairs.map((x) => legOf(x.on)), 0.5) ?? "-"} with, ${pct(keenPairs.map((x) => legOf(x.off)), 0.5) ?? "-"} without (medians); zone 8 at ${fmtT(medianOf(keenPairs.map((x) => x.on), "zone8"))} with, ${fmtT(medianOf(keenPairs.map((x) => x.off), "zone8"))} without. The model already sees all 30 prizes, so Keen nose only turns the choice towards rarity; its marking value to a player who does not see every block is not modelled.`);
log("");

// Legendary+ per hour per zone (solo) and crowds
const legPerHour = (results) =>
	D.zones.map((_, zi) => {
		let n = 0;
		let farm = 0;
		for (const r of results) {
			n += r.zoneStats[zi].legendary;
			farm += r.zoneStats[zi].farm;
		}
		return farm > 0 ? (3600 * n) / farm : undefined;
	});
log("### Legendary-or-rarer catches per hour of play in each zone");
log("");
log(`Catches of Legendary or rarer per hour spent thawing and catching in that zone (all runs pooled). Solo: the free profile alone on its server (${fmtT(F2P_HORIZON)}). Rev 55 off rolls the tier only (no fitTier, no rests).`);
log("");
log(`| Run | ${D.zones.map((z) => z.id).join(" | ")} |`);
log(`|---|${D.zones.map(() => "---").join("|")}|`);
log(`| Solo, rev 55 off | ${legPerHour(f2pOff).map((x) => (x === undefined ? "-" : x.toFixed(2))).join(" | ")} |`);
log(`| Solo, rev 55 on | ${legPerHour(f2p).map((x) => (x === undefined ? "-" : x.toFixed(2))).join(" | ")} |`);
const CROWDS = [1, 8, 16, 20]; // spec rev 112: MaxPlayers 16, 20 a stress case (were 1, 6, 10, 12)
const CROWD_PLAY = 8 * 3600;
const crowdRows = [];
for (const n of CROWDS) {
	const players = [];
	for (let i = 0; i < RUNS; i++) players.push(...simulateServer(D, geo, 1000 + i, n, PROFILES.f2p, CROWD_PLAY, { meta: META, ...OVH }).players);
	const firsts = players.map((p) => (p.ev.firstLegendary === undefined ? Infinity : p.ev.firstLegendary));
	crowdRows.push({ n, players: players.length, med: medianOrNever(firsts), p90: pct(firsts, 0.9), got: firsts.filter((x) => x !== Infinity).length });
	log(`| Crowd of ${n} | ${legPerHour(players).map((x) => (x === undefined ? "-" : x.toFixed(2))).join(" | ")} |`);
}
log("");
log(`### Crowds (AC2): active time to the first Legendary-or-rarer catch`);
log("");
log(`${RUNS} servers per crowd; every player plays ${fmtT(CROWD_PLAY)} of active time from its join (joins uniform in the first 2 h). No gate (rev 56: no bad-luck protection). MaxPlayers is 16 (spec rev 112); 20 is a stress case. Zone block slots are not crowded here (every slot rerolls at once and nobody walks between blocks): the per-player block rate in a crowded zone is in tools/sim/crowd_sim.mjs.`);
log("");
log("| Players | Player runs | Median | P90 | Players with one within 8 h |");
log("|---|---|---|---|---|");
for (const r of crowdRows) log(`| ${r.n} | ${r.players} | ${fmtT(r.med)} | ${fmtT(r.p90)} | ${r.got} (${pctS(r.got / r.players)}) |`);
log("");

// G4
log("### G4: balances with the income factor at ×24");
log("");
const walletCap = Math.min(COIN_CAP, geo.maxCoins);
const stressPeak = Math.max(...stress.map((r) => r.final.peak));
const stressStored = Math.max(...stress.map((r) => r.peakStored));
const f2pStored = Math.max(...f2p.map((r) => r.peakStored));
const passStored = Math.max(...passes.map((r) => r.peakStored));
// a run that bought everything stops; a player who keeps playing to the horizon keeps earning
const extrapolate = (r) => r.final.coins + r.final.stored + (r.finalIncome + r.finalCatchRate) * Math.max(0, HORIZON - r.final.t);
const stressExtra = Math.max(...stress.map(extrapolate));
const g4ok = stressPeak < walletCap && stressStored < walletCap && f2pStored < walletCap && passStored < walletCap && stressExtra < walletCap;
if (!g4ok) fail(`G4: a balance reached the wallet clamp ${fmtSci(walletCap)} (x24 wallet ${fmtSci(stressPeak)}, collector ${fmtSci(stressStored)}, kept playing to ${fmtT(HORIZON)} ${fmtSci(stressExtra)})`);
log(`${PROFILES.x24.name}: coin multiplier ×6 with Income Rush ×2 on exhibits only, Income bonus held at its +${D.talents.caps.income * 100} % cap, all-pass thaw and slots, ${stress.length} runs of ${fmtT(HORIZON)}. Highest wallet **${fmtSci(stressPeak)}**, highest collector **${fmtSci(stressStored)}** (free ${fmtSci(f2pStored)}, all passes ${fmtSci(passStored)}); limit: the wallet clamp ${fmtSci(walletCap)} (2^53 − 1, below the 1e18 Coins cap). A run that has bought everything stops; if that player kept playing to ${fmtT(HORIZON)} at its last income and catch rate, the highest wallet would be **${fmtSci(stressExtra)}** — ${g4ok ? "OK" : "MISS"}. Zone 8 at ${fmtT(medianOf(stress, "zone8"))}, the last heater at ${fmtT(medianOf(stress, `heater${D.heaters.length}`))} (medians); the model stops buying when everything is bought.`);
log("");

// All passes
profileSection("allPasses", passes);
log("### All passes vs free (medians)");
log("");
log("| Milestone | Free | All passes | All passes / free |");
log("|---|---|---|---|");
for (const k of ["heater2", "zone2", "zone3", "zone4", "zone5", "zone6", "zone7", "zone8"]) {
	const a = medianOf(f2p, k);
	const b = medianOf(passes, k);
	log(`| ${TARGETS.find((t) => t.key === k).label} | ${fmtT(a)} | ${fmtT(b)} | ${a && b ? (b / a).toFixed(2) : "-"} |`);
}
log("");
log("The §3 assumption is about half the free time; the rev 11 owner question (cap the pass speed-up at 1.5×) is still open.");
log("");
waitsTable("allPasses", passes);

// ---------------------------------------------------------------------------------------------------
// Heat (spec rev 90, R18): sources, caps, class opening times, heater skips (G6)

log("## Heat (spec rev 90, R18)");
log("");
const HEAT = D.heat;
const heaterFor = (need, bonus) => D.heaters.findIndex((h) => Math.floor(h.heat * (1 + bonus) + 1e-6) >= need);
log(`Heat = floor(heater heat × (1 + bonus)); bonus = min(${HEAT.cap * 100} %, Heat talents and huddles (pets, at most ${D.talents.caps.heat * 100} %) + ${HEAT.research * 100} % per Bestiary research level). A block needs zone heat × its class need (${D.classes.map((c) => `${c.id} ${c.need}`).join(", ")}) and thaws in its class time at zone heat × its class heat (${D.classes.map((c) => `${c.id} ${c.heat}`).join(", ")}).`);
log("");
// G6 static: no bonus up to the cap opens a zone without its heater; every class opens at most one
// heater early; without a bonus every class needs the same heater as before rev 90 (need = class heat)
const g6 = [];
log("| Zone | Class | Needs (Heat) | Heater without bonus | Heater at the cap | Rev 89 heater |");
log("|---|---|---|---|---|---|");
D.zones.forEach((zone, zi) => {
	for (const cls of D.classes) {
		const cap = zone.spawnCaps && zone.spawnCaps[cls.id] !== undefined ? zone.spawnCaps[cls.id] : cls.spawnCap;
		if (cap === 0) continue;
		const need = zone.heat * cls.need;
		const plain = heaterFor(need, 0);
		const capped = heaterFor(need, HEAT.cap);
		const rev89 = heaterFor(zone.heat * cls.heat, 0);
		const name = (i) => (i < 0 ? "none" : `${i + 1} ${D.heaters[i].name}`);
		log(`| ${zi + 1} ${zone.id} | ${cls.id} | ${fmtN(need)} | ${name(plain)} | ${name(capped)} | ${name(rev89)} |`);
		if (plain !== rev89) g6.push(`${zone.id} ${cls.id}: needs heater ${plain + 1} without a bonus, rev 89 needed ${rev89 + 1}`);
		if (plain >= 0 && capped >= 0 && plain - capped > 1) g6.push(`${zone.id} ${cls.id}: the cap opens it ${plain - capped} heaters early`);
		if (cls.id === D.classes[0].id && capped !== zi) g6.push(`${zone.id} small: opens with heater ${capped + 1} at the cap (its own heater is ${zi + 1}: a heater skipped)`);
	}
});
log("");
// G6 dynamic: the free player never thaws in a zone without its heater, and buys the heater of every
// zone it unlocks
const skipped = f2p.reduce((a, r) => a + r.heatStats.skipped, 0);
const early = f2p.reduce((a, r) => a + r.heatStats.early, 0);
const heatCatches = f2p.reduce((a, r) => a + r.heatStats.catches, 0);
if (skipped > 0) g6.push(`${skipped} free catches in a zone without its heater`);
for (const r of f2p) {
	for (let k = 2; k <= D.zones.length; k++) {
		if (r.ev[`zone${k}`] !== undefined && r.opens[`${D.zones[k - 1].id}:small`] !== undefined && r.ev[`heater${k}`] === undefined) {
			g6.push(`a free run thawed zone ${k} without heater ${k}`);
			break;
		}
	}
}
for (const g of g6) fail(`G6: ${g}`);
log(`**G6 (heater kept):** ${g6.length ? `MISS: ${g6.join("; ")}` : "OK"}: at the ${HEAT.cap * 100} % cap no zone opens without its own heater (heater k-1 × ${1 + HEAT.cap} stays under zone k's Small need) and no class opens more than one heater early; without a bonus every class needs its rev 89 heater; ${RUNS} free runs: ${skipped} catches in a zone without its heater, ${pctS(early / heatCatches)} of catches were of a class the bonus opened early.`);
log("");
log("### When each class opens (free, median time thawable in an unlocked zone)");
log("");
log("Rev 90 (this build) and the rev 89 rules (heater heat only, need = class heat, no research bought) on the same seeds and data. `never`: not within the horizon in most runs.");
log("");
log(`| Zone | ${D.classes.map((c) => c.id).join(" | ")} |`);
log(`|---|${D.classes.map(() => "---").join("|")}|`);
D.zones.forEach((zone, zi) => {
	const cells = D.classes.map((cls) => {
		const cap = zone.spawnCaps && zone.spawnCaps[cls.id] !== undefined ? zone.spawnCaps[cls.id] : cls.spawnCap;
		if (cap === 0) return "-";
		const key = `${zone.id}:${cls.id}`;
		return `${fmtT(medianOrNever(f2p.map((r) => r.opens[key])))} (rev 89 ${fmtT(medianOrNever(f2pRev89.map((r) => r.opens[key])))})`;
	});
	log(`| ${zi + 1} ${zone.id} | ${cells.join(" | ")} |`);
});
log("");
log(`Research bought (free, median): ${[1, 2, 3, 4].map((l) => `L${l} ${fmtT(medianOf(f2p, `research${l}`))}`).join(", ")}. Heat bonus at 20 h (median): +${pctS(pct(f2p.map((r) => r.heat.bonus), 0.5))}.`);
log("");

// ---------------------------------------------------------------------------------------------------
// Walking reference (ECO-01-AC3 route)

// Boots (Speed) level a run holds when zone k unlocks: the Speed purchases logged before that zone's
// unlock (zone 1 is open from the start: level 0). undefined when the run never unlocked the zone.
// ECO-01-AC3: one-way trips over this many seconds went to the owner, who chose more Speed levels
// (spec rev 100, Speed 0..48): since then a trip over it at the median unlock level or at max Speed
// fails --check.
const TRIP_LIMIT = 60;
function bootsAtUnlock(purchases, k) {
	if (k === 1) return 0;
	let level = 0;
	for (const p of purchases) {
		if (p.kind === `zone${k}`) return level;
		if (p.kind === "boots") level += 1;
	}
	return undefined;
}
log("## Walking from pen 1 (ECO-01-AC3 route)");
log("");
log(`Free profile (the gate runs (g), ${f2p.length} seeds). Boots at unlock = the median Speed level a run holds when the zone unlocks (zone 1: level 0, open from the start); Unlocked = runs that reached the zone. Walk speed ${D.boots.walkSpeed} + ${D.boots.speedStep} × level studs/s (max level ${D.boots.maxLevel}: ${walkSpeed(D, D.boots.maxLevel)} studs/s); Sure-foot followers not counted. Gate (ECO-01-AC3, spec rev 100: the owner chose more Speed levels): every one-way trip to a zone entry at most ${TRIP_LIMIT} s at the median level and at max Speed.`);
log("");
log("| Zone | To its entry (studs) | To its middle (studs) | Unlocked | Boots at unlock (median) | One way to the entry at that level | to the entry at max Speed | One way to the middle at Speed 0 | at max Speed |");
log("|---|---|---|---|---|---|---|---|---|");
const tripsOver = [];
for (let k = 1; k <= D.zones.length; k++) {
	const e = geo.toGate + geo.entry(k);
	const m = geo.toGate + geo.mid(k);
	const levels = f2p.map((r) => bootsAtUnlock(r.purchases, k)).filter((x) => x !== undefined);
	const lvl = pct(levels, 0.5);
	const atLvl = lvl === undefined ? undefined : e / walkSpeed(D, lvl);
	const atMax = e / walkSpeed(D, D.boots.maxLevel);
	if (atLvl !== undefined && atLvl > TRIP_LIMIT) tripsOver.push(`zone ${k} ${D.zones[k - 1].id} ${fmtT(atLvl)} at Speed ${lvl}`);
	if (atMax > TRIP_LIMIT) tripsOver.push(`zone ${k} ${D.zones[k - 1].id} ${fmtT(atMax)} at max Speed`);
	log(`| ${k} ${D.zones[k - 1].id} | ${e.toFixed(0)} | ${m.toFixed(0)} | ${levels.length}/${f2p.length} | ${lvl ?? "-"} | ${fmtT(atLvl)} | ${fmtT(atMax)} | ${fmtT(m / walkSpeed(D, 0))} | ${fmtT(m / walkSpeed(D, D.boots.maxLevel))} |`);
}
log("");
for (const t of tripsOver) fail(`ECO-01-AC3: one-way trip ${t} over ${TRIP_LIMIT} s`);
log(`One-way trips to a zone entry over ${TRIP_LIMIT} s (gate, spec rev 100): ${tripsOver.length ? tripsOver.join("; ") : "none"}.`);
log("");

// ---------------------------------------------------------------------------------------------------
// Comets (SOC-02, spec rev 110): the comet's prize (one tier up, Rare floor, Starfall) against G1

const f2pComets = runLive(D, PROFILES.f2p, { ...G_OPTS, comets: { take: "farm" }, ...OVH }, RUNS, F2P_HORIZON);
const f2pCometsAny = runLive(D, PROFILES.f2p, { ...G_OPTS, comets: { take: "any" }, ...OVH }, RUNS, F2P_HORIZON);
log("## Comets (spec rev 110, SOC-02)");
log("");
log(`A solo server's comets in the (g) model: one every ${geo.comets.every.join("–")} s from the last one's end, in a zone the player has unlocked, claimable ${geo.comets.fall} s after it starts falling for ${geo.comets.fade} s; its pet one tier up (never below Rare, the rare rests binding) and Starfall at ${D.cometVariants.map((v) => `${v.chance * 100} %`).join(", ")} (a look only, rev 122). The player takes a live comet after its current catch when it can thaw it: "farm zone" only in the zone it farms (the gate), "any zone" also walks to an older zone (informational). Same seeds as (g).`);
log("");
log("| Milestone | Window | (g) no comets | **comets, farm zone (gate)** | comets, any zone |");
log("|---|---|---|---|---|");
let cometMoves = 0;
for (const k of sideKeys) {
	const t = TARGETS.find((x) => x.key === k);
	const g = medianOf(f2p, k);
	const c = medianOf(f2pComets, k);
	const a = medianOf(f2pCometsAny, k);
	const ok = inWindow(t, c);
	if (!ok) {
		cometMoves += 1;
		fail(`comets: free median ${t.label} ${fmtT(c)} outside ${fmtT(t.lo)}–${fmtT(t.hi)} with comets on (rev 110)`);
	}
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | ${fmtT(g)} | **${fmtT(c)} ${ok ? "OK" : "MISS"}** | ${fmtT(a)}${inWindow(t, a) ? "" : " ✗"} |`);
}
const perHour = (rs, key) => pct(rs.map((r) => (r.comets[key] / (r.final.t || 1)) * 3600), 0.5);
const cometShare = pct(f2pComets.map((r) => r.comets.taken / Math.max(1, r.catches)), 0.5);
log(`| first Legendary-or-rarer catch | – | ${fmtT(medianOf(f2p, "firstLegendary"))} | **${fmtT(medianOf(f2pComets, "firstLegendary"))}** | ${fmtT(medianOf(f2pCometsAny, "firstLegendary"))} |`);
log("");
log("First Legendary or rarer caught by the player. Unobserved catches rank last. Runs end after the last heater and zone or at the simulation limit. Percentiles describe these runs only. The last column counts players without a Legendary or rarer when entering zone 8, among those who unlocked it.");
log("");
log("| Comet strategy | Caught | P50 | P90 | P99 | Zone 8 without one |");
log("|---|---|---|---|---|---|");
for (const [strategy, runs] of [["Off", f2p], ["Farm zone", f2pComets], ["Any zone", f2pCometsAny]]) {
	const r = rareCatchSummary(runs);
	log(`| ${strategy} | ${r.caught}/${runs.length} | ${fmtT(r.p50)} | ${fmtT(r.p90)} | ${fmtT(r.p99)} | ${r.reached ? `${r.without}/${r.reached} (${pctS(r.without / r.reached)})` : "-"} |`);
}
log("");
log(`Per hour of play (medians, farm zone): ${perHour(f2pComets, "landed").toFixed(1)} comets land, ${perHour(f2pComets, "taken").toFixed(1)} taken (${(100 * cometShare).toFixed(1)} % of catches), ${perHour(f2pComets, "rare").toFixed(2)} Legendary or rarer, ${perHour(f2pComets, "starfall").toFixed(2)} Starfall. Any zone: ${perHour(f2pCometsAny, "taken").toFixed(1)} taken, ${perHour(f2pCometsAny, "starfall").toFixed(2)} Starfall. A comet the player cannot thaw yet (R18) or that lands elsewhere fades unclaimed.`);
log("");
// Keep the sample near RUNS players per strategy. Every player competes for
// the same comet. Use matched seeds, joins and perk settings for both groups.
log("One comet per server, shared by all players. Each plays eight hours, starting together. Peers choose at cycle boundaries and travel to the zone centre before reserving. The claim clock ends at the crack. This omits pathfinding and in-zone positioning. These comparisons are informational.");
log("");
log("| Players | Comet strategy | Servers | Caught Legendary+ in 8 h | First Legendary+ P50 | Claims / player-hour |");
log("|---|---|---|---|---|---|");
for (const n of [1, 8, 16]) {
	const servers = Math.ceil(RUNS / n);
	for (const take of ["farm", "any"]) {
		const players = [];
		let claims = 0;
		for (let i = 0; i < servers; i++) {
			const result = simulateServer(D, geo, 1000 + i, n, PROFILES.f2p, CROWD_PLAY, { ...G_OPTS, ...OVH, comets: { take } }, 0);
			const { claimed, landed, faded, active } = result.comets;
			if (claimed + faded + active !== landed || result.players.reduce((sum, p) => sum + p.comets.taken, 0) !== claimed) {
				fail(`Shared comet count mismatch for ${n} players at seed ${1000 + i}`);
			}
			claims += claimed;
			players.push(...result.players);
		}
		const times = players.map((p) => p.ev.firstLegendary <= CROWD_PLAY ? p.ev.firstLegendary : Infinity);
		const caught = times.filter(Number.isFinite).length;
		log(`| ${n} | ${take} | ${servers} | ${caught}/${players.length} (${pctS(caught / players.length)}) | ${fmtT(pct(times, 0.5))} | ${(claims / players.length / (CROWD_PLAY / 3600)).toFixed(2)} |`);
	}
}
log("");
log(`Gate (rev 110): with comets on (farm zone) every G1 window holds; ${cometMoves === 0 ? "it does" : `${cometMoves} window(s) MISS`}. When a window moves, the comet cadence (Config/Comets EVERY) or the Starfall chance is tuned, never another system.`);
log("");

// ---------------------------------------------------------------------------------------------------
// COR-02 Core Warmth (R12 rev 147 (f))

log("### Core Warmth (COR-02, R12 rev 147)");
log("");
log(`Core Warmth: ×${CORE_WARMTH.mult} melt for ${CORE_WARMTH.warm} s after each Core Ice reward (refreshed, never stacked), inside the ×40 cap. The hub clock: the first at ${CORE_WARMTH.first} s, then every ${CORE_WARMTH.every} s; an event is taken as ${CORE_EVENT} s. Upper bound: the player joins every one (Warmth on ${((100 * CORE_WARMTH.warm) / CORE_WARMTH.every).toFixed(0)} % of the time) and the walk and the event cost no play time; "1 in 3" joins every third. Not gated (report).`);
log("");
log("| Milestone | Window | **(g) gated, free** | (g) + Warmth, every event | (g) + Warmth, 1 in 3 | All passes | All passes + Warmth, every event |");
log("|---|---|---|---|---|---|---|");
const warmthMoves = [];
for (const k of sideKeys) {
	const t = TARGETS.find((x) => x.key === k);
	const g = medianOf(f2p, k);
	const w = medianOf(f2pWarmth, k);
	const w3 = medianOf(f2pWarmth3, k);
	const pa = medianOf(passes, k);
	const pw = medianOf(passesWarmth, k);
	if (!inWindow(t, w)) warmthMoves.push(t.label);
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | **${fmtT(g)}** | ${fmtT(w)}${inWindow(t, w) ? "" : " ✗"} | ${fmtT(w3)}${inWindow(t, w3) ? "" : " ✗"} | ${fmtT(pa)} | ${fmtT(pw)} |`);
}
log("");
const signedPct = (x, base) => (x && base ? `${x >= base ? "+" : "−"}${((100 * Math.abs(x - base)) / base).toFixed(1)} %` : "-");
const cut = (a, b) => (a && b && isFinite(a) && isFinite(b) ? `${((100 * (a - b)) / a).toFixed(1)} %` : "-");
const catchesPerHour = (rs) => pct(rs.map((r) => (r.catches / (r.final.t || 1)) * 3600), 0.5);
log(`Catches per hour of play (median over the run): free ${catchesPerHour(f2p).toFixed(1)}, with Warmth after every event ${catchesPerHour(f2pWarmth).toFixed(1)} (${signedPct(catchesPerHour(f2pWarmth), catchesPerHour(f2p))}), 1 in 3 ${catchesPerHour(f2pWarmth3).toFixed(1)} (${signedPct(catchesPerHour(f2pWarmth3), catchesPerHour(f2p))}); all passes ${catchesPerHour(passes).toFixed(1)} → ${catchesPerHour(passesWarmth).toFixed(1)} (${signedPct(catchesPerHour(passesWarmth), catchesPerHour(passes))}).`);
log("");
log(`Zone 8, free: ${fmtT(medianOf(f2p, "zone8"))} → ${fmtT(medianOf(f2pWarmth, "zone8"))} with Warmth after every event (${cut(medianOf(f2p, "zone8"), medianOf(f2pWarmth, "zone8"))} sooner), ${fmtT(medianOf(f2pWarmth3, "zone8"))} at 1 in 3 (${cut(medianOf(f2p, "zone8"), medianOf(f2pWarmth3, "zone8"))}). Windows outside the rev 39 range with Warmth after every event: ${warmthMoves.length ? warmthMoves.join(", ") : "none"}.`);
log("");

// ---------------------------------------------------------------------------------------------------
// COR-03 Core Ice rewards (spec rev 156, R12)

log("### Core Ice rewards (COR-03, spec rev 156)");
log("");
const tablePct = RARITY_ORDER.map((id, t) => (coreTable[t] > 0 ? `${id} ${coreTable[t]} %` : null)).filter(Boolean).join(", ");
log(`Every ${CORE_ICE.every} s (the first at ${CORE_ICE.first} s); one reward per account per ${CORE_ICE.cooldown} s (the cooldown equals the clock: a player who stays is never refused). A reward: Coins max(${CORE_ICE.incomeSeconds} s of income, ${CORE_ICE.minBases} × the best zone's base income) × clamp(share × n, 0.5, 1.5) (here 1: a fair share), and a pet of the best zone from the table (${tablePct}), titan size, a variant and a Spark grade. The player joins at its next cycle start, walks to the hub and spends ${CORE_EVENT} s on the event (every tracer at the reference pace: 75 × n^−0.15 s of beam; the solo length is \`great_ice_sim\`'s line model on CoreIceLogic.STRENGTH: median ${CORE_EVENT_MODEL.median.toFixed(0)} s, P10–P90 ${CORE_EVENT_MODEL.p10.toFixed(0)}–${CORE_EVENT_MODEL.p90.toFixed(0)} s, rev 156b). Server hopping is \`core_ice_hop_sim\`'s (every strategy 4.00 rewards an hour with the cooldown). The event pays the share and the instant pet pays ordinary catch Coins. Core Warmth starts when the simulated player receives the reward after walking and tracing. Both full-reward routes must meet the pacing windows. The last two columns isolate reward effects.`);
log("");
log("| Milestone | Window | **(g) gated, free** | (g) + Core Ice, every event | (g) + Core Ice, 1 in 3 | Every event, Coins only (no pet) | Every event, the pet not counted as found |");
log("|---|---|---|---|---|---|---|");
const coreMoves = [];
for (const k of sideKeys) {
	const t = TARGETS.find((x) => x.key === k);
	const g = medianOf(f2p, k);
	const c = medianOf(f2pCore, k);
	const c3 = medianOf(f2pCore3, k);
	const cc = medianOf(f2pCoreCoins, k);
	const cn = medianOf(f2pCoreNoFind, k);
	if (!inWindow(t, c)) {
		coreMoves.push(t.label);
		fail(`Core Ice every event: ${t.label} ${fmtT(c)} outside ${fmtT(t.lo)} to ${fmtT(t.hi)}`);
	}
	if (!inWindow(t, c3)) fail(`Core Ice one in three: ${t.label} ${fmtT(c3)} outside ${fmtT(t.lo)} to ${fmtT(t.hi)}`);
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | **${fmtT(g)}** | ${fmtT(c)}${inWindow(t, c) ? "" : " ✗"} | ${fmtT(c3)}${inWindow(t, c3) ? "" : " ✗"} | ${fmtT(cc)}${inWindow(t, cc) ? "" : " ✗"} | ${fmtT(cn)}${inWindow(t, cn) ? "" : " ✗"} |`);
}
log("");
// pets per hour of play by tier, Coins share, and the pet against the exhibit's best, by stage
const coreHours = (rs) => pct(rs.map((r) => (r.coreIce.joined / (r.final.t || 1)) * 3600), 0.5);
const coreBy = (rs, inStage) => {
	const tiers = RARITY_ORDER.map(() => 0);
	let n = 0;
	let secs = 0;
	let coinShare = 0;
	let better = 0;
	let rel = [];
	for (const r of rs) {
		const ev = r.coreIce.events.filter(inStage);
		for (const e of ev) {
			tiers[e.rarity] += 1;
			n += 1;
			coinShare += e.ips > 0 ? (e.coins + e.petCoins) / (e.ips * CORE_ICE.every) : 0;
			if (e.income > e.shownBest) better += 1;
			if (e.shownBest > 0) rel.push(e.income / e.shownBest);
		}
		secs += ev.length * CORE_ICE.every;
	}
	return { tiers, n, perHour: secs > 0 ? (n / secs) * 3600 : 0, coinShare: n ? coinShare / n : 0, better: n ? better / n : 0, rel: rel.length ? pct(rel, 0.5) : undefined };
};
const starterStage = (e) => e.zone <= 1; // the first ~15 min: Birch or Amber is the best zone
const z8Stage = (e) => e.zone === 7;
const stageRow = (label, st) =>
	`| ${label} | ${st.n} | ${RARITY_ORDER.map((id, t) => (coreTable[t] > 0 ? ((st.tiers[t] / (st.n || 1)) * 4).toFixed(2) : null)).filter(Boolean).join(" | ")} | ${pctS(st.coinShare)} | ${pctS(st.better)} | ${st.rel === undefined ? "-" : `×${st.rel.toFixed(2)}`} |`;
const stStarter = coreBy(f2pCore, starterStage);
const stZ8 = coreBy(f2pCore, z8Stage);
log(`Pets per hour from Core Ice for a player who joins every event: ${coreHours(f2pCore).toFixed(2)} per hour of play (median; the clock's 4.00 less the events missed while walking or before the first), 1 in 3: ${coreHours(f2pCore3).toFixed(2)}. By tier per hour at 4 events an hour (rewards drawn in the runs, every event joined):`);
log("");
log(`| Stage | Rewards drawn | ${RARITY_ORDER.filter((_, t) => coreTable[t] > 0).join(" | ")} | Coins / 15 min of income | Pet beats the best shown | Pet / best shown (median) |`);
log(`|---|---|${RARITY_ORDER.filter((_, t) => coreTable[t] > 0).map(() => "---|").join("")}---|---|---|`);
log(`| The table (any zone, 4 an hour) | - | ${RARITY_ORDER.filter((_, t) => coreTable[t] > 0).map((_, i) => ((4 * coreTable.filter((x) => x > 0)[i]) / 100).toFixed(2)).join(" | ")} | - | - | - |`);
log(stageRow("Starter (Birch or Amber is the best zone)", stStarter));
log(stageRow("Zone 8 (the Radiant Scar)", stZ8));
log("");
log(`Catches per hour: ${catchesPerHour(f2p).toFixed(1)} → ${catchesPerHour(f2pCore).toFixed(1)} (${signedPct(catchesPerHour(f2pCore), catchesPerHour(f2p))}; the events' time is not catching). Zone 8, free: ${fmtT(medianOf(f2p, "zone8"))} → ${fmtT(medianOf(f2pCore, "zone8"))} every event (${cut(medianOf(f2p, "zone8"), medianOf(f2pCore, "zone8"))} sooner), ${fmtT(medianOf(f2pCore3, "zone8"))} at 1 in 3. Windows outside the rev 39 range with every event: ${coreMoves.length ? coreMoves.join(", ") : "none"}.`);
log("");

// ---------------------------------------------------------------------------------------------------
// Spec rev 161: crack shapes' thaw effort (report)

log("### Crack shapes' thaw effort (spec rev 161)");
log("");
const effortMoves = [];
const effortWorstMoves = [];
if (!EFFORT) {
	log(`Not measured: \`${EFFORT_FILE}\` is missing (\`lune run tools/sim/trace_sim.luau --only ice07\`, then \`--only shapes\`).`);
} else {
	const fx = (m) => D.classes.map((c) => `${c.id} ×${m[c.id].toFixed(3)}`).join(", ");
	log(`Since rev 161 a layer is lines, a big set or a cluster of circles, ovals, squares or stars. The gate (g) thaws every block in its class seconds (ICE-07 holds the hand within ±15 % of them). Here each class's thaw work is scaled by the hand's measured time over its class seconds (\`${EFFORT_FILE}\`, trace_sim's ICE-07 active hand): **natural mix** ${fx(EFFORT.natural)}; **costliest forced set per class** (every layer that set; a bound) ${fx(EFFORT.worst)} (${D.classes.map((c) => `${c.id} ${EFFORT.worstSet[c.id]}`).join(", ")}). Same seeds as (g); not gated (report).`);
	log("");
	log("| Milestone | Window | **(g) gated, class seconds** | Natural crack mix | Costliest set everywhere |");
	log("|---|---|---|---|---|");
	for (const k of sideKeys) {
		const t = TARGETS.find((x) => x.key === k);
		const g = medianOf(f2p, k);
		const e = medianOf(f2pEffort, k);
		const w = medianOf(f2pEffortWorst, k);
		if (!inWindow(t, e)) effortMoves.push(t.label);
		if (!inWindow(t, w)) effortWorstMoves.push(t.label);
		log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | **${fmtT(g)}** | ${fmtT(e)}${inWindow(t, e) ? "" : " ✗"} | ${fmtT(w)}${inWindow(t, w) ? "" : " ✗"} |`);
	}
	log("");
	log(`Windows outside the rev 39 range: natural mix ${effortMoves.length ? effortMoves.join(", ") : "none"}; costliest set everywhere ${effortWorstMoves.length ? effortWorstMoves.join(", ") : "none"}. Catches per hour ${catchesPerHour(f2p).toFixed(1)} → ${catchesPerHour(f2pEffort).toFixed(1)} (natural, ${signedPct(catchesPerHour(f2pEffort), catchesPerHour(f2p))}), ${catchesPerHour(f2pEffortWorst).toFixed(1)} (costliest, ${signedPct(catchesPerHour(f2pEffortWorst), catchesPerHour(f2p))}).`);
}
log("");

// ---------------------------------------------------------------------------------------------------
// Spec rev 150: the zone species gate (R13) and active play (R8)

const GN = D.zoneGate.need;
const ACTD = D.activity;
// a zone's species that no condition holds back (R25), Common to Rare: the most a gate may need
const plainLow = (zoneId) => cat.species.filter((s) => s.biome === zoneId && s.rarity <= 2 && !cat.conditions.has(s.id)).length;
const zoneSpecies = (zoneId) => cat.species.filter((s) => s.biome === zoneId && !(cat.conditions.get(s.id) || {}).area).length;
const GATE_HELD_LIMIT = 0.25; // share of runs where a gate still holds a zone once its Coins are in hand
const GATE_WAIT_LIMIT = 300; // s: P90 of the unlock after the Coins are in hand (the walk and the pen trip included)
const gateRows = [];
for (let k = 2; k <= D.zones.length; k++) {
	const z = D.zones[k - 1];
	const prev = D.zones[k - 2];
	const need = GN[z.id];
	if (!(Number.isInteger(need) && need >= 1)) fail(`zone gate: ${z.id} has no species count`);
	else if (need > plainLow(prev.id)) fail(`zone gate: ${z.id} needs ${need} ${prev.id} species, more than its ${plainLow(prev.id)} unconditioned Common-Rare species (a luck wall)`);
	const un = (r) => (k === 2 ? 0 : r.ev[`zone${k - 1}`]);
	// a run that never got there counts as later than every other (Infinity, never dropped)
	const since = (r, key) => {
		const d = (r.ev[key] ?? Infinity) - (un(r) ?? Infinity);
		return Number.isNaN(d) ? Infinity : d;
	};
	const toGate = f2p.map((r) => since(r, `gate${k}`));
	const toCoins = f2p.map((r) => since(r, `ready${k}`));
	const held = f2p.filter((r) => (r.ev[`gate${k}`] ?? Infinity) > (r.ev[`ready${k}`] ?? Infinity)).length / f2p.length;
	const wait = f2p.map((r) => {
		const x = (r.ev[`zone${k}`] ?? Infinity) - (r.ev[`ready${k}`] ?? Infinity);
		return Number.isNaN(x) ? Infinity : x;
	});
	const wait90 = pct(wait, 0.9);
	if (held > GATE_HELD_LIMIT) fail(`zone gate: ${z.id} holds the zone after its Coins in ${pctS(held)} of runs (limit ${pctS(GATE_HELD_LIMIT)})`);
	if (!(wait90 <= GATE_WAIT_LIMIT)) fail(`zone gate: ${z.id} unlock comes ${fmtT(wait90)} after its Coins (P90; limit ${fmtT(GATE_WAIT_LIMIT)})`);
	gateRows.push({ k, z, prev, need, toGate, toCoins, held, wait, wait90 });
}
log("## Spec rev 150: zone species gate and active play (R13, R8)");
log("");
log(`Owner 2026-12-08: a player must not open every zone standing AFK, and active play should pay more. **Species gate:** unlocking zone k + 1 needs its Coins and EconomyData \`zoneGate.need\` species of zone k found (the Bestiary's found flag). **Active play:** exhibit income ×${ACTD.mult} for ${ACTD.window} s after each own catch, from ${ACTD.from} on (the guided Birch start keeps the FTU-01 pacing); an AFK player's income is unchanged. economy_model turns both on with the pet meta, so (g) has them, and it now draws a species only while its R25 condition holds (night, Aurora Night; the Heartwood's inner-only species never spawn in the modelled fields). The model finds species only by catching (no trades, Embers, comets or Core Ice pets: conservative). While a gate is short the modelled player takes a thawable "???" block (R2) of its top zone before the best-paying one; it keeps saving for the zone. **AFK:** a player who catches nothing never meets a gate, so no zone opens for it; its income and collector are as before.`);
log("");
log("| Zone | Window (§1) | Rev 149 model | + species conditions | + species gate | + active play, no gate | **(g) gate and active play** |");
log("|---|---|---|---|---|---|---|");
for (const t of TARGETS.filter((x) => x.key.startsWith("zone"))) {
	const m = (res) => fmtT(medianOf(res, t.key));
	const g = medianOf(f2p, t.key);
	log(`| ${t.label} | ${fmtT(t.lo)}–${fmtT(t.hi)} | ${m(f2pRev149)} | ${m(f2pCond)} | ${m(f2pNoAct)} | ${m(f2pNoGate)} | **${fmtT(g)} ${inWindow(t, g) ? "OK" : "✗"}** |`);
}
log("");
log(`Per gate on (g) (${RUNS} runs). Species and Coins times count from the previous zone's unlock (the first gate: from the join). "Held" = runs where the last species came after the Coins were in hand (wallet + collector); "unlock − Coins" includes the walk to the barrier and the pen trip (limits: held at most ${pctS(GATE_HELD_LIMIT)}, P90 at most ${fmtT(GATE_WAIT_LIMIT)}; a count above the zone's unconditioned Common–Rare species fails too).`);
log("");
log("| Unlock | Needs | Of the zone's species (unconditioned Common–Rare) | Species found P50 / P90 | Coins in hand P10 / P50 | Held | Unlock − Coins P50 / P90 |");
log("|---|---|---|---|---|---|---|");
for (const r of gateRows) {
	log(`| ${r.z.id} | ${r.need} ${r.prev.id} species | ${zoneSpecies(r.prev.id)} (${plainLow(r.prev.id)}) | ${fmtT(pct(r.toGate, 0.5))} / ${fmtT(pct(r.toGate, 0.9))} | ${fmtT(pct(r.toCoins, 0.1))} / ${fmtT(pct(r.toCoins, 0.5))} | ${pctS(r.held)} | ${fmtT(pct(r.wait, 0.5))} / ${fmtT(r.wait90)} |`);
}
log("");
const actShare = f2p.map((r) => r.activity.coins);
log(`Active play on (g): Coins it added over the free run, median ${fmtN(pct(actShare, 0.5))}; zone 8 ${fmtT(medianOf(f2pNoAct, "zone8"))} without it → ${fmtT(medianOf(f2p, "zone8"))} with it.`);
log("");

// ---------------------------------------------------------------------------------------------------
// Summary

log("## Summary");
log("");
log(`- G1: free-profile windows with every rev 55 system on and the rev 106 overheats and tool rows (live model, rev 51 prices, Spark on): ${windowsOk}/${sideKeys.length} in range.`);
log(`- Comets (rev 110, farm zone): G1 windows with comets on ${sideKeys.length - cometMoves}/${sideKeys.length}; first Legendary-or-rarer catch ${fmtT(medianOf(f2pComets, "firstLegendary"))} (no comets ${fmtT(medianOf(f2p, "firstLegendary"))}).`);
log(`- G6 (rev 90 Heat):${g6.length ? `MISS (${g6.length})` : "OK"}: no heater skipped, no class more than one heater early; free Heat bonus at 20 h +${pctS(pct(f2p.map((r) => r.heat.bonus), 0.5))} (median).`);
log(`- G2: retired (spec rev 168: the daily reward is removed). G3: Field Notes over their limit: ${notesOver.length || "none"}. G4: ×24 stress wallet ${fmtSci(stressPeak)}, kept playing ${fmtSci(stressExtra)}, collector ${fmtSci(stressStored)} (clamp ${fmtSci(walletCap)}). G5: Birch Legendary ★1 Income talent at 8 h ${signed(g5net)}/s (${g5ok ? "rises" : "does not rise"}); for the weakest earner not kept ${signed(g5earner)}/s.`);
log(`- ECO-03 (rev 55 on): zone 8 at ${fmtT(medianOf(f2p, "zone8"))} (rev 55 off ${fmtT(medianOf(f2pOff, "zone8"))}, follow slots not bought ${fmtT(medianOf(f2pNoFollow, "zone8"))}); first Legendary-or-rarer catch ${fmtT(medianOf(f2p, "firstLegendary"))} (rev 55 off ${fmtT(medianOf(f2pOff, "firstLegendary"))}); kinds that do not earn a slot at 8 h for the weakest earner: ${neverEarner.length ? neverEarner.map((k) => KIND_LABEL[k]).join(", ") : "none"}; stale talent slots at 8 h: median ${pct(stale8.map(staleCount), 0.5)}.`);
log(`- Free peak wallet max ${fmtSci(f2pPeak.peakMax)} (limit ${fmtSci(BALANCE_LIMIT)}; runs above: ${f2pPeak.over}).`);
log(`- Spark mean factor of all catches ${meanAll.toFixed(4)}.`);
log(`- Waits over their limit (accepted for the vertical slice, coordinator 2026-12-04; to be measured in playtests): ${waitsOver.length ? waitsOver.join("; ") : "none"}.`);
log(`- One-way trips to a zone entry over ${TRIP_LIMIT} s (ECO-01-AC3 gate, spec rev 100: Speed 0..48, ${walkSpeed(D, D.boots.maxLevel)} studs/s at max): ${tripsOver.length ? tripsOver.join("; ") : "none"}.`);
log(`- Field Notes over ${NOTE_LIMIT} × time in zone (gate): ${notesOver.length ? notesOver.length : "none"}.`);
const ohLine = (name) => {
	const rows = ohStats.get(name);
	const parts = rows.map((a, zi) => (a.overheats > 0 ? `${D.zones[zi].id} ${((100 * a.overheats) / a.attempts).toFixed(1)}/100 attempts, ${pctS(a.lost / a.farm)} of farm time` : undefined)).filter(Boolean);
	return parts.length ? parts.join("; ") : "none";
};
log(`- OVH-03-AC6 (rev 106 / 109, ${HAND} hand): overheats per zone, (g) gated: ${ohLine("(g) gated, free")}; Overdrive everywhere (reported): ${ohLine("Overdrive everywhere, free")}; the same without the tool rows: ${ohLine("Overdrive everywhere, free, tool rows not bought")}. Zone 8 at ${fmtT(medianOf(f2p, "zone8"))} (Overdrive everywhere ${fmtT(medianOf(f2pOdAll, "zone8"))}, Normal only ${fmtT(medianOf(f2pNormal, "zone8"))}, rows not bought ${fmtT(medianOf(f2pNoRows, "zone8"))}, rev 106 off ${fmtT(medianOf(f2pNoOvh, "zone8"))}).`);
log(`- Tool sink share of all Coins spent: free ${pctS(sinkRows[0][1].share)} (${fmtT(F2P_HORIZON)}), ${pctS(sinkRows[1][1].share)} (first ${fmtT(HORIZON)}); all passes ${pctS(sinkRows[2][1].share)}. Tool levels bought after the next zone's unlock: ${toolLate.length ? toolLate.join(", ") : "none"}.`);
log(`- Rev 150: species gate held a zone after its Coins in at most ${pctS(Math.max(...gateRows.map((r) => r.held)))} of runs (worst P90 wait after the Coins ${fmtT(Math.max(...gateRows.map((r) => r.wait90)))}); active play ×${ACTD.mult} for ${ACTD.window} s from ${ACTD.from}: zone 8 ${fmtT(medianOf(f2pRev149, "zone8"))} (rev 149 model) → ${fmtT(medianOf(f2p, "zone8"))}.`);
log(`- COR-02 Core Warmth (report, upper bound every event): zone 8 ${fmtT(medianOf(f2p, "zone8"))} → ${fmtT(medianOf(f2pWarmth, "zone8"))}; windows moved out of range: ${warmthMoves.length ? warmthMoves.join(", ") : "none"}.`);
log(`- COR-03 Core Ice rewards (every event and one in three gated, rev 199): zone 8 ${fmtT(medianOf(f2p, "zone8"))} → ${fmtT(medianOf(f2pCore, "zone8"))}; ${coreHours(f2pCore).toFixed(2)} reward pets per hour of play; windows moved out of range: ${coreMoves.length ? coreMoves.join(", ") : "none"}.`);
log(`- Rev 161 crack shapes (report): ${EFFORT ? `zone 8 ${fmtT(medianOf(f2p, "zone8"))} → ${fmtT(medianOf(f2pEffort, "zone8"))} at the measured natural mix, ${fmtT(medianOf(f2pEffortWorst, "zone8"))} with the costliest set everywhere; windows moved out of range: ${effortMoves.length ? effortMoves.join(", ") : "none"} / ${effortWorstMoves.length ? effortWorstMoves.join(", ") : "none"}` : "not measured (no thaw effort file)"}.`);
log(`- ECO-01-AC2 (zones 1–3, 4 min): ${ac2Rows.map((r) => `zone ${r.z} ${fmtT(r.med)}`).join(", ")}; over: ${ac2Over.length ? ac2Over.map((r) => `zone ${r.z}`).join(", ") : "none"}.`);
log(`- Gate failures: ${failures.length ? failures.join("; ") : "none"}.`);
log("");

const text = out.join("\n");
console.log(text);
const md = argValue("--md");
if (md) writeFileSync(md, `# Economy simulation (generated)\n\nSource: \`node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md\` (play model \`tools/sim/economy_model.mjs\`, tests \`node --test tools/sim/\`) reading \`src/shared/Config/EconomyData.json\`, \`Config/Biomes.luau\`, \`HubLayout.luau\`, \`Logic/ZoneLogic.luau\`, \`Config/Economy.luau\`, the overheat rates \`${RATES_FILE}\` (\`${RATES_COMMAND}\`), the thaw effort \`${EFFORT_FILE}\` (trace_sim \`--only ice07\` and \`--only shapes\`; report variants only) and the Core Ice length from \`tools/sim/great_ice_sim.mjs\`. Regenerate after any economy, chain, crack or overheat change.\n\n${text}\n`);
if (args.includes("--check")) {
	if (failures.length > 0) {
		console.error(`check FAILED (${failures.length}):\n- ${failures.join("\n- ")}`);
		process.exit(1);
	}
	console.log("check PASSED");
}
