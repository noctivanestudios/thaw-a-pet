--!strict
-- The parts of a comet's fall and impact (GAME_SPEC §11 comet blocks, rev 110; SOC-02-AC3). Effects/CometFall
-- on the client builds every part through here and adds the trail, sparks, lights, particles and tweens;
-- tests/RoundShapes.spec builds them offline and lints them, so no comet part can be round.
--
-- Closing fix 2026-12-10 (B1 F5; owner 2026-12-08, design/owner-input/2026-12-08-no-round-shapes.md: no
-- balls, circles or ovals): the head was a neon Ball, the flash a neon Ball and the shockwave a Cylinder
-- disc. Now the head is a neon cube leading with a corner, the flash a neon cube standing on a corner and
-- the shockwave a square frame of four flat neon bars (Logic/CometFallLogic.ringBars). Sizes and colours
-- stay CometFallLogic.FX (the same read and the same budget: one head, one flash, four bars, one holder).
-- Plain Block parts only: anchored, no collision, touch, query or shadow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CometFallLogic = require(ReplicatedStorage.Shared.Logic.CometFallLogic)

local CometParts = {}

local FX = CometFallLogic.FX

CometParts.PARTS = 7 -- head, flash, 4 shockwave bars, the burst holder

local function block(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- The falling head: a neon cube FX.head studs on an edge. Place it with `headFrame`.
function CometParts.head(parent: Instance): Part
	local p = block("Head", parent)
	p.Color = FX.headColor
	p.Size = Vector3.one * FX.head
	return p
end

-- The head's CFrame at `pos` falling along `face` (a unit vector): corner first along the fall.
function CometParts.headFrame(pos: Vector3, face: Vector3): CFrame
	return CFrame.lookAt(pos, pos + face) * CometFallLogic.CORNER
end

-- Where a point `local` in the fall's frame (x sideways, z along the fall) sits in the head's own space
-- (the trail's attachments stay sideways of the fall whatever the head's turn).
function CometParts.headLocal(point: Vector3): Vector3
	return CometFallLogic.CORNER:PointToObjectSpace(point)
end

-- The impact flash at `at`: a neon cube 4 studs on an edge, standing on a corner 2 studs up (it swells to
-- FX.flash.size and fades; the caller tweens Size and Transparency).
function CometParts.flash(parent: Instance, at: Vector3): Part
	local p = block("Flash", parent)
	p.Color = FX.headColor
	p.Size = Vector3.one * 4
	p.Transparency = 0.1
	p.CFrame = CFrame.new(at + Vector3.new(0, 2, 0)) * CometFallLogic.CORNER
	return p
end

-- The shockwave frame's centre: `at` lifted 0.3 studs, its sides square to the fall's heading `face`.
function CometParts.ringFrame(at: Vector3, face: Vector3): CFrame
	local centre = at + Vector3.new(0, 0.3, 0)
	local flat = Vector3.new(face.X, 0, face.Z)
	return if flat.Magnitude > 1e-3 then CFrame.lookAt(centre, centre + flat) else CFrame.new(centre)
end

-- The shockwave's four bars at its start size (FX.ring.from across, FX.ring.wall[1] wide) round `frame`
-- (`ringFrame`), in CometFallLogic.ringBars order. The caller tweens each to `ringTargets`.
function CometParts.ring(parent: Instance, frame: CFrame): { Part }
	local R = FX.ring
	local out: { Part } = {}
	for i, bar in CometFallLogic.ringBars(R.from, R.wall[1], R.thick) do
		local p = block(`Shockwave{i}`, parent)
		p.Color = R.color
		p.Transparency = 0.25
		p.Size = bar.size
		p.CFrame = frame * bar.offset
		out[i] = p
	end
	return out
end

-- Each bar's end Size and CFrame (FX.ring.to across, FX.ring.wall[2] wide), in `ring` order.
function CometParts.ringTargets(frame: CFrame): { { size: Vector3, cframe: CFrame } }
	local R = FX.ring
	local out = {}
	for i, bar in CometFallLogic.ringBars(R.to, R.wall[2], R.thick) do
		out[i] = { size = bar.size, cframe = frame * bar.offset }
	end
	return out
end

-- The invisible holder of the snow burst's emitters, 1 stud over `at`.
function CometParts.burst(parent: Instance, at: Vector3): Part
	local p = block("Burst", parent)
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = at + Vector3.new(0, 1, 0)
	return p
end

return CometParts
