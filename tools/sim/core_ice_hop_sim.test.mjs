// Core Ice server hopping (spec rev 156, COR-03-AC4): `node --test tools/sim/`.
import { test } from "node:test";
import assert from "node:assert/strict";
import { CLOCK, STRATEGIES, check, ready, run } from "./core_ice_hop_sim.mjs";

test("COR-03-AC4 the clock and cooldown read from CoreIceLogic: a stayer is never refused", () => {
	assert.equal(CLOCK.every, 900);
	assert.equal(CLOCK.first, 300);
	assert.equal(CLOCK.cooldown, CLOCK.every);
	assert.ok(CLOCK.grace > 0 && CLOCK.grace < 60);
	assert.equal(ready(0, 1000), true);
	assert.equal(ready(1000, 1000), false);
	assert.equal(ready(1000, 1000 + CLOCK.cooldown - CLOCK.grace), true);
	const stay = run("stay", { hours: 10, cooldown: true });
	assert.equal(stay.refused, 0);
	assert.equal(stay.perHour, 4);
});

test("COR-03-AC4 without the cooldown hopping pays; with it no strategy beats staying", () => {
	for (const seed of [1, 2, 3, 156]) {
		const opts = { hours: 10, seed };
		assert.ok(run("hop", { ...opts, cooldown: false }).perHour > 10);
		assert.ok(run("fresh", { ...opts, cooldown: false }).perHour > 6);
		const stay = run("stay", { ...opts, cooldown: true }).perHour;
		for (const s of STRATEGIES) {
			const r = run(s, { ...opts, cooldown: true });
			assert.ok(r.perHour <= stay + 0.1, `${s} ${r.perHour}/h vs stay ${stay}/h`);
		}
		assert.deepEqual(check(opts).fails, []);
	}
});
