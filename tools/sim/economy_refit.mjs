// Price refit on the gated (g) model (spec rev 122). The ECO-02 fit of tools/sim/economy_tune.mjs (zone
// unlocks 3-8 and heaters 4-10 scaled by (target / median)^0.8 per iteration, prices rising x1.5 at
// least per step, 2 significant digits), but simulated as economy_sim's G1 column: the rev 55 / 60 pet
// meta on and the rev 111 Income Rush grants (economy_tune.mjs still fits the rev 51 model without them).
// Amber, the Heat Gun and the Thermal Blaster are not fitted (set them with --set); heaters 11-12 (the
// rev 90 G4 tail, past the free horizon) stay as they are. Prints the prices; never writes EconomyData.
//
//   node tools/sim/economy_refit.mjs [--runs 100] [--iterations 10] [--set '{"zones":{"1":1300},"heaters":{"2":600}}']
//                                    [--match <checkout>] [--ovh] [--tool-share 0.03]
//
// Targets: the ECO-02 curve (time in zone k = 5 min x 1.9^(k-1); heater j half way through zone j-2),
// or with --match the (g) medians of another checkout of this repo (its own model and EconomyData), so
// a rule change can be refitted to the pacing the game had before it (rev 122: variants visual only,
// matched to main before the change). Then run `node tools/sim/economy_sim.mjs --check`.
//
// --ovh (rev 118, OVH-03): this checkout's model runs with economy_sim's rev 106 gate options, the
// overheats at the novice hand's measured rates (tools/sim/out/overheat_rates.json, written by
// `lune run tools/sim/trace_sim.luau --only overheat --check`) and the tool rows bought; the --match
// checkout keeps its own model's options. --tool-share s: the tool rows follow their draft rule while
// fitting (GAME_SPEC §3 Overheat and tool power): level n costs s x the unlock of the zone after the one
// that opens it (level 7: the Sanctuary's own price x notes.lastStep), 2 significant digits.

import { fileURLToPath, pathToFileURL } from "node:url";
import { dirname, join, resolve } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..", "..");
const args = process.argv.slice(2);
const argValue = (name, d) => {
	const i = args.indexOf(name);
	return i >= 0 ? args[i + 1] : d;
};
const RUNS = Number(argValue("--runs", 100));
const ITER = Number(argValue("--iterations", 10));
const SET = JSON.parse(argValue("--set", "{}"));
const MATCH = argValue("--match", undefined);
const OVH = args.includes("--ovh");
const TOOL_SHARE = argValue("--tool-share", undefined);
const HAND = "novice"; // economy_sim's gated hand
const HORIZON = 14 * 3600;
const F2P = { name: "Free to play", coinMult: 1, thawSpeed: 1, slots: 0 };

async function model(dir, ovh = false) {
	const M = await import(pathToFileURL(join(dir, "tools/sim/economy_model.mjs")).href);
	const C = await import(pathToFileURL(join(dir, "tools/sim/petmeta_catalog.mjs")).href);
	const D = M.loadData(dir);
	const meta = M.metaOptions(C.readCatalog(dir));
	const opts = { meta, achBoosts: true };
	if (ovh) {
		opts.overheat = M.overheatModel(D, M.readOverheatRates(dir), HAND);
		opts.tools = true;
	}
	return { M, D, geo: M.readGeometry(dir), meta, opts };
}
const runAll = (m, D) => {
	const res = [];
	for (let i = 0; i < RUNS; i++) res.push(m.M.simulate(D, m.geo, 1000 + i, F2P, HORIZON, m.opts));
	return res;
};
const median = (v) => {
	const s = v.map((x) => (x === undefined ? Infinity : x)).sort((a, b) => a - b);
	return s[Math.floor((s.length - 1) / 2)];
};
const nice2 = (n) => {
	const p = Math.pow(10, Math.floor(Math.log10(n)) - 1);
	return Math.round(n / p) * p;
};

const now = await model(root, OVH);
const D = now.D;
for (const [i, v] of Object.entries(SET.zones || {})) D.zones[Number(i)].unlock = v;
for (const [i, v] of Object.entries(SET.heaters || {})) D.heaters[Number(i)].price = v;

const T = (k) => 300 * Math.pow(1.9, k - 1);
const Z = (k) => {
	let t = 0;
	for (let i = 1; i < k; i++) t += T(i);
	return t;
};
const targets = [];
for (let k = 3; k <= D.zones.length; k++) targets.push({ key: `zone${k}`, kind: "zone", index: k - 1, t: Z(k) });
for (let j = 4; j <= 10; j++) targets.push({ key: `heater${j}`, kind: "heater", index: j - 1, t: Z(j - 2) + 0.5 * T(j - 2) });
if (MATCH) {
	const before = await model(resolve(MATCH));
	const res = runAll(before, before.D);
	for (const x of targets) x.t = median(res.map((r) => r.ev[x.key]));
}
console.log(`targets (min): ${targets.map((x) => `${x.key} ${(x.t / 60).toFixed(1)}`).join(", ")}`);

const get = (x) => (x.kind === "zone" ? D.zones[x.index].unlock : D.heaters[x.index].price);
const set = (x, v) => {
	if (x.kind === "zone") D.zones[x.index].unlock = v;
	else D.heaters[x.index].price = v;
};
// --tool-share: each tool row level at its draft rule's share of the next zone's unlock
const toolRule = (round = (v) => v) => {
	if (TOOL_SHARE === undefined) return;
	D.tool.zones.forEach((id, n) => {
		const k = D.zones.findIndex((z) => z.id === id);
		const next = k + 1 < D.zones.length ? D.zones[k + 1].unlock : D.zones[k].unlock * D.notes.lastStep;
		D.tool.prices[n] = round(Number(TOOL_SHARE) * next);
	});
};
const monotone = () => {
	for (let i = 1; i < D.zones.length; i++) D.zones[i].unlock = Math.max(D.zones[i].unlock, D.zones[i - 1].unlock * 1.5);
	for (let i = 1; i < D.heaters.length; i++) D.heaters[i].price = Math.max(D.heaters[i].price, D.heaters[i - 1].price * 1.5);
	toolRule();
};
toolRule();
const medians = () => {
	const res = runAll(now, D);
	return targets.map((x) => median(res.map((r) => r.ev[x.key])));
};
for (let it = 1; it <= ITER; it++) {
	const meds = medians();
	let worst = 0;
	targets.forEach((x, i) => {
		const m = meds[i];
		const ratio = m === Infinity ? 0.5 : Math.min(2, Math.max(0.5, x.t / m));
		worst = Math.max(worst, Math.abs(Math.log(m === Infinity ? 2 : m / x.t)));
		set(x, get(x) * Math.pow(ratio, 0.8));
	});
	monotone();
	console.log(`iteration ${it}: worst |log(median / target)| = ${worst.toFixed(3)}`);
}
for (const z of D.zones.slice(2)) z.unlock = nice2(z.unlock);
for (const h of D.heaters.slice(3, 10)) h.price = nice2(h.price);
toolRule(nice2);
const meds = medians();
console.log("\nRounded prices and their medians:");
targets.forEach((x, i) => console.log(`${x.key.padEnd(8)} price ${get(x).toExponential(2)}  median ${(meds[i] / 60).toFixed(1)} min  target ${(x.t / 60).toFixed(1)} min`));
console.log(JSON.stringify({ zones: D.zones.map((z) => z.unlock), heaters: D.heaters.map((h) => h.price), tool: D.tool ? D.tool.prices : undefined }));
