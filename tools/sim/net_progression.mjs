// Compare the actual equipment of the economy bot to the zone target.
// Run with node tools/sim/net_progression.mjs [--paired] [--combined] from the repository root.
// Ring seconds assume a Common runner, uninterrupted contact and no bonuses.
import { contactSeconds, catchFactor, loadData, metaOptions, overheatModel, readAlbumRules, readGeometry, readOverheatRates, simulate, zoneRing } from "./economy_model.mjs";
import { readCatalog } from "./petmeta_catalog.mjs";
import { CORE_ICE, CORE_WARMTH } from "./core_event_options.mjs";

const root = process.cwd();
const D = loadData(root);
const geometry = readGeometry(root);
const profile = { name: "Free to play", coinMult: 1, thawSpeed: 1, slots: 0 };
const options = {
	meta: metaOptions(readCatalog(root)),
	overheat: overheatModel(D, readOverheatRates(root), "novice"),
	achBoosts: true,
	tools: true,
	peakUntil: 14 * 3600,
};
const zones = D.zones.map(() => []);
const at20 = [];
const forge = D.zones.find((zone) => zone.id === "forge");
const mid = (D.rarities[0].catch[0] + D.rarities[0].catch[1]) / 2;

// Counterfactuals reuse the current unlock prices, species and bonuses.
// They isolate selected old parameters and cannot recreate a historical release.
const baseline = structuredClone(D);
baseline.catch.fullLead = Infinity;
baseline.zones.forEach((z, i) => { z.income = 10 ** i; });
const oldRates = [1, 1.5, 3, 45, 150, 410, 1100, 3400, 12000];
baseline.rarities.forEach((r, i) => { r.income = oldRates[i]; });

function sample(zone, boots, net) {
	const base = zoneRing(D, zone, mid);
	return { boots, net, seconds: contactSeconds(D, base * catchFactor(D, zone, boots, net)), undamped: base * catchFactor(baseline, zone, boots, net) };
}

// Hold the meter rules and measured paths constant. Isolate the row change
// from the preceding Net and income change.
const previous = structuredClone(D);
previous.tool.steps = { cooling: 0.05, capacity: 0.1 };
baseline.tool.steps = previous.tool.steps;
const routes = [];
const overheatTotals = [previous, D].map(() => D.zones.map(() => ({ failures: 0, attempts: 0 })));
const paired = process.argv.includes("--paired");
const combined = process.argv.includes("--combined");
if (combined) {
	Object.assign(options, { album: readAlbumRules(root), coreIce: CORE_ICE, coreWarmth: CORE_WARMTH, evolve: true, mergeSeconds: 3 });
}
console.log("Current progression | 200 starts |", combined ? "Core + merges + album" : "standard");
for (let seed = 1000; seed < 1200; seed++) {
	const run = simulate(D, geometry, seed, profile, 20 * 3600, options);
	if (paired) {
		const oldCurve = simulate(baseline, geometry, seed, profile, 20 * 3600, options);
		const oldRows = simulate(previous, geometry, seed, profile, 20 * 3600, options);
		routes.push([oldCurve.ev, oldRows.ev, run.ev]);
		[oldRows, run].forEach((result, arm) => {
			result.zoneStats.forEach((z, i) => {
				overheatTotals[arm][i].failures += z.overheats;
				overheatTotals[arm][i].attempts += z.attempts;
			});
		});
	}
	let boots = 0, net = 0;
	zones[0].push(sample(D.zones[0], boots, net));
	for (const p of run.purchases) {
		if (p.kind === "boots") boots++;
		if (p.kind === "net") {
			net++;
			if (net === 20) at20.push({ ...sample(forge, boots, net), zone: p.zone });
		}
		if (p.sink === "Zone") zones[p.zone - 1].push(sample(D.zones[p.zone - 1], boots, net));
	}
	if (boots !== run.final.boots || net !== run.final.net) throw new Error("Equipment history mismatch");
}

function print(label, rows) {
	if (!rows.length) throw new Error("No samples for " + label);
	function quantile(key, p = 0.5) {
		const sorted = rows.map((r) => r[key]).sort((a, b) => a - b);
		return sorted[Math.floor(p * (sorted.length - 1))];
	}
	console.log(label, rows.length, quantile("net"), quantile("boots"), ...[0.1, 0.5, 0.9].map((p) => quantile("seconds", p).toFixed(2)), quantile("undamped").toFixed(2));
}
console.log("Zone at unlock | samples | Net | Speed | Common fill seconds P10 P50 P90 | undamped lead P50 at same equipment");
zones.forEach((rows, i) => print(D.zones[i].id, rows));
print("Forge at Net 20 purchase", at20);
console.log("Highest zone at Net 20 purchase", D.zones.map((z, i) => [z.id, at20.filter((r) => r.zone === i + 1).length]));

if (paired) {
	console.log("Zone | median unlock minutes, full run | old income + undamped lead + old tools | old tools | current");
	for (let i = 1; i < D.zones.length; i++) {
		const medians = [0, 1, 2].map((arm) => {
			const times = routes.map((r) => r[arm][`zone${i + 1}`] ?? Infinity).sort((a, b) => a - b);
			return (times[Math.floor(0.5 * (times.length - 1))] / 60).toFixed(2);
		});
		console.log(D.zones[i].id, ...medians);
	}
	console.log("Zone | overheats per 100 attempts | old tools | current");
	for (const [i, z] of D.zones.entries()) {
		console.log(z.id, ...overheatTotals.map(arm => {
			const { failures, attempts } = arm[i];
			return attempts ? (100 * failures / attempts).toFixed(2) : "-";
		}));
	}
}
