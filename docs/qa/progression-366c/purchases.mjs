// Paired unlocks. Same free route as biome_pacing's combined arm, no overrides.
import assert from "node:assert/strict";
import { catchFactor, contactSeconds, loadData, metaOptions, overheatModel, readAlbumRules, readGeometry, readOverheatRates, simulate, zoneRing } from "../../../tools/sim/economy_model.mjs";
import { readCatalog } from "../../../tools/sim/petmeta_catalog.mjs";
import { CORE_ICE, CORE_WARMTH } from "../../../tools/sim/core_event_options.mjs";

const root = process.cwd();
const d = loadData(root);
const geometry = readGeometry(root);
const profile = { coinMult: 1, slots: 0, thawSpeed: 1 };
const options = {
	meta: metaOptions(readCatalog(root)), overheat: overheatModel(d, readOverheatRates(root), "novice"),
	tools: true, achBoosts: true, stopAtZone: d.zones.length,
	album: readAlbumRules(root), coreIce: CORE_ICE, coreWarmth: CORE_WARMTH, evolve: true, mergeSeconds: 3,
};
const horizon = 14 * 3600;
const mid = (d.rarities[0].catch[0] + d.rarities[0].catch[1]) / 2;
const rows = d.zones.map(() => []);
const gaps = d.zones.map(() => []);
const at20 = {};
const runs = 800;
for (let seed = 8200; seed < 8200 + runs; seed++) {
	const run = simulate(d, geometry, seed, profile, horizon, options);
	// Like economy_sim.longestWaits, count only complete purchase intervals.
	// This arm ends at the last unlock, so it cannot measure Scar purchases.
	const longest = [];
	for (let i=1; i<run.purchases.length; i++) {
		const a=run.purchases[i-1], b=run.purchases[i];
		if (b.t > horizon) break;
		longest[a.zone-1] = Math.max(longest[a.zone-1] ?? 0, b.t-a.t);
	}
	longest.forEach((seconds,i)=>gaps[i].push(seconds/60));
	let speed = 0, net = 0, previous, index = 0;
	for (const p of run.purchases) {
		if (p.kind === "boots") speed++;
		if (p.kind === "net" && ++net === 20) {
			const z = d.zones[p.zone - 1].id;
			at20[z] = (at20[z] ?? 0) + 1;
		}
		if (p.sink !== "Zone") continue;
		assert.equal(++index, p.zone - 1);
		const z = d.zones[index];
		const t = run.ev["zone" + p.zone];
		assert.ok(t <= horizon);
		const seconds = contactSeconds(d, zoneRing(d, z, mid) * catchFactor(d, z, speed, net));
		rows[index].push({ seed, minutes: t / 60, speed, net, seconds, delta: seconds - previous });
		previous = seconds;
	}
	assert.equal(run.final.boots, speed);
	assert.equal(run.final.net, net);
}
function median(values) {
	return values.sort((a,b)=>a-b)[Math.floor((values.length - 1) / 2)];
}
function unlocks(list, first, n) {
	const times = list.filter(v=>v.seed >= first && v.seed < first + n).map(v=>v.minutes);
	while (times.length < n) times.push(Infinity);
	return median(times).toFixed(1);
}
console.log("Net 20 purchase zones", at20);
console.log("zone | arrived | median minutes | four 200-seed medians | Net | Speed | contact | shorter than previous | gain >=1.1s");
for (let i = 4; i < rows.length; i++) {
	const group = rows[i];
	assert.ok(group.every(v=>Number.isFinite(v.delta)));
	const med = key => median(group.map(v=>v[key]));
	console.log(d.zones[i].id, group.length, unlocks(group,8200,runs),
		[8200,8400,8600,8800].map(first=>unlocks(group,first,200)).join("/"),
		med("net"), med("speed"), med("seconds").toFixed(3),
		group.filter(v=>v.delta<0).length, group.filter(v=>v.delta>=1.1).length);
	if (i < rows.length-1) console.log("Median longest completed purchase gap, min", median(gaps[i]).toFixed(1), "runs", gaps[i].length);
}
