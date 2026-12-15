--!nocheck
-- Offline diagnostic. Inputs from trace-365/bounds.luau, with only opening passes.
-- No overrides to game or tests. Run from the repo root with Lune.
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
local blocks, passes, firsts = 0, 0, 0
local proof, prefixProof, over, closed = 0, 0, 0, 0
local proofIDs = {}
local function opening(t, seed)
	local contact = math.min(T.contact(t.thick, 150, t.zone), T.serverContact(t.thick, t.zone))
	local s = T.state(t.layers, t.scale, t.need, contact, false, t.initial)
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
	assert(s.need == t.need, "opening dwell differs from the thaw")
	local need = s.need
	local n = #l.melt
	local supply = table.create(n, 0)
	local axis, dist = {}, {}
	local free = {}
	-- Every projected position on a segment and every distance to it varies by
	-- at most r about the interval midpoint. Include all candidates within 2r
	-- of the nearest and enlarge the arc test by r. We ignore loss of contact
	-- and all competition from other lines, overestimating available exposure.
	local function clip(x, y, r, dt)
		local best = math.huge
		for i = 2, #l.xs do
			local ox, oy = l.xs[i - 1], l.ys[i - 1]
			local u, v = l.xs[i] - ox, l.ys[i] - oy
			local f = math.clamp(((x - ox) * u + (y - oy) * v) / (u ^ 2 + v ^ 2), 0, 1)
			dist[i] = math.sqrt((ox + f * u - x) ^ 2 + (oy + f * v - y) ^ 2)
			axis[i] = l.cum[i - 1] + f * (l.cum[i] - l.cum[i - 1])
			best = math.min(best, dist[i])
		end
		-- Only one segment wins. Supply every possible center on the busiest
		-- candidate at the full rate, even those already melted. Charge this
		-- capacity to the earliest reachable index for the prefix bound.
		local maxCount = 0
		local first = n + 1
		for i = 2, #l.xs do
			if dist[i] > best + 2 * r then
				continue
			end
			local lo, hi = T.range(l, axis[i], axis[i], cfg.SPOT + r)
			maxCount = math.max(maxCount, hi - lo + 1)
			if hi > n or lo < 1 then
				first = 1
			else
				first = math.min(first, lo)
			end
			if not dt then
				for j = lo, hi do
					free[T.wrap(l, j)] = true
				end
			end
		end
		if dt and maxCount > 0 then
			supply[first] += dt * maxCount / need
		end
	end
	local x, y = flat[1] * s.sx, flat[2] * s.sy
	for i = 4, #flat - 5, 3 do
		local tx, ty = flat[i] * s.sx, flat[i + 1] * s.sy
		local dx, dy = tx - x, ty - y
		local len = math.sqrt(dx * dx + dy * dy)
		local nstep = math.max(1, math.ceil(len / 0.00025))
		local r = len / (2 * nstep) + 1e-8
		local dt = flat[i + 2] / nstep
		for step = 1, nstep do
			local f = (step - 0.5) / nstep
			clip(x + dx * f, y + dy * f, r, dt)
		end
		x, y = tx, ty
	end
	-- A final stationary hold gets unlimited time. Exempt every sample
	-- any possible nearest segment could touch there, even in a tie.
	clip(x, y, 1e-8, nil)
	-- Sample-time units. A full second of exposure before end compensation
	-- costs 1 / need. An end sample costs only SNAP / endBoost to close.
	local have, requirement = 0, 0
	local short = false
	for j = 1, n do
		have += supply[j]
		if not free[j] then
			requirement += cfg.SNAP / T.endBoost(l, j)
		end
		if requirement > have + 1e-6 then
			short = true
		end
	end
	if l.closed then
		closed += 1
	end
	if short then
		prefixProof += 1
		local openOutside = false
		for j, m in l.melt do
			if m < cfg.CLOSED and not free[j] then
				openOutside = true
			end
		end
		assert(openOutside, "upper bound lost a real pass")
	end
	if requirement > have + 1e-6 then
		proof += 1
		table.insert(proofIDs, blocks)
		if requirement > have * 1.01 then
			over += 1
		end
		if proof <= 3 then
			print("witness", blocks, "req", requirement, "maxEnergy", have, "seed", seed)
		end
	end
end
-- Same deterministic inputs as trace_sim.passBlocks, passRun and playerPass.
-- Only the first seam of the first layer is traced. There is no prior heat.
-- Count all eligible seams across all layers for the gate denominator.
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
					if li == 1 and k == 1 then
						opening(t, (blocks * 1009 + 100 + ordinal) * 7919)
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
assert(firsts == 240 and passes == 1176, "default-seed pass population changed")
print("opening passes", firsts, "closed shapes", closed, "matrix", passes)
print("total short", proof, "prefix short", prefixProof, "more than 1% short", over)
print("blocks", table.concat(proofIDs, ","))
print(
	string.format(
		"upper bound %d/%d (%.3f%%), required %d",
		passes - proof,
		passes,
		100 * (passes - proof) / passes,
		math.ceil(0.98 * passes)
	)
)
