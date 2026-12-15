--!strict
-- Huddles (GAME_SPEC R37, §3 Huddles; spec revs 55, 56, 57, 60, 129; HDL-01). A huddle is a named set
-- of 2-4 species. It is revealed once the player has found (Bestiary) at least half its member species,
-- rounded up and never fewer than two; complete when every member species is found. Its effect is one
-- talent kind (Config/Talents) worth units x that kind's step, units = 2 x members - 1 + the
-- Legendary-or-rarer members (EconomyData.json `huddles`, provisional until ECO-03).
-- Fairy pairs use one flat unit instead (rev 177). Pond Pals give Heat. Tide Pool gives Overheat Limit (kind `capacity`) and Shell Club gives Cooling.
--
-- Place (spec rev 129, owner 2026-12-06: "Синергії є два види: ті коли пети за тобою йдуть, і ті коли
-- пети стоять на базі", two kinds: while the pets follow you, and while they stand on the base). Every
-- huddle has one `place`:
--   "follow"  active while one pet of every member species follows the player (R40; rev 60's rule);
--   "base"    active while one pet of every member species is on show on an active exhibit slot (R7).
-- Both places are represented in each zone. The Amber, Coral and Pine Heat sets use Common to
-- Rare pets, adding a way to reach the next ice class with the current heater.
--
-- Server only (ServerScriptService): R37 says a client receives nothing about a huddle before it is
-- revealed (no name, members, kind, place or count), so the catalogue never replicates; clients draw
-- only the server's view of their revealed huddles (Systems/Bonuses, Logic/HuddleLogic.view).
--
-- Ids are saved in profiles (`huddles[id]`): never rename or reuse one. tools/sim reads this file with a
-- regex: keep each huddle on one line in the form below.

local Huddles = {}

-- Reveal switch (R37): "half" (rev 56, the owner's choice) or "all" (revealed only when complete).
Huddles.REVEAL = "half" :: "half" | "all"

export type Place = "follow" | "base"

-- The places a huddle can act from (spec rev 129).
Huddles.PLACES = { "follow", "base" } :: { Place }

export type Huddle = {
	id: string,
	name: string,
	kind: string, -- Config/Talents kind
	place: Place, -- spec rev 129: where its members must be for it to act
	members: { string }, -- species ids
}

-- stylua: ignore start
Huddles.list = {
	{ id = "pondPals", name = "Pond Pals", kind = "heat", place = "follow", members = { "puddlehop", "lilynewt" } },
	{ id = "burrowBuddies", name = "Burrow Buddies", kind = "heat", place = "base", members = { "moss_bun", "acorn_squeak" } },
	{ id = "digCrew", name = "Dig Crew", kind = "coins", place = "follow", members = { "dusty_mole", "tunnel_ferret" } },
	{ id = "armourClub", name = "Armour Club", kind = "collector", place = "base", members = { "rollshell", "scaleroll" } },
	{ id = "tidePool", name = "Tide Pool", kind = "capacity", place = "base", members = { "pinch_crab", "tidestar", "shell_hermit" } },
	{ id = "reefWatch", name = "Reef Watch", kind = "thaw", place = "follow", members = { "coral_seahorse", "inky_octopus", "manta_glider" } },
	{ id = "nightShift", name = "Night Shift", kind = "catch", place = "follow", members = { "pine_bat", "night_moth", "moon_owl" } },
	{ id = "maskedBandits", name = "Masked Bandits", kind = "income", place = "base", members = { "striped_skunk", "masked_raccoon", "gorge_possum" } },
	{ id = "hearthKin", name = "Hearth Kin", kind = "heat", place = "base", members = { "ember_salamander", "cinder_chick", "coal_piglet", "spark_gecko" } },
	{ id = "skyfire", name = "Skyfire", kind = "heat", place = "follow", members = { "cinder_griffin", "obsidian_drake", "solar_phoenix" } },
	{ id = "glowPool", name = "Glow Pool", kind = "catch", place = "follow", members = { "glow_newt", "pale_cavefish", "frillgill_axolotl", "axolotl_king" } },
	{ id = "mushroomRing", name = "Mushroom Ring", kind = "collector", place = "base", members = { "spore_snail", "cap_toad", "puffcap_frog" } },
	{ id = "slideSquad", name = "Slide Squad", kind = "coins", place = "follow", members = { "snow_penguin", "walrus_pup", "comet_seal" } },
	{ id = "auroraHerd", name = "Aurora Herd", kind = "income", place = "base", members = { "arctic_kit", "aurora_reindeer", "starlight_moth" } },
	{ id = "templeKeepers", name = "Temple Keepers", kind = "income", place = "base", members = { "shrine_sparrow", "temple_mouse", "jade_carp", "guardian_lion_pup" } },
	{ id = "firstDawn", name = "First Dawn", kind = "income", place = "follow", members = { "templeback", "dawnmane_qilin", "lanternwhale" } },
	{ id = "owlParliament", name = "Owl Parliament", kind = "thaw", place = "follow", members = { "hootlet", "moon_owl", "seraph_owl" } },
	{ id = "shellClub", name = "Shell Club", kind = "cooling", place = "base", members = { "pebbleback", "geode_tortoise", "reef_turtle", "kiln_tortoise" } },
	{ id = "quarryLookouts", name = "Quarry Lookouts", kind = "heat", place = "base", members = { "lookout_meerkat", "quarry_shrew" } },
	{ id = "warmCurrents", name = "Warm Currents", kind = "heat", place = "base", members = { "stripefin", "bubble_jelly", "coral_seahorse" } },
	{ id = "pineCampfire", name = "Pine Campfire", kind = "heat", place = "follow", members = { "sap_slime", "firefly_beetle", "pine_marten" } },
	{ id = "lanternPatrol", name = "Lantern Patrol", kind = "cooling", place = "follow", members = { "moon_maid", "spore_snail" } },
	{ id = "airMail", name = "Air Mail", kind = "catch", place = "follow", members = { "cloud_courier", "snow_penguin" } },
	{ id = "dawnChorus", name = "Dawn Chorus", kind = "capacity", place = "follow", members = { "aurora_princess", "shrine_sparrow" } },
	{ id = "temperedBloom", name = "Tempered Bloom", kind = "heat", place = "follow", members = { "sir_briar", "cinder_chick" } },
} :: { Huddle }
-- stylua: ignore end

Huddles.byId = {} :: { [string]: Huddle }
-- species id -> the huddles it belongs to (a species may be in two)
Huddles.bySpecies = {} :: { [string]: { Huddle } }
for _, h in Huddles.list do
	assert(Huddles.byId[h.id] == nil, `duplicate huddle {h.id}`)
	assert(h.place == "follow" or h.place == "base", `huddle {h.id}: place must be "follow" or "base"`)
	Huddles.byId[h.id] = h
	for _, sp in h.members do
		local list = Huddles.bySpecies[sp]
		if not list then
			list = {}
			Huddles.bySpecies[sp] = list
		end
		table.insert(list, h)
	end
end

function Huddles.get(id: string): Huddle?
	return Huddles.byId[id]
end

return Huddles
