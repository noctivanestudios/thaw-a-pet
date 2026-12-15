// Design experiment only. Each matching scenario gets one bonus, even for a dual-type pet.
// Equal-weight grid of regular spawns, not catch probabilities or measured player behaviour.
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { readSpecies } from "./petmeta_catalog.mjs";

const root = fileURLToPath(new URL("../../", import.meta.url));
const { species } = readSpecies(root);
const data = JSON.parse(readFileSync(new URL("../../src/shared/Config/EconomyData.json", import.meta.url)));
const counts = {};
for (const sp of species) for (const tag of sp.types) counts[tag] = (counts[tag] || 0) + 1;
console.log({ active: species.length, dual: species.filter(s => s.types.length === 2).length, counts,
	largeOrHuge: species.filter(s => ["large", "huge"].includes(s.sizeClass)).length });

for (const points of [5, 10]) {
	let total = 0, unlocked = 0, accessible = 0, faster = 0, peak = 0;
	for (const h of data.heaters) for (const zone of data.zones) for (const cls of data.classes) {
		if (!(cls.spawnWeight > 0) || (zone.spawnCaps?.[cls.id] ?? cls.spawnCap) === 0) continue;
		const need = zone.heat * (cls.need ?? cls.heat);
		const speed = heat => Math.min(1, (heat / (zone.heat * cls.heat)) ** data.thaw.exponent);
		const effective = bonus => Math.floor(h.heat * (1 + Math.min(data.heat.cap, bonus / 100)) + 1e-6);
		for (let bonus = 0; bonus <= 100 * data.heat.cap; bonus += 5) {
			total++;
			const before = effective(bonus), after = effective(bonus + points);
			if (before < need) {
				if (after >= need) unlocked++;
				continue;
			}
			accessible++;
			const gain = speed(after) / speed(before) - 1;
			if (gain > 0) faster++;
			peak = Math.max(peak, gain);
		}
	}
	console.log({ points, total, unlocked, accessible, faster, maxSpeedGainPct: +(100 * peak).toFixed(2) });
}
