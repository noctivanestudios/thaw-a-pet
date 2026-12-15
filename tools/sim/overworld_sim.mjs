// Overworld discovery sim (spec rev 147, the Heartwood gate: a share of the Overworld species found; rev 154:
// 70 %, was 75 %. The gate's share is read from Logic/HeartwoodLogic's PERCENT; 75 % stays as a column).
// How long a free player takes to find a share of the Overworld species (the species of zones 1-8),
// and whether the rare tiers make the share a wall.
//
//   node tools/sim/overworld_sim.mjs                     -> report: the catalogue in Config/Pets (rev 148 since BST-00)
//   node tools/sim/overworld_sim.mjs --runs N            -> N seeds per case (default 100)
//   node tools/sim/overworld_sim.mjs --session MIN       -> session length in minutes (default 45)
//   node tools/sim/overworld_sim.mjs --slow F            -> every block cycle x F (sensitivity)
//   node tools/sim/overworld_sim.mjs --crowd K           -> K other players churning the fields (default 0, solo)
//   node tools/sim/overworld_sim.mjs --debug [--extra]   -> per-zone diagnostics for a few seeds (--extra: rev 148)
//
// A model, not player data. What it takes from the game and what it assumes:
// - Progression: each run's zone unlock and heater purchase times come from the economy model's
//   free profile (tools/sim/economy_model.mjs, the same options as economy_sim's f2p run), so the
//   Sanctum (the Radiant Scar) unlocks when the economy sim says it does (median about 8.2 h).
// - Fields (R1, R20, rev 20): every zone holds 30 visible prizes; a class is drawn by spawn weight
//   among the classes below their cap, then the tier (class pool, only tiers the zone has species
//   of, resting tiers at 0, the rev 38 fit), then a species equally among those the class may hold
//   and whose R25 conditions hold now (night: the last 10 of every 30 min; Aurora Night: a night
//   weather slot with chance AURORA_SLOT). A slot rerolls only when its block cracks (solo server:
//   only the player cracks). R35 rests per zone with the real ranges; a new server starts resting
//   and its first fill holds no Legendary-or-rarer block.
// - Sessions: every SESSION minutes of play is a new server (fresh fields, fresh rest clocks,
//   random day phase). Play time only; time between sessions is not counted.
// - R2 (visible prize): the player sees a block's "???" (undiscovered) chip. Both profiles take a
//   thawable "???" block in the zone they farm before anything else.
// - R18: a class is thawable when the heater heat >= zone base heat x class need (no Heat bonus:
//   conservative).
// - Cycle of one block = 5 s overhead (walk and aim, EconomyData thaw.overheadSeconds) + thaw
//   (class seconds x rarity factor / the R14 heat factor / KIT) + catch ring (CatchLogic ring at the
//   zone's gear x the catch factor for the player's gear). KIT and the gear lead grow with the
//   player's top zone (assumption, calibrated so a Small Common in the Sanctum takes about 15 s;
//   the economy model measures 12.6 s per catch there). The chase always succeeds.
// - No Embers (spec rev 151, owner 2026-12-08: the mechanic is removed). Zones are still walked
//   through from the pen at every session start and on one pen trip in the middle of every session
//   (walking time only).
// - Profiles: "progressor" farms its highest zone the whole time (the economy model's player, plus
//   "???" first). "collector" plays the same until the Sanctum is unlocked,
//   then farms the zone with the most expected new species per second (rest-aware), walking there.
// - Not modelled (each would only make the share come sooner): Core Ice pets, comets, trades,
//   other players churning the fields (unless --crowd), the Bestiary research hints, paid boosts.

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { loadData, readGeometry, simulate, metaOptions, mulberry32, pick, zoneRing, catchFactor, readOverheatRates, overheatModel } from "./economy_model.mjs";
import { readCatalog, RARITY_ORDER } from "./petmeta_catalog.mjs";
import { LEGENDARY, newRestClocks, restingTiers, restSpawned } from "./petmeta.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const args = process.argv.slice(2);
const argValue = (name, def) => {
	const i = args.indexOf(name);
	return i >= 0 ? Number(args[i + 1]) : def;
};
const RUNS = argValue("--runs", 100);
const SESSION = argValue("--session", 45) * 60;
const SLOW = argValue("--slow", 1);
// --crowd K: K other players spread evenly over the 8 zones, each cracking a random block of its zone
// every OTHER_CYCLE seconds (they reroll slots, take "???" blocks before the player and start rests).
const CROWD = argValue("--crowd", 0);
const OTHER_CYCLE = 20;
const HORIZON = 80 * 3600; // play time
const ECO_HORIZON = 20 * 3600; // the economy model's free-profile horizon (economy_sim F2P_HORIZON)
// The gate's share in whole percent (Logic/HeartwoodLogic.PERCENT, rev 154: 70), read from the Luau source;
// targets in whole numbers like HeartwoodLogic.target: ceil(pct x n / 100).
const hwSrc = readFileSync(join(root, "src/shared/Logic/HeartwoodLogic.luau"), "utf8");
const hwPct = hwSrc.match(/^HeartwoodLogic\.PERCENT = (\d+)$/m);
if (!hwPct) throw new Error("HeartwoodLogic.luau: PERCENT not found");
const GATE_PCT = Number(hwPct[1]);
const PCTS = [...new Set([60, 70, 75, 80, 90, GATE_PCT])].sort((a, b) => a - b);
const GATE = PCTS.indexOf(GATE_PCT);
const needOf = (pct, n) => Math.ceil((pct * n) / 100);
const AURORA_SLOT = 0.11; // Aurora Night weight 10 of the night slot's weights without the last weather
const FIELD = 30;
const CLASS_ORDER = ["small", "medium", "large", "titan", "core"];

const D = loadData(root);
const geo = readGeometry(root);
const cat = readCatalog(root);
const OHM = overheatModel(D, readOverheatRates(root), "novice");
const ZN = D.zones.length;

// Spawn conditions (Config/Pets Pets.CONDITIONS), read from the Luau source.
const petsSrc = readFileSync(join(root, "src/shared/Config/Pets.luau"), "utf8");
const condBlock = petsSrc.match(/Pets\.CONDITIONS = \{\n([\s\S]*?)\n\} ::/);
if (!condBlock) throw new Error("Pets.luau: CONDITIONS not found");
const CONDITIONS = new Map();
// rev 148 (BST-00): `area = "inner"` too
for (const m of condBlock[1].matchAll(/^\t(\w+) = \{ (time = "(\w+)"|weather = \{ "(\w+)" \}|area = "(\w+)") \},$/gm))
	CONDITIONS.set(m[1], m[3] ? { time: m[3] } : m[4] ? { weather: m[4] } : { area: m[5] });
if (CONDITIONS.size < 6) throw new Error(`Pets.luau CONDITIONS: read ${CONDITIONS.size}`);

// The rev 148 catalogue (spec/bestiary-148, docs/notes/BESTIARY-148.json): rev 145's Glimmeye (#121) and the
// 31 species #122-#152 with their zone, tier, size and condition. The four `area = "inner"` species spawn only
// in the Radiant Scar's inner part (the Heartwood, rev 147), so they are not Overworld species (owner
// 2026-12-08: the 75 % counts every Overworld species outside the inner area; rev 154: 70 %) and the sim
// leaves them out.
const SIZE_MIN = { tiny: "small", small: "small", medium: "medium", large: "large", huge: "titan" };
const TIER = { common: 0, uncommon: 1, rare: 2, epic: 3, legendary: 4, mythic: 5, celestial: 6, transcendent: 7, divine: 8 };
const R148 = [
	["glimmeye", "grotto", "epic", "small", { time: "night" }],
	["sproutling", "birch", "common", "tiny"],
	["honey_queen", "birch", "epic", "medium"], // owner 2026-12-08: Epic (the spec said Legendary)
	["jarling", "amber", "rare", "small"],
	["glowball_scarab", "amber", "rare", "tiny"],
	["tidepool_slime", "coral", "common", "small"],
	["glowlure_angler", "coral", "uncommon", "tiny"],
	["sap_slime", "pine", "common", "small"],
	["will_o_wisp", "pine", "rare", "tiny", { time: "night" }],
	["cobble_golem", "forge", "common", "small"],
	// ["mimic_crate", "forge", "epic", "small"]: shelved by spec rev 159 (Pets.SHELVED), not in the catalogue
	["ironclad_golem", "forge", "legendary", "medium"],
	["clockwork_centipede", "forge", "mythic", "large"],
	["glowcap_slime", "grotto", "common", "small"],
	["capling", "grotto", "uncommon", "tiny"],
	["snapbloom", "grotto", "epic", "medium"],
	["crowned_slime", "grotto", "mythic", "medium"],
	["frost_slime", "polar", "common", "small"],
	["drift_pika", "polar", "uncommon", "tiny"],
	["orrery_beetle", "polar", "rare", "tiny"],
	["mist_steed", "polar", "legendary", "large"],
	["gilded_slime", "sanctum", "common", "small"],
	["giltbun", "sanctum", "common", "small"],
	["shardling", "sanctum", "uncommon", "tiny"],
	["glintfox", "sanctum", "uncommon", "small"],
	["lantern_watchcat", "sanctum", "rare", "small"],
	["prismquill", "sanctum", "rare", "tiny"],
	["radiant_sentinel", "sanctum", "epic", "large", { area: "inner" }],
	["gildhorn_stag", "sanctum", "epic", "large", { area: "inner" }],
	["shieldhorn", "sanctum", "legendary", "large"],
	["lumenbark_bear", "sanctum", "mythic", "large", { area: "inner" }],
	["wandering_bellshrine", "sanctum", "divine", "medium", { area: "inner" }],
].map(([id, z, r, size, cond]) => ({ id, z, t: TIER[r], m: SIZE_MIN[size], cond }));
const INNER_ONLY = R148.filter((e) => e.cond && e.cond.area === "inner").length;
const EXTRA = R148.filter((e) => !(e.cond && e.cond.area === "inner"));

function catalogue(extra) {
	// BST-00 registered the rev 148 species in Config/Pets: the inner-only ones are not Overworld species,
	// and --extra adds only species the config does not list yet (none since BST-00)
	const list = cat.species
		.filter((s) => !CONDITIONS.get(s.id)?.area)
		.map((s) => ({ id: s.id, z: D.zones.findIndex((zn) => zn.id === s.biome), t: s.rarity, m: CLASS_ORDER.indexOf(s.minBlock), cond: CONDITIONS.get(s.id) }));
	if (extra) for (const e of EXTRA) if (!cat.byId.has(e.id)) list.push({ id: e.id, z: D.zones.findIndex((zn) => zn.id === e.z), t: e.t, m: CLASS_ORDER.indexOf(e.m), cond: e.cond });
	for (const s of list) if (s.z < 0 || s.m < 0 || s.t < 0) throw new Error(`bad species ${s.id}`);
	// per zone: mix (tiers present), allowed[class][tier] (species the class may hold)
	const zones = D.zones.map((zone, z) => {
		const mine = list.filter((s) => s.z === z);
		const has = RARITY_ORDER.map((_, t) => mine.some((s) => s.t === t));
		const allowed = D.classes.map((_, c) => RARITY_ORDER.map((_, t) => mine.filter((s) => s.t === t && s.m <= c)));
		return { zone, z, species: mine, has, allowed };
	});
	return { list, zones };
}

const capOf = (zone, cls) => {
	const o = zone.spawnCaps && zone.spawnCaps[cls.id];
	return o !== undefined ? o : cls.spawnCap;
};

// IceLogic.fitTier with R35: the rolled tier if a species the class may hold has it, else the nearest
// tier of the zone's mix that has one (the more common on a tie), never a resting tier.
function fitTier(Z, c, t, resting) {
	const ok = (x) => Z.has[x] && Z.allowed[c][x].length > 0 && !(resting && resting.has(x));
	if (ok(t)) return t;
	let best = -1;
	let bd = Infinity;
	for (let x = 0; x < RARITY_ORDER.length; x++) {
		const d = Math.abs(x - t);
		if (d < bd && ok(x)) [best, bd] = [x, d];
	}
	return best;
}

// One progression timeline from the economy model: play time -> top zone (0-based) and heater heat.
function timeline(seed) {
	const r = simulate(D, geo, 1000 + seed, { name: "Free to play", coinMult: 1, thawSpeed: 1, slots: 0 }, ECO_HORIZON, { meta: metaOptions(cat), achBoosts: true, overheat: OHM, tools: true });
	const zoneAt = [0];
	for (let k = 2; k <= ZN; k++) zoneAt.push(r.ev[`zone${k}`] ?? Infinity);
	const heatAt = [0];
	for (let k = 2; k <= D.heaters.length; k++) heatAt.push(r.ev[`heater${k}`] ?? Infinity);
	return {
		zoneAt,
		top: (t) => {
			let z = 0;
			while (z + 1 < ZN && zoneAt[z + 1] <= t) z++;
			return z;
		},
		heat: (t) => {
			let h = 0;
			while (h + 1 < D.heaters.length && heatAt[h + 1] <= t) h++;
			return D.heaters[h].heat;
		},
	};
}

const catchMid = D.rarities.map((r) => (r.catch[0] + r.catch[1]) / 2);
const rarityTime = (t) => D.thaw.rarity[t];

function runOne(C, seed, profile) {
	const rng = mulberry32((seed * 2654435761) >>> 0);
	const tl = timeline(seed);
	const need = PCTS.map((pct) => needOf(pct, C.list.length));
	const reached = PCTS.map(() => undefined);
	const byId = new Map(C.list.map((s) => [s.id, s]));
	const found = new Set();
	const foundIn = new Array(ZN).fill(0);
	let t = 0;
	let srvStart = 0;
	let phase = 0;
	let slots = [];
	let clocks = null;
	let fields = null;
	let cur = 0; // zone the player stands in
	const scarAt = tl.zoneAt[ZN - 1];
	let foundAtScar;
	let scarZones;

	const isNight = (tt) => (tt - srvStart + phase) % 1800 >= 1200;
	const isAurora = (tt) => {
		const k = Math.floor((tt - srvStart + phase) / 600);
		return isNight(tt) && slots[k] === true;
	};
	const condOk = (s, tt) => !s.cond || (s.cond.time ? (s.cond.time === "night") === isNight(tt) : isAurora(tt));

	const roll = (z, counts, first) => {
		const Z = C.zones[z];
		const ci = pick(
			D.classes.map((cls, i) => {
				const cap = capOf(Z.zone, cls);
				return cls.spawnWeight > 0 && (cap === undefined || counts[i] < cap) ? cls.spawnWeight : 0;
			}),
			rng,
		);
		counts[ci] += 1;
		const resting = first ? new Set([4, 5, 6, 7, 8]) : restingTiers(clocks[z], t);
		const w = D.classes[ci].weights.map((x, tt) => (Z.has[tt] && !resting.has(tt) ? x : 0));
		const tier = fitTier(Z, ci, pick(w, rng), resting);
		if (tier < 0) throw new Error(`no tier: ${Z.zone.id} ${ci}`);
		let l = Z.allowed[ci][tier].filter((s) => condOk(s, t));
		if (l.length === 0) l = Z.allowed[ci][tier].filter((s) => !s.cond);
		const sp = l[Math.floor(rng() * l.length)];
		if (tier >= LEGENDARY) restSpawned(D, clocks[z], tier, t, rng);
		return { ci, tier, sp };
	};
	const newServer = () => {
		srvStart = t;
		othersAt = t;
		phase = Math.floor(rng() * 1800);
		slots = [];
		for (let k = 0; k < 400; k++) slots.push(rng() < AURORA_SLOT);
		clocks = newRestClocks(D, D.zones, rng, t);
		fields = C.zones.map((Z, z) => {
			const counts = new Array(D.classes.length).fill(0);
			const blocks = [];
			for (let i = 0; i < FIELD; i++) blocks.push(roll(z, counts, true));
			return { blocks, counts };
		});
	};

	const top = () => tl.top(t);
	const heat = () => tl.heat(t);
	const thawable = (z, ci) => heat() >= D.zones[z].heat * D.classes[ci].need;
	const cycle = (z, ci, tier) => {
		const zone = D.zones[z];
		const cls = D.classes[ci];
		const k = top();
		const kit = 1 + 0.15 * k;
		const lead = 0.5 * k;
		const hf = Math.pow(Math.min(1, heat() / (zone.heat * cls.heat)), D.thaw.exponent);
		const thaw = (cls.seconds * rarityTime(tier)) / hf / kit;
		const gear = D.zones[k].gear + lead;
		const cf = catchFactor(D, zone, gear * D.boots.perGear, gear);
		return SLOW * (D.thaw.overheadSeconds + thaw + zoneRing(D, zone, catchMid[tier]) * cf);
	};
	const walkTo = (z) => {
		if (z === cur) return;
		t += (Math.abs(z - cur) * (geo.zoneLength + geo.border)) / (16 + 5 * top());
		cur = z;
	};

	const lowNeed = needOf(GATE_PCT, C.list.filter((s) => s.t < LEGENDARY).length);
	let lowFound = 0;
	let lowAt;
	let atGateLegendary;
	let atGateZones;
	const note = () => {
		for (let i = 0; i < PCTS.length; i++) {
			if (reached[i] === undefined && found.size >= need[i]) {
				reached[i] = t;
				if (i === GATE) {
					atGateZones = [...foundIn];
					atGateLegendary = [...found].filter((id) => byId.get(id).t >= LEGENDARY).length;
				}
			}
		}
		if (lowAt === undefined && lowFound >= lowNeed) lowAt = t;
	};
	const discover = (s) => {
		if (found.has(s.id)) return;
		found.add(s.id);
		foundIn[s.z] += 1;
		if (s.t < LEGENDARY) lowFound += 1;
		note();
	};
	const hides = (z) => C.zones[z].species.some((s) => !found.has(s.id));
	// Entering zone z: the walk only (rev 151: no Ember block waits there).
	const enter = (z) => walkTo(z);
	const pass = (upTo) => {
		cur = 0;
		for (let z = 0; z <= upTo; z++) enter(z);
	};

	// Crack block i of zone z's field.
	const zoneTime = new Array(ZN).fill(0);
	// other players (--crowd): cracks owed per zone since the last step
	const owed = new Array(ZN).fill(0);
	let othersAt = 0;
	const others = () => {
		if (!CROWD) return;
		const dt = t - othersAt;
		othersAt = t;
		for (let z = 0; z < ZN; z++) {
			owed[z] += ((CROWD / ZN) * dt) / OTHER_CYCLE;
			while (owed[z] >= 1) {
				owed[z] -= 1;
				const f = fields[z];
				const i = Math.floor(rng() * FIELD);
				f.counts[f.blocks[i].ci] -= 1;
				f.blocks[i] = roll(z, f.counts, false);
			}
		}
	};
	const crack = (z, i) => {
		const f = fields[z];
		const b = f.blocks[i];
		const c = cycle(z, b.ci, b.tier);
		t += c;
		if (t > scarAt) zoneTime[z] += c;
		discover(b.sp);
		f.counts[b.ci] -= 1;
		f.blocks[i] = roll(z, f.counts, false);
	};
	const farmZone = () => {
		let z = top();
		while (z > 0 && !thawable(z, 0)) z--;
		return z;
	};
	// The thawable "???" block with the shortest cycle, or -1.
	const newBlock = (z) => {
		let best = -1;
		let bc = Infinity;
		fields[z].blocks.forEach((b, i) => {
			if (found.has(b.sp.id) || !thawable(z, b.ci)) return;
			const c = cycle(z, b.ci, b.tier);
			if (c < bc) [best, bc] = [i, c];
		});
		return best;
	};
	// Churn: the progressor takes the most pet income per second (the economy model's choice), the
	// collector the shortest cycle.
	const churnBlock = (z, fast) => {
		let best = -1;
		let bs = -Infinity;
		fields[z].blocks.forEach((b, i) => {
			if (!thawable(z, b.ci)) return;
			const c = cycle(z, b.ci, b.tier);
			const sc = fast ? -c : D.rarities[b.tier].income / c;
			if (sc > bs) [best, bs] = [i, sc];
		});
		return best;
	};
	// Expected new species per second of fast churn in zone z (rest-aware, conditions ignored).
	const rate = (z) => {
		const Z = C.zones[z];
		if (!hides(z)) return 0;
		const resting = restingTiers(clocks[z], t);
		const f = fields[z];
		let p = 0;
		let cyc = 0;
		let wsum = 0;
		D.classes.forEach((cls, c) => {
			const cap = capOf(Z.zone, cls);
			const sw = cls.spawnWeight > 0 && (cap === undefined || f.counts[c] < cap) ? cls.spawnWeight : 0;
			if (!sw) return;
			wsum += sw;
			const w = cls.weights.map((x, tt) => (Z.has[tt] && !resting.has(tt) ? x : 0));
			const wt = w.reduce((a, b) => a + b, 0);
			w.forEach((x, tt) => {
				if (!x) return;
				const ft = fitTier(Z, c, tt, resting);
				const l = Z.allowed[c][ft];
				const fresh = l.filter((s) => !found.has(s.id)).length / l.length;
				p += sw * (x / wt) * fresh * (thawable(z, c) ? 1 : 0);
			});
		});
		// the fastest thawable block of the zone is what the collector churns
		for (let c = 0; c < D.classes.length; c++) if (thawable(z, c)) cyc = cyc || cycle(z, c, 0);
		return wsum && cyc ? p / wsum / cyc : 0;
	};

	newServer();
	pass(farmZone());
	let nextServer = SESSION;
	let tripAt = SESSION / 2;
	let scarDecided = false;
	let zoneChoiceAt = 0;
	while (t < HORIZON && reached[reached.length - 1] === undefined) {
		if (foundAtScar === undefined && t >= scarAt) {
			foundAtScar = found.size;
			scarZones = [...foundIn];
		}
		if (t >= nextServer) {
			newServer();
			nextServer = t + SESSION;
			tripAt = t + SESSION / 2;
			const collecting = profile === "collector" && top() === ZN - 1;
			if (collecting) {
				// on the walk in, the collector takes the "???" blocks of every zone it passes
				cur = 0;
				for (let z = 0; z < ZN; z++) {
					enter(z);
					for (let i = newBlock(z); i >= 0; i = newBlock(z)) crack(z, i);
				}
			} else pass(farmZone());
			zoneChoiceAt = 0;
		}
		others();
		if (t >= tripAt) {
			pass(cur);
			tripAt = Infinity;
		}
		let z = farmZone();
		if (profile === "collector" && top() === ZN - 1) {
			scarDecided = true;
			if (t >= zoneChoiceAt) {
				let bz = z;
				let br = -1;
				for (let k = 0; k < ZN; k++) {
					const r = rate(k);
					if (r > br) [bz, br] = [k, r];
				}
				z = bz;
				zoneChoiceAt = t + 600;
				if (z !== cur) enter(z);
			} else z = cur;
		} else if (z !== cur) enter(z);
		let i = newBlock(z);
		if (i < 0) i = churnBlock(z, profile === "collector" && scarDecided);
		if (i < 0) {
			t += 5;
			continue;
		}
		crack(z, i);
		if (profile === "collector" && scarDecided && !hides(z)) zoneChoiceAt = 0;
	}
	if (foundAtScar === undefined && t >= scarAt) foundAtScar = found.size;
	return { reached, scarAt, foundAtScar, legendaryPlus: atGateLegendary, atGate: reached[GATE], lowAt, final: found.size, scarZones, atGateZones, zoneTime };
}

const pctl = (v, p) => {
	const s = v.map((x) => (x === undefined ? Infinity : x)).sort((a, b) => a - b);
	return s[Math.min(s.length - 1, Math.floor(p * (s.length - 1)))];
};
const med = (v) => {
	const d = v.filter((x) => x !== undefined);
	return d.length ? pctl(d, 0.5) : "-";
};
const fmt = (s) => (s === undefined || s === Infinity ? "never" : `${(s / 3600).toFixed(1)} h`);

if (args.includes("--debug")) {
	const C = catalogue(args.includes("--extra"));
	for (let i = 0; i < 5; i++) {
		const r = runOne(C, i, "collector");
		console.log(`run ${i}: scar ${fmt(r.scarAt)} found ${r.foundAtScar} by zone ${r.scarZones}; ${GATE_PCT} % ${fmt(r.atGate)} by zone ${r.atGateZones}; Leg+ ${r.legendaryPlus}; after-Scar hours per zone ${r.zoneTime.map((x) => (x / 3600).toFixed(1))}`);
	}
	console.log("zone sizes", catalogue(args.includes("--extra")).zones.map((Z) => Z.species.length + ":" + Z.species.filter((s) => s.t < LEGENDARY).length));
	process.exit(0);
}
const out = [];
const log = (l = "") => out.push(l);
log(`# Overworld discovery sim (spec rev 147; the Heartwood gate at ${GATE_PCT} %, rev 154), ${RUNS} runs per case, sessions of ${SESSION / 60} min${SLOW !== 1 ? `, cycles x${SLOW}` : ""}${CROWD ? `, ${CROWD} other players churning` : ", solo server"}`);
log("");
log("Play hours from the first join. \"after Scar\" = hours after the Radiant Scar (zone 8) unlock.");
log("");
for (const extra of [false, true]) {
	const C = catalogue(extra);
	const n = C.list.length;
	const low = C.list.filter((s) => s.t < LEGENDARY).length;
	log(`## ${extra ? `Rev 148 catalogue (${120 + R148.length} species, ${INNER_ONLY} inner-only left out)` : "Today's catalogue"}: ${n} Overworld species (${low} Common-Epic, ${n - low} Legendary-or-rarer); gate ${GATE_PCT} % = ${needOf(GATE_PCT, n)} (75 % = ${needOf(75, n)})`);
	log("");
	const G = `${GATE_PCT} %`;
	const heads = PCTS.map((pct) => (pct === GATE_PCT ? `${G} median (gate) | ${G} P25-P75 | ${G} P90 | ${G} after Scar (median)` : `${pct} %`));
	log(`| Profile | Found at Scar unlock (median) | ${heads.join(" | ")} | Legendary+ among found at ${G} (median) | Found at 80 h or at 90 % (median) | Alt. rule: ${G} of Common-Epic (median) |`);
	log(`|${"---|".repeat(2 + PCTS.length + 3 + 3)}`);
	for (const profile of ["progressor", "collector"]) {
		const res = [];
		for (let i = 0; i < RUNS; i++) res.push(runOne(C, i, profile));
		const col = (k) => res.map((r) => r.reached[k]);
		const after = res.map((r) => (r.atGate === undefined ? undefined : Math.max(0, r.atGate - r.scarAt)));
		const cells = PCTS.map((pct, k) =>
			k === GATE
				? `**${fmt(pctl(col(k), 0.5))}** | ${fmt(pctl(col(k), 0.25))}-${fmt(pctl(col(k), 0.75))} | ${fmt(pctl(col(k), 0.9))} | ${fmt(pctl(after, 0.5))}`
				: fmt(pctl(col(k), 0.5)),
		);
		log(
			`| ${profile} | ${pctl(res.map((r) => r.foundAtScar ?? 0), 0.5)} | ${cells.join(" | ")} | ${med(res.map((r) => r.legendaryPlus))} | ${med(res.map((r) => r.final))} | ${fmt(pctl(res.map((r) => r.lowAt), 0.5))} |`,
		);
	}
	log("");
}
console.log(out.join("\n"));
