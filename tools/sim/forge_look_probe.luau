--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- The Forge's look fixes (Studio review of build 36: V21 charred tree, V24 cart, V42/V43 lava nook, V44
-- icicles). Builds the Pine Gorge (its exit barrier carries the Forge's crest chunks) and the Forge offline
-- (world_env.luau), resolves decor faces as the world build does, and prints for the changed pieces: part
-- counts (the secret prop's descendants against Secrets.MAX_PARTS), CoplanarLint findings, ConnectLint
-- islands (offline Workspace), PlacementLint failures, LogicLint findings (all of the Forge's and the waived
-- ones), RoundLint findings, each area's materials and parts, and the nook's pivot (for Studio cameras).
-- Round 4 of the lava fall (Studio review R3) adds: each crust plate and core vein against the lobe it lies
-- on (flat, sunk, corners inside its outline), how much of the source glow the 25 and 60 stud cameras see,
-- how much of the pool the way-in camera sees, and the Forge wall icicles' rhythm (gap and length variation
-- per clump, clumps with near-even spacing). Round 5 (Studio review of build 48) adds: dark plates left in
-- the flow (only flat ones), the cooled edges and the source's tones, the fire seen from the way-in and
-- nook cameras, each nook light's distance to the nook's walls against its range, the linings' colour
-- after the palette, and the icicles' amber drips (count, colour, length and width against the body).
--
--   lune run tools/sim/forge_look_probe.luau
--   PROBE_DEBUG=1 lune run tools/sim/forge_look_probe.luau   also names the part blocking each sight ray
--   lune run tools/sim/forge_look_probe.luau --dump <file>   also writes the changed pieces' parts as JSON
--                                                           (each in its model's pivot frame) for a sketch

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local env = require("./lune_env")
require("./world_env").install(env)

local WB = env.game:GetService("ServerStorage").WorldBuilders
local Kit = env.require(WB.Kit)
local Biome = env.require(WB.Biome)
local Materials = env.require(WB.Materials)
local Secrets = env.require(WB.Secrets)
local CoplanarLint = env.require(WB.CoplanarLint)
local ConnectLint = env.require(WB.ConnectLint)
local PlacementLint = env.require(WB.PlacementLint)
local LogicLint = env.require(WB.LogicLint)
local RoundLint = env.require(WB.RoundLint)
local Biomes = env.require(env.game:GetService("ReplicatedStorage").Shared.Config.Biomes)

local root = env.globals.Instance.new("Model")
root.Name = "World"
local folder = Kit.folder(root, "Biomes")
local zones = {}
for _, id in { "pine", "forge" } do
	zones[id] = Biome.build(folder, id)
	Materials.apply(zones[id], id)
	Kit.square = true
end
-- the faces the build's own pass would move (decor only); the structure's must be zero
local before = CoplanarLint.check(root, CoplanarLint.skipBuried)
local moved = CoplanarLint.resolveDecor(root)

local WATCH = { "LavaCrag", "LavaFall", "CharredTree", "Cart", "OldCart", "Smelter", "Icicle", "Crest" }
local function watched(inst)
	local name = inst:GetFullName()
	for _, w in WATCH do
		if string.find(name, w, 1, true) then
			return true
		end
	end
	return false
end

local forge = zones.forge
-- (the offline instances know their own class only: "Light" counts the three light classes)
local LIGHTS = { "PointLight", "SpotLight", "SurfaceLight" }
local function isA(d, what): boolean
	if what == "Light" then
		for _, c in LIGHTS do
			if d:IsA(c) then
				return true
			end
		end
		return false
	end
	return d:IsA(what)
end
local function count(m, what)
	local n = 0
	for _, d in m:GetDescendants() do
		if what == nil or isA(d, what) then
			n += 1
		end
	end
	return n
end

print("== parts")
local dressing = forge:FindFirstChild("Dressing")
local crag = dressing and dressing:FindFirstChild("LavaCrag")
local nook = dressing and dressing:FindFirstChild("LavaFall")
-- owner 2026-12-09: the lava fall (LavaCrag + the LavaFall nook) is removed from the game; its rounds 4/5
-- checks went with it. The Forge must not build either model any more.
print(`LavaCrag {crag ~= nil}, LavaFall {nook ~= nil} (both must be false)`)
local trees, carts = 0, 0
for _, d in forge:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("PropKind") == "CharredTree" then
		trees += 1
		print(`CharredTree {d:GetFullName()} parts {count(d, "BasePart")} at {d:GetPivot().Position}`)
	elseif d:IsA("Model") and (d.Name == "Cart" or d.Name == "OldCart") then
		carts += 1
		print(`{d.Name} parts {count(d, "BasePart")} at {d:GetPivot().Position}`)
	end
end
print(`charred trees {trees}, carts {carts}`)
-- round 6 (Studio review of build 54, C6: flat matte tape): one stepped drip per icicle and a glaze on its
-- top step; per drip its steps, its length against the body, the top step's width against the body and the
-- step widths' ratio (each narrower than the one above), the glazes' look
local icicles, steps, glazes = 0, 0, 0
local perDrip: { [string]: { any } } = {}
local glazeLook = ""
for _, d in forge:GetDescendants() do
	if d:IsA("BasePart") and string.find(d.Name, "IcicleDrip", 1, true) then
		steps += 1
		local key = d:GetFullName():sub(1, -2)
		perDrip[key] = perDrip[key] or {}
		table.insert(perDrip[key], d)
	elseif d:IsA("BasePart") and string.find(d.Name, "IcicleGlaze", 1, true) then
		glazes += 1
		glazeLook = `#{d.Color:ToHex()} {d.Material.Name} transparency {d.Transparency} reflectance {d.Reflectance}`
	elseif d:IsA("BasePart") and string.find(d.Name, "Icicle", 1, true) then
		icicles += 1
	end
end
local function range(t)
	local lo, hi = math.huge, -math.huge
	for _, v in t do
		lo, hi = math.min(lo, v), math.max(hi, v)
	end
	return string.format("%.2f..%.2f", lo, hi)
end
local nDrips, two, three, widening, dripLen, dripW = 0, 0, 0, 0, {}, {}
for key, list in perDrip do
	nDrips += 1
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	if #list == 2 then
		two += 1
	elseif #list == 3 then
		three += 1
	end
	local len = 0
	for k, d in list do
		len += d.Size.Y - (if k > 1 then 0.03 else 0)
		if k > 1 and d.Size.Z >= list[k - 1].Size.Z then
			widening += 1
		end
	end
	local body = list[1].Parent:FindFirstChild((string.gsub(list[1].Name, "Drip(%d+)A$", "%1")))
	if body then
		table.insert(dripLen, len / body.Size.Y)
		table.insert(dripW, list[1].Size.Z / body.Size.X)
	end
	local _ = key
end
print(
	`forge icicle parts {icicles} (+ {nDrips} drips in {steps} steps: {three} of 3, {two} of 2, {widening} steps not narrower than the one above; {glazes} glazes {glazeLook}; drip length {range(
		dripLen
	)} of the body, top step width {range(dripW)} of it)`
)
-- round 4 (Studio review R3: the left four hung in an almost even row): the wall icicles' clumps, each
-- icicle's body gap to the next and its length; a clump of 3+ is "even" when its gaps and its neighbours'
-- lengths are each within 25 % of one another
do
	local Vector3 = require("@lune/roblox").Vector3
	local runs = {}
	for _, d in forge:GetDescendants() do
		if d:IsA("BasePart") then
			local run, k = string.match(d.Name, "^(.-)Icicle(%d+)$")
			if run then
				local key = d.Parent:GetFullName() .. "/" .. run
				runs[key] = runs[key] or {}
				table.insert(runs[key], { k = tonumber(k), p = d.Position, w = d.Size.X, l = d.Size.Y })
			end
		end
	end
	local clumps, big, even, minGap, maxGap, bodies = 0, 0, 0, math.huge, 0, 0
	local cvGap, cvLen, evenGaps = 0, 0, 0
	for _, list in runs do
		table.sort(list, function(a, b)
			return a.k < b.k
		end)
		local clump = { list[1] }
		local function close()
			clumps += 1
			if #clump >= 3 then
				big += 1
				local gaps, lens = {}, {}
				for i = 1, #clump - 1 do
					local a, b = clump[i], clump[i + 1]
					table.insert(gaps, (Vector3.new(b.p.X - a.p.X, 0, b.p.Z - a.p.Z)).Magnitude - a.w / 2 - b.w / 2)
				end
				for _, c in clump do
					table.insert(lens, c.l)
				end
				local function within(t)
					local lo, hi = math.huge, 0
					for _, v in t do
						lo, hi = math.min(lo, v), math.max(hi, v)
					end
					return hi <= lo * 1.25
				end
				if within(gaps) and within(lens) then
					even += 1
				end
				local function cv(t)
					local sum, sq = 0, 0
					for _, v in t do
						sum += v
					end
					local mean = sum / #t
					for _, v in t do
						sq += (v - mean) ^ 2
					end
					return math.sqrt(sq / #t) / mean
				end
				cvGap += cv(gaps)
				cvLen += cv(lens)
				local glo, ghi = math.huge, 0
				for _, v in gaps do
					glo, ghi = math.min(glo, v), math.max(ghi, v)
				end
				if ghi < glo * 1.5 then
					evenGaps += 1
				end
			end
		end
		for i = 2, #list do
			local a, b = list[i - 1], list[i]
			local gap = (Vector3.new(b.p.X - a.p.X, 0, b.p.Z - a.p.Z)).Magnitude - a.w / 2 - b.w / 2
			bodies += 1
			if b.k == a.k + 1 and gap < 3.5 then
				minGap, maxGap = math.min(minGap, gap), math.max(maxGap, gap)
				table.insert(clump, b)
			else
				close()
				clump = { b }
			end
		end
		close()
	end
	print(
		`forge wall icicle clumps {clumps} ({big} of 3+, {even} even); gaps in clumps {string.format("%.2f", minGap)}..{string.format(
			"%.2f",
			maxGap
		)} (the drips are on the bodies' faces: neighbours' never meet)`
	)
	print(
		`  clumps of 3+: mean variation (CV) of gaps {string.format("%.2f", cvGap / big)}, of lengths {string.format(
			"%.2f",
			cvLen / big
		)}; near-even spacing (widest gap under 1.5x the tightest) {evenGaps}`
	)
end

print("== areas (parts, Neon, lights, materials)")
for _, id in { "pine", "forge" } do
	local z = zones[id]
	local mats, n, neon = {}, 0, 0
	for _, d in z:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
			mats[d.Material.Name] = true
			if d.Material == env.globals.Enum.Material.Neon then
				neon += 1
			end
		end
	end
	local list = {}
	for k in mats do
		table.insert(list, k)
	end
	table.sort(list)
	print(
		`{id}: {n} parts, {neon} Neon, {count(z, "Light")} lights ({count(z, "PointLight")} point), {#list} materials ({table.concat(
			list,
			", "
		)})`
	)
end

print("== coplanar (before the decor pass; watched pieces)")
local shown = 0
for _, f in before do
	if watched(f.a) or watched(f.b) then
		shown += 1
		print(`  {f.a:GetFullName()} | {f.b:GetFullName()} gap {string.format("%.3f", f.gap)}`)
	end
end
print(`coplanar: {#before} in all, {shown} on watched pieces; decor faces moved {moved}`)
local after = CoplanarLint.check(root, CoplanarLint.skipBuried)
print(`coplanar after the decor pass: {#after}`)
for _, f in after do
	print(`  {f.a:GetFullName()} | {f.b:GetFullName()} gap {string.format("%.3f", f.gap)}`)
end

print("== connect (offline Workspace)")
root.Parent = env.game:GetService("Workspace")
local islands = ConnectLint.check(forge)
local islandsPine = ConnectLint.check(zones.pine)
root.Parent = nil
local bad = 0
for _, i in islands do
	bad += 1
	print(`  {i.model}: {table.concat(i.parts, ", ")} lift {i.lift}`)
end
print(`islands: forge {#islands}, pine {#islandsPine}`)

print("== placement")
for _, id in { "pine", "forge" } do
	local b = Biomes.byId[id]
	local r = PlacementLint.check(zones[id], { center = b.origin })
	print(`{id}: {#r.fails} fails, {#r.warns} warns`)
	if #r.fails > 0 then
		print(PlacementLint.format(r, 10))
	end
end

print("== round")
for _, id in { "pine", "forge" } do
	print(`{id}: {#RoundLint.check(zones[id], root)} round parts`)
end

local dumpFile = nil
for i, a in process.args do
	if a == "--dump" then
		dumpFile = process.args[i + 1]
	end
end
if dumpFile then
	local out = {}
	local function add(label, m, pivot)
		local list = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				local c = pivot:ToObjectSpace(d.CFrame)
				local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = c:GetComponents()
				table.insert(list, {
					name = d.Name,
					model = m.Name,
					p = { x, y, z },
					r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 },
					s = { d.Size.X, d.Size.Y, d.Size.Z },
					c = { d.Color.R, d.Color.G, d.Color.B },
					mat = d.Material.Name,
					t = d.Transparency,
				})
			end
		end
		out[label] = out[label] or {}
		for _, e in list do
			table.insert(out[label], e)
		end
	end
	local landmark = forge:FindFirstChild("Landmark")
	local cart = landmark:FindFirstChild("Cart")
	add("cart", cart, cart:GetPivot())
	add("cart", landmark:FindFirstChild("Smelter"), cart:GetPivot())
	for _, d in forge:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") == "CharredTree" then
			add("tree", d, d:GetPivot())
			break
		end
	end
	fs.writeFile(dumpFile, serde.encode("json", out))
	print(`dumped to {dumpFile}`)
end

print("== logic (forge)")
local findings, waived = LogicLint.check(root, { zone = "forge" })
print(LogicLint.format(findings, 30))
print(`waived: {#waived}`)
for _, f in waived do
	print(`  [{f.severity}] {f.rule} {f.path}: {f.message} ({f.waived})`)
end
