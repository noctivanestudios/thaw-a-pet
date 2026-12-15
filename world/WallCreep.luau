--!strict
-- The Radiant Scar's infection on the Polar face of the Polar-Scar wall, round the Scar's gate.
--
-- Spec rev 147 (SCAR-03; owner 2026-12-08: "on the wall before the entrance to the Sanctum stick these
-- holy patches, as if it slowly spreads, but for now it's still OK") and rev 153 laid gold and cream
-- patches on the face. Scar ground polish (owner 2026-12-09, `owner-wall-scar-gate.png`): those read as
-- beige square stickers stuck on the ice wall. The owner's answer: remove them; instead the wall itself is
-- "slightly infected" by the Scar, in the Scar wall's colours (its sandstone and its gold accent), as part
-- of the wall, not on top of it.
--
-- So the wall's face is rebuilt where the infection reaches. Each run's body (NW and NE, Biome.build) keeps
-- its place as the wall's core, set back FACE studs from the face; in front of it the face is one layer of
-- blocks FACE deep, flush with each other on the face plane: the infected clumps in the Scar's sandstone
-- tones and the ice between them. Two tapered silhouettes follow the gate's stonework, with forks
-- above the Polar foot ledges. Crests span both sides and stay ice. No decals, Neon, lights or emitters.
--
-- Built by world/World after every zone, from the built world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)

local WallCreep = {}

local M = Enum.Material
local hex = Color3.fromHex

WallCreep.ZONE = "polar" -- the infected face is this zone's exit wall, on its own side
WallCreep.FOLDER = "WallCreep" -- under the zone's Walls folder
WallCreep.FACE = 2.5 -- studs: depth of the rebuilt face
WallCreep.STONE = { hex("#D9D2C0"), hex("#E3D9C1"), hex("#CDC2A7") }
WallCreep.GOLD = hex("#E6B24A")
WallCreep.GOLD_MAX = 3 -- gold clumps per side at most
WallCreep.MAX_PARTS = 260

export type Wall = {
	faceZ: number, -- the face's plane (world z)
	normal: number, -- +1: the face looks to +z (the zone side)
	gateX: number, -- the gate opening's centre (world x)
	gateHalf: number, -- its half width
	runs: { { x0: number, x1: number } }, -- the wall's stretches either side of the gate
	height: number, -- the wall's lowest top
	body: { BasePart },
}

local function box(p: BasePart): (Vector3, Vector3)
	local cf, h = p.CFrame, p.Size / 2
	local e = Vector3.new(
		math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z,
		math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z,
		math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
	)
	return p.Position - e, p.Position + e
end

-- The wall at `zone`'s exit, from its built `Walls` folder: the two runs either side of the gate (NW and
-- NE, Biome.build), their face on the zone's side, the gate between them. Nil when the zone has no gate.
-- After the build the runs are the wall's core, set back from the face; their `FaceZ` keeps the face.
function WallCreep.wallOf(zoneRoot: Instance): Wall?
	local walls = zoneRoot:FindFirstChild("Walls")
	local nw = walls and walls:FindFirstChild("NW")
	local ne = walls and walls:FindFirstChild("NE")
	if not (nw and ne and nw:IsA("BasePart") and ne:IsA("BasePart")) then
		return nil
	end
	local lw, hw = box(nw)
	local le, he = box(ne)
	local face = nw:GetAttribute("FaceZ")
	-- the zone lies on +z of its exit wall (the chain runs towards -z)
	return {
		faceZ = if type(face) == "number" then face else math.max(hw.Z, he.Z),
		normal = 1,
		gateX = (hw.X + le.X) / 2,
		gateHalf = (le.X - hw.X) / 2,
		runs = { { x0 = lw.X, x1 = hw.X }, { x0 = le.X, x1 = he.X } },
		height = math.min(hw.Y, he.Y),
		body = { nw, ne },
	}
end

-- Studs from the gate opening's nearest edge to `x` along the wall (0 at the edge).
function WallCreep.fromGate(w: Wall, x: number): number
	return math.max(0, math.abs(x - w.gateX) - w.gateHalf)
end

-- Each step gives the outer distance in studs, then one or two (bottom, top, tone)
-- spans drawn on a 28-high elevation. Forks narrow independently and never rejoin.
-- Keep the distant limbs high enough to read across the ice piled at the foot.
local GOLD_TONE = 4 -- a small sandstone accent within a fork
local WEST = {
	{ 4, 0, 28, 1 },
	{ 7, 0, 26, 1 },
	{ 9, 2, 27, 1 },
	{ 12, 5, 25, 3 },
	{ 14, 7, 19, 3, 21, 26, GOLD_TONE },
	{ 17, 6, 17, 1, 23, 28, 2 },
	{ 19, 9, 16, 1, 24, 27, 2 },
	{ 23, 11, 18, 1 },
	{ 26, 12, 21, 2 },
	{ 28, 14, 22, 2 },
	{ 31, 13, 18, 1, 20, 24, 2 },
	{ 33, 12, 17, 1, 22, 25, 2 },
	{ 36, 13, 19, 1 },
	{ 40, 15, 21, 3 },
	{ 42, 17, 22, 3 },
	{ 45, 18, 21, 1 },
	{ 47, 16, 20, 1 },
	{ 50, 15, 18, 1 },
}
local EAST = {
	{ 3, 0, 28, 1 },
	{ 6, 0, 28, 1 },
	{ 10, 0, 25, 2 },
	{ 12, 2, 23, 2 },
	{ 15, 5, 24, 1 },
	{ 18, 7, 14, 3, 16, 26, 1 },
	{ 20, 6, 12, 3, 18, 27, 1 },
	{ 23, 8, 13, GOLD_TONE, 17, 24, 1 },
	{ 25, 10, 12, 3, 15, 23, 2 },
	{ 29, 13, 21, 2 },
	{ 32, 12, 19, 2 },
	{ 35, 14, 20, 1 },
	{ 37, 16, 23, GOLD_TONE },
	{ 41, 17, 24, 1 },
	{ 43, 15, 19, 3, 21, 26, 2 },
	{ 46, 13, 18, 3, 23, 27, 2 },
	{ 48, 14, 20, 3, 24, 26, 2 },
	{ 51, 16, 22, 1 },
	{ 55, 17, 24, 1 },
	{ 57, 19, 23, 1 },
	{ 60, 18, 21.5, 2 },
	{ 62, 16, 20, 2 },
	{ 65, 15, 19, 2 },
	{ 68, 16, 18, 2 },
}

-- Rebuilds the infected face into the zone's Walls folder (`WallCreep` inside it); returns that folder
-- (nil without the zone or its gate).
function WallCreep.build(biomes: Instance): Folder?
	local zone = biomes:FindFirstChild(`Biome_{WallCreep.ZONE}`)
	if not zone or not Biomes.byId[WallCreep.ZONE] then
		return nil
	end
	local w = WallCreep.wallOf(zone)
	if not w then
		return nil
	end
	local walls = zone:FindFirstChild("Walls") :: Instance
	local folder = Kit.folder(walls, WallCreep.FOLDER)
	folder:SetAttribute("Architectural", "the wall's face where the Scar's infection reaches")
	local faceZ = w.faceZ
	local back = faceZ - WallCreep.FACE
	local parts = 0
	for i, body in w.body do
		local run = w.runs[i]
		local side = if (run.x0 + run.x1) / 2 < w.gateX then -1 else 1
		local profile: { { number } } = if side < 0 then WEST else EAST
		local lo, hi = box(body)
		local h = hi.Y - lo.Y
		local len = run.x1 - run.x0
		-- the body becomes the core behind the face layer (same turn, thinner, moved back)
		local color, mat, variant = body.Color, body.Material, body.MaterialVariant
		local thick = hi.Z - lo.Z
		local local3 = body.CFrame:VectorToObjectSpace(Vector3.new(0, 0, 1))
		local across = if math.abs(local3.X) > 0.5 then "X" elseif math.abs(local3.Z) > 0.5 then "Z" else "Y"
		local size = body.Size
		local newThick = thick - WallCreep.FACE
		body.Size = if across == "X"
			then Vector3.new(newThick, size.Y, size.Z)
			else Vector3.new(size.X, size.Y, newThick)
		body.Position = Vector3.new(body.Position.X, body.Position.Y, (lo.Z + back) / 2)
		body:SetAttribute("FaceZ", faceZ)
		-- the face layer: columns from the gate edge outward; the leftover strip at the far end is ice
		local gateEdge = if side < 0 then run.x1 else run.x0
		local function xSpan(a: number, b: number): (number, number)
			if side < 0 then
				return gateEdge - b, gateEdge - a
			end
			return gateEdge + a, gateEdge + b
		end
		local function piece(name: string, x0: number, x1: number, y0: number, y1: number, tone: number)
			local p = Kit.part(
				folder,
				name,
				Vector3.new(x1 - x0, y1 - y0, WallCreep.FACE),
				CFrame.new((x0 + x1) / 2, lo.Y + (y0 + y1) / 2, (back + faceZ) / 2),
				if tone == 0 then color elseif tone == GOLD_TONE then WallCreep.GOLD else WallCreep.STONE[tone],
				{ material = if tone == 0 then mat else M.Sandstone }
			)
			p.MaterialVariant = if tone == 0 then variant else "TP_Sandstone"
			if tone > 0 then
				p:SetAttribute("Infected", true)
				p:SetAttribute(
					"FromGate",
					math.floor(math.min(math.abs(x0 - gateEdge), math.abs(x1 - gateEdge)) * 10 + 0.5) / 10
				)
			end
			parts += 1
		end
		local start = 0
		for _, step in profile do
			local stop = math.min(step[1], len)
			local x0, x1 = xSpan(start, stop)
			local y = 0
			for j = 2, #step, 3 do
				local bottom, top = step[j] / 28 * h, step[j + 1] / 28 * h
				if bottom > y then
					piece(`{body.Name}Face{parts + 1}`, x0, x1, y, bottom, 0)
				end
				piece(`{body.Name}Face{parts + 1}`, x0, x1, bottom, top, step[j + 2])
				y = top
			end
			if y < h then
				piece(`{body.Name}Face{parts + 1}`, x0, x1, y, h, 0)
			end
			start = stop
			if start >= len then
				break
			end
		end
		if start < len then
			local x0, x1 = xSpan(start, len)
			piece(`{body.Name}FaceEnd`, x0, x1, 0, h, 0)
		end
	end
	folder:SetAttribute("Clumps", 2)
	folder:SetAttribute("Parts", parts)
	folder:SetAttribute("LongSide", 1)
	return folder
end

return WallCreep
