--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- How hidden each secret is (owner 2026-12-09: "If you make secrets - hide them properly"): builds the
-- world offline (or only some areas), prints LogicLint's sight numbers per secret anchor (the walk test:
-- walk eyes within 60 that see the spot; the roam test: ground samples 8-24 studs round it that see it;
-- the far test, Studio B69: ground samples 24-150 studs round it that see it, and the farthest) and the
-- hidden rule's findings. The offline Random is not Roblox's: decor lands elsewhere than in
-- Studio, so run `LogicLint.sights(workspace.World)` there too. From the repository root:
--
--   lune run tools/sim/secrets_probe.luau                      the whole world (about a minute)
--   lune run tools/sim/secrets_probe.luau --areas hub,coral    only these areas (hub, heartwood and/or biome
--                                                              ids; list the Scar before the heartwood)
--   lune run tools/sim/secrets_probe.luau --dump <dir>         also <dir>/<anchor>.json per secret: every
--                                                              part within 90 studs (flat) and cameras
--                                                              (the nearest walk eye at eye level, a
--                                                              follow camera behind it, a high view), for
--                                                              tools/sim/heartwood_render.py (Blender)

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local V3 = roblox.Vector3.new
local env = require("./lune_env")
require("./world_env").install(env)

local areas, dumpDir = nil, nil
do
	local i = 1
	while i <= #process.args do
		local a = process.args[i]
		if a == "--areas" then
			areas = string.split(process.args[i + 1], ",")
			i += 1
		elseif a == "--dump" then
			dumpDir = process.args[i + 1]
			i += 1
		end
		i += 1
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local LogicLint = env.require(WB.LogicLint)
local G = env.globals

local t0 = os.clock()
local root
if areas then
	local Kit = env.require(WB.Kit)
	local Biome = env.require(WB.Biome)
	local Hub = env.require(WB.Hub)
	local Materials = env.require(WB.Materials)
	root = G.Instance.new("Model")
	root.Name = "World"
	local folder = Kit.folder(root, "Biomes")
	for _, id in areas do
		Kit.square = true
		if id == "hub" then
			Materials.apply(Hub.build(root), "hub")
		elseif id == "heartwood" then
			-- the Heartwood behind the Scar (World's buildInto: after the Scar when it is built here)
			local Bounds = env.require(WB.Bounds)
			local Heartwood = env.require(WB.Heartwood)
			local HL = env.require(env.game:GetService("ReplicatedStorage").Shared.HeartwoodLayout)
			local scar = folder:FindFirstChild(`Biome_{HL.ZONE}`)
			Materials.apply(Heartwood.build(Bounds.buildHeartwood(root), scar), HL.ZONE)
		else
			Materials.apply(Biome.build(folder, id), id)
		end
	end
else
	local World = env.require(WB.World)
	root = World.buildDetached()
end
print(string.format("built in %.1f s", os.clock() - t0))

local sights = LogicLint.sights(root)
print(
	"secret                    zone       walk60 (seen/eyes)      roam (seen/samples)   far (seen/samples, farthest)  nearest walk"
)
for _, s in sights do
	local walk = if s.eyes > 0
		then string.format("%3.0f%% (%d/%d)", 100 * s.seen / s.eyes, s.seen, s.eyes)
		else "  - (0 eyes)"
	local roam = if s.roam
		then string.format("%3.0f%% (%d/%d)", 100 * s.roam, s.roamSeen, s.samples)
		elseif s.climb then "climb-gated"
		else string.format("  - (%d samples)", s.samples)
	local far = if s.farSamples > 0
		then string.format("%4.1f%% (%d/%d, %.0f)", 100 * s.farSeen / s.farSamples, s.farSeen, s.farSamples, s.farMax)
		else "-"
	local nd = if s.nearestEye
		then string.format("%.0f", math.sqrt((s.nearestEye.X - s.at.X) ^ 2 + (s.nearestEye.Z - s.at.Z) ^ 2))
		else "-"
	print(
		string.format(
			"%-25s %-10s %-23s %-21s %-29s %s   at (%.1f, %.1f, %.1f)",
			s.name,
			s.zone,
			walk,
			roam,
			far,
			nd,
			s.at.X,
			s.at.Y,
			s.at.Z
		)
	)
end
local findings, waived = LogicLint.check(root, { rules = { hidden = true } })
print(LogicLint.format(findings, 60))
for _, f in waived do
	print(`  [waived: {f.waived}] {f.zone} {f.path}: {f.message}`)
end

if dumpDir then
	fs.writeDir(dumpDir)
	local R = 90
	for _, s in sights do
		local out = { parts = {}, cameras = {}, spot = { s.at.X, s.at.Y, s.at.Z }, floor = s.floor }
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				local p = d.Position
				local half = (d.Size.X + d.Size.Y + d.Size.Z) / 2
				if math.sqrt((p.X - s.at.X) ^ 2 + (p.Z - s.at.Z) ^ 2) <= R + half then
					local c = d.Color
					local shape = "block"
					if d:IsA("WedgePart") then
						shape = "wedge"
					elseif d:IsA("Part") and d.Shape ~= G.Enum.PartType.Block then
						shape = string.lower(d.Shape.Name)
					end
					table.insert(out.parts, {
						size = { d.Size.X, d.Size.Y, d.Size.Z },
						cframe = { d.CFrame:GetComponents() },
						color = { c.R, c.G, c.B },
						material = d.Material.Name,
						transparency = d.Transparency,
						shape = shape,
						walk = d:GetAttribute("Walkway") ~= nil,
					})
				end
			end
		end
		local target = V3(s.at.X, s.floor + 2.5, s.at.Z)
		local function cam(name, eye)
			local cf = roblox.CFrame.lookAt(eye, target)
			table.insert(out.cameras, { name = name, cframe = { cf:GetComponents() } })
		end
		if s.nearestEye then
			local e = s.nearestEye
			cam("eye", e)
			-- the default follow camera: 12.5 studs behind the head (4.5 over the walk), 15 degrees down
			local fwd = V3(target.X - e.X, 0, target.Z - e.Z).Unit
			local head = e - V3(0, 0.5, 0)
			cam("follow", head - fwd * 12.5 * math.cos(math.rad(15)) + V3(0, 12.5 * math.sin(math.rad(15)), 0))
		end
		-- a high view from the walk's side, 40 studs out and 30 up
		local away = if s.nearestEye then V3(s.nearestEye.X - s.at.X, 0, s.nearestEye.Z - s.at.Z).Unit else V3(0, 0, 1)
		cam("high", target + away * 40 + V3(0, 30, 0))
		-- a finder's view: from 9 studs in front of the cover's mouth (Secrets.lee's model "Cover" nearest
		-- the spot, its front), at eye height
		local cover, best = nil, 12
		for _, d in root:GetDescendants() do
			if d:IsA("Model") and d.Name == "Cover" then
				local q = d:GetPivot().Position
				local dist = math.sqrt((q.X - s.at.X) ^ 2 + (q.Z - s.at.Z) ^ 2)
				if dist < best then
					cover, best = d, dist
				end
			end
		end
		if cover then
			local look = cover:GetPivot().LookVector
			cam("mouth", V3(s.at.X, s.floor + 5, s.at.Z) + V3(look.X, 0, look.Z).Unit * 9)
		end
		local name = string.gsub(s.name, "[^%w]", "_")
		fs.writeFile(`{dumpDir}/{name}.json`, serde.encode("json", out, false))
		print(`wrote {#out.parts} parts to {dumpDir}/{name}.json`)
	end
end
