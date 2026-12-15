// node tools/sim/evolution_pacing.mjs [runs] [trial per star or -] [seconds per merge] [first seed] [zone 6] [zone 7] [--events=farm|any|core]
// Optional diagnostics before --events: --album, --top-step=2 (from Celestial up), --stress-only, --live-income (stress arm).
// Reuse the ECO-03 player, catalogue, novice hand and seeds. Zero input time by default.
import { fileURLToPath } from "node:url";
import { collectibleCoins, loadData, readAlbumRules, metaOptions, overheatModel, readGeometry, readOverheatRates, simulate } from "./economy_model.mjs";
import { readCatalog, RARITY_ORDER } from "./petmeta_catalog.mjs";
import { rareCatchSummary } from "./milestones.mjs";
import { CORE_ICE, CORE_WARMTH } from "./core_event_options.mjs";

const root = fileURLToPath(new URL("../../", import.meta.url));
const D = loadData(root);
const args = process.argv.slice(2);
const album = args.includes("--album");
if (album) args.splice(args.indexOf("--album"), 1);
const stressOnly = args.includes("--stress-only");
if (stressOnly) args.splice(args.indexOf("--stress-only"), 1);
// OPS-02 stacks its exhibit-only event with personal Rush. Keep the G4 control at x24.
const liveIncome = args.includes("--live-income");
if (liveIncome) args.splice(args.indexOf("--live-income"), 1);
const topIndex = args.findIndex((arg) => arg.startsWith("--top-step="));
if (topIndex >= 0) {
	const step = Number(args.splice(topIndex, 1)[0].slice("--top-step=".length));
	const celestial = D.rarities.findIndex((row) => row.id === "celestial");
	if (!Number.isFinite(step) || step <= 1 || step > 3 || celestial < 0) throw new Error("Expected top step in (1, 3]");
	for (let i = celestial + 1; i < D.rarities.length; i++) {
		D.rarities[i].income = Math.round(D.rarities[i - 1].income * step);
	}
	console.log("Trial only | income from Celestial", D.rarities.slice(celestial).map((row) => row.income));
}
const eventFlag = args.at(-1)?.startsWith("--events=") ? args.pop().slice("--events=".length) : undefined;
if (eventFlag !== undefined && !["farm", "any", "core"].includes(eventFlag)) throw new Error("Expected --events=farm, any or core");
if (args.length > 6 || args.some((arg) => arg.startsWith("--"))) throw new Error("Unknown or duplicate trial argument");
const trial = !args[1] || args[1] === "-" ? undefined : Number(args[1]);
for (const zone of [5, 6]) {
	if (args[zone - 1] === undefined) continue;
	const price = Number(args[zone - 1]);
	if (!Number.isSafeInteger(price) || price <= 0) throw new Error("Invalid unlock cost for zone " + (zone + 1));
	D.zones[zone].unlock = price;
}
if (trial !== undefined) {
	if (!(trial > 1 && trial < D.evolution.inputs)) throw new Error("Expected per-star trial factor between 1 and input count");
	D.evolution.incomePerStar = trial;
}
const geo = readGeometry(root);
const runs = Number(args[0] ?? 200);
const mergeSeconds = Number(args[2] ?? 0);
const start = Number(args[3] ?? 1000);
if (!Number.isFinite(mergeSeconds) || mergeSeconds < 0 || !Number.isSafeInteger(start)) throw new Error("Invalid timing or seed");
if (!Number.isSafeInteger(runs) || runs < 1) throw new Error("Expected a positive run count");
const opts = { meta: metaOptions(readCatalog(root)), overheat: overheatModel(D, readOverheatRates(root), "novice"), tools: true };
if (album) {
	opts.album = readAlbumRules(root);
	console.log("Bestiary claims enabled", opts.album);
}
if (eventFlag) {
	opts.coreIce = CORE_ICE;
	opts.coreWarmth = CORE_WARMTH;
	if (eventFlag !== "core") opts.comets = { take: eventFlag };
	console.log("Core Ice every rise | comet strategy", opts.comets?.take ?? "off");
}
const horizon = 14 * 3600;
const legendaryTier = RARITY_ORDER.indexOf("legendary");
if (legendaryTier < 0) throw new Error("Missing Legendary tier");
const median = (values) => values.sort((a, b) => a - b)[Math.floor((values.length - 1) / 2)];
// As with Rush, only the exhibit can use the excess. Catch and Core floors clamp
// this value at the coin cap before applying their separate rules.
const stress = { coinMult: 12 * (liveIncome ? 2 : 1), thawSpeed: 2 / 0.6, slots: 4 };
const passes = { coinMult: 2, thawSpeed: 2 / 0.6, slots: 4 };
const free = { coinMult: 1, thawSpeed: 1, slots: 0 };
console.log("Seeds from", start, "| runs per arm", runs, "| per star", D.evolution.incomePerStar, "| merge seconds", mergeSeconds, "| unlocks", D.zones[5].unlock, D.zones[6].unlock);
for (const profile of stressOnly ? [stress] : eventFlag ? [free, passes, stress] : [free, stress]) {
	for (const evolve of trial === undefined ? [false, true] : [true]) {
		const forced = profile === stress;
		const options = { ...opts, evolve, mergeSeconds, incomeAtCap: forced, achBoosts: !forced, peakUntil: horizon, continueAfterHeater: true };
		const times = D.zones.map(() => []);
		const joined = [], taken = [], legendary = [], acquired = [];
		const merges = Array.from({ length: D.evolution.maxStar - 1 }, () => []);
		let peak = 0, extrapolated = 0, capped = 0, projected = 0, fullCollection = 0;
		for (let i = 0; i < runs; i++) {
			const r = simulate(D, geo, start + i, profile, horizon, options);
			if (eventFlag) {
				joined.push(r.atHorizon.joined);
				taken.push(r.atHorizon.comets);
				const firstLegendary = r.ev.firstLegendary <= horizon ? r.ev.firstLegendary : Infinity;
				const zone8 = r.ev.zone8 <= horizon ? r.ev.zone8 : Infinity;
				const grant = r.coreIce.events.find((e) => e.t <= horizon && e.rarity >= legendaryTier);
				legendary.push({ ev: { firstLegendary, zone8 } });
				acquired.push({ ev: { firstLegendary: Math.min(firstLegendary, grant?.t ?? Infinity), zone8 } });
			}
			for (let j = 1; j < times.length; j++) {
				const t = r.ev["zone" + (j + 1)];
				times[j].push(t <= horizon ? t : Infinity);
			}
			for (let j = 0; j < merges.length; j++) merges[j].push(r.atHorizon.merges[j + 2] ?? 0);
			const combined = r.atHorizon.coins + r.atHorizon.stored;
			const after = r.horizonEstimate ?? combined;
			peak = Math.max(peak, r.final.peak, r.peakStored);
			extrapolated = Math.max(extrapolated, after);
			if (after >= geo.maxCoins) projected++;
			const { stored, coins } = r.atHorizon;
			const payable = collectibleCoins(stored, coins, geo.maxCoins);
			if (coins + payable >= geo.maxCoins) {
				fullCollection++;
				console.log("Final collection at cap | seed", start + i, "| wallet", coins, "| paid", payable,
					"| whole coins left in pen", Math.floor(stored) - payable);
			}
			if (Math.max(r.final.peak, r.peakStored, r.atHorizon.coins, r.atHorizon.stored) >= geo.maxCoins) {
				console.log("Cap case | seed", start + i, "| simulated seconds", r.final.t, "| actual peak", Math.max(r.final.peak, r.peakStored), "| projected", after);
				capped++;
			}
		}
		console.log(forced ? (liveIncome ? "x48 before cap" : "x24") : profile === passes ? "passes" : "free", evolve ? "merge" : "baseline",
			"| zone 2-8 median min", times.slice(1).map((a) => (median(a) / 60).toFixed(1)).join(" "),
			"| median merges to 2-5", merges.map(median).join(" "),
			"| peak", peak.toExponential(3), "| extrapolated", extrapolated.toExponential(3),
			"| cap hits", capped, "| end collection risks", fullCollection, "| G4 projections at cap", projected);
		if (!Number.isFinite(peak + extrapolated) || capped || projected || fullCollection) process.exitCode = 1;
		if (eventFlag) {
			console.log("Median Core rewards", median(joined), "| comets", median(taken));
			const minutes = (t) => Number.isFinite(t) ? (t / 60).toFixed(1) : ">14h";
			for (const group of [legendary, acquired]) {
				const wait = rareCatchSummary(group);
				console.log(group === legendary ? "First Legendary+ catch" : "First Legendary+ including Core grants",
					"| min p50/p90/p99", [wait.p50, wait.p90, wait.p99].map(minutes).join("/"),
					"| by 14h", wait.caught + "/" + runs, "| reached zone 8 without one", wait.without + "/" + wait.reached);
			}
		}
	}
}
