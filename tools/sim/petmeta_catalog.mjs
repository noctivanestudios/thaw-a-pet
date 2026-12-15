// Pet meta catalogue for the economy sim (ECO-03, spec rev 55 / 60). Reads the species, talents,
// follower skills and huddles straight from the Luau config the game uses (no copied tables), the
// same way economy_model.readGeometry reads numbers: regexes over the source files. Every parse
// is checked; a miss throws, so a config change that breaks the format fails `node --test`.
//
//   src/shared/Config/Pets.luau       S("id", "Name", "rarity", ...) under biome("zone"); SIZED; SIZE_CLASSES
//   src/shared/Config/Talents.luau    BY_SPECIES: one `species = "kind",` per line
//   src/shared/Config/Abilities.luau  kind = "pet" entries: id + grantedBy species list
//   src/server/PetMeta/Huddles.luau    one `{ id = ..., name = ..., kind = ..., place = ..., members = { ... } }` per line

import { readFileSync } from "node:fs";
import { join } from "node:path";

const read = (root, file) => readFileSync(join(root, file), "utf8");

export const RARITY_ORDER = ["common", "uncommon", "rare", "epic", "legendary", "mythic", "celestial", "transcendent", "divine"];
// rev 106 (R36, R44): four tool kinds (Config/Talents; `capacity` = Overheat Limit)
export const TOOL_KINDS = ["cooling", "capacity", "emergency", "mastery"];
export const KINDS = ["income", "thaw", "catch", "coins", "collector", "heat", ...TOOL_KINDS];

// Species: id, name, biome, rarity (0-based tier) and size class (with its minimum block class). Spec
// rev 159: a shelved species (Pets.SHELVED) keeps its recipe in Pets.luau but is not in the catalogue,
// so `species` and `byId` leave it out; `shelved` holds the ids.
export function readSpecies(root) {
	const src = read(root, "src/shared/Config/Pets.luau");
	const classes = new Map();
	for (const m of src.matchAll(/\{ id = "(\w+)", order = (\d+), target = [\d.]+, minBlock = "(\w+)" \}/g)) classes.set(m[1], { id: m[1], order: Number(m[2]), minBlock: m[3] });
	if (classes.size !== 5) throw new Error(`Pets.luau: expected 5 size classes, read ${classes.size}`);
	const shelvedBlock = src.match(/\nPets\.SHELVED = \{\n([\s\S]*?)\n\} ::/);
	if (!shelvedBlock) throw new Error("Pets.luau: Pets.SHELVED not found");
	const shelved = new Set([...shelvedBlock[1].matchAll(/^\t(\w+) = true,/gm)].map((m) => m[1]));

	const species = [];
	const byId = new Map();
	let biome = null;
	const lines = src.split(/\r?\n/);
	for (let i = 0; i < lines.length; i++) {
		const b = lines[i].match(/^biome\("(\w+)"\)/);
		if (b) {
			biome = b[1];
			continue;
		}
		// StyLua writes a species either one argument per line or, when it hugs a multi-line recipe
		// table, as `S("id", "Name", "rarity", "plan", ...` on one line (the rev 84 rebuilds)
		const inline = lines[i].match(/^S\("(\w+)", "([^"]*)", "(\w+)", "(\w+)",/);
		if (lines[i] === "S(" || inline) {
			const s = inline ? inline.slice(1, 5) : [1, 2, 3, 4].map((k) => (lines[i + k].match(/^\t"([^"]*)",$/) || [])[1]);
			if (s.some((x) => x === undefined)) throw new Error(`Pets.luau: cannot read the species at line ${i + 1}`);
			const rarity = RARITY_ORDER.indexOf(s[2]);
			if (rarity < 0 || !biome) throw new Error(`Pets.luau: bad species ${s[0]} (rarity ${s[2]}, biome ${biome})`);
			const sp = { id: s[0], name: s[1], biome, rarity, plan: s[3], sizeClass: null };
			if (byId.has(sp.id)) throw new Error(`Pets.luau: duplicate species ${sp.id}`);
			species.push(sp);
			byId.set(sp.id, sp);
		}
	}
	const sized = src.match(/local SIZED[^\n]*= \{\n([\s\S]*?)\n\}\n/);
	if (!sized) throw new Error("Pets.luau: SIZED table not found");
	let cls = null;
	for (const line of sized[1].split(/\r?\n/)) {
		const head = line.match(/^\t(\w+) = \{$/);
		if (head) {
			cls = head[1];
			if (!classes.has(cls)) throw new Error(`Pets.luau SIZED: unknown size class ${cls}`);
			continue;
		}
		const item = line.match(/^\t\t"(\w+)",/);
		if (item) {
			const sp = byId.get(item[1]);
			if (!sp || !cls) throw new Error(`Pets.luau SIZED: unknown species ${item[1]}`);
			sp.sizeClass = cls;
		}
	}
	for (const sp of species) {
		if (!sp.sizeClass) throw new Error(`Pets.luau: ${sp.id} has no size class`);
		sp.minBlock = classes.get(sp.sizeClass).minBlock;
	}
	// spec rev 148 (BST-00): the species count is the Bestiary's (Pets.NUMBERED), never a pinned number
	const numbered = src.match(/\nPets\.NUMBERED = \{\n([\s\S]*?)\n\} :: \{ string \}/);
	if (!numbered) throw new Error("Pets.luau: Pets.NUMBERED not found");
	const ids = [...numbered[1].matchAll(/^\t"(\w+)",/gm)].map((m) => m[1]);
	if (new Set(ids).size !== ids.length) throw new Error("Pets.luau: Pets.NUMBERED lists a species twice");
	for (const id of ids) if (!byId.has(id)) throw new Error(`Pets.luau: Pets.NUMBERED names unknown species ${id}`);
	if (species.length !== ids.length) throw new Error(`Pets.luau: read ${species.length} species, Pets.NUMBERED has ${ids.length}`);
	// rev 159: the shelved ids sit in NUMBERED's tail (no number) and leave the catalogue
	for (const id of shelved) if (!byId.has(id)) throw new Error(`Pets.luau: Pets.SHELVED names unknown species ${id}`);
	const typeText = read(root, "src/shared/Config/PetTypes.luau");
	for (const [, primary, secondary, body] of typeText.matchAll(/^group\(\s*"(\w+)",\s*(?:"(\w+)"|nil),\s*\{([^}]*)\}\s*\)/gm)) {
		for (const [, id] of body.matchAll(/"(\w+)"/g)) {
			const sp = byId.get(id);
			if (!sp || sp.types || secondary === primary) throw new Error("PetTypes.luau: invalid or duplicate assignment for " + id);
			sp.types = secondary ? [primary, secondary] : [primary];
		}
	}
	for (const sp of species) if (!sp.types) throw new Error("PetTypes.luau: missing tags for " + sp.id);
	const listed = species.filter((sp) => !shelved.has(sp.id));
	return { species: listed, byId: new Map(listed.map((sp) => [sp.id, sp])), shelved };
}

export function readTalents(root) {
	const src = read(root, "src/shared/Config/Talents.luau");
	const block = src.match(/Talents\.BY_SPECIES = \{\n([\s\S]*?)\n\} ::/);
	if (!block) throw new Error("Talents.luau: BY_SPECIES not found");
	const out = new Map();
	for (const m of block[1].matchAll(/^\t(\w+) = "(\w+)",$/gm)) {
		if (!KINDS.includes(m[2])) throw new Error(`Talents.luau: unknown kind ${m[2]} for ${m[1]}`);
		if (out.has(m[1])) throw new Error(`Talents.luau: ${m[1]} listed twice`);
		out.set(m[1], m[2]);
	}
	return out;
}

// Follower skills: Abilities.list entries with kind = "pet" (id, species).
export function readSkills(root) {
	const src = read(root, "src/shared/Config/Abilities.luau");
	const skills = [];
	for (const m of src.matchAll(/\{\n\t\tid = "(\w+)",\n\t\tkind = "pet",[\s\S]*?grantedBy = \{ kind = "pet", species = \{ ([^}]*) \} \}/g)) {
		const species = [...m[2].matchAll(/"(\w+)"/g)].map((x) => x[1]);
		skills.push({ id: m[1], species });
	}
	if (skills.length === 0) throw new Error("Abilities.luau: no pet skills read");
	return skills;
}

export function readHuddles(root) {
	const src = read(root, "src/server/PetMeta/Huddles.luau");
	const list = [];
	for (const m of src.matchAll(/\{ id = "(\w+)", name = "([^"]+)", kind = "(\w+)", place = "(\w+)", members = \{ ([^}]*) \} \}/g)) {
		if (!KINDS.includes(m[3])) throw new Error(`Huddles.luau: unknown kind ${m[3]} in ${m[1]}`);
		// spec rev 129: "follow" (active while every member follows) or "base" (while every member is on show)
		if (m[4] !== "follow" && m[4] !== "base") throw new Error(`Huddles.luau: unknown place ${m[4]} in ${m[1]}`);
		list.push({ id: m[1], name: m[2], kind: m[3], place: m[4], members: [...m[5].matchAll(/"(\w+)"/g)].map((x) => x[1]) });
	}
	if (list.length === 0) throw new Error("Huddles.luau: no huddles read");
	const reveal = src.match(/Huddles\.REVEAL = "(\w+)"/);
	if (!reveal) throw new Error("Huddles.luau: REVEAL not found");
	return { list, reveal: reveal[1] };
}

// Spec rev 150: the R25 spawn conditions (Config/Pets `Pets.CONDITIONS`, one `id = { ... },` per line):
// species id -> { time } | { weather } | { area }. The model draws a species only while its condition
// holds (SpeciesConditions.apply); the zone gate's set leaves the conditioned species out.
export function readConditions(root) {
	const src = read(root, "src/shared/Config/Pets.luau");
	const block = src.match(/Pets\.CONDITIONS = \{\n([\s\S]*?)\n\} ::/);
	if (!block) throw new Error("Pets.luau: CONDITIONS not found");
	const out = new Map();
	for (const line of block[1].split(/\r?\n/)) {
		if (/^\s*(--.*)?$/.test(line)) continue;
		const m = line.match(/^\t(\w+) = \{ (?:time = "(\w+)"|weather = \{ "(\w+)" \}|area = "(\w+)") \},$/);
		if (!m) throw new Error(`Pets.luau CONDITIONS: cannot read "${line.trim()}"`);
		out.set(m[1], m[2] ? { time: m[2] } : m[3] ? { weather: m[3] } : { area: m[4] });
	}
	if (out.size < 6) throw new Error(`Pets.luau CONDITIONS: read ${out.size}`);
	return out;
}

// Match Archetypes.forSpecies and twistOf. A species override wins over its body plan.
function readChaseTraits(root, species) {
	const src = read(root, "src/shared/Config/Archetypes.luau").replaceAll("\r\n", "\n");
	const map = (name) => {
		const block = src.split("Archetypes." + name + " = {\n")[1]?.split("\n} ::")[0];
		if (!block) throw new Error("Missing archetype map " + name);
		const table = new Map();
		for (const line of block.split("\n")) {
			const row = line.split("--")[0].trim();
			if (!row) continue;
			const m = /^(\w+) = "(\w+)",$/.exec(row);
			if (!m || table.has(m[1])) throw new Error("Invalid " + name + " row " + row);
			table.set(m[1], m[2]);
		}
		return table;
	};
	const plans = map("BY_PLAN"), overrides = map("BY_SPECIES"), twists = map("TWIST_BY_SPECIES");
	for (const sp of species) {
		sp.archetype = overrides.get(sp.id) ?? plans.get(sp.plan);
		if (!sp.archetype) throw new Error("Missing archetype for " + sp.id);
		sp.twist = twists.get(sp.id);
	}
}

// Everything, cross-checked: every Epic-or-rarer species has exactly one of a talent or a skill, no
// lower species has either, huddle members exist and are distinct.
export function readCatalog(root) {
	const { species, byId, shelved } = readSpecies(root);
	readChaseTraits(root, species);
	const talents = readTalents(root);
	const skills = readSkills(root);
	const huddles = readHuddles(root);
	// spec rev 159: a shelved species' talent or skill stays in the config for its return but counts nowhere
	for (const id of shelved) talents.delete(id);
	for (const sk of skills) sk.species = sk.species.filter((id) => !shelved.has(id));
	const skillOf = new Map();
	for (const sk of skills) {
		for (const id of sk.species) {
			if (!byId.has(id)) throw new Error(`Abilities.luau: unknown species ${id} in ${sk.id}`);
			if (skillOf.has(id)) throw new Error(`Abilities.luau: ${id} has two skills`);
			skillOf.set(id, sk.id);
		}
	}
	for (const [id] of talents) {
		if (!byId.has(id)) throw new Error(`Talents.luau: unknown species ${id}`);
		if (skillOf.has(id)) throw new Error(`${id} has both a talent and a skill`);
	}
	for (const sp of species) {
		const bonus = talents.has(sp.id) || skillOf.has(sp.id);
		if (sp.rarity >= 3 && !bonus) throw new Error(`${sp.id} (Epic or rarer) has no talent or skill`);
		if (sp.rarity < 3 && bonus) throw new Error(`${sp.id} (below Epic) has a talent or skill`);
	}
	for (const h of huddles.list) {
		if (new Set(h.members).size !== h.members.length) throw new Error(`huddle ${h.id}: repeated member`);
		for (const id of h.members) if (!byId.has(id)) throw new Error(`huddle ${h.id}: unknown species ${id}`);
	}
	const conditions = readConditions(root);
	for (const id of shelved) conditions.delete(id);
	for (const [id] of conditions) if (!byId.has(id)) throw new Error(`CONDITIONS: unknown species ${id}`);
	return { species, byId, shelved, talents, skills, skillOf, huddles: huddles.list, reveal: huddles.reveal, conditions };
}
