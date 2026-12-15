// The free player's thaw kit in each zone (spec rev 136, the economy pass times table): what the gated
// free profile of economy_sim (G1 column: the rev 55 / 60 pet meta, Income Rush grants, the rev 106
// overheats at the novice hand's rates and the tool rows) holds half way through each zone (zone 8:
// one hour after its unlock). Medians over the runs: the Thaw Speed level, the pets' thaw factor (Thaw
// speed talents and huddles x Hearth, the model's thawBonus: R14 narrows the lines by it), the heater
// and the Heat bonus. Writes tools/sim/out/thaw_kit.json for `lune run tools/sim/trace_sim.luau --only
// zonetimes` (its "typical kit" column) and prints the table. A model of play, not player data.
//
//   node tools/sim/thaw_kit.mjs [--runs 60]

import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { loadData, metaOptions, overheatModel, readGeometry, readOverheatRates, simulate } from "./economy_model.mjs";
import { readCatalog } from "./petmeta_catalog.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const args = process.argv.slice(2);
const i = args.indexOf("--runs");
const RUNS = i >= 0 ? Number(args[i + 1]) : 60;
const HORIZON = 20 * 3600; // economy_sim's free horizon
const F2P = { name: "Free to play", coinMult: 1, thawSpeed: 1, slots: 0 };

const D = loadData(root);
const geo = readGeometry(root);
const opts = {
	meta: metaOptions(readCatalog(root)),
	achBoosts: true,
	overheat: overheatModel(D, readOverheatRates(root), "novice"),
	tools: true,
};
const Z = D.zones.length;
const median = (v) => {
	const s = v.filter((x) => x !== undefined).sort((a, b) => a - b);
	return s.length ? s[Math.floor((s.length - 1) / 2)] : undefined;
};

const per = Array.from({ length: Z }, () => ({ at: [], beam: [], thaw: [], heater: [], heatBonus: [] }));
for (let r = 0; r < RUNS; r++) {
	const seed = 1000 + r;
	// pass 1: when each zone unlocks (the same seed replays the same run)
	const first = simulate(D, geo, seed, F2P, HORIZON, opts);
	const unlock = (k) => (k === 1 ? 0 : first.ev[`zone${k}`]);
	const mids = [];
	for (let k = 1; k <= Z; k++) {
		const a = unlock(k);
		if (a === undefined) continue;
		const b = k < Z ? unlock(k + 1) : a + 2 * 3600;
		if (b === undefined) continue;
		mids.push({ k, t: Math.min(HORIZON - 1, (a + b) / 2) });
	}
	// pass 2: the state half way through each zone
	const second = simulate(D, geo, seed, F2P, HORIZON, { ...opts, checkpoints: mids.map((m) => m.t) });
	for (const m of mids) {
		const s = second.samples[m.t];
		if (!s) continue;
		const z = per[m.k - 1];
		z.at.push(m.t);
		z.beam.push(s.beam);
		z.thaw.push(s.thawBonus);
		z.heater.push(s.heater);
		z.heatBonus.push(s.heatBonus);
	}
}

const zones = per.map((z, k) => ({
	zone: k + 1,
	id: D.zones[k].id,
	runs: z.at.length,
	at: median(z.at),
	beam: median(z.beam),
	thawBonus: median(z.thaw),
	heater: median(z.heater),
	heatBonus: median(z.heatBonus),
}));
const fmt = (s) => (s === undefined ? "-" : s < 3600 ? `${(s / 60).toFixed(1)} min` : `${(s / 3600).toFixed(2)} h`);
console.log(`Free (g) profile, ${RUNS} runs, half way through each zone (zone ${Z}: 1 h after its unlock), medians`);
console.log("| Zone | At | Thaw Speed level | Pets' thaw factor | Heater | Heat bonus |");
console.log("|---|---|---|---|---|---|");
for (const z of zones) {
	console.log(`| ${z.zone} ${z.id} | ${fmt(z.at)} | ${z.beam ?? "-"} | x${z.thawBonus?.toFixed(2) ?? "-"} | ${z.heater ?? "-"} ${z.heater ? D.heaters[z.heater - 1].id : ""} | +${((z.heatBonus ?? 0) * 100).toFixed(0)} % |`);
}
mkdirSync(join(root, "tools/sim/out"), { recursive: true });
writeFileSync(join(root, "tools/sim/out/thaw_kit.json"), JSON.stringify({ runs: RUNS, zones }, null, 1));
console.log("wrote tools/sim/out/thaw_kit.json");
