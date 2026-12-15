--!strict
-- Forge warm vents (GAME_SPEC R30 rev 39, §4 World; ZON-06). The Obsidian Forge gets Vents.count() (6) vents:
-- multi-part props (a sunken basalt mound, uneven rim stones, a glowing core under a dark grate)
-- tagged `WarmVent` with the attribute Biome, placed as decor in organic clumps of uneven size (3, 2, 1)
-- on open ground where the zone's ice blocks stand, never on the path, in a clearing, at the landmark,
-- the gates or the exit sightline (the zone's own decor rules), and clear of the other decor. The
-- server reads them (Systems/Vents.loadVents): a block whose centre is within 14 studs of a vent is
-- warm. Own Random stream (seed + STREAM), so the zone's other decor does not move. PlacementLint,
-- ConnectLint and CoplanarLint check them with the rest of the Dressing.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local VentLogic = require(ReplicatedStorage.Shared.Logic.VentLogic)

local Vents = {}

Vents.ZONE = "forge" -- the only zone with vents (R30)
Vents.CLUMPS = { 3, 2, 1 } -- members per clump: uneven sizes, Vents.count() in all (spec 4-6)
Vents.STREAM = 61 -- the vents' own Random stream: biome seed + this
Vents.CLUMP_GAP = 70 -- studs between clump centres
Vents.MEMBER_MIN, Vents.MEMBER_MAX = 12, 18 -- studs from one member to the next in a clump (warm disks overlap a little)
Vents.VENT_GAP = 6.5 -- studs between two vents at least
Vents.DECOR_GAP = 4 -- studs between a vent's footprint and another prop's footprint
Vents.DEPTH = { 0.18, 0.82 } -- zone depth band (0 = entry, 1 = exit) where blocks of every class stand
Vents.SIDE = 30 -- studs kept from the side walls

local M = Enum.Material
local hex = Color3.fromHex
local block = Props.block

function Vents.count(): number
	local n = 0
	for _, k in Vents.CLUMPS do
		n += k
	end
	return n
end

-- One warm vent: a sunken basalt mound with uneven rim stones round a glowing core under a grate, and
-- a soft orange light. Pivot on the ground at its centre (Props.finish).
function Vents.prop(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, zone: string): Model
	local m = Kit.model(parent, name)
	local cf = Props.frame(pos, yaw)
	local stone, dark, glow = hex("#3A3842"), hex("#26232C"), hex("#FF7A2E")
	block(m, "Mound", cf, Vector3.new(5.2, 1.2, 4.6) * s, 0, -0.2 * s, 0, 0, stone, M.Basalt)
	-- rim stones of different sizes and turns round the opening (never a regular ring)
	local rim = {
		{ size = Vector3.new(2.2, 1.9, 1.5), x = -1.9, z = -1.2, turn = 0.35 },
		{ size = Vector3.new(1.7, 1.5, 1.9), x = 1.8, z = -1.5, turn = 1.05 },
		{ size = Vector3.new(2.5, 1.35, 1.3), x = 1.6, z = 1.6, turn = 2.2 },
		{ size = Vector3.new(1.4, 1.7, 1.6), x = -1.7, z = 1.7, turn = 2.75 },
	}
	for i, r in rim do
		local shade = if i % 2 == 0 then Props.shade(stone, 1.12) else stone
		block(m, `Rim{i}`, cf, r.size * s, r.x * s, -0.2 * s, r.z * s, r.turn, shade, M.Basalt)
	end
	local core = block(m, "Core", cf, Vector3.new(2.4, 0.35, 2.1) * s, 0, 0.95 * s, 0, 0.12, glow, M.Neon)
	for i, x in { -0.55, 0.5 } do
		block(m, `Grate{i}`, cf, Vector3.new(0.3, 0.22, 2.5) * s, x * s, 1.22 * s, 0.05 * s, 0.12, dark, M.Metal)
	end
	block(m, "Ember", cf, Vector3.new(0.55, 0.45, 0.5) * s, -1.75 * s, 1.68 * s, -1.1 * s, 0.6, glow, M.Neon)
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 12
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = core
	local out = Props.finish(m, pos, yaw, "WarmVent")
	out:SetAttribute("Biome", zone)
	CollectionService:AddTag(out, VentLogic.TAG)
	return out
end

type Spot = { pos: Vector3, r: number }

-- The other decor's ground spots (centre and footprint radius) under `folder`.
local function decorSpots(folder: Instance): { Spot }
	local out: { Spot } = {}
	for _, d in folder:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil then
			local cf, size = d:GetBoundingBox()
			table.insert(out, { pos = cf.Position, r = math.max(size.X, size.Z) / 2 })
		end
	end
	return out
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

export type Area = {
	origin: Vector3, -- the zone's centre on the ground
	hx: number, -- half width (X)
	hz: number, -- half depth (Z)
	blocked: (Vector3) -> boolean, -- the zone's decor rule (path, clearings, gates, landmark, sightline)
}

-- Builds the zone's vents into `dressing` (nothing outside Vents.ZONE). Returns the vents placed.
function Vents.build(dressing: Instance, zone: string, seed: number, area: Area): { Model }
	if zone ~= Vents.ZONE then
		return {}
	end
	local rng = Random.new(seed + Vents.STREAM)
	local o, hx, hz = area.origin, area.hx, area.hz
	local others = decorSpots(dressing)
	local radius = 3.2 * 1.2 -- the largest vent's footprint radius
	local placed: { { pos: Vector3, yaw: number, s: number } } = {}
	local centres: { Vector3 } = {}
	local function free(p: Vector3): boolean
		if area.blocked(p) or math.abs(p.X - o.X) > hx - Vents.SIDE then
			return false
		end
		for _, q in others do
			if flat(p, q.pos) < q.r + radius + Vents.DECOR_GAP then
				return false
			end
		end
		for _, v in placed do
			if flat(p, v.pos) < Vents.VENT_GAP then
				return false
			end
		end
		return true
	end
	for _, want in Vents.CLUMPS do
		local done = false
		for _ = 1, 600 do
			local t = Vents.DEPTH[1] + rng:NextNumber() * (Vents.DEPTH[2] - Vents.DEPTH[1])
			local c = Vector3.new(o.X + (rng:NextNumber() * 2 - 1) * (hx - Vents.SIDE), 0, o.Z + hz - t * 2 * hz)
			local apart = true
			for _, q in centres do
				if flat(c, q) < Vents.CLUMP_GAP then
					apart = false
					break
				end
			end
			if apart and free(c) then
				local members = { c }
				local at, angle = c, rng:NextNumber() * math.pi * 2
				for _ = 2, want do
					local ok = false
					for _ = 1, 40 do
						angle += 1.2 + rng:NextNumber() * 1.9
						local d = Vents.MEMBER_MIN + rng:NextNumber() * (Vents.MEMBER_MAX - Vents.MEMBER_MIN)
						local p = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * d
						local clear = free(p)
						for _, q in members do
							if flat(p, q) < Vents.VENT_GAP then
								clear = false
							end
						end
						if clear then
							table.insert(members, p)
							at = p
							ok = true
							break
						end
					end
					if not ok then
						break
					end
				end
				if #members == want then
					for _, p in members do
						table.insert(placed, {
							pos = p,
							yaw = rng:NextNumber() * math.pi * 2,
							s = 0.85 + rng:NextNumber() * 0.35,
						})
					end
					table.insert(centres, c)
					done = true
					break
				end
			end
		end
		assert(done, `{zone}: no room for a clump of {want} warm vents`)
	end
	local folder = Kit.folder(dressing, "Vents")
	local out: { Model } = {}
	for i, v in placed do
		table.insert(out, Vents.prop(folder, `WarmVent{i}`, v.pos, v.yaw, v.s, zone))
	end
	return out
end

return Vents
