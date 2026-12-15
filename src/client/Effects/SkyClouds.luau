--!strict
-- Blocky clouds (Config/SkyData, Logic/SkyLogic; owner 2026-12-04 night: one layer, "секції - квадрати
-- одного розміру", 3-15 sections, never overlapping, nothing symmetric, rounded where a corner sticks out,
-- balanced, with depth, 75 % visible, moving slowly). Client-only: each cloud is ONE closed mesh built at
-- start (AssetService EditableMesh -> MeshPart, Neon, self-lit), so there are no faces inside it and the
-- transparency is even. If the engine refuses editable meshes (a published game without "Enable Mesh /
-- Image APIs", or the device's editable memory budget is spent) the cloud falls back to non-overlapping
-- Neon blocks with square corners. Every frame each cloud hangs where its layer's wind has carried it in
-- the world (server time, so every client sees the same sky), wrapped round a square field centred on the
-- camera, at the sky rig's height plus its own altitude, in one BulkMoveTo; a cloud fades out before the
-- field's edge so the wrap never pops, and before it reaches a tall landmark (owner 2026-12-10: no cloud
-- through the Heartwood's tree; SkyData.KEEP_CLEAR). The weather (10 Hz) sets how many show (by rank in
-- each layer) and their colour; Low effects shows fewer. Rev 108 (owner 2026-12-05): two layers at their own heights and
-- speeds (the near one faster: parallax), a size mix, and a grey-blue underside as vertex colours
-- (SkyData.TONE x the part's colour; the fallback blocks take the underside's tone half way out).

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SkyData = require(ReplicatedStorage.Shared.Config.SkyData)
local SkyLogic = require(ReplicatedStorage.Shared.Logic.SkyLogic)

local SkyClouds = {}

type Built = {
	cloud: SkyLogic.Cloud,
	parts: { BasePart },
	shown: boolean, -- the weather's share includes it
	fade: number, -- the fade step drawn (0..SkyData.FADE_STEPS)
	weight: number, -- smoothly crosses a weather threshold
	offsets: { Vector3 }, -- local centres for fallback blocks
}

local built: { Built } = {}
local parts: { BasePart } = {} -- visible parts only
local lastTime: number? = nil
local storm = 0
local frames: { CFrame } = {} -- reused for BulkMoveTo
local color = SkyData.DAY
local share, lowFx = 0, false

local function style(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 1
end

-- the fallback blocks have no vertex colours: they take the underside's tone half way out, x the colour
local BLOCK_TONE = SkyLogic.tone(0.5)

local function paint(b: Built)
	local alpha = SkyLogic.alpha(b.fade, storm)
	for _, p in b.parts do
		p.Color = if p:IsA("MeshPart")
			then color
			else Color3.new(color.R * BLOCK_TONE.R, color.G * BLOCK_TONE.G, color.B * BLOCK_TONE.B)
		p.Transparency = alpha
	end
end

-- The cloud's mesh as a MeshPart, or nil when the engine refuses editable meshes. The whole build is
-- guarded: without "Allow Mesh / Image APIs" (Experience Settings > Security; Creator Dashboard "Enable
-- Mesh / Image APIs") CreateEditableMesh still succeeds and AddVertex throws (gate 10). After one refusal
-- no further cloud tries.
local refused = false
local function meshPart(cloud: SkyLogic.Cloud): MeshPart?
	if refused then
		return nil
	end
	local em: EditableMesh? = nil
	local ok, part = pcall(function(): MeshPart
		local made = AssetService:CreateEditableMesh()
		assert(made, "editable memory budget spent")
		em = made
		local mesh = SkyLogic.mesh(cloud.cells, cloud.section)
		local ids = table.create(#mesh.verts)
		local tones = table.create(#mesh.verts) -- a colour id per vertex (one per distinct tone)
		local colors: { [string]: number } = {}
		for i, v in mesh.verts do
			ids[i] = made:AddVertex(v)
			local tone = mesh.tones[i]
			local k = string.format("%.3f,%.3f,%.3f", tone.R, tone.G, tone.B)
			local c = colors[k]
			if not c then
				c = made:AddColor(tone, 1)
				colors[k] = c
			end
			tones[i] = c
		end
		-- one colour id per face corner, in the face's vertex order (EditableMesh:SetFaceColors)
		for _, t in mesh.tris do
			local face = made:AddTriangle(ids[t[1]], ids[t[2]], ids[t[3]])
			made:SetFaceColors(face, { tones[t[1]], tones[t[2]], tones[t[3]] })
		end
		-- the editable memory budget holds only a few clouds (gate 10: 8 of 37): turn the finished mesh into
		-- opaque content and free the editable copy (EditableMesh docs, "Memory limits")
		local result, opaque = AssetService:CreateDataModelContentAsync(Content.fromObject(made))
		local frozen = result == Enum.CreateContentResult.Success
		local source: Content = if frozen then opaque else Content.fromObject(made)
		local meshed = AssetService:CreateMeshPartAsync(source, { CollisionFidelity = Enum.CollisionFidelity.Box })
		if frozen then
			made:Destroy()
			em = nil
		end
		return meshed
	end)
	if ok then
		return part
	end
	refused = true
	local made = em
	if made then
		made:Destroy()
	end
	warn(`[sky] editable meshes refused ({part}): clouds drawn as square blocks`)
	return nil
end

-- The fallback: the outline's non-overlapping rectangles as Neon blocks (square corners).
local function blocks(cloud: SkyLogic.Cloud): { BasePart }
	local S = cloud.section
	local w, d = 0, 0
	for _, c in cloud.cells do
		w, d = math.max(w, c[1] + 1), math.max(d, c[2] + 1)
	end
	local out: { BasePart } = {}
	for _, q in SkyLogic.slabs(cloud.cells) do
		local p = Instance.new("Part")
		p.Size = Vector3.new((q[3] - q[1] + 1) * S, SkyData.THICK, (q[4] - q[2] + 1) * S)
		local x = (q[1] + q[3] + 1) / 2 * S - w * S / 2
		local z = (q[2] + q[4] + 1) / 2 * S - d * S / 2
		p:SetAttribute("Offset", Vector3.new(x, 0, z))
		table.insert(out, p)
	end
	return out
end

local function add(b: Built, folder: Instance)
	for _, p in b.parts do
		p.Name = "Cloud"
		style(p)
		local off = p:GetAttribute("Offset")
		table.insert(b.offsets, if typeof(off) == "Vector3" then off else Vector3.zero)
	end
	b.shown = SkyLogic.shows(b.cloud, share, lowFx)
	paint(b)
	for _, p in b.parts do
		p.Parent = folder
	end
	table.insert(built, b)
end

-- Builds the clouds over the next frames (each mesh part yields); they join the sky as they are made.
function SkyClouds.build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "SkyClouds"
	folder.Parent = parent
	task.spawn(function()
		for _, cloud in SkyLogic.clouds() do
			local list: { BasePart }
			local part = meshPart(cloud)
			if part then
				list = { part }
			else
				list = blocks(cloud)
			end
			add({ cloud = cloud, parts = list, shown = false, fade = 0, weight = 0, offsets = {} }, folder)
			task.wait()
		end
	end)
end

-- Every frame: each cloud where its layer's wind has carried it, round the camera `cam`, its underside at
-- its own altitude above `baseY` (the sky rig's lagged height); its fade when it changes a step: the edge
-- fade, none over a clear-sky zone (spec rev 143, the Sanctuary) and none through a tall landmark (owner
-- 2026-12-10, the Heartwood's tree: SkyData.KEEP_CLEAR), all in SkyLogic.seen.
function SkyClouds.follow(cam: Vector3, baseY: number)
	local t = Workspace:GetServerTimeNow()
	local dt = math.clamp(t - (lastTime or t), 0, 0.1)
	lastTime = t
	local n = 0
	for _, b in built do
		if not b.shown and b.weight <= 0 then
			continue
		end
		b.weight = SkyLogic.blend(b.weight, b.shown, dt)
		local c = b.cloud
		local at = SkyLogic.centre(c, cam, t, baseY)
		local step = SkyLogic.step(SkyLogic.seen(c, at, cam) * b.weight)
		if step ~= b.fade then
			b.fade = step
			paint(b)
		end
		if step > 0 then
			for i, part in b.parts do
				n += 1
				parts[n] = part
				frames[n] = CFrame.new(at + b.offsets[i])
			end
		end
	end
	while #parts > n do
		table.remove(parts)
		table.remove(frames)
	end
	if n > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- 10 Hz: the weather's share of clouds (0..1), their colour, Low effects.
function SkyClouds.setLook(newShare: number, tint: Color3, low: boolean)
	share, lowFx = newShare, low
	local recolor = (tint.R - color.R) ^ 2 + (tint.G - color.G) ^ 2 + (tint.B - color.B) ^ 2 > 6e-5
	local strength = SkyLogic.storm(newShare, tint)
	local repaint = recolor or math.abs(strength - storm) > 0.005
	if repaint then
		color = tint
		storm = strength
	end
	for _, b in built do
		b.shown = SkyLogic.shows(b.cloud, share, low)
		if repaint and b.fade > 0 then
			paint(b)
		end
	end
end

-- For checks: clouds in the set, clouds drawn, and how many fell back to blocks.
function SkyClouds.counts(): (number, number, number)
	local on, fallback = 0, 0
	for _, b in built do
		on += if b.fade > 0 then 1 else 0
		fallback += if b.parts[1]:IsA("MeshPart") then 0 else 1
	end
	return #built, on, fallback
end

return SkyClouds
