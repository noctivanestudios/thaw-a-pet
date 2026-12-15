// Pet meta rules for the economy sim (ECO-03; spec rev 55 R35-R38, rev 60 R40). Pure functions over
// EconomyData (`talents`, `huddles`, `skills`, `rare`, `follow`) and the catalogue read from the Luau
// config (petmeta_catalog.mjs). The play model (economy_model.simulate) calls them; the unit tests pin
// them against the numbers in GAME_SPEC §3.

import { KINDS, RARITY_ORDER } from "./petmeta_catalog.mjs";

export const LEGENDARY = 4; // tier index: Legendary or rarer rest (R35) and add a huddle unit (R37)
export const EPIC = 3;
export const SKILL_PREFERENCE = ["magnet", "hearth", "sureFoot", "wideNet", "steady", "keenNose"]; // §6 rev 60

// ---------------------------------------------------------------------------------------------------
// Talents, huddles, skills (R36, R37, R38)

export const units = (D, rarity) => D.talents.units[RARITY_ORDER[rarity]] || 0;
export const starFactor = (D, stars = 1) => 1 + D.talents.starStep * (stars - 1);

// A talent: step x rarity units x (1 + starStep x (stars - 1)) (R36).
export function talentValue(D, kind, rarity, stars = 1) {
	return D.talents.steps[kind] * units(D, rarity) * starFactor(D, stars);
}

// A huddle: units = perMember x members + base + rareBonus x Legendary-or-rarer members (R37).
export function huddleUnits(D, cat, h) {
	const H = D.huddles;
	if (h.members.some((id) => cat.byId.get(id).types.includes("Fairy"))) return H.fairyUnits;
	const rareFrom = RARITY_ORDER.indexOf(H.rareFrom);
	const rare = h.members.filter((id) => cat.byId.get(id).rarity >= rareFrom).length;
	return H.perMember * h.members.length + H.base + H.rareBonus * rare;
}
export const huddleValue = (D, cat, h) => huddleUnits(D, cat, h) * D.talents.steps[h.kind];

// Follower skills use rarity units at every evolution (R38, rev 182).
export const skillStrength = (D, rarity) => units(D, rarity);

// What each skill does at strength s (§3 Follower skills; EconomyData.skills).
export function skillEffect(D, id, s) {
	const K = D.skills;
	switch (id) {
		case "magnet":
			return { interval: 60 * Math.max(K.magnet.minMinutes, K.magnet.minutes / s) };
		case "sureFoot":
			return { walk: Math.min(K.sureFoot.walkCap, K.sureFoot.walkStep * s) };
		case "wideNet":
			return { radius: Math.min(K.wideNet.radiusCap, K.wideNet.radiusStep * s) };
		case "hearth":
			return { thaw: Math.min(K.hearth.thawCap, K.hearth.thawStep * s) };
		case "keenNose":
			return { radius: Math.min(K.keenNose.cap, K.keenNose.base + K.keenNose.step * s) };
		case "steady":
			return {
				drain: Math.max(K.steady.drainFloor, 1 - K.steady.drainStep * s),
				grace: Math.min(K.steady.graceCap, K.steady.graceBase + K.steady.graceStep * s),
			};
		case "frostAura":
			// rev 106 (R38, R44): Cooling +coolStep x s, at most overheat.auraCap
			return { cooling: Math.min(D.overheat.auraCap, K.frostAura.coolStep * s) };
		default:
			throw new Error(`unknown skill ${id}`);
	}
}

// Steady in the ring-only catch model (an assumption, stated in the report): the owner loses range for
// one STEADY_GAP-second gap per STEADY_EVERY seconds of ring; outside the net the ring drains 10 %/s
// after a 1 s grace (R19), Steady drains x drain after its grace. Returns the catch time factor
// (1 + lost with Steady) / (1 + lost without) for a ring of `ring` seconds.
export const STEADY_GAP = 2;
export const STEADY_EVERY = 10;
export const RING_DRAIN = 0.1;
export function steadyFactor(ring, drain, grace) {
	const gaps = ring / STEADY_EVERY;
	const lost = (g, d) => gaps * RING_DRAIN * Math.max(0, STEADY_GAP - g) * d;
	return (1 + lost(grace, drain)) / (1 + lost(1, 1));
}
// Wide net in the ring-only model (assumption): half of the radius gain becomes catch time.
export const WIDE_NET_SHARE = 0.5;

// The capped per-kind totals of the pets on show (talents count once per species: its best copy on
// show) and the followers (skills: the strongest follower per skill). Active huddles (spec rev 129):
// a follow huddle while one pet of every member species follows, a base huddle while one is on show.
// `cat.huddles` and `cat.baseHuddles` (metaOptions splits them; a full catalogue has every huddle in
// `huddles`) are both read, each huddle by its own `place`. `shown` and `followers` are pet records
// { sp, rarity, stars?, income }; `onBase` (default `shown`): the pets on show for the base huddles (a
// run with talents off passes no `shown` but keeps its base huddles).
export function bonusState(D, cat, shown, followers, onBase = shown) {
	const raw = Object.fromEntries(KINDS.map((k) => [k, 0]));
	const talentShare = Object.fromEntries(KINDS.map((k) => [k, 0]));
	const best = new Map(); // species -> counting copy on show
	for (const p of shown) {
		if (!cat.talents.has(p.sp)) continue;
		const b = best.get(p.sp);
		if (!b || (p.stars || 1) > (b.stars || 1) || ((p.stars || 1) === (b.stars || 1) && p.income > b.income)) best.set(p.sp, p);
	}
	for (const [sp, p] of best) {
		const kind = cat.talents.get(sp);
		const v = talentValue(D, kind, p.rarity, p.stars || 1);
		raw[kind] += v;
		talentShare[kind] += v;
	}
	const following = new Set(followers.map((p) => p.sp));
	const onShow = new Set(onBase.map((p) => p.sp));
	const active = [];
	for (const h of [...cat.huddles, ...(cat.baseHuddles || [])]) {
		const here = h.place === "base" ? onShow : following;
		if (h.members.every((id) => here.has(id))) {
			active.push(h.id);
			raw[h.kind] += huddleValue(D, cat, h);
		}
	}
	const totals = {};
	for (const k of KINDS) totals[k] = Math.min(D.talents.caps[k], raw[k]);
	const skills = {};
	for (const p of followers) {
		const id = cat.skillOf.get(p.sp);
		if (!id) continue;
		const s = skillStrength(D, p.rarity);
		if (!skills[id] || s > skills[id]) skills[id] = s; // the strongest only (rev 60)
	}
	return { raw, totals, talentShare, counting: [...best.values()], active, skills };
}

// ---------------------------------------------------------------------------------------------------
// Species roll (R1 with the rev 38 fallback and the R35 rests): equal inside the tier among the zone's
// species the class may hold.

const CLASS_ORDER = ["small", "medium", "large", "titan", "core"];

// table[zi][ci] = { allowed: [tier] -> [species ids] the class may hold, has: [tier] -> the zone has a
// species of that tier (IceLogic.classWeights keeps only such tiers) }.
export function speciesTable(D, cat) {
	return D.zones.map((zone) =>
		D.classes.map((cls) => {
			const allowed = RARITY_ORDER.map(() => []);
			const has = RARITY_ORDER.map(() => false);
			for (const sp of cat.species) {
				if (sp.biome !== zone.id) continue;
				has[sp.rarity] = true;
				if (CLASS_ORDER.indexOf(cls.id) >= CLASS_ORDER.indexOf(sp.minBlock)) allowed[sp.rarity].push(sp.id);
			}
			return { allowed, has };
		}),
	);
}

// IceLogic.fitTier with R35: the rolled tier when it has a species the class may hold, else the
// nearest tier of the zone's mix that has one (the more common on a tie), never a resting tier.
export function fitTier(zone, entry, rarity, resting) {
	const ok = (t) => zone.mix[t] > 0 && entry.allowed[t].length > 0 && !(resting && resting.has(t));
	if (ok(rarity)) return rarity;
	let best = -1;
	let bestDist = Infinity;
	for (let t = 0; t < entry.allowed.length; t++) {
		const d = Math.abs(t - rarity);
		if (d < bestDist && ok(t)) [best, bestDist] = [t, d];
	}
	return best;
}

// ---------------------------------------------------------------------------------------------------
// Rare rest clocks (R35, EconomyData.rare). Times in seconds of server time; a clock is the time its
// rest ends. Uniform whole seconds from the server's own stream `rng`.

const uniformSeconds = (rng, lo, hi) => Math.floor(lo * 60 + rng() * ((hi - lo) * 60 + 1));

export function newRestClocks(D, zones, rng, start = 0) {
	const R = D.rare;
	return zones.map(() => {
		const own = {};
		for (const [tier, range] of Object.entries(R.own)) own[RARITY_ORDER.indexOf(tier)] = start + uniformSeconds(rng, 0, range[0]);
		return { shared: start + uniformSeconds(rng, R.startShared[0], R.startShared[1]), own };
	});
}

// The Legendary-or-rarer tiers resting at time t (Legendary uses the shared clock only).
export function restingTiers(clock, t) {
	const out = new Set();
	for (let tier = LEGENDARY; tier < RARITY_ORDER.length; tier++) {
		if (clock.shared > t || (clock.own[tier] !== undefined && clock.own[tier] > t)) out.add(tier);
	}
	return out;
}

// A Legendary-or-rarer spawn at time t starts the shared rest and its own tier's rest (a rest only
// ever moves a clock later).
export function restSpawned(D, clock, tier, t, rng) {
	const R = D.rare;
	clock.shared = Math.max(clock.shared, t + uniformSeconds(rng, R.sharedMinutes[0], R.sharedMinutes[1]));
	const range = R.own[RARITY_ORDER[tier]];
	if (range) clock.own[tier] = Math.max(clock.own[tier] ?? 0, t + uniformSeconds(rng, range[0], range[1]));
}

// ---------------------------------------------------------------------------------------------------
// Follow slots (§3 Follow slots, EconomyData.follow): slot n (free + 1 .. max) costs prices[n - free - 1]
// and opens with zone zones[n - free - 1].

export function followSlot(D, n) {
	const F = D.follow;
	if (n <= F.free || n > F.max) return undefined;
	return { n, price: F.prices[n - F.free - 1], zone: D.zones.findIndex((z) => z.id === F.zones[n - F.free - 1]) };
}
