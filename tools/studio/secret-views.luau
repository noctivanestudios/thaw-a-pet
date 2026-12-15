--!strict
-- Fixed cameras for the SEC-02 visual check (docs/notes/SEC-01.md, Studio checklist). Run with Studio MCP
-- execute_luau in the EDIT datamodel after tools/studio/rebuild-edit-world.luau (World.install puts the
-- anchors in ServerStorage.SecretAnchors there too). Read-only apart from the camera.
--
--   VIEW = ""                         list every view (name, kind, camera position) and change nothing
--   VIEW = "sec.owlHollow:eye"        player eye: 5 studs over the prop's ground, in front of it (local -Z)
--   VIEW = "sec.lanternPath#2:high"   elevated: 22 studs up, 30 degrees round from the front, looking down
--   VIEW = "sec.echoCave:in"          hideouts only: a standing head on the secret's spot, facing out
--
-- The cameras are derived from each prop's pivot and bounding box, so they frame the same view in every
-- build even though Studio's layout differs from the offline one (Roblox's Random).
local VIEW = ""

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- an eye inside geometry or behind a wall in Studio's layout is replaced at run time by the nearest clear
-- one round its target (tools/studio/ClearEye, synced to ServerStorage.StudioTools; Studio review 2,
-- BUILD_VERSION 43); the hideouts' `:in` heads stay where they are (fixed). The list says "kept",
-- "moved" or "blocked".
local tools = ServerStorage:FindFirstChild("StudioTools")
local eyeModule = tools and tools:FindFirstChild("ClearEye")
assert(eyeModule, "no ServerStorage.StudioTools.ClearEye: Rojo has not synced it yet")
local ClearEye = (require :: any)(eyeModule:Clone())
type View = { eye: Vector3, target: Vector3, accept: Instance?, fixed: boolean? }

local anchors = ServerStorage:FindFirstChild("SecretAnchors")
local world = Workspace:FindFirstChild("World")
assert(anchors and world, "no ServerStorage.SecretAnchors or Workspace.World: run rebuild-edit-world first")

-- (owner 2026-12-09: the Forge's lava fall and its `sec.lavaFall:eye25` / `:far60` views are removed, and
-- the Birch hollow log with them)
local HIDEOUTS = { ["sec.owlHollow"] = true, ["sec.echoCave"] = true }

-- Extra views in the prop's pivot frame (front is local -Z): eye and target (none at present).
local EXTRA_VIEWS: { [string]: { [string]: { eye: Vector3, at: Vector3 } } } = {}

local function areaRoot(area: string): Instance?
	if area == "hub" then
		return world:FindFirstChild("Hub")
	end
	local biomes = world:FindFirstChild("Biomes")
	return biomes and biomes:FindFirstChild(`Biome_{area}`)
end

local function propOf(c: Instance): Model?
	local area = areaRoot(c:GetAttribute("Area") :: string)
	local at = c:GetAttribute("At") :: Vector3
	local best: Model?, bestD = nil, 20
	for _, d in (area :: Instance):GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") == c:GetAttribute("Kind") then
			local dist = (d:GetPivot().Position - at).Magnitude
			if dist < bestD then
				best, bestD = d, dist
			end
		end
	end
	return best
end

local views: { [string]: View } = {}
local lines: { string } = {}
for _, c in anchors:GetChildren() do
	local prop = propOf(c)
	if not prop then
		table.insert(lines, `{c.Name}: NO PROP FOUND`)
		continue
	end
	local pivot = prop:GetPivot()
	local box, size = prop:GetBoundingBox()
	local reach = math.max(size.X, size.Z) / 2
	local ground = pivot.Position.Y
	local look = box.Position
	local eyeAt = (pivot * CFrame.new(0, 0, -(reach + 10))).Position
	eyeAt = Vector3.new(eyeAt.X, ground + 5, eyeAt.Z)
	views[`{c.Name}:eye`] = { eye = eyeAt, target = look, accept = prop }
	local highAt = (pivot * CFrame.Angles(0, math.rad(30), 0) * CFrame.new(0, 0, -(reach + 30))).Position
	highAt = Vector3.new(highAt.X, ground + 22, highAt.Z)
	views[`{c.Name}:high`] = { eye = highAt, target = look, accept = prop }
	if HIDEOUTS[c.Name] then
		local spot = c:GetAttribute("At") :: Vector3
		local head = spot + Vector3.new(0, 4.5, 0)
		views[`{c.Name}:in`] = { eye = head, target = head + pivot.LookVector * 10, fixed = true }
	end
	for suffix, v in EXTRA_VIEWS[c.Name] or {} do
		local flat = CFrame.new(pivot.Position)
			* CFrame.Angles(0, math.atan2(-pivot.LookVector.X, -pivot.LookVector.Z), 0)
		views[`{c.Name}:{suffix}`] = CFrame.lookAt(flat:PointToWorldSpace(v.eye), flat:PointToWorldSpace(v.at))
	end
	table.insert(
		lines,
		string.format(
			"%-20s %-8s %-13s at (%.0f, %.0f, %.0f) %d parts",
			c.Name,
			tostring(c:GetAttribute("Area")),
			tostring(c:GetAttribute("Kind")),
			pivot.Position.X,
			pivot.Position.Y,
			pivot.Position.Z,
			#prop:GetDescendants()
		)
	)
end
table.sort(lines)

return ClearEye.run(views, VIEW, table.concat(lines, "\n"))
