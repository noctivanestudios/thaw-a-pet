--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Counting harness for the ice block visuals (Codex audit 3.2; spec rev 127). Builds the real pets
-- offline with Lune's @lune/roblox DOM: the PetBuilder and Silhouette part counts are exact; the
-- times are Lune CPU time to construct the instances, a relative proxy only, not engine frame time
-- (no rendering, no replication).
--
-- For each zone it lays out 30 blocks (zone species, the Small/Medium/Large/Titan mix of a stocked
-- zone, scattered over the zone's depth) and replays them arriving in one frame:
--   burst:   every block built in its arrival frame (IceController before Codex audit 3.2)
--   rev 48:  the queue (nearest the camera first, FRAME_BUDGET parts a frame) with distance tiers:
--            the species' own shape within NEAR 90, the body plan's generic Silhouette beyond FAR 110,
--            swapped as the camera moves (the pop the owner saw on 2026-12-06)
--   rev 127: the same queue, one shape at every distance (the species' own), never swapped
-- then walks the camera through the zone at 16 studs/s (60 FPS) counting swaps and parts alive. Also
-- a crowded zone (36 blocks, R1), the worst case (36 blocks of the largest species) and the streamed
-- window: the blocks of all eight stocked zones within a streaming radius of the camera.
--
--   lune run tools/sim/ice_lod_probe.luau            counts (about 15 s)
--   lune run tools/sim/ice_lod_probe.luau --world    + the world's own parts per zone (world/ builders)
--   lune run tools/sim/ice_lod_probe.luau --detail   + the reduced far shape (spec rev 127 option b,
--                                                    not built): parts that can go while the outline
--                                                    moves at most T studs (slow, about 70 s)

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")

for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end
local Vector3, CFrame, Color3 = roblox.Vector3, roblox.CFrame, roblox.Color3
local Instance = roblox.Instance

local flags = {}
for _, a in process.args do
	flags[a] = true
end

local Shared = env.game:GetService("ReplicatedStorage").Shared
local PetBuilder = env.require(Shared.PetBuilder)
local Silhouette = env.require(Shared.Silhouette)
local Pets = env.require(Shared.Config.Pets)
local Biomes = env.require(Shared.Config.Biomes)
local IceClasses = env.require(Shared.Config.IceClasses)
local IceLogic = env.require(Shared.Logic.IceLogic)
local IceLodLogic = env.require(Shared.Logic.IceLodLogic)
local PetLogic = env.require(Shared.Logic.PetLogic)

local TINT = Color3.fromHex("#1C2230")
local FPS = 60
-- rev 48's tiers, kept here only to compare (Logic/IceLodLogic before spec rev 127)
local NEAR, FAR = 90, 110

-- exact part counts --------------------------------------------------------------------------------

local fullCount, cheapCount = {}, {}
local counts = {}
for _, sp in Pets.list do
	local m = PetBuilder.build(sp.id, "normal", { tint = TINT, castShadow = false })
	fullCount[sp.id] = m:GetAttribute("PartCount")
	table.insert(counts, fullCount[sp.id])
	local shape = Silhouette.shapeOf(sp.plan)
	if not cheapCount[shape] then
		cheapCount[shape] = #Silhouette.build(Instance.new("Model"), "Pet", sp.plan, CFrame.new(), 1):GetChildren()
	end
end
table.sort(counts)
local function cheapOf(sp)
	return cheapCount[Silhouette.shapeOf(sp.plan)]
end
local maxSp = Pets.list[1]
local sumFull = 0
for _, sp in Pets.list do
	sumFull += fullCount[sp.id]
	if fullCount[sp.id] > fullCount[maxSp.id] then
		maxSp = sp
	end
end

-- construction like IceController (shell: 4 parts; pet: PetBuilder, or rev 48's Silhouette far) ----

local function shell(m, size)
	for i = 1, IceLodLogic.SHELL_PARTS do
		local p = Instance.new("Part")
		p.Name = `Shell{i}`
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.CFrame = CFrame.new()
		p.Color = TINT
		p.Material = roblox.Enum.Material.Glacier
		p.Transparency = 0.4
		p.Parent = m
	end
end

local function pet(m, b, cheap)
	if not cheap then
		local p = PetBuilder.build(b.sp.id, "normal", { cframe = CFrame.new(), name = "Pet", tint = TINT, castShadow = false })
		p.Parent = m
		return p:GetAttribute("PartCount")
	end
	local p = Silhouette.build(m, "Pet", b.sp.plan, CFrame.new(), 1, TINT)
	return #p:GetChildren()
end

local function buildBlock(b, cheap)
	local m = Instance.new("Model")
	shell(m, b.size)
	return IceLodLogic.SHELL_PARTS + pet(m, b, cheap)
end

-- a stocked zone --------------------------------------------------------------------------------------

local MIX = { small = 19, medium = 8, large = 2, titan = 1 } -- 30 blocks, IceSpawnLogic's expected mix
local MIX36 = { small = 23, medium = 10, large = 2, titan = 1 } -- a crowded zone (R1: up to 36)

local function zoneBlocks(biome, only, mix)
	local rng = env.Random.new(1000 + biome.index)
	local pool = {}
	for _, sp in Pets.list do
		if sp.biome == biome.id then
			table.insert(pool, sp)
		end
	end
	local entry = Biomes.entryZ(biome)
	local blocks = {}
	for _, cls in { "small", "medium", "large", "titan" } do
		local c = IceClasses.get(cls)
		for _ = 1, (mix or MIX)[cls] do
			local sz = (c.size[1] + c.size[2]) / 2
			local sp = only or pool[rng:NextInteger(1, #pool)]
			local depth = (0.06 + rng:NextNumber() * 0.87) * Biomes.ZONE_LENGTH
			local x = biome.origin.X + (rng:NextNumber() * 2 - 1) * (Biomes.ZONE_WIDTH / 2 - 15)
			local size = IceLogic.blockSize(biome.id, sz)
			table.insert(blocks, {
				sp = sp,
				sz = sz,
				size = size,
				cf = CFrame.new(x, size.Y / 2, entry - depth),
			})
		end
	end
	return blocks, entry
end

local function dist(b, cam)
	return IceLogic.surfaceDistance(b.cf, b.size, cam)
end

local function tier48(d, current)
	if d <= NEAR then
		return "full"
	end
	if d > FAR then
		return "cheap"
	end
	return current or "cheap"
end

local function partsOf(b, t)
	return IceLodLogic.SHELL_PARTS + (if t == "cheap" then cheapOf(b.sp) else fullCount[b.sp.id])
end

-- burst: all blocks in the arrival frame, full shapes
local function burst(blocks)
	local t0 = os.clock()
	local parts = 0
	for _, b in blocks do
		parts += buildBlock(b, false)
	end
	return parts, (os.clock() - t0) * 1000
end

-- the queue from an empty species cache; `lod` uses rev 48's tiers
local function arrive(blocks, cam, lod)
	local known = {}
	local pending = {}
	for i = 1, #blocks do
		pending[i] = true
	end
	local tiers = {}
	local frames, peakParts, peakMs, alive = 0, 0, 0, 0
	while next(pending) do
		frames += 1
		local jobs = {}
		for i in pending do
			local b = blocks[i]
			local d = dist(b, cam)
			local t = if lod then tier48(d, nil) else "full"
			local cost = if t == "cheap"
				then IceLodLogic.SHELL_PARTS + cheapOf(b.sp)
				else IceLodLogic.cost(known[b.sp.id])
			table.insert(jobs, { key = i, dist = d, cost = cost, tier = t })
		end
		local n = IceLodLogic.take(jobs)
		local t0 = os.clock()
		local parts = 0
		for k = 1, n do
			local j = jobs[k]
			local b = blocks[j.key]
			parts += buildBlock(b, j.tier == "cheap")
			if j.tier == "full" then
				known[b.sp.id] = fullCount[b.sp.id]
			end
			tiers[j.key] = j.tier
			pending[j.key] = nil
		end
		peakMs = math.max(peakMs, (os.clock() - t0) * 1000)
		peakParts = math.max(peakParts, parts)
		alive += parts
	end
	return { frames = frames, peakParts = peakParts, peakMs = peakMs, alive = alive, tiers = tiers }
end

-- rev 48 walk: camera from the entry to the far end at 16 studs/s; swaps through the old pump rules
local function walk48(blocks, entry, start, x)
	local tiers = table.clone(start)
	local pending = {}
	local swaps, peakParts, maxAlive = 0, 0, 0
	local since = 0
	local z = entry + 12
	local function aliveNow()
		local n = 0
		for i, b in blocks do
			n += partsOf(b, tiers[i])
		end
		return n
	end
	while z > entry - Biomes.ZONE_LENGTH do
		z -= 16 / FPS
		local cam = Vector3.new(x, 12, z)
		since += 1 / FPS
		if since >= IceLodLogic.REFRESH then
			since = 0
			for i, b in blocks do
				if tier48(dist(b, cam), tiers[i]) ~= tiers[i] then
					pending[i] = true
				end
			end
		end
		if next(pending) then
			local jobs = {}
			for i in pending do
				local b = blocks[i]
				local d = dist(b, cam)
				local t = tier48(d, tiers[i])
				if t == tiers[i] then
					pending[i] = nil
				else
					local cost = if t == "cheap" then cheapOf(b.sp) else fullCount[b.sp.id]
					table.insert(jobs, { key = i, dist = d, cost = cost, tier = t })
				end
			end
			local n = IceLodLogic.take(jobs)
			local parts = 0
			for k = 1, n do
				local j = jobs[k]
				parts += j.cost
				tiers[j.key] = j.tier
				pending[j.key] = nil
				swaps += 1
			end
			peakParts = math.max(peakParts, parts)
		end
		maxAlive = math.max(maxAlive, aliveNow())
	end
	return swaps, peakParts, maxAlive
end

-- report ----------------------------------------------------------------------------------------------

print(
	string.format(
		"catalogue: %d species, own shape parts min %d median %d mean %.1f max %d (%s); generic Silhouette: flyer %d, quad %d, sitter %d, swimmer %d",
		#counts,
		counts[1],
		counts[math.ceil(#counts / 2)],
		sumFull / #counts,
		counts[#counts],
		maxSp.id,
		cheapCount.flyer,
		cheapCount.quad,
		cheapCount.sitter,
		cheapCount.swimmer
	)
)
print(`IceLodLogic: FRAME_BUDGET {IceLodLogic.FRAME_BUDGET} parts a frame, shell {IceLodLogic.SHELL_PARTS}; rev 48 tiers NEAR {NEAR} / FAR {FAR}`)
-- the expected zone at its 36-block cap: 36 x (shell + the mean of the zone's 15 species), as
-- tests/IceSilhouette.spec pins (at most 1,250)
local means = {}
for _, biome in Biomes.list do
	local s, c = 0, 0
	for _, sp in Pets.list do
		if sp.biome == biome.id then
			s += fullCount[sp.id]
			c += 1
		end
	end
	table.insert(means, string.format("%s %.1f (%d)", biome.id, s / c, math.floor(36 * (IceLodLogic.SHELL_PARTS + s / c) + 0.5)))
end
print(`own shape mean parts per zone (36-block expected total): {table.concat(means, ", ")}`)
print("")
print("zone       | burst: parts in 1 frame | rev 48 tiers: arrival frames, peak/frame, alive; walk: swaps, peak/frame, max alive | rev 127 one shape: frames, peak/frame, peak Lune ms, alive (walk: 0 swaps)")

-- the camera starts 12 studs before the zone's entry, 12 up, on the zone's centre line
local function row(label, blocks, entry, x)
	local bParts = burst(blocks)
	local cam = Vector3.new(x, 12, entry + 12)
	local old = arrive(blocks, cam, true)
	local swaps, wPeak, wMax = walk48(blocks, entry, old.tiers, x)
	local new = arrive(blocks, cam, false)
	print(
		string.format(
			"%-10s | %5d | %2d fr, %2d, %4d; %3d swaps, %2d, %4d | %2d fr, %2d, %5.1f ms, %4d",
			label,
			bParts,
			old.frames,
			old.peakParts,
			old.alive,
			swaps,
			wPeak,
			wMax,
			new.frames,
			new.peakParts,
			new.peakMs,
			new.alive
		)
	)
	return new.alive, wMax
end

local perZone = {}
for _, biome in Biomes.list do
	local blocks, entry = zoneBlocks(biome)
	local alive, wMax = row(biome.id, blocks, entry, biome.origin.X)
	perZone[biome.id] = { alive = alive, old = wMax }
end
for _, biome in { Biomes.list[4] } do -- pine: the most parts of the eight at 30 blocks
	local blocks, entry = zoneBlocks(biome, nil, MIX36)
	row(`{biome.id} x36`, blocks, entry, biome.origin.X)
end
local first = Biomes.list[1]
local worst, entry = zoneBlocks(first, maxSp, MIX36)
row(`worst x36`, worst, entry, first.origin.X)

-- streamed window ---------------------------------------------------------------------------------------
-- Every zone is stocked (30 blocks), and a client holds the blocks streamed to it: with StreamingEnabled
-- up to StreamingTargetRadius from the character (Roblox default 1024 studs; the engine streams less on
-- a device short of memory and keeps what it has, memory permitting). Ice parts the client draws for the
-- blocks within R of the camera, the camera at the centre of each zone in turn (the worst one shown).

local all = {}
for _, biome in Biomes.list do
	local blocks = zoneBlocks(biome)
	for _, b in blocks do
		table.insert(all, b)
	end
end
print("")
print("streamed window | radius | blocks | rev 48 parts (own shape within 90) | rev 127 parts (own shape everywhere)")
for _, r in { 256, 512, 1024 } do
	local best = { blocks = 0 }
	for _, biome in Biomes.list do
		local cam = Vector3.new(biome.origin.X, 12, biome.origin.Z)
		local n, old, new = 0, 0, 0
		for _, b in all do
			local d = dist(b, cam)
			if d <= r then
				n += 1
				old += partsOf(b, if d <= NEAR then "full" else "cheap")
				new += partsOf(b, "full")
			end
		end
		if new > (best.new or 0) then
			best = { blocks = n, old = old, new = new, at = biome.id }
		end
	end
	print(string.format("                | %6d | %6d | %5d | %5d (camera mid %s)", r, best.blocks, best.old, best.new, best.at))
end

-- world parts per zone (context for the ice numbers) ----------------------------------------------------

if flags["--world"] then
	require("./world_env").install(env)
	local WB = env.game:GetService("ServerStorage").WorldBuilders
	local World = env.require(WB.World)
	local root = World.buildDetached()
	local function count(inst)
		local n = 0
		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		return n
	end
	print("")
	print("world parts | zone: world, + ice rev 48 walk peak, + ice rev 127")
	local hub = root:FindFirstChild("Hub")
	if hub then
		print(string.format("            | hub: %d", count(hub)))
	end
	for _, biome in Biomes.list do
		local folder = root.Biomes:FindFirstChild(`Biome_{biome.id}`)
		if folder then
			local w = count(folder)
			local z = perZone[biome.id]
			print(string.format("            | %-8s %5d, %5d (+%2.0f %%), %5d (+%2.0f %%)", biome.id, w, z.old, z.old / w * 100, z.alive, z.alive / w * 100))
		end
	end
end

-- the reduced far shape (spec rev 127 option b; not built) ----------------------------------------------
-- The pet in the ice is one flat tint, so a part changes nothing a player sees when the rest of the
-- model covers it to within T studs: drop parts greedily, the one that moves the outline least first,
-- while every dropped part's sample points (a 5 x 5 x 5 grid over its box or wedge) lie within T of the
-- kept parts (a one-sided Hausdorff bound on how far the outline moves, any view). T at the pet's world
-- size; at the 90-stud switch with a 70 degree field of view one stud is 8.6 px of a 1080 px screen
-- height (6.0 px of 750), so T = 0.1 is under a pixel.

if flags["--detail"] then
	local WEDGE = roblox.Enum.PartType.Wedge
	local G = 4
	local function distTo(q, p)
		local rel = q.CFrame:PointToObjectSpace(p)
		local h = q.Size / 2
		local dx = math.max(math.abs(rel.X) - h.X, 0)
		local dy = math.max(math.abs(rel.Y) - h.Y, 0)
		local dz = math.max(math.abs(rel.Z) - h.Z, 0)
		local d = math.sqrt(dx * dx + dy * dy + dz * dz)
		if q.Shape == WEDGE then
			-- a wedge is solid where y / hY <= z / hZ (its slope runs from the top back to the bottom front)
			local s = rel.Y / h.Y - rel.Z / h.Z
			if s > 0 then
				d = math.max(d, s / math.sqrt(1 / (h.Y * h.Y) + 1 / (h.Z * h.Z)))
			end
		end
		return d
	end
	local function samples(p)
		local out = {}
		local h = p.Size / 2
		for i = 0, G do
			for j = 0, G do
				for k = 0, G do
					local l = Vector3.new((i / G * 2 - 1) * h.X, (j / G * 2 - 1) * h.Y, (k / G * 2 - 1) * h.Z)
					if not (p.Shape == WEDGE and l.Y / h.Y > l.Z / h.Z + 1e-9) then
						table.insert(out, p.CFrame:PointToWorldSpace(l))
					end
				end
			end
		end
		return out
	end
	-- greedy drop order at scale 1: the cost after each drop (the bound so far), Body never dropped
	local function dropCosts(parts)
		local n = #parts
		local D = {}
		for i, p in parts do
			D[i] = {}
			for s, pt in samples(p) do
				local dists = {}
				for j, q in parts do
					dists[j] = if j == i then math.huge else distTo(q, pt)
				end
				D[i][s] = dists
			end
		end
		local kept, removed, costs = {}, {}, {}
		for i = 1, n do
			kept[i] = true
		end
		local function cost(extra)
			local bound = 0
			local function scan(i)
				for _, dists in D[i] do
					local best = math.huge
					for j = 1, n do
						if kept[j] and j ~= extra and dists[j] < best then
							best = dists[j]
							if best <= bound then
								break
							end
						end
					end
					bound = math.max(bound, best)
				end
			end
			for _, i in removed do
				scan(i)
			end
			scan(extra)
			return bound
		end
		while true do
			local bestI, bestC = nil, math.huge
			for i = 1, n do
				if kept[i] and parts[i].Name ~= "Body" then
					local c = cost(i)
					if c < bestC then
						bestI, bestC = i, c
					end
				end
			end
			if not bestI or bestC > 0.6 then
				break
			end
			kept[bestI] = false
			table.insert(removed, bestI)
			table.insert(costs, bestC)
		end
		return costs
	end
	local t0 = os.clock()
	local costsOf = {}
	for _, sp in Pets.list do
		local m = PetBuilder.build(sp.id, "normal", { tint = TINT, castShadow = false })
		local parts = {}
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		costsOf[sp.id] = dropCosts(parts)
	end
	local function keepOf(sp, sz, t)
		local k = PetLogic.worldScale(sp.id, sz)
		local drop = 0
		for _, c in costsOf[sp.id] do
			if c * k <= t then
				drop += 1
			end
		end
		return fullCount[sp.id] - drop
	end
	print("")
	print(string.format("reduced far shape (option b, %.0f s): parts dropped with the outline within T studs, every species at sizes 0.8/1/1.6/2.6", os.clock() - t0))
	for _, t in { 0.06, 0.1, 0.15 } do
		local total, kept = 0, 0
		for _, sp in Pets.list do
			for _, sz in { 0.8, 1, 1.6, 2.6 } do
				total += fullCount[sp.id]
				kept += keepOf(sp, sz, t)
			end
		end
		print(string.format("  T %.2f: %d of %d parts dropped (%.0f %%)", t, total - kept, total, (total - kept) / total * 100))
	end
	print("  zone with option b at T 0.10 (own shape within 90, reduced beyond): parts alive after arrival")
	for _, biome in Biomes.list do
		local blocks, zEntry = zoneBlocks(biome)
		local cam = Vector3.new(biome.origin.X, 12, zEntry + 12)
		local n = 0
		for _, b in blocks do
			n += IceLodLogic.SHELL_PARTS + (if dist(b, cam) <= NEAR then fullCount[b.sp.id] else keepOf(b.sp, b.sz, 0.1))
		end
		print(string.format("    %-8s %4d (rev 127 %4d)", biome.id, n, perZone[biome.id].alive))
	end
end

-- pump selection (Codex audit B9) ---------------------------------------------------------------------
-- A backlog of N blocks arrives in one frame and drains with the camera still. Before: every frame
-- rebuilt a job per pending block (one surface distance each) and re-sorted the whole list. After: the
-- backlog is ranked when it changes (the arrival, every REFRESH) and each frame takes the next batch
-- from the head (IceLodLogic.rank / batch). Counts are exact; ms are Lune CPU time for the selection
-- alone (builds excluded), a relative proxy.

local function drainSelect(blocks, cam, ranked)
	local pending = {}
	for i = 1, #blocks do
		pending[i] = true
	end
	local frames, evals, peakEvals, peakMs, totalMs = 0, 0, 0, 0, 0
	local list, head, since = {}, 1, 0
	local function jobsNow()
		local jobs = {}
		for i in pending do
			local b = blocks[i]
			table.insert(jobs, { key = i, dist = dist(b, cam), cost = IceLodLogic.cost(fullCount[b.sp.id]) })
		end
		return jobs
	end
	while next(pending) do
		frames += 1
		local t0 = os.clock()
		local e = 0
		local firstJob, n
		if ranked then
			since += 1 / FPS
			if frames == 1 or since >= IceLodLogic.REFRESH or head > #list then
				since = 0
				list = jobsNow()
				e = #list
				IceLodLogic.rank(list)
				head = 1
			end
			firstJob = head
			n = IceLodLogic.batch(list, head)
			head += n
		else
			list = jobsNow()
			e = #list
			n = IceLodLogic.take(list)
			firstJob = 1
		end
		local ms = (os.clock() - t0) * 1000
		for k = firstJob, firstJob + n - 1 do
			pending[list[k].key] = nil
		end
		evals += e
		peakEvals = math.max(peakEvals, e)
		peakMs = math.max(peakMs, ms)
		totalMs += ms
	end
	return frames, evals, peakEvals, peakMs, totalMs
end

print("")
print("pump selection (B9) | backlog | every frame: frames, distances total/peak frame, Lune ms peak/total | ranked on change: same")
local _, entry0 = zoneBlocks(Biomes.list[1])
local cam0 = Vector3.new(Biomes.list[1].origin.X, 12, entry0 + 12)
for _, n in { 30, 90, 240 } do
	local blocks = table.move(all, 1, math.min(n, #all), 1, {})
	local bf, be, bp, bms, btot = drainSelect(blocks, cam0, false)
	local af, ae, ap, ams, atot = drainSelect(blocks, cam0, true)
	print(
		string.format(
			"                    | %7d | %3d frames, %5d / %3d, %5.2f / %6.2f ms | %3d frames, %5d / %3d, %5.2f / %6.2f ms",
			#blocks, bf, be, bp, bms, btot, af, ae, ap, ams, atot
		)
	)
end
