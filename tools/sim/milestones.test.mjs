import { test } from "node:test";
import assert from "node:assert/strict";
import { milestoneTimes, rareCatchSummary } from "./milestones.mjs";

test("rare waits include unsuccessful runs and zone 8 counts only those who reached it", () => {
	const rows = [{ firstLegendary: 8, zone8: 10 }, { zone8: 7 }, { firstLegendary: 9, zone8: 6 }, {}, { firstLegendary: 12 }].map((ev) => ({ ev }));
	assert.deepEqual(rareCatchSummary(rows), { caught: 3, reached: 3, without: 2, p50: 12, p90: Infinity, p99: Infinity });
	assert.deepEqual(milestoneTimes(rows, "zone8"), [10, 7, 6, Infinity, Infinity]);
	assert.equal(rows[1].ev.firstLegendary, undefined);
});

test("right tail, ties and missing catches", () => {
	const rows = Array.from({length: 101}, (_, i) => ({ ev: { firstLegendary: i, zone8: i } }));
	assert.deepEqual(rareCatchSummary(rows), { caught: 101, reached: 101, without: 0, p50: 50, p90: 90, p99: 99 });
	assert.equal(rareCatchSummary([{ ev: {} }]).p50, Infinity);
	assert.equal(rareCatchSummary([]).p50, undefined);
});
