// Price calibration for the ECO-02 pacing curve (spec rev 39): fits zone unlock and heater prices so
// the live play model's free-profile medians land on the §3 targets, then prints the prices rounded
// to 2 significant digits for EconomyData.json. It never writes the file: a human or agent copies
// the result, re-runs `node tools/sim/economy_sim.mjs --check` and reviews the report.
//
//   node tools/sim/economy_tune.mjs [--runs 100] [--iterations 30]
//
// Targets (design, not data): zone k unlocks at the sum of the times in zones 1..k-1, time in zone
// k = 5 min x 1.9^(k-1); heater j (j >= 4) is bought half way through zone j-2 (heater j opens the
// Large blocks of zone j-2 and the Medium blocks of zone j-1). Fixed points: Amber 1,500 (ZON-01),
// Heat Gun 100 (UPG-01-AC1) and Thermal Blaster 900 (UPG-01 card test). Heaters 11 and 12 are past
// the free horizon; they continue the heater 9 -> 10 ratio, except that heater 12 stays 3.6Qa (rev 43:
// below the 2^53 - 1 wallet clamp).
//
// Rev 51 (size out of income, catch times doubled with the zone terms): the fit gave Coral 29K, but a
// first Daily claim at 10 min (economy_sim, "First claim") then pays about 28K and opens Coral at
// 11.6 min, before its window; Coral stays 36K (zone 3 at 15.2 min, 14.0 min with that claim).

import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { loadData, readGeometry, simulate } from "./economy_model.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const D = loadData(root);
const geo = readGeometry(root);
const args = process.argv.slice(2);
const argValue = (name, d) => {
	const i = args.indexOf(name);
	return i >= 0 ? Number(args[i + 1]) : d;
};
const RUNS = argValue("--runs", 100);
const ITER = argValue("--iterations", 30);
const HORIZON = 14 * 3600;
const F2P = { coinMult: 1, thawSpeed: 1, slots: 0 };

const T = (k) => 300 * Math.pow(1.9, k - 1); // time in zone k
const Z = (k) => {
	let t = 0;
	for (let i = 1; i < k; i++) t += T(i);
	return t;
}; // zone k unlocks
const targets = [];
for (let k = 3; k <= D.zones.length; k++) targets.push({ key: `zone${k}`, kind: "zone", index: k - 1, t: Z(k) });
for (let j = 4; j <= 10; j++) targets.push({ key: `heater${j}`, kind: "heater", index: j - 1, t: Z(j - 2) + 0.5 * T(j - 2) });

const nice2 = (n) => {
	const p = Math.pow(10, Math.floor(Math.log10(n)) - 1);
	return Math.round(n / p) * p;
};
const median = (v) => {
	const s = v.map((x) => (x === undefined ? Infinity : x)).sort((a, b) => a - b);
	return s[Math.floor((s.length - 1) / 2)];
};
const get = (x) => (x.kind === "zone" ? D.zones[x.index].unlock : D.heaters[x.index].price);
const set = (x, v) => {
	if (x.kind === "zone") D.zones[x.index].unlock = v;
	else D.heaters[x.index].price = v;
};
const tail = () => {
	const r = D.heaters[9].price / D.heaters[8].price;
	D.heaters[10].price = D.heaters[9].price * r;
	D.heaters[11].price = D.heaters[10].price * r;
};
const monotone = () => {
	for (let i = 1; i < D.zones.length; i++) D.zones[i].unlock = Math.max(D.zones[i].unlock, D.zones[i - 1].unlock * 1.5);
	for (let i = 1; i < D.heaters.length; i++) D.heaters[i].price = Math.max(D.heaters[i].price, D.heaters[i - 1].price * 1.5);
};
const run = () => {
	const res = [];
	for (let i = 0; i < RUNS; i++) res.push(simulate(D, geo, 1000 + i, F2P, HORIZON));
	return targets.map((x) => median(res.map((r) => r.ev[x.key])));
};

for (let it = 1; it <= ITER; it++) {
	const meds = run();
	let worst = 0;
	targets.forEach((x, i) => {
		const m = meds[i];
		const ratio = m === Infinity ? 0.5 : Math.min(2, Math.max(0.5, x.t / m));
		worst = Math.max(worst, Math.abs(Math.log(m === Infinity ? 2 : m / x.t)));
		set(x, get(x) * Math.pow(ratio, 0.8));
	});
	tail();
	monotone();
	console.log(`iteration ${it}: worst |log(median / target)| = ${worst.toFixed(3)}`);
}
for (const z of D.zones) if (z.unlock > 0 && z.id !== "amber") z.unlock = nice2(z.unlock);
for (const h of D.heaters.slice(3)) h.price = nice2(h.price);
const meds = run();
console.log("\nRounded prices and their medians:");
targets.forEach((x, i) => console.log(`${x.key.padEnd(8)} price ${get(x).toExponential(2)}  median ${(meds[i] / 60).toFixed(1)} min  target ${(x.t / 60).toFixed(1)} min`));
console.log(`heater11 ${D.heaters[10].price.toExponential(2)}  heater12 ${D.heaters[11].price.toExponential(2)}`);
console.log(JSON.stringify({ zones: D.zones.map((z) => z.unlock), heaters: D.heaters.map((h) => h.price) }));
