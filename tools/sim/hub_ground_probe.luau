--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Hub walk-surface seams (owner 2026-12-09: "in the hub, see this layer overlap? it's a problem"). Builds
-- the hub offline (world_env.luau, the palette applied like World's build) and reports SurfaceLint: every
-- pair of ground surfaces, at least one paving, that overlap in plan with tops under SurfaceLint.STEP
-- apart, grouped by the two parts' name stems; the paving pieces with their plan rects and tops; and, for
-- information, the walks that run under a pen's kerb (pen architecture, outside the rule). With `--dump
-- <file.json>` it also writes every visible part of the hub and the review cameras for
-- tools/sim/hub_ground_render.py. From the repository root:
--
--   lune run tools/sim/hub_ground_probe.luau [--old <dir>] [--list] [--dump <file.json>]
--
-- `--old <dir>`: world/<file> replaced by <dir>/<file> for every file in <dir> (an older Hub.luau from
-- `git show`, for the before count). `--list`: every finding, not only the groups.

local env = require("./lune_env")
require("./world_env").install(env)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local args = process.args
local oldDir, dumpPath, list
for i, a in args do
	if a == "--old" then
		oldDir = args[i + 1]
	elseif a == "--dump" then
		dumpPath = args[i + 1]
	elseif a == "--list" then
		list = true
	end
end
if oldDir then
	for _, f in fs.readDir(oldDir) do
		env.overrides[`world/{f}`] = `{oldDir}/{f}`
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local Kit = env.require(WB.Kit)
local Hub = env.require(WB.Hub)
local Materials = env.require(WB.Materials)
local SurfaceLint = env.require(WB.SurfaceLint)
local CoplanarLint = env.require(WB.CoplanarLint)

local world = env.globals.Instance.new("Model")
world.Name = "World"
Kit.square = true
local t0 = os.clock()
local hub = Hub.build(world)
Materials.apply(hub, "hub")
print(string.format("hub built in %.1f s", os.clock() - t0))

local function stem(p)
	return (string.gsub(string.gsub(p.Name, "%-?%d+", "#"), "#_#", "#"))
end

local findings = SurfaceLint.check(hub)
local groups, keys = {}, {}
for _, f in findings do
	local a, b = stem(f.a), stem(f.b)
	if b < a then
		a, b = b, a
	end
	local k = `{a} / {b}`
	if not groups[k] then
		groups[k] = { n = 0, dmin = math.huge, dmax = 0 }
		table.insert(keys, k)
	end
	local g = groups[k]
	g.n += 1
	g.dmin, g.dmax = math.min(g.dmin, f.dy), math.max(g.dmax, f.dy)
end
table.sort(keys)
print(`SurfaceLint (step < {SurfaceLint.STEP}): {#findings} overlap(s)`)
for _, k in keys do
	local g = groups[k]
	print(string.format("  %-40s %4d  step %.3f .. %.3f", k, g.n, g.dmin, g.dmax))
end
if list then
	print(SurfaceLint.format(findings, nil, hub))
end

-- the paving pieces
local paving = {}
for _, s in SurfaceLint.collect(hub) do
	if s.paving then
		table.insert(paving, s)
	end
end
table.sort(paving, function(a, b)
	return a.part.Name < b.part.Name
end)
print(`paving pieces: {#paving}`)
for _, s in paving do
	print(
		string.format(
			"  %-16s x %8.2f .. %8.2f  z %8.2f .. %8.2f  top %.3f  %s",
			s.part.Name,
			s.lo.X,
			s.hi.X,
			s.lo.Y,
			s.hi.Y,
			s.top,
			tostring(s.part:GetAttribute("Walkway") or "-")
		)
	)
end

-- for information: walks under the pens' kerbs (pen architecture)
local kerbs = 0
local kerbStep = math.huge
for _, d in hub:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Kerb" and d:GetAttribute("KeepOut") then
		local k = SurfaceLint.surfaceOf(d)
		for _, s in paving do
			if k and s.part:GetAttribute("Walkway") and s.lo.X < k.hi.X and k.lo.X < s.hi.X and s.lo.Y < k.hi.Y and k.lo.Y < s.hi.Y then
				kerbs += 1
				kerbStep = math.min(kerbStep, k.top - s.top)
			end
		end
	end
end
print(string.format("walks under a pen kerb (info): %d, smallest step %.2f", kerbs, kerbStep))

local cop = CoplanarLint.check(hub, CoplanarLint.skipBuried)
local copGround = 0
for _, f in cop do
	if f.a:FindFirstAncestor("Ground") or f.b:FindFirstAncestor("Ground") then
		copGround += 1
	end
end
print(`coplanar overlaps in the hub: {#cop} ({copGround} with a ground part)`)
if list then
	for _, f in cop do
		if f.a:FindFirstAncestor("Ground") or f.b:FindFirstAncestor("Ground") then
			print(`  coplanar {f.a:GetFullName()} / {f.b:GetFullName()}`)
		end
	end
end

-- review cameras: the owner's screenshot 35 (fitted to its lamp, bench, tower and path edges: a zoomed-out
-- player camera on the south cross walk looking west), player-eye views of the plaza junction, the court,
-- the gate apron and the promenade, two high views and an orthographic plan
local T = Vector3.new(0, 0, 18)
local cams = {
	{ name = "eye_owner35", cframe = CFrame.lookAt(Vector3.new(38, 14, 56), Vector3.new(8, -4.5, 57.5)) },
	{ name = "eye_plaza", cframe = CFrame.lookAt(Vector3.new(24, 5, 54), Vector3.new(0, 0.5, 50)) },
	{ name = "eye_court", cframe = CFrame.lookAt(Vector3.new(30, 6, -40), Vector3.new(8, 0.5, -64)) },
	{ name = "eye_gate", cframe = CFrame.lookAt(Vector3.new(-5, 6, -106), Vector3.new(0, 0.5, -160)) },
	{ name = "eye_prom", cframe = CFrame.lookAt(Vector3.new(96, 6, 96), Vector3.new(115, 0.5, 125)) },
	{ name = "high_plaza", cframe = CFrame.lookAt(T + Vector3.new(40, 70, 90), T + Vector3.new(0, 0, 10)) },
	{ name = "high_court", cframe = CFrame.lookAt(Vector3.new(0, 60, -20), Vector3.new(0, 0, -72)) },
	{ name = "plan", cframe = CFrame.lookAt(Vector3.new(0, 420, -1), Vector3.new(0, 0, 0)) },
}

if dumpPath then
	local out = { parts = {}, cameras = {} }
	for _, d in hub:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			local c = d.Color
			local shape = "block"
			if d:IsA("WedgePart") then
				shape = "wedge"
			elseif d:IsA("Part") and d.Shape ~= Enum.PartType.Block then
				shape = string.lower(d.Shape.Name)
			end
			table.insert(out.parts, {
				name = d.Name,
				size = { d.Size.X, d.Size.Y, d.Size.Z },
				cframe = { d.CFrame:GetComponents() },
				color = { c.R, c.G, c.B },
				material = d.Material.Name,
				transparency = d.Transparency,
				shape = shape,
			})
		end
	end
	for _, c in cams do
		table.insert(out.cameras, { name = c.name, cframe = { c.cframe:GetComponents() } })
	end
	fs.writeFile(dumpPath, serde.encode("json", out, false))
	print(`wrote {#out.parts} parts to {dumpPath}`)
end
