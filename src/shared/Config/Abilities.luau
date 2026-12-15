--!strict
-- Abilities registry (GAME_SPEC §4 Extension seams, ARC-01). Data, not a framework: an ability is
-- an id, who has it (player or pet), what grants it, and either stat modifiers (Config/Modifiers
-- ids) or a named server effect that the owning system implements. Rev 55 (R38): the owner defined
-- the pet abilities, the six follower skills below (rev 106: seven, with Frost aura) (kind "pet", granted by the species that carry them;
-- numbers in EconomyData.json `skills`, applied by Logic/BonusLogic and Systems/Bonuses).
--
-- Adding a player ability: add an entry here; if it only changes stats, list its modifier ids and
-- add those entries to Config/Modifiers; if it changes a rule, give it an `effect` name and handle
-- that name in the system that owns the rule (Ice for thaw effects, Catch for catch effects).

export type Ability = {
	id: string,
	kind: "player" | "pet",
	name: string,
	-- "unlock": a game pass key; "pet" (rev 55): the species whose pet grants it while following
	grantedBy: { kind: string, key: string?, species: { string }? },
	modifiers: { string }?, -- Config/Modifiers ids this ability turns on
	effect: string?, -- named server effect handled by the owning system
	summary: string,
}

local Abilities = {}

Abilities.list = {
	{
		id = "wideBeam",
		kind = "player",
		name = "Wide Beam",
		grantedBy = { kind = "unlock", key = "wideBeam" },
		modifiers = { "wideBeam.width" }, -- rev 69: speed-like, never widens the contact
		summary = "Thaw lines 1/1.4 as wide: every line melts 40% faster.",
	},
	{
		id = "twinBeam",
		kind = "player",
		name = "Twin Beam",
		grantedBy = { kind = "unlock", key = "twinBeam" },
		effect = "seamSpill", -- TraceLogic `twin` (rev 69): melting one line melts the same share of the next open line
		summary = "Melting one line also melts the next open line of the layer by the same share.",
	},
	-- Pet meta (spec rev 55, R38; SKL-01): the follower skills. Each works only while a pet of one of
	-- its species follows its owner; strength s = rarity units regardless of stars (rev 182); the same
	-- skill from several followers does not stack (the strongest only, rev 60). `effect` names the
	-- rule BonusLogic computes and Systems/Bonuses applies.
	{
		id = "magnet",
		kind = "pet",
		name = "Magnet",
		grantedBy = { kind = "pet", species = { "longsnout", "golden_monkey" } },
		effect = "magnet",
		summary = "The pen collector pays into the wallet by itself every 12 / s minutes (at most every 3).",
	},
	{
		id = "sureFoot",
		kind = "pet",
		name = "Sure-foot",
		-- rev 148: Mist Steed (Polar Legendary)
		grantedBy = { kind = "pet", species = { "silverbirch_stag", "snow_hare", "mist_steed" } },
		effect = "sureFoot",
		summary = "Walk speed +3% x s (at most +12%); steadier footing on slick ice.",
	},
	{
		id = "wideNet",
		kind = "pet",
		name = "Wide net",
		grantedBy = { kind = "pet", species = { "manta_glider", "cloud_crane", "cloud_courier" } },
		effect = "wideNet",
		summary = "Net radius +5% x s (at most +25%).",
	},
	{
		id = "hearth",
		kind = "pet",
		name = "Hearth",
		grantedBy = { kind = "pet", species = { "flare_fennec", "solar_phoenix", "aurora_princess" } },
		effect = "hearth",
		summary = "Thaw help +3% x s (at most +15%) for the owner and every player near them.",
	},
	{
		id = "keenNose",
		kind = "pet",
		name = "Keen nose",
		grantedBy = { kind = "pet", species = { "howl_wolf", "nightveil_kitsune", "moon_maid" } },
		effect = "keenNose",
		summary = "Marks the rarest block nearby that the owner can thaw now (80 + 20 x s studs, at most 200).",
	},
	{
		id = "steady",
		kind = "pet",
		name = "Steady",
		-- rev 148: Radiant Sentinel (Radiant Scar Epic, inner part only)
		grantedBy = { kind = "pet", species = { "kiln_tortoise", "radiant_sentinel" } },
		effect = "steady",
		summary = "The catch ring drains slower outside the net and later.",
	},
	-- Rev 106 (R38, R44; OVH-03): Cooling for the owner and every player within 20 studs of the owner,
	-- the strongest near a player only, fixed at the start of each attempt (Systems/Bonuses.toolStats).
	{
		id = "frostAura",
		kind = "pet",
		name = "Frost aura",
		grantedBy = { kind = "pet", species = { "walrus_pup", "beluga", "sir_briar" } },
		effect = "frostAura",
		summary = "Overheat cost -4% x s (at most -20%) for the owner and every player near them.",
	},
} :: { Ability }

Abilities.byId = {} :: { [string]: Ability }
for _, a in Abilities.list do
	assert(Abilities.byId[a.id] == nil, `duplicate ability {a.id}`)
	Abilities.byId[a.id] = a
end

-- Pet abilities by species id (rev 55, R38): the follower skill a species carries. A species has at
-- most one skill, and a skill species has no talent (Config/Talents).
Abilities.pet = {} :: { [string]: Ability }
-- The follower skills in display order (Config/Abilities list order).
Abilities.skills = {} :: { Ability }
for _, a in Abilities.list do
	if a.kind == "pet" then
		table.insert(Abilities.skills, a)
		local species: { string } = a.grantedBy.species or {}
		for _, sp in species do
			assert(Abilities.pet[sp] == nil, `species {sp} has two skills`)
			Abilities.pet[sp] = a
		end
	end
end

function Abilities.get(id: string): Ability
	local a = Abilities.byId[id]
	assert(a, `unknown ability {id}`)
	return a
end

return Abilities
