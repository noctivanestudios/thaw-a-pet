--!nocheck
-- A separate diagnostic, never part of pass/fail scoring. One real noisy
-- stroke and a second deliberate stroke. No edits to samples, heat or rules.
local env = require("../../../tools/sim/lune_env")
local V = require("@lune/roblox").Vector2
local shared = env.services.ReplicatedStorage.Shared
local I = env.require(shared.Logic.IceLogic)
local T = env.require(shared.Logic.TraceLogic)
local Beam = env.require(shared.Logic.BeamLogic)
local cfg = env.require(shared.Config.Trace)
local hand = env.require(env.services.ServerStorage.Tests.TraceHand)
local assist = env.require(shared.Logic.ThawAssist)
local E = env.require(shared.Logic.EconomyLogic)
local overheat = env.require(shared.Logic.OverheatLogic)
local biomes = env.require(shared.Config.Biomes).list
local classes = env.require(shared.Config.IceClasses).list
local rarities = env.require(shared.Config.Rarities).list
local cases = {
	{ name = "mouse", ppu = 150, jitter = 3, short = 12 },
	{ name = "touch", ppu = 35, jitter = 6, short = 3 },
}
for _, h in cases do
	h.eligible, h.open, h.guided, h.done, h.moved, h.slivers, h.extra = 0, 0, 0, 0, 0, 0, {}
end
local blocks = 0
local function test(t, h)
	local contact = math.min(T.contact(t.thick, h.ppu, t.zone), T.serverContact(t.thick, t.zone))
	local s = T.state(t.layers, t.scale, t.need, contact, false, t.initial)
	T.setTool(s, overheat.tool({ ratio = t.ratio }), 1)
	local l = s.layers[1][1]
	local speed = 2 * cfg.SPOT / t.need
	if l.length / speed < 0.6 or speed > 400 / h.ppu or T.instant(s) or t.initial ~= 0 then
		return
	end
	h.eligible += 1
	local flat = hand.pass(s, 1, {
		pace = 1,
		ppu = h.ppu,
		jitter = h.jitter,
		dtVar = 0.2,
		speedVar = 0.1,
		lag = 0.02,
		pixel = true,
		maxPx = 400,
		seed = (blocks * 1009 + 101) * 7919,
		lineVar = 0.1,
		short = h.short,
	})
	assert(flat[#flat] == cfg.LIFT, "the noisy pass did not lift")
	if l.open <= 0 then
		return
	end
	h.open += 1
	if math.min(table.unpack(l.melt)) >= 0.9 then
		h.slivers += 1
	end
	local line, arc = Beam.guideStart(s, true)
	assert(line == l, "missing or incorrect line after lift")
	local x, y = hand.pointOn(l, arc)
	local hx, hy = flat[#flat - 5] * s.sx, flat[#flat - 4] * s.sy
	if math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2) > cfg.SPOT then
		h.moved += 1
	end
	-- Deliberate input after the retry hint. Times below count only
	-- active drawing, excluding its 1.25 second wait and reaction time.
	local cursor = hand.new(3)
	local u, v, dt = hand.next(s, cursor, 1 / 60)
	assert(
		dt == cfg.START and math.abs(x / s.sx - u) < 1e-6 and math.abs(y / s.sy - v) < 1e-6,
		"retry did not start on the hinted position"
	)
	h.guided += 1
	T.sample(s, u, v, dt)
	local frames = 0
	while l.open > 0 and frames < 600 do
		local px, py, elapsed = hand.next(s, cursor, 1 / 60)
		assert(elapsed > 0, "return changed lines before completion")
		T.sample(s, px, py, elapsed)
		frames += 1
	end
	if l.open <= 0 then
		h.done += 1
		table.insert(h.extra, frames / 60)
	end
end
-- Same block order as trace_sim.passBlocks. Only the first seam on
-- layer one, so there is no artificial clearing of earlier lines.
for _, r in rarities do
	for _, c in classes do
		if (c.weights[r.tier] or 0) <= 0 then
			continue
		end
		local rng = env.Random.new(69 * 97 + r.tier * 17 + c.order)
		for i = 1, 5 do
			for zi = 1, #biomes do
				local b = biomes[(i + zi - 2) % #biomes + 1]
				local species = I.allowed(b.id, r.id, c.id)
				if #species == 0 then
					continue
				end
				local roll = {
					sp = species[rng:NextInteger(1, #species)].id,
					rarity = r.id,
					sz = I.rollSize(c.id, rng),
					cls = c.id,
				}
				local size = I.blockFor(b.id, roll)
				local seed = rng:NextInteger(1, 2 ^ 30)
				local need = I.requiredHeat(b.id, c.id)
				for _, p in { 1, 3 } do
					blocks += 1
					local t = I.thaw({
						rarity = r.id,
						seed = seed,
						cls = c.id,
						biome = b.id,
						need = need,
						heat = I.fullHeat(c.id, need) * p,
						speed = E.speedFactor(nil),
						width = E.lineWidth(0, nil),
						factor = 1,
						assist = assist.player(nil),
						face = V.new(size.X, size.Y),
					})
					for _, h in cases do
						test(t, h)
					end
				end
				break
			end
		end
	end
end
assert(blocks == 240, "noisy pass block deck changed")
for _, h in cases do
	table.sort(h.extra)
	local function q(p)
		return h.extra[1 + math.floor((#h.extra - 1) * p)]
	end
	print(
		string.format(
			"%s | eligible %d | unfinished %d | sliver-only %d | selector agrees %d | target > SPOT from release %d | second stroke finished %d | extra seconds median %.3f p90 %.3f max %.3f",
			h.name,
			h.eligible,
			h.open,
			h.slivers,
			h.guided,
			h.moved,
			h.done,
			q(0.5),
			q(0.9),
			q(1)
		)
	)
end
