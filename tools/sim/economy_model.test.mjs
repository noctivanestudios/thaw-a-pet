// Unit tests for the ECO-02 play model (tools/sim/economy_model.mjs). Run: node --test tools/sim/
import { test } from "node:test";
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import {
	ACH_BOOSTS,
	contactSeconds,
	FTUE_WALK,
	PEN,
	collectorAccrue,
	collectibleCoins,
	magnetDeadline,
	exhibitBest,
	exhibitCatch,
	exhibitIncome,
	evolveCopies,
	loadData,
	rarityCrossovers,
	newExhibit,
	newServer,
	createPlayer,
	nice,
	noteStep,
	notesReward,
	NOTES,
	OVERHEAT_SHARE,
	RATES_COMMAND,
	SINK_OF,
	curveAt,
	hasMeter,
	modeFor,
	modeOpen,
	modeSeconds,
	overheatChance,
	overheatExpect,
	overheatLoss,
	overheatModel,
	readOverheatRates,
	toolLevel,
	toolStats,
	readGeometry,
	readAlbumRules,
	petIncome,
	simulate,
	sparkGrade,
	sparkMean,
	sparkProblems,
	zoneCheck,
	zoneRing,
	catchFactor,
	metaOptions,
	mulberry32,
	simulateServer,
	newWeatherCycle,
	weatherAt,
	weatherEffects,
	weatherSlotNight,
	bootsGear,
	levelPrice,
	walkSpeed,
} from "./economy_model.mjs";
import { CORE_ICE, CORE_WARMTH } from "./core_event_options.mjs";
import { readCatalog, RARITY_ORDER } from "./petmeta_catalog.mjs";
import {
	LEGENDARY,
	bonusState,
	fitTier,
	followSlot,
	huddleUnits,
	huddleValue,
	newRestClocks,
	restSpawned,
	restingTiers,
	skillEffect,
	skillStrength,
	speciesTable,
	steadyFactor,
	talentValue,
} from "./petmeta.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const D = loadData(root);
test("stacked contact time matches the server soft limit", () => {
	for (const seconds of [3, 3.081, 8.792]) assert.equal(contactSeconds(D, seconds), seconds);
	assert.ok(Math.abs(contactSeconds(D, 3 / 2.4) - 9 / 4.75) < 1e-10);
	assert.ok(Math.abs(contactSeconds(D, 2) - 2.25) < 1e-10);
	assert.ok(contactSeconds(D, 0.184) > 1.5 && contactSeconds(D, 0.184) < contactSeconds(D, 0.185));
});
const geo = readGeometry(root);

test("R136 detects an income inversion even when all zone pacing windows pass", () => {
	assert.deepEqual(rarityCrossovers(D), []);
	const trial = loadData(root);
	for (const [i, rate] of [825, 5500, 60000, 900000].entries()) trial.zones[i + 3].income = rate;
	const errors = rarityCrossovers(trial);
	assert.equal(errors.length, 2);
	assert.match(errors[0], /forge .*grotto/);
	assert.match(errors[1], /grotto .*polar/);
});

test("R136 requires a strict lead and uses the actual Spark extremes", () => {
	const trial = loadData(root);
	trial.spark.factors = [1, 1.5, 1.25];
	assert.ok(rarityCrossovers(trial).some((s) => s.includes("birch") && s.includes("amber")));
});

test("evolution policy carries the best Spark and largest size through a chain, preserving active slots", () => {
	const copy = (place, stars, grade, size, variant = "normal") => ({
		place, stars, grade, size, variant, factor: D.spark.factors[grade],
		income: D.spark.factors[grade] * D.evolution.incomePerStar ** (stars - 1),
	});
	const shown = copy("show", 1, 3, 1);
	const other = copy("show", 1, 1, 1.2);
	const follower = copy("follow", 2, 8, 1.4);
	const different = copy("stored", 1, 3, 1.2, "golden");
	const one = copy("stored", 1, 8, 1);
	const incoming = copy("stored", 1, 0, 1.3);
	const reserve = [copy("stored", 2, 3, 1), copy("stored", 2, 4, 1.1), different, one];
	const ex = { shown: [shown, other], reserve };
	const list = [...ex.shown, ...reserve, follower].sort((a, b) => b.income - a.income);
	const stats = {};
	evolveCopies(D, ex, list, one, stats);
	assert.deepEqual(stats, {});
	ex.reserve.push(incoming);
	list.push(incoming);
	evolveCopies(D, ex, list, incoming, stats);
	assert.deepEqual(stats, { 2: 1, 3: 1 });
	assert.equal(shown.grade, 8);
	assert.equal(shown.size, 1.3);
	assert.equal(shown.stars, 3);
	assert.equal(shown.income, D.spark.factors[8] * D.evolution.incomePerStar ** 2);
	assert.deepEqual(ex.shown, [shown, other]);
	assert.deepEqual(ex.reserve, [different]);
	assert.deepEqual(new Set(list), new Set([shown, other, follower, different]));
});

test("evolution policy keeps the best stored copy in rank order, never merges past max", () => {
	const copy = (stars) => ({ place: "stored", variant: "normal", stars, size: 1, factor: 1, grade: 3, income: D.evolution.incomePerStar ** (stars - 1) });
	const max = D.evolution.maxStar;
	const list = [copy(max), copy(max), copy(max - 1), copy(max - 1), copy(max - 1)];
	const ex = { shown: [], reserve: [...list] };
	const stats = {};
	evolveCopies(D, ex, list, list.at(-1), stats);
	assert.deepEqual(stats, { [max]: 1 });
	assert.deepEqual(list.map((p) => p.stars), [max, max, max]);
	assert.deepEqual(ex.reserve, list);
});
const F2P = { coinMult: 1, thawSpeed: 1, slots: 0 };
const pet = (income) => ({ income, factor: 1 });

test("AC1 exhibit: a catch only takes a free slot; Best pets restacks", () => {
	const ex = newExhibit();
	for (const v of [5, 3, 4, 1]) exhibitCatch(ex, pet(v), 4, 14);
	assert.deepEqual(ex.shown.map((p) => p.income), [5, 3, 4, 1]); // filled in catch order
	exhibitCatch(ex, pet(100), 4, 14); // slots full: the strong catch waits off show
	assert.equal(exhibitIncome(ex), 13);
	assert.deepEqual(ex.reserve.map((p) => p.income), [100]);
	exhibitBest(ex, 4, 14); // only Best pets (a pen visit) puts it on show
	assert.deepEqual(ex.shown.map((p) => p.income), [100, 5, 4, 3]);
	assert.deepEqual(ex.reserve.map((p) => p.income), [1]);
	// a new slot fills with the strongest pet off show (Exhibit.autoFill)
	exhibitCatch(ex, pet(2), 5, 14);
	assert.deepEqual(ex.shown.map((p) => p.income), [100, 5, 4, 3, 2]);
	// off show, only the strongest `keep` survive (the rest are released for free)
	for (const v of [9, 8, 7]) exhibitCatch(ex, pet(v), 5, 2);
	assert.deepEqual(ex.reserve.map((p) => p.income), [9, 8]);
});

test("AC1 collector: accrues, caps at 60 min of income, keeps a store above the cap", () => {
	assert.equal(geo.capSeconds, 3600);
	assert.equal(collectorAccrue(0, 2, 60, 3600), 120);
	assert.equal(collectorAccrue(7000, 2, 600, 3600), 7200); // capped at 2 x 3600
	assert.equal(collectorAccrue(9000, 2, 600, 3600), 9000); // income dropped: kept, not cut, no growth
	assert.equal(collectorAccrue(5, 0, 600, 3600), 5);
	assert.equal(collectorAccrue(5, 1e15, 60, 3600), Number.MAX_SAFE_INTEGER);
});

test("AC1 zone gate: chain order and Coins only, no heater requirement (ZoneLogic.check)", () => {
	assert.deepEqual(zoneCheck(D, 0, 1, D.zones[1].unlock), { ok: true });
	assert.equal(zoneCheck(D, 0, 1, D.zones[1].unlock - 1).reason, "not enough coins");
	assert.equal(zoneCheck(D, 0, 2, 1e18).reason, "order");
	assert.equal(zoneCheck(D, 1, 1, 1e18).reason, "order"); // already unlocked
});

test("AC1 route: pen 1 pad to the lobby gate, then the chain's centre line (ECO-01-AC3)", () => {
	assert.deepEqual(geo.collector, { x: -147, z: -91 });
	assert.ok(Math.abs(geo.toGate - Math.hypot(147, 79)) < 1e-9);
	assert.equal(geo.entry(1), 24);
	assert.equal(geo.entry(2), 24 + 464);
	assert.equal(geo.mid(1), 24 + 220);
	assert.ok(geo.barrier(2) < geo.entry(2) && geo.barrier(2) > geo.mid(1));
	assert.equal(geo.dist(PEN, geo.mid(1)), geo.toGate + geo.mid(1));
	assert.equal(geo.dist(geo.mid(3), geo.mid(1)), 2 * 464);
});

test("rev 63 first pet: the first catch follows (never on show), the second takes slot 1", () => {
	const trace = [];
	simulate(D, geo, 77, F2P, 600, { trace });
	const catches = trace.filter((e) => e.kind === "catch");
	assert.ok(catches.length >= 3);
	assert.equal(catches[0].follows, true);
	assert.equal(catches[0].shown, 0);
	assert.equal(catches[1].follows, false);
	assert.equal(catches[1].shown, 1);
	assert.ok(catches.slice(1).every((e) => e.follows === false));
	// the rev 51 model (firstFollows false) puts the first pet on show
	const before = [];
	simulate(D, geo, 77, F2P, 600, { trace: before, firstFollows: false });
	const first = before.find((e) => e.kind === "catch");
	assert.equal(first.follows, false);
	assert.equal(first.shown, 1);
});

test("AC1 live model: income reaches the wallet only through pen collections; Best pets only there", () => {
	const trace = [];
	simulate(D, geo, 1234, F2P, 3600, { trace });
	let wallet = 0;
	let lastZone = 0;
	let atPen = false;
	for (const e of trace) {
		if (e.kind === "catch") {
			wallet += e.reward;
			assert.ok(e.shown <= e.slots);
		} else if (e.kind === "note" || e.kind === "collect") {
			wallet += e.amount;
		} else if (e.kind === "buy") {
			wallet -= e.price;
			const m = e.what.match(/^zone(\d+)$/);
			if (m) {
				// chain order, at its barrier's prompt
				assert.equal(Number(m[1]), lastZone + 2);
				assert.equal(e.pos, geo.barrier(Number(m[1])));
				lastZone += 1;
			}
		}
		if (e.kind === "collect") {
			assert.equal(e.pos, PEN);
			assert.ok(Number.isSafeInteger(e.amount) && e.amount >= 0);
			atPen = true;
		} else if (e.kind === "best") {
			assert.ok(atPen, "Best pets only on a pen visit");
			assert.ok(e.stored >= 0 && e.stored < 1, "only fractional income stays in the collector");
			atPen = false;
		}
		assert.ok(Math.abs(wallet - e.coins) <= 1e-6 * Math.max(1, e.coins), `wallet ${wallet} vs ${e.coins} at ${e.t}`);
	}
	assert.ok(trace.some((e) => e.kind === "collect" && e.stored > 0));
	assert.ok(lastZone >= 2);
});

test("a final collection below the exact wallet limit cannot round a fraction into another coin", () => {
	const cap = Number.MAX_SAFE_INTEGER;
	assert.equal(collectibleCoins(0.75, cap - 1, cap), 0);
	assert.equal(collectibleCoins(1.75, cap - 1, cap), 1);
	assert.equal(collectibleCoins(350, cap - 100, cap), 100);
	assert.equal(collectibleCoins(100, cap, cap), 0);
});

test("G4 | Core, full boosts and immediate merges leave room to collect at 14 hours", () => {
	const horizon = 14 * 3600;
	const profile = { coinMult: 12, thawSpeed: 2 / 0.6, slots: 4 };
	// With the old Scar base, this route bought the last heater then filled the wallet.
	const options = {
		meta: metaOptions(cat), overheat: overheatModel(D, readOverheatRates(root), "novice"),
		album: readAlbumRules(root), coreIce: CORE_ICE, coreWarmth: CORE_WARMTH,
		tools: true, evolve: true, mergeSeconds: 3, incomeAtCap: true, achBoosts: false,
		peakUntil: horizon, continueAfterHeater: true,
	};
	const run = simulate(D, geo, 2141, profile, horizon, options);
	assert.equal(geo.incomeCap, 24);
	const event = simulate(D, geo, 2141, { ...profile, coinMult: profile.coinMult * 2 }, horizon, options);
	assert.deepEqual(event.atHorizon, run.atHorizon);
	assert.deepEqual(event.ev, run.ev);
	assert.throws(() => simulate(D, geo, 2141, profile, horizon, { ...options, achBoosts: true }), /already containing Rush/);
	const { coins, stored, merges, joined } = run.atHorizon;
	assert.ok(run.ev.zone8 < horizon && joined > 0 && merges[5] > 0);
	assert.ok(Math.max(run.final.peak, run.peakStored) < geo.maxCoins);
	assert.ok(coins + Math.floor(stored) < geo.maxCoins);
	assert.ok((run.horizonEstimate ?? coins + stored) < geo.maxCoins);
});

test("a full wallet cannot send the player on repeated collection trips", () => {
	const trace = [];
	simulate(D, { ...geo, maxCoins: 100 }, 77, F2P, 3600, { trace });
	assert.ok(trace.some((e) => e.coins === 100 && e.stored > 100));
	assert.ok(trace.every((e) => Number.isSafeInteger(e.coins) && e.coins <= 100));
	assert.ok(trace.every((e) => e.kind !== "trip" || e.coins < 100));
});

test("rev 51 income: zone base x rarity x Spark factor; size (rev 51) and variant (rev 122) are visual only", () => {
	const trace = [];
	simulate(D, geo, 4321, F2P, 1800, { trace });
	const catches = trace.filter((e) => e.kind === "catch");
	assert.ok(catches.length > 20);
	let sized = 0;
	let varied = 0;
	for (const e of catches) {
		const zone = D.zones[e.zoneOf];
		const factor = e.grade === undefined ? 1 : D.spark.factors[e.grade];
		const want = zone.income * D.rarities[e.rarity].income * factor;
		assert.ok(Math.abs(e.income - want) <= 1e-9 * want, `catch income ${e.income} vs ${want}`);
		// R6: 15 s of that income; R22 (WTH-02): x the catch's weather factor (Blizzard 1.4, inside x6)
		assert.equal(e.reward, Math.floor(e.income * D.thawRewardSeconds * Math.min(geo.weather.coinCap, weatherEffects(geo.weather, e.weather).catchCoins)));
		if (Math.abs(e.size - 1) > 0.01) sized += 1;
		if (e.variant !== "normal") varied += 1;
	}
	assert.ok(sized > 0, "the size is still rolled (the random stream matches the game's roll order)");
	assert.ok(varied > 0, "rev 122: Frost, Golden and Crystal catches earn as Normal ones (the check above)");
	// the rev 44 rule (report column (a)) multiplied by the size
	const old = [];
	simulate(D, geo, 4321, F2P, 300, { trace: old, sizeIncome: true, zoneCatch: false });
	const first = old.find((e) => e.kind === "catch");
	const factor = first.grade === undefined ? 1 : D.spark.factors[first.grade];
	const want = D.zones[first.zoneOf].income * D.rarities[first.rarity].income * first.size * factor;
	assert.ok(Math.abs(first.income - want) <= 1e-9 * want);
});

test("R19 ring time agrees with the two Net 20 server rates in Obsidian Forge", () => {
	// Measured with no perks, common runner and jumper. See docs/qa/dec12-184/thaw/forge-net20.md.
	const forge = D.zones.find((z) => z.id === "forge");
	const legacy = { ...D, catch: { ...D.catch, fullLead: Infinity } };
	for (const [speed, oldRate, rate] of [[20, 0.31572722426359545, 0.2892305242270355], [32, 0.6255207259840732, 0.3261756524000345]]) {
		const oldSeconds = zoneRing(D, forge, 3) * catchFactor(legacy, forge, speed, 20);
		assert.ok(Math.abs(1 / oldSeconds - oldRate) < 1e-10);
		const seconds = zoneRing(D, forge, 3) * catchFactor(D, forge, speed, 20);
		assert.ok(Math.abs(1 / seconds - rate) < 1e-10);
	}
	for (const z of D.zones) {
		const matched = z.gear * D.boots.perGear;
		assert.ok(Math.abs(catchFactor(D, z, matched, z.gear) - 1) < 1e-10);
	}
	assert.ok(catchFactor(D, forge, 48, 30) < catchFactor(D, forge, 48, 29));
});

test("R199 retains the cross-zone Epic guarantee and limits top-tier income jumps", () => {
	const income = (id) => D.rarities.find((r) => r.id === id).income;
	for (const [i, zone] of D.zones.entries()) {
		if (i === 0) continue;
		const weakestEpic = D.zones[i - 1].income * income("epic") * Math.min(...D.spark.factors);
		const bestRare = zone.income * income("rare") * Math.max(...D.spark.factors);
		assert.ok(weakestEpic > bestRare, zone.id);
	}
	for (let i = 4; i < D.rarities.length; i++) {
		const ratio = D.rarities[i].income / D.rarities[i - 1].income;
		assert.ok(ratio > 1 && ratio <= 3, D.rarities[i].id);
	}
});

test("catch sensitivity changes only the opted-in run", () => {
	const first = (opts) => {
		const trace = [];
		simulate(D, geo, 99, F2P, 300, { trace, ...opts });
		return trace.find((event) => event.kind === "catch");
	};
	const normal = first({});
	const trial = first({ catchFactor: () => 2 });
	assert.equal(normal.rarity, trial.rarity);
	assert.equal(normal.cls, trial.cls);
	assert.ok(trial.cycle > normal.cycle);
	assert.deepEqual(first({}), normal);
});

test("continuous contact ignores Wide Net and Steady even on an active follower", () => {
	const all = cat.species.map((sp) => sp.id);
	for (const id of ["wideNet", "steady"]) {
		// Force the same opportunity on every capture regardless of which species spawns.
		const view = {
			...cat, skillOf: new Map(all.map((sp) => [sp, id])),
			skills: cat.skills.map((skill) => ({ ...skill, species: skill.id === id ? all : [] })),
		};
		const meta = metaOptions(view, { talents: false, huddles: false });
		const run = (perfectContact) => {
			const trace = [];
			const out = simulate(D, geo, 99, F2P, 1800, { meta, trace, perfectContact, catchFactor: () => 0.1 });
			return { skills: out.meta.skillsUsed, catches: trace.filter((e) => e.kind === "catch") };
		};
		const normal = run(false);
		assert.ok(normal.skills.includes(id), id);
		const trial = run(true);
		// R40 keeps the first pet following even without an incentive to equip this skill.
		assert.ok(trial.skills.includes(id));
		const contact = (e) => {
			const [lo, hi] = D.rarities[e.rarity].catch;
			return contactSeconds(D, zoneRing(D, D.zones[e.zoneOf], (lo + hi) / 2) * 0.1);
		};
		assert.ok(normal.catches.some((e) => e.ring < contact(e) - 1e-6));
		assert.ok(trial.catches.length > 20);
		for (const e of trial.catches) assert.equal(e.ring, contact(e));
		assert.deepEqual(run(undefined), normal);
	}
});

test("rev 51 catch time: doubled midpoints x 1.10^(zone - 1) + the run-up allowance (CatchLogic.ringSeconds)", () => {
	// owner: "double all of them, and add a per-zone multiplier"
	assert.deepEqual(D.rarities[0].catch, [2, 4]);
	assert.deepEqual(D.rarities[8].catch, [24, 40]);
	assert.equal(D.catch.zoneTimeStep, 0.1);
	assert.equal(zoneRing(D, D.zones[0], 3), 3);
	for (let k = 1; k < D.zones.length; k++) {
		const adjustment = [0, 0.25, 0, 0, 0, -0.35, -0.75, 0];
		const want = 3 * Math.pow(1.1, k) + D.catch.zoneRunUp * k + adjustment[k];
		assert.ok(Math.abs(zoneRing(D, D.zones[k], 3) - want) < 1e-12);
		assert.ok(want - zoneRing(D, D.zones[k - 1], 3) >= D.catch.zoneRunUp);
	}
	// a Birch catch cycle is the same with and without the zone terms; a later zone's is longer
	const catches = (opts, zoneOf) => {
		const trace = [];
		simulate(D, geo, 99, F2P, 2400, { trace, ...opts });
		return trace.filter((e) => e.kind === "catch" && e.zoneOf === zoneOf);
	};
	const birchOn = catches({}, 0).map((e) => e.cycle);
	const birchOff = catches({ zoneCatch: false }, 0).map((e) => e.cycle);
	assert.ok(birchOn.length > 5);
	assert.deepEqual(birchOn.slice(0, 5), birchOff.slice(0, 5));
	// the first Amber catch: the same prize, its catch part 1.1 x as long
	const on = catches({}, 1)[0];
	const off = catches({ zoneCatch: false }, 1)[0];
	assert.equal(on.rarity, off.rarity);
	assert.equal(on.cls, off.cls);
	assert.ok(on.cycle > off.cycle);
});

test("spec rev 168: the daily reward is gone from the data and the model", () => {
	assert.equal(D.daily, undefined);
	assert.equal(ACH_BOOSTS["gen.daily"], undefined);
	const trace = [];
	simulate(D, geo, 1234, F2P, 3600, { trace });
	assert.equal(trace.filter((e) => e.kind === "daily").length, 0);
	// the rounding the Field Notes, VIP daily and Coin Packs share is kept (Logic/DailyLogic.nice)
	assert.equal(nice(41234), 41000);
	assert.equal(nice(1250), 1300);
});

test("AC4/AC6 Spark: the integer roll maps to the R26 grades; mean 1.021 (rev 170); table bounds", () => {
	const w = D.spark.weights;
	const bounds = [150, 600, 1600, 5300, 7600, 9000, 9800, 9999];
	bounds.forEach((b, i) => {
		assert.equal(sparkGrade(b, w), i);
		assert.equal(sparkGrade(b + 1, w), i + 1);
	});
	assert.equal(sparkGrade(1, w), 0);
	assert.equal(sparkGrade(10000, w), 8);
	assert.ok(Math.abs(sparkMean(D.spark) - 1.021) < 0.002);
	assert.deepEqual(sparkProblems(D.spark), []);
	assert.ok(sparkProblems({ ...D.spark, weights: [...w.slice(0, 8), 2] }).length > 0);
	assert.ok(sparkProblems({ ...D.spark, factors: [0.8, 0.9, 0.96, 1, 1.03, 1.07, 1.13, 1.2, 1.25] }).length > 0); // 1.5625
	assert.ok(sparkProblems({ ...D.spark, factors: [0.85, 0.9, 0.9, 1, 1.03, 1.07, 1.13, 1.2, 1.25] }).length > 0);
});

// ---------------------------------------------------------------------------------------------------
// OVH-03 (rev 106 R42-R45, rev 109): power modes, overheats at measured rates, tool rows

const near = (a, b, eps = 1e-9) => Math.abs(a - b) < eps;

test("OVH-03 R43 mode thaw time: work x burst / min(x40, speed x melt); Normal unchanged", () => {
	assert.equal(D.overdrive, undefined, "rev 106: EconomyData.overdrive is gone");
	const W = D.power;
	assert.equal(modeSeconds(10, 1, W.normal), 10);
	// Overdrive: x1.5 melt, complete coverage at every power
	assert.ok(near(modeSeconds(10, 1, W.overdrive), (10 * W.overdrive.burst) / W.overdrive.melt));
	assert.ok(near(modeSeconds(10, 1, W.overdrive), 10 / 1.5));
	assert.ok(near(modeSeconds(10, 1, W.low), 10 / 0.7));
	// the melt is inside the x40 cap: 30 x 1.5 = 45 -> 40
	assert.ok(near(modeSeconds(400, 30, W.overdrive), 400 / 40));
	assert.ok(near(modeSeconds(400, 50, W.normal), 400 / 40));
});

test("OVH-03 R43 modes open with their zone; the modelled policy: Overdrive on Small and Medium from the Forge", () => {
	const forge = D.zones.findIndex((z) => z.id === "forge");
	assert.equal(forge, 4, "rev 109: Overdrive opens with zone 5");
	assert.equal(modeOpen(D, "normal", 0), true);
	assert.equal(modeOpen(D, "low", 0), false);
	assert.equal(modeOpen(D, "low", 1), true, "Low opens with Amber");
	assert.equal(modeOpen(D, "overdrive", forge - 1), false);
	assert.equal(modeOpen(D, "overdrive", forge), true);
	for (const c of ["small", "medium", "large", "titan", "core"]) {
		assert.equal(modeFor(D, "gated", forge - 1, c), "normal");
		assert.equal(modeFor(D, "gated", forge, c), c === "small" || c === "medium" ? "overdrive" : "normal");
		assert.equal(modeFor(D, "everywhere", forge - 1, c), "normal");
		assert.equal(modeFor(D, "everywhere", 7, c), "overdrive");
		assert.equal(modeFor(D, "normal", 7, c), "normal");
	}
});

// A synthetic rates file: one hand, Small blocks in Normal overheat at the listed chances per zone
const RATE = { amber: 0.25, coral: 0, pine: 0, forge: 0, grotto: 0.25, polar: 0.5, sanctum: 0.75 };
const synthRates = (over = RATE) => {
	const cells = [];
	for (const z of D.zones.slice(1)) {
		for (const c of D.classes) {
			for (const mode of ["low", "normal", "overdrive"]) {
				const p = c.id === "small" && mode === "normal" ? over[z.id] : 0;
				cells.push({ zone: z.id, cls: c.id, mode, player: "test", n: 4, over: Math.round(p * 4), done: 4 - Math.round(p * 4) });
				cells.push({ zone: z.id, cls: c.id, mode, player: "other", n: 4, over: 0, done: 4 });
			}
		}
	}
	return { meta: { blocksPerCell: 4 }, cells };
};

test("Overdrive uses whole local trace heat, including attempts above the neutral capacity", () => {
	const rates = synthRates();
	const c = rates.cells.find(x => x.zone === "forge" && x.player === "test" && x.cls === "small" && x.mode === "overdrive");
	c.demand = [1, 1.25, 1.5, 2].map(k => k * D.overheat.capacity.forge);
	c.over = 4;
	c.done = 0;
	const model = overheatModel(D, rates, "test");
	const risk = stats => overheatChance(D, model, "forge", "small", "overdrive", 1, stats);
	assert.equal(risk({}), 1);
	assert.equal(risk({ cooling: 0.2 }), 0.75);
	assert.equal(risk({ mastery: 0.5 }), 0.5);
	assert.equal(risk({ emergency: 0.6 }), 0.25);
	assert.equal(risk({ limit: 0.5, cooling: 0.3 }), 0);
	c.demand.pop();
	assert.throws(() => overheatModel(D, rates, "test"), /invalid overheat demand/);
});

test("stale Overdrive data fails with the regeneration command for both measured hands", () => {
	for (const player of ["novice", "steady"]) {
		const cells = [{ player, zone: "polar", cls: "small", mode: "overdrive", n: 4, over: 3 }];
		assert.throws(() => overheatModel(D, { cells }, player), e => e.message.includes(RATES_COMMAND));
		const c = cells[0];
		c.demand = [3, 4, 5, 7];
		assert.throws(() => overheatModel(D, { cells }, player), /missing Beam 5/);
		c.beamDemand = { 5: [5, 5, 5, 5], 10: [3, 3, 3, 3], 15: [3, 4, 5, 5], 20: [4, 3, 3, 3] };
		const model = overheatModel(D, { cells }, player);
		const risk = beam => overheatChance(D, model, "polar", "small", "overdrive", 1, { beam });
		assert.equal(risk(0), 0.75);
		assert.equal(risk(5), 1);
		assert.ok(near(risk(8), 0.4));
		assert.equal(risk(10), 0);
		assert.equal(risk(20), 0.25);
	}
});

test("only the Low tutorial zone keeps a meter on brittle ice", () => {
	for (const { id } of D.zones) {
		assert.equal(hasMeter(D, id, 1), id !== "birch");
		assert.equal(hasMeter(D, id, D.overheat.brittle), id === "amber");
		assert.equal(hasMeter(D, id, D.overheat.shatter), false);
	}
});

test("OVH-03 R42 overheat chance: measured cell, no meter in Birch or brittle ice, stats widen the room on the curve", () => {
	const M = overheatModel(D, synthRates(), "test");
	const none = toolStats(D);
	assert.deepEqual(none, { cooling: 0, limit: 0 });
	assert.equal(overheatChance(D, M, "sanctum", "small", "normal", 2, none), 0.75);
	assert.equal(overheatChance(D, M, "sanctum", "medium", "normal", 2, none), 0);
	assert.equal(overheatChance(D, M, "birch", "small", "normal", 2, none), 0, "zone 1: no meter");
	assert.equal(overheatChance(D, M, "sanctum", "small", "normal", D.overheat.brittle, none), 0, "R45 brittle: no meter");
	assert.equal(overheatChance(D, M, "sanctum", "small", "normal", D.overheat.brittle - 1, none), 0.75);
	assert.equal(overheatChance(D, undefined, "sanctum", "small", "normal", 2, none), 0, "no model: no overheats");
	assert.throws(() => overheatChance(D, overheatModel(D, { cells: [{ zone: "amber", cls: "small", mode: "normal", player: "x", n: 1, over: 0 }] }, "x"), "coral", "small", "normal", 2, none), /no cell/);
	// the envelope: a capacity's chance is at least that of any wider one (amber 10 at 25 % lifts
	// coral 8, pine 7 and forge 6 to 25 %); sanctum 3 -> 75 %, polar 4 -> 50 %, grotto 5 -> 25 %
	const curve = M.curves.get("small/normal");
	assert.deepEqual(
		curve.map((x) => [x.cap, x.p]),
		[[3, 0.75], [4, 0.5], [5, 0.25], [6, 0.25], [7, 0.25], [8, 0.25], [10, 0.25]],
	);
	assert.equal(curveAt(curve, 3.5), 0.625);
	assert.equal(curveAt(curve, 2), 0.75);
	assert.equal(curveAt(curve, 30), 0.25, "held at the widest measured capacity");
	// Overheat Limit +12 % x 7 = +84 %: sanctum 3 x 1.84 = 5.52 -> 25 %; Cooling 25 %: 3 / 0.75 = 4 -> 50 %
	const rows7 = toolStats(D, { cooling: 0, capacity: 7 });
	assert.ok(near(rows7.limit, 0.84));
	assert.ok(near(overheatChance(D, M, "sanctum", "small", "normal", 2, rows7), 0.25));
	assert.ok(near(overheatChance(D, M, "sanctum", "small", "normal", 2, { cooling: 0.25, limit: 0 }), 0.5));
	// never above the block's own measured chance (forge 0 stays 0 although the envelope reads 25 %)
	assert.equal(overheatChance(D, M, "forge", "small", "normal", 2, rows7), 0);
});

test("OVH-03 R42 overheat expectation: geometric attempts; each costs half the thaw, the cooldown and the walk", () => {
	assert.equal(OVERHEAT_SHARE, 0.5);
	assert.deepEqual(overheatExpect(D, 0, 10), { overheats: 0, lost: 0 });
	const loss = overheatLoss(D, 10);
	assert.equal(loss, 0.5 * 10 + D.overheat.cooldown + D.thaw.overheadSeconds);
	const e = overheatExpect(D, 0.5, 10);
	assert.ok(near(e.overheats, 1));
	assert.ok(near(e.lost, loss));
	assert.ok(near(overheatExpect(D, 0.2, 10).overheats, 0.25));
	assert.equal(overheatExpect(D, 1, 10).lost, Infinity, "a block it can never finish");
	// with the full Overheat Limit row the sanctum Small cell drops from 75 % to 25 %: 3 -> 1/3 overheats
	const M = overheatModel(D, synthRates(), "test");
	const p0 = overheatChance(D, M, "sanctum", "small", "normal", 2, toolStats(D));
	const p7 = overheatChance(D, M, "sanctum", "small", "normal", 2, toolStats(D, { capacity: 7 }));
	assert.ok(near(overheatExpect(D, p0, 10).overheats, 3));
	assert.ok(near(overheatExpect(D, p7, 10).overheats, 1 / 3));
});

test("OVH-03-AC6 rates file: a missing file fails naming the trace_sim command; a hand without cells fails", async () => {
	const { mkdtempSync } = await import("node:fs");
	const { tmpdir } = await import("node:os");
	const empty = mkdtempSync(join(tmpdir(), "ovh03-"));
	assert.throws(() => readOverheatRates(empty), (e) => e.message.includes(RATES_COMMAND));
	assert.throws(() => overheatModel(D, synthRates(), "nobody"), /no cells/);
});

test("OVH-03 R44 tool stats: pets capped, Frost aura up to its cap, the row added, the total capped", () => {
	const T = D.tool;
	const full = toolStats(D, { cooling: T.max, capacity: T.max });
	assert.ok(near(full.cooling, T.max * T.steps.cooling));
	assert.ok(near(full.limit, T.max * T.steps.capacity));
	assert.ok(near(toolStats(D, { cooling: 99 }).cooling, T.max * T.steps.cooling), "levels clamp at max");
	// pets 0.5 Cooling -> pets' cap 0.4, + Frost aura 0.3 -> 0.2, + the full row 0.42 -> total cap 0.6
	assert.equal(toolStats(D, {}, { cooling: 0.5 }).cooling, D.talents.caps.cooling);
	assert.ok(near(toolStats(D, {}, {}, 0.3).cooling, D.overheat.auraCap));
	assert.equal(toolStats(D, { cooling: T.max }, { cooling: 0.5 }, 0.3).cooling, D.overheat.caps.cooling);
	assert.ok(near(toolStats(D, {}, { capacity: 0.3 }).limit, 0.3), "the Overheat Limit kind is `capacity`");
	assert.equal(skillEffect(D, "frostAura", 1).cooling, D.skills.frostAura.coolStep);
	assert.equal(skillEffect(D, "frostAura", 100).cooling, D.overheat.auraCap);
});

test("OVH-03 R44 tool rows: level n opens with tool.zones[n - 1], costs tool.prices[n - 1]; bought in order, sink Tool", () => {
	const T = D.tool;
	const L1 = toolLevel(D, "cooling", 0);
	assert.deepEqual(L1, { row: "cooling", level: 1, price: T.prices[0], zone: 1 });
	assert.equal(toolLevel(D, "capacity", T.max - 1).zone, D.zones.length - 1, "level 7 opens with the Sanctuary");
	assert.equal(toolLevel(D, "capacity", T.max), undefined);
	assert.equal(toolLevel(D, "nope", 0), undefined);
	assert.equal(SINK_OF.tool, "Tool");
	const r = simulate(D, geo, 4321, F2P, 3 * 3600, { tools: true });
	const tool = r.purchases.filter((p) => p.sink === "Tool");
	assert.ok(tool.length >= 6, `tool levels bought in 3 h: ${tool.length}`);
	for (const p of tool) {
		const m = p.kind.match(/^(cooling|capacity)(\d+)$/);
		assert.ok(m, p.kind);
		const n = Number(m[2]);
		assert.equal(p.price, T.prices[n - 1]);
		const zi = D.zones.findIndex((z) => z.id === T.zones[n - 1]);
		assert.ok(p.t >= r.ev[`zone${zi + 1}`], `${p.kind} bought before its zone`);
		if (n > 1) assert.ok(r.ev[`${m[1]}${n - 1}`] <= p.t, `${p.kind} before level ${n - 1}`);
	}
	for (const row of T.rows) assert.equal(r.final.tool[row], tool.filter((p) => p.kind.startsWith(row)).length);
	// the default model buys no tool row; every purchase names its sink
	const off = simulate(D, geo, 4321, F2P, 3 * 3600);
	assert.equal(off.purchases.filter((p) => p.sink === "Tool").length, 0);
	for (const p of off.purchases.slice(1)) assert.ok(p.sink && p.price > 0, p.kind);
});

test("OVH-03 live model: overheats only where the rates say, their time in the farm; same main stream", () => {
	const M = overheatModel(D, synthRates({ ...RATE, amber: 0.5 }), "test");
	const on = simulate(D, geo, 4321, F2P, 1800, { overheat: M });
	const off = simulate(D, geo, 4321, F2P, 1800);
	assert.equal(on.zoneStats[0].overheats, 0, "Birch has no meter");
	const z = on.zoneStats[1];
	assert.ok(z.overheats > 0, "Amber Small in Normal overheats half the time");
	assert.equal(z.attempts, Object.values(z.modes).reduce((a, b) => a + b, 0) + z.overheats);
	assert.ok(z.ohLost > 0 && z.ohLost < z.farm);
	assert.equal(z.ohClass["small/normal"].overheats, z.overheats, "only the Small Normal cell overheats");
	assert.equal(on.ev.zone2, off.ev.zone2, "nothing changes before the meter starts (zone 2)");
	// the Forge note counts an Overdrive thaw; the gated model thaws Large in Normal
	assert.equal(noteStep(NOTES.find((n) => n.id === "forge.overdrive"), 0, { zone: 4, overdrive: true }), 1);
	const trace = [];
	simulate(D, geo, 4321, F2P, 3 * 3600, { trace, modes: "gated" });
	for (const e of trace.filter((x) => x.kind === "catch")) assert.equal(e.mode, modeFor(D, "gated", e.zone, e.cls), "the trace's mode follows the policy");
});

test("AC5 Field Notes reward (rev 44): a share of the next zone's unlock, 2 significant digits", () => {
	const share = D.notes.share;
	assert.equal(notesReward(D, 0), nice(share * D.zones[1].unlock));
	assert.ok(notesReward(D, 0) < D.heaters[1].price); // Birch notes stay small next to the Heat Gun
	assert.equal(notesReward(D, 6), nice(share * D.zones[7].unlock));
	assert.equal(notesReward(D, 7), nice(share * D.zones[7].unlock * D.notes.lastStep));
	for (let z = 1; z < D.zones.length; z++) assert.ok(notesReward(D, z) > notesReward(D, z - 1));
});

test("AC5 Field Notes: rules per kind, zone-bound notes only count in their zone", () => {
	const byId = Object.fromEntries(NOTES.map((n) => [n.id, n]));
	assert.equal(NOTES.length, 36);
	const e = { zone: 0, cls: "medium", rarity: 2, grade: 5, variant: "normal" };
	assert.equal(noteStep(byId["birch.catch5"], 4, e), 5);
	assert.equal(noteStep(byId["birch.medium"], 0, { ...e, zone: 3 }), 1); // not zone-bound
	assert.equal(noteStep(byId["birch.sparkB"], 0, e), 1);
	assert.equal(noteStep(byId["birch.sparkB"], 0, { ...e, grade: 4 }), 0);
	assert.equal(noteStep(byId["coral.rare3"], 0, e), 0); // in Birch, not Coral
	assert.equal(noteStep(byId["coral.rare3"], 0, { ...e, zone: 2 }), 1);
	assert.equal(noteStep(byId["grotto.variant"], 0, { ...e, zone: 5, variant: "frost" }), 1);
	assert.equal(noteStep(byId["amber.dig"], 0, { ...e, zone: 1 }), 0);
});

// ---------------------------------------------------------------------------------------------------
// ECO-03: the rev 55 / 60 pet meta (petmeta_catalog.mjs, petmeta.mjs, the meta layer of simulate)

const cat = readCatalog(root);

test("pre-thaw choices cannot use Spark, and the first guided block ignores note priorities", () => {
	const route = (seed, factors, notes) => {
		const trace = [];
		const trial = { ...D, spark: { ...D.spark, factors } };
		simulate(trial, geo, seed, F2P, 120, { trace, notes, meta: metaOptions(cat) });
		return trace.filter((e) => e.kind === "catch").map((e) => [e.sp, e.grade, e.size]);
	};
	// Preserve the guided catch's grade factor because it affects its first payout.
	// Changing only the other hidden factors must leave the next choice unchanged.
	for (let seed = 1; seed <= 20; seed++) {
		const regular = route(seed, D.spark.factors, true);
		assert.ok(regular.length >= 2);
		assert.deepEqual(regular[0], route(seed, D.spark.factors, false)[0]);
		const factors = [...D.spark.factors].reverse();
		const grade = regular[0][1];
		assert.ok(Number.isInteger(grade));
		factors[grade] = D.spark.factors[grade];
		assert.deepEqual(regular.slice(0, 2), route(seed, factors, true).slice(0, 2));
	}
});

test("species notes use the caught species, and merging is never a catch", () => {
	const step = (id, e) => noteStep(NOTES.find((n) => n.id === id), 0, e);
	assert.equal(step("amber.dig", { twist: "dig" }), 1);
	assert.equal(step("polar.slide", { twist: "dig" }), 0);
	assert.equal(step("polar.slide", { twist: "slide" }), 1);
	assert.equal(step("coral.vanish", cat.byId.get("bubble_jelly")), 1);
	assert.equal(step("pine.night", { night: true }), 0);
	assert.equal(step("pine.night", { nightSpecies: true }), 1);
	assert.equal(step("grotto.star3", { stars: 2 }), 0);
	assert.equal(step("grotto.star3", { stars: 4 }), 1);
	assert.equal(step("birch.catch5", { stars: 2, zone: 0 }), 0);
	assert.equal(step("grotto.variant", { stars: 3, zone: 5, variant: "frost" }), 0);
});

test("a merge pays each unlocked evolution note exactly once", () => {
	const trace = [];
	const opts = {
		meta: metaOptions(cat), overheat: overheatModel(D, readOverheatRates(root), "novice"),
		tools: true, achBoosts: true, album: readAlbumRules(root), stopAtZone: 8,
		coreIce: CORE_ICE, coreWarmth: CORE_WARMTH, mergeSeconds: 3,
	};
	const r = simulate(D, geo, 1000, F2P, 14 * 3600, { ...opts, evolve: true, trace });
	const off = simulate(D, geo, 1000, F2P, 14 * 3600, opts);
	for (const id of ["amber.star2", "grotto.star3"]) {
		const z = NOTES.find((n) => n.id === id).zone;
		const payments = trace.filter((e) => e.kind === "note" && e.id === id);
		assert.equal(payments.length, 1);
		assert.equal(payments[0].amount, notesReward(D, z));
		assert.equal(payments[0].t, r.notesDone[id]);
		assert.ok(r.notesDone[id] >= r.ev["zone" + (z + 1)]);
		assert.equal(off.notesDone[id], undefined);
	}
});

test("an instant Core pet advances catch notes and rerolls ineligible species inside the table", () => {
	const run = (catalog, overrides = {}) => {
		const trace = [];
		const result = simulate(D, geo, 1103, F2P, 450, {
			meta: metaOptions(catalog), trace, coreIce: { ...CORE_ICE, ...overrides }, coreWarmth: CORE_WARMTH,
		});
		const catches = trace.filter((e) => e.kind === "catch");
		const prize = result.coreIce.events[0];
		assert.ok(prize.t < catches[0].t);
		assert.equal(result.notesDone["birch.catch5"], catches[overrides.pet === false ? 4 : 3].t);
		return prize;
	};
	const first = run(cat);
	run(cat, { found: false });
	run(cat, { pet: false });
	const conditions = new Map(cat.conditions);
	conditions.set(first.sp, { area: "inner" });
	const replacement = run({ ...cat, conditions });
	assert.notEqual(replacement.sp, first.sp);
	assert.equal(replacement.rarity, first.rarity);
	for (const sp of cat.species) {
		if (sp.biome === "birch" && sp.rarity === first.rarity) conditions.set(sp.id, { area: "inner" });
	}
	const other = run({ ...cat, conditions });
	assert.notEqual(other.rarity, first.rarity);
	assert.ok(CORE_ICE.table[other.rarity] > 0);
});

test("an untouched field starts in daylight even on a night join, but comets use launch time", () => {
	const run = (join, launch, conditions) => {
		const meta = metaOptions({ ...cat, conditions });
		const server = newServer(D, 1, meta);
		const player = createPlayer(D, geo, 100, F2P, 2000, {
			meta, server, join, comets: { take: "any", every: [launch, launch], fall: 0, fade: 50 },
		});
		player.step();
		player.step();
		server.comets.advance(launch);
		return { field: server.fields[0].blocks.map((b) => b.sp), comet: server.comets.live.b };
	};
	const plain = run(1300, 1500, new Map());
	assert.ok(plain.field.includes("fernfox"));
	const conditions = new Map([["fernfox", { time: "night" }], [plain.comet.sp, { time: "night" }]]);
	const night = run(1300, 1500, conditions);
	assert.ok(!night.field.includes("fernfox"));
	assert.equal(night.comet.sp, plain.comet.sp);
	// The player's last action was during the day in both runs.
	assert.equal(run(0, 1500, conditions).comet.sp, plain.comet.sp);
	const day = run(0, 200, conditions).comet;
	assert.notEqual(day.sp, plain.comet.sp);
	assert.ok(day.rarity >= RARITY_ORDER.indexOf("rare"));
});

test("expected-value runs roll complete prizes for thaw notes with and without species", () => {
	for (const meta of [undefined, metaOptions(cat)]) {
		const trace = [];
		simulate(D, geo, 77, F2P, 3600, { field: false, meta, trace });
		const caught = trace.filter((e) => e.kind === "catch");
		assert.ok(caught.some((e) => e.zoneOf === 0 && e.cls === "medium"));
		for (const e of caught) {
			assert.ok(Number.isFinite(e.income) && e.income >= 0);
			assert.ok(e.cycle > 0 && Number.isFinite(e.cycle));
			if (meta) assert.ok(cat.byId.has(e.sp));
		}
	}
});

test("no-field benchmark seeks a shell and warm block on the first eligible note catch", () => {
	const trace = [];
	simulate(D, geo, 1234, F2P, 18000, { field: false, trace });
	for (const [zone, id] of [["coral", "coral.shell"], ["forge", "forge.warm"]]) {
		const zi = D.zones.findIndex((z) => z.id === zone);
		const first = trace.find((e) => e.kind === "catch" && e.zoneOf === zi && (zone !== "coral" || e.cls !== "small"));
		const note = trace.find((e) => e.kind === "note" && e.id === id);
		assert.ok(first && note && Number.isFinite(first.t), id);
		assert.equal(note.t, first.t, id);
	}
});

test("expected-value choice excludes impossible ice even for a thaw note", () => {
	const rates = synthRates();
	for (const c of rates.cells) {
		if (c.zone === "amber" && c.cls === "large") Object.assign(c, { over: c.n, done: 0 });
	}
	const trace = [];
	simulate(D, geo, 77, F2P, 3600, { field: false, overheat: overheatModel(D, rates, "test"), trace });
	const amber = trace.filter((e) => e.kind === "catch" && e.zoneOf === 1);
	assert.ok(amber.length > 0);
	assert.ok(amber.every((e) => e.cls !== "large"));
});
const tier = (id) => RARITY_ORDER.indexOf(id);

test("ECO-03 catalogue: read from the Luau config; 75 Epic-or-rarer species = 56 talents + 19 skills; 25 huddles (rev 106; rev 145: Glimmeye; rev 148: BST-00; rev 159: the Mimic Crate shelved)", () => {
	assert.equal(cat.species.length, 156, "Pets.luau active species");
	assert.deepEqual([...cat.shelved], ["mimic_crate"], "Pets.SHELVED (rev 159)");
	assert.ok(!cat.byId.has("mimic_crate") && !cat.talents.has("mimic_crate"), "a shelved species and its talent are not in the catalogue");
	const epicPlus = cat.species.filter((s) => s.rarity >= tier("epic"));
	assert.equal(epicPlus.length, 75, "Epic-or-rarer species");
	assert.equal(cat.talents.size, 56, "Talents.BY_SPECIES entries of catalogue species");
	assert.equal(cat.skillOf.size, 19, "pet skill species (Abilities kind = pet; rev 106: Frost aura on two; rev 148: two more)");
	assert.equal(cat.skills.length, 7, "pet skills (rev 106: Frost aura)");
	assert.deepEqual(cat.skills.find((s) => s.id === "frostAura").species.sort(), ["beluga", "sir_briar", "walrus_pup"]);
	assert.equal(cat.huddles.length, 25, "Huddles.luau entries");
	const fairies = cat.species.filter((s) => s.types.includes("Fairy"));
	assert.equal(fairies.length, 4);
	for (const s of fairies) {
		assert.equal(s.rarity, tier(s.id === "sir_briar" ? "legendary" : "celestial"));
		assert.equal(petIncome(D, D.zones.find((z) => z.id === s.biome), s.rarity, D.variants[0], 1, 1, false, s), 0);
		const pairs = cat.huddles.filter((h) => h.members.includes(s.id));
		assert.equal(pairs.length, 1);
		assert.equal(huddleUnits(D, cat, pairs[0]), 1);
	}
	for (const s of epicPlus) assert.ok(cat.talents.has(s.id) !== cat.skillOf.has(s.id), `${s.id}: exactly one of a talent or a skill`);
	const kinds = {};
	for (const k of cat.talents.values()) kinds[k] = (kinds[k] || 0) + 1;
	// TAL-01-AC1 (rev 106): eleven species move to the four tool kinds
	assert.deepEqual(kinds, { income: 9, thaw: 6, catch: 7, coins: 5, collector: 5, heat: 7, cooling: 5, capacity: 6, emergency: 3, mastery: 3 }, "§3 Talents assignment counts (rev 106; rev 145: Glimmeye; rev 148: ten more; rev 159: the shelved Mimic Crate's Coins left out)");
	const hk = Object.fromEntries(["pondPals", "tidePool", "shellClub"].map((id) => [id, cat.huddles.find((h) => h.id === id)?.kind]));
	assert.deepEqual(hk, { pondPals: "heat", tidePool: "capacity", shellClub: "cooling" }, "rev 106 huddle kinds");
	for (const h of cat.huddles) assert.ok(h.members.length >= 2 && h.members.length <= 4, `${h.id}: 2-4 members (R37)`);
	for (const z of D.zones) assert.ok(cat.species.some((s) => s.biome === z.id), `species in ${z.id}`);
	for (const s of cat.species) assert.ok(["small", "medium", "large", "titan"].includes(s.minBlock), `${s.id} minBlock`);
});

test("ECO-03 R36 talents: step x rarity units x (1 + starStep x (stars - 1)); R37 huddle units; R38 skill strength", () => {
	const T = D.talents;
	for (const kind of Object.keys(T.steps)) {
		assert.equal(talentValue(D, kind, tier("epic")), T.steps[kind] * T.units.epic);
		assert.equal(talentValue(D, kind, LEGENDARY, 5), T.steps[kind] * T.units.legendary * (1 + 4 * T.starStep));
	}
	assert.equal(talentValue(D, "income", tier("rare")), 0, "below Epic: no talent units");
	const H = D.huddles;
	const pond = cat.huddles.find((h) => h.id === "pondPals");
	assert.equal(huddleUnits(D, cat, pond), H.perMember * 2 + H.base, "two Commons");
	const skyfire = cat.huddles.find((h) => h.id === "skyfire"); // Legendary, Mythic, Celestial
	assert.equal(huddleUnits(D, cat, skyfire), H.perMember * 3 + H.base + 3 * H.rareBonus);
	assert.equal(huddleValue(D, cat, skyfire), huddleUnits(D, cat, skyfire) * T.steps.heat); // rev 90: a Heat huddle
	assert.equal(skillStrength(D, tier("mythic")), T.units.mythic);
	assert.equal(skillStrength(D, tier("epic")), T.units.epic);
});

test("R38 Magnet swaps can advance a payment, never delay it or bank it while stored", () => {
	const interval = (id) => skillEffect(D, "magnet", skillStrength(D, cat.byId.get(id).rarity)).interval;
	const slow = interval("longsnout"), fast = interval("golden_monkey");
	assert.ok(slow > fast + 1);
	const first = magnetDeadline(0, undefined, slow);
	assert.equal(first, slow);
	const earlier = magnetDeadline(1, first, fast);
	assert.equal(earlier, 1 + fast);
	assert.equal(magnetDeadline(2, earlier, slow), earlier);
	assert.equal(magnetDeadline(first - 1, first, fast), first);
	const stored = magnetDeadline(3, earlier, 0);
	assert.equal(stored, undefined);
	assert.equal(magnetDeadline(4, stored, fast), 4 + fast);
});

test("ECO-03 R38 skill effects follow EconomyData.skills and their caps", () => {
	const K = D.skills;
	assert.equal(skillEffect(D, "magnet", 1).interval, 60 * K.magnet.minutes);
	assert.equal(skillEffect(D, "magnet", 100).interval, 60 * K.magnet.minMinutes, "at most every minMinutes");
	assert.equal(skillEffect(D, "sureFoot", 1).walk, K.sureFoot.walkStep);
	assert.equal(skillEffect(D, "sureFoot", 100).walk, K.sureFoot.walkCap);
	assert.equal(skillEffect(D, "wideNet", 100).radius, K.wideNet.radiusCap);
	assert.equal(skillEffect(D, "hearth", 100).thaw, K.hearth.thawCap);
	const st = skillEffect(D, "steady", 100);
	assert.equal(st.drain, K.steady.drainFloor);
	assert.equal(st.grace, K.steady.graceCap);
	assert.ok(steadyFactor(20, st.drain, st.grace) < 1, "Steady shortens a long ring");
	assert.equal(steadyFactor(20, 1, 1), 1, "no Steady: no change");
});

test("ECO-03 bonuses: a talent counts once per species on show; huddles need every member in their place; one skill per kind; caps", () => {
	const sp = (id) => cat.byId.get(id);
	const p = (id, income = 1) => ({ sp: id, rarity: sp(id).rarity, income });
	// two copies of one Income species count once; a following talent pet gives nothing
	let b = bonusState(D, cat, [p("amberheart_wyrm", 2), p("amberheart_wyrm", 1)], [p("antler_moose")]);
	assert.equal(b.totals.income, talentValue(D, "income", sp("amberheart_wyrm").rarity));
	assert.equal(b.counting.length, 1);
	assert.equal(b.counting[0].income, 2, "the higher income copy counts on a star tie");
	// spec rev 129: a base huddle needs every member on show (following counts for nothing)
	const masked = cat.huddles.find((h) => h.id === "maskedBandits");
	assert.equal(masked.place, "base");
	b = bonusState(D, cat, [], [], masked.members.slice(0, 2).map((id) => p(id)));
	assert.equal(b.active.length, 0);
	b = bonusState(D, cat, [], masked.members.map((id) => p(id)), []);
	assert.equal(b.active.length, 0, "a base huddle does not count while following");
	b = bonusState(D, cat, [], [], masked.members.map((id) => p(id)));
	assert.deepEqual(b.active, ["maskedBandits"]);
	assert.equal(b.totals.income, huddleValue(D, cat, masked));
	// a follow huddle needs every member following (on show counts for nothing)
	const night = cat.huddles.find((h) => h.id === "nightShift");
	assert.equal(night.place, "follow");
	b = bonusState(D, cat, [], [], night.members.map((id) => p(id)));
	assert.equal(b.active.length, 0, "a follow huddle does not count on show");
	b = bonusState(D, cat, [], night.members.map((id) => p(id)));
	assert.deepEqual(b.active, ["nightShift"]);
	assert.equal(b.totals.catch, huddleValue(D, cat, night));
	// metaOptions splits the places: followers are planned for follow huddles only; both still count
	const m = metaOptions(cat);
	assert.equal(m.view.huddles.length + m.view.baseHuddles.length, cat.huddles.length);
	assert.ok(m.view.huddles.every((h) => h.place === "follow") && m.view.baseHuddles.every((h) => h.place === "base"));
	assert.deepEqual(bonusState(D, m.view, [], [], masked.members.map((id) => p(id))).active, ["maskedBandits"]);
	assert.equal(metaOptions(cat, { huddles: false }).view.baseHuddles.length, 0);
	// Princess Boris keeps the same cooling and one-unit pair at every star.
	for (let stars = 1; stars <= 5; stars++) {
		const pair = bonusState(D, cat, [], [{ ...p("sir_briar"), stars }, p("cinder_chick")]);
		assert.equal(pair.skills.frostAura, D.talents.units.legendary);
		assert.deepEqual(pair.active, ["temperedBloom"]);
		assert.equal(pair.totals.heat, D.huddles.fairyUnits * D.talents.steps.heat);
	}
	// the same skill twice: the strongest only
	b = bonusState(D, cat, [], [p("longsnout"), p("golden_monkey")]);
	assert.equal(b.skills.magnet, skillStrength(D, sp("golden_monkey").rarity));
	// caps
	const all = [...cat.talents.keys()].map((id) => p(id));
	b = bonusState(D, cat, all, []);
	for (const k of Object.keys(D.talents.caps)) assert.ok(b.totals[k] <= D.talents.caps[k] + 1e-12, `${k} capped`);
});

test("ECO-03 species roll: fitTier moves a tier the class cannot hold to the nearest that it can, never a resting one", () => {
	const table = speciesTable(D, cat);
	const zi = D.zones.findIndex((z) => z.id === "coral");
	const large = D.classes.findIndex((c) => c.id === "large");
	const entry = table[zi][large];
	// every Coral Legendary is huge (Titan blocks and up): a Large block's Legendary roll falls back
	assert.equal(entry.allowed[LEGENDARY].length, 0);
	assert.equal(fitTier(D.zones[zi], entry, LEGENDARY), LEGENDARY - 1, "the nearer tier, the more common on a tie");
	// a resting tier is skipped
	const titan = D.classes.findIndex((c) => c.id === "titan");
	const t2 = table[zi][titan];
	assert.equal(fitTier(D.zones[zi], t2, LEGENDARY), LEGENDARY);
	assert.notEqual(fitTier(D.zones[zi], t2, LEGENDARY, new Set([LEGENDARY])), LEGENDARY);
	// a species sits in its minBlock class or bigger
	const order = ["small", "medium", "large", "titan", "core"];
	for (let z = 0; z < D.zones.length; z++)
		for (let c = 0; c < D.classes.length; c++)
			for (const list of table[z][c].allowed)
				for (const id of list) assert.ok(order.indexOf(D.classes[c].id) >= order.indexOf(cat.byId.get(id).minBlock), `${id} in ${D.classes[c].id}`);
});

test("ECO-03 R35 rest clocks: fresh clocks rest; a Legendary-or-rarer spawn starts the shared and its own rest", () => {
	const R = D.rare;
	const rng = mulberry32(7);
	const [clock] = newRestClocks(D, [D.zones[0]], rng, 0);
	assert.ok(clock.shared >= R.startShared[0] * 60 && clock.shared <= R.startShared[1] * 60);
	for (const [id, range] of Object.entries(R.own)) assert.ok(clock.own[tier(id)] <= range[0] * 60, `${id} starts within 0..min`);
	const t = 100000; // long after every start
	assert.equal(restingTiers(clock, t).size, 0);
	restSpawned(D, clock, tier("celestial"), t, rng);
	const resting = restingTiers(clock, t + 1);
	for (let i = LEGENDARY; i < RARITY_ORDER.length; i++) assert.ok(resting.has(i), `${RARITY_ORDER[i]} rests after a Celestial (shared rest)`);
	assert.ok(clock.shared - t >= R.sharedMinutes[0] * 60 && clock.shared - t <= R.sharedMinutes[1] * 60);
	const own = clock.own[tier("celestial")] - t;
	assert.ok(own >= R.own.celestial[0] * 60 && own <= R.own.celestial[1] * 60);
	// after the shared rest only Celestial can still rest
	const after = restingTiers(clock, clock.shared + 1);
	assert.deepEqual([...after], clock.own[tier("celestial")] > clock.shared + 1 ? [tier("celestial")] : []);
});

test("ECO-03 follow slots: prices and zones from EconomyData.follow", () => {
	const F = D.follow;
	assert.equal(followSlot(D, F.free), undefined);
	assert.equal(followSlot(D, F.max + 1), undefined);
	for (let n = F.free + 1; n <= F.max; n++) {
		const fs = followSlot(D, n);
		assert.equal(fs.price, F.prices[n - F.free - 1]);
		assert.equal(D.zones[fs.zone].id, F.zones[n - F.free - 1]);
	}
});

test("ECO-03 live model with the pet meta: R40 holds, follow slots wait for their zone, the first pet follows", () => {
	for (let seed = 1000; seed < 1006; seed++) {
		const trace = [];
		const r = simulate(D, geo, seed, F2P, 6 * 3600, { meta: metaOptions(cat), checkpoints: [1800, 3600, 4 * 3600], trace });
		for (const c of [1800, 3600, 4 * 3600]) {
			const m = r.samples[c].meta;
			assert.equal(m.followerOnShow, 0, `seed ${seed} at ${c}: a follower is on show`);
			assert.ok(m.followers <= m.followSlots);
		}
		const first = trace.find((e) => e.kind === "catch");
		assert.equal(first.follows, true, "rev 63: the first pet follows");
		for (const b of r.purchases.filter((x) => x.kind.startsWith("follow"))) {
			const n = Number(b.kind.slice(6));
			const zone = followSlot(D, n).zone + 1;
			assert.ok(r.ev[`zone${zone}`] !== undefined && r.ev[`zone${zone}`] <= b.t, `seed ${seed}: follow slot ${n} before zone ${zone}`);
		}
		// every catch is a species of its zone and of the caught tier
		for (const e of trace.filter((x) => x.kind === "catch")) {
			const s = cat.byId.get(e.sp);
			assert.equal(s.biome, D.zones[e.zoneOf].id);
			assert.equal(s.rarity, e.rarity);
		}
	}
});

test("rev 118 followers: a huddle is chosen by its net gain, so two Income huddles do not swap places on every pen visit", () => {
	// Before rev 118 an Income huddle's gain was today's exhibit income x its bonus while its cost was
	// measured on the Show best baseline, so Temple Keepers and Masked Bandits (or any two Income
	// huddles) took turns on each pen visit (7 A -> B -> A flips on these seeds), and the extra pen trips
	// of the tool rows put such a flip inside a Daily session (G2 0.849; G2 retired by spec rev 168).
	let flips = 0;
	for (let seed = 1000; seed < 1012; seed++) {
		const trace = [];
		simulate(D, geo, seed, F2P, 12 * 3600, { meta: metaOptions(cat), checkpoints: [], trace });
		const sets = trace.filter((e) => e.kind === "follow").map((e) => [...e.followers].sort().join(","));
		for (let k = 2; k < sets.length; k++) if (sets[k] === sets[k - 2] && sets[k] !== sets[k - 1]) flips += 1;
	}
	assert.ok(flips <= 2, `${flips} follower sets went back to the set before last`);
});

test("ECO-03 G5 helper: the Income talent swap is measured at the 8 h checkpoint", () => {
	const r = simulate(D, geo, 1000, F2P, 8 * 3600 + 60, { meta: metaOptions(cat), checkpoints: [8 * 3600] });
	const a = r.samples[8 * 3600].meta.ac3;
	assert.ok(a.birch && a.birchEarner && a.zone, "full exhibit at 8 h");
	assert.equal(a.birch.income.v, talentValue(D, "income", LEGENDARY, 1));
	for (const k of ["income", "thaw", "catch", "coins", "collector", "heat"]) assert.ok(Math.abs(a.birch[k].net - (a.birch[k].gain - a.birch[k].cost)) <= 1e-6 * Math.max(1, Math.abs(a.birch[k].gain)));
});

// Spec rev 90 (R18, §3 Heat): Heat = floor(heater heat x (1 + bonus)), bonus capped below +200 %.
const heaterFor = (need, bonus) => D.heaters.findIndex((h) => Math.floor(h.heat * (1 + bonus) + 1e-6) >= need);
test("rev 90 G6 Heat: at the cap no zone opens without its heater, no class opens more than one heater early, no bonus = rev 89 heaters", () => {
	assert.ok(D.heat.cap >= 0 && D.heat.cap < 2, "cap below +200 %");
	assert.ok(D.talents.caps.heat <= D.heat.cap, "the pets' cap fits in the total cap");
	D.zones.forEach((zone, zi) => {
		for (const cls of D.classes) {
			assert.ok(cls.need > 0 && cls.need <= cls.heat, `${cls.id}: need in (0, heat]`);
			const need = zone.heat * cls.need;
			const plain = heaterFor(need, 0);
			const capped = heaterFor(need, D.heat.cap);
			assert.equal(plain, heaterFor(zone.heat * cls.heat, 0), `${zone.id} ${cls.id}: without a bonus the rev 89 heater`);
			if (plain >= 0) assert.ok(plain - capped <= 1, `${zone.id} ${cls.id}: at most one heater early`);
			if (cls.id === "small") assert.equal(capped, zi, `${zone.id} small: its own heater even at the cap`);
		}
	});
});

test("rev 90 Heat in the play model: research is bought, the bonus stays capped, no zone without its heater", () => {
	const r = simulate(D, geo, 1000, F2P, 3 * 3600, { meta: metaOptions(cat), checkpoints: [3600, 3 * 3600 - 1] });
	assert.ok(r.ev.research1 !== undefined, "research level 1 bought");
	assert.ok(r.heat.bonus >= D.heat.research * r.final.research - 1e-9 && r.heat.bonus <= D.heat.cap);
	assert.equal(r.heat.value, Math.floor(D.heaters[r.final.heater].heat * (1 + r.heat.bonus) + 1e-6));
	assert.equal(r.heatStats.skipped, 0);
	assert.equal(r.opens["birch:small"], 0, "Birch Small from the start");
	const old = simulate(D, geo, 1000, F2P, 3 * 3600, { meta: metaOptions(cat), heatRules: "rev89" });
	assert.equal(old.ev.research1, undefined, "rev 89 rules buy no research");
	assert.equal(old.heat.bonus, 0);
	// rev 89 rules: a class opens exactly when its rev 89 heater is bought (zone unlocked first)
	for (const [key, t] of Object.entries(old.opens)) {
		const [zid, cid] = key.split(":");
		const zi = D.zones.findIndex((z) => z.id === zid);
		const cls = D.classes.find((c) => c.id === cid);
		const h = heaterFor(D.zones[zi].heat * cls.heat, 0);
		const at = Math.max(h === 0 ? 0 : old.ev[`heater${h + 1}`], zi === 0 ? 0 : old.ev[`zone${zi + 1}`]);
		assert.ok(Math.abs(t - at) < 1e-6 || t >= at, `${key} opens at ${t}, not before ${at}`);
	}
});

test("ECO-03 crowds: players share a server's fields and clocks; joins in the first 2 h", () => {
	const r = simulateServer(D, geo, 1000, 3, F2P, 1800, { meta: metaOptions(cat), checkpoints: [] });
	assert.equal(r.players.length, 3);
	for (const p of r.players) {
		assert.ok(p.join >= 0 && p.join < 7200);
		assert.ok(p.catches > 0);
		assert.ok(p.final.t >= 1800 && p.final.t < 1800 + 600, "each plays its own active time");
	}
	const again = simulateServer(D, geo, 1000, 3, F2P, 1800, { meta: metaOptions(cat), checkpoints: [] });
	assert.deepEqual(
		again.players.map((p) => p.catches),
		r.players.map((p) => p.catches),
		"deterministic",
	);
});

test("rev 100 Speed: 0..48 at 16 + 1 x level, the old price curve sampled 1.6x as densely, Boots / 1.6 meets the gear", () => {
	const D = loadData(root);
	assert.equal(D.boots.maxLevel, 48);
	assert.equal(walkSpeed(D, 0), 16);
	assert.equal(walkSpeed(D, 1), 17);
	assert.equal(walkSpeed(D, D.boots.maxLevel), 64);
	// level 8m costs what level 5m cost on the rev 3 curve (60 x 2.15^level), within 0.1 %
	for (let m = 0; m * 8 < D.boots.maxLevel; m++) {
		const old = 60 * Math.pow(2.15, 5 * m);
		assert.ok(Math.abs(levelPrice(D.boots, 8 * m) / old - 1) < 1e-3, `level ${8 * m}`);
	}
	// the zone's expected Speed is gear x 1.6 levels: it counts as the zone's gear in the catch factor
	for (const z of D.zones) assert.ok(Math.abs(bootsGear(D, z.gear * D.boots.perGear) - z.gear) < 1e-9);
	assert.equal(bootsGear(D, D.boots.maxLevel), D.net.maxLevel);
	// every one-way walk from pen 1 to a zone entry is under 60 s at max Speed (ECO-01-AC3)
	const geo = readGeometry(root);
	for (let k = 1; k <= D.zones.length; k++) assert.ok((geo.toGate + geo.entry(k)) / walkSpeed(D, D.boots.maxLevel) <= 60, `zone ${k}`);
});

test("current build: the notes waiting for a mechanic come from Config/Achievements.luau (Codex audit 2026-12-04 P3; rev 111)", async () => {
	const { readFileSync } = await import("node:fs");
	const { notesWaiting, NOTES } = await import("./economy_model.mjs");
	const src = readFileSync(new URL("../../src/shared/Config/Achievements.luau", import.meta.url), "utf8");
	const off = notesWaiting(src);
	// every gated id is a real note, and live notes (no needs) are never switched off
	for (const id of off) assert.ok(NOTES.some((n) => n.id === id), id);
	assert.ok(!off.has("birch.catch5") && !off.has("pine.catch25"));
	// a built mechanic's notes are live (ZON-05 shell, ZON-09 rite: true since 2026-12-05)
	assert.ok(!off.has("coral.shell"));
	// a Coins row's mechanic flipped to false holds it back; flipped back, it is released
	const block = src.match(/Achievements\.MECHANICS\s*=\s*\{([\s\S]*?)\}/)[1];
	const flippedBlock = block.replace(/(\bshell\s*=\s*)true/, "$1false");
	const flipped = src.replace(block, flippedBlock);
	assert.ok(notesWaiting(flipped).has("coral.shell"), "shell off holds coral.shell back");
	assert.equal(notesWaiting(flipped).size, off.size + 1, "only the one Coins row that needs shell (coral.shell5 pays no Coins)");
});

// ZON-03-AC3 (notes_match, rev 111): the sim's 36 notes are exactly the Coins-paying zone achievements,
// in the same order and zones; the other 25 zone rows pay no Coins
test("ZON-03-AC3 notes_match: the sim's note ids equal the 36 Coins-paying zone achievement ids", async () => {
	const { readFileSync } = await import("node:fs");
	const { zoneAchievements, NOTES } = await import("./economy_model.mjs");
	const src = readFileSync(new URL("../../src/shared/Config/Achievements.luau", import.meta.url), "utf8");
	const { rows } = zoneAchievements(src);
	assert.equal(rows.length, 61);
	const coins = rows.filter((r) => r.coins);
	assert.equal(coins.length, 36);
	assert.deepEqual(coins.map((r) => r.id), NOTES.map((n) => n.id));
	const zoneIds = D.zones.map((z) => z.id);
	for (const n of NOTES) assert.equal(coins.find((r) => r.id === n.id).zone, zoneIds[n.zone], n.id);
	// per-zone counts 6/7/7/7/8/8/9/9, and the Coins per zone stay the Field Notes' (rev 44 rule)
	const perZone = zoneIds.map((z) => rows.filter((r) => r.zone === z).length);
	assert.deepEqual(perZone, [6, 7, 7, 7, 8, 8, 9, 9]);
	const zoneCoins = zoneIds.map((_, i) => NOTES.filter((n) => n.zone === i).length * notesReward(D, i));
	// rev 205 updates Pine through Grotto. Rev 136 totals were 1.84M / 95M / 4B.
	// Earlier prices (economy pass refit; rev 129: 78 / 1,620 / 52K / 1.12M / 49M / 1.5B / 43.2B / 1.32T;
	// rev 122: 78 / 1,620 / 52K / 1.28M / 65M / 1.8B / 57.6B / 1.74T; before: 90 / 2,160 / 60K / 1.92M /
	// 90M / 2.6B / 72B / 2.22T)
	assert.deepEqual(zoneCoins, [60, 1680, 52e3, 2.4e6, 190e6, 5.5e9, 144e9, 4.32e12]);
});

// ACH-01-AC4 (rev 111): the Income Rush grants; minutes match Config/Achievements.luau (rev 151: plus the
// 8 found12 rows and Deep Research that gave an Ember, and the 140-found milestone of Config/Economy)
test("ACH-01-AC4 Income Rush grants: minutes from the catalogue, x2 income for their time, capped", async () => {
	const { readFileSync } = await import("node:fs");
	const { ALBUM_RUSH, BOOST_MAX_SECONDS } = await import("./economy_model.mjs");
	const src = readFileSync(new URL("../../src/shared/Config/Achievements.luau", import.meta.url), "utf8");
	const lines = src.split("\n");
	const named = (name) => Number(src.match(new RegExp(`Achievements\\.${name} = (\\d+)`))[1]);
	for (const [id, minutes] of Object.entries(ACH_BOOSTS)) {
		const at = lines.findIndex((l) => l.includes(`id = "${id}"`));
		assert.ok(at >= 0, id);
		// the row's reward: on the id's line or (a multi-line row) the next lines
		const line = lines.slice(at, at + 4).find((l) => l.includes("boost("));
		assert.ok(line, id);
		const m = line.match(/boost\((\d+|Achievements\.(\w+))\)/);
		assert.equal(m[2] ? named(m[2]) : Number(m[1]), minutes, id);
	}
	assert.equal(Object.keys(ACH_BOOSTS).length, 11); // spec rev 168: Week of Thaws removed (was 12)
	const eco = readFileSync(new URL("../../src/shared/Config/Economy.luau", import.meta.url), "utf8");
	const global = eco.match(/Economy\.ALBUM_GLOBAL = \{([^}]*)\}/)[1];
	assert.deepEqual(
		Object.fromEntries([...global.matchAll(/\[(\d+)\] = (\d+)/g)].map((g) => [g[1], Number(g[2])])),
		Object.fromEntries(Object.entries(ALBUM_RUSH).map(([n, m]) => [n, m])),
	);
	assert.equal(BOOST_MAX_SECONDS, 4 * 3600);
	// a run with the grants earns at least as much as one without, and records when each fired
	const base = simulate(D, geo, 7, F2P, 4 * 3600, {});
	const rushed = simulate(D, geo, 7, F2P, 4 * 3600, { achBoosts: true });
	const extra = rushed.zoneStats.reduce((a, z) => a + z.boostCoins, 0);
	assert.ok(extra >= 0);
	assert.equal(base.zoneStats.reduce((a, z) => a + z.boostCoins, 0), 0);
	assert.equal(Object.keys(base.rushAt).length, 0);
	for (const t of Object.values(rushed.rushAt)) assert.ok(t >= 0);
});

// WTH-02 (R22, AC4): the weather cycle the live model plays in
test("WTH-02 weather cycle: Clear first, 600 s slots, never twice, Aurora only at night, R22 effects", () => {
	const W = geo.weather;
	assert.equal(W.duration, 600);
	assert.equal(W.first, "clear");
	assert.deepEqual(
		Object.fromEntries(W.list.map((w) => [w.id, w.weight])),
		{ clear: 35, snowfall: 25, warmFront: 15, blizzard: 15, aurora: 10, thundershow: 2 },
	);
	const c = newWeatherCycle(W, 7);
	assert.equal(weatherAt(c, 0), "clear");
	assert.equal(weatherAt(c, 599), "clear");
	const counts = {};
	let night = 0;
	for (let k = 0; k < 30000; k++) {
		const id = weatherAt(c, k * 600 + 1);
		if (k > 0) assert.notEqual(id, c.ids[k - 1], "never the same twice");
		if (id === "aurora") assert.ok(weatherSlotNight(W, k), "Aurora Night only in a night slot");
		if (weatherSlotNight(W, k)) night++;
		counts[id] = (counts[id] || 0) + 1;
	}
	assert.equal(night, 10000, "the third slot of every 30-minute day is night");
	for (const id of ["clear", "snowfall", "warmFront", "blizzard", "aurora"]) assert.ok(counts[id] > 1000, id);
	assert.ok(counts.thundershow > 0 && counts.thundershow < counts.aurora, "rare storms");
	assert.ok(counts.clear > counts.snowfall && counts.snowfall > counts.warmFront, "the weights order the shares");
	assert.deepEqual(weatherEffects(W, "blizzard"), { thawSpeed: 0.9, catchCoins: 1.4, variantChance: 1, respawnSeconds: undefined });
	assert.equal(weatherEffects(W, "warmFront").thawSpeed, 1.15);
	assert.equal(weatherEffects(W, "aurora").variantChance, 2);
	assert.equal(weatherEffects(W, "snowfall").respawnSeconds, 4.5);
	assert.equal(W.coinCap, 6);
});

test("WTH-02 the live model pays a catch in its weather and thaws in it; off = no weather", () => {
	const on = [];
	simulate(D, geo, 4321, F2P, 3 * 3600, { trace: on });
	const catches = on.filter((e) => e.kind === "catch");
	assert.ok(catches.some((e) => e.weather === "blizzard") && catches.some((e) => e.weather === "clear"));
	for (const e of catches) assert.ok(typeof e.weather === "string");
	const off = [];
	simulate(D, geo, 4321, F2P, 1800, { trace: off, weather: false });
	for (const e of off.filter((x) => x.kind === "catch")) {
		assert.equal(e.weather, undefined);
		assert.equal(e.reward, Math.floor(e.income * D.thawRewardSeconds));
	}
});

test("SOC-02 rev 110 comets: Starfall never in the ordinary roll; a comet pet is Rare or better, 1 in 10 Starfall", () => {
	// loadData keeps `source` variants (Starfall) out of D.variants (the ordinary roll); rev 122: no
	// variant carries an income
	assert.ok(D.variants.every((v) => v.source === undefined && v.income === undefined));
	assert.deepEqual(
		D.cometVariants.map((v) => `${v.id} ${v.chance} ${v.income}`),
		["starfall 0.1 undefined"],
	);
	assert.equal(geo.comets.shift, 1);
	assert.equal(geo.comets.floor, 2); // Rare
	assert.ok(geo.comets.fall >= 2 && geo.comets.fall <= 3);
	const meta = metaOptions(cat);
	let taken = 0;
	let starfall = 0;
	for (const seed of [11, 12, 13, 14]) {
		const r = simulate(D, geo, seed, F2P, 3 * 3600, { meta, comets: { take: "any" } });
		assert.ok(r.comets.landed >= r.comets.taken && r.comets.taken > 0);
		for (const t of Object.keys(r.comets.byTier)) assert.ok(Number(t) >= 2, `comet tier ${t}`);
		taken += r.comets.taken;
		starfall += r.comets.starfall;
	}
	assert.ok(taken >= 40 && starfall < taken * 0.25);
	// forced Starfall: every comet pet
	const all = simulate(D, geo, 15, F2P, 3600, { meta, comets: { take: "any", starfall: 1 } });
	assert.equal(all.comets.starfall, all.comets.taken);
	// without opts.comets a run has no comet stats (the gate (g) stays comet-free)
	assert.equal(simulate(D, geo, 11, F2P, 1800, { meta }).comets, undefined);
});

test("SOC-02 one comet clock per server and no claim after expiry on the road", () => {
	const meta = metaOptions(cat);
	const period = 240;
	const horizon = 3600;
	const opts = { meta, comets: { take: "any", every: [period, period] } };
	const server = simulateServer(D, geo, 140, 8, F2P, horizon, opts, 0);
	const { claimed, landed, faded, active } = server.comets;
	assert.ok(claimed > 0 && landed <= horizon / period);
	assert.equal(landed, claimed + faded + active);
	assert.equal(claimed, server.players.reduce((n, p) => n + p.comets.taken, 0));
	assert.ok(server.players.every((p) => p.comets.landed === landed));
	// Same live prize and first decision. Give the approach a detour of
	// exactly one second. Arriving on the expiry boundary is too late.
	const first = (distance) => simulate(D, { ...geo, dist: () => distance }, 12, F2P, FTUE_WALK + 2, {
		meta, comets: { take: "any", classes: [D.classes[0].id], every: [FTUE_WALK, FTUE_WALK], fall: 0, fade: 1 },
	}).comets;
	assert.equal(first(0).taken, 1);
	assert.equal(first(15).taken, 1);
	assert.equal(first(16).taken, 0);
	assert.equal(first(32).taken, 0);
});

test("SOC-02 interrupted comet walks remain in the follower travel estimator", () => {
	const meta = metaOptions(cat);
	const trace = [];
	const result = simulateServer(D, geo, 1000, 8, F2P, 3600, { trace, meta, comets: { take: "any" } }, 0);
	const legs = trace.filter((r) => r.kind === "travel");
	assert.ok(trace.some((r) => r.kind === "approach"));
	assert.ok(legs.every((r) => r.penWalk <= r.walk && r.walk <= r.elapsed + 1e-6));
	for (const key of ["walk", "penWalk"]) {
		const scored = legs.reduce((sum, leg) => sum + leg[key], 0);
		const walked = result.players.reduce((sum, player) => sum + player.meta[key], 0);
		assert.ok(Math.abs(scored - walked) < 1e-6, key);
	}
});

test("SOC-02 impact and fade between decisions are counted at the report cutoff", () => {
	const meta = metaOptions(cat);
	const state = (until, config = {}) => simulateServer(D, geo, 1, 8, F2P, until,
		{ meta, comets: { take: "any", ...config } }, 0).comets;
	assert.deepEqual(state(244.599), { landed: 0, claimed: 0, faded: 0, active: 0, falling: 1 });
	assert.deepEqual(state(244.601), { landed: 1, claimed: 0, faded: 0, active: 1, falling: 0 });
	const event = { every: [16, 16], fall: 1, fade: 1 };
	assert.equal(state(17, event).active, 1);
	assert.deepEqual(state(18, event), { landed: 1, claimed: 0, faded: 1, active: 0, falling: 0 });
});

test("SOC-02 joining or attending Core Ice yields before a later comet decision", () => {
	const meta = metaOptions(cat);
	const table = RARITY_ORDER.map((id) => Number(id === "uncommon"));
	for (const attend of [false, true]) {
		const server = newServer(D, 1, meta);
		// Seed 3 reaches the comet at 37.7 s with a grade-blind guided thaw.
		const player = (join, coreIce) => createPlayer(D, { ...geo, dist: () => 0 }, 3, F2P, 500, {
			server, meta, join, coreIce,
			comets: { take: "any", classes: [D.classes[0].id], every: [37, 37], fall: 0, fade: 4 },
		});
		const a = player(0);
		const b = player(attend ? 1 : 26, attend ? {
			first: 17, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table,
		} : undefined);
		a.step();
		assert.equal(a.time, FTUE_WALK);
		a.step();
		assert.ok(a.time > 37 && a.time < 41);
		b.step();
		if (attend) b.step();
		assert.equal(b.time, attend ? 107 : 42);
		a.step();
		assert.equal(a.result().comets.taken, 1);
		assert.equal(server.comets.faded, 0);
	}
});

function coreGalleryRun(seed, found = true) {
	const trace = [];
	const result = simulate(D, geo, seed, F2P, 4000, {
		meta: metaOptions(cat), overheat: overheatModel(D, readOverheatRates(root), "novice"),
		tools: true, achBoosts: true, evolve: true, album: readAlbumRules(root),
		coreIce: { ...CORE_ICE, found }, coreWarmth: CORE_WARMTH,
		comets: { take: "any" }, continueAfterHeater: true, trace,
	});
	return { result, trace };
}

test("an instant Core pet can be the first follower before the first chase", () => {
	const { result, trace } = coreGalleryRun(1103);
	const grant = result.coreIce.events[0];
	const chase = trace.find((e) => e.kind === "catch");
	assert.ok(grant.t < chase.t);
	assert.equal(result.ev.firstPet, grant.t);
	assert.equal(result.ev.secondPet, chase.t);
	assert.equal(chase.follows, false);
	assert.equal(chase.shown, 1);
	assert.equal(result.catches, trace.filter((e) => e.kind === "catch").length);
});

test("the no-discovery Core diagnostic also skips Bestiary rewards until the species is caught", () => {
	const { trace, result } = coreGalleryRun(1002, false);
	const seen = new Set();
	const counts = {};
	const claims = [];
	for (const e of trace) {
		if (e.kind !== "catch" || seen.has(e.sp)) continue;
		seen.add(e.sp);
		const biome = cat.byId.get(e.sp).biome;
		const n = counts[biome] = (counts[biome] || 0) + 1;
		if ([5, 10, 15].includes(n)) claims.push([biome, n]);
	}
	assert.ok(claims.length > 0 && result.coreIce.joined > 0);
	assert.equal(result.found.total, seen.size);
	assert.equal(result.meta.found, seen.size);
	assert.deepEqual(trace.filter((e) => e.kind === "album").map((e) => [e.biome, e.n]), claims);
	assert.ok(!trace.some((e) => e.kind === "album" && result.coreIce.events.some((c) => c.t === e.t)));
});

test("a tenth slot filled on purchase immediately qualifies for Full Gallery", () => {
	const r = simulate(D, geo, 1027, F2P, 7200, {
		meta: metaOptions(cat), album: readAlbumRules(root), achBoosts: true,
	});
	const slots = r.purchases.filter((p) => p.kind === "slot");
	assert.equal(slots.length, 10 - D.slots.free);
	assert.equal(r.rushAt["gen.gallery"], slots.at(-1).t);
});

test("automatic biome claims pay once per distinct tier and only increase exhibit income", () => {
	const album = readAlbumRules(root);
	assert.deepEqual(album, { bonuses: { 5: 0.01, 10: 0.02, 15: 0.07 }, at: 10 });
	assert.throws(() => simulate(D, geo, 21, F2P, 1800, { album }), /species tracking/);
	for (const coinMult of [1, 5.9, 12]) {
		const trace = [];
		// This route reaches the tenth discovery with each multiplier.
		simulate(D, geo, 1000, { ...F2P, coinMult }, 7200, {
			meta: metaOptions(cat, { talents: false, huddles: false }),
			album, trace, weather: false, achBoosts: false,
		});
		const claimed = new Set();
		let cumulative = 0;
		let paid = 0;
		for (const e of trace) {
			if (e.kind === "catch") {
				assert.equal(e.reward, Math.floor(e.income * D.thawRewardSeconds * Math.min(6, coinMult)));
			}
			if (e.kind !== "album") continue;
			const key = e.biome + "/" + e.n;
			assert.ok(!claimed.has(key));
			claimed.add(key);
			cumulative += album.bonuses[e.n];
			assert.equal(e.albumBonus, cumulative);
			assert.equal(e.coinMult, Math.min(coinMult * (1 + cumulative), Math.max(6, coinMult)));
			assert.ok(e.coinMult * e.actMult <= Math.max(6, coinMult));
			const base = D.zones.find((z) => z.id === e.biome).income;
			const coins = Math.floor(Math.max(e.rate * D.bestiary.milestoneIncomeSeconds, D.bestiary.milestoneMinBase * base));
			assert.equal(e.credited, e.n === album.at ? coins : 0);
			if (e.credited > 0) paid++;
		}
		assert.ok(paid > 0);
	}
});

test("the album split isolates a one-time payout from a persistent exhibit boost", () => {
	const rules = readAlbumRules(root);
	const milestones = (album) => {
		const trace = [];
		simulate(D, geo, 21, F2P, 7200, {
			meta: metaOptions(cat, { talents: false, huddles: false }),
			album, trace, weather: false, achBoosts: false,
		});
		return trace.filter((e) => e.kind === "album");
	};
	const payout = milestones({ at: rules.at, bonuses: { [rules.at]: 0 } });
	assert.ok(payout.length && payout.every((e) => e.n === rules.at && e.credited > 0 && e.coinMult === 1));
	const rate = milestones({ ...rules, at: null });
	assert.ok(rate.some((e) => e.n === rules.at));
	assert.ok(rate.every((e) => e.credited === 0 && e.coinMult > 1));
});

test("collector peaks stop at the measurement cutoff within a walk, trace or boost", () => {
	const meta = metaOptions(cat);
	for (const end of [60, 900, 3600, 7300]) {
		const short = simulate(D, geo, 21, F2P, end, { meta, achBoosts: true, continueAfterHeater: true });
		const longer = simulate(D, geo, 21, F2P, end + 120, { meta, achBoosts: true, peakUntil: end });
		assert.ok(short.peakStored > 0);
		assert.ok(Math.abs(longer.peakStored - short.peakStored) < 1e-6,
			`cutoff ${end}s expected ${short.peakStored}, got ${longer.peakStored}`);
		assert.equal(longer.final.peak, short.final.peak);
	}
});

test("horizon before the first catch cannot include a later grant", () => {
	const r = simulate(D, geo, 21, F2P, 1, { meta: metaOptions(cat), continueAfterHeater: true });
	assert.deepEqual(r.atHorizon, { coins: 0, stored: 0, merges: {}, comets: 0, joined: 0 });
});

test("Core grant pays its share and the instant catch separately, respecting remaining wallet space", () => {
	const table = RARITY_ORDER.map((id) => Number(id === "uncommon"));
	const coreIce = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table };
	const play = (cfg, maxCoins = geo.maxCoins) =>
		simulate(D, { ...geo, maxCoins }, 21, F2P, 3600, { coreIce: cfg, weather: false }).coreIce;
	const full = play(coreIce);
	assert.ok(full.joined > 0 && full.petCoins > 0);
	assert.equal(full.petCoins, full.events.reduce((sum, e) => sum + Math.floor(e.income * D.thawRewardSeconds), 0));
	for (const e of full.events) assert.equal(e.petCoins, Math.floor(e.income * D.thawRewardSeconds));
	assert.equal(play({ ...coreIce, pet: false }).petCoins, 0);
	assert.equal(play({ ...coreIce, coins: false }).petCoins, 0);
	const limited = play(coreIce, 100);
	assert.ok(limited.joined > 0);
	for (const e of limited.events) assert.ok(e.coins + e.petCoins <= 100);
	assert.equal(limited.petCoins, 0);
});

test("a late arrival or expired Core trace gives no reward and no Warmth", () => {
	const table = RARITY_ORDER.map((id) => Number(id === "uncommon"));
	const event = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table };
	for (const cutoff of [{ fade: 0.01 }, { limit: 90 }]) {
		const trace = [];
		const coreIce = { ...event, ...cutoff };
		const coreWarmth = { ...event, warm: 300, mult: 1.2 };
		const r = simulate(D, geo, 21, F2P, 3600, { meta: metaOptions(cat), trace, coreIce, coreWarmth });
		assert.equal(r.coreIce.joined, 0);
		assert.equal(r.coreIce.coins, 0);
		assert.ok(trace.some((e) => e.kind === "thawStart"));
		assert.ok(!trace.some((e) => e.coreWarmth > 1));
	}
});

test("a Core trace still in progress at the cutoff cannot count its reward", () => {
	const coreIce = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200,
		table: RARITY_ORDER.map((id) => Number(id === "uncommon")) };
	const opts = { meta: metaOptions(cat), continueAfterHeater: true, coreIce };
	const full = simulate(D, geo, 21, F2P, 3600, opts);
	const r = simulate(D, geo, 21, F2P, full.coreIce.events[0].t - 1, opts);
	assert.equal(r.coreIce.joined, 1);
	assert.equal(r.atHorizon.joined, 0);
});

test("Core rewards use steady income including Rush without multiplying the minimum", () => {
	const table = RARITY_ORDER.map((id) => Number(id === "uncommon"));
	const coreIce = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table };
	const r = simulate(D, geo, 1, F2P, 7200, { meta: metaOptions(cat), coreIce, achBoosts: true });
	const firstRush = r.rushAt["gen.gallery"];
	const boosted = r.coreIce.events.find((e) => e.t >= firstRush && e.t < firstRush + ACH_BOOSTS["gen.gallery"] * 60);
	assert.ok(boosted?.baseRate > 0);
	assert.equal(boosted.ips, 2 * boosted.baseRate);
	assert.ok(r.coreIce.events.some((e) => e.baseRate > 0 && e.ips === e.baseRate));
	for (const e of r.coreIce.events) {
		assert.ok(e.ips === e.baseRate || e.ips === 2 * e.baseRate);
		assert.equal(e.coins, Math.floor(Math.max(180 * e.ips, D.zones[e.zone].income * 200)));
	}
});

test("Core Warmth starts at the actual reward and never on a skipped rise", () => {
	const trace = [];
	const table = RARITY_ORDER.map((id) => Number(id === "uncommon"));
	const coreIce = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table, attend: 3 };
	const coreWarmth = { first: 300, every: 900, event: 90, warm: 300, mult: 1.2 };
	const r = simulate(D, geo, 21, F2P, 7200, { meta: metaOptions(cat), trace, coreIce, coreWarmth });
	const starts = trace.filter((e) => e.kind === "thawStart");
	assert.ok(r.coreIce.events.length >= 2);
	assert.ok(starts.some((e) => e.coreWarmth === 1.2));
	assert.ok(starts.some((e) => e.coreWarmth === 1));
	for (const start of starts) {
		const earned = r.coreIce.events.some((e) => start.t >= e.t && start.t < e.t + coreWarmth.warm);
		assert.equal(start.coreWarmth, earned ? coreWarmth.mult : 1, `at ${start.t}s`);
	}
});

test("COR-03 rev 156 Core Ice rewards: one per rise joined, table tiers of the best zone, never a follower", () => {
	const meta = metaOptions(cat);
	const table = RARITY_ORDER.map((id) => ({ uncommon: 52, rare: 37, epic: 10.5, legendary: 0.5 })[id] || 0);
	const CI = { first: 300, every: 900, event: 90, incomeSeconds: 180, minBases: 200, table };
	let joined = 0;
	for (const seed of [21, 22, 23]) {
		const hours = 3;
		const r = simulate(D, geo, seed, F2P, hours * 3600, { meta, coreIce: CI });
		// at most one reward per rise of the clock the player was in (the cooldown equals the clock)
		assert.ok(r.coreIce.joined >= 1 && r.coreIce.joined <= (r.final.t / 900) + 1, `joined ${r.coreIce.joined}`);
		for (const t of Object.keys(r.coreIce.byTier)) assert.ok(table[Number(t)] > 0, `core tier ${t}`);
		let last = -Infinity;
		for (const e of r.coreIce.events) {
			// the cooldown runs on the rises (CoreIceLogic.ready): a stayer's are one clock apart
			assert.ok(e.rise - last >= 900, "two rewards inside one cooldown");
			last = e.rise;
			assert.ok(e.coins >= 200 * D.zones[e.zone].income - 1e-6, "the Coin floor");
		}
		// a reward pet never takes the first-catch follower's place
		assert.ok(r.meta.followers.every((sp) => sp !== undefined));
		joined += r.coreIce.joined;
	}
	assert.ok(joined >= 30, `joined ${joined}`);
	// one in three
	const third = simulate(D, geo, 21, F2P, 3 * 3600, { meta, coreIce: { ...CI, attend: 3 } });
	assert.ok(third.coreIce.joined <= Math.ceil(simulate(D, geo, 21, F2P, 3 * 3600, { meta, coreIce: CI }).coreIce.joined / 3) + 1);
	// Coins only: no pet changes hands
	const coinsOnly = simulate(D, geo, 21, F2P, 3600, { meta, coreIce: { ...CI, pet: false } });
	assert.ok(coinsOnly.coreIce.coins > 0);
	// without opts.coreIce a run has no Core Ice stats (the gate (g) stays without them)
	assert.equal(simulate(D, geo, 21, F2P, 1800, { meta }).coreIce, undefined);
});

test("rev 150 catalogue: Pets.CONDITIONS read from the Luau config (night, Aurora Night, the inner part)", () => {
	const c = cat.conditions;
	assert.ok(c instanceof Map);
	assert.deepEqual(c.get("pine_bat"), { time: "night" });
	assert.deepEqual(c.get("aurora_reindeer"), { weather: "aurora" });
	assert.deepEqual(c.get("radiant_sentinel"), { area: "inner" });
	for (const id of c.keys()) assert.ok(cat.byId.has(id), `${id} is a species`);
	assert.equal([...c.values()].filter((x) => x.area === "inner").length, 4);
});

test("rev 150 zone gate: a zone opens only with its species count found; the counts never need a conditioned or Epic+ species", () => {
	const meta = metaOptions(cat);
	for (let i = 1; i < D.zones.length; i++) {
		const need = D.zoneGate.need[D.zones[i].id];
		const plain = cat.species.filter((s) => s.biome === D.zones[i - 1].id && s.rarity <= 2 && !cat.conditions.has(s.id)).length;
		assert.ok(Number.isInteger(need) && need >= 1 && need <= plain, `${D.zones[i].id}: ${need} of ${plain}`);
	}
	for (let seed = 2000; seed < 2004; seed++) {
		const trace = [];
		const r = simulate(D, geo, seed, F2P, 4 * 3600, { meta, trace });
		for (let k = 2; k <= D.zones.length; k++) {
			if (r.ev[`zone${k}`] === undefined) continue;
			assert.ok(r.ev[`gate${k}`] !== undefined && r.ev[`gate${k}`] <= r.ev[`zone${k}`], `seed ${seed}: zone ${k} before its gate`);
			assert.ok(r.found.at[k - 2].length >= D.zoneGate.need[D.zones[k - 1].id]);
		}
		// species conditions: no inner-only species is ever caught in the modelled fields
		for (const e of trace.filter((x) => x.kind === "catch")) {
			const cond = cat.conditions.get(e.sp);
			assert.ok(!cond || !cond.area, `seed ${seed}: ${e.sp} caught outside its area`);
		}
	}
	// off: no gate marks, the old Coins-only rule
	const off = simulate(D, geo, 2000, F2P, 3600, { meta, zoneGate: false });
	assert.equal(off.ev.gate2, undefined);
});

test("rev 150 active play: x mult for the window after a catch, from Amber; nothing at the x6 coin cap; off = rev 149", () => {
	const meta = metaOptions(cat);
	assert.deepEqual({ mult: D.activity.mult, window: D.activity.window, from: D.activity.from }, { mult: 1.25, window: 180, from: "amber" });
	const on = simulate(D, geo, 2100, F2P, 2 * 3600, { meta });
	const off = simulate(D, geo, 2100, F2P, 2 * 3600, { meta, activity: false });
	assert.ok(on.activity.coins > 0 && on.activity.seconds > 0);
	assert.equal(off.activity.coins, 0);
	assert.ok(on.ev.zone2 !== undefined);
	// the G4 stress profile (x12 = the x6 cap x Income Rush) has no room under the cap
	const capped = simulate(D, geo, 2100, { coinMult: 12, thawSpeed: 2 / 0.6, slots: 4 }, 3600, { meta, incomeAtCap: true });
	assert.equal(capped.activity.coins, 0);
});

test("G4 Income Rush never doubles the capped catch payout, including with weather disabled", () => {
	for (const weather of [false, true]) {
		const trace = [];
		simulate(D, geo, 2100, { ...F2P, coinMult: 12 }, 300, { trace, weather });
		const caught = trace.filter((e) => e.kind === "catch" && e.income > 0);
		assert.ok(caught.length > 0);
		for (const e of caught) assert.equal(e.reward, Math.floor(e.income * D.thawRewardSeconds * geo.weather.coinCap));
	}
});

test("rev 161 crack-shape effort: opts.effort scales a class's thaw work; 1 everywhere = no option", () => {
	const meta = metaOptions(cat);
	const ones = Object.fromEntries(D.classes.map((c) => [c.id, 1]));
	const base = simulate(D, geo, 2200, F2P, 1800, { meta });
	const same = simulate(D, geo, 2200, F2P, 1800, { meta, effort: ones });
	assert.deepEqual(same.ev, base.ev, "x1 for every class changes nothing");
	assert.equal(same.catches, base.catches);
	// Twice the work on every class, over 24 seeds. Per seed: fewer catches in the same time, and the
	// milestones only catches decide (first and second pet, the zone 2 species gate) never sooner.
	// The zone 2 unlock itself is a purchase-order outcome, so it is checked on the seeds' mean, not per
	// seed (closing fix 2026-12-10): the modelled player buys whatever its wallet affords first, so a
	// faster player often buys heater 3 from its wallet before wallet + collector reach the zone price,
	// and a slower one, whose Coins come more from the collector, buys the zone first. Before spec rev
	// 170 10 of seeds 2200-2239 already had zone 2 sooner with twice the work (9 at 9bb8cad); rev 170's
	// Spark weights moved seed 2200, the one seed this test used, into that set. On the mean, zone 2
	// comes later (24-seed windows from 2200, 2224, 2248, 3000: +38, +21, +33, +11 s).
	const twice = Object.fromEntries(D.classes.map((c) => [c.id, 2]));
	let baseSum = 0;
	let slowSum = 0;
	const SEEDS = 24;
	for (let seed = 2200; seed < 2200 + SEEDS; seed++) {
		const b = seed === 2200 ? base : simulate(D, geo, seed, F2P, 1800, { meta });
		const slow = simulate(D, geo, seed, F2P, 1800, { meta, effort: twice });
		assert.ok(slow.catches < b.catches, `seed ${seed}: catches ${slow.catches} vs ${b.catches}`);
		for (const k of ["firstPet", "secondPet", "gate2"]) {
			assert.ok(b.ev[k] !== undefined, `seed ${seed}: base reaches ${k}`);
			assert.ok(slow.ev[k] >= b.ev[k], `seed ${seed}: ${k} no sooner with twice the thaw work (${slow.ev[k]} vs ${b.ev[k]})`);
		}
		assert.ok(b.ev.zone2 !== undefined && slow.ev.zone2 !== undefined, `seed ${seed}: both unlock zone 2 in 30 min`);
		baseSum += b.ev.zone2;
		slowSum += slow.ev.zone2;
	}
	assert.ok(slowSum > baseSum, `zone 2 later on the mean with twice the thaw work (${slowSum / SEEDS} vs ${baseSum / SEEDS} s)`);
});
