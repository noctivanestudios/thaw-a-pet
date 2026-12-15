// Economy play model for Thaw a Pet! (ECO-02, spec rev 39; rev 51 income and catch rules; ECO-03
// adds the rev 55 / 60 pet meta behind opts.meta, see "Live play model" below; OVH-03 the rev 106 / 109
// power modes, overheats and tool rows, see the R43 / R42 / R44 notes below). Pure functions and the
// live play model; tools/sim/economy_sim.mjs prints the report, tools/sim/economy_model.test.mjs
// unit-tests the model functions (node --test tools/sim/). The pet meta rules live in petmeta.mjs and
// the catalogues are read from the Luau config by petmeta_catalog.mjs.
//
// This is a model of active play, not player data. Every behaviour below is an assumption about how
// a player acts, stated where it is made, and every number comes from EconomyData.json, the Luau
// config or the GAME_SPEC rule cited next to it.
//
// The live play model (simulate) follows the game's rules (Codex full audit 2026-12-04, 2.3):
// - Exhibit (R7, Exhibit.autoFill / ExhibitLogic.fill): a caught pet only takes a free active slot;
//   pets on show stay there until the player presses Best pets (ExhibitLogic.best), which the
//   modelled player does on every pen visit and nowhere else.
// - First pet (rev 63, §9 FTUE, R40): the first caught pet follows the player and never goes on show,
//   so the exhibit starts with the second pet (opts.firstFollows false: the rev 51 model).
// - Collector (R8, ExhibitLogic.accrue): exhibit income accrues into the pen's collector, capped at
//   60 min of the current income (a store above the cap is kept, never cut), and reaches the wallet
//   as whole Coins when collected. Catch rewards (R6) and Field Notes (R28) go to the wallet.
// - Trips: the walk from where the player is to pen 1's collector pad and back, at the profile's
//   Speed (16 + 0.45 x Boots level), along the ECO-01-AC3 route (pen 1 pad straight to the lobby
//   gate, then the chain's centre line). Between trips the player stands in the middle of the zone
//   it farms (blocks spread over the whole depth, §3 Placement).
// - Zones (R13, ZoneLogic.check, rev 40 reach): a zone unlocks on chain order and Coins only (no
//   heater requirement), after the walk to its frost barrier's prompt.
// - Pet income (§3, rev 51): zone base x rarity x Spark factor (star 1); rev 122: the variant is
//   visual only (still rolled, for the notes and the random stream). The rolled size
//   is visual only (it is still drawn, so the random stream matches the game's roll order) and the
//   season stamp is gone; opts.sizeIncome brings back the rev 44 income (x size) for the report's
//   before column. The stamp (x1.05 until 2027-03-01) was never modelled.
// - Catch time (R19, rev 51): the gear factor x the relative Net time x the ring seconds at the zone's gear, the rarity's
//   catch midpoint (doubled in rev 51) x (1 + catch.zoneTimeStep)^(zone - 1) + catch.zoneRunUp x
//   (zone - 1) + the zone approach adjustment (CatchLogic.ringSeconds). Only the ring is modelled, not the run-up to the pet.
//   opts.zoneCatch false drops the zone terms (with the rev 44 midpoints: the rev 44 model).
// - Spark (R26): each prize rolls a grade from one integer 1..10000; income x the grade's factor.
// - Power modes (R43, EconomyData `power`, rev 106 / rev 109; replace the rev 39/44 Overdrive meter):
//   a mode's thaw time is the R14 work x its `burst` / min(x40, speed x its `melt`) (modeSeconds).
//   All modes trace the full length. The model keeps one mode per block. opts.modes: "gated" (default, §6 rev 106 / rev 109): Normal
//   everywhere, Overdrive on Small and Medium blocks once power.overdrive.opens (the Obsidian Forge,
//   zone 5) is unlocked; "everywhere": every thaw in Overdrive from then (reported, not gated);
//   "normal": Normal only. The fixed policy does not switch to Low after an overheat.
// - Overheat (R42, opts.overheat = overheatModel(D, rates, hand), off when absent): per attempt the
//   overheat chance of the block's zone, class and mode measured by trace_sim for one modelled hand
//   (tools/sim/out/overheat_rates.json; overheatChance). No meter (chance 0): zone capacity 0 (Birch)
//   and unmetered ice. Amber keeps a meter on brittle ice for the tutorial. The rates are measured
//   at P 1-3 with neutral stats; they are used unchanged up to P 100 (conservative: R14's ease and the
//   instant segments only make the line easier). Tool stats (R44, toolStats): Cooling c and Overheat
//   Limit l widen the room to capacity x (1 + l) / (1 - c). In sustained Overdrive the novice
//   and steady profiles use full heat traces per zone and class with the one vent and mastery heat
//   discount. Profiles without traces interpolate the neutral rates by capacity conservatively.
//   Cost of an overheat (R42; only progress is lost,
//   never Coins, the pet or the block): OVERHEAT_SHARE of the thaw's beam time (assumption: half on
//   average), the overheat.cooldown and the walk and aim to a block again (thaw.overheadSeconds), all
//   three added (conservative: the walk and the cooldown overlap in play); then the player thaws the
//   same block again (it keeps its prize, R20). Each attempt draws from its own random stream, so
//   every other draw is the run's own. The block choice prices the expected loss in (the player knows
//   its own risk); a block it can never finish (chance 1) is not thawable for it.
// - Tool rows (R44, EconomyData `tool`, opts.tools): Cooling, Overheat Limit bought under
//   the minor purchase policy of the exhibit and follow slots (cheapest first, the saving rule, a pen
//   trip may pay for one), level n of each row once tool.zones[n - 1] is unlocked, Coins sink `Tool`
//   (sku <row><n>). Pets' tool stats (talents on show, huddles following, Frost aura) count when the
//   model happens to have them (OverheatLogic.stats: the pets' sum capped, the row added, the total
//   capped); the player never seeks them (their gain is not valued; conservative).
// - Warm vents (R30): Forge blocks are warm (x1.2 thaw speed) with WARM_SHARE (an assumption, below).
// - Field Notes (R28): the notes that depend on catches, block classes, rarities, Spark, variants,
//   Overdrive, vents, shells or the clock are modelled; a note counts only once its zone is unlocked
//   and pays notes.share x the next zone's unlock price once (rev 44; the last zone: its own price x
//   notes.lastStep). The player takes a visible block an open note wants (class, rarity,
//   variant, warm, shell, an Overdrive thaw; all shown before the thaw, R2). Spark stays hidden until grant. The
//   Forge note (rev 106 / 111) counts a crack whose last layer burst in Overdrive: every Overdrive thaw.
// - Weather (R22, WTH-02; geo.weather from Config/WeatherData, opts.weather false turns it off): one
//   weather per server, Clear Skies first, a new one every 600 s on the day clock's slots (never the
//   same twice; Aurora Night only in a night slot), drawn from its own random stream so every other
//   draw is unchanged. A thaw runs at the weather of its start (thaw speed inside the x40 cap); a catch
//   pays in the weather of the catch (catch Coins inside the x6 coin cap); a prize rolls its variant in
//   the weather it is rolled in (Aurora Night x2 the non-Normal chances, one draw as before). Snowfall's
//   shorter respawn changes nothing here: the model rerolls a cracked slot at once.

import { readFileSync } from "node:fs";
import { join } from "node:path";
import { LEGENDARY, SKILL_PREFERENCE, WIDE_NET_SHARE, bonusState, fitTier, followSlot, huddleValue, newRestClocks, restSpawned, restingTiers, skillEffect, skillStrength, speciesTable, steadyFactor, talentValue } from "./petmeta.mjs";

export const COIN_CAP = 1e18; // GAME_SPEC §6
export const BALANCE_LIMIT = 1e15; // ECO-02-AC3 / ECO-01-AC1: free-profile balance within the horizon
export const SPEED_CAP = 40; // R14
export const FTUE_WALK = 16; // §9 step 2: pen to the first zone 1 block, median pen, walk speed 16
// R42 overheat cost: the share of the thaw's beam time an overheated attempt had run (assumption: half
// on average; trace_sim's rates file holds no progress at the overheat)
export const OVERHEAT_SHARE = 0.5;
// The command that writes the measured overheat rates (OVH-01-AC2, not committed)
export const RATES_FILE = "tools/sim/out/overheat_rates.json";
export const RATES_COMMAND = "lune run tools/sim/trace_sim.luau --only overheat --check";
// Mode policies (opts.modes)
export const MODE_POLICIES = ["gated", "everywhere", "normal"];
// The Coins sink of each modelled purchase (Analytics.SINKS; rev 60 follow slots `Slot`, rev 106 `Tool`)
export const SINK_OF = { zone: "Zone", heater: "Heater", slot: "Slot", follow: "Slot", boots: "Boots", net: "Net", beam: "Beam", research: "Bestiary", tool: "Tool" };
// R30 warm vents. Assumption until WLD-03 builds them and a placement run measures it: 5 vents (spec
// 4-6) x pi x 14^2 studs of warm ground = 3,079 sq studs over the block band of a 240 x 440 zone
// (depth 0.06-0.93 and about 0.8 of the width: ~73,500 sq studs) = 4.2 %, rounded to 4 %.
export const WARM_SHARE = 0.04;
export const WARM_MULT = 1.2;
// R29 shell blocks: Coral Medium, Large, Titan and Core blocks, chance 0.25 (only the Coral note uses it)
export const SHELL_CHANCE = 0.25;
// R24: a 30-minute day of which the last 10 minutes are night; the server's phase is random per run
export const DAY_SECONDS = 1800;
export const NIGHT_FROM = 1200;

export const PEN = "pen";

// ---------------------------------------------------------------------------------------------------
// Data

// The standard ECO-03 baseline omits album claims. Opt in for combined runs.
export function readAlbumRules(root) {
	const economy = readFileSync(join(root, "src/shared/Config/Economy.luau"), "utf8");
	const album = readFileSync(join(root, "src/shared/Logic/AlbumLogic.luau"), "utf8");
	const table = economy.match(/Economy\.ALBUM_BIOME_BONUS\s*=\s*\{([^}]*)\}/)?.[1];
	const at = Number(album.match(/AlbumLogic\.ZONE_REWARD_AT\s*=\s*(\d+)/)?.[1]);
	if (!table) throw new Error("Missing Bestiary bonuses");
	const bonuses = {};
	for (const part of table.split(",")) {
		const m = part.trim().match(/^\[(\d+)\]\s*=\s*([0-9.]+)$/);
		if (!m || !(Number(m[2]) > 0) || bonuses[m[1]]) throw new Error("Invalid Bestiary bonus: " + part);
		bonuses[m[1]] = Number(m[2]);
	}
	if (!bonuses[at]) throw new Error("Missing Bestiary payout milestone");
	return { bonuses, at };
}

// R136. At equal stars, the shared evolution factor cancels. Check raw
// income before any rounding of the pen's aggregate Coins.
export function rarityCrossovers(D) {
	const rates = D.spark.factors;
	const low = D.rarities.find((r) => r.id === "epic").income * Math.min(...rates);
	const high = D.rarities.find((r) => r.id === "rare").income * Math.max(...rates);
	const issues = [];
	for (let i = 1; i < D.zones.length; i++) {
		const prev = D.zones[i - 1], next = D.zones[i];
		const epic = prev.income * low, rare = next.income * high;
		if (!(epic > rare)) issues.push(`R136 | ${prev.id} weakest Epic (${epic}) must beat ${next.id} strongest Rare (${rare})`);
	}
	return issues;
}

export function loadData(root) {
	const D = JSON.parse(readFileSync(join(root, "src/shared/Config/EconomyData.json"), "utf8"));
	// Spec rev 110: a variant with a `source` (Starfall, "comet") never comes from the ordinary roll
	// (Config/Economy keeps it out of VARIANTS); only the comet model (opts.comets) reads cometVariants.
	D.cometVariants = D.variants.filter((v) => v.source === "comet");
	D.variants = D.variants.filter((v) => v.source === undefined);
	return D;
}

// A copy of D with other zone unlock and heater prices (the report's "today's prices" columns).
export function withPrices(D, prices) {
	const out = structuredClone(D);
	prices.zones.forEach((p, i) => (out.zones[i].unlock = p));
	prices.heaters.forEach((p, i) => (out.heaters[i].price = p));
	return out;
}

export function pricesOf(D) {
	return { zones: D.zones.map((z) => z.unlock), heaters: D.heaters.map((h) => h.price) };
}

// Reads one or more numbers from a Luau file with a regex (no second copy of a Luau constant).
function luauNumbers(root, file, re) {
	const src = readFileSync(join(root, file), "utf8");
	const m = src.match(re);
	if (!m) throw new Error(`cannot read ${re} from ${file}`);
	return m.slice(1).map(Number);
}

// Chain geometry from the modules the game and the world builder use (ECO-01-AC3 route).
export function readGeometry(root) {
	const biomes = "src/shared/Config/Biomes.luau";
	const hub = "src/shared/HubLayout.luau";
	const [zoneLength] = luauNumbers(root, biomes, /Biomes\.ZONE_LENGTH = (-?[\d.]+)/);
	const [border] = luauNumbers(root, biomes, /Biomes\.BORDER = (-?[\d.]+)/);
	const [lobbyEdgeZ] = luauNumbers(root, biomes, /Biomes\.LOBBY_EDGE_Z = (-?[\d.]+)/);
	const [baseZ1] = luauNumbers(root, hub, /local BASE_Z = \{ (-?[\d.]+),/);
	const [baseX] = luauNumbers(root, hub, /local BASE_X = (-?[\d.]+)/);
	const [cx, , cz] = luauNumbers(root, hub, /collector = cf \* CFrame\.new\((-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\)/);
	const [eastFrom] = luauNumbers(root, hub, /local east = index > (\d+)/);
	if (eastFrom < 1) throw new Error("HubLayout: pen 1 is no longer in the west column; update the route");
	const [promptOut] = luauNumbers(root, "src/shared/Logic/ZoneLogic.luau", /ZoneLogic\.PROMPT_OUT = (-?[\d.]+)/);
	const [incomeCap] = luauNumbers(root, "src/shared/Config/Economy.luau", /Economy\.INCOME_MULT_CAP = (\d+)/);
	const [capSeconds] = luauNumbers(root, "src/shared/Config/Economy.luau", /Economy\.COLLECTOR_CAP_SECONDS = (\d+)/);
	// the wallet's real clamp (Wallet/EconomyLogic): 2^53 - 1, below the §6 cap of 1e18 (rev 15)
	const [maxCoins] = luauNumbers(root, "src/shared/Config/Economy.luau", /Economy\.MAX_COINS = (\d+)/);
	// R22 (WTH-02): the weather cycle the live model plays in
	const weather = readWeather(root);
	// rev 110 (SOC-02): the comet timer and prize rules, for opts.comets
	const comets = readComets(root);
	return makeGeometry({ zoneLength, border, lobbyEdgeZ, baseZ1, baseX, cx, cz, promptOut, capSeconds, incomeCap, maxCoins, weather, comets });
}

// Comets (SOC-02, spec rev 110): the timer, fall, fade and prize rules from Config/Comets.luau (no second
// copy): EVERY (seconds from the last comet's end), FALL, FADE, the class order, SHIFT and FLOOR.
export function readComets(root) {
	const file = "src/shared/Config/Comets.luau";
	const src = readFileSync(join(root, file), "utf8");
	const every = luauNumbers(root, file, /Comets\.EVERY = \{ (\d+), (\d+) \}/);
	const [fall] = luauNumbers(root, file, /Comets\.FALL = ([\d.]+)/);
	const [fade] = luauNumbers(root, file, /Comets\.FADE = (\d+)/);
	const [shift] = luauNumbers(root, file, /Comets\.SHIFT = (\d+)/);
	const floor = (src.match(/Comets\.FLOOR = "(\w+)"/) || [])[1];
	const classes = [...((src.match(/Comets\.CLASSES = \{([^}]*)\}/) || [])[1] || "").matchAll(/"(\w+)"/g)].map((m) => m[1]);
	const FLOORS = ["common", "uncommon", "rare", "epic", "legendary", "mythic", "celestial", "transcendent", "divine"];
	if (!FLOORS.includes(floor) || classes.length === 0) throw new Error(`cannot read the comet rules from ${file}`);
	return { every, fall, fade, shift, floor: FLOORS.indexOf(floor), classes };
}

// Positions are PEN (pen 1's collector pad) or a distance along the chain's centre line from the
// lobby gate (0) towards the last zone. Pen 1 is the first of the west column (HubLayout.baseFrame):
// centre (-BASE_X, BASE_Z[1]) facing +X, so its local right is +Z and local -Z is +X.
export function makeGeometry(g) {
	const collector = { x: -g.baseX - g.cz, z: g.baseZ1 + g.cx };
	const toGate = Math.hypot(collector.x, collector.z - g.lobbyEdgeZ);
	const entry = (k) => g.border + (k - 1) * (g.zoneLength + g.border); // zone k's entry edge
	const mid = (k) => entry(k) + g.zoneLength / 2;
	// the unlock prompt of zone k's frost barrier: the border's middle plus PROMPT_OUT on the open side
	const barrier = (k) => entry(k) - g.border / 2 - g.promptOut;
	const dist = (a, b) => {
		if (a === PEN && b === PEN) return 0;
		if (a === PEN) return toGate + b;
		if (b === PEN) return toGate + a;
		return Math.abs(a - b);
	};
	return { ...g, collector, toGate, entry, mid, barrier, dist };
}

export const walkSpeed = (D, level) => D.boots.walkSpeed + D.boots.speedStep * level;

// ---------------------------------------------------------------------------------------------------
// Weather (R22, WTH-02): the list, weights and effects from Config/WeatherData.luau (no second copy),
// the slot length, the first weather, the night part of the day (Config/DayNightData) and the x6 coin
// multiplier cap (Config/Economy).

export function readWeather(root) {
	const file = "src/shared/Config/WeatherData.luau";
	const src = readFileSync(join(root, file), "utf8");
	const [duration] = luauNumbers(root, file, /WeatherData\.DURATION = (\d+)/);
	const first = (src.match(/WeatherData\.FIRST = "(\w+)"/) || [])[1];
	const [cycle] = luauNumbers(root, "src/shared/Config/DayNightData.luau", /DayNightData\.CYCLE = (\d+)/);
	const [day] = luauNumbers(root, "src/shared/Config/DayNightData.luau", /DayNightData\.DAY = (\d+)/);
	const [coinCap] = luauNumbers(root, "src/shared/Config/Economy.luau", /Economy\.COIN_MULT_CAP = (\d+)/);
	const list = [];
	const re = /id = "(\w+)",\s*weight = ([\d.]+),\s*(nightOnly = true,\s*)?effects = \{([^}]*)\}/g;
	for (const m of src.matchAll(re)) {
		const effects = {};
		for (const e of m[4].matchAll(/(\w+) = ([\d.]+)/g)) effects[e[1]] = Number(e[2]);
		list.push({ id: m[1], weight: Number(m[2]), nightOnly: Boolean(m[3]), effects });
	}
	if (!first || list.length < 2 || !list.some((w) => w.id === first)) throw new Error(`cannot read the weather list from ${file}`);
	return { duration, first, list, cycle, day, coinCap };
}

// WeatherLogic.next: weighted over the weathers that may follow `previous` in this slot (never the same,
// night-only ones only at night); `roll` in [0, 1).
export function weatherNext(W, previous, roll, night) {
	const ok = (w) => w.id !== previous && (!w.nightOnly || night);
	const total = W.list.reduce((a, w) => a + (ok(w) ? w.weight : 0), 0);
	let r = Math.min(Math.max(roll, 0), 0.999999) * total;
	let last = W.first;
	for (const w of W.list) {
		if (!ok(w)) continue;
		last = w.id;
		if (r < w.weight) return w.id;
		r -= w.weight;
	}
	return last;
}

// WeatherLogic.effects with its defaults (1 = no change).
export function weatherEffects(W, id) {
	const w = W && W.list.find((x) => x.id === id);
	const e = (w && w.effects) || {};
	return { thawSpeed: e.thawSpeed ?? 1, catchCoins: e.catchCoins ?? 1, variantChance: e.variantChance ?? 1, respawnSeconds: e.respawnSeconds };
}

// A server's weather cycle from its first slot (server time 0, Clear Skies); its own random stream.
export function newWeatherCycle(W, seed) {
	return { W, rng: mulberry32((seed ^ 0x2545f491) >>> 0), ids: [W.first] };
}

// Whether the weather slot k falls at night (DayNightLogic.slotIsNight: most of it after DAY).
export function weatherSlotNight(W, k) {
	return ((k * W.duration + W.duration / 2) % W.cycle) >= W.day;
}

// The weather at server time t (seconds since the cycle's first slot).
export function weatherAt(cycle, t) {
	const k = Math.max(0, Math.floor(t / cycle.W.duration));
	while (cycle.ids.length <= k) {
		const i = cycle.ids.length;
		cycle.ids.push(weatherNext(cycle.W, cycle.ids[i - 1], cycle.rng(), weatherSlotNight(cycle.W, i)));
	}
	return cycle.ids[k];
}

// ---------------------------------------------------------------------------------------------------
// Random

export function mulberry32(seed) {
	let a = seed >>> 0;
	return () => {
		a = (a + 0x6d2b79f5) >>> 0;
		let t = a;
		t = Math.imul(t ^ (t >>> 15), t | 1);
		t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

export function pick(weights, rng) {
	const total = weights.reduce((a, b) => a + b, 0);
	let r = rng() * total;
	for (let i = 0; i < weights.length; i++) {
		r -= weights[i];
		if (r < 0) return i;
	}
	return weights.length - 1;
}

// ---------------------------------------------------------------------------------------------------
// Exhibit (R7): pets are { income, grade }; `reserve` is the collection off show, strongest first.

export function newExhibit() {
	return { shown: [], reserve: [] };
}

function insertSorted(list, pet) {
	let i = list.length;
	while (i > 0 && list[i - 1].income < pet.income) i--;
	list.splice(i, 0, pet);
}

// ExhibitLogic.fill: empty active slots take the strongest pets not on show; pets on show stay.
export function exhibitFill(ex, slots) {
	let changed = false;
	while (ex.shown.length < slots && ex.reserve.length > 0) {
		ex.shown.push(ex.reserve.shift());
		changed = true;
	}
	return changed;
}

// A catch joins the collection and only fills a free slot (Exhibit.autoFill on catch). Pets beyond
// `keep` off show are released (R7: free, so the 500 cap never limits the model): only the strongest
// `keep` (= the most slots) can ever be shown again.
export function exhibitCatch(ex, pet, slots, keep) {
	insertSorted(ex.reserve, pet);
	if (ex.reserve.length > keep) ex.reserve.length = keep;
	return exhibitFill(ex, slots);
}

// ExhibitLogic.best ("Best pets"): the strongest `slots` pets go on show.
export function exhibitBest(ex, slots, keep) {
	const all = ex.shown.concat(ex.reserve).sort((a, b) => b.income - a.income);
	ex.shown = all.slice(0, slots);
	ex.reserve = all.slice(slots, slots + keep);
}

export function exhibitIncome(ex) {
	let sum = 0;
	for (const p of ex.shown) sum += p.income;
	return sum;
}

// Optional evolution policy for pacing experiments. At most one active earner goes into each
// merge. The player locks the remaining earners and followers and selects the anchor.
// No trading or bulk crafting. Reuse the anchor object so neither the slot nor any cached
// reference can resurrect a consumed copy. `list` contains one species in descending income order.
export function evolveCopies(D, ex, list, incoming, stats, onResult) {
	const { inputs, maxStar, incomePerStar } = D.evolution;
	let current = incoming;
	let actions = 0;
	while (current.stars < maxStar) {
		const matches = list.filter((p) => p.place !== "follow" && p.variant === current.variant && p.stars === current.stars);
		const anchor = matches.find((p) => p.place === "show") ?? matches[0];
		const stored = matches.filter((p) => p !== anchor && p.place === "stored");
		if (stored.length < inputs - 1) break;
		const partners = stored.sort((a, b) => a.factor - b.factor || a.size - b.size || a.uid - b.uid).slice(0, inputs - 1);
		const group = [anchor, ...partners];
		const best = group.reduce((a, b) => a.factor >= b.factor ? a : b);
		const spent = new Set(partners);
		for (const p of spent) list.splice(list.indexOf(p), 1);
		ex.reserve = ex.reserve.filter((p) => !spent.has(p));
		anchor.income = best.income * incomePerStar;
		anchor.grade = best.grade;
		anchor.factor = best.factor;
		anchor.size = Math.max(...group.map((p) => p.size));
		anchor.stars++;
		onResult?.(anchor.stars);
		actions++;
		stats[anchor.stars] = (stats[anchor.stars] || 0) + 1;
		list.sort((a, b) => b.income - a.income);
		ex.reserve.sort((a, b) => b.income - a.income);
		current = anchor;
	}
	return actions;
}

// ---------------------------------------------------------------------------------------------------
// Collector (R8, ExhibitLogic.accrue): capped at capSeconds of the current income; a store above the
// cap (income dropped) is kept, never cut.

export function collectorAccrue(stored, ips, dt, capSeconds) {
	if (!(ips > 0) || !(dt > 0)) return stored;
	return Math.min(stored + ips * dt, Math.max(Math.min(Number.MAX_SAFE_INTEGER, ips * capSeconds), stored));
}

// A transfer uses the room left in the wallet. Compare whole coins before
// adding them, so a fractional remainder cannot round up at the safe limit.
export function collectibleCoins(stored, coins, cap) {
	return Math.min(Math.floor(stored), Math.max(0, cap - Math.ceil(coins)));
}

// Bonuses.tick keeps an earlier payment when the follower changes. A
// stronger Magnet can shorten the wait. Storing the last one clears it.
export function magnetDeadline(now, due, interval) {
	if (!interval) return undefined;
	return Math.min(due ?? Infinity, now + interval);
}

// ---------------------------------------------------------------------------------------------------
// Zone gate (R13, ZoneLogic.check): chain order and Coins; no heater requirement. `highest` is the
// highest unlocked zone (0-based), `target` the zone asked for (0-based).

export function zoneCheck(D, highest, target, coins) {
	if (target !== highest + 1 || !D.zones[target]) return { ok: false, reason: "order" };
	if (coins < D.zones[target].unlock) return { ok: false, reason: "not enough coins" };
	return { ok: true };
}

// ---------------------------------------------------------------------------------------------------
// Spark (R26, §3 Spark)

// The first grade (0-based) whose cumulative weight reaches r (an integer 1..10000).
export function sparkGrade(r, weights) {
	let acc = 0;
	for (let i = 0; i < weights.length; i++) {
		acc += weights[i];
		if (r <= acc) return i;
	}
	return weights.length - 1;
}

export function sparkRoll(rng, weights) {
	return sparkGrade(1 + Math.floor(rng() * 10000), weights);
}

export function sparkMean(spark) {
	return spark.weights.reduce((a, w, i) => a + w * spark.factors[i], 0) / 10000;
}

// AC6 / §3 Spark tuning bounds; returns a list of problems (empty when the table is valid).
export function sparkProblems(spark) {
	const out = [];
	if (!spark || !Array.isArray(spark.weights) || !Array.isArray(spark.factors)) return ["spark table missing"];
	if (spark.weights.length !== 9 || spark.factors.length !== 9) out.push("9 grades expected");
	if (spark.weights.reduce((a, b) => a + b, 0) !== 10000) out.push("weights must sum to 10000");
	if (spark.weights.some((w) => !Number.isInteger(w) || w < 1)) out.push("weights must be whole and >= 1");
	for (let i = 1; i < spark.factors.length; i++) if (!(spark.factors[i] > spark.factors[i - 1])) out.push(`factor ${i + 1} does not rise`);
	const hi = Math.max(...spark.factors);
	const lo = Math.min(...spark.factors);
	if (!(hi / lo < 1.5)) out.push("highest / lowest factor must stay below 1.5");
	return out;
}

// ---------------------------------------------------------------------------------------------------
// Thaw (R14) in a power mode (R43). `work` = class seconds / min(1, heat / full-speed heat)^exponent
// (the time at speed 1; rev 124: Heat above the full-speed heat no longer melts faster); `speed` = the
// R14 factor before the mode; the mode's melt speed is inside the x40 cap; a layer melted entirely in
// the mode closes at `burst` of its line length (1 for all modes).
// Assumption: thaw time is proportional to the line length closed.
export function modeSeconds(work, speed, m) {
	return (work * m.burst) / Math.min(SPEED_CAP, speed * m.melt);
}

// Whether a mode is open with zones 0..highest unlocked (R43: `opens` = the zone whose unlock opens it).
export function modeOpen(D, mode, highest) {
	const opens = D.power[mode].opens;
	return opens === undefined || D.zones.findIndex((z) => z.id === opens) <= highest;
}

// The mode the modelled player thaws a block of class `clsId` in, with zones 0..highest unlocked.
// "gated" (§6 rev 106 / rev 109): Overdrive on Small and Medium blocks once it is open, else Normal;
// "everywhere": Overdrive on every block once it is open; "normal": Normal only.
export const OD_CLASSES = ["small", "medium"];
export function modeFor(D, policy, highest, clsId) {
	if (policy === "normal" || !modeOpen(D, "overdrive", highest)) return "normal";
	if (policy === "everywhere") return "overdrive";
	return OD_CLASSES.includes(clsId) ? "overdrive" : "normal";
}

// ---------------------------------------------------------------------------------------------------
// Tool stats (R44) and overheats (R42) at the rates trace_sim measures (OVH-01-AC2)

// The modelled tool stats (ToolStatsLogic.fromSources / stats): `levels` = the Upgrades row levels
// { cooling, capacity }; `pets` = the capped pet totals per talent kind (BonusLogic totals:
// talents on show + huddles following); `aura` = the strongest Frost aura Cooling. Per stat the pets'
// sum is capped, Frost aura is added up to overheat.auraCap (Cooling), then the row, then the total cap.
const ROW_STAT = { cooling: "cooling", capacity: "limit" };
const STAT_KIND = { cooling: "cooling", limit: "capacity" };
export function toolStats(D, levels = {}, pets = {}, aura = 0) {
	const O = D.overheat;
	const out = {};
	for (const stat of Object.keys(STAT_KIND)) {
		const clamp = (v, cap) => (typeof v === "number" && v === v ? Math.min(Math.max(v, 0), cap) : 0);
		let v = clamp(pets[STAT_KIND[stat]], D.talents.caps[STAT_KIND[stat]] || 0);
		if (stat === "cooling") v += clamp(aura, O.auraCap);
		const row = Object.keys(ROW_STAT).find((r) => ROW_STAT[r] === stat);
		const lvl = Math.min(Math.max(Math.floor(levels[row] || 0), 0), D.tool.max);
		v += clamp(lvl * D.tool.steps[row], O.caps[stat]);
		out[stat] = Math.min(v, O.caps[stat]);
	}
	return out;
}

// The Upgrades row level the modelled player may buy next: { level (1-based), price, zone (0-based) },
// or undefined at the max. Level n opens when tool.zones[n - 1] is unlocked and costs tool.prices[n - 1].
export function toolLevel(D, row, have) {
	const T = D.tool;
	if (!T.rows.includes(row) || have >= T.max) return undefined;
	return { row, level: have + 1, price: T.prices[have], zone: D.zones.findIndex((z) => z.id === T.zones[have]) };
}

// Reads the trace_sim overheat rates; throws (naming the command) when the file is missing.
export function readOverheatRates(root, file = RATES_FILE) {
	let text;
	try {
		text = readFileSync(join(root, file), "utf8");
	} catch {
		throw new Error(`${file} is missing: run \`${RATES_COMMAND}\` from the repository root first (the overheat rates are measured, never assumed zero)`);
	}
	const R = JSON.parse(text);
	if (!Array.isArray(R.cells) || R.cells.length === 0) throw new Error(`${file}: no rate cells; re-run \`${RATES_COMMAND}\``);
	return R;
}

// The overheat model of one modelled hand: cells by `zone/class/mode`, and per class and mode the
// curve of measured chances over the zones' capacities (OVH-01: zones 2-8, neutral stats).
const BEAM_STEP = 5;
function validDemand(values, count) {
	return Array.isArray(values) && count > 0 && values.length === count &&
		values.every(x => Number.isFinite(x) && x >= 0);
}

export function overheatModel(D, rates, hand) {
	const cells = new Map();
	for (const c of rates.cells) {
		if (c.player !== hand) continue;
		const needsTrace = c.mode === "overdrive" && (hand === "novice" || hand === "steady");
		if ((needsTrace || c.demand !== undefined) && (!validDemand(c.demand, c.n) ||
			c.demand.filter(x => x >= D.overheat.capacity[c.zone] - 1e-9).length !== c.over)) {
			throw new Error(`invalid overheat demand for ${hand}/${c.zone}/${c.cls}/${c.mode}. Run ${RATES_COMMAND}`);
		}
		if (needsTrace || c.beamDemand !== undefined) {
			for (let level = BEAM_STEP; level <= D.beam.maxLevel; level += BEAM_STEP) {
				if (!validDemand(c.beamDemand?.[level], c.n)) {
					throw new Error(`missing Beam ${level} demand for ${hand}/${c.zone}/${c.cls}. Run ${RATES_COMMAND}`);
				}
			}
		}
		cells.set(`${c.zone}/${c.cls}/${c.mode}`, c);
	}
	if (cells.size === 0) throw new Error(`overheat rates: no cells for the hand "${hand}"`);
	const curves = new Map();
	for (const cls of D.classes) {
		for (const mode of D.power.order) {
			const pts = [];
			for (const z of D.zones) {
				const cap = D.overheat.capacity[z.id] || 0;
				const c = cells.get(`${z.id}/${cls.id}/${mode}`);
				if (cap > 0 && c && c.n > 0) pts.push({ cap, p: c.over / c.n });
			}
			pts.sort((a, b) => a.cap - b.cap);
			// conservative non-increasing envelope: a capacity's chance is at least that of any wider one
			for (let i = pts.length - 2; i >= 0; i--) pts[i].p = Math.max(pts[i].p, pts[i + 1].p);
			curves.set(`${cls.id}/${mode}`, pts);
		}
	}
	const n = [...cells.values()].reduce((a, c) => a + c.n, 0);
	const over = [...cells.values()].reduce((a, c) => a + c.over, 0);
	return { hand, cells, curves, n, over, perCell: rates.meta && rates.meta.blocksPerCell };
}

// The chance on a curve at capacity `cap` (linear between points, held outside them).
export function curveAt(pts, cap) {
	if (!pts || pts.length === 0) return undefined;
	if (cap <= pts[0].cap) return pts[0].p;
	for (let i = 1; i < pts.length; i++) {
		if (cap <= pts[i].cap) {
			const a = pts[i - 1];
			const b = pts[i];
			return a.p + ((b.p - a.p) * (cap - a.cap)) / (b.cap - a.cap);
		}
	}
	return pts[pts.length - 1].p;
}

// Same as OverheatLogic.tool for ordinary blocks. The zone opening Low keeps
// its power tutorial on brittle ice. Shatter ignores modes in every zone.
export function hasMeter(D, id, ratio) {
	return D.overheat.capacity[id] > 0 && ratio < D.overheat.shatter &&
		(ratio < D.overheat.brittle || id === D.power.low.opens);
}

// The chance that one attempt overheats (R42): 0 without a meter.
// Otherwise use the measured chance of the zone, class and mode, lowered by
// Cooling and Overheat Limit through the room capacity x (1 + limit) / (1 - cooling) on the curve.
export function overheatChance(D, model, zoneId, clsId, mode, P, stats) {
	if (!model) return 0;
	const cap = D.overheat.capacity[zoneId] || 0;
	if (!hasMeter(D, zoneId, P)) return 0;
	const c = model.cells.get(`${zoneId}/${clsId}/${mode}`);
	if (!c || !(c.n > 0)) throw new Error(`overheat rates: no cell ${zoneId}/${clsId}/${mode} for ${model.hand}`);
	const p = c.over / c.n;
	const cool = stats ? Math.min(stats.cooling || 0, 0.99) : 0;
	const room = stats ? (1 + (stats.limit || 0)) / (1 - cool) : 1;
	// Sustained Overdrive never cools on target. Rescale the measured heat of
	// each entire trace, keeping the same aim path. A vent adds one share of
	// capacity. This ignores the small vent overshoot and wider mastery corridor.
	if (mode === "overdrive" && c.demand) {
		const base = D.power.overdrive.overheat;
		const penalty = 1 + (base - 1) * (1 - (stats?.mastery || 0));
		const ceiling = cap * room * (1 + (stats?.emergency || 0)) * base / penalty;
		// Use the same seeds at both bracketing Beam levels. Interpolate
		// observed risks, not heat values across the failure threshold.
		const level = Math.max(0, Math.min(stats?.beam || 0, D.beam.maxLevel));
		const low = Math.floor(level / BEAM_STEP) * BEAM_STEP;
		const risk = step => {
			let failed = 0;
			for (const peak of step === 0 ? c.demand : c.beamDemand[step]) {
				if (peak >= ceiling - 1e-9) failed++;
			}
			return failed / c.n;
		};
		const a = risk(low);
		return level === low ? a : a + (risk(low + BEAM_STEP) - a) * (level - low) / BEAM_STEP;
	}
	if (!(room > 1) || p === 0) return p;
	const q = curveAt(model.curves.get(`${clsId}/${mode}`), cap * room);
	return q === undefined ? p : Math.min(p, q);
}

// The expected cost of overheats on one block (R42): attempts until a crack are geometric, so the
// expected overheats are p / (1 - p), each costing `share` of the thaw's beam time, the cooldown and
// the walk and aim to a block again. Infinity when the block can never be finished (p >= 1).
export function overheatExpect(D, p, thaw, share = OVERHEAT_SHARE) {
	if (!(p > 0)) return { overheats: 0, lost: 0 };
	if (p >= 1) return { overheats: Infinity, lost: Infinity };
	const overheats = p / (1 - p);
	return { overheats, lost: overheats * overheatLoss(D, thaw, share) };
}
export const overheatLoss = (D, thaw, share = OVERHEAT_SHARE) => share * thaw + D.overheat.cooldown + D.thaw.overheadSeconds;

// ---------------------------------------------------------------------------------------------------
// 2 significant digits, half up (Logic/DailyLogic.nice): Field Note Coins, VIP daily, Coin Packs. Spec
// rev 168 removed the free daily reward (its payout, the §11 ceiling and the first-claim runs) from the
// game and from this model.

export function nice(n) {
	if (!(n > 0) || !isFinite(n)) return 0;
	let step = 1;
	while (n >= 100 * step) step *= 10;
	return Math.floor(n / step + 0.5) * step;
}

// ---------------------------------------------------------------------------------------------------
// Field Notes (R28, §3 Zone pacing). `kind` decides how the model checks a note; kinds the model
// cannot check say why. `inZone`: the block or catch must be in the note's zone.

// Rev 111 (ACH-01, ZON-03): the Field Notes are the 36 Coins-paying zone achievements of
// src/shared/Config/Achievements.luau (same ids, rules and Coins). `zoneAchievements` reads that file's
// zone rows: `Z({ id = "...", zone = "...", ..., reward = COINS | beam(..) | ..., needs = "..." })`
// (one `Z(` call per row, balanced parentheses) and its `Achievements.MECHANICS = { ... }` block.
export function zoneAchievements(luauSource) {
	const mech = {};
	const block = luauSource.match(/Achievements\.MECHANICS\s*=\s*\{([\s\S]*?)\}/);
	if (block) for (const m of block[1].matchAll(/(\w+)\s*=\s*(true|false)/g)) mech[m[1]] = m[2] === "true";
	const rows = [];
	const re = /(^|\n)\s*Z\(/g;
	let m;
	while ((m = re.exec(luauSource))) {
		let depth = 1;
		let i = re.lastIndex;
		while (i < luauSource.length && depth > 0) {
			const ch = luauSource[i];
			if (ch === "(") depth += 1;
			else if (ch === ")") depth -= 1;
			i += 1;
		}
		const body = luauSource.slice(re.lastIndex, i - 1);
		const id = body.match(/\bid\s*=\s*"([\w.]+)"/);
		const zone = body.match(/\bzone\s*=\s*"(\w+)"/);
		const needs = body.match(/\bneeds\s*=\s*"(\w+)"/);
		if (id && zone) rows.push({ id: id[1], zone: zone[1], coins: /\breward\s*=\s*COINS\b/.test(body), needs: needs ? needs[1] : undefined });
	}
	return { rows, mech };
}

// The game's Coins-paying zone achievements (the 36 carried Field Notes) that wait for a mechanic not
// built yet: `needs = "x"` with Achievements.MECHANICS.x false. Read from the source, so the
// current-build column follows the game.
export function notesWaiting(luauSource) {
	const { rows, mech } = zoneAchievements(luauSource);
	const off = new Set();
	for (const r of rows) if (r.coins && r.needs && mech[r.needs] !== true) off.add(r.id);
	return off;
}

// Rev 111 (ACH-01-AC4): the Income Rush achievement grants (x2 exhibit income for `minutes`, added to
// boosts.incomeUntil from the later of now and its end, at most BOOST_MAX_SECONDS ahead) at the modelled
// moment of their goal: Full Gallery when 10 pets are on show, Pack Leader at the 5th follow slot. Spec
// rev 168: Week of Thaws (the 7th Daily claim, modelled at 6 h of play) went with the daily reward.
// Rev 151 (owner: Embers removed): the rows that gave an Ember give Income Rush instead: each zone's
// found12 (12 species of that zone found; needs the pet meta, whose catalogue knows the species' zone)
// and Deep Research (research level 4); the 140-found Bestiary milestone (Config/Economy
// ALBUM_GLOBAL) too.
export const ACH_BOOSTS = {
	"gen.gallery": 10,
	"gen.pack": 15,
	"birch.found12": 10,
	"amber.found12": 10,
	"coral.found12": 10,
	"pine.found12": 10,
	"forge.found12": 10,
	"grotto.found12": 10,
	"polar.found12": 10,
	"sanctum.found12": 10,
	"gen.research": 15,
};
export const ACH_GALLERY = 10;
export const ACH_PACK = 5;
export const ACH_FOUND_ZONE = 12;
export const ACH_RESEARCH = 4;
export const ALBUM_RUSH = { 140: 15 }; // Config/Economy.ALBUM_GLOBAL: species found in all -> minutes
// every Income Rush grant the model plays (achBoosts): achievement ids and the Bestiary's `found<n>`
export const RUSH_GRANTS = { ...ACH_BOOSTS, ...Object.fromEntries(Object.entries(ALBUM_RUSH).map(([n, m]) => [`found${n}`, m])) };
export const BOOST_MAX_SECONDS = 4 * 3600; // R14, Logic/PurchaseLogic.BOOST_MAX_SECONDS

export const NOTES = [
	{ id: "birch.catch5", zone: 0, kind: "catch", n: 5, inZone: true, text: "catch 5 pets in Birch" },
	{ id: "birch.medium", zone: 0, kind: "thaw", classes: ["medium"], n: 1, text: "thaw a Medium block" },
	{ id: "birch.sparkB", zone: 0, kind: "spark", min: 5, text: "catch a pet with Spark B or better" },
	{ id: "amber.dig", zone: 1, kind: "twist", value: "dig", text: "catch a digging pet" },
	{ id: "amber.large", zone: 1, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Amber" },
	{ id: "amber.star2", zone: 1, kind: "evolve", stars: 2, text: "evolve a pet to ★2" },
	{ id: "coral.shell", zone: 2, kind: "shell", text: "crack a shell block" },
	{ id: "coral.vanish", zone: 2, kind: "archetype", value: "phantom", text: "catch a pet that vanishes" },
	{ id: "coral.large", zone: 2, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Coral" },
	{ id: "coral.rare3", zone: 2, kind: "rarity", min: 2, n: 3, inZone: true, text: "catch 3 Rare-or-better pets in Coral" },
	{ id: "pine.night", zone: 3, kind: "nightSpecies", text: "catch a night species" },
	{ id: "pine.large", zone: 3, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Pine" },
	{ id: "pine.sparkA", zone: 3, kind: "spark", min: 6, text: "catch a pet with Spark A or better" },
	{ id: "pine.catch25", zone: 3, kind: "catch", n: 25, inZone: true, text: "catch 25 pets in Pine" },
	{ id: "forge.overdrive", zone: 4, kind: "overdrive", text: "burst a layer in Overdrive" },
	{ id: "forge.warm", zone: 4, kind: "warm", text: "thaw a warm block" },
	{ id: "forge.large", zone: 4, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Forge" },
	{ id: "forge.epic", zone: 4, kind: "rarity", min: 3, n: 1, inZone: true, text: "catch an Epic-or-better pet in Forge" },
	{ id: "forge.catch40", zone: 4, kind: "catch", n: 40, inZone: true, text: "catch 40 pets in Forge" },
	{ id: "grotto.large", zone: 5, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Grotto" },
	{ id: "grotto.epic2", zone: 5, kind: "rarity", min: 3, n: 2, inZone: true, text: "catch 2 Epic-or-better pets in Grotto" },
	{ id: "grotto.variant", zone: 5, kind: "variant", inZone: true, text: "catch a Frost, Golden or Crystal pet in Grotto" },
	{ id: "grotto.catch50", zone: 5, kind: "catch", n: 50, inZone: true, text: "catch 50 pets in Grotto" },
	{ id: "grotto.star3", zone: 5, kind: "evolve", stars: 3, text: "evolve a pet to ★3" },
	{ id: "polar.slide", zone: 6, kind: "twist", value: "slide", text: "catch a sliding pet" },
	{ id: "polar.slick", zone: 6, kind: "none", why: "where the chase ends (slick ice)", text: "catch a pet on slick ice" },
	{ id: "polar.large", zone: 6, kind: "thaw", classes: ["large"], n: 1, inZone: true, text: "thaw a Large block in Polar" },
	{ id: "polar.epic3", zone: 6, kind: "rarity", min: 3, n: 3, inZone: true, text: "catch 3 Epic-or-better pets in Polar" },
	{ id: "polar.night", zone: 6, kind: "night", inZone: true, text: "catch a pet at night in Polar" },
	{ id: "polar.catch60", zone: 6, kind: "catch", n: 60, inZone: true, text: "catch 60 pets in Polar" },
	{ id: "sanctum.rite", zone: 7, kind: "thaw", classes: ["large", "titan", "core"], n: 1, inZone: true, text: "thaw a rite block" },
	{ id: "sanctum.legendary", zone: 7, kind: "rarity", min: 4, n: 1, inZone: true, text: "catch a Legendary-or-better pet in the Sanctuary" },
	{ id: "sanctum.sparkS", zone: 7, kind: "spark", min: 7, text: "catch a pet with Spark S or better" },
	{ id: "sanctum.large5", zone: 7, kind: "thaw", classes: ["large"], n: 5, inZone: true, text: "thaw 5 Large blocks in the Sanctuary" },
	{ id: "sanctum.catch80", zone: 7, kind: "catch", n: 80, inZone: true, text: "catch 80 pets in the Sanctuary" },
	{ id: "sanctum.ray", zone: 7, kind: "none", why: "species (all of a biome: 15, the Grotto 16 since rev 145)", text: "light a Sun Gate ray" },
];

// R28 (rev 44): a share of the next zone's unlock price, rounded to 2 significant digits (`nice`); the
// Sanctuary (no next zone) counts its own price x notes.lastStep.
export function notesBase(D, zoneIndex) {
	const next = D.zones[zoneIndex + 1];
	return next ? next.unlock : D.zones[zoneIndex].unlock * D.notes.lastStep;
}
export function notesReward(D, zoneIndex) {
	return nice(D.notes.share * notesBase(D, zoneIndex));
}

// Progress of one note on one crack + catch event; returns the new count (done when >= note.n || 1).
export function noteStep(note, count, e) {
	if (note.kind === "evolve") return e.stars >= note.stars ? count + 1 : count;
	if (e.stars !== undefined || (note.inZone && e.zone !== note.zone)) return count;
	switch (note.kind) {
		case "catch":
			return count + 1;
		case "thaw":
			return note.classes.includes(e.cls) ? count + 1 : count;
		case "rarity":
			return e.rarity >= note.min ? count + 1 : count;
		case "spark":
			return e.grade !== undefined && e.grade >= note.min ? count + 1 : count;
		case "variant":
			return e.variant !== "normal" ? count + 1 : count;
		case "shell":
			return e.shell ? count + 1 : count;
		case "warm":
			return e.warm ? count + 1 : count;
		case "overdrive":
			return e.overdrive ? count + 1 : count;
		case "nightSpecies":
			return e.nightSpecies ? count + 1 : count;
		case "twist":
		case "archetype":
			return e[note.kind] === note.value ? count + 1 : count;
		case "night":
			return e.night ? count + 1 : count;
		default:
			return count;
	}
}

// ---------------------------------------------------------------------------------------------------
// Block economics shared by both models

function rarityWeights(cls, zone) {
	return cls.weights.map((w, i) => (zone.mix[i] > 0 ? w : 0));
}

// One draw (IceLogic.rollVariant); `mult` (R22 Aurora Night x2) multiplies every non-Normal chance.
function rollVariant(D, rng, mult = 1) {
	const r = rng();
	let acc = 0;
	for (const v of [...D.variants.slice(1)].reverse()) {
		acc += v.chance * mult;
		if (r < acc) return v;
	}
	return D.variants[0];
}

// Pet income at star 1 (§3, rev 51: size is visual only; `sizeIncome` is the rev 44 rule x size).
// Rev 122 (owner): the variant is visual only; `_variant` stays in the signature for the call sites.
export function petIncome(D, zone, rarity, _variant, factor, size, sizeIncome = false, species) {
	if (species?.types?.includes("Fairy")) return 0;
	return zone.income * D.rarities[rarity].income * (sizeIncome ? size : 1) * factor;
}

// Static per zone x class: rarity weights, their total and the expected income at zone base 1.
function blockTable(D, sizeIncome = false) {
	return D.zones.map((zone) =>
		D.classes.map((cls) => {
			const w = rarityWeights(cls, zone);
			const total = w.reduce((a, b) => a + b, 0);
			const allowed = !(zone.spawnCaps && zone.spawnCaps[cls.id] === 0) && total > 0;
			const eRarity = total > 0 ? w.reduce((acc, wi, i) => acc + (wi / total) * D.rarities[i].income, 0) : 0;
			const eSize = sizeIncome ? (cls.size[0] + cls.size[1]) / 2 : 1;
			return { zone, cls, w, total, allowed, eInc: zone.income * eRarity * eSize };
		}),
	);
}

// R19 rev 51 (CatchLogic.ringSeconds at the zone's gear): `seconds` (the rarity's catch midpoint)
// x (1 + catch.zoneTimeStep)^(k-1) + catch.zoneRunUp x (k-1) + the zone's approach correction. Held by
// tools/sim/catch_sim.luau --check.
export function zoneRing(D, zone, seconds) {
	const k = Math.max(0, D.zones.indexOf(zone));
	const adjust = D.catch.approachAdjustment?.[zone.id] ?? 0;
	return seconds * Math.pow(1 + (D.catch.zoneTimeStep || 0), k) + (D.catch.zoneRunUp || 0) * k + adjust;
}

// Spec rev 100: Speed has boots.perGear levels per zone gear step, so Boots counts as level ÷ perGear
// (CatchLogic.bootsGear).
export const bootsGear = (D, level) => level / (D.boots.perGear || 1);

// Relative time against zone-matched gear, using both parts of CatchLogic.fillRate.
// Speed and Net affect the exponent. Net also directly increases the rate, even
// beyond the point where gearFactor reaches its floor.
export function catchFactor(D, zone, boots, net) {
	const gear = (bootsGear(D, boots) + net) / 2;
	const lead = gear - zone.gear;
	const extra = Math.max(0, lead - D.catch.fullLead);
	const tail = D.catch.extraLeadByZone?.[zone.id] ?? D.catch.extraLead;
	const effective = lead - extra + extra / (1 + extra / tail);
	const factor = Math.min(D.catch.maxFactor, Math.max(D.catch.minFactor, Math.pow(D.catch.gearRatio, -effective)));
	const target = 1 + D.net.rateStep * Math.min(zone.gear, D.net.maxLevel);
	const rate = 1 + D.net.rateStep * Math.min(Math.max(0, net), D.net.maxLevel);
	return factor * (target / rate);
}

const levelPrice = (track, level) => Math.floor(track.base * Math.pow(track.growth, level)); // level -> level + 1
export { levelPrice };

// ---------------------------------------------------------------------------------------------------
// Live play model (ECO-02-AC1). opts: spark (default true), notes (true), modes ("gated", R43),
// overheat (an overheatModel; none: no overheats), tools (false: the R44 rows are not bought), sizeIncome (false: rev 51 income; true: the rev 44 income x size), zoneCatch (true: the rev 51 zone
// catch curve), stopAtZone (1-based: stop when it unlocks), trace (array of events), checkpoints
// (sample times).
//
// ECO-03 (spec rev 55 R35-R38, rev 60 R40): opts.meta = metaOptions(catalogue, { ... }) turns on the pet
// meta layer; without it the model is the rev 51 / rev 63 model unchanged (same random stream, same
// numbers). With it:
// - Species (R1, rev 38): a prize's species is drawn as IceLogic.rollClass does: the rolled tier moved
//   to the nearest tier with a species the class may hold (fitTier), species equal inside it. The
//   species draw uses its own random stream, so the main stream (class, rarity, size, variant, Spark)
//   is the rev 51 model's.
// - Rare rest (R35, `rests`): per zone, resting Legendary-or-rarer tiers weigh 0 and fitTier skips
//   them; a Legendary-or-rarer spawn starts the shared and its own rest; a zone's first fill (server
//   start) holds no such block. Rest lengths come from the server's own stream.
// - Talents (R36, `talents`): counted once per species on show; the R36 Show best on each pen visit
//   (keep counting talents, Income talents only when steady income rises), and the player places Thaw
//   and Catch talents with Base when the throughput estimate beats the weakest earner they displace.
// - Followers (R38, R40, `skills`, `huddles`, `followSlots`): follow slots bought once their zone is
//   unlocked under the exhibit slot policy; skills by the §6 preference, each only when its estimated
//   gain beats what the set of followers costs on show (refreshFollowers; assumption); a complete
//   huddle when its value beats its cost and the skills it displaces, best net first (rev 118: an
//   Income huddle's value is measured on the income left once its members follow). A follower is
//   never on show.
// - Base huddles (spec rev 129, `huddles`): active while one pet of every member species is on show.
//   Show best keeps the members of an active one (as the server's Show best does); the modelled player
//   presses Put on base for a complete one (stored copies only) when its estimated gain beats the
//   income of the weakest earners it replaces (showBestMeta; assumption, like the talent placements).
// - Effects: Income x (1 + income) after the coin multiplier; Catch Coins x (1 + coins) on catch
//   rewards; Thaw speed and Hearth divide the thaw work (rev 69 narrows the lines instead, the same time
//   factor); Catch speed divides the ring time, Wide net by half its radius gain, Steady by the
//   steadyFactor gap model (petmeta.mjs); Sure-foot multiplies walk speed; Collector adds minutes to
//   the collector cap; Magnet pays the collector into the wallet every interval wherever the player is
//   (and the player presses Show best from the Pets panel after each payout); Keen nose makes the
//   player take the rarest thawable block of the zone (the model already sees all 30 prizes).
// - opts.perfectContact removes the missed-contact proxies for Wide net and Steady, including
//   their priority as followers. Use this sensitivity arm to time the fastest possible ring.
// - meta.prune (report variant, not the spec): the player takes off counting talents that no longer
//   earn their slot before Show best. opts.incomeAtCap: the Income bonus held at its cap (G4).
// opts.server / opts.join (crowds, simulateServer): a shared server (fields, rest clocks, prize rolls)
// and the server time the player joins.

export function metaOptions(cat, flags = {}) {
	const on = (k) => flags[k] !== false;
	const m = { cat, talents: on("talents"), skills: on("skills"), huddles: on("huddles"), followSlots: on("followSlots"), rests: on("rests"), magnet: on("magnet"), keenNose: on("keenNose"), prune: flags.prune === true };
	// spec rev 129: `huddles` keeps the follow huddles (refreshFollowers plans followers for them only),
	// `baseHuddles` the base ones (showBestMeta keeps and places them); bonusState reads both
	m.view = {
		...cat,
		huddles: m.huddles ? cat.huddles.filter((h) => h.place !== "base") : [],
		baseHuddles: m.huddles ? cat.huddles.filter((h) => h.place === "base") : [],
		skillOf: m.skills ? cat.skillOf : new Map(),
	};
	return m;
}

// A server's shared state: its own random stream (rest lengths; in crowds also the prize rolls), the
// species stream, the 30-prize fields and the rest clocks (R35: every clock starts resting).
export function newServer(D, seed, meta) {
	const rng = mulberry32((seed ^ 0x5bd1e995) >>> 0);
	return {
		seed,
		rng,
		speciesRng: mulberry32((seed ^ 0x27d4eb2f) >>> 0),
		clocks: meta && meta.rests ? newRestClocks(D, D.zones, rng, 0) : undefined,
		fields: [],
		spTable: meta ? speciesTable(D, meta.cat) : undefined,
		zones: D.zones.map(() => ({ legendary: 0, firstAt: undefined, lastAt: undefined })),
	};
}

const COPIES_KEPT = 3; // copies of one species the modelled player keeps (it releases the rest, R7)
const EMA = 0.05;

export function createPlayer(D, geo, seed, profile, horizon, opts = {}) {
	const rng = mulberry32(seed);
	const P = profile;
	// In the fixed G4 stress arm the talent multiplier is always at its ceiling.
	// Clamp the folded Rush / live Income profile once, before ranking pets,
	// valuing merges or accruing income. Normal profiles use timed boosts.
	const baseCoins = opts.incomeAtCap && geo.incomeCap
		? Math.min(P.coinMult || 1, geo.incomeCap / (1 + D.talents.caps.income))
		: P.coinMult || 1;
	let coinMult = baseCoins; // exhibit only, including any Bestiary bonuses
	let albumBonus = 0;
	if (opts.album && !opts.meta) throw new Error("Album milestones need species tracking");
	const useSpark = opts.spark !== false;
	const useNotes = opts.notes !== false;
	const notesOff = opts.notesOff || new Set(); // note ids the build does not pay yet (mechanics not built)
	if (opts.achBoosts && (P.coinMult || 1) > (geo.weather?.coinCap ?? 6)) {
		throw new Error("Cannot apply timed Rush to a profile already containing Rush");
	}
	const achBoosts = opts.achBoosts === true; // rev 111 (ACH-01-AC4): achievement and Bestiary Income Rush grants
	let rushUntil = 0;
	const rushAt = {};
	const modePolicy = opts.modes || "gated"; // R43 (rev 106 / 109)
	if (!MODE_POLICIES.includes(modePolicy)) throw new Error(`unknown mode policy ${modePolicy}`);
	const OH = opts.overheat; // R42: overheatModel of one hand (undefined: no overheats)
	const ohRng = mulberry32((seed ^ 0x0e7a3c55) >>> 0); // overheat draws: their own stream
	const buyTools = opts.tools === true; // R44 rows
	const warmMult = (D.vents && D.vents.mult) || WARM_MULT;
	const sizeIncome = opts.sizeIncome === true;
	const useZoneCatch = opts.zoneCatch !== false;
	const firstFollows = opts.firstFollows !== false; // rev 63 (§9, R40): the first caught pet follows
	const trace = opts.trace;
	const peakUntil = opts.peakUntil ?? horizon; // peak wallet and the balance limit: only up to this time
	const baseCap = geo.capSeconds;
	const evolve = opts.evolve === true;
	if (evolve && !opts.meta) throw new Error("Evolution requires the species catalogue");
	const keep = evolve ? 500 : D.slots.max; // Economy.COLLECTION_CAP for the optional full-inventory policy
	const table = blockTable(D, sizeIncome);
	const meta = opts.meta;
	// Spec rev 150 (R13 species gate, R8 active play), on with the pet meta (the current design; the
	// historical columns without the meta keep their rules). opts.zoneGate / opts.activity / opts.conditions
	// false turn one off, an object replaces EconomyData's numbers (sweeps).
	// - Conditions (R25): a species is drawn only while its condition holds (night: the last 10 min of
	//   the 30-min day; Aurora Night: that weather; an `area` species never, the model has no Heartwood),
	//   as SpeciesConditions.apply replaces it in the game (its tier, else the nearest tier with one).
	// - Zone gate: unlocking zone k + 1 also needs `zoneGate.need[id]` species of zone k found (the
	//   Bestiary's flag; the model finds species only by catching). While the next zone's gate is short
	//   the player takes a thawable block of an undiscovered species ("???" chip, R2) of its top zone
	//   first (the best score among them); it keeps saving for the zone and never buys it early.
	// - Active play: exhibit income x activity.mult for activity.window seconds after each catch (the
	//   collector cap is income x capSeconds, so it grows too), times Income Rush. It counts inside the x6
	//   coin multiplier cap (Logic/ActivityLogic.factor): a profile whose coin multiplier is at the cap gets
	//   nothing (the G4 x24 stress run: its x12 is the x6 cap x Income Rush).
	const COND = meta && opts.conditions !== false && meta.cat.conditions ? meta.cat.conditions : null;
	const GATE = meta && opts.zoneGate !== false ? opts.zoneGate || (D.zoneGate && D.zoneGate.need) || null : null;
	const ACT = opts.activity === false ? null : opts.activity || (meta ? D.activity || null : null);
	const crowd = Boolean(opts.server);
	const server = opts.server || newServer(D, seed, meta);
	const ACT_CAP = 6; // Economy.COIN_MULT_CAP (also read with the weather: geo.weather.coinCap)
	const join = opts.join || 0;
	const rollRng = crowd ? server.rng : rng; // solo: the rev 51 stream; a crowd shares the server's
	const dayPhase = rng() * DAY_SECONDS; // R24: where in its day the server is when the player joins
	// R22 (WTH-02): the server's weather cycle (its own stream; the first player of a crowd starts it).
	// Solo: the server started dayPhase seconds before the player joined; a crowd: server time.
	const W = opts.weather === false ? null : geo.weather || null;
	// active play's factor inside the x6 coin multiplier cap (the profile's coin multiplier, above the cap
	// only by Income Rush, counts as the cap)
	const actCapAt = (W && W.coinCap) || ACT_CAP;
	const activityFactor = () => ACT ? Math.max(1, Math.min(ACT.mult, actCapAt / Math.min(coinMult, actCapAt))) : 1;
	let actMult = activityFactor();
	if (W && !server.weatherCycle) server.weatherCycle = newWeatherCycle(W, seed);
	const coreClock = () => (crowd ? now() : dayPhase + s.t);
	const weatherId = () => (W ? weatherAt(server.weatherCycle, coreClock()) : undefined);
	const weatherNow = () => weatherEffects(W, weatherId());
	// Rewards.luau caps the combined weather and Coin multiplier. Only exhibit income
	// gets the extra Income Rush factor in the x24 stress profile.
	const catchMult = () => Math.min(actCapAt, baseCoins * (W ? weatherNow().catchCoins : 1));

	const s = { t: 0, coins: 0, stored: 0, heater: 0, beam: 0, boots: 0, net: 0, slotsBought: 0, research: 0, zone: 0, pos: PEN, peak: 0, tool: Object.fromEntries(D.tool.rows.map((r) => [r, 0])) };
	const now = () => join + s.t; // server time
	const ex = newExhibit();
	// spec rev 150: species found (by catching) and when, per zone of the species; the last catch
	const foundSp = new Set();
	const foundAt = D.zones.map(() => []);
	let lastCatchAt = -Infinity;
	const actStats = { coins: 0, seconds: 0 };
	let ips = 0; // exhibit income per second with the coin multiplier (the HUD's IncomePerSec)
	let peakStored = 0; // the most the collector held (up to peakUntil)
	let horizonEstimate;
	let atHorizon;
	let completedComets = 0;
	const snapshot = () => ({
		coins: s.coins, stored: s.stored, merges: { ...mstats.merges },
		comets: completedComets, joined: coreStats.joined,
	});
	let count = 0;
	let grantedPets = 0; // Rewards.release includes instant Core pets in the tutorial ordinal.
	const ev = {};
	const samples = {};
	const checkpoints = opts.checkpoints || [];
	const purchases = [{ t: 0, kind: "join", zone: 1 }];
	// per zone of the block: thaws by mode, Overdrive time saved against Normal, attempts, overheats and
	// the seconds they cost (in farm), and the same per class
	const zoneStats = D.zones.map(() => ({ trips: 0, walk: 0, catches: 0, classes: {}, shownSpark: [], notesCoins: 0, boostCoins: 0, modes: {}, odSaved: 0, attempts: 0, overheats: 0, ohLost: 0, ohClass: {}, forgeThaws: 0, warm: 0, legendary: 0, farm: 0 }));
	const notes = useNotes ? NOTES.filter((n) => n.kind !== "none" && (evolve || n.kind !== "evolve") && !notesOff.has(n.id)).map((n) => ({ note: n, count: 0, doneAt: undefined })) : [];
	const sparkStats = { sum: 0, n: 0 };

	// Pet meta state (ECO-03)
	const copies = new Map(); // species -> its kept copies, highest income first
	const foundIn = {}; // rev 151: species found per zone id (the found12 Income Rush rows)
	let fol = []; // followers (R40), follow order
	let followSlots = D.follow.free;
	let bon = { raw: {}, totals: {}, talentShare: {}, counting: [], active: [], skills: {} };
	let capSeconds = baseCap;
	let nextMagnet;
	let magnetInterval = 0;
	let magnetPaid = false;
	let ringMul = 1, contactMul = 1;
	let steadyNow;
	const mstats = { magnetPays: 0, magnetCoins: 0, magnetTime: 0, penWalk: 0, walk: 0, followAt: {}, fullTrips: 0, huddlesActive: new Set(), skillsUsed: new Set() };
	if (evolve) mstats.merges = {};
	const ema = { over: D.thaw.overheadSeconds, thaw: 0, ring: 0, walkShare: 0, penShare: 0, tripSec: 0 };
	let zoneEnteredAt = 0;
	let fullInZone = 0;

	const tot = (k) => (meta && bon.totals[k]) || 0;
	const skillOn = (id) => (meta && bon.skills[id]) || 0;
	// Income talents and huddles (after the x6 cap); opts.incomeAtCap: at their cap (the G4 stress case)
	const incomeFactor = () => 1 + (opts.incomeAtCap ? D.talents.caps.income : tot("income"));
	// Heat (spec rev 90, R18): heater heat x (1 + bonus); the bonus sums Heat talents and huddles (the
	// `heat` kind, capped at talents.caps.heat) and Bestiary research (EconomyData heat.research per
	// level), then heat.cap. A block needs zone heat x its class `need` (R18) and thaws in its class
	// seconds at zone heat x its class `heat` (R14). opts.heatRules "rev89": heater heat only, the rev 89
	// gates (need = the class heat) and no research bought (the comparison run).
	const H = opts.heatRules === "rev89" ? undefined : D.heat;
	const heatBonus = () => (H ? Math.min(H.cap, tot("heat") + H.research * s.research) : 0);
	const heatNow = () => Math.floor(D.heaters[s.heater].heat * (1 + heatBonus()) + 1e-6);
	const needOf = (zone, cls) => zone.heat * (H && cls.need !== undefined ? cls.need : cls.heat);
	// the first time each class of each unlocked zone is thawable (`zone:class`), and catches in a zone
	// whose own heater the player did not hold (a skipped heater: must stay 0)
	const opens = {};
	const heatStats = { skipped: 0, early: 0, catches: 0 };
	const checkOpens = () => {
		const heat = heatNow();
		for (let zi = 0; zi <= s.zone; zi++) {
			const zone = D.zones[zi];
			for (const cls of D.classes) {
				const key = `${zone.id}:${cls.id}`;
				const cap = zone.spawnCaps && zone.spawnCaps[cls.id] !== undefined ? zone.spawnCaps[cls.id] : cls.spawnCap;
				if (opens[key] === undefined && cap !== 0 && heat >= needOf(zone, cls)) opens[key] = s.t;
			}
		}
	};

	const mark = (k) => {
		if (ev[k] === undefined) ev[k] = s.t;
	};
	// rev 111: an Income Rush achievement completes (once per run)
	const rush = (id) => {
		if (!achBoosts || rushAt[id] !== undefined) return;
		rushAt[id] = s.t;
		rushUntil = Math.min(Math.max(rushUntil, s.t) + RUSH_GRANTS[id] * 60, s.t + BOOST_MAX_SECONDS);
	};
	const log = (kind, extra) => trace && trace.push({ t: s.t, kind, coins: s.coins, stored: s.stored, zone: s.zone, pos: s.pos, ...extra });
	// `sink`: the Coins sink of the purchase (the rev 106 tool rows: `Tool`)
	const bought = (kind, price, sink) => {
		purchases.push({ t: s.t, kind, zone: s.zone + 1, price, sink });
		log("buy", { what: kind, price });
	};
	const walletCap = Math.min(Number.MAX_SAFE_INTEGER, geo.maxCoins || COIN_CAP);
	const credit = (amount, source) => {
		opts.onCredit?.(s.t, source, Math.min(amount, walletCap - s.coins));
		s.coins = Math.min(walletCap, s.coins + amount);
		if (s.t > peakUntil) return;
		if (s.coins > s.peak) s.peak = s.coins;
		if (ev.overLimit === undefined && s.coins > BALANCE_LIMIT) ev.overLimit = s.t;
	};
	const slots = () => Math.min(D.slots.max, D.slots.free + s.slotsBought + (P.slots || 0));
	const refresh = () => {
		ips = exhibitIncome(ex) * coinMult * incomeFactor();
		// Model immediate item use on qualification, including an automatically
		// filled purchased slot. In game the player chooses when to use it.
		if (ex.shown.length >= ACH_GALLERY) rush("gen.gallery");
	};
	const sureFoot = () => (skillOn("sureFoot") ? skillEffect(D, "sureFoot", skillOn("sureFoot")).walk : 0);
	const speed = () => walkSpeed(D, s.boots) * (1 + sureFoot());

	// Bonuses from the pets on show and the followers; then the collector cap, Magnet and income.
	const update = () => {
		if (meta) {
			bon = bonusState(D, meta.view, meta.talents ? ex.shown : [], fol, ex.shown);
			capSeconds = baseCap + (bon.totals.collector || 0) * 60;
			// the catch: Catch speed divides the ring; Wide net and Steady (ringAt)
			ringMul = contactMul = 1 / (1 + tot("catch"));
			if (bon.skills.wideNet) ringMul /= 1 + WIDE_NET_SHARE * skillEffect(D, "wideNet", bon.skills.wideNet).radius;
			steadyNow = bon.skills.steady ? skillEffect(D, "steady", bon.skills.steady) : undefined;
			const ms = meta.magnet ? bon.skills.magnet : 0;
			magnetInterval = ms ? skillEffect(D, "magnet", ms).interval : 0;
			nextMagnet = magnetDeadline(s.t, nextMagnet, magnetInterval);
			for (const h of bon.active) mstats.huddlesActive.add(h);
			for (const id of Object.keys(bon.skills)) mstats.skillsUsed.add(id);
		}
		refresh();
		checkOpens();
	};
	const syncPlaces = () => {
		for (const p of ex.reserve) p.place = "stored";
		for (const p of ex.shown) p.place = "show";
	};

	// Throughput estimates (Coins per second) for the modelled player's choices and the AC3 report:
	// catch rewards scale with blocks per second; the cycle is overhead + thaw + ring (EMAs of the last
	// blocks); walking and pen trips are shares of the time (EMAs). The reward rate is a time average
	// over about the last REWARD_TAU seconds of play (walking included), so one rare catch does not
	// inflate it the way the trip rule's per-block `catchRate` does.
	const REWARD_TAU = 1800;
	let rewardSum = 0;
	let rewardT = 0;
	const catchAvg = () => {
		if (!(s.t > 0)) return 0;
		return (rewardSum * Math.exp(-(s.t - rewardT) / REWARD_TAU)) / (REWARD_TAU * (1 - Math.exp(-s.t / REWARD_TAU)));
	};
	const cycleNow = () => ema.over + ema.thaw + ema.ring;
	const gainRing = (f) => (cycleNow() > 0 ? catchAvg() * (cycleNow() / (ema.over + ema.thaw + ema.ring * f) - 1) : 0);
	const gainThaw = (f) => (cycleNow() > 0 ? catchAvg() * (cycleNow() / (ema.over + ema.thaw * f + ema.ring) - 1) : 0);
	const capped = (k, add, raw = bon.raw) => Math.min(D.talents.caps[k], (raw[k] || 0) + add) - Math.min(D.talents.caps[k], raw[k] || 0);
	const kindGain = (k, v, raw = bon.raw) => {
		const d = capped(k, v, raw);
		if (!(d > 0)) return 0;
		const cur = Math.min(D.talents.caps[k], raw[k] || 0);
		switch (k) {
			case "income":
				return exhibitIncome(ex) * coinMult * d;
			case "coins":
				return (catchAvg() * d) / (1 + cur);
			case "thaw":
				return gainThaw((1 + cur) / (1 + cur + d));
			case "catch":
				return gainRing((1 + cur) / (1 + cur + d));
			case "collector": {
				const rate = zoneTime() > 0 ? fullInZone / zoneTime() : 0;
				const capMin = baseCap / 60 + cur;
				return catchAvg() * rate * ema.tripSec * (1 - capMin / (capMin + d));
			}
			case "heat":
				// rev 124 (owner 2026-12-06: "Heat only decides which blocks are open"): more Heat no longer
				// melts faster above the full-speed heat (rev 90 valued thaw time x ((1 + before) / (1 +
				// after))^0.6); the classes it opens a heater early (and their slower melt below full speed)
				// are not valued (conservative), so a Heat talent has no thaw gain here
				return 0;
		}
		return 0;
	};
	const skillGain = (id, sv) => {
		const e = skillEffect(D, id, sv);
		switch (id) {
			case "magnet":
				return meta.magnet ? catchAvg() * ema.penShare : 0;
			case "hearth":
				return gainThaw(1 / (1 + e.thaw));
			case "sureFoot":
				return catchAvg() * ema.walkShare * (1 - 1 / (1 + e.walk));
			case "wideNet":
				return gainRing(1 / (1 + WIDE_NET_SHARE * e.radius));
			case "steady":
				return gainRing(steadyFactor(ema.ring, e.drain, e.grace));
			default:
				return 0; // Keen nose: the model already sees every block of the field
		}
	};
	const zoneTime = () => s.t - zoneEnteredAt;

	// Keep earning through the whole action. Only the measurement stops
	// at peakUntil, even when a boost changes the rate during this action.
	const accrueMeasured = (stored, rate, dt, offset = 0) => {
		const after = collectorAccrue(stored, rate, dt, capSeconds);
		const remaining = peakUntil - s.t - offset;
		if (remaining > 0 && after > peakStored) {
			const measured = remaining >= dt ? after : collectorAccrue(stored, rate, remaining, capSeconds);
			peakStored = Math.max(peakStored, measured);
		}
		return after;
	};

	const advanceRaw = (dt) => {
		// A walk or a trace can finish after the measurement window. Complete
		// the action as usual, but do not count its later grant in the snapshot.
		if (opts.continueAfterHeater && !atHorizon && s.t <= horizon && dt > horizon - s.t) {
			const part = horizon - s.t;
			if (part > 0) advanceRaw(part);
			atHorizon = snapshot();
			dt -= part;
		}
		for (const c of checkpoints) {
			if (samples[c] === undefined && s.t + dt >= c) samples[c] = sample();
		}
		const before = s.stored;
		let after;
		const rushOn = achBoosts && rushUntil > s.t && dt > 0;
		// active play counts once the player holds activity.from (the zone after the guided start)
		const actOn = ACT && actMult > 1 && (ACT.from === undefined || s.zone >= D.zones.findIndex((z) => z.id === ACT.from));
		const actUntil = actOn ? lastCatchAt + ACT.window : -Infinity;
		if (rushOn || (actUntil > s.t && dt > 0)) {
			// Income Rush: x2 exhibit income; rev 150 active play: x activity.mult (the collector cap is
			// income x capSeconds, so it grows with them). Piecewise over the boost ends inside dt.
			const cuts = [rushOn ? rushUntil - s.t : 0, actUntil - s.t, dt].filter((c) => c > 0 && c <= dt).sort((a, b) => a - b);
			let cur = before;
			let from = 0;
			for (const c of cuts) {
				const d = c - from;
				if (!(d > 0)) continue;
				const at = s.t + from;
				const rush = achBoosts && rushUntil > at ? 2 : 1;
				const act = actUntil > at ? actMult : 1;
				const next = accrueMeasured(cur, rush * act * ips, d, from);
				if (rush > 1) zoneStats[s.zone].boostCoins += next - collectorAccrue(cur, act * ips, d, capSeconds);
				if (act > 1) {
					actStats.coins += next - collectorAccrue(cur, rush * ips, d, capSeconds);
					actStats.seconds += d;
				}
				cur = next;
				from = c;
			}
			after = cur;
		} else after = accrueMeasured(before, ips, dt);
		s.stored = after;
		s.t += dt;
	};
	// Magnet (R38): the collector pays into the wallet every interval, wherever the player is
	const collectible = () => collectibleCoins(s.stored, s.coins, walletCap);
	const collect = () => {
		const amount = collectible();
		s.stored -= amount;
		if (amount > 0) credit(amount, "Income");
		return amount;
	};
	const advance = (dt) => {
		if (nextMagnet !== undefined) mstats.magnetTime += dt;
		while (nextMagnet !== undefined && s.t + dt >= nextMagnet) {
			const part = Math.max(0, nextMagnet - s.t);
			advanceRaw(part);
			dt -= part;
			const amount = collect();
			if (amount > 0) {
				mstats.magnetPays += 1;
				mstats.magnetCoins += amount;
				magnetPaid = true;
				log("magnet", { amount });
			}
			nextMagnet += magnetInterval;
		}
		advanceRaw(dt);
	};
	let walkIter = 0;
	let penIter = 0;
	const walkTo = (pos) => {
		const d = geo.dist(s.pos, pos);
		if (d <= 0) {
			s.pos = pos;
			return;
		}
		const dt = d / speed();
		zoneStats[s.zone].walk += dt;
		mstats.walk += dt;
		walkIter += dt;
		if (pos === PEN || s.pos === PEN) {
			mstats.penWalk += dt;
			penIter += dt;
		}
		advance(dt);
		s.pos = pos;
	};
	const restack = () => {
		if (meta) showBestMeta();
		else {
			exhibitBest(ex, slots(), keep);
			refresh();
		}
		if (ex.shown.length > 0) zoneStats[s.zone].shownSpark.push(ex.shown.reduce((a, p) => a + p.factor, 0) / ex.shown.length);
	};
	// a pen visit: walk to pen 1's pad, collect, press Best pets
	const penVisit = () => {
		walkTo(PEN);
		zoneStats[s.zone].trips += 1;
		const amount = collect();
		log("collect", { amount });
		if (meta) refreshFollowers();
		restack();
		log("best", { income: ips });
	};

	// R36 Show best (ExhibitAuto, rev 55; ECO-03), never a follower (R40): 1. keep every pet on show
	// whose talent counts (2. upgrade to a stored higher star when possible); 3. Income talents, largest
	// first: the best stored copy replaces the lowest-income pet on show that is not kept, and the swap
	// stays only if steady income rises (stop at the first that does not); 4. fill the rest by income.
	// Then the modelled player's Base placements: a Thaw or Catch talent replaces the weakest earner
	// that is not kept when the throughput estimate beats the income it gives up. meta.prune (a report
	// variant, not the spec): before step 1 the player takes off a counting talent pet whose estimated
	// gain is below the income of the best pet it keeps off show.
	const showBestMeta = () => {
		const S = slots();
		const pool = new Set([...ex.shown, ...ex.reserve]);
		for (const list of copies.values()) for (const p of list) pool.add(p);
		for (const p of fol) pool.delete(p);
		const byIncome = [...pool].sort((a, b) => b.income - a.income);
		const K = new Set();
		const view = meta.view;
		const lowest = (list) => list.reduce((a, p) => (!a || p.income < a.income ? p : a), undefined);
		const stored = (kind, shown) => {
			const out = [];
			for (const [sp, list] of copies) {
				if (view.talents.get(sp) !== kind || shown.some((p) => p.sp === sp)) continue;
				const c = list.find((p) => p.place !== "follow");
				if (c) out.push(c);
			}
			return out.sort((a, b) => talentValue(D, kind, b.rarity, b.stars) - talentValue(D, kind, a.rarity, a.stars) || b.income - a.income);
		};
		// spec rev 129: the highest-income copy of each species in `list`
		const bestOf = (list, sp) => list.reduce((a, p) => (p.sp === sp && (!a || p.income > a.income) ? p : a), undefined);
		// Show best keeps the members of every active base huddle on show (BonusLogic.baseKeep). The
		// modelled player first stores the members of one whose estimated gain is below the income they
		// keep off show (the best pets not on show in their place; a counting talent member costs nothing),
		// as a player watching income/s would (assumption; without it Pine commons hold three slots into
		// the Sanctuary)
		const keepBase = (list) => {
			const on = new Set(list.map((p) => p.sp));
			const talentKept = new Set(meta.talents ? bonusState(D, view, list, []).counting : []);
			const raw = bonusState(D, view, meta.talents ? list : [], fol, list).raw;
			const off = byIncome.filter((p) => !list.includes(p));
			let next = 0;
			for (const h of view.baseHuddles || []) {
				if (!h.members.every((sp) => on.has(sp))) continue;
				const pets = h.members.map((sp) => bestOf(list, sp));
				const value = huddleValue(D, view, h);
				const gain = kindGain(h.kind, value, { ...raw, [h.kind]: (raw[h.kind] || 0) - value });
				let loss = 0;
				let used = 0;
				for (const p of pets) {
					if (talentKept.has(p)) continue;
					const alt = off[next + used];
					if (alt) loss += Math.max(0, alt.income - p.income) * coinMult * incomeFactor();
					used += 1;
				}
				if (!(gain >= loss)) continue;
				for (const p of pets) K.add(p);
				next += used;
			}
		};
		if (meta.huddles) keepBase(ex.shown);
		if (meta.talents) {
			const hud = bonusState(D, view, [], fol).raw;
			const steady = (sel) => sel.reduce((a, p) => a + p.income, 0) * coinMult * (1 + Math.min(D.talents.caps.income, bonusState(D, view, sel, []).raw.income + hud.income));
			let cur = ex.shown.slice();
			for (const p of bonusState(D, view, cur, []).counting) {
				const upgrade = evolve && !K.has(p) && copies.get(p.sp).find((c) => c.place === "stored" && c.stars > p.stars);
				if (upgrade) cur[cur.indexOf(p)] = upgrade;
				K.add(upgrade || p);
			}
			if (meta.prune) {
				const raw = bonusState(D, view, cur, fol).raw;
				const alt = byIncome.find((p) => !cur.includes(p));
				for (const p of [...K]) {
					const kind = view.talents.get(p.sp);
					const v = talentValue(D, kind, p.rarity, p.stars);
					const keepGain = kindGain(kind, v, { ...raw, [kind]: raw[kind] - v });
					const keepLoss = alt ? Math.max(0, alt.income - p.income) * coinMult * incomeFactor() : 0;
					if (keepGain < keepLoss) K.delete(p);
				}
			}
			for (const c of stored("income", cur)) {
				let trial;
				if (cur.length < S) trial = [...cur, c];
				else {
					const weakest = lowest(cur.filter((p) => !K.has(p)));
					if (!weakest) break;
					trial = cur.filter((p) => p !== weakest).concat(c);
				}
				if (!(steady(trial) > steady(cur))) break;
				cur = trial;
				K.add(c);
			}
		}
		let final = [...K];
		for (const p of byIncome) {
			if (final.length >= S) break;
			if (!K.has(p)) final.push(p);
		}
		if (meta.talents) {
			const raw = { ...bonusState(D, view, final, fol).raw };
			for (const kind of ["thaw", "catch"]) {
				for (const c of stored(kind, final)) {
					const weakest = lowest(final.filter((p) => !K.has(p)));
					if (!weakest) break;
					const v = talentValue(D, kind, c.rarity, c.stars);
					const loss = Math.max(0, weakest.income - c.income) * coinMult * incomeFactor();
					if (!(kindGain(kind, v, raw) > loss)) continue;
					final = final.filter((p) => p !== weakest).concat(c);
					K.add(c);
					raw[kind] = (raw[kind] || 0) + v;
				}
			}
		}
		// spec rev 129, Put on base: a complete base huddle that is not active goes on show (its best
		// stored copy of each missing member, never a follower) when its estimated gain beats the income
		// of the weakest earners it replaces (never a kept pet nor one of its own members); best gain first
		if (meta.huddles && (view.baseHuddles || []).length > 0) {
			const raw = { ...bonusState(D, view, meta.talents ? final : [], fol, final).raw };
			const missing = (h, list) => {
				const on = new Set(list.map((p) => p.sp));
				const add = [];
				for (const sp of h.members) {
					if (on.has(sp)) continue;
					const c = bestOf((copies.get(sp) || []).filter((p) => p.place !== "follow" && !fol.includes(p)), sp);
					if (!c) return undefined;
					add.push(c);
				}
				return add;
			};
			const options = view.baseHuddles
				.filter((h) => (missing(h, final) || []).length > 0)
				.map((h) => ({ h, value: huddleValue(D, view, h) }))
				.sort((a, b) => kindGain(b.h.kind, b.value, raw) - kindGain(a.h.kind, a.value, raw));
			for (const { h, value } of options) {
				const add = missing(h, final);
				if (!add || add.length === 0) continue;
				const members = new Set(h.members);
				let trial = final.slice();
				let loss = 0;
				let fits = true;
				for (const c of add) {
					if (trial.length < S) {
						trial.push(c);
						continue;
					}
					const weakest = lowest(trial.filter((p) => !K.has(p) && !members.has(p.sp)));
					if (!weakest) {
						fits = false;
						break;
					}
					loss += Math.max(0, weakest.income - c.income) * coinMult * incomeFactor();
					trial = trial.filter((p) => p !== weakest).concat(c);
				}
				if (!fits || !(kindGain(h.kind, value, raw) > loss)) continue;
				final = trial;
				for (const sp of h.members) K.add(bestOf(final, sp));
				raw[h.kind] = (raw[h.kind] || 0) + value;
			}
		}
		const chosen = new Set(final);
		for (const p of ex.shown) p.place = "stored";
		ex.shown = final.sort((a, b) => b.income - a.income);
		ex.reserve = byIncome.filter((p) => !chosen.has(p)).slice(0, keep);
		syncPlaces();
		update();
	};

	// The followers the modelled player wants (R38, R37, R40; §6 rev 60): skills by the fixed preference,
	// one pet per skill (the strongest), each only when its estimated gain beats what it costs on show;
	// then complete huddles, best value first, when their value beats that cost and the skills they
	// displace. The cost of a set of followers is the exhibit income it takes away: the best `slots`
	// incomes of every other pet (Show best by income) with and without the set, plus the talent of a
	// counting pet among them. Every pet of the set is priced together, so several members of a huddle
	// never count the same replacement twice; a species follows with its cheapest copy.
	const refreshFollowers = () => {
		if (!meta) return;
		const F = followSlots;
		const view = meta.view;
		const S = slots();
		const unit = coinMult * incomeFactor();
		const all = new Set([...ex.shown, ...ex.reserve, ...fol]);
		for (const list of copies.values()) for (const p of list) all.add(p);
		const U = [...all].sort((a, b) => b.income - a.income);
		const shownIncome = (without) => {
			let sum = 0;
			let n = 0;
			for (const p of U) {
				if (n >= S) break;
				if (without.has(p)) continue;
				sum += p.income;
				n += 1;
			}
			return sum;
		};
		const talentLoss = (p) => {
			const kind = view.talents.get(p.sp);
			if (!kind || !meta.talents || !bon.counting.includes(p)) return 0;
			const v = talentValue(D, kind, p.rarity, p.stars);
			return kindGain(kind, v, { ...bon.raw, [kind]: bon.raw[kind] - v });
		};
		// what adding `pets` to the planned followers costs on show
		const marginal = (planned, pets) => {
			const after = new Set([...planned, ...pets]);
			return Math.max(0, (shownIncome(planned) - shownIncome(after)) * unit) + pets.reduce((a, p) => a + talentLoss(p), 0);
		};
		const pickCopy = (sp, planned) => {
			let best;
			let bestCost = Infinity;
			for (const p of copies.get(sp) || []) {
				const c = marginal(planned, [p]);
				// on a tie keep the pet that already follows (nothing moves without a reason)
				if (c < bestCost || (c === bestCost && p.place === "follow")) [best, bestCost] = [p, c];
			}
			return best && { pet: best, cost: bestCost };
		};
		const entries = [];
		const planned = new Set();
		if (meta.skills) {
			for (const id of SKILL_PREFERENCE) {
				if (opts.perfectContact && (id === "wideNet" || id === "steady")) continue;
				if (entries.length >= F) break;
				let best;
				for (const sp of view.skills.find((k) => k.id === id).species) {
					const c = pickCopy(sp, planned);
					if (!c) continue;
					const sv = skillStrength(D, c.pet.rarity);
					if (!best || sv > best.sv || (sv === best.sv && c.cost < best.cost)) best = { ...c, sv };
				}
				if (!best) continue;
				const v = skillGain(id, best.sv);
				if (v - best.cost > 0 || (best.cost === 0 && v >= 0)) {
					entries.push({ type: "skill", id, pets: [best.pet], v, c: best.cost });
					planned.add(best.pet);
				}
			}
		}
		if (meta.huddles) {
			const raw = { ...bonusState(D, view, meta.talents ? ex.shown : [], []).raw };
			// a huddle's gain (rev 118, OVH-03): an Income huddle raises the exhibit income that is left
			// once its members follow, on the same Show best baseline as `marginal` (kindGain used today's
			// exhibit, which holds or lacks the members depending on who follows now, so two Income
			// huddles swapped places on every pen visit); the other kinds as kindGain
			const huddleGain = (h, value, base, pets) =>
				h.kind === "income" ? shownIncome(new Set([...base, ...pets])) * coinMult * capped("income", value, raw) : kindGain(h.kind, value, raw);
			// best net first (gain minus its cost on show next to the planned skills), so the plan does
			// not take a larger huddle whose members cost more than a smaller one would
			const netOf = (h, value) => {
				const pets = [];
				for (const sp of h.members) {
					const c = pickCopy(sp, new Set([...planned, ...pets]));
					if (!c) return -Infinity;
					pets.push(c.pet);
				}
				return huddleGain(h, value, planned, pets) - marginal(planned, pets);
			};
			const complete = view.huddles
				.filter((h) => h.members.every((sp) => copies.has(sp)))
				.map((h) => ({ h, value: huddleValue(D, view, h) }))
				.map((x) => ({ ...x, net: netOf(x.h, x.value) }))
				.sort((a, b) => b.net - a.net);
			for (const { h, value } of complete) {
				let v = 0;
				// members already planned (for a skill or another huddle) follow once
				const have = new Set([...planned].map((p) => p.sp));
				const need = h.members.filter((sp) => !have.has(sp));
				// free slots: drop the least preferred skills that are not members
				const displaced = [];
				let free = F - planned.size;
				for (let i = entries.length - 1; i >= 0 && free < need.length; i--) {
					const e = entries[i];
					if (e.type !== "skill" || h.members.includes(e.pets[0].sp)) continue;
					displaced.push(e);
					free += 1;
				}
				if (free < need.length) continue;
				const base = new Set([...planned].filter((p) => !displaced.some((e) => e.pets.includes(p))));
				const pets = [];
				for (const sp of need) pets.push(pickCopy(sp, new Set([...base, ...pets])).pet);
				const cost = marginal(base, pets);
				v = huddleGain(h, value, base, pets);
				const lost = displaced.reduce((a, e) => a + (e.v - e.c), 0);
				if (!(v - cost > lost)) continue;
				for (const e of displaced) {
					entries.splice(entries.indexOf(e), 1);
					planned.delete(e.pets[0]);
				}
				entries.push({ type: "huddle", id: h.id, pets, v, c: cost });
				for (const p of pets) planned.add(p);
				raw[h.kind] = (raw[h.kind] || 0) + value;
			}
		}
		const want = [...planned];
		// a follower the plan does not need stays while a slot is left and it costs nothing on show
		// (nothing moves by itself, R40; the first pet keeps following)
		for (const p of fol) if (want.length < F && !planned.has(p) && (p.first || marginal(new Set(want), [p]) === 0)) want.push(p);
		const leaving = fol.filter((p) => !want.includes(p));
		const joining = want.filter((p) => !fol.includes(p));
		if (leaving.length === 0 && joining.length === 0) return;
		for (const p of joining) {
			let i = ex.shown.indexOf(p);
			if (i >= 0) ex.shown.splice(i, 1);
			i = ex.reserve.indexOf(p);
			if (i >= 0) ex.reserve.splice(i, 1);
			p.place = "follow";
		}
		for (const p of leaving) {
			p.place = "stored";
			if (!ex.reserve.includes(p)) insertSorted(ex.reserve, p);
		}
		if (ex.reserve.length > keep) ex.reserve.length = keep;
		fol = want;
		exhibitFill(ex, slots());
		syncPlaces();
		update();
		log("follow", { followers: fol.map((p) => p.sp), income: ips, plan: entries.map((e) => e.id) });
	};

	// a checkpoint sample (with the ECO-03 numbers when the pet meta layer is on)
	const sample = () => {
		// rev 136: the thaw kit too (Thaw Speed level, the pets' thaw factor), for tools/sim/thaw_kit.mjs
		const out = { income: ips, zone: s.zone + 1, heater: s.heater + 1, pets: count, stored: s.stored, heat: heatNow(), heatBonus: heatBonus(), beam: s.beam, thawBonus: thawBonus() };
		if (!meta) return out;
		const S = exhibitIncome(ex);
		out.meta = {
			totals: { ...bon.totals },
			talentShare: { ...bon.talentShare },
			active: bon.active.length,
			followers: fol.length,
			followSlots,
			skills: { ...bon.skills },
			incomeShare: tot("income") / incomeFactor(),
			slots: slots(),
			// pets on show whose talent counts (Show best keeps them) and their share of exhibit income
			kept: bon.counting.length,
			keptShare: S > 0 ? bon.counting.reduce((a, p) => a + p.income, 0) / S : 0,
			shown: ex.shown.map((p) => ({ sp: p.sp, rarity: p.rarity, income: p.income, kept: bon.counting.includes(p) })),
			followerOnShow: fol.filter((p) => ex.shown.includes(p) || ex.reserve.includes(p)).length, // R40: always 0
		};
		// AC3 / G5: a Legendary star-1 pet (normal, Spark x1) with each kind's talent swapped in for a pet
		// on show. `birch`: a Birch one for the weakest pet on show (the AC wording; that pet's own talent,
		// if it counts, is lost too); `birchEarner`: the same for the weakest pet on show that is not kept
		// (Show best step 3's choice); `zone`: a Legendary of the farm zone for the weakest pet on show.
		// gain = what the new talent adds (Coins/s; for Thaw, Catch, Coins and Collector the throughput
		// estimate), cost = the income and talent the swap gives up, net = gain - cost (for Income: the
		// steady income change). Undefined while a free slot is open (nothing is displaced).
		const full = ex.shown.length >= slots();
		const lowest = (list) => list.reduce((a, p) => (!a || p.income < a.income ? p : a), undefined);
		const bench = (zone, wp) => {
			if (!full || !wp) return undefined;
			const x = petIncome(D, zone, LEGENDARY, D.variants[0], 1, 1, false);
			const wKind = bon.counting.includes(wp) ? meta.view.talents.get(wp.sp) : undefined;
			const wV = wKind ? talentValue(D, wKind, wp.rarity, wp.stars) : 0;
			const raw = { ...bon.raw };
			if (wKind) raw[wKind] -= wV;
			const wTalent = wKind && wKind !== "income" ? kindGain(wKind, wV, raw) : 0;
			const capI = D.talents.caps.income;
			const before = S * coinMult * (1 + Math.min(capI, bon.raw.income || 0));
			const base = (S - wp.income + x) * coinMult;
			const cost = before - base * (1 + Math.min(capI, raw.income || 0)) + wTalent;
			const res = {};
			for (const k of ["income", "thaw", "catch", "coins", "collector", "heat"]) {
				const v = talentValue(D, k, LEGENDARY, 1);
				const gain = k === "income" ? base * (Math.min(capI, (raw.income || 0) + v) - Math.min(capI, raw.income || 0)) : kindGain(k, v, raw);
				res[k] = { v, gain, cost, net: gain - cost };
			}
			return res;
		};
		const weakest = lowest(ex.shown);
		const weakestEarner = lowest(ex.shown.filter((p) => !bon.counting.includes(p)));
		out.meta.ac3 = { birch: bench(D.zones[0], weakest), birchEarner: bench(D.zones[0], weakestEarner), zone: bench(D.zones[farmZone()], weakest), ips, catchRate: catchAvg() };
		return out;
	};

	// Spec rev 150 (R13): the species of zone `zi` the gate into zone zi + 1 needs (0: no gate).
	const gateNeed = (zi) => {
		const next = D.zones[zi + 1];
		return GATE && next ? GATE[next.id] || 0 : 0;
	};
	// whether the next zone's species gate still holds it shut
	const gateShort = () => foundAt[s.zone].length < gateNeed(s.zone);
	// Purchases the player wants now, highest priority first. `have` = wallet + collector. Rev 150: the
	// next zone while its species gate is short is `blocked` (the player saves for it, never buys it).
	const wanted = () => {
		const have = s.coins + collectible();
		const out = [];
		const next = D.zones[s.zone + 1];
		if (next) {
			const blocked = gateShort();
			if (next.unlock <= have) mark(`ready${s.zone + 2}`); // Coins in hand (wallet + collector)
			out.push({ kind: "zone", price: next.unlock, trip: !blocked, blocked });
		}
		const h = D.heaters[s.heater + 1];
		if (h) out.push({ kind: "heater", price: h.price, trip: true });
		const minor = [];
		if (s.slotsBought < D.slots.prices.length && ex.reserve.length > 0) minor.push({ kind: "slot", price: D.slots.prices[s.slotsBought], trip: true });
		if (meta && meta.followSlots) {
			// rev 60: the next follow slot once its zone is unlocked, under the exhibit slot policy
			const fs = followSlot(D, followSlots + 1);
			if (fs && s.zone >= fs.zone) minor.push({ kind: "follow", price: fs.price, trip: true });
		}
		if (buyTools) {
			// rev 106 (R44, §6): the next level of each tool row once its zone is unlocked, under the
			// exhibit and follow slot policy
			for (const row of D.tool.rows) {
				const L = toolLevel(D, row, s.tool[row]);
				if (L && L.zone >= 0 && s.zone >= L.zone) minor.push({ kind: "tool", row, price: L.price, trip: true });
			}
		}
		if (s.boots < D.boots.maxLevel) minor.push({ kind: "boots", price: levelPrice(D.boots, s.boots) });
		if (s.net < D.net.maxLevel) minor.push({ kind: "net", price: levelPrice(D.net, s.net) });
		if (s.beam < D.beam.maxLevel) minor.push({ kind: "beam", price: levelPrice(D.beam, s.beam) });
		// rev 90: Bestiary research adds Heat, so the modelled player buys it like the other gear
		if (H && s.research < D.bestiary.research.length) minor.push({ kind: "research", price: D.bestiary.research[s.research] });
		// keep saving for the next zone or heater when it is close (within 2x of what the player has)
		const saving = (next && next.unlock <= have * 2) || (h && h.price <= have * 2);
		for (const o of minor.sort((a, b) => a.price - b.price)) if (!(saving && o.price > have * 0.25)) out.push(o);
		return out;
	};
	const apply = (o) => {
		s.coins -= o.price;
		switch (o.kind) {
			case "zone": {
				const ok = zoneCheck(D, s.zone, s.zone + 1, o.price + s.coins).ok;
				if (!ok) throw new Error("zone gate refused a modelled unlock");
				if (gateShort()) throw new Error("species gate refused a modelled unlock");
				s.zone += 1;
				zoneEnteredAt = s.t;
				fullInZone = 0;
				mark(`zone${s.zone + 1}`);
				break;
			}
			case "heater":
				s.heater += 1;
				mark(`heater${s.heater + 1}`);
				break;
			case "slot":
				s.slotsBought += 1;
				mark("slotBought");
				exhibitFill(ex, slots()); // a new slot fills with the strongest pet off show (autoFill)
				syncPlaces();
				update();
				break;
			case "follow":
				followSlots += 1;
				mstats.followAt[followSlots] = s.t;
				refreshFollowers();
				if (followSlots >= ACH_PACK) rush("gen.pack");
				break;
			case "boots":
				s.boots += 1;
				break;
			case "net":
				s.net += 1;
				break;
			case "beam":
				s.beam += 1;
				break;
			case "research":
				s.research += 1;
				mark(`research${s.research}`);
				if (s.research >= ACH_RESEARCH) rush("gen.research");
				break;
			case "tool":
				s.tool[o.row] += 1;
				mark(`${o.row}${s.tool[o.row]}`);
				break;
		}
		checkOpens();
		const sku = o.kind === "zone" ? `zone${s.zone + 1}` : o.kind === "heater" ? `heater${s.heater + 1}` : o.kind === "follow" ? `follow${followSlots}` : o.kind === "tool" ? `${o.row}${s.tool[o.row]}` : o.kind;
		bought(sku, o.price, SINK_OF[o.kind]);
	};
	// Buys from the wallet (upgrades work anywhere; a zone needs the walk to its barrier), then makes a
	// pen trip when the collector is nearly full, or when it would pay for a zone, heater or slot and
	// the walk there and back is shorter than earning the rest from catch rewards where the player is
	// (`catchRate`: Coins per second from catches, smoothed over the last blocks).
	let catchRate = 0;
	const tripSeconds = (kind) => {
		const back = kind === "zone" ? geo.barrier(s.zone + 2) : s.pos === PEN ? PEN : s.pos;
		return (geo.dist(s.pos, PEN) + geo.dist(PEN, back)) / speed();
	};
	const tripPays = (o) => {
		const stay = catchRate > 0 ? (o.price - s.coins) / catchRate : Infinity;
		return tripSeconds(o.kind) < stay;
	};
	const decide = () => {
		for (let guard = 0; guard < 1000; guard++) {
			const list = wanted();
			const nowBuy = list.find((o) => !o.blocked && o.price <= s.coins);
			if (nowBuy) {
				if (nowBuy.kind === "zone") walkTo(geo.barrier(s.zone + 2));
				apply(nowBuy);
				continue;
			}
			const have = s.coins + collectible();
			const tripFor = list.find((o) => o.trip && o.price <= have && tripPays(o));
			const full = ips > 0 && collectible() > 0 && s.stored >= 0.95 * Math.min(Number.MAX_SAFE_INTEGER, ips * capSeconds);
			if (tripFor || full) {
				log("trip", { what: tripFor ? tripFor.kind : "full" });
				if (!tripFor) {
					mstats.fullTrips += 1;
					fullInZone += 1;
				}
				ema.tripSec = ema.tripSec > 0 ? (1 - EMA) * ema.tripSec + EMA * tripSeconds("full") : tripSeconds("full");
				penVisit();
				continue;
			}
			return;
		}
		throw new Error("decide() did not settle");
	};

	// Blocks. With the field (default): each zone holds blocksPerZone visible prizes (R1, R2) rolled as
	// IceSpawnLogic does (class by spawn weight among the classes below their cap in that zone, then
	// rarity, size, variant and Spark); the player farms the highest unlocked zone whose Small blocks
	// it can thaw, takes the thawable block with the most pet income per second of cycle, and the
	// cracked slot rerolls at once (the 6 s respawn is ignored). An open class, warm or shell note of
	// that zone takes the best such block first. Without the field (opts.field === false, the audit
	// 2.3 fixes only): any class is always available and the choice uses expected values, as before.
	// In a crowd the fields are the server's: a block another player took is skipped until it cracks.
	const useField = opts.field !== false;
	// R14 work; the rev 55 thaw bonuses (Thaw talents and huddles, Hearth) divide it by (1 + thaw) x
	// (1 + Hearth): rev 69 narrows the lines instead of speeding the beam, the same time outside the x40
	// speed cap (and Overdrive taps on the shorter thaw)
	const thawBonus = () => (meta ? (1 + tot("thaw")) * (1 + (skillOn("hearth") ? skillEffect(D, "hearth", skillOn("hearth")).thaw : 0)) : 1);
	// Spec rev 161 (crack shapes; report variants only): opts.effort = { [class id]: factor } scales a
	// class's thaw work by the hand's measured time over its class seconds (trace_sim's ICE-07 active
	// hand, tools/sim/out/thaw_effort.json). Without it every class is at its class seconds, as before.
	const effortOf = (cls) => (opts.effort && opts.effort[cls.id] > 0 ? opts.effort[cls.id] : 1);
	const thawWork = (zone, cls) => {
		const heat = heatNow();
		if (heat < needOf(zone, cls)) return Infinity; // R18
		// R14 rev 124: (Heat / full-speed heat)^0.6 below the full-speed heat only
		return (cls.seconds * effortOf(cls)) / Math.pow(Math.min(1, heat / (zone.heat * cls.heat)), D.thaw.exponent) / thawBonus();
	};
	// spec rev 69 (R14): a block's thaw time is its class time x its rarity's factor (EconomyData
	// thaw.rarity; 1 for Common..Rare, so early pacing is unchanged)
	const rarityTime = (rarity) => (D.thaw.rarity && D.thaw.rarity[rarity] !== undefined ? D.thaw.rarity[rarity] : 1);
	// COR-02 (R12 rev 147 (f)): Core Warmth, x`mult` melt for `warm` s after each Core Ice the player
	// joins (opts.coreWarmth = { first, every, event, warm, mult, attend }: the hub clock's first rise
	// and period, the event's length, the window, the multiplier, every `attend`-th event joined). An
	// upper bound: the walk to the crater and the event's own minutes cost no play time here.
	const CW = opts.coreWarmth;
	let warmthUntil = -Infinity;
	const coreWarmthNow = () => {
		if (!CW) return 1;
		// The standalone sensitivity model assumes immediate attendance. In a
		// full event run the player must actually arrive and finish the trace.
		if (opts.coreIce) return s.t < warmthUntil ? CW.mult : 1;
		const t = (crowd ? now() : dayPhase + s.t) - CW.first - CW.event; // since the first event ended
		if (t < 0) return 1;
		const k = Math.floor(t / CW.every);
		if (k % (CW.attend || 1) !== 0) return 1;
		return t - k * CW.every < CW.warm ? CW.mult : 1;
	};
	const thawSpeed = (warm) => (1 + D.beam.timeCut * s.beam) * (P.thawSpeed || 1) * (warm ? warmMult : 1) * weatherNow().thawSpeed * coreWarmthNow();
	// R43: the block's mode under the policy; its thaw time inside the x40 cap with the burst
	const ratioOf = (zone, cls) => heatNow() / (zone.heat * cls.heat);
	const modeOf = (zone, cls) => hasMeter(D, zone.id, ratioOf(zone, cls)) ? modeFor(D, modePolicy, s.zone, cls.id) : "normal";
	const thawSeconds = (work, warm, mode) => Math.max(D.thaw.minSeconds, modeSeconds(work, thawSpeed(warm), D.power[mode]));
	// R44: the modelled player's tool stats (its rows; pets' tool stats when it happens to have them)
	const statsNow = () => {
		const pets = meta ? bon.totals : {};
		const stats = toolStats(D, s.tool, pets, skillOn("frostAura") ? skillEffect(D, "frostAura", skillOn("frostAura")).cooling : 0);
		stats.beam = s.beam;
		stats.mastery = Math.min(pets.mastery || 0, D.overheat.caps.mastery);
		stats.emergency = Math.min(pets.emergency || 0, D.overheat.caps.emergency);
		return stats;
	};
	// R42 / R45: the chance one attempt overheats (P = Heat / full-speed heat, the zone base x class heat)
	const ohChance = (zone, cls, mode, st = statsNow()) => (OH ? overheatChance(D, OH, zone.id, cls.id, mode, ratioOf(zone, cls), st) : 0);
	const catchMid = D.rarities.map((r) => (r.catch[0] + r.catch[1]) / 2);
	// Isolated progression comparisons can swap only this rule. Keep block selection,
	// expected catch time and actual cost on the same curve.
	const catchTimeFactor = opts.catchFactor ?? catchFactor;
	// ring seconds of a rarity in a zone at the zone's gear (rev 51; zoneCatch false: rev 44, no zone term)
	const ringBase = (zone, rarity) => (useZoneCatch ? zoneRing(D, zone, catchMid[rarity]) : catchMid[rarity]);
	// with Catch speed, Wide net and Steady (ECO-03)
	const ringAt = (zone, rarity, cf) => {
		const r = ringBase(zone, rarity);
		// Wide Net and Steady model missed contact. Neither raises the server fill rate.
		const raw = r * contactMul * cf;
		if (opts.perfectContact) return contactSeconds(D, raw);
		const elapsed = meta ? r * ringMul * (steadyNow ? steadyFactor(r, steadyNow.drain, steadyNow.grace) : 1) : r;
		return (raw > 0 && raw < D.catch.softContactSeconds ? elapsed * (contactSeconds(D, raw) / raw) : elapsed) * cf;
	};
	const capOf = (zone, cls) => {
		const o = zone.spawnCaps && zone.spawnCaps[cls.id];
		return o !== undefined ? o : cls.spawnCap;
	};
	const ALL_RARE = new Set([4, 5, 6, 7, 8]);
	// rev 150 (R25): whether species `id`'s spawn condition holds now (an `area` species never: the model
	// has no Heartwood); the night is the last 10 min of the 30-min day (R24)
	// Ice.start fills every zone before Weather.start. Lazily creating a field
	// when a player gets there must not grant it arrival-time night spawns.
	const eligible = (id, night, weather) => {
		const c = COND && COND.get(id);
		return !c || (!c.area && (!c.time || (c.time === "night") === night) && (!c.weather || c.weather === weather));
	};
	const initialSpecies = (id) => eligible(id, false, undefined);
	const condHolds = (id) => !COND || !COND.has(id) || eligible(id, coreClock() % DAY_SECONDS >= NIGHT_FROM, weatherId());
	const applyConditions = (zone, entry, rarity, sp, resting, random, holds = condHolds) => {
		const list = entry.allowed[rarity];
		if (COND && !holds(sp)) {
			// rev 150 (R25, SpeciesConditions.apply): a species whose condition fails is replaced by one
			// of its tier whose condition holds, else of the nearest such tier (the more common on a
			// tie, never a resting tier); one more draw from the species stream
			let ok = list.filter(holds);
			if (ok.length === 0) {
				let bestT = -1;
				let bestD = Infinity;
				for (let t2 = 0; t2 < entry.allowed.length; t2++) {
					if (!(zone.mix[t2] > 0) || (resting && resting.has(t2))) continue;
					const d = Math.abs(t2 - rarity);
					if (d < bestD && entry.allowed[t2].some(holds)) [bestT, bestD] = [t2, d];
				}
				if (bestT >= 0) {
					rarity = bestT;
					ok = entry.allowed[bestT].filter(holds);
				}
			}
			if (ok.length > 0) sp = ok[Math.floor(random() * ok.length)];
		}
		return { rarity, sp };
	};
	const rollPrize = (zi, counts, first) => {
		const zone = D.zones[zi];
		const ci = pick(
			D.classes.map((c, i) => {
				const cap = capOf(zone, c);
				return c.spawnWeight > 0 && (cap === undefined || counts[i] < cap) ? c.spawnWeight : 0;
			}),
			rollRng,
		);
		counts[ci] += 1;
		return rollClass(zi, ci, first);
	};
	const rollClass = (zi, ci, first, wantedNotes) => {
		const zone = D.zones[zi];
		const cls = D.classes[ci];
		let rarity;
		let sp;
		if (meta) {
			// IceLogic.classWeights: only tiers the zone has species of; R35: resting tiers weigh 0 (the
			// first fill, at server start, holds no Legendary-or-rarer)
			const resting = server.clocks ? (first ? ALL_RARE : restingTiers(server.clocks[zi], now())) : undefined;
			const entry = server.spTable[zi][ci];
			const w = table[zi][ci].w.map((x, t) => (entry.has[t] && !(resting && resting.has(t)) ? x : 0));
			if (!(w.reduce((a, x) => a + x, 0) > 0)) throw new Error(`no spawnable tier: ${zone.id} ${cls.id}`);
			rarity = fitTier(zone, entry, pick(w, rollRng), resting);
			if (rarity < 0) throw new Error(`no tier fits: ${zone.id} ${cls.id}`);
			const list = entry.allowed[rarity];
			sp = list[Math.floor(server.speciesRng() * list.length)];
			({ rarity, sp } = applyConditions(zone, entry, rarity, sp, resting, server.speciesRng, first ? initialSpecies : condHolds));
			if (rarity >= LEGENDARY && server.clocks) restSpawned(D, server.clocks[zi], rarity, now(), server.rng);
		} else rarity = pick(table[zi][ci].w, rollRng);
		const size = cls.size[0] + rollRng() * (cls.size[1] - cls.size[0]);
		const variant = rollVariant(D, rollRng, first ? 1 : weatherNow().variantChance);
		const grade = useSpark ? sparkRoll(rollRng, D.spark.weights) : undefined;
		const factor = grade === undefined ? 1 : D.spark.factors[grade];
		// Only the no-field benchmark can deliberately seek a warm or shell block.
		// A real field must still contain such a block before the player can pick it.
		const warm = zone.id === "forge" && (wantedNotes?.some((n) => n.note.kind === "warm") || rollRng() < WARM_SHARE);
		const shell = zone.id === "coral" && cls.id !== "small" && (wantedNotes?.some((n) => n.note.kind === "shell") || rollRng() < SHELL_CHANCE);
		return { ci, rarity, sp, size, variant, grade, factor, warm, shell, income: petIncome(D, zone, rarity, variant, factor, size, sizeIncome, meta?.cat?.byId.get(sp)) };
	};

	// Comets (SOC-02, spec rev 110; opts.comets, off unless asked). A solo server's comet: every
	// geo.comets.every seconds from the last comet's end one lands in a zone the player has unlocked
	// (uniform), claimable from the impact (FALL) for FADE seconds. Its prize follows IceLogic.rollClass
	// with opts.comet: the comet class's tier weights one tier up (SHIFT), nothing below FLOOR, the R35
	// rests (resting tiers weigh 0; the tier fallback skips them and the tiers below FLOOR) and the
	// rest it starts, then Starfall (D.cometVariants) before the usual variant roll. Behaviour (an
	// assumption): after each catch the player takes a live comet it can thaw, in its farm zone only
	// (opts.comets.take "farm", default) or in any unlocked zone ("any", walking there); it never
	// waits for one. Comets draw from their own stream, so every other draw is the run's own.
	// Overrides for tuning: opts.comets.every [lo, hi], opts.comets.starfall (chance).
	const CM = opts.comets && geo.comets ? { ...geo.comets, ...opts.comets } : null;
	// One server-owned clock and prize. Peers cannot roll or claim copies.
	const cometRng = CM && (server.cometRng ??= mulberry32(((server.seed ?? seed) ^ 0x68e31da4) >>> 0));
	const cometStats = { taken: 0, starfall: 0, rare: 0, byTier: {} };
	const delay = () => CM.every[0] + Math.floor(cometRng() * (CM.every[1] - CM.every[0] + 1));
	const clock = CM && (server.comets ??= { next: delay(), live: undefined, landed: 0, claimed: 0, faded: 0, zones: [] });
	if (CM) clock.zones.push((time) => {
		if (time < join || time >= join + horizon || (done && now() <= time)) return -1;
		let index = s.zone;
		while (index > 0 && (ev[`zone${index + 1}`] ?? Infinity) > time - join) index--;
		return index;
	});
	const cometClass = (zi) => {
		for (const id of CM.classes) {
			const ci = D.classes.findIndex((c) => c.id === id);
			// CometLogic.classFor: the first class with a tier the zone mixes and (meta) has species of
			if (ci >= 0 && table[zi][ci].w.some((x, t) => x > 0 && (!meta || server.spTable[zi][ci].has[t]))) return ci;
		}
		return -1;
	};
	const rollComet = (zi, start) => {
		const zone = D.zones[zi];
		const ci = cometClass(zi);
		const launch = crowd ? start : dayPhase + start - join;
		const weather = W ? weatherAt(server.weatherCycle, launch) : undefined;
		const cls = D.classes[ci];
		const n = D.rarities.length;
		const moved = new Array(n).fill(0);
		cls.weights.forEach((x, i) => {
			if (x > 0) moved[Math.max(Math.min(i + CM.shift, n - 1), CM.floor)] += x;
		});
		let rarity;
		let sp;
		if (meta) {
			const entry = server.spTable[zi][ci];
			const resting = server.clocks ? restingTiers(server.clocks[zi], start) : new Set();
			const w = moved.map((x, t) => (zone.mix[t] > 0 && entry.has[t] && !resting.has(t) ? x : 0));
			const skip = new Set(resting);
			for (let t = 0; t < CM.floor; t++) skip.add(t);
			const drawn = pick(w, cometRng);
			rarity = fitTier(zone, entry, drawn, skip);
			if (rarity < 0) rarity = fitTier(zone, entry, drawn, resting);
			if (rarity < 0) throw new Error(`no comet tier fits: ${zone.id} ${cls.id}`);
			const list = entry.allowed[rarity];
			sp = list[Math.floor(cometRng() * list.length)];
			const holds = (id) => eligible(id, launch % DAY_SECONDS >= NIGHT_FROM, weather);
			({ rarity, sp } = applyConditions(zone, entry, rarity, sp, skip, cometRng, holds));
			if (rarity >= LEGENDARY && server.clocks) restSpawned(D, server.clocks[zi], rarity, start, cometRng);
		} else rarity = pick(moved.map((x, t) => (zone.mix[t] > 0 ? x : 0)), cometRng);
		const size = cls.size[0] + cometRng() * (cls.size[1] - cls.size[0]);
		const sf = D.cometVariants[0];
		const starfall = CM.starfall ?? (sf ? sf.chance : 0);
		const variant = sf && cometRng() < starfall ? sf : rollVariant(D, cometRng, weatherEffects(W, weather).variantChance);
		const grade = useSpark ? sparkRoll(cometRng, D.spark.weights) : undefined;
		const factor = grade === undefined ? 1 : D.spark.factors[grade];
		return { ci, rarity, sp, size, variant, grade, factor, warm: false, shell: false, comet: true, income: petIncome(D, zone, rarity, variant, factor, size, sizeIncome, meta?.cat?.byId.get(sp)) };
	};
	const cometEnded = (t) => {
		clock.live = undefined;
		clock.next = t + delay();
	};
	// Catch up through the requested instant, even between two player actions.
	// The prize is fixed at launch. Only an impact counts as a landing.
	const advanceComets = (at) => {
		for (;;) {
			if (clock.live) {
				if (at < clock.live.at) return;
				if (clock.live.falling) {
					clock.live.falling = false;
					clock.landed++;
				}
				if (at < clock.live.at + CM.fade) return;
				clock.faded++;
				cometEnded(clock.live.at + CM.fade);
				continue;
			}
			if (at < clock.next) return undefined;
			const top = Math.max(...clock.zones.map((zone) => zone(clock.next)));
			if (top < 0) {
				clock.next = at + delay();
				return undefined;
			}
			const zi = Math.floor(cometRng() * (top + 1));
			clock.live = { zi, at: clock.next + CM.fall, b: rollComet(zi, clock.next), falling: true };
		}
	};
	if (CM) clock.advance ??= advanceComets;
	const cometChoice = () => {
		if (!CM || s.t >= horizon) return undefined;
		const at = now();
		clock.advance(at);
		if (!clock.live || clock.live.falling) return undefined;
		const { zi, b } = clock.live;
		if (zi > s.zone) return undefined;
		if (CM.take !== "any" && zi !== farmZone()) return undefined;
		const zone = D.zones[zi];
		const work = thawWork(zone, D.classes[b.ci]);
		if (!isFinite(work)) return undefined;
		if (ohChance(zone, D.classes[b.ci], modeOf(zone, D.classes[b.ci])) >= 1) return undefined;
		// A trace can reserve only after arrival. Yield to earlier peers while
		// walking, then recheck the current prize, unlock, expiry and tools.
		const destination = geo.mid(zi + 1);
		const travel = geo.dist(s.pos, destination) / speed();
		if (s.t + travel >= horizon || at + travel >= clock.live.at + CM.fade) return undefined;
		if (travel > 0 && crowd) {
			log("approach", { travel });
			walkTo(destination);
			return { travelling: true };
		}
		clock.claimed++;
		// The next delay starts at the crack (Comets.step), after the walk
		// and thaw but before the chase. iterate finishes this reservation.
		cometStats.taken += 1;
		if (b.variant.id !== "normal" && b.variant.source === "comet") cometStats.starfall += 1;
		if (b.rarity >= LEGENDARY) cometStats.rare += 1;
		cometStats.byTier[b.rarity] = (cometStats.byTier[b.rarity] || 0) + 1;
		return { zi, idx: -1, b, work: work * rarityTime(b.rarity), cf: catchTimeFactor(D, zone, s.boots, s.net), comet: true };
	};
	// Core Ice rewards (spec rev 156, R12; opts.coreIce, off unless asked). The hub clock's rises
	// (first, every: the same clock as opts.coreWarmth); the player joins every `attend`-th one at its
	// next cycle start: walks to the hub (the pen pad stands in for the crater) and traces `event` s
	// (rev 156: every participant at the reference pace, 75 x n^-0.15 s of beam; a solo event plus the
	// moves), then the reward: Coins max(incomeSeconds x income/s, minBases x the best zone's base
	// income x the Coin mult) x `share` (clamp(share x n, 0.5, 1.5); 1: a fair share), and a pet of the
	// best zone from `table` (tier index -> weight; tiers without a species there are dropped), titan
	// size, a variant and a Spark grade. The per-account cooldown equals the clock, so a stayer is never
	// refused (Logic/CoreIceLogic.ready). The lobby's R35 rest after a Legendary reward is not modelled
	// (0.5 % per event, one player). Each reward is logged in coreStats.events for the report. For the
	// report's split: `pet: false` drops the pet (Coins only), `coins: false` the Coins, `found: false`
	// keeps the pet but leaves its species out of the Bestiary's found count (the rev 150 zone gate).
	const CI = opts.coreIce;
	const coreRng = mulberry32((seed ^ 0x2c0e1ce5) >>> 0);
	const catchCoins = (income) => Math.floor(income * D.thawRewardSeconds * catchMult() * (1 + tot("coins")));
	const coreStats = { joined: 0, seconds: 0, coins: 0, petCoins: 0, byTier: {}, events: [] };
	let coreNext = Infinity; // the next rise on the clock: the first at or after the player's join
	if (CI) {
		const c0 = coreClock();
		coreNext = c0 <= CI.first ? CI.first : CI.first + Math.ceil((c0 - CI.first) / CI.every) * CI.every;
	}
	const titanCi = D.classes.findIndex((c) => c.id === "titan");
	const rollCore = (zi) => {
		const zone = D.zones[zi];
		const entry = meta ? server.spTable[zi][titanCi] : undefined;
		const w = CI.table.map((x, t) => (x > 0 && (!entry || entry.allowed[t].length > 0) ? x : 0));
		let rarity = pick(w, coreRng);
		const list = entry ? entry.allowed[rarity] : undefined;
		let sp = list ? list[Math.floor(coreRng() * list.length)] : undefined;
		if (entry && COND && !condHolds(sp)) {
			// CoreIceLogic.closed prevents a fallback outside the reward table.
			const closed = new Set(w.flatMap((weight, i) => weight > 0 ? [] : [i]));
			({ rarity, sp } = applyConditions(zone, entry, rarity, sp, closed, coreRng));
		}
		const cls = D.classes[titanCi];
		const size = cls.size[0] + coreRng() * (cls.size[1] - cls.size[0]);
		const variant = rollVariant(D, coreRng);
		const grade = useSpark ? sparkRoll(coreRng, D.spark.weights) : undefined;
		const factor = grade === undefined ? 1 : D.spark.factors[grade];
		return { ci: titanCi, rarity, sp, size, variant, grade, factor, warm: false, shell: false, core: true, income: petIncome(D, zone, rarity, variant, factor, size, sizeIncome, meta?.cat?.byId.get(sp)) };
	};
	const coreEvent = () => {
		if (!CI) return;
		const clock = coreClock();
		if (clock < coreNext) return;
		const k = Math.floor((clock - CI.first) / CI.every); // the latest rise (earlier ones were missed)
		coreNext = CI.first + (k + 1) * CI.every;
		if (k % (CI.attend || 1) !== 0) return;
		const rise = CI.first + k * CI.every;
		if (clock - rise >= CI.fade) return;
		const t0 = s.t;
		walkTo(PEN);
		const arrival = coreClock() - rise;
		// A solo walk cannot keep untouched ice alive. Once the trace
		// starts, the separate work deadline replaces the idle deadline.
		if (arrival >= CI.fade) {
			coreStats.seconds += s.t - t0;
			return;
		}
		if (CI.event >= CI.limit) {
			advance(CI.limit);
			coreStats.seconds += s.t - t0;
			return;
		}
		advance(CI.event);
		coreStats.seconds += s.t - t0;
		const zi = s.zone;
		const zone = D.zones[zi];
		// Exhibit.incomePerSecond includes Income Rush, but not the active-play
		// accrual bonus. The stress profile already folds Rush into coinMult.
		const rate = ips * (achBoosts && s.t < rushUntil ? 2 : 1);
		const amount = Math.floor(Math.max(rate * CI.incomeSeconds, CI.minBases * zone.income * Math.max(Math.min(baseCoins, actCapAt), 1)));
		const coins = CI.coins === false ? 0 : Math.min(walletCap - s.coins, Math.floor(amount * (CI.share ?? 1)));
		credit(coins, "CoreIce");
		coreStats.coins += coins;
		if (CW) warmthUntil = s.t + CW.warm;
		const b = rollCore(zi);
		// CoreIce.reward pays the event share first. Rewards.release then
		// pays ordinary catch Coins on the pet, even for instant releases.
		const petCoins = CI.pet === false || CI.coins === false ? 0 : Math.min(walletCap - s.coins, catchCoins(b.income));
		credit(petCoins, "Catch");
		coreStats.petCoins += petCoins;
		coreStats.joined += 1;
		coreStats.byTier[b.rarity] = (coreStats.byTier[b.rarity] || 0) + 1;
		// the pet against the exhibit's best at the time (is it worth showing?)
		const shownBest = ex.shown.reduce((a, p) => Math.max(a, p.income), 0);
		coreStats.events.push({ t: s.t, rise, arrival, zone: zi, rarity: b.rarity, sp: b.sp, coins, petCoins, ips: rate, baseRate: ips, income: b.income, shownBest });
		if (CI.pet === false) return;
		catchNotes(b, zi);
		grantPet(b, b.income, zi, CI.found !== false);
	};
	const fields = server.fields;
	const fieldOf = (zi) => {
		if (!fields[zi]) {
			const counts = D.classes.map(() => 0);
			const blocks = [];
			for (let i = 0; i < D.blocksPerZone; i++) blocks.push(rollPrize(zi, counts, true));
			fields[zi] = { counts, blocks };
		}
		return fields[zi];
	};
	const farmZone = () => {
		let z = s.zone;
		while (z > 0 && heatNow() < needOf(D.zones[z], D.classes[0])) z--;
		return z;
	};
	const openNotes = (zi) => notes.filter((n) => n.doneAt === undefined && n.note.zone <= s.zone && (!n.note.inZone || n.note.zone === zi));
	// One zone's choice: the best thawable block, or the best one an open note of that zone wants
	// (`onlyWanted`: nothing else). Returns undefined when it has no such block.
	const chooseIn = (zi, onlyWanted) => {
		const zone = D.zones[zi];
		const f = fieldOf(zi);
		const cf = catchTimeFactor(D, zone, s.boots, s.net);
		const st = statsNow();
		const per = D.classes.map((cls) => {
			const work = thawWork(zone, cls);
			const mode = modeOf(zone, cls);
			const ok = isFinite(work);
			const p = ok ? ohChance(zone, cls, mode, st) : 0;
			// a block the player can never finish (R42 chance 1) is not thawable for it
			return { work: ok && p < 1 ? work : Infinity, mode, p, plain: ok ? thawSeconds(work, false, mode) : Infinity, warm: ok ? thawSeconds(work, true, mode) : Infinity };
		});
		// the cycle prices in the expected overheat loss (the player knows its own risk)
		const score = (b) => {
			const c = per[b.ci];
			const thaw = (b.warm ? c.warm : c.plain) * rarityTime(b.rarity);
			// Spark is hidden until grant. An unknown species has no visible Fairy tag either.
			const known = foundSp.has(b.sp) ? meta?.cat.byId.get(b.sp) : undefined;
			const estimate = petIncome(D, zone, b.rarity, b.variant, 1, b.size, sizeIncome, known);
			return estimate / (D.thaw.overheadSeconds + thaw + overheatExpect(D, c.p, thaw).lost + ringAt(zone, b.rarity, cf));
		};
		const open = openNotes(zi);
		const wants = (b) =>
			open.some(
				(n) =>
					(n.note.kind === "thaw" && n.note.classes.includes(D.classes[b.ci].id)) ||
					(n.note.kind === "warm" && b.warm) ||
					(n.note.kind === "shell" && b.shell) ||
					(n.note.kind === "overdrive" && per[b.ci].mode === "overdrive") ||
					(n.note.kind === "rarity" && b.rarity >= n.note.min) ||
					(n.note.kind === "variant" && b.variant.id !== "normal"),
			);
		let best = -1;
		let bestScore = -1;
		let bestKey = -1;
		let wanted = -1;
		let wantedScore = -1;
		// rev 150: while the next zone's species gate is short, a "???" block of the top zone first
		const seek = zi === s.zone && gateShort();
		let fresh = -1;
		let freshScore = -1;
		// the first block is the FTUE guide's target (§9: the nearest thawable block), not a choice:
		// any thawable block, at random
		const first = grantedPets === 0;
		// Keen nose (R38): the rarest thawable visible block (the model sees all 30), then the best score
		const keen = !first && meta && meta.keenNose && skillOn("keenNose") > 0;
		f.blocks.forEach((b, i) => {
			if (b.pending !== undefined) {
				if (b.pending > now()) return;
				// crowds: a cracked slot rerolls once its crack time has passed (R1, R20)
				f.counts[b.ci] -= 1;
				f.blocks[i] = b = rollPrize(zi, f.counts, false);
			}
			if (!isFinite(per[b.ci].work)) return;
			const sc = first ? rng() : score(b);
			const k = keen ? b.rarity : 0;
			if (k > bestKey || (k === bestKey && sc > bestScore)) [best, bestScore, bestKey] = [i, sc, k];
			if (!first && sc > wantedScore && wants(b)) [wanted, wantedScore] = [i, sc];
			if (seek && !first && sc > freshScore && !foundSp.has(b.sp)) [fresh, freshScore] = [i, sc];
		});
		const idx = wanted >= 0 ? wanted : onlyWanted ? -1 : fresh >= 0 ? fresh : best;
		if (idx < 0) return undefined;
		const chosen = f.blocks[idx];
		return { zi, idx, b: chosen, work: per[chosen.ci].work * rarityTime(chosen.rarity), cf };
	};
	// the field choice: an open thaw note of an earlier zone whose block the player can thaw now takes
	// a detour there; otherwise the farm zone (or the zone below it when nothing there is thawable)
	const chooseField = () => {
		const zf = farmZone();
		for (const n of notes) {
			if (n.doneAt !== undefined || n.note.kind !== "thaw" || !n.note.inZone || n.note.zone >= zf || n.note.zone > s.zone) continue;
			const d = chooseIn(n.note.zone, true);
			if (d) return d;
		}
		for (let zi = zf; zi >= 0; zi--) {
			const c = chooseIn(zi, false);
			if (c) return c;
		}
		return undefined; // a crowd may have taken every thawable block
	};
	// the expected-value choice (no field)
	const chooseExpected = () => {
		let best = null;
		const choices = [];
		for (let zi = 0; zi <= s.zone; zi++) {
			for (const t of table[zi]) {
				if (!t.allowed) continue;
				const work = thawWork(t.zone, t.cls);
				if (!isFinite(work)) continue;
				const mode = modeOf(t.zone, t.cls);
				const p = ohChance(t.zone, t.cls, mode);
				if (p >= 1) continue;
				const cf = catchTimeFactor(D, t.zone, s.boots, s.net);
				const eCatch = t.w.reduce((acc, wi, i) => acc + (wi / t.total) * ringAt(t.zone, i, cf), 0);
				const eRarity = t.w.reduce((acc, wi, i) => acc + (wi / t.total) * rarityTime(i), 0);
				const thaw = thawSeconds(work * eRarity, false, mode);
				const sc = t.eInc / (D.thaw.overheadSeconds + thaw + overheatExpect(D, p, thaw).lost + eCatch);
				const candidate = { zi, t, work, cf, sc };
				choices.push(candidate);
				if (!best || sc > best.sc) best = candidate;
			}
		}
		if (!best) return undefined;
		for (const n of openNotes(best.zi)) {
			if (n.note.kind !== "thaw") continue;
			const wanted = choices.find((x) => x.zi === best.zi && n.note.classes.includes(x.t.cls.id));
			if (wanted) {
				best = wanted;
				break;
			}
		}
		const cls = best.t.cls;
		const ci = D.classes.indexOf(cls);
		const b = rollClass(best.zi, ci, false, openNotes(best.zi));
		return { zi: best.zi, idx: -1, b, work: best.work * rarityTime(b.rarity), cf: best.cf };
	};

	// Album.check runs after auto-fill and before a manual lineup change.
	// The payout uses the previous multiplier, including any active Rush,
	// excluding the activity factor and the newly granted bonus.
	const claimAlbum = (biome, n) => {
		const bonus = opts.album.bonuses[n];
		// In the payout-only experiment a real milestone can have zero rate bonus.
		if (bonus === undefined) return;
		const rate = ips * (achBoosts && s.t < rushUntil ? 2 : 1);
		const before = s.coins;
		if (n === opts.album.at) {
			const base = D.zones.find((z) => z.id === biome).income;
			credit(Math.floor(Math.max(rate * D.bestiary.milestoneIncomeSeconds, D.bestiary.milestoneMinBase * base)), "Milestone");
		}
		albumBonus += bonus;
		// A stress profile above the ordinary cap already embeds Income Rush.
		coinMult = Math.min(baseCoins * (1 + albumBonus), Math.max(actCapAt, baseCoins));
		actMult = activityFactor();
		refresh();
		log("album", { biome, n, rate, credited: s.coins - before, albumBonus, coinMult, actMult });
	};

	// Rewards.onGranted also runs for instant Core prizes. Evolution is a
	// separate event and never advances catch counts or variant records.
	const recordNotes = (e) => {
		for (const n of notes) {
			if (n.doneAt !== undefined || n.note.zone > s.zone) continue;
			n.count = noteStep(n.note, n.count, e);
			if (n.count >= (n.note.n || 1)) {
				n.doneAt = s.t;
				const pay = notesReward(D, n.note.zone);
				credit(pay, "Milestone");
				zoneStats[s.zone].notesCoins += pay;
				log("note", { id: n.note.id, amount: pay });
			}
		}
	};
	const onEvolution = (stars) => recordNotes({ stars });
	const catchNotes = (b, zone, overdrive = false) => {
		if (!notes.length) return;
		const sp = meta?.cat.byId.get(b.sp);
		recordNotes({
			zone, cls: D.classes[b.ci].id, rarity: b.rarity, grade: b.grade, variant: b.variant.id,
			shell: b.shell, warm: b.warm, overdrive, twist: sp?.twist, archetype: sp?.archetype,
			nightSpecies: meta?.cat.conditions?.get(b.sp)?.time === "night",
			night: coreClock() % DAY_SECONDS >= NIGHT_FROM,
		});
	};

	// Grant order drives first-follow and FTUE. Ordinary chase statistics and
	// instant Core grants still have independent IDs and counters.
	const grantPet = (b, income, zoneIndex, discover = true) => {
		grantedPets += 1;
		if (grantedPets === 1) mark("firstPet");
		if (grantedPets === 2) mark("secondPet");
		const follows = firstFollows && grantedPets === 1;
		const discovered = discover && b.sp !== undefined && !foundSp.has(b.sp);
		if (discovered) {
			foundSp.add(b.sp);
			foundAt[zoneIndex].push(s.t);
			const need = gateNeed(zoneIndex);
			if (need > 0 && foundAt[zoneIndex].length === need) mark(`gate${zoneIndex + 2}`);
		}
		if (!meta) {
			if (!follows) exhibitCatch(ex, { income, factor: b.factor, grade: b.grade }, slots(), keep);
			refresh();
			return follows;
		}
		const pet = { uid: b.core ? -1 - coreStats.joined : count, sp: b.sp, rarity: b.rarity, income, factor: b.factor, grade: b.grade, stars: 1, place: "stored" };
		if (evolve) {
			pet.variant = b.variant.id;
			pet.size = b.size;
			// Free a place before the catch. Never remove a follower, earner or last copy.
			if (ex.reserve.length + ex.shown.length + fol.length >= keep) {
				const index = ex.reserve.findLastIndex((p) => copies.get(p.sp).length > 1);
				if (index < 0) throw new Error("No stored duplicate to release");
				const [removed] = ex.reserve.splice(index, 1);
				const owned = copies.get(removed.sp);
				owned.splice(owned.indexOf(removed), 1);
			}
		}
		let list = copies.get(pet.sp);
		const fresh = !list;
		if (!list) {
			list = [];
			copies.set(pet.sp, list);
		}
		list.push(pet);
		list.sort((a, c) => c.income - a.income);
		if (!evolve && list.length > COPIES_KEPT) {
			const i = list.findLastIndex((p) => p.place !== "follow");
			list.splice(i, 1); // released (R7); a pet on show or in the reserve list still earns there
		}
		if (follows) {
			pet.place = "follow";
			pet.first = true; // rev 63: it keeps following until the plan needs its slot
			fol.push(pet);
		}
		// bonuses change only when the exhibit or the followers do; the followers plan only when a new
		// species is found (follower skill strength depends on rarity, never stars)
		let actions = 0;
		if (follows || exhibitCatch(ex, pet, slots(), keep) || evolve) {
			syncPlaces();
			if (evolve && !follows) actions = evolveCopies(D, ex, list, pet, mstats.merges, onEvolution);
			update();
		}
		if (discovered && opts.album) {
			const biome = meta.cat.byId.get(pet.sp).biome;
			claimAlbum(biome, (foundIn[biome] || 0) + 1);
		}
		if (actions && opts.mergeSeconds) advance(actions * opts.mergeSeconds);
		if (fresh) refreshFollowers();
		if (discovered) {
			// rev 151: the found12 rows and the 140-found milestone (Income Rush, once each)
			const zoneId = meta.cat.byId.get(pet.sp)?.biome;
			if (zoneId !== undefined) {
				foundIn[zoneId] = (foundIn[zoneId] || 0) + 1;
				if (foundIn[zoneId] >= ACH_FOUND_ZONE && ACH_BOOSTS[`${zoneId}.found12`] !== undefined) rush(`${zoneId}.found12`);
			}
			for (const n of Object.keys(ALBUM_RUSH)) if (foundSp.size >= Number(n)) rush(`found${n}`);
		}
		return follows;
	};

	let started = false;
	let done = false;
	// A peer can move while we walk to a comet. Keep the whole approach in
	// the next catch's travel share, even if somebody else takes the prize.
	let iterStart;
	const iterate = () => {
		iterStart ??= s.t;
		const beforeCore = s.t;
		coreEvent(); // rev 156 (opts.coreIce): a due Core Ice the player joins, before the next catch
		if (crowd && s.t > beforeCore) return; // peers can claim while we participate
		const o = cometChoice() || (useField ? chooseField() : chooseExpected()); // rev 110: a live comet first (opts.comets)
		if (o?.travelling) return;
		if (!o) {
			advance(5); // every thawable block is taken by other players: look around
			return;
		}
		const zoneIndex = o.zi;
		walkTo(geo.mid(zoneIndex + 1));
		const zone = D.zones[zoneIndex];
		const b = o.b;
		const cls = D.classes[b.ci];
		if (trace && CW) log("thawStart", { coreWarmth: coreWarmthNow() });
		const spd = thawSpeed(b.warm);
		// R43: the block's mode; a crack in Overdrive bursts its last layer (the Forge note)
		const mode = modeOf(zone, cls);
		const thaw = Math.max(D.thaw.minSeconds, modeSeconds(o.work, spd, D.power[mode]));
		const overdrive = mode === "overdrive";
		const zs = zoneStats[zoneIndex];
		zs.modes[mode] = (zs.modes[mode] || 0) + 1;
		if (overdrive) zs.odSaved += Math.max(D.thaw.minSeconds, modeSeconds(o.work, spd, D.power.normal)) - thaw;
		if (zone.id === "forge") {
			zs.forgeThaws += 1;
			if (b.warm) zs.warm += 1;
		}
		// R42: attempts until the crack; each overheat costs part of the thaw, the cooldown and the walk
		const p = ohChance(zone, cls, mode);
		let overheats = 0;
		if (p > 0) while (overheats < 1000 && ohRng() < p) overheats += 1;
		const lost = overheats * overheatLoss(D, thaw);
		zs.attempts += 1 + overheats;
		zs.overheats += overheats;
		zs.ohLost += lost;
		if (p > 0) {
			const oc = (zs.ohClass[`${cls.id}/${mode}`] ||= { attempts: 0, overheats: 0, lost: 0 });
			oc.attempts += 1 + overheats;
			oc.overheats += overheats;
			oc.lost += lost;
		}
		const ring = ringAt(zone, b.rarity, o.cf);
		const cycle = D.thaw.overheadSeconds + thaw + lost + ring;
		if (o.comet) cometEnded(now() + cycle - ring);
		const zst = server.zones[zoneIndex];
		if (zst.firstAt === undefined) zst.firstAt = now();
		advance(cycle);
		zst.lastAt = Math.max(zst.lastAt ?? 0, now());
		zs.farm += cycle;
		if (useField && !o.comet) {
			// the cracked slot rerolls (R1, R20)
			const f = fields[zoneIndex];
			if (crowd) f.blocks[o.idx] = { ci: b.ci, pending: now() }; // taken until its crack time
			else {
				f.counts[b.ci] -= 1;
				f.blocks[o.idx] = rollPrize(zoneIndex, f.counts, false);
			}
		}

		const income = b.income;
		const rarity = b.rarity;
		count += 1;
		lastCatchAt = s.t; // rev 150: active play runs from here
		if (useSpark) {
			sparkStats.sum += b.factor;
			sparkStats.n += 1;
		}
		zs.catches += 1;
		zs.classes[cls.id] = (zs.classes[cls.id] || 0) + 1;
		heatStats.catches += 1;
		if (s.heater < zoneIndex) heatStats.skipped += 1; // zone k's blocks without heater k
		if (D.heaters[s.heater].heat < zone.heat * cls.heat) heatStats.early += 1; // opened by the Heat bonus
		if (rarity >= LEGENDARY) {
			zs.legendary += 1;
			zst.legendary += 1;
		}
		const reward = catchCoins(income);
		credit(reward, "Catch");
		catchRate = catchRate > 0 ? 0.8 * catchRate + 0.2 * (reward / cycle) : reward / cycle;
		rewardSum = rewardSum * Math.exp(-(s.t - rewardT) / REWARD_TAU) + reward;
		rewardT = s.t;
		ema.thaw = ema.thaw > 0 ? 0.8 * ema.thaw + 0.2 * thaw : thaw;
		ema.ring = ema.ring > 0 ? 0.8 * ema.ring + 0.2 * ring : ring;
		// rev 63 (§9, R40): the profile's first caught pet follows the player and is never on show (Best
		// pets and the fills skip followers), so the first income starts with the second pet
		if (o.comet) completedComets += 1;
		if (rarity >= LEGENDARY) mark("firstLegendary");
		// Snapshot the catch wallet before grant callbacks log their own credits.
		const catchIndex = trace?.length;
		log("catch", { income, reward, weather: weatherId(), cls: cls.id, zoneOf: zoneIndex, rarity, sp: b.sp, variant: b.variant.id, grade: b.grade, size: b.size, cycle, ring, slots: slots(), heat: o.work / Math.min(SPEED_CAP, spd), mode, overheats });
		catchNotes(b, zoneIndex, overdrive);
		const follows = grantPet(b, income, zoneIndex);
		if (trace) Object.assign(trace[catchIndex], { shown: ex.shown.length, follows });
		if (rarity >= 2) mark("firstRare");
		if (rarity >= 3) mark("firstEpic");
		if (ex.shown.length >= slots()) mark("slotsFull");

		if (magnetPaid) {
			// Magnet's +Coins pop: the player presses Show best from the Pets panel (assumption)
			magnetPaid = false;
			restack();
			log("best", { income: ips, magnet: true });
		}
		decide();
		const iterTime = s.t - iterStart;
		if (iterTime > 0) {
			ema.walkShare = (1 - EMA) * ema.walkShare + EMA * (walkIter / iterTime);
			ema.penShare = (1 - EMA) * ema.penShare + EMA * (penIter / iterTime);
		}
		if (trace && CM) log("travel", { elapsed: iterTime, walk: walkIter, penWalk: penIter });
		iterStart = undefined;
		walkIter = 0;
		penIter = 0;
		if (opts.stopAtZone !== undefined && s.zone + 1 >= opts.stopAtZone) done = true;
		if (s.zone === D.zones.length - 1 && s.heater === D.heaters.length - 1) {
			if (s.t <= horizon) horizonEstimate ??= s.coins + s.stored + (ips + catchRate) * (horizon - s.t);
			if (!opts.continueAfterHeater) done = true;
		}
	};

	return {
		endAt: join + horizon,
		get time() {
			return join + s.t;
		},
		get done() {
			return done;
		},
		step() {
			if (done) return false;
			if (!started) {
				started = true;
				checkOpens();
				advance(FTUE_WALK);
				s.pos = geo.mid(1);
				// Never process a new arrival's first choice ahead of an earlier peer.
				if (crowd && s.t < horizon) return true;
			}
			if (s.t >= horizon) {
				done = true;
				return false;
			}
			iterate();
			if (s.t >= horizon) done = true;
			return !done;
		},
		result() {
			const notesDone = {};
			for (const n of notes) notesDone[n.note.id] = n.doneAt;
			const out = { ev, samples, final: s, purchases, zoneStats, notesDone, rushAt, sparkStats, catches: count, join, peakStored, finalIncome: ips, finalCatchRate: catchRate, opens, heatStats, heat: { bonus: heatBonus(), value: heatNow() } };
			// spec rev 150: when each species was found, per zone; the active-play Coins and seconds
			out.found = { at: foundAt, total: foundSp.size };
			if (opts.continueAfterHeater) {
				out.horizonEstimate = horizonEstimate;
				out.atHorizon = atHorizon ?? snapshot();
			}
			out.activity = { ...actStats };
			if (meta) {
				out.meta = {
					...mstats,
					huddlesActive: [...mstats.huddlesActive],
					skillsUsed: [...mstats.skillsUsed],
					found: foundSp.size,
					followSlots,
					followers: fol.map((p) => p.sp),
				};
			}
			if (CM) {
				if (!crowd) clock.advance(join + Math.min(horizon, s.t));
				out.comets = { ...cometStats, landed: clock.landed };
			} // rev 110 (opts.comets)
			if (CI) out.coreIce = coreStats; // rev 156 (opts.coreIce)
			return out;
		},
	};
}

export function simulate(D, geo, seed, profile, horizon, opts = {}) {
	const p = createPlayer(D, geo, seed, profile, horizon, opts);
	while (p.step());
	return p.result();
}

// A server of `n` players (ECO-03-AC2): each joins at a random time in the server's first `joinWindow`
// seconds and plays `playFor` seconds of active time from then; they share each zone's 30 prizes
// (first come: a block another player took is skipped until it cracks) and its rest clocks. The player
// whose clock is earliest moves next (one block cycle, with its walks and trips, at a time).
export function simulateServer(D, geo, seed, n, profile, playFor, opts = {}, joinWindow = 7200) {
	const server = newServer(D, seed, opts.meta);
	const jr = mulberry32((seed * 7919 + 13) >>> 0);
	const players = [];
	for (let i = 0; i < n; i++) {
		const join = Math.floor(jr() * joinWindow);
		players.push(createPlayer(D, geo, seed * 131 + i, profile, playFor, { ...opts, server, join }));
	}
	for (;;) {
		let next;
		for (const p of players) if (!p.done && (!next || p.time < next.time)) next = p;
		if (!next) break;
		next.step();
	}
	if (server.comets) server.comets.advance(Math.max(...players.map((p) => Math.min(p.time, p.endAt))));
	const results = { players: players.map((p) => p.result()), zones: server.zones };
	if (server.comets) {
		const { landed, claimed, faded, live } = server.comets;
		results.comets = { landed, claimed, faded, active: live && !live.falling ? 1 : 0, falling: live?.falling ? 1 : 0 };
	}
	return results;
}

// CatchLogic.fillRate, expressed in seconds of continuous net contact.
export function contactSeconds(D, raw) {
	const knee = D.catch.softContactSeconds;
	return raw < knee ? knee / (2 - raw / knee) : raw;
}
