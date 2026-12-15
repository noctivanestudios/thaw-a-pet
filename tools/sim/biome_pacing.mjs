// Compare free progression with and without stacking Bestiary claims, Core and evolution.
// node tools/sim/biome_pacing.mjs [runs] [first seed] [Pine,Forge,Grotto,Polar base income] [--perfect-contact] [--sources|--album-split]
// Optional --unlocks=Forge,Grotto,Polar,Sanctuary, --star=1.9 or --bonus=1,2,7 (percent, same total).
// All overrides live only in memory.
// The standard gate is economy_sim.mjs --check.
import { fileURLToPath } from "node:url";
import { loadData, metaOptions, overheatModel, rarityCrossovers, readAlbumRules, readGeometry, readOverheatRates, simulate } from "./economy_model.mjs";
import { readCatalog } from "./petmeta_catalog.mjs";
import { CORE_ICE, CORE_WARMTH } from "./core_event_options.mjs";

const root = fileURLToPath(new URL("../../", import.meta.url));
const args = process.argv.slice(2);
function takeOption(name) {
	const i = args.findIndex((s) => s.startsWith(name + "="));
	return i < 0 ? undefined : args.splice(i, 1)[0].slice(name.length + 1);
}
const prices = takeOption("--unlocks");
const star = takeOption("--star");
const bonus = takeOption("--bonus");
const perfectContact = args.includes("--perfect-contact");
if (perfectContact) {
	args.splice(args.indexOf("--perfect-contact"), 1);
	console.log("Continuous contact | Wide Net and Steady give no fill speed");
}
const sources = args.at(-1) === "--sources";
const split = args.at(-1) === "--album-split";
if (sources || split) args.pop();
const [n = "200", start = "1000", override, ...extra] = args;
const runs = Number(n), first = Number(start);
if (extra.length || !Number.isSafeInteger(runs) || runs < 1 || !Number.isSafeInteger(first) || first < 0 || !Number.isSafeInteger(first + runs)) {
	throw new Error("Expected a positive run count, nonnegative first seed and optional comma-separated incomes");
}
const D = loadData(root);
if (star !== undefined) {
	const step = Number(star);
	if (!Number.isFinite(step) || step < 1 || step > D.evolution.inputs) throw new Error("Invalid star multiplier");
	D.evolution.incomePerStar = step;
	console.log("Trial star multiplier", step);
}
if (prices !== undefined) {
	const ids = ["forge", "grotto", "polar", "sanctum"];
	const amounts = prices.split(",").map(Number);
	if (amounts.length !== ids.length || amounts.some((v) => !Number.isSafeInteger(v) || v <= 0)) {
		throw new Error("Expected four positive integer unlock costs in order from Forge through Sanctuary");
	}
	ids.forEach((id, i) => { D.zones.find((z) => z.id === id).unlock = amounts[i]; });
	if (D.zones.some((z, i) => i > 0 && z.unlock <= D.zones[i - 1].unlock)) throw new Error("Unlock costs must increase across zones");
	console.log("Trial unlocks", amounts.join("/"));
}
const trial = ["pine", "forge", "grotto", "polar"].map((id) => D.zones.find((zone) => zone.id === id));
if (override !== undefined) {
	const rates = override.split(",").map(Number);
	if (rates.length !== trial.length || !rates.every((v) => Number.isSafeInteger(v) && v > 0)) {
		throw new Error("Expected four positive integer incomes in order from Pine through Polar");
	}
	trial.forEach((zone, i) => { zone.income = rates[i]; });
	if (D.zones.some((z, i) => i > 0 && z.income <= D.zones[i - 1].income)) throw new Error("Incomes must increase across zones");
}
const crossovers = rarityCrossovers(D);
if (crossovers.length) throw new Error(crossovers.join("\n"));
const geo = readGeometry(root);
const profile = { coinMult: 1, slots: 0, thawSpeed: 1 };
const common = {
	meta: metaOptions(readCatalog(root)), overheat: overheatModel(D, readOverheatRates(root), "novice"),
	tools: true, achBoosts: true, perfectContact, stopAtZone: D.zones.length,
};
const album = readAlbumRules(root);
if (bonus !== undefined) {
	const keys = Object.keys(album.bonuses).sort((a, b) => Number(a) - Number(b));
	const rates = bonus.split(",").map(Number);
	const total = keys.reduce((sum, k) => sum + album.bonuses[k], 0);
	if (rates.length !== keys.length || rates.some((v) => !Number.isFinite(v) || v <= 0)
		|| Math.abs(rates.reduce((a, b) => a + b, 0) / 100 - total) > 1e-9) {
		throw new Error("Expected a positive percentage per Bestiary milestone, preserving the zone total");
	}
	keys.forEach((k, i) => { album.bonuses[k] = rates[i] / 100; });
	console.log("Trial milestone percentages", rates.join("/"));
}
const horizon = 14 * 3600;
const merges = { evolve: true, mergeSeconds: 3 };
const core = { coreIce: CORE_ICE, coreWarmth: CORE_WARMTH };
const arms = split ? {
	noClaims: { ...merges, ...core },
	payoutOnly: { album: { at: album.at, bonuses: { [album.at]: 0 } }, ...merges, ...core },
	rateOnly: { album: { ...album, at: null }, ...merges, ...core },
	combined: { album, ...merges, ...core },
} : {
	baseline: {},
	collector: { album },
	...(sources ? {
		mergeOnly: merges,
		coreOnly: core,
		noClaims: { ...merges, ...core },
		noMerges: { album, ...core },
		noCore: { album, ...merges },
	} : {}),
	combined: { album, ...merges, ...core },
};
console.log(override ? "Trial income" : "Configured income", trial.map((z) => z.income).join("/"), "| seeds", first, "-", first + runs - 1);
console.log("Median minutes to", D.zones.slice(1).map((z) => z.id).join(" | "));
for (const [name, arm] of Object.entries(arms)) {
	const times = D.zones.slice(1).map(() => []);
	for (let seed = first; seed < first + runs; seed++) {
		const { ev } = simulate(D, geo, seed, profile, horizon, { ...common, ...arm });
		times.forEach((values, i) => {
			const t = ev["zone" + (i + 2)];
			values.push(t <= horizon ? t / 60 : Infinity);
		});
	}
	const median = (values) => values.sort((a, b) => a - b)[Math.floor((runs - 1) / 2)];
	console.log(name, times.map(median).map((t) => Number.isFinite(t) ? t.toFixed(1) : ">14h").join(" | "),
		"| arrived by 14h", times.at(-1).filter(Number.isFinite).length, "/", runs);
}
