--!strict
-- Spec rev 29 (owner 2026-12-04: "the ice-block spawn across a zone is not even; they are in clusters;
-- near the end of the zone there are none"). Pure simulation of IceSpawnLogic.find in zones shaped like
-- the built ones (world/Biome.luau: 240 x 440, winding path, landmark at 52 % depth, decor clusters
-- around the rev 16 clearings, props at the wall feet): each zone is filled to PER_ZONE blocks, then
-- blocks near the entry crack and the zone refills, many times. Checked: every depth fifth holds its
-- share (mean 6 +- 3 per fifth, most single counts within 6 +- 3), the last fifth is never empty, the
-- blocks are spread (mean nearest-neighbour distance at least 80 % of a Poisson-disc fill of the same
-- ground, no fill below 65 %), bigger classes stand deeper on average and Small and Medium also reach
-- the far end. Runs offline too: `lune run tools/sim/run_specs.luau IceSpread.spec`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any

local PATH_WIDTH = 10 -- world/Biome.luau PATH_WIDTH
local CYCLES = 15 -- crack-and-refill rounds per zone after the first fill
local CRACKS = 10 -- blocks cracked per round

type Disc = { x: number, z: number, r: number }

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- A zone field the way world/Biome.luau builds one (path points pA..pF around the landmark).
local function zoneField(biomeId: string, lmRadius: number, sx: number, rng: Random): any
	local o, hx, hz = Vector3.new(0, 0, -400), 120, 220
	local field = {
		biome = biomeId,
		origin = o,
		halfX = hx,
		halfZ = hz,
		path = {},
		pathWidth = PATH_WIDTH,
		landmark = Vector3.zero,
		landmarkRadius = lmRadius,
	}
	local function depthZ(t: number): number
		return IceSpawnLogic.depthZ(field, t)
	end
	local lm = Vector3.new(o.X + sx * 18, 0, depthZ(0.52))
	field.landmark = lm
	local sideX = -sx * math.min(18 + lmRadius + 16, hx - 18)
	field.path = {
		Vector3.new(o.X, 0, o.Z + hz + 1),
		Vector3.new(o.X - sx * (22 + rng:NextNumber() * 16), 0, depthZ(0.24)),
		Vector3.new(o.X + sideX, 0, lm.Z + 10),
		Vector3.new(o.X + sideX * 0.85, 0, lm.Z - lmRadius * 0.7),
		Vector3.new(o.X - sx * (12 + rng:NextNumber() * 14), 0, depthZ(0.86)),
		Vector3.new(o.X, 0, o.Z - hz - 1),
	}
	return field
end

-- Decor as discs, the way world/Biome.luau scatters it: the rev 16 clearings (13/8/5/3 by the old
-- bands, plus the Core's by the exit) stay open, 39 cluster discs (radius 5-10, 16 apart) fill the
-- rest of the open ground, and props stand 7-22 studs off each long wall every 24-54 studs.
local function decor(field: any, sx: number, rng: Random): { Disc }
	local o, hx, hz = field.origin, field.halfX, field.halfZ
	local function gateOrLandmarkOrPath(p: Vector3, landmarkClear: number, pathClear: number): boolean
		return IceSpawnLogic.inGate(field, p)
			or flat(p, field.landmark) < field.landmarkRadius + landmarkClear
			or IceSpawnLogic.pathDistance(field, p) < pathClear
	end
	local clearings: { { p: Vector3, gap: number } } = {}
	for _, c in { { 13, 0.06, 0.4, 13 }, { 8, 0.28, 0.58, 15 }, { 5, 0.44, 0.74, 18 }, { 3, 0.7, 0.88, 22 } } do
		local want, t0, t1, gap = c[1], c[2], c[3], c[4]
		local got, tries = 0, 0
		while got < want and tries < want * 400 do
			tries += 1
			local p = Vector3.new(
				o.X + (rng:NextNumber() * 2 - 1) * (hx - IceSpawnLogic.SIDE_MARGIN),
				0,
				IceSpawnLogic.depthZ(field, t0 + rng:NextNumber() * (t1 - t0))
			)
			local ok = not gateOrLandmarkOrPath(p, 8, 8)
			for _, q in clearings do
				if ok and flat(q.p, p) < math.max(gap, q.gap) then
					ok = false
				end
			end
			if ok then
				table.insert(clearings, { p = p, gap = gap })
				got += 1
			end
		end
	end
	table.insert(clearings, { p = Vector3.new(o.X + sx * 40, 0, IceSpawnLogic.depthZ(field, 0.9)), gap = 24 })
	local function nearClearing(p: Vector3, d: number): boolean
		for _, q in clearings do
			if flat(q.p, p) < d + q.gap * 0.3 then
				return true
			end
		end
		return false
	end
	local discs: { Disc } = {}
	local tries = 0
	local centres: { Vector3 } = {}
	while #centres < 39 and tries < 39 * 60 do
		tries += 1
		local p =
			Vector3.new(o.X + (rng:NextNumber() * 2 - 1) * (hx - 18), 0, o.Z + (rng:NextNumber() * 2 - 1) * (hz - 18))
		local ok = not (IceSpawnLogic.inSightline(field, p) or nearClearing(p, 11) or gateOrLandmarkOrPath(p, 10, 11))
		for _, q in centres do
			if ok and flat(q, p) < 16 then
				ok = false
			end
		end
		if ok then
			table.insert(centres, p)
			table.insert(discs, { x = p.X, z = p.Z, r = 5 + rng:NextNumber() * 5 })
		end
	end
	for _, side in { -1, 1 } do
		local t = 8 + rng:NextNumber() * 20
		while t < 2 * hz - 8 do
			local p = Vector3.new(o.X + side * (hx - 7 - rng:NextNumber() * 15), 0, o.Z - hz + t)
			if not nearClearing(p, 9) and IceSpawnLogic.pathDistance(field, p) >= 8 then
				table.insert(discs, { x = p.X, z = p.Z, r = 3 + rng:NextNumber() * 3 })
			end
			t += 24 + rng:NextNumber() * 30
		end
	end
	return discs
end

-- The engine query stand-in: the box (its XZ half-diagonal) overlaps a decor disc.
local function discQuery(discs: { Disc }): (CFrame, Vector3) -> boolean
	return function(boxCf: CFrame, boxSize: Vector3): boolean
		local c = boxCf.Position
		local half = math.sqrt(boxSize.X * boxSize.X + boxSize.Z * boxSize.Z) / 2
		for _, d in discs do
			if Vector2.new(c.X - d.x, c.Z - d.z).Magnitude < d.r + half then
				return true
			end
		end
		return false
	end
end

local function meanNearest(points: { Vector3 }): number
	local sum = 0
	for i, p in points do
		local best = math.huge
		for j, q in points do
			if i ~= j then
				best = math.min(best, flat(p, q))
			end
		end
		sum += best
	end
	return sum / #points
end

-- Open ground for any block of footprint `radius`: the zone's place rules without the class ranges.
local function openGround(field: any, p: Vector3, radius: number): boolean
	return not (
		IceSpawnLogic.inGate(field, p, radius)
		or IceSpawnLogic.inCorridor(field, p, radius)
		or flat(p, field.landmark) < field.landmarkRadius + IceSpawnLogic.LANDMARK_CLEAR + radius
		or IceSpawnLogic.pathDistance(field, p) < field.pathWidth / 2 + IceSpawnLogic.PATH_CLEAR + radius
	)
end

-- Reference: a Poisson-disc fill (dart throwing) of PER_ZONE points on the zone's open ground between
-- the entry and exit buffers, with the largest disc gap (in 3-stud steps) that still fits them all;
-- its mean nearest-neighbour distance.
local function poissonDisc(field: any, blocked: (CFrame, Vector3) -> boolean, rng: Random): number
	local footprint = Vector3.new(4.8, 4, 4.8) -- about a Small block
	local radius = IceSpawnLogic.footprint(footprint)
	local t0, t1 = IceSpawnLogic.DEPTH_T0, IceSpawnLogic.DEPTH_T1
	local gap = 54
	while gap > 10 do
		local pts: { Vector3 } = {}
		local tries = 0
		while #pts < IceSpawnLogic.PER_ZONE and tries < 3000 do
			tries += 1
			local p = Vector3.new(
				field.origin.X + (rng:NextNumber() * 2 - 1) * (field.halfX - IceSpawnLogic.SIDE_MARGIN),
				0,
				IceSpawnLogic.depthZ(field, t0 + rng:NextNumber() * (t1 - t0))
			)
			local ok = openGround(field, p, radius)
			for _, q in pts do
				if ok and flat(p, q) < gap then
					ok = false
				end
			end
			if ok then
				local boxCf, boxSize = IceSpawnLogic.queryBox(CFrame.new(p), footprint)
				if not blocked(boxCf, boxSize) then
					table.insert(pts, p)
				end
			end
		end
		if #pts == IceSpawnLogic.PER_ZONE then
			return meanNearest(pts)
		end
		gap -= 3
	end
	error("no Poisson-disc fill fits the zone")
end

type Block = { pos: Vector3, gap: number, cls: string }

return function(t: any)
	t.test("rev 29 spread: blocks cover the whole zone depth evenly, no clumps, the far end filled", function()
		local zones = { Biomes.starter.id, Biomes.list[2].id }
		local fifthSum = { 0, 0, 0, 0, 0 }
		local cells, cellsIn, fills = 0, 0, 0
		local ratioSum, ratioMin = 0, math.huge
		local depthSum: { [string]: number } = {}
		local depthN: { [string]: number } = {}
		local lastFifth: { [string]: number } = {}
		local k = 0
		for _, lmRadius in { 30, 46, 54, 62 } do
			for _, sx in { -1, 1 } do
				k += 1
				local biomeId = zones[(k % 2) + 1]
				local rng = Random.new(100 + k)
				local field = zoneField(biomeId, lmRadius, sx, rng)
				local blocked = discQuery(decor(field, sx, rng))
				local reference = poissonDisc(field, blocked, rng)
				local blocks: { Block } = {}
				local counts: { [string]: number } = {}
				local function fill()
					local guard = 0
					while #blocks < IceSpawnLogic.PER_ZONE and guard < 400 do
						guard += 1
						local cls = IceSpawnLogic.pickClass(biomeId, counts, rng)
						local range = IceClasses.get(cls).size
						local sz = range[1] + rng:NextNumber() * (range[2] - range[1])
						local size = IceLogic.blockSize(biomeId, sz)
						local others = {}
						for _, b in blocks do
							table.insert(others, { pos = b.pos, gap = b.gap })
						end
						local cf = IceSpawnLogic.find(field, cls, size, others, {}, rng, blocked)
						if cf then
							table.insert(blocks, { pos = cf.Position, gap = IceSpawnLogic.band(cls).gap, cls = cls })
							counts[cls] = (counts[cls] or 0) + 1
						end
					end
					if #blocks < IceSpawnLogic.PER_ZONE then
						error(`{biomeId} lm {lmRadius}: only {#blocks}/{IceSpawnLogic.PER_ZONE} blocks fit`)
					end
					fills += 1
					local fifths = { 0, 0, 0, 0, 0 }
					local points = {}
					for _, b in blocks do
						local d = IceSpawnLogic.depthOf(field, b.pos)
						local i = math.clamp(math.floor(d * 5) + 1, 1, 5)
						fifths[i] += 1
						table.insert(points, b.pos)
						depthSum[b.cls] = (depthSum[b.cls] or 0) + d
						depthN[b.cls] = (depthN[b.cls] or 0) + 1
						if i == 5 then
							lastFifth[b.cls] = (lastFifth[b.cls] or 0) + 1
						end
					end
					if fifths[5] == 0 then
						error(`{biomeId} lm {lmRadius}: the last fifth is empty`)
					end
					for i, n in fifths do
						fifthSum[i] += n
						cells += 1
						if math.abs(n - 6) <= 3 then
							cellsIn += 1
						end
					end
					local ratio = meanNearest(points) / reference
					ratioSum += ratio
					ratioMin = math.min(ratioMin, ratio)
				end
				fill()
				for _ = 1, CYCLES do
					-- players crack the classes they can reach, nearer the entry more often
					for _ = 1, CRACKS do
						local reach: { Block } = {}
						for _, b in blocks do
							if b.cls == "small" or b.cls == "medium" or b.cls == "large" then
								table.insert(reach, b)
							end
						end
						if #reach == 0 then
							break
						end
						table.sort(reach, function(a, b)
							return a.pos.Z > b.pos.Z
						end)
						local pick = reach[math.floor(rng:NextNumber() ^ 2 * #reach) + 1]
						table.remove(blocks, table.find(blocks, pick) :: number)
						counts[pick.cls] -= 1
					end
					fill()
				end
			end
		end
		local means = {}
		for i, s in fifthSum do
			means[i] = s / fills
			if math.abs(means[i] - 6) > 3 then
				error(`depth fifth {i}: mean {means[i]} blocks, not 6 +- 3`)
			end
		end
		local share = cellsIn / cells
		local ratioMean = ratioSum / fills
		print(
			string.format(
				"IceSpread: %d fills, fifths %.1f/%.1f/%.1f/%.1f/%.1f, %.0f %% of counts in 6 +- 3, NN/Poisson-disc mean %.2f min %.2f",
				fills,
				means[1],
				means[2],
				means[3],
				means[4],
				means[5],
				share * 100,
				ratioMean,
				ratioMin
			)
		)
		t.expect(share >= 0.85).toBe(true)
		t.expect(ratioMean >= 0.8).toBe(true)
		t.expect(ratioMin >= 0.65).toBe(true)
		-- bigger classes lean deeper; Small and Medium still reach the far end
		local function meanDepth(cls: string): number
			return (depthSum[cls] or 0) / math.max(depthN[cls] or 0, 1)
		end
		local bigSum, bigN = 0, 0
		for _, cls in { "large", "titan", "core" } do
			bigSum += depthSum[cls] or 0
			bigN += depthN[cls] or 0
		end
		t.expect(bigN > 0).toBe(true)
		t.expect(bigSum / bigN > meanDepth("small")).toBe(true)
		t.expect((lastFifth.small or 0) > 0).toBe(true)
		t.expect((lastFifth.medium or 0) > 0).toBe(true)
	end)

	-- Spec rev 112 (16 players per server, SRV-01-AC3): a zone with 16 players in it keeps
	-- IceSpawnLogic.slotsFor(16) = 36 slots. All 36 blocks must fit every zone layout with the 16
	-- players standing on the path (IceSpawnLogic.find keeps its distance from them), the last fifth
	-- still holding blocks.
	t.test("SRV-01-AC3 crowd slots: 36 blocks fit every zone layout with 16 players in it", function()
		local want = IceSpawnLogic.slotsFor(16)
		t.expect(want).toBe(36)
		local k = 0
		for _, lmRadius in { 30, 46, 54, 62 } do
			for _, sx in { -1, 1 } do
				k += 1
				local biomeId = if k % 2 == 0 then Biomes.starter.id else Biomes.list[2].id
				local rng = Random.new(500 + k)
				local field = zoneField(biomeId, lmRadius, sx, rng)
				local blocked = discQuery(decor(field, sx, rng))
				-- 16 players along the path, between its points, a few studs off it
				local players: { Vector3 } = {}
				for i = 1, 16 do
					local seg = ((i - 1) % (#field.path - 1)) + 1
					local a, b = field.path[seg], field.path[seg + 1]
					local p = a:Lerp(b, rng:NextNumber())
					table.insert(players, p + Vector3.new(rng:NextNumber() * 8 - 4, 0, rng:NextNumber() * 8 - 4))
				end
				local blocks: { Block } = {}
				local counts: { [string]: number } = {}
				local guard = 0
				while #blocks < want and guard < 600 do
					guard += 1
					local cls = IceSpawnLogic.pickClass(biomeId, counts, rng)
					local range = IceClasses.get(cls).size
					local sz = range[1] + rng:NextNumber() * (range[2] - range[1])
					local size = IceLogic.blockSize(biomeId, sz)
					local others = {}
					for _, b in blocks do
						table.insert(others, { pos = b.pos, gap = b.gap })
					end
					local cf = IceSpawnLogic.find(field, cls, size, others, players, rng, blocked)
					if cf then
						table.insert(blocks, { pos = cf.Position, gap = IceSpawnLogic.band(cls).gap, cls = cls })
						counts[cls] = (counts[cls] or 0) + 1
					end
				end
				t.expect(`{biomeId} lm {lmRadius} sx {sx}: {#blocks}/{want}`)
					.toBe(`{biomeId} lm {lmRadius} sx {sx}: {want}/{want}`)
				local last = 0
				for _, b in blocks do
					if IceSpawnLogic.depthOf(field, b.pos) >= 0.8 then
						last += 1
					end
				end
				t.expect(last > 0).toBe(true)
			end
		end
	end)
end
