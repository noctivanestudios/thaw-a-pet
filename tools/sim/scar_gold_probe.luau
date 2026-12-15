--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Studio B66 / B68-2 (World.spec "Scar gold reaches every wall and corner": the WN and EN corners had no
-- gold in Studio, while offline they had): builds the Radiant Scar offline under one or more Random
-- streams (lune_env's `randomSalt`; Studio's Random lays the zone out differently from the offline one)
-- and reports, per quadrant, World.spec's numbers: the outer band's gold share, the gold parts in the
-- band and in the 60 x 60 corner. From the repository root:
--
--   lune run tools/sim/scar_gold_probe.luau [--why] [--base <z>] [--edge <n>] [salt ...]
local env = require("./lune_env")
require("./world_env").install(env)
local process = require("@lune/process")
local Vector3 = require("@lune/roblox").Vector3

-- `--base <z>`: measure round the Base piece nearest z (World.spec before B68-2 measured round
-- `Ground:FindFirstChild("Base")`, one of the ground cut's 29 Base pieces, whichever came first)
local salts = {}
local baseZ: number? = nil
local edge: number? = nil -- `--edge <n>`: try Hallow.POCKET_CRATER_EDGE = n
local verbose = false
local skip = false
for i, a in process.args do
	if skip then
		skip = false
	elseif a == "--why" then
		verbose = true
	elseif a == "--base" then
		baseZ = tonumber(process.args[i + 1])
		skip = true
	elseif a == "--edge" then
		edge = tonumber(process.args[i + 1])
		skip = true
	else
		table.insert(salts, tonumber(a))
	end
end
if #salts == 0 then
	salts = { 0 }
end

local function probe(salt: number)
	env.randomSalt = salt
	env.reset()
	local WB = env.game:GetService("ServerStorage").WorldBuilders
	local Biome = env.require(WB.Biome)
	local Ejecta = env.require(WB.Ejecta)
	local Kit = env.require(WB.Kit)
	Kit.square = true
	if edge then
		env.require(WB.Hallow).POCKET_CRATER_EDGE = edge
	end
	local root = env.globals.Instance.new("Model")
	root.Name = "World"
	local biomes = env.globals.Instance.new("Folder")
	biomes.Name = "Biomes"
	biomes.Parent = root
	local zone = Biome.build(biomes, "sanctum")
	local ground = zone.Ground
	local sf = ground:FindFirstChild(Ejecta.SPREAD_FOLDER)
	local ej = ground:FindFirstChild(Ejecta.FOLDER)
	local walls = zone.Walls
	local Biomes = env.require(env.game:GetService("ReplicatedStorage").Shared.Config.Biomes)
	local o = Biomes.byId.sanctum.origin
	if baseZ then
		local best = math.huge
		for _, d in ground:GetChildren() do
			if d.Name == "Base" and math.abs(d.Position.Z - baseZ) < best then
				best, o = math.abs(d.Position.Z - baseZ), d.Position
			end
		end
	end
	local w = walls.W
	local faceX = math.abs(w.Position.X - o.X) - w.Size.X / 2
	local nw = walls.NW
	local faceZ = math.abs(nw.Position.Z - o.Z) - nw.Size.X / 2
	local fa = zone.IceField:GetAttributes()
	local pts = {}
	for k = 1, fa.PathCount do
		table.insert(pts, fa[`Path{k}`])
	end
	local function toPath(q)
		local best = math.huge
		for k = 1, #pts - 1 do
			local a, c = pts[k], pts[k + 1]
			local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
			local tt = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
			local p = a + ab * tt
			best = math.min(best, Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude)
		end
		return best
	end
	local function quadrant(x, z)
		return `{if x < o.X then "W" else "E"}{if z < o.Z then "S" else "N"}`
	end
	local area = {}
	for x = o.X - faceX + 1.5, o.X + faceX, 3 do
		for z = o.Z - faceZ + 1.5, o.Z + faceZ, 3 do
			local ex, ez = faceX - math.abs(x - o.X), faceZ - math.abs(z - o.Z)
			if math.min(ex, ez) < 40 and toPath(Vector3.new(x, 0, z)) > fa.PathWidth / 2 then
				local k = quadrant(x, z)
				area[k] = (area[k] or 0) + 9
			end
		end
	end
	local cs = Ejecta.CELL
	local gold, band, corner = {}, {}, {}
	local function addCells(p)
		local nx, nz = math.round(p.Size.X / cs), math.round(p.Size.Z / cs)
		for a = 1, nx do
			for b = 1, nz do
				local q =
					p.CFrame:PointToWorldSpace(Vector3.new((a - 0.5) * cs - p.Size.X / 2, 0, (b - 0.5) * cs - p.Size.Z / 2))
				local ex, ez = faceX - math.abs(q.X - o.X), faceZ - math.abs(q.Z - o.Z)
				local k = quadrant(q.X, q.Z)
				if math.min(ex, ez) < 40 then
					gold[k] = (gold[k] or 0) + cs * cs
					band[k] = band[k] or {}
					band[k][p] = true
				end
				if ex < 60 and ez < 60 then
					corner[k] = corner[k] or {}
					corner[k][p] = true
				end
			end
		end
	end
	for _, d in sf:GetChildren() do
		addCells(d)
	end
	for _, d in ej:GetChildren() do
		addCells(d)
	end
	local out = {}
	local okAll = true
	for _, k in { "WN", "EN", "WS", "ES" } do
		local n, nc = 0, 0
		for _ in band[k] or {} do
			n += 1
		end
		for _ in corner[k] or {} do
			nc += 1
		end
		local share = (gold[k] or 0) / area[k]
		local ok = share >= 0.08 and n >= 4 and nc >= 3
		okAll = okAll and ok
		table.insert(out, string.format("%s %.3f/%d/%d%s", k, share, n, nc, if ok then "" else " FAIL"))
	end
	-- World.spec "spreads from the crater": the decor's stages follow the field (gold within 120 studs of
	-- the crater, frosted beyond 180)
	local centre = ej:GetAttribute("Centre")
	local inner, innerGold, outer, outerGold = 0, 0, 0, 0
	local whyCount = {}
	for _, m in zone:GetDescendants() do
		local stage = m:GetAttribute("Bloom")
		if m:IsA("Model") and stage then
			local p = m:GetPivot().Position
			local r = Vector3.new(p.X - centre.X, 0, p.Z - centre.Z).Magnitude
			if r <= 120 then
				inner += 1
				innerGold += if stage == "hallowed" then 1 else 0
				if stage ~= "hallowed" and verbose then
					-- where the inner decor that is not gold stands: in or by a pocket, or in the open field
					local why = "field"
					for k = 1, 6 do
						local c = zone:GetAttribute(`HallowPocket{k}`)
						if c then
							local pr = zone:GetAttribute(`HallowPocketR{k}`)
							local dd = Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude
							if dd < pr * 1.3 then
								why = "pocket"
							elseif dd < pr * 1.3 + 14 and why ~= "pocket" then
								why = "border"
							end
						end
					end
					whyCount[`{stage} {why}`] = (whyCount[`{stage} {why}`] or 0) + 1
				end
			elseif r >= 180 then
				outer += 1
				outerGold += if stage == "hallowed" then 1 else 0
			end
		end
	end
	if verbose then
		local keys = {}
		for k, n in whyCount do
			table.insert(keys, `{k} {n}`)
		end
		table.sort(keys)
		print(`salt {salt} inner not gold: {table.concat(keys, ", ")}`)
	end
	local decorOk = innerGold >= inner * 0.5 and outerGold <= outer * 0.25
	okAll = okAll and decorOk
	table.insert(
		out,
		string.format("decor in %d/%d out %d/%d%s", innerGold, inner, outerGold, outer, if decorOk then "" else " FAIL")
	)
	local pockets = {}
	for k = 1, 6 do
		local c = zone:GetAttribute(`HallowPocket{k}`)
		if c then
			table.insert(
				pockets,
				string.format(
					"(%.0f,%.0f r%.0f d%.0f)",
					c.X - o.X,
					c.Z - o.Z,
					zone:GetAttribute(`HallowPocketR{k}`),
					Vector3.new(c.X - centre.X, 0, c.Z - centre.Z).Magnitude
				)
			)
		end
	end
	print(
		string.format(
			"salt %d: %s | spread parts %d, ejecta %d | faces x %.1f z %.1f | pockets %s",
			salt,
			table.concat(out, "  "),
			#sf:GetChildren(),
			#ej:GetChildren(),
			faceX,
			faceZ,
			table.concat(pockets, " ")
		)
	)
	return okAll
end

local fails = 0
for _, s in salts do
	if not probe(s) then
		fails += 1
	end
end
print(`{fails} of {#salts} streams fail`)
