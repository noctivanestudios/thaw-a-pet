--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Exhibit size probe (spec rev 130, owner 2026-12-06: exhibit pets at their real relative size). For
-- every species and both ends of the size range it can roll (its smallest block class up to Core), the
-- pet's scale on the pen (PetLook.exhibitScale: the shared base scale, capped by the slot's room,
-- ExhibitLogic.slotRoom) for a typical slot and for the tightest one. Prints the capped species, from
-- which size the cap starts, and the drawn size range per size class.
--
--   lune run tools/sim/exhibit_size_probe.luau [baseScale] [tight]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local IceClasses = env.require(Shared.Config.IceClasses)
local IceLogic = env.require(Shared.Logic.IceLogic)
local PetLogic = env.require(Shared.Logic.PetLogic)
local ExhibitLogic = env.require(Shared.Logic.ExhibitLogic)
local PetLook = env.require(Shared.Logic.PetLook)
local ExhibitSize = env.require(Shared.Config.ExhibitSize)

local base = tonumber(process.args[1])
if base then
	ExhibitSize.baseScale = base
end

-- the sizes a species can roll: from its smallest block class's low end to the biggest class's top
local function sizeRange(spId: string): (number, number)
	local lo, hi = math.huge, 0
	for _, cls in IceClasses.list do
		if IceLogic.holds(cls.id, spId) then
			lo = math.min(lo, cls.size[1])
			hi = math.max(hi, cls.size[2])
		end
	end
	return lo, hi
end

-- the slot: 4 (front row, centre; most slots have its room) or the tightest room (nil) with `tight`
local slot = if process.args[2] == "tight" then nil else 4
local room = ExhibitLogic.slotRoom(slot)
print(
	string.format(
		"base scale %.2f; %s room: half-width %.2f, half-length %.2f, height %.2f",
		ExhibitSize.baseScale,
		if slot then `slot {slot}` else "tightest",
		room.halfWidth,
		room.halfLength,
		room.height
	)
)
for i = 1, 14 do
	local r = ExhibitLogic.slotRoom(i)
	print(string.format("  slot %d: %.2f / %.2f / %.2f", i, r.halfWidth, r.halfLength, r.height))
end

local byClass: { [string]: { lo: number, hi: number, n: number, capped: number, share: number } } = {}
local capped: { string } = {}
local checked, cappedN = 0, 0
for _, sp in Pets.list do
	local lo, hi = sizeRange(sp.id)
	local c = byClass[sp.sizeClass] or { lo = math.huge, hi = 0, n = 0, capped = 0, share = 0 }
	byClass[sp.sizeClass] = c
	-- the size where the cap starts: the largest uncapped size (bisection on the drawn scale)
	local function isCapped(sz: number): boolean
		local _, hit = PetLook.exhibitScale(sp.id, sz, slot)
		return hit
	end
	for _, sz in { lo, hi } do
		checked += 1
		local box = PetLogic.speciesBox(sp.id) * PetLogic.worldScale(sp.id, sz) -- (length, height, width)
		local drawn = PetLook.exhibitScale(sp.id, sz, slot) / PetLogic.worldScale(sp.id, sz)
		local longest = math.max(box.X, box.Y, box.Z) * drawn
		c.lo = math.min(c.lo, longest)
		c.hi = math.max(c.hi, longest)
		if isCapped(sz) then
			cappedN += 1
		end
	end
	c.n += 1
	if isCapped(hi) then
		c.capped += 1
		local a, b = lo, hi
		if isCapped(lo) then
			b = lo
		else
			for _ = 1, 30 do
				local m = (a + b) / 2
				if isCapped(m) then
					b = m
				else
					a = m
				end
			end
		end
		local share = (hi - b) / math.max(1e-9, hi - lo)
		c.share += share
		table.insert(capped, string.format("%s (%s) capped from size %.2f (%.0f%% of %.2f-%.2f)", sp.id, sp.sizeClass, b, share * 100, lo, hi))
	end
end

for _, line in capped do
	print("  " .. line)
end
print(string.format("%d of %d species x size ends capped; %d species capped at their top size", cappedN, checked, #capped))
for _, cls in { "tiny", "small", "medium", "large", "huge" } do
	local c = byClass[cls]
	if c then
		print(
			string.format(
				"  %-6s %2d species: largest side %.2f-%.2f studs on the pen; %d capped at the top size (mean %.0f%% of their range)",
				cls,
				c.n,
				c.lo,
				c.hi,
				c.capped,
				if c.capped > 0 then c.share / c.capped * 100 else 0
			)
		)
	end
end
