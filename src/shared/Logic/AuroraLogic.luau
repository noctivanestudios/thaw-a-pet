--!strict
-- Pure northern-lights rules (WTH-01; the owner's design of 2026-12-04, docs/notes/AURORA.md): the lines
-- of square pillars in the one high layer (a seeded walk on a square grid: corner-to-corner steps, now and
-- then a side-by-side pair, a turn every one to three cells, lines crossing), the pillars and the faces
-- each one draws, each pillar's own flicker, how the rig follows the camera, and what it costs. The client
-- (Effects/Aurora) turns these numbers into beams; tests/Aurora.spec.luau checks them offline.

local AuroraData = require(script.Parent.Parent.Config.AuroraData)
local SkyData = require(script.Parent.Parent.Config.SkyData)
local Stream = require(script.Parent.Stream)

local AuroraLogic = {}

export type Line = {
	cells: { { number } }, -- {x, z} grid cells in walk order
	moves: { number }, -- index into MOVES of each step (#cells - 1 of them)
}

export type Pillar = {
	line: number, -- the first line through this cell
	cell: { number },
	base: Vector3, -- centre of the bottom face, rig space
	height: number,
	size: number, -- the square's side (CELL, or CELL x FAR.SCALE in the far ring)
	far: boolean, -- in the far ring: draws one side face, the one facing the rig centre most
	period: number, -- flicker period, seconds
	phase: number, -- radians
	faceX: number, -- +1 or -1: which X side face it draws (the one facing the rig centre)
	faceZ: number, -- +1 or -1: which Z side face
	bottom: boolean, -- also draws its bottom face
}

-- Grid steps: four diagonals (corner to corner) first, then four sides (side by side).
local MOVES: { { number } } = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
AuroraLogic.MOVES = MOVES

local function key(x: number, z: number): string
	return `{x},{z}`
end

local function angleDiff(a: number, b: number): number
	return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
end

-- The turn between two grid steps, in eighths of a full turn (-3..4).
local function turnOf(a: number, b: number): number
	local d = math.atan2(MOVES[b][2], MOVES[b][1]) - math.atan2(MOVES[a][2], MOVES[a][1])
	return (math.round(d / (math.pi / 4)) + 3) % 8 - 3
end
AuroraLogic.turnOf = turnOf

local WINDOW = 9 -- no stretch of this many turns appears in two lines

local lineCache: { Line }? = nil

type WalkConfig = {
	seed: number,
	rIn: number, -- the layer's inner and outer radius, in cells (0: a disc)
	rOut: number,
	count: number, -- lines
	cells: { number }, -- cells per line (every line a different length)
}

-- The lines of one grid (deterministic): see AuroraData "Lines".
local function walk(cfg: WalkConfig): { Line }
	local rng = Stream.new(cfg.seed)
	local R = cfg.rOut
	local rIn = cfg.rIn
	local used: { [number]: boolean } = {}
	local taken: { [string]: number } = {} -- cell -> the line that took it
	local dirAt: { [string]: { number } } = {} -- cell -> unit direction of the line that took it there
	local takenList: { { number } } = {}
	local windows: { [string]: boolean } = {} -- stretches of WINDOW turns other lines already have
	local out: { Line } = {}
	-- within k x the outer radius, and outside the inner one (a little further out for k < 1: targets)
	local function inside(x: number, z: number, k: number): boolean
		local d2 = x * x + z * z
		return d2 <= (k * R) ^ 2 and d2 >= (if k < 1 then rIn * 1.1 else rIn) ^ 2
	end
	-- how empty the sky is at a point: squared distance to the nearest cell taken so far
	local function emptiness(x: number, z: number): number
		local best = math.huge
		for _, c in takenList do
			best = math.min(best, (c[1] - x) ^ 2 + (c[2] - z) ^ 2)
		end
		return best
	end
	-- of a few random points, the emptiest (best-candidate sampling: lines fill the gaps, no pattern)
	local function emptiest(pick: () -> (number, number)): (number, number)
		local bx, bz, bestE = 0, 0, -1
		for _ = 1, AuroraData.CANDIDATES do
			local x, z = pick()
			local e = emptiness(x, z)
			if e > bestE then
				bx, bz, bestE = x, z, e
			end
		end
		return bx, bz
	end
	-- where a line heads next: a point a third to three quarters of a radius away, inside the layer
	local function target(x: number, z: number): (number, number)
		return emptiest(function()
			for _ = 1, 30 do
				local a = rng.next(0, 2 * math.pi)
				local d = R * rng.next(0.3, 0.75)
				local tx, tz = x + math.cos(a) * d, z + math.sin(a) * d
				if inside(tx, tz, 0.9) then
					return tx, tz
				end
			end
			-- no point found: the same distance out, turned a little (inside the layer for a disc and a ring)
			return x * math.cos(0.5) - z * math.sin(0.5), x * math.sin(0.5) + z * math.cos(0.5)
		end)
	end
	-- the longest run of `cells` (in walk order) within two cells of `other` (parallel strands)
	local function alongside(cells: { { number } }, other: { { number } }): number
		local near: { [string]: boolean } = {}
		for _, c in other do
			for ax = -2, 2 do
				for az = -2, 2 do
					near[key(c[1] + ax, c[2] + az)] = true
				end
			end
		end
		local run, longest = 0, 0
		for _, c in cells do
			run = if near[key(c[1], c[2])] then run + 1 else 0
			longest = math.max(longest, run)
		end
		return longest
	end
	for li = 1, cfg.count do
		local n = rng.int(cfg.cells[1], cfg.cells[2])
		while used[n] do
			n = rng.int(cfg.cells[1], cfg.cells[2])
		end
		used[n] = true
		-- a line that runs alongside another for more than ALONGSIDE cells is grown again (the walk's
		-- costs make that rare; this guarantees it, seeded like the rest)
		local cells: { { number } }, moves: { number }, turns: { number } = {}, {}, {}
		for attempt = 1, AuroraData.REGROW do
			local mark = #takenList
			local added: { string } = {}
			-- start: the emptiest of a few random points of the layer (uniform by area)
			local x, z = emptiest(function()
				local a = rng.next(0, 2 * math.pi)
				local r = math.sqrt(rng.next((rIn * 1.05) ^ 2, (R * 0.92) ^ 2))
				return math.round(math.cos(a) * r), math.round(math.sin(a) * r)
			end)
			table.insert(takenList, { x, z })
			local tx, tz = target(x, z)
			local wander = 0
			cells = { { x, z } }
			moves = {}
			local own: { [string]: number } = { [key(x, z)] = 1 } -- cell -> its index in the line
			if not taken[key(x, z)] then
				taken[key(x, z)] = li
				table.insert(added, key(x, z))
			end
			local last, run, runLen = 0, 0, rng.int(1, AuroraData.MAX_RUN)
			turns = {}
			for step = 2, n do
				if (tx - x) ^ 2 + (tz - z) ^ 2 < 9 then
					tx, tz = target(x, z)
				end
				wander = math.clamp(wander + rng.next(-AuroraData.DRIFT, AuroraData.DRIFT), -0.9, 0.9)
				local heading = math.atan2(tz - z, tx - x) + wander
				local pair = rng.next(0, 1) < AuroraData.PAIR_CHANCE
				local best, bestCost = 0, math.huge
				local k = #moves
				-- the last WINDOW - 1 turns, for the no-repeat rule
				local tail = ""
				if #turns >= WINDOW - 1 then
					tail = table.concat(turns, ",", #turns - WINDOW + 2, #turns) .. ","
				end
				for m, d in MOVES do
					local nx, nz = x + d[1], z + d[2]
					local blocked = own[key(nx, nz)] ~= nil
						or (m == last and run >= runLen)
						or not inside(nx, nz, 1)
						-- no A-B-A-B zigzag (a regular sawtooth)
						or (k >= 3 and m == moves[k - 1] and moves[k] == moves[k - 2])
					if not blocked then
						local cost = angleDiff(math.atan2(d[2], d[1]), heading)
						-- prefer the kind of step asked for (diagonal, or now and then a side-by-side pair)
						if (m > 4) ~= pair then
							cost += 1.2
						end
						-- other lines within two cells: crossing one square on is free, running alongside it pays
						-- (by how parallel the step is to that line there); its own older cells always cost (no
						-- curling back into a loop)
						local len = math.sqrt(d[1] * d[1] + d[2] * d[2])
						for ax = -2, 2 do
							for az = -2, 2 do
								local c = key(nx + ax, nz + az)
								local o = taken[c]
								local v = dirAt[c]
								if o and o ~= li then
									if v then
										cost += AuroraData.NEAR * math.abs(d[1] * v[1] + d[2] * v[2]) / len
									end
								end
								local i = own[c]
								if i and i < step - 3 then
									cost += AuroraData.LOOP
								end
							end
						end
						-- never repeat a stretch of turns another line already has (straight or mirrored)
						if last > 0 and tail ~= "" and windows[tail .. turnOf(last, m)] then
							cost += 5
						end
						if cost < bestCost then
							best, bestCost = m, cost
						end
					end
				end
				if best == 0 then
					break -- boxed in (rare): the line ends here
				end
				if best == last then
					run += 1
				else
					run, runLen = 1, rng.int(1, AuroraData.MAX_RUN)
				end
				if last > 0 then
					table.insert(turns, turnOf(last, best))
				end
				last = best
				x += MOVES[best][1]
				z += MOVES[best][2]
				own[key(x, z)] = step
				local len = math.sqrt(MOVES[best][1] ^ 2 + MOVES[best][2] ^ 2)
				local dir = { MOVES[best][1] / len, MOVES[best][2] / len }
				if step == 2 then
					-- the start cell takes the direction of the first step
					local s0 = key(cells[1][1], cells[1][2])
					if taken[s0] == li and not dirAt[s0] then
						dirAt[s0] = dir
					end
				end
				if not taken[key(x, z)] then
					taken[key(x, z)] = li
					dirAt[key(x, z)] = dir
					table.insert(added, key(x, z))
					table.insert(takenList, { x, z })
				end
				table.insert(cells, { x, z })
				table.insert(moves, best)
			end
			local worst = 0
			for _, other in out do
				worst = math.max(worst, alongside(cells, other.cells), alongside(other.cells, cells))
			end
			if worst <= AuroraData.ALONGSIDE or attempt == AuroraData.REGROW then
				break
			end
			for _, c in added do
				taken[c] = nil
				dirAt[c] = nil
			end
			for i = #takenList, mark + 1, -1 do
				takenList[i] = nil
			end
		end
		-- remember this line's stretches of turns, straight and mirrored
		for i = 1, #turns - WINDOW + 1 do
			local a, b = {}, {}
			for j = i, i + WINDOW - 1 do
				table.insert(a, turns[j])
				table.insert(b, -turns[j])
			end
			windows[table.concat(a, ",")] = true
			windows[table.concat(b, ",")] = true
		end
		table.insert(out, { cells = cells, moves = moves })
	end
	return out
end

-- Every line of the main layer (cached; the same on every client and offline).
function AuroraLogic.lines(): { Line }
	if not lineCache then
		lineCache = walk({
			seed = AuroraData.SEED,
			rIn = 0,
			rOut = AuroraData.RADIUS / AuroraData.CELL,
			count = AuroraData.LINES,
			cells = AuroraData.LINE_CELLS,
		})
	end
	return lineCache :: { Line }
end

local farCache: { Line }? = nil

-- The far ring's lines (AuroraData.FAR; cached): the same walk on a grid of FAR.SCALE x the cell, between
-- FAR.INNER and FAR.OUTER, so the aurora reaches the far sky low over the horizon.
function AuroraLogic.farLines(): { Line }
	if not farCache then
		local cell = AuroraData.CELL * AuroraData.FAR.SCALE
		farCache = walk({
			seed = AuroraData.FAR.SEED,
			rIn = AuroraData.FAR.INNER / cell,
			rOut = AuroraData.FAR.OUTER / cell,
			count = AuroraData.FAR.LINES,
			cells = AuroraData.FAR.LINE_CELLS,
		})
	end
	return farCache :: { Line }
end

local pillarCache: { Pillar }? = nil

-- Every pillar (cached): one per cell (a cell two lines share has one pillar, of the first line).
function AuroraLogic.pillars(): { Pillar }
	if pillarCache then
		return pillarCache
	end
	local rng = Stream.new(AuroraData.SEED + 1)
	local seen: { [string]: boolean } = {}
	local out: { Pillar } = {}
	local sets: { { lines: { Line }, far: boolean } } = {
		{ lines = AuroraLogic.lines(), far = false },
		{ lines = AuroraLogic.farLines(), far = true },
	}
	local index = 0
	for _, set in sets do
		local far = set.far
		local cell = if far then AuroraData.CELL * AuroraData.FAR.SCALE else AuroraData.CELL
		local tall = if far then AuroraData.FAR.HEIGHT_SCALE else 1
		for _, line in set.lines do
			index += 1
			local li = index
			local first = #out + 1
			for _, c in line.cells do
				local k = `{if far then "f" else ""}{key(c[1], c[2])}`
				if not seen[k] then
					seen[k] = true
					local alt = AuroraData.ALTITUDE
					if far then
						-- the far ring sinks outward (AuroraData.FAR.LOW_ALT)
						local F = AuroraData.FAR
						local share =
							math.clamp((math.sqrt(c[1] ^ 2 + c[2] ^ 2) * cell - F.INNER) / (F.OUTER - F.INNER), 0, 1)
						alt += (F.LOW_ALT - AuroraData.ALTITUDE) * share
					end
					local base = Vector3.new(c[1] * cell, alt, c[2] * cell)
					-- a flicker of its own: drawn again while another pillar of the line has nearly the same
					local period, phase = 0, 0
					for _ = 1, 8 do
						period = rng.next(AuroraData.PERIOD[1], AuroraData.PERIOD[2])
						phase = rng.next(0, 2 * math.pi)
						local clash = false
						for j = first, #out do
							local q = out[j]
							clash = clash or (math.abs(q.period - period) < 0.05 and math.abs(q.phase - phase) < 0.1)
						end
						if not clash then
							break
						end
					end
					table.insert(out, {
						line = li,
						cell = c,
						base = base,
						height = rng.next(AuroraData.HEIGHT[1], AuroraData.HEIGHT[2]) * tall,
						size = cell,
						far = far,
						period = period,
						phase = phase,
						faceX = if base.X > 0 then -1 else 1,
						faceZ = if base.Z > 0 then -1 else 1,
						bottom = not far and Vector3.new(base.X, 0, base.Z).Magnitude < AuroraData.BOTTOM_WITHIN,
					})
				end
			end
		end
	end
	pillarCache = out
	return out
end

-- The sky bin of a point of the layer: compass octant (1 = north, clockwise) and distance ring (1 near,
-- 2 middle, 3 far, as shares of RADIUS).
function AuroraLogic.bin(base: Vector3): (number, number)
	local r = Vector3.new(base.X, 0, base.Z).Magnitude / AuroraData.RADIUS
	local o = math.floor((math.deg(math.atan2(base.X, -base.Z)) % 360) / 45) + 1
	return o, if r < 0.36 then 1 elseif r < 0.68 then 2 else 3
end

local lowCache: { [number]: boolean }? = nil

-- The lines Low effects draws (cached): picked one by one, each time the line that fills the most sky bins
-- still empty (a bin counts once it holds two pillars), so fewer lines still cover the whole sky.
local function lowLines(): { [number]: boolean }
	if lowCache then
		return lowCache
	end
	local perLine: { { [number]: number } } = {}
	for _, p in AuroraLogic.pillars() do
		local o, ring = AuroraLogic.bin(p.base)
		perLine[p.line] = perLine[p.line] or {}
		local b = o * 10 + ring
		perLine[p.line][b] = (perLine[p.line][b] or 0) + 1
	end
	local have: { [number]: number } = {}
	local chosen: { [number]: boolean } = {}
	for _ = 1, math.min(AuroraData.LOW_LINES, #AuroraLogic.lines()) do
		local best, bestGain = 0, -1
		for li in AuroraLogic.lines() do
			if not chosen[li] then
				local gain = 0
				local bins: { [number]: number } = perLine[li] or {}
				for b, n in bins do
					local before = have[b] or 0
					gain += math.max(0, math.min(2, before + n) - before)
				end
				if gain > bestGain then
					best, bestGain = li, gain
				end
			end
		end
		chosen[best] = true
		local bins: { [number]: number } = perLine[best] or {}
		for b, n in bins do
			have[b] = (have[b] or 0) + n
		end
	end
	lowCache = chosen
	return chosen
end

-- Whether a pillar is drawn with Low effects (fewer lines, spread over the whole sky; every other far line).
function AuroraLogic.drawn(p: Pillar, low: boolean): boolean
	if p.far then
		return not low or p.line % 2 == 0
	end
	return not low or lowLines()[p.line] == true
end

-- Which side faces a pillar draws: both (X and Z), or in the far ring only the one facing the rig centre
-- most (the other is seen nearly edge on from there).
function AuroraLogic.faces(p: Pillar): (boolean, boolean)
	if not p.far then
		return true, true
	end
	local x = math.abs(p.base.X) >= math.abs(p.base.Z)
	return x, not x
end

-- Beams drawn (Low effects or not): the side faces per pillar, plus the bottom face when near.
function AuroraLogic.beamCount(low: boolean): number
	local n = 0
	for _, p in AuroraLogic.pillars() do
		if AuroraLogic.drawn(p, low) then
			local fx, fz = AuroraLogic.faces(p)
			n += (if fx then 1 else 0) + (if fz then 1 else 0) + (if p.bottom then 1 else 0)
		end
	end
	return n
end

-- A pillar's flicker at time `t`: FLICKER[1]..FLICKER[2], on its own period and phase.
function AuroraLogic.flicker(p: Pillar, t: number): number
	local s = 0.5 + 0.5 * math.sin(2 * math.pi * t / p.period + p.phase)
	local f = AuroraData.FLICKER
	return f[1] + (f[2] - f[1]) * s * s
end

-- Beam Brightness of a pillar at time `t` (fade 0..1: weather x night).
function AuroraLogic.brightness(p: Pillar, t: number, fade: number): number
	return AuroraData.EXPOSURE * AuroraLogic.flicker(p, t) * fade
end

-- How far the sight line from the camera through a pillar's base stays from a landmark's envelope at `s`
-- (1 at the base, more past it): the larger of the horizontal gap to its side (the pillar's half-width `w`
-- spreading with the line) and the height over its top. Plain numbers (called in a loop, no allocation).
local function sightGap(
	s: number,
	px: number,
	pz: number,
	dx: number,
	dz: number,
	w: number,
	radius: number,
	eye: number,
	dy: number,
	top: number
): number
	local x, z = px + s * dx, pz + s * dz
	return math.max(math.sqrt(x * x + z * z) - radius - s * w, eye + s * dy - top)
end

local GOLDEN = 0.6180339887

-- Owner 2026-12-10 (Config/SkyData.KEEP_CLEAR: "Щоб і полярне с'яйво такого не робило"): how much of a
-- pillar shows (0..1, times its brightness) whose bottom face is centred at world `base` and `size` across,
-- for a camera at `cam`. A pillar that stands in a landmark's envelope, or shows in front of it (the sight
-- line from the camera through the pillar runs on into the envelope, so the pillar would be drawn over the
-- landmark), is gone; it fades back in as that line clears the envelope (grown by KEEP_CLEAR_MARGIN) by up
-- to KEEP_CLEAR_FADE studs. Pillars behind a landmark are left to it (it hides them). The sight line only
-- rises past a pillar over the eye, so a base a fade or more over the envelope's top is clear at once: with
-- the layer 510-900 studs over the camera and the tree 640 tall that is nearly every pillar, and the rest
-- need one cheap closest-approach test unless they line up with the tree. `volumes`: SkyData.KEEP_CLEAR.
function AuroraLogic.keepClear(base: Vector3, size: number, cam: Vector3, volumes: { SkyData.Volume }?): number
	local k = 1
	local m = SkyData.KEEP_CLEAR_MARGIN
	local fade = SkyData.KEEP_CLEAR_FADE
	local w = size * 0.71 -- the pillar's half-diagonal
	local dy = base.Y - cam.Y
	for _, v in volumes or SkyData.KEEP_CLEAR do
		local top = v.top + m
		if base.Y - top < fade then
			local radius = v.radius + m
			local px, pz = cam.X - v.centre.X, cam.Z - v.centre.Z
			local dx, dz = base.X - cam.X, base.Z - cam.Z
			-- past S the line is a fade or more over the top (a pillar under the eye: only the pillar itself)
			local S = if dy > 0 then math.max(1, (top + fade - cam.Y) / dy) else 1
			local hh = dx * dx + dz * dz
			local near = if hh > 0 then math.clamp(-(px * dx + pz * dz) / hh, 1, S) else 1
			local nx, nz = px + near * dx, pz + near * dz
			-- the line's closest approach to the envelope's axis: a fade or more off its side, it is clear
			if math.sqrt(nx * nx + nz * nz) - radius - S * w < fade then
				-- the gap is convex along the line: its least value over [1, S] by golden-section search
				local a, b = 1, S
				local c, d = b - GOLDEN * (b - a), a + GOLDEN * (b - a)
				local gc = sightGap(c, px, pz, dx, dz, w, radius, cam.Y, dy, top)
				local gd = sightGap(d, px, pz, dx, dz, w, radius, cam.Y, dy, top)
				for _ = 1, 32 do
					if gc < gd then
						b, d, gd = d, c, gc
						c = b - GOLDEN * (b - a)
						gc = sightGap(c, px, pz, dx, dz, w, radius, cam.Y, dy, top)
					else
						a, c, gc = c, d, gd
						d = a + GOLDEN * (b - a)
						gd = sightGap(d, px, pz, dx, dz, w, radius, cam.Y, dy, top)
					end
				end
				local g = math.min(
					gc,
					gd,
					sightGap(1, px, pz, dx, dz, w, radius, cam.Y, dy, top),
					sightGap(S, px, pz, dx, dz, w, radius, cam.Y, dy, top)
				)
				k = math.min(k, math.clamp(g / fade, 0, 1))
			end
		end
	end
	return k
end

-- The rig chases the camera with a lag (parallax while walking); a long jump re-centres it at once.
function AuroraLogic.follow(rig: Vector3, camera: Vector3, dt: number): Vector3
	local d = camera - rig
	if d.Magnitude > AuroraData.FOLLOW_SNAP then
		return camera
	end
	return rig + d * (1 - math.exp(-dt / AuroraData.FOLLOW_LAG))
end

return AuroraLogic
