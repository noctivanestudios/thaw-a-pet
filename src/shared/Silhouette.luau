--!strict
-- A generic creature stand-in: four plain shapes chosen by body plan, built from blocks, facing the
-- CFrame's LookVector, bottom centre at `cf`, never colliding. Used where a cheap model is the point
-- and the species' shape is not promised: other players' followers past the nearest full ones
-- (FollowerController, GAME_SPEC §4 Pets, §13) and a runner whose PetBuilder build failed
-- (CatchController). Never inside an ice block: spec rev 127 (owner 2026-12-06: the pet's silhouette
-- in the ice changed as he ran up) draws the species' own shape there at every distance
-- (IceController, Logic/IceLodLogic). `layout` and `bounds` are the same shape as plain boxes (no
-- Instances) for tests.

local IceLodLogic = require(script.Parent.Logic.IceLodLogic)

local Silhouette = {}

export type Shape = "quad" | "sitter" | "flyer" | "swimmer"

local SHAPE_OF: { [string]: Shape } = {
	quad = "quad",
	lizard = "quad",
	turtle = "quad",
	crab = "quad",
	snail = "quad",
	insect = "quad",
	hydra = "quad",
	sitter = "sitter",
	owl = "sitter",
	penguin = "sitter",
	frog = "sitter",
	seal = "sitter",
	blob = "sitter",
	bird = "flyer",
	bat = "flyer",
	crane = "flyer",
	wyvern = "flyer",
	fish = "swimmer",
	whale = "swimmer",
	ray = "swimmer",
	seahorse = "swimmer",
	serpent = "swimmer",
	jelly = "swimmer",
	octopus = "swimmer",
	star = "swimmer",
}

Silhouette.COLOR = Color3.fromHex("#1C2230")

-- A placed box of a shape: `cf` in the shape's frame (bottom centre, facing -Z), `size` in studs.
export type Piece = { name: string, cf: CFrame, size: Vector3 }

-- Pieces at scale 1: name, offset (x across, y up, z forwards), size, optional turn.
type Spec = { n: string, x: number, y: number, z: number, size: Vector3, turn: CFrame? }

local function spec(n: string, x: number, y: number, z: number, size: Vector3, turn: CFrame?): Spec
	return { n = n, x = x, y = y, z = z, size = size, turn = turn }
end

local V = Vector3.new
local SHAPES: { [Shape]: { Spec } } = {
	quad = {
		spec("Body", 0, 1.9, 0, V(2.2, 1.8, 3.6)),
		spec("Head", 0, 2.9, 2.1, V(1.9, 1.7, 1.7)),
		spec("EarL", -0.6, 4.0, 2.0, V(0.45, 0.8, 0.35)),
		spec("EarR", 0.6, 4.0, 2.0, V(0.45, 0.8, 0.35)),
		spec("LegFL", -0.7, 0.5, 1.2, V(0.6, 1.0, 0.6)),
		spec("LegFR", 0.7, 0.5, 1.2, V(0.6, 1.0, 0.6)),
		spec("LegBL", -0.7, 0.5, -1.2, V(0.6, 1.0, 0.6)),
		spec("LegBR", 0.7, 0.5, -1.2, V(0.6, 1.0, 0.6)),
		spec("Tail", 0, 2.4, -2.1, V(0.5, 0.5, 1.0)),
	},
	sitter = {
		spec("Body", 0, 1.3, 0, V(2.6, 2.6, 2.2)),
		spec("Head", 0, 3.4, 0.2, V(2.2, 1.9, 1.9)),
		spec("EarL", -0.7, 4.7, 0.1, V(0.5, 0.9, 0.35)),
		spec("EarR", 0.7, 4.7, 0.1, V(0.5, 0.9, 0.35)),
		spec("FootL", -0.7, 0.15, 0.9, V(0.8, 0.3, 0.9)),
		spec("FootR", 0.7, 0.15, 0.9, V(0.8, 0.3, 0.9)),
	},
	flyer = {
		spec("Body", 0, 1.8, 0, V(1.6, 1.8, 2.4)),
		spec("Head", 0, 3.1, 0.7, V(1.4, 1.3, 1.3)),
		spec("Beak", 0, 3.0, 1.6, V(0.4, 0.35, 0.6)),
		spec("WingL", -1.6, 2.3, 0, V(2.0, 0.3, 1.6), CFrame.Angles(0, 0, math.rad(25))),
		spec("WingR", 1.6, 2.3, 0, V(2.0, 0.3, 1.6), CFrame.Angles(0, 0, math.rad(-25))),
		spec("Legs", 0, 0.45, 0.1, V(0.9, 0.9, 0.35)),
		spec("Tail", 0, 1.5, -1.6, V(1.0, 0.3, 1.0)),
	},
	swimmer = {
		spec("Body", 0, 1.6, 0, V(1.6, 2.0, 3.8)),
		spec("Head", 0, 1.7, 2.2, V(1.4, 1.6, 1.0)),
		spec("Fin", 0, 3.0, -0.2, V(0.3, 1.0, 1.4)),
		spec("TailA", 0, 1.6, -2.3, V(0.3, 1.4, 0.8), CFrame.Angles(math.rad(30), 0, 0)),
		spec("TailB", 0, 1.6, -2.3, V(0.3, 1.4, 0.8), CFrame.Angles(math.rad(-30), 0, 0)),
		spec("FinL", -1.0, 1.0, 0.6, V(0.9, 0.25, 0.8), CFrame.Angles(0, 0, math.rad(35))),
	},
}

function Silhouette.shapeOf(plan: string): Shape
	return SHAPE_OF[plan] or "quad"
end

-- The pieces of `plan`'s shape in its own frame at scale `s` (1 = about 4 studs long). Pure: no
-- Instances.
function Silhouette.layout(plan: string, s: number): { Piece }
	local out: { Piece } = {}
	for _, p in SHAPES[Silhouette.shapeOf(plan)] do
		-- +z is forwards (the shape faces -Z)
		local at = CFrame.new(p.x * s, p.y * s, -p.z * s)
		table.insert(out, { name = p.n, cf = if p.turn then at * p.turn else at, size = p.size * s })
	end
	return out
end

-- Bounds (lo, hi) of `plan`'s shape at scale `s` in its own frame (pure).
function Silhouette.bounds(plan: string, s: number): (Vector3, Vector3)
	local boxes: { IceLodLogic.Box } = {}
	for _, p in Silhouette.layout(plan, s) do
		table.insert(boxes, { cf = p.cf, size = p.size })
	end
	return IceLodLogic.bounds(boxes, CFrame.identity)
end

-- `cf`: bottom centre, LookVector = where the creature faces. `s`: scale as in `layout`.
function Silhouette.build(parent: Instance, name: string, plan: string, cf: CFrame, s: number, color: Color3?): Model
	local m = Instance.new("Model")
	m.Name = name
	local c = color or Silhouette.COLOR
	for _, p in Silhouette.layout(plan, s) do
		local part = Instance.new("Part")
		part.Name = p.name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = c
		part.Size = p.size
		part.CFrame = cf * p.cf
		part.Parent = m
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

return Silhouette
