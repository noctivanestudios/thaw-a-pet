--!strict
-- Forge warm vents (GAME_SPEC R30, rev 39; ZON-06 "Forge warm vents" since spec rev 106). Server-owned;
-- moved out of the retired Systems/Overdrive (OVH-02) unchanged:
--
-- * The world builder tags the Forge's vent props `WarmVent` (attribute Biome, world/Vents). Ice.start
--   calls `loadVents` before the first fill.
-- * A block is warm when it is placed within 14 studs (horizontal) of a vent of its own zone: block
--   attribute `Warm` (the chip's flame mark), decided once (`placed`, from Ice.spawnBlock).
-- * The x1.2 reaches the thaw through `flags` (Config/Modifiers `warmVent`) in Ice.speedFor, inside the
--   R14 x40 cap. Vents never change the overheat meter, a capacity or the R45 band, and are never sold.
-- * A caught prize from a warm block carries the Field Notes flag `warm` (Notes.catchFlags).
--
-- Ice requires this module, so it requires neither Ice nor Achievements nor QA at load (Achievements -> QA -> Ice):
-- Achievements and QA are required in `start`.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local VentLogic = require(ReplicatedStorage.Shared.Logic.VentLogic)

local Vents = {}

-- warm block ids are kept this long for the catch flag (a chase and its re-freezes end well before)
Vents.WARM_KEEP = 3600

local vents: { [string]: { Vector3 } } = {} -- zone id -> vent centres
local warmIds: { [string]: number } = {} -- block id -> os.clock() when it was placed warm

-- Vent centres by zone from the built world (props tagged WarmVent with attribute Biome). Called by
-- Ice.start before the first fill, so every zone block placed after it is judged.
function Vents.loadVents(): number
	table.clear(vents)
	local n = 0
	for _, inst in CollectionService:GetTagged(VentLogic.TAG) do
		local zone = inst:GetAttribute("Biome")
		if type(zone) == "string" and Biomes.byId[zone] and inst:IsDescendantOf(Workspace) then
			local pos = if inst:IsA("Model")
				then inst:GetPivot().Position
				elseif inst:IsA("BasePart") then inst.Position
				else nil
			if pos then
				local list = vents[zone] or {}
				vents[zone] = list
				table.insert(list, pos)
				n += 1
			end
		end
	end
	return n
end

-- The vent centres of a zone (tests, QA).
function Vents.vents(zone: string): { Vector3 }
	return table.clone(vents[zone] or {})
end

-- Ice.spawnBlock: decides once whether the block is warm (its centre within VentLogic.RADIUS of a vent
-- of its own zone) and sets the block attribute `Warm`. Returns it.
function Vents.placed(blockId: string, zone: string, part: BasePart): boolean
	local list = vents[zone]
	local warm = list ~= nil and VentLogic.warmAt(part.Position, list)
	if warm then
		part:SetAttribute("Warm", true)
		warmIds[blockId] = os.clock()
	end
	return warm
end

-- The flags for a thaw speed: the player's perk flags plus `warm` for a warm block (Config/Modifiers;
-- StatLogic keeps the x40 cap). A new table; `base` is unchanged.
function Vents.flags(base: { [string]: any }, part: BasePart?): { [string]: any }
	local flags = table.clone(base)
	if part and part:GetAttribute("Warm") == true then
		flags.warm = true
	end
	return flags
end

-- Notes.catchFlags reader: a prize caught from a warm block (its last block, also a re-frozen one).
local function warmFlag(prize: any): { [string]: boolean }?
	local id = if type(prize) == "table" then prize.blockId else nil
	if type(id) == "string" and warmIds[id] then
		return { warm = true }
	end
	return nil
end

function Vents.start()
	local notes = require(script.Parent.Achievements) :: any -- rev 111: was Systems/Notes
	table.insert(notes.catchFlags, warmFlag)
	-- warm ids are only needed while their prize can still be caught
	task.spawn(function()
		while true do
			task.wait(300)
			local cut = os.clock() - Vents.WARM_KEEP
			for id, at in warmIds do
				if at < cut then
					warmIds[id] = nil
				end
			end
		end
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register("vents", "vents() WarmVent centres per zone and the warm blocks now (ZON-06)", function(): any
		local out: { [string]: any } = {}
		for zone, list in vents do
			out[zone] = #list
		end
		local warm = 0
		for _ in warmIds do
			warm += 1
		end
		return { vents = out, warmPlaced = warm, players = #Players:GetPlayers() }
	end)
end

return Vents
