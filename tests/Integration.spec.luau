--!strict
-- Cross-feature hooks of the 2026-12-05 build round merge (integration agent; design/DECISIONS.md
-- "build round integration"). Pure parts run offline:
-- `lune run tools/sim/run_specs.luau Integration.spec`.
--
-- 1. ZON-09 x ZON-07 (R34 with R31): on a Sanctuary Titan rite block a co-thaw helper is one more
--    working beam. Systems/Ice.relightRite sets IceLogic.riteLit(twin, helpers) on every participant's
--    melt when a helper joins or leaves; here the same calls run on a real layout through the co-thaw
--    share (lock, replay, spread) as Systems/Ice does.
-- 2. RAR-01 x COR-01 (R35 Core Ice): a contributor's Titan-table roll with the lobby's resting tiers
--    (the call CoreIce.titanRoll makes with RareRest.lobbyRest().resting()) never gives a resting tier.
-- 3. Wiring (offline source read): the server init sets the lobby hook, Ice relights on join and
--    leave, and Trade's focus check counts a co-thaw helper as thawing (Ice.inFocus).
-- (Item 4, the Thaw Charge's one charge rule, went with the product in spec rev 128; NoPetSales.spec
-- reads the purchase sources instead.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Trace = require(Shared.Config.Trace) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
local RareLogic = require(Shared.Logic.RareLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local SIZE = Vector3.new(6, 4, 4)
local ANY_TIME = { night = true, weather = "aurora" } -- every species' condition holds (strictest roll)

-- The thaw of a block from its attributes at the first heater that meets its need (as SeamMechanics).
local function thawOf(biome: string, cls: string, rarity: string, seed: number): any
	local need = IceLogic.requiredHeat(biome, cls)
	local tier = IceLogic.heaterFor(need) or 1
	local attrs = { Rarity = rarity, Seed = seed, Class = cls, Heat = need, ThawFactor = 1, Biome = biome }
	return IceLogic.thawFromAttributes(attrs, IceLogic.heaterHeat(tier), 1, 1, ThawAssist.player({}), SIZE, 1)
end

local function stateOf(th: any, initial: number): any
	return TraceLogic.state(th.layers, th.scale, th.need, TraceLogic.serverContact(th.thick, th.zone), false, initial)
end

-- A client copy of a server state at its current melt (the snapshot carries `lit`), as CoThaw.spec.
local function mirror(s: any): any
	local layers = {}
	for i, lines in s.layers do
		layers[i] = {}
		for k, l in lines do
			local pts, cum, total = {}, { 0 }, 0
			for j = 1, #l.xs do
				pts[j] = Vector2.new(l.xs[j] / s.sx, l.ys[j] / s.sy)
				if j > 1 then
					total += (pts[j] - pts[j - 1]).Magnitude
					cum[j] = total
				end
			end
			layers[i][k] = { points = pts, length = total, cum = cum }
		end
	end
	local c = TraceLogic.state(layers, Vector2.new(s.sx, s.sy), s.need, s.contact, false, 0)
	TraceLogic.restore(c, TraceLogic.snapshot(s))
	c.contact = s.contact
	return c
end

local function melted(l: any): number
	local sum = 0
	for _, m in l.melt do
		sum += math.min(m, 1)
	end
	return sum
end

return function(t: any)
	t.test("ZON-09 x ZON-07: a co-thaw helper lights one more rite line on every participant", function()
		local th: any = nil
		for _, rarity in { "epic", "rare", "legendary" } do
			for s = 1, 300 do
				local c = thawOf("sanctum", "titan", rarity, s * 7919)
				if c and c.rite and #c.layers[1] >= 3 then
					th = c
					break
				end
			end
			if th then
				break
			end
		end
		t.expect(th ~= nil).toBe(true)
		t.expect(CoThawLogic.eligible("sanctum", "titan", true)).toBe(true)
		-- the reserver alone: one lit line (Systems/Ice onBegin)
		local a = stateOf(th, th.initial)
		TraceLogic.setLit(a, IceLogic.riteLit(false, 0))
		t.expect(TraceLogic.dim(a, 2)).toBe(true)
		-- a helper joins (beginShared -> relightRite): every participant lights riteLit(false, 1) = 2
		local b = stateOf(th, 0)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		local n = IceLogic.riteLit(false, 1)
		t.expect(n).toBe(2)
		TraceLogic.setLit(a, n)
		TraceLogic.setLit(b, n)
		for name, s in { A = a, B = b } do
			t.expect(`{name}:{TraceLogic.dim(s, 1)}:{TraceLogic.dim(s, 2)}:{TraceLogic.dim(s, 3)}`)
				.toBe(`{name}:false:false:true`)
		end
		-- the helper's client takes the count from its sync
		local copy = mirror(b)
		t.expect(copy.lit).toBe(2)
		-- B traces line 2 (lit for both): not an unlit-only report, it melts, and A's melt takes it
		local flat = TraceHand.pass(copy, 2, { pace = 0.8 })
		t.expect(TraceLogic.unlitOnly(b, flat)).toBe(false)
		CoThawLogic.lock(share, "B", b, 10)
		TraceLogic.replay(b, flat, 1e6)
		CoThawLogic.spread(share, "B", b, 10)
		t.expect(melted(b.layers[1][2]) > 0).toBe(true)
		t.expect(melted(a.layers[1][2]) > 0).toBe(true)
		t.expect(melted(a.layers[1][3])).toBe(0)
		-- B leaves (dropHelper -> relightRite): A lights one line again; with line 1 open, line 3 is dim
		-- and a report held only on line 3 is the unlit-only report Ice refuses with `rite`
		CoThawLogic.detach(share, "B")
		TraceLogic.setLit(a, IceLogic.riteLit(false, 0))
		t.expect(a.layers[1][1].open > 0).toBe(true)
		t.expect(TraceLogic.dim(a, 3)).toBe(true)
		local l3 = a.layers[1][3]
		local u, v = TraceHand.at(a, 1, 3, l3.length / 2)
		t.expect(TraceLogic.unlitOnly(a, { u, v, Trace.START, u, v, 0.05 })).toBe(true)
	end)

	t.test("RAR-01 x COR-01: a Core Ice reward roll never gives a tier the lobby rests", function()
		local rng = Random.new(20261205)
		-- the lobby clock after a rare reward at t = 0 (RareRest.lobbyRest().spawned): every rare tier rests
		local clock = RareLogic.newClock(0, rng)
		RareLogic.spawned(clock, "legendary", 0, rng)
		local resting = RareLogic.resting(clock, 1)
		t.expect(resting.legendary == true and resting.mythic == true).toBe(true)
		local rare, open = 0, 0
		for _, b in Biomes.list do
			for _ = 1, 1500 do
				-- the call CoreIce.rewardRoll makes (spec rev 156: the table roll with the rests, then the
				-- conditions inside the table's open tiers)
				local r = CoreIceLogic.roll(b.id, rng, resting)
				r = SpeciesConditions.apply(
					r,
					b.id,
					CoreIceLogic.ROLL_CLASS,
					rng,
					ANY_TIME,
					CoreIceLogic.closed(resting)
				)
				rare += if RareLogic.isRare(r.rarity) then 1 else 0
				-- the same roll with nothing resting (so the check above is not empty: the table's 0.5 %)
				local free = SpeciesConditions.apply(
					CoreIceLogic.roll(b.id, rng, {}),
					b.id,
					CoreIceLogic.ROLL_CLASS,
					rng,
					ANY_TIME,
					CoreIceLogic.closed({})
				)
				open += if RareLogic.isRare(free.rarity) then 1 else 0
			end
		end
		t.expect(rare).toBe(0)
		t.expect(open > 0).toBe(true)
		-- once the shared rest is over only the tier's own rest holds: Legendary opens, Mythic still rests
		local later = RareLogic.newClock(0, rng)
		RareLogic.spawned(later, "mythic", 0, rng)
		local after = RareLogic.resting(later, RareLogic.SHARED[2] * 60 + 1)
		t.expect(`{after.legendary == true}:{after.mythic == true}`).toBe("false:true")
	end)

	t.test("wiring: lobby rest hook, rite relight on join and leave, a helper counts for the trade lock", function()
		local fs: any = nil
		pcall(function()
			fs = (require :: any)("@lune/fs")
		end)
		if not fs then
			t.skip("reads the server sources (offline runner)")
		end
		local function code(path: string): string
			return (string.gsub(fs.readFile(path), "%-%-[^\n]*", ""))
		end
		local init = code("src/server/init.server.luau")
		t.expect(string.find(init, "CoreIce%.setLobbyRest%(RareRest%.lobbyRest%(%)%)") ~= nil).toBe(true)
		local ice = code("src/server/Systems/Ice.luau")
		-- dropHelper and beginShared both relight (the call follows publishHelpers in each)
		local _, relights = string.gsub(ice, "publishHelpers%(block%)%s+relightRite%(block[%w, ]*%)", "")
		t.expect(relights).toBe(2)
		t.expect(string.find(ice, "IceLogic%.riteLit%(twin, helperCount%(block%)%)") ~= nil).toBe(true)
		t.expect(string.find(ice, "block%.helpers%[player%] ~= nil") ~= nil).toBe(true)
		local trade = code("src/server/Systems/Trade.luau")
		t.expect(string.find(trade, "return Ice%.inFocus%(player%)") ~= nil).toBe(true)
	end)
end
