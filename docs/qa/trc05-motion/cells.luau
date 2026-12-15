--!strict
-- Independent Lune observer. The simulator's own passRun creates the original noisy hands.
-- Only the diagnostic observer sees the nine extra positions. Nothing is fed back to the beam.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local env = require("../../../tools/sim/lune_env")
local shared = env.services.ReplicatedStorage.Shared
local handNode = env.services.ServerStorage.Tests.TraceHand
local traceNode = shared.Logic.TraceLogic
local cfg = env.require(shared.Config.Trace)
local trace = env.require(traceNode)
local hand = env.require(handNode)
local N = 9
local radius = cfg.SPOT
local target, sub
-- Integrate the actual swept footprint at fixed subcell midpoints. Even count
-- all warm-up contact, including any that is subsequently thrown away.
local function observe(s, l, a, b, dt)
	if l ~= target then
		return
	end
	local lo, hi = trace.range(l, a, b, radius + l.h / 2)
	for j = lo, hi do
		local cell = trace.wrap(l, j)
		local u = sub[cell]
		for m = 1, N do
			local x = (j - 1 + (m - 0.5) / N) * l.h
			local share
			if b == a then
				share = if math.abs(x - a) <= radius then 1 else 0
			else
				share = math.max(0, math.min(x + radius, b) - math.max(x - radius, a)) / (b - a)
			end
			if share > 0 then
				local boost = if l.closed
					then 1
					else 2 * radius / (math.min(l.length, x + radius) - math.max(0, x - radius))
				u[m] += dt / s.need * share * boost
			end
		end
	end
end
-- Instrument the in-memory trace used for replay. The actual simulator hand
-- runs first, and the instrumented replay must match each final cell.
local code, n = fs.readFile(traceNode._file)
	:gsub("local span = a1 %- a0", "local span = a1 - a0\n\tobserve(s,l,a0,a1,dt)")
assert(n == 1, "expected one sweep integration site")
local observed = luau.load(code, {
	debugName = "observed TraceLogic",
	environment = {
		script = traceNode,
		require = env.require,
		observe = observe,
		Vector2 = require("@lune/roblox").Vector2,
	},
})()
local counts
local function measure(s, k, l, flat, seed)
	counts.n += 1
	local final = {}
	if l.open > 0 then
		local probe = table.clone(s)
		trace.sample(probe, flat[#flat - 5], flat[#flat - 4], 0)
		if probe.hit == k then
			local lo, hi = trace.range(l, probe.hitS, probe.hitS, radius)
			for j = lo, hi do
				final[trace.wrap(l, j)] = true
			end
		end
	end
	local outside, low, away = 0, 1, 1
	local weakest = { 1, 1, 1, 1 }
	for j, v in l.melt do
		low = math.min(low, v)
		if final[j] or v >= cfg.CLOSED then
			continue
		end
		away = math.min(away, v)
		outside += 1
		local sum = 0
		local row = sub[j]
		for _, m in row do
			sum += m
		end
		local vals = { math.min(table.unpack(row)), sum / N, math.max(table.unpack(row)), row[(N + 1) / 2] }
		for idx, x in vals do
			weakest[idx] = math.min(weakest[idx], x)
		end
	end
	table.insert(counts.lows, low)
	table.insert(counts.away, away)
	if outside == 0 then
		return
	end
	counts.returns += 1
	if outside >= 0.30 * #l.melt then
		counts.large += 1
	end
	if outside >= 0.25 * #l.melt and outside <= 0.35 * #l.melt then
		counts.near30 += 1
	end
	if low >= 0.9 and outside >= 0.30 * #l.melt then
		counts.hotLarge += 1
		if not counts.witness and outside <= 0.35 * #l.melt then
			counts.witness = string.format(
				"seed=%d closedLoop=%s cells=%d open=%d outsideFinal=%d minimum=%.6f need=%.6f",
				seed,
				tostring(l.closed),
				#l.melt,
				l.open,
				outside,
				low,
				s.need
			)
		end
	end
	for idx, x in weakest do
		if x < cfg.SNAP - 1e-8 then
			counts.short[idx] += 1
		end
	end
end
local function copy(value, seen)
	if type(value) ~= "table" then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, v in value do
		result[copy(key, seen)] = copy(v, seen)
	end
	return result
end
local instrumented = table.clone(hand)
function instrumented.pass(s, k, opts)
	local l = s.layers[s.layer][k]
	local v = opts.pace * 2 * radius / s.need
	if l.length / v < 0.6 or v > opts.maxPx / opts.ppu then
		return hand.pass(s, k, opts)
	end
	assert(not trace.instant(s), "unexpected instant treatment")
	local clone = copy(s, {})
	local flat = hand.pass(s, k, opts)
	target = clone.layers[clone.layer][k]
	sub = {}
	for j, initial in target.melt do
		sub[j] = table.create(N, initial + target.pend[j] / s.need)
	end
	for pos = 1, #flat, 3 do
		observed.sample(clone, flat[pos], flat[pos + 1], flat[pos + 2])
	end
	assert(l.open == target.open, "replay open differs")
	for j, value in l.melt do
		assert(math.abs(value - target.melt[j]) < 1e-8, "replay melt differs")
	end
	measure(s, k, l, flat, opts.seed)
	target = nil
	return flat
end
local proxy = table.clone(env)
proxy.require = function(node)
	return if node == handNode then instrumented else env.require(node)
end
local src = fs.readFile("tools/sim/trace_sim.luau")
local split = assert(src:find("local function passHeat", 1, true), "passRun not found")
local deck, run, hands = luau.load(src:sub(1, split - 1) .. "\nreturn passBlocks(),passRun,PASS_HANDS", {
	debugName = "trace_sim pass definitions",
	environment = {
		require = function(path)
			if path == "./lune_env" then
				return proxy
			end
			if path == "@lune/process" then
				return { args = { "--only", "pass" } }
			end
			return require(path)
		end,
	},
})()
for _, h in hands do
	local limit
	for _, pace in { 1, 1.35 } do
		counts =
			{ n = 0, returns = 0, near30 = 0, large = 0, hotLarge = 0, short = { 0, 0, 0, 0 }, lows = {}, away = {} }
		local r = run(deck, h, pace)
		local c = counts
		assert(c.n == r.passed and c.returns == r.passed - r.opened - r.endOnly, "gate counts inconsistent")
		print(
			h.name,
			pace,
			"lines",
			c.n,
			"opened",
			r.opened,
			"last",
			r.endOnly,
			"sliver",
			r.slivers,
			"returns",
			c.returns
		)
		print("25-35% outside", c.near30, "30%+ outside", c.large, "30%+ outside and all 90%+", c.hotLarge)
		print("missing direct contact, min / mean / best / center", table.concat(c.short, " "))
		if c.witness then
			print(c.witness)
		end
		if pace == 1 and h.name == "mouse" then
			table.sort(c.away)
			limit = c.away[c.n - math.ceil(0.98 * c.n) + 1]
			print("98% cutoff", limit)
		elseif limit then
			local tooFast = 0
			for _, v in c.lows do
				if v >= limit then
					tooFast += 1
				end
			end
			print("fast lines above cutoff", tooFast)
		end
	end
end
