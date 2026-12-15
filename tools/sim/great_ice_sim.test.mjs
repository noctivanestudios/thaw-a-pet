// Great Ice length at the reference pace (spec rev 156, owner answer 3; SCAR-06-AC9) and hopping
// (rev 147): `node --test tools/sim/`.
import { test } from "node:test";
import assert from "node:assert/strict";
import { HAND, STRENGTH, TARGET, TYPICAL, check, eventRun, hopTable, lengthOf, lines, work } from "./great_ice_sim.mjs";

test("SCAR-06-AC9 the strengths are read from the game's config", () => {
	const g = STRENGTH.great;
	assert.deepEqual([g.w1, g.exp, g.plus, g.lo, g.hi, g.layers], [165, 0.9, 4, 8, 20, 3]);
	const c = STRENGTH.core;
	assert.deepEqual([c.w1, c.exp, c.plus, c.lo, c.hi, c.layers], [75, 0.85, 3, 7, 19, 3]);
	assert.equal(lines(1, g), 8);
	assert.equal(lines(8, g), 12);
	assert.ok(Math.abs(work(4, g) - 165 * 4 ** 0.9) < 1e-9);
});

test("SCAR-06-AC9 every typical group's Great Ice lasts 3-4 min (median, no Twin Beam)", () => {
	const c = check({ events: 120 });
	assert.deepEqual(c.fails, []);
	for (const r of c.rows) assert.ok(r.median >= TARGET[0] && r.median <= TARGET[1], `n ${r.n} ${r.median}`);
	assert.deepEqual(c.rows.map((r) => r.n), TYPICAL);
	// rev 147's 180 left a solo player at the 240 s edge
	const solo180 = lengthOf({ ...STRENGTH.great, w1: 180 }, 1, { events: 120 });
	assert.ok(solo180.median > 230, `solo at 180: ${solo180.median}`);
});

test("SCAR-06-AC9 the model: one tracer per line, legacy rise comparison, Twin Beam about halves a solo run", () => {
	const s = STRENGTH.great;
	const solo = lengthOf(s, 1, { events: 80 });
	const twin = lengthOf(s, 1, { twins: 1, events: 80 });
	assert.ok(twin.median < 0.6 * solo.median && twin.median > 0.4 * solo.median, `${twin.median} vs ${solo.median}`);
	assert.equal(eventRun({ s, n: 16, seed: 3, legacyRise: true }).lines, 20);
	// Original comparison with the old cap. 16 players on 10 lines: at most 10 melt a layer, so the next layers are set for 10
	const r = eventRun({ s: { ...s, hi: 10 }, n: 16, seed: 3, legacyRise: true });
	assert.equal(r.lines, 10);
	assert.equal(r.ns[0], 16);
	assert.ok(r.ns[1] <= 10 && r.ns[2] <= 10);
	// a solo player's beam is its work at its own hand pace (0.75-0.95 of the closing pace)
	const one = eventRun({ s, n: 1, seed: 5 });
	assert.ok(one.beam[0] >= s.w1 / 0.95 - 1 && one.beam[0] <= s.w1 / 0.75 + 1, `${one.beam[0]}`);
});

test("rev 147 hopping: a hopper after each event gains little, a blind hopper loses", () => {
	const rows = hopTable(2000);
	const rev147 = rows.filter((r) => r.rule.startsWith("rev 147"));
	const after = rev147.find((r) => r.strategy === "afterEvent");
	const blind = rev147.find((r) => r.strategy === "blind");
	assert.ok(after.vsStay > -0.1, `after-event hop ${after.vsStay}`);
	assert.ok(blind.vsStay > 2, `blind hop ${blind.vsStay}`);
});

test("Shared ice starts solo and samples work during a layer, including delayed players", () => {
	for (const s of Object.values(STRENGTH)) {
		const event = eventRun({ s, n: 4, arrivals: [8, 8, 8, 22], seed: 12 });
		assert.equal(event.lines, lines(1, s));
		assert.equal(event.ns[0], 1);
		assert.ok(Math.abs(event.samples[0].t - event.first - 4) < 1e-6);
		assert.equal(event.samples[0].workers, 3);
		assert.ok(event.samples.filter((v) => v.t <= 22).every((v) => v.workers <= 3));
		assert.ok(event.samples.some((v) => v.workers === 4));
		assert.equal(event.expired, false);
		const twin = eventRun({ s, n: 1, twins: 1 });
		assert.ok(twin.samples.every((v) => v.workers === 1));
	}
});

test("Shared ice uses the idle limit only until the first actual melt", () => {
	for (const s of Object.values(STRENGTH)) {
		const idle = eventRun({ s, n: 1, arrivals: [s.idle + 1] });
		assert.equal(idle.expired, true);
		assert.equal(idle.first, null);
		const still = eventRun({ s, n: 1, arrivals: [0], hand: { ...HAND, pace: [0, 0] } });
		assert.equal(still.first, null);
		assert.equal(still.expired, true);
		assert.ok(Math.abs(still.seconds - s.idle) < 0.001);
		const late = eventRun({ s, n: 1, arrivals: [s.idle - 1] });
		assert.equal(late.expired, false);
		assert.ok(late.seconds > s.idle);
		const timeout = eventRun({ s: { ...s, limit: 6 }, n: 2, arrivals: [3, 7] });
		assert.equal(timeout.expired, true);
		assert.ok(Math.abs(timeout.seconds - timeout.first - 6) < 1e-6);
	}
});

test("Core expiry during a layer burst stops the clock inside the burst", () => {
	const r = eventRun({ s: { ...STRENGTH.core, limit: 33 }, n: 1, seed: 1, arrivals: [0] });
	assert.equal(r.expired, true);
	assert.ok(Math.abs(r.seconds - r.first - 33) < 1e-6);
});
