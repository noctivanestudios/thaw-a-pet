--!strict
-- The Sun Gate (GAME_SPEC R34, ZON-09): the Sanctuary landmark carries 8 rays, one per biome in
-- Config/Biomes order. In a player's own view ray k is lit when their Bestiary has every species of
-- biome k discovered (the album in their replicated state snapshot; no remote). All 8 earn the title
-- Sunkeeper through the server's title rule (Config/Titles kind "biomes", TitleLogic.biomesComplete),
-- which counts the same thing. Nothing about it is sold. Pure: world/Landmarks builds the rays,
-- Controllers/SunGateController lights them, Systems/Seams sends the "ray" Field Note event.

local AlbumLogic = require(script.Parent.AlbumLogic)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Pets = require(script.Parent.Parent.Config.Pets)

local SunGateLogic = {}

SunGateLogic.RAYS = 8
SunGateLogic.TAG = "SunRay" -- CollectionService tag on each ray part (attribute SunRay = its biome index)
-- placeholder looks: a lit ray glows warm gold (Neon), a dim one is dull gold foil
SunGateLogic.LIT_COLOR = Color3.fromHex("#FFE7A0")
SunGateLogic.DIM_COLOR = Color3.fromHex("#8C7A4E")

-- Which rays are lit for an album (`profile.album` or the state snapshot's `album`): lit[k] for the
-- biome at Biomes.list[k]. Unknown or malformed albums light nothing.
function SunGateLogic.lit(album: any): { boolean }
	local found = AlbumLogic.foundByBiome(if type(album) == "table" then album else nil)
	local out = table.create(SunGateLogic.RAYS, false)
	for k, b in Biomes.list do
		if k > SunGateLogic.RAYS then
			break
		end
		local all = Pets.byBiome[b.id]
		out[k] = all ~= nil and #all > 0 and (found[b.id] or 0) >= #all
	end
	return out
end

-- How many rays are lit.
function SunGateLogic.count(album: any): number
	local n = 0
	for _, on in SunGateLogic.lit(album) do
		if on then
			n += 1
		end
	end
	return n
end

return SunGateLogic
