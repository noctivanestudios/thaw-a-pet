// Compare the .30/.30/.42 trial to the real shared Luau calculation, in memory only.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { catchFactor, contactSeconds, loadData, zoneRing } from "../../../tools/sim/economy_model.mjs";
const d = loadData(process.cwd());
d.catch.extraLeadByZone = { grotto: 0.30, polar: 0.30, sanctum: 0.42 };
const output = execFileSync("lune", ["run", "docs/qa/progression-367d/steps.luau", "pair-json"], { maxBuffer: 2 ** 21 });
const actual = JSON.parse(output.toString());
const mid = (d.rarities[0].catch[0] + d.rarities[0].catch[1]) / 2;
let n = 0, worst = 0;
for (const zone of d.zones) {
	for (let speed = 0; speed <= d.boots.maxLevel; speed++) {
		for (let net = 0; net <= d.net.maxLevel; net++) {
			for (const boost of [1, 2.4]) {
				const expected = contactSeconds(d, zoneRing(d, zone, mid) * catchFactor(d, zone, speed, net) / boost);
				const delta = Math.abs(expected - actual[n++]);
				assert.ok(delta < 1e-10, [zone.id, speed, net, boost, delta].join("/"));
				worst = Math.max(worst, delta);
			}
		}
	}
}
assert.equal(n, actual.length);
console.log("Common runner comparisons", n, "largest absolute error in seconds", worst);
