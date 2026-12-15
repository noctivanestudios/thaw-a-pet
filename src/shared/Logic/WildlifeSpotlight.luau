--!strict
-- Opt-in catalogue. New season, event and promotional pets are never picked up by rarity alone.
local Shared = script.Parent.Parent
local Pets = require(Shared.Config.Pets)
local PetTypes = require(Shared.Config.PetTypes)
local Rarities = require(Shared.Config.Rarities)

local Spotlight = {}
Spotlight.INTERVAL = 36
-- Mix habitats and silhouettes rather than stepping through the Bestiary by number.
local regular = {
	"elderbark_bear",
	"ice_wyvern",
	"solar_phoenix",
	"pearl_leviathan",
	"golden_monkey",
	"drillhorn",
	"grotto_hydra",
	"nightveil_kitsune",
	"templeback",
	"cinder_griffin",
	"beluga",
	"axolotl_king",
	"antler_moose",
	"star_koi_dragon",
	"obsidian_drake",
	"highfin_orca",
	"aurora_leviathan",
	"clockwork_centipede",
	"halo_unicorn",
	"hypno_chameleon",
	"star_mammoth",
	"shieldhorn",
	"tusk_narwhal",
	"gilled_hellbender",
	"mist_steed",
	"sphinx_cat",
	"starback_boar",
	"anvil_bull",
	"dream_tapir",
	"crowned_slime",
	"eclipse_owlbear",
	"myco_basilisk",
	"amberheart_wyrm",
	"moon_rabbit",
	"ironclad_golem",
	"comet_seal",
	"cloud_crane",
	"spore_dragon",
	"musk_ox",
	"dawnmane_qilin",
	"ember_ram",
	"seraph_owl",
	"polar_cub",
	"lanternwhale",
}
local pool: { Pets.Species } = {}
for _, id in regular do
	local sp = Pets.listed(id)
	if
		sp
		and not sp.conditions
		and not PetTypes.has(id, "Fairy")
		and Rarities.byId[sp.rarity].tier >= Rarities.byId.legendary.tier
	then
		table.insert(pool, sp)
	end
end
Spotlight.pool = table.freeze(pool)

function Spotlight.at(serverTime: number): (Pets.Species?, number)
	if #pool == 0 then
		return nil, 0
	end
	local slot = serverTime / Spotlight.INTERVAL
	return pool[1 + math.floor(slot) % #pool], slot % 1
end
return Spotlight
