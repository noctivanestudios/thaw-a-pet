--!strict
-- Round shapes in the world (owner 2026-12-08, design/owner-input/2026-12-08-no-round-shapes.md: no balls,
-- circles, ovals or cylinders in world models, stepped squares and rectangles as for the pets; "rework
-- all"; the map-wide pass of 2026-12-09, BUILD_VERSION 33). The code-built world is blocky: no Ball or
-- Cylinder part, no round SpecialMesh (Sphere, Cylinder, Head) and no CylinderMesh; a MeshPart, a
-- union or a FileMesh SpecialMesh counts too, since code cannot see its shape. World.lint adds one
-- failure per such part to its area (check "round"), so a build with one fails like any placement lint
-- failure (World.install strict, tests/World.spec, tests/RoundShapes.spec).
--
-- Allowlist: only exceptions the owner approved, each keyed by its path below the world root (area root
-- first, "/" between names, e.g. "Hub/HeatTower/Core"; a key is a Lua pattern matched against the whole
-- path) with the owner decision that approved it as the value. Record every entry in design/DECISIONS.md
-- too. None so far: the owner has approved no round world part.

local RoundLint = {}

RoundLint.ALLOW = {} :: { [string]: string }

-- SpecialMesh types (by name) that read round or cannot be checked
local ROUND_MESH = { Sphere = true, Cylinder = true, Head = true, FileMesh = true } :: { [string]: boolean }

export type Finding = { check: string, severity: string, kind: string, members: { string }, detail: string }

-- What makes `inst` round ("Ball", "Cylinder", "SpecialMesh:Sphere", "CylinderMesh", "MeshPart",
-- "UnionOperation"), or nil when it is not.
function RoundLint.kind(inst: Instance): string?
	if inst:IsA("Part") then
		local shape = (inst :: Part).Shape
		if shape == Enum.PartType.Ball or shape == Enum.PartType.Cylinder then
			return shape.Name
		end
		return nil
	end
	local cls = inst.ClassName
	if cls == "SpecialMesh" then
		local mt = (inst :: SpecialMesh).MeshType
		return if ROUND_MESH[mt.Name] then `SpecialMesh:{mt.Name}` else nil
	elseif cls == "CylinderMesh" or cls == "MeshPart" or cls == "UnionOperation" then
		return cls
	end
	return nil
end

-- `inst`'s path below `root` ("Hub/HeatTower/Core"); below the world's Biomes folder it starts at the
-- zone's root ("Biome_polar/Landmark/Globe/Ball").
function RoundLint.pathOf(inst: Instance, root: Instance?): string
	local names = {}
	local node: Instance? = inst
	while node and node ~= root do
		table.insert(names, 1, node.Name)
		local parent = node.Parent
		if parent and parent.Name == "Biomes" and node:GetAttribute("Biome") ~= nil then
			break
		end
		node = parent
	end
	return table.concat(names, "/")
end

-- The owner decision that allows `inst` to be round, or nil.
function RoundLint.allowed(inst: Instance, root: Instance?): string?
	local path = RoundLint.pathOf(inst, root)
	for pattern, reason in RoundLint.ALLOW do
		if string.match(path, `^{pattern}$`) then
			return reason
		end
	end
	return nil
end

-- A failure for every round part or mesh under `area` that the allowlist does not hold (`root`: the
-- world model the allowlist's paths start below; default the area's parent).
function RoundLint.check(area: Instance, root: Instance?): { Finding }
	local base = root or area.Parent
	local out: { Finding } = {}
	for _, d in area:GetDescendants() do
		local kind = RoundLint.kind(d)
		if kind and not RoundLint.allowed(d, base) then
			table.insert(out, {
				check = "round",
				severity = "fail",
				kind = kind,
				members = { RoundLint.pathOf(d, base) },
				detail = "a round part in the blocky world (owner 2026-12-08; stepped blocks instead)",
			})
		end
	end
	return out
end

return RoundLint
