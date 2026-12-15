--!strict
-- Pet review gallery (CNT-01; block rework 2026-12-04): lays out catalogue pets built by PetBuilder
-- in a sandbox far from the world and moves the Studio camera to numbered shots for screenshots.
-- Run with Studio MCP execute_luau (datamodel_type "Edit") after Rojo has synced src/shared.
--
-- Every species gets a strip of four copies, left to right as the camera sees them: front, three
-- quarter, side (its right flank) and back, each scaled so its longest side is SETTINGS.unit
-- studs (SETTINGS.normalize = false keeps true relative sizes). Strips sit SETTINGS.perRow to a
-- row; rows are stacked upwards so one shot frames exactly one row. A name sign stands on the
-- front edge of each strip (SurfaceGui: Studio captures skip AlwaysOnTop billboards).
--
--   1. SETTINGS.shot = 0: build the gallery; the result lists every shot.
--   2. SETTINGS.shot = n: only move the camera to shot n (the gallery must exist), then capture.
--      Shots 1..rows frame the rows; the shots after them are head close-ups of SETTINGS.closeups
--      (the front copy, camera square on the face).
--   SETTINGS.ids = { "birch_fawn", ... } builds only those species (in catalogue order).
--   SETTINGS.clear = true removes the gallery.
-- The gallery folder is not Archivable: saving the place never stores it.
assert(game.PlaceId == 91425961797923, "wrong place")

local SETTINGS = {
	shot = 0,
	ids = {} :: { string }, -- empty: every species
	variant = "normal", -- "normal" | "frost" | "golden" | "crystal"
	silhouette = false, -- every pet in one dark tint (the ice silhouette read)
	normalize = true,
	unit = 5, -- studs, longest side of each copy when normalized
	perRow = 3, -- species per row (four copies each); one shot per row
	closeups = { "birch_fawn", "moss_bun", "puddlehop", "hootlet", "snow_penguin", "grotto_hydra" },
	origin = Vector3.new(6000, 400, 6000), -- far outside the world, above any terrain
	clear = false,
}

-- yaw of each copy (degrees; 0 faces the camera on the -Z side) and its label
local VIEWS = {
	{ yaw = 0, label = "front" },
	{ yaw = 35, label = "3/4" },
	{ yaw = 90, label = "side" },
	{ yaw = 180, label = "back" },
}
local PITCH = -8 -- camera pitch for row shots, degrees

local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local function camera(): Camera
	local cam = Workspace.CurrentCamera
	assert(cam, "no camera")
	return cam
end

-- a camera CFrame looking along +Z at `target`, far enough back to fit `width` x `height` studs
local function frameShot(target: Vector3, width: number, height: number, pitch: number): CFrame
	local cam = camera()
	local vfov = math.rad(cam.FieldOfView)
	local view = cam.ViewportSize
	local aspect = if view.Y > 0 then view.X / view.Y else 16 / 9
	local tanV = math.tan(vfov / 2)
	local dist = math.max(width / 2 / (tanV * aspect), height / 2 / tanV) * 1.08
	local rot = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.rad(pitch), 0, 0)
	local look = rot.LookVector
	return CFrame.new(target - look * dist) * rot
end

local folderOld = Workspace:FindFirstChild("PetGallery")

if SETTINGS.shot > 0 then
	assert(folderOld, "build the gallery first (SETTINGS.shot = 0)")
	local shot = folderOld:FindFirstChild(`Shot_{SETTINGS.shot}`)
	assert(shot and shot:IsA("CFrameValue"), `no shot {SETTINGS.shot}`)
	local cam = camera()
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = (shot :: CFrameValue).Value
	return `shot {SETTINGS.shot}: {shot:GetAttribute("Label")}`
end

if folderOld then
	folderOld:Destroy()
end
if SETTINGS.clear then
	return "gallery removed"
end

local shared = RS:FindFirstChild("Shared")
assert(shared, "Rojo has not synced Shared yet")
-- Edit-mode require caches modules: build from a fresh clone so the latest files are used
local fresh = shared:Clone()
fresh.Name = "PetGallerySharedClone"
fresh.Parent = SS

local ok, result = pcall(function(): string
	local PetBuilder = (require :: any)(fresh:FindFirstChild("PetBuilder"))
	local Pets = (require :: any)(fresh:FindFirstChild("Config"):FindFirstChild("Pets"))

	local wanted: { [string]: boolean }? = nil
	if #SETTINGS.ids > 0 then
		local w: { [string]: boolean } = {}
		for _, id in SETTINGS.ids do
			assert(Pets.byId[id], `unknown species {id}`)
			w[id] = true
		end
		wanted = w
	end
	local list = {}
	for _, sp in Pets.list do
		if wanted == nil or (wanted :: { [string]: boolean })[sp.id] then
			table.insert(list, sp)
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = "PetGallery"
	folder.Archivable = false
	folder:SetAttribute("Architectural", "CNT-01 gallery tool: a review grid, not world decor")

	-- the scale of each species: its longest side becomes `unit` (or the recipe size, unnormalized)
	local scales: { [string]: number } = {}
	local longest = 0
	for _, sp in list do
		local m = PetBuilder.build(sp.id)
		local size = math.max(
			m:GetAttribute("Width") :: number,
			m:GetAttribute("Length") :: number,
			m:GetAttribute("Height") :: number
		)
		m:Destroy()
		scales[sp.id] = if SETTINGS.normalize then SETTINGS.unit / size else 1
		longest = math.max(longest, if SETTINGS.normalize then SETTINGS.unit else size)
	end
	local cell = math.ceil(longest + 1.5)
	local strip = #VIEWS * cell
	local gap = 2
	local perRow = math.max(1, SETTINGS.perRow)
	local rows = math.ceil(#list / perRow)
	local rowWidth = perRow * strip + (perRow - 1) * gap
	-- rows are stacked so far apart that a row shot never sees the rows above or below
	local probe = frameShot(Vector3.zero, rowWidth + 2, longest + 3, 0)
	local rise = math.ceil(2 * probe.Position.Magnitude * math.tan(math.rad(camera().FieldOfView) / 2) + longest + 8)
	local label = if SETTINGS.silhouette then "silhouette" else SETTINGS.variant
	local tint = if SETTINGS.silhouette then Color3.fromRGB(34, 42, 58) else nil

	local shots: { { cf: CFrame, label: string } } = {}
	local fronts: { [string]: Model } = {}
	local counts = {}
	local failures = {}

	for r = 0, rows - 1 do
		local base = SETTINGS.origin + Vector3.new(0, r * rise, 0)
		local floor = Instance.new("Part")
		floor.Name = `Floor_{r + 1}`
		floor.Anchored = true
		floor.Material = Enum.Material.SmoothPlastic
		floor.Color = Color3.fromRGB(226, 236, 244)
		floor.Size = Vector3.new(rowWidth + 4, 1, cell + 4)
		floor.CFrame = CFrame.new(base + Vector3.new(rowWidth / 2, -0.5, cell / 2))
		floor.Parent = folder
		local names = {}
		for c = 0, perRow - 1 do
			local i = r * perRow + c + 1
			local sp = list[i]
			if not sp then
				break
			end
			table.insert(names, sp.id)
			-- the camera looks along +Z, so its right is -X: the first species sits at the highest X
			local x0 = (perRow - 1 - c) * (strip + gap)
			for vi, view in VIEWS do
				local centre = base + Vector3.new(x0 + (#VIEWS - vi + 0.5) * cell, 0, cell / 2)
				local built, model = pcall(PetBuilder.build, sp.id, SETTINGS.variant, {
					cframe = CFrame.new(centre) * CFrame.Angles(0, math.rad(view.yaw), 0),
					scale = scales[sp.id],
					tint = tint,
					name = `{sp.id}_{view.label}`,
				})
				if not built then
					table.insert(failures, `{sp.id}: {model}`)
					break
				end
				local m = model :: Model
				m.Parent = folder
				if vi == 1 then
					table.insert(counts, m:GetAttribute("PartCount") :: number)
					fronts[sp.id] = m
				end
			end

			local sign = Instance.new("Part")
			sign.Name = `Sign_{i}`
			sign.Anchored = true
			sign.CanCollide = false
			sign.Material = Enum.Material.SmoothPlastic
			sign.Color = Color3.fromRGB(250, 250, 252)
			sign.Size = Vector3.new(strip - 1, 0.9, 0.2)
			-- its front face (-Z) looks at the camera
			sign.CFrame = CFrame.new(base + Vector3.new(x0 + strip / 2, 0.45, -1.2))
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.PixelsPerStud = 40
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.LightInfluence = 0
			local text = Instance.new("TextLabel")
			text.BackgroundTransparency = 1
			text.Size = UDim2.fromScale(1, 1)
			text.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
			text.TextScaled = true
			text.TextColor3 = Color3.fromRGB(30, 34, 48)
			text.Text = `{sp.id} ({sp.plan}): front | 3/4 | side | back`
			text.Parent = gui
			gui.Parent = sign
			sign.Parent = folder
		end
		local target = base + Vector3.new(rowWidth / 2, longest * 0.45, cell / 2)
		table.insert(shots, {
			cf = frameShot(target, rowWidth + 2, longest + 3, PITCH),
			label = `row {r + 1}: {table.concat(names, ", ")}`,
		})
	end

	-- head close-ups: square on the face of the front copy
	for _, id in SETTINGS.closeups do
		local m = fronts[id]
		if not m then
			continue
		end
		local head = (m:FindFirstChild("Head") or m:FindFirstChild("Body")) :: BasePart
		local h = head.Size
		local cf = frameShot(head.CFrame.Position, math.max(h.X, h.Y) * 2.2, math.max(h.X, h.Y) * 1.8, 0)
		table.insert(shots, { cf = cf, label = `close-up: {id} head` })
	end

	for i, shot in shots do
		local v = Instance.new("CFrameValue")
		v.Name = `Shot_{i}`
		v.Value = shot.cf
		v:SetAttribute("Label", shot.label)
		v.Parent = folder
	end
	folder.Parent = Workspace

	table.sort(counts)
	local median = counts[math.max(1, (#counts + 1) // 2)]
	local lines = {
		`pets={#counts} ({label}) unit={SETTINGS.unit} normalize={SETTINGS.normalize}, parts min={counts[1]} median={median} max={counts[#counts]}`,
		`failures={#failures} {table.concat(failures, "; ")}`,
		`shots={#shots} (run again with SETTINGS.shot = n, then capture):`,
	}
	for i, shot in shots do
		table.insert(lines, `  {i}. {shot.label}`)
	end
	return table.concat(lines, "\n")
end)

fresh:Destroy()
if not ok then
	local partial = Workspace:FindFirstChild("PetGallery")
	if partial then
		partial:Destroy()
	end
	error(`pet gallery failed: {result}`)
end
return result
