--!nocheck
-- Independent offline bound on the default 1x mouse matrix. No tests, options,
-- player samples or production functions are modified. Run from the repo root.
local env = require("../../../tools/sim/lune_env")
local V = require("@lune/roblox").Vector2
local shared = env.services.ReplicatedStorage.Shared
local I = env.require(shared.Logic.IceLogic)
local T = env.require(shared.Logic.TraceLogic)
local cfg = env.require(shared.Config.Trace)
local hand = env.require(env.services.ServerStorage.Tests.TraceHand)
local assist = env.require(shared.Logic.ThawAssist)
local E = env.require(shared.Logic.EconomyLogic)
local overheat = env.require(shared.Logic.OverheatLogic)
local biomes = env.require(shared.Config.Biomes).list
local classes = env.require(shared.Config.IceClasses).list
local rarities = env.require(shared.Config.Rarities).list
local blocks, passes, firsts, rejected, slivers = 0, 0, 0, 0, 0
local opening, proven = 0, 0

-- Restrict to samples whose entire spot lies strictly within a single straight
-- segment. A pointer can heat such a sample only when its projection onto the
-- segment axis is within SPOT. Count even off-line time meeting that condition.
local function upper(s, l, flat, j, i)
	local c = (j - 0.5) * l.h
	local a, b = l.cum[i - 1], l.cum[i]
	if c - cfg.SPOT <= a or c + cfg.SPOT >= b then
		return nil
	end
	local x, y = l.xs[i - 1], l.ys[i - 1]
	local ux, uy = (l.xs[i] - x) / (b - a), (l.ys[i] - y) / (b - a)
	local function project(n)
		return (flat[n] * s.sx - x) * ux + (flat[n + 1] * s.sy - y) * uy + a - c
	end
	local radius = cfg.SPOT + 1e-9
	if math.abs(project(#flat - 5)) <= radius then
		return nil
	end
	local p, total = project(1), 0
	for n = 4, #flat - 5, 3 do
		local q = project(n)
		local lo, hi = math.min(p, q), math.max(p, q)
		local time = 0
		if hi >= -radius and lo <= radius then
			time = if hi - lo < 1e-10 then 1 else (math.min(hi, radius) - math.max(lo, -radius)) / (hi - lo)
		end
		total += flat[n + 2] * time
		p = q
	end
	return total * T.endBoost(l, j) / s.need
end

-- Lower bound for a sliver witness. Subdivide a frame to enclose every
-- possible pointer position in a ball of radius r about its midpoint. Every
-- segment's distance and its clamped projection move by at most r. A segment
-- farther than best + 2r cannot be nearest at any instant in that interval.
local function lower(s, l, flat)
	local x, y = flat[1] * s.sx, flat[2] * s.sy
	local seen = table.create(#l.melt, 0)
	local d, arc = {}, {}
	local elapsed = 0
	for n = 4, #flat - 5, 3 do
		local tx, ty = flat[n] * s.sx, flat[n + 1] * s.sy
		local dx, dy, dt = tx - x, ty - y, flat[n + 2]
		local length = math.sqrt(dx * dx + dy * dy)
		local pieces = math.max(1, math.ceil(length / 0.00025))
		local r = length / (2 * pieces) + 1e-9
		elapsed += dt
		for p = 1, pieces do
			local q = (p - 0.5) / pieces
			local mx, my = x + dx * q, y + dy * q
			local best = math.huge
			for _, line in s.layers[1] do
				for i = 2, #line.xs do
					local ax, ay = line.xs[i - 1], line.ys[i - 1]
					local vx, vy = line.xs[i] - ax, line.ys[i] - ay
					local t = math.clamp(((mx - ax) * vx + (my - ay) * vy) / (vx * vx + vy * vy), 0, 1)
					local dist = math.sqrt((ax + t * vx - mx) ^ 2 + (ay + t * vy - my) ^ 2)
					if line == l then
						d[i], arc[i] = dist, line.cum[i - 1] + t * (line.cum[i] - line.cum[i - 1])
						best = math.min(best, dist)
					elseif dist - r <= s.contact then
						return 0 -- another seam might win
					end
				end
			end
			if best + r > s.contact then
				return 0
			end -- could break contact
			for j = 1, #seen do
				local guaranteed = true
				for i = 2, #l.xs do
					if d[i] <= best + 2 * r then
						local gap = math.abs((j - 0.5) * l.h - arc[i])
						if l.closed then
							gap = math.min(gap, l.length - gap)
						end
						if gap + r > cfg.SPOT then
							guaranteed = false
							break
						end
					end
				end
				if guaranteed then
					seen[j] += dt / pieces
				end
			end
		end
		x, y = tx, ty
	end
	assert(elapsed > cfg.WARMUP, "stroke ended during warm-up")
	local floor = 1
	for j, time in seen do
		floor = math.min(floor, time * T.endBoost(l, j) / s.need)
	end
	return floor
end

local function first(layer, t, seed, layerIndex)
	local contact = math.min(T.contact(t.thick, 150, t.zone), T.serverContact(t.thick, t.zone))
	local s = T.state({ layer }, t.scale, t.need, contact, false, t.initial)
	T.setTool(s, overheat.tool({ ratio = t.ratio }), 1)
	local l = s.layers[1][1]
	if T.instant(s) or t.initial ~= 0 then
		return
	end
	firsts += 1
	local flat = hand.pass(s, 1, {
		pace = 1,
		ppu = 150,
		jitter = 3,
		dtVar = 0.2,
		speedVar = 0.1,
		lag = 0.02,
		pixel = true,
		maxPx = 400,
		seed = seed,
		lineVar = 0.1,
		short = 12,
	})
	local low = math.min(table.unpack(l.melt))
	local worst, sample = 1, 0
	for j = 1, #l.melt do
		for i = 2, #l.xs do
			local cap = upper(s, l, flat, j, i)
			if cap and cap < worst then
				worst, sample = cap, j
			end
		end
	end
	if worst >= cfg.SNAP - 1e-6 then
		return
	end
	rejected += 1
	if layerIndex == 1 then
		opening += 1
	end
	if low >= 0.9 then
		slivers += 1
	end
	if low >= 0.9 and layerIndex == 1 then
		local floor = lower(s, l, flat)
		if floor > 0.900001 then
			proven += 1
			print(
				string.format(
					"continuous sliver block=%d all samples >=%.6f, sample %d <=%.6f",
					blocks,
					floor,
					sample,
					worst
				)
			)
		end
	end
	if rejected <= 3 or (low >= 0.9 and slivers <= 3) then
		print(
			string.format(
				"block=%d layer=%d seed=%d sample=%d/%d need=%.6fs cap=%.6f actual=%.6f minimum=%.6f",
				blocks,
				layerIndex,
				seed,
				sample,
				#l.melt,
				s.need,
				worst,
				l.melt[sample],
				low
			)
		)
	end
end

-- Same deterministic inputs as trace_sim.passBlocks, passRun and playerPass.
-- Only the first seam of each layer is traced. It has no heat from earlier
-- passes, and the preceding LIFT clears burst grace. Count all eligible seams.
local function block(rng, biome, class, rarity, species)
	local roll = {
		sp = species[rng:NextInteger(1, #species)].id,
		rarity = rarity.id,
		sz = I.rollSize(class.id, rng),
		cls = class.id,
	}
	local size = I.blockFor(biome.id, roll)
	local seed = rng:NextInteger(1, 2 ^ 30)
	local need = I.requiredHeat(biome.id, class.id)
	for _, p in { 1, 3 } do
		blocks += 1
		local t = I.thaw({
			rarity = rarity.id,
			seed = seed,
			cls = class.id,
			biome = biome.id,
			need = need,
			heat = I.fullHeat(class.id, need) * p,
			speed = E.speedFactor(nil),
			width = E.lineWidth(0, nil),
			factor = 1,
			assist = assist.player(nil),
			face = V.new(size.X, size.Y),
		})
		local ordinal = 0
		for li, layer in t.layers do
			for k, seam in layer do
				ordinal += 1
				local v = 2 * cfg.SPOT / t.need
				local l = T.line(seam, t.scale.X, t.scale.Y, t.initial)
				if l.length / v >= 0.6 and v <= 400 / 150 then
					passes += 1
					if k == 1 then
						first(layer, t, (blocks * 1009 + 100 + ordinal) * 7919, li)
					end
				end
			end
		end
	end
end
for _, rarity in rarities do
	for _, class in classes do
		if (class.weights[rarity.tier] or 0) > 0 then
			local rng = env.Random.new(69 * 97 + rarity.tier * 17 + class.order)
			for i = 1, 5 do
				for zi = 1, #biomes do
					local biome = biomes[(i + zi - 2) % #biomes + 1]
					local species = I.allowed(biome.id, rarity.id, class.id)
					if #species > 0 then
						block(rng, biome, class, rarity, species)
						break
					end
				end
			end
		end
	end
end
print(
	"blocks",
	blocks,
	"eligible",
	passes,
	"firsts",
	firsts,
	"underheated beyond last spot",
	rejected,
	"including slivers",
	slivers
)
print("first layer alone", opening, "proven continuous slivers", proven)
print(
	string.format(
		"SNAP %.3f SPOT %.3f | first-layer witnesses alone cap the whole matrix at %.3f%%",
		cfg.SNAP,
		cfg.SPOT,
		100 * (passes - opening) / passes
	)
)
