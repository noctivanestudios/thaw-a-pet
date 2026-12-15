import { readFileSync } from "node:fs";
import { RARITY_ORDER } from "./petmeta_catalog.mjs";
import { STRENGTH as EVENT_STRENGTH, lengthOf as eventLength } from "./great_ice_sim.mjs";

const CORE_SRC = readFileSync(new URL("../../src/shared/Logic/CoreIceLogic.luau", import.meta.url), "utf8");
const coreNum = (name) => {
	const m = CORE_SRC.match(new RegExp(`CoreIceLogic\\.${name} = ([0-9.]+)`));
	if (!m) throw new Error(`CoreIceLogic.${name} not found`);
	return Number(m[1]);
};
// s: a Core Ice from the rise to the crack. Rev 156b: every participant traces at the reference pace
// (75 x n^-0.15 s of beam each); the length is great_ice_sim's line-level model of a solo Core Ice (the
// modelled player is alone on its server) on CoreIceLogic.STRENGTH: its median, rounded (was 90 s, an
// assumption; ECO close 2026-12-09).
const CORE_EVENT_MODEL = eventLength(EVENT_STRENGTH.core, 1);
const CORE_EVENT = Math.round(CORE_EVENT_MODEL.median);
const CORE_WARMTH = { first: coreNum("FIRST"), every: coreNum("EVERY"), event: CORE_EVENT, warm: coreNum("WARMTH_SECONDS"), mult: coreNum("WARMTH") };
const coreTable = (() => {
	const m = CORE_SRC.match(/CoreIceLogic\.TABLE = table\.freeze\(\{([^}]*)\}\)/);
	if (!m) throw new Error("CoreIceLogic.TABLE not found");
	const w = RARITY_ORDER.map(() => 0);
	for (const part of m[1].split(",")) {
		const [id, v] = part.split("=").map((x) => x.trim());
		const t = RARITY_ORDER.indexOf(id);
		if (t < 0 || !(Number(v) > 0)) throw new Error(`bad CoreIceLogic.TABLE entry ${part}`);
		w[t] = Number(v);
	}
	return w;
})();
const CORE_ICE = { first: CORE_WARMTH.first, every: CORE_WARMTH.every, event: CORE_EVENT, fade: coreNum("FADE"), limit: coreNum("THAW_LIMIT"), incomeSeconds: coreNum("INCOME_SECONDS"), minBases: coreNum("MIN_BASES"), table: coreTable, cooldown: coreNum("COOLDOWN") };
if (CORE_ICE.cooldown !== CORE_ICE.every) throw new Error("the Core Ice cooldown no longer equals the clock: the model's every-event player would be refused");

export { CORE_EVENT_MODEL, CORE_EVENT, CORE_WARMTH, CORE_ICE, coreTable };
