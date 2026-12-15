--!nocheck
-- Additional TRC-05-AC5 coverage. trace_sim --only shapes forces one kind
-- at a time. Here we draw the cluster regime with no forced kind, keeping
-- only blocks which actually have two different outlines in one layer.
local env = require("../../../tools/sim/lune_env")
local V = require("@lune/roblox").Vector2
local shared = env.services.ReplicatedStorage.Shared
local Ice = env.require(shared.Logic.IceLogic)
local T = env.require(shared.Logic.TraceLogic)
local Shapes = env.require(shared.Logic.SeamShapes)
local Trace = env.require(shared.Config.Trace)
local Hand = env.require(env.services.ServerStorage.Tests.TraceHand)
local Assist = env.require(shared.Logic.ThawAssist)
local Economy = env.require(shared.Logic.EconomyLogic)
local Heat = env.require(shared.Logic.OverheatLogic)
local zones = env.require(shared.Config.Biomes).list
local classes = env.require(shared.Config.IceClasses).list

local function mixed(layout)
	for _, layer in layout do
		if Ice.regimeOf(layer) ~= "cluster" then
			continue
		end
		for i = 2, #layer do
			if Ice.styleOf(layer[1]) ~= Ice.styleOf(layer[i]) then
				return true
			end
		end
	end
	return false
end

local function measure(t, rarity)
	local state = T.state(t.layers, t.scale, t.need, T.serverContact(t.thick, t.zone), false, t.initial)
	T.setTool(state, Heat.tool({ ratio = t.ratio }), 1)
	local seconds = Hand.trace(state, { seconds = 900 })
	assert(T.complete(state), "mixed block did not complete")
	local moves = Trace.LAYER_BURST * (#t.layout - 1)
	for _, layer in t.layout do
		moves += Trace.TRANSITION * math.max(0, #layer - 1)
	end
	return (seconds + moves) / Economy.rarityTime(rarity)
end

local function run()
	local failed = 0
	for _, cls in classes do
		local rng = env.Random.new(69 * 23 + cls.order)
		local times = {}
		local skipped, attempts = 0, 0
		for _, zone in zones do
			local got = 0
			for i = 1, 200 do
				local ok, roll = pcall(Ice.rollClass, zone.id, cls.id, rng)
				if not ok then
					assert(i == 1, `roll failed mid-sample in {zone.id}/{cls.id}`)
					print("unsupported class", zone.id, cls.id, tostring(roll))
					skipped += 1
					break
				end
				attempts += 1
				local size = Ice.blockFor(zone.id, roll)
				local need = Ice.requiredHeat(zone.id, cls.id)
				local t = Ice.thaw({
					rarity = roll.rarity,
					seed = rng:NextInteger(1, 2 ^ 30),
					cls = cls.id,
					biome = zone.id,
					need = need,
					heat = Ice.fullHeat(cls.id, need),
					speed = 1,
					width = 1,
					factor = 1,
					assist = Assist.player(nil),
					face = V.new(size.X, size.Y),
				})
				if mixed(t.layout) then
					table.insert(times, measure(t, roll.rarity))
					got += 1
					if got == 3 then
						break
					end
				end
			end
			assert(got == 0 or got == 3, `incomplete cell {zone.id}/{cls.id}`)
		end
		assert(#times > 0 and #times == 3 * (#zones - skipped), "missing a playable zone")
		table.sort(times)
		local median = times[math.ceil(#times / 2)]
		local target = Economy.baseSeconds(cls.id, nil)
		local pass = math.abs(median - target) <= 0.15 * target
		failed += if pass then 0 else 1
		print(
			string.format(
				"%s mixed %s | %d blocks in %d zones from %d layouts | active %.3f s vs %.1f s (%+.2f%%)",
				if pass then "PASS" else "FAIL",
				cls.id,
				#times,
				#zones - skipped,
				attempts,
				median,
				target,
				100 * (median / target - 1)
			)
		)
	end
	assert(failed == 0, "mixed timing outside 15%")
end
local oldRegime, oldKind = Shapes.force.regime, Shapes.force.kind
Shapes.force.regime, Shapes.force.kind = "cluster", nil
local ok, err = pcall(run)
Shapes.force.regime, Shapes.force.kind = oldRegime, oldKind
if not ok then
	error(err, 0)
end
