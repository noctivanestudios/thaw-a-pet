--!strict
-- COR-03 Core Ice rebalance (GAME_SPEC R12 rev 156, R14, R35, §4 CoreIce, §5; Logic/CoreIceLogic,
-- Logic/EventIceLogic, CoThawLogic's share, Data/Migrate). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau Cor03.spec`.
--
-- COR-03-AC1 clock: a rise every 900 s, the first 300 s after the start, the announcement 20 s before.
-- COR-03-AC2 reference pace: every tracer melts at the canon's seconds per spot (EventIceLogic.tracerPace),
--   so a starter and a zone 8 kit spend the same beam time (75 x n^-0.15 s each) where the zone 8 kit
--   used to melt it in seconds; never an instant layer, never brittle or shattering, in any mode. Rev 156
--   owner answer 2 (2026-12-09): Twin Beam still spills onto the next free line at that pace.
-- COR-03-AC3 reward table: Uncommon 52 %, Rare 37 %, Epic 10.5 %, Legendary 0.5 %, nothing else, in every
--   zone (species of the zone); the lobby rests and the one-Legendary rule keep their effect; the species
--   conditions' replacement never leaves the table.
-- COR-03-AC4 cooldown: one reward per account per 15 min of event clock; a stayer is always ready, no
--   order of rises across servers pays more than one per COOLDOWN - GRACE; the profile stamp migrates
--   (version 5) and sanitizes.
-- Studio batch B1 F1: presence alone never earns (no work, no share, no contributor; a closed line needs
--   own melt). F4: a full share pays the whole amount (no float Coin short).
-- The engine side (a zone 8 cursor at the canon's pace, the refused reward and its toast): CoreIceEngine.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local Economy = require(Shared.Config.Economy) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Pets = require(Shared.Config.Pets) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local PowerLogic = require(Shared.Logic.PowerLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any
local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
local EventIceLogic = require(Shared.Logic.EventIceLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local DataFolder = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Data")
local Template = require(DataFolder:WaitForChild("Template")) :: any
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any

local NS = { 1, 2, 4, 8, 12, 16 }
local SEED = 156

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9) * math.max(1, math.abs(b))
end

local function deep(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deep(x)
	end
	return out
end

-- The layout of a Core Ice block set for n players (the cube's face, the lobby's lines).
local function layoutFor(n: number): any
	local plan = CoreIceLogic.plan(n)
	return IceLogic.layout(CoreIceLogic.RARITY, SEED, CoreIceLogic.CLASS, CoreIceLogic.LOBBY, plan.counts)
end

-- A Core Ice thaw for a player of `heat` (Ice.thawFor's inputs: the need waived to their reach), or the
-- canon (Ice.openShared: the nominal Heat, speed 1, width 1, no assistance) when `heat` is nil.
local NOMINAL = IceLogic.requiredHeat(Biomes.starter.id, CoreIceLogic.CLASS)
local function thawOf(lay: any, factor: number, heat: number?, speed: number?, width: number?): any
	local h = heat or NOMINAL
	return IceLogic.thaw({
		rarity = CoreIceLogic.RARITY,
		seed = SEED,
		cls = CoreIceLogic.CLASS,
		biome = CoreIceLogic.LOBBY,
		need = if heat then IceLogic.reachHeat(CoreIceLogic.CLASS, NOMINAL, h) else NOMINAL,
		heat = h,
		speed = speed or 1,
		width = width or 1,
		factor = factor,
		assist = ThawAssist.player(nil),
		face = Vector2.new(CoreIceLogic.SIZE, CoreIceLogic.SIZE),
		layout = lay,
	})
end

-- Seconds one tracer needs to melt the whole block alone at `need` seconds per spot.
local function blockSeconds(thaw: any, need: number): number
	local full = TraceLogic.screenLength(IceLogic.flat(thaw.layout), thaw.scale)
	return need * full / (2 * Trace.SPOT)
end

-- The players the spec compares: a starter (heater 1, nothing bought), a zone 4 player and a zone 8 kit
-- (top heater with its +100 % bonus, Double Heat x Heat Rush, line width at its floor).
local KITS = {
	{ id = "starter", heat = IceLogic.heaterHeat(1), speed = 1, width = 1 },
	{ id = "zone4", heat = IceLogic.heaterHeat(6), speed = 1, width = 0.6 },
	{ id = "zone8", heat = IceLogic.heaterHeat(12) * 2, speed = 4, width = Trace.WIDTH_FLOOR },
	{ id = "zone8cap", heat = IceLogic.heaterHeat(12) * 2, speed = Economy.SPEED_CAP, width = Trace.WIDTH_FLOOR },
}

-- A client-side copy of a server state at its current melt (tests/CoreIce.spec): the hand traces it.
local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

local function mirror(s: any): any
	local layers = {}
	for i, lines in s.layers do
		layers[i] = {}
		for k, l in lines do
			local pts = {}
			for j = 1, #l.xs do
				pts[j] = Vector2.new(l.xs[j] / s.sx, l.ys[j] / s.sy)
			end
			layers[i][k] = seamOf(pts)
		end
	end
	local c = TraceLogic.state(layers, Vector2.new(s.sx, s.sy), s.need, s.contact, false, 0)
	TraceLogic.restore(c, TraceLogic.snapshot(s))
	c.contact = s.contact
	return c
end

-- One pass of the hand over line k of the current layer, replayed and spread as Systems/Ice does.
local function traceLine(share: any, who: any, s: any, k: number, now: number): number
	local flat = TraceHand.pass(mirror(s), k, { pace = 0.7 })
	CoThawLogic.lock(share, who, s, now)
	TraceLogic.replay(s, flat, 1e6)
	return CoThawLogic.spread(share, who, s, now)
end

-- Beam seconds an honest hand (tests/TraceHand) needs to burst the state's current layer.
local function layerSeconds(s: any): number
	local hand = TraceHand.new()
	local layer = s.layer
	local used = 0
	while s.layer == layer and not TraceLogic.complete(s) and used < 900 do
		local u, v, d = TraceHand.next(s, hand, 1 / 30)
		TraceLogic.sample(s, u, v, d)
		if d ~= Trace.START then
			used += d
		end
	end
	return used
end

-- The first open line of the state's current layer (0: none).
local function openLine(s: any): number
	for k, l in s.layers[s.layer] or {} do
		if l.open > 0 then
			return k
		end
	end
	return 0
end

return function(t: any)
	-- COR-03-AC1 -----------------------------------------------------------------------------------------

	t.test("COR-03-AC1 clock: first rise 300 s after the start, then every 900 s, announced 20 s before", function()
		t.expect(CoreIceLogic.FIRST).toBe(300)
		t.expect(CoreIceLogic.EVERY).toBe(900)
		t.expect(CoreIceLogic.nextAt(nil)).toBe(300)
		t.expect(CoreIceLogic.nextAt(300)).toBe(1200)
		t.expect(CoreIceLogic.soonAt(nil)).toBe(280)
		t.expect(CoreIceLogic.soonAt(1200)).toBe(2080)
		-- the cooldown matches the clock: a stayer's rises are exactly one cooldown apart
		t.expect(CoreIceLogic.COOLDOWN).toBe(CoreIceLogic.EVERY)
		t.expect(CoreIceLogic.FADE < CoreIceLogic.EVERY).toBe(true)
	end)

	-- COR-03-AC2 -----------------------------------------------------------------------------------------

	t.test("COR-03-AC2 reference pace: every kit melts at the canon's seconds per spot; event ice only", function()
		t.expect(EventIceLogic.referencePace("core")).toBe(true)
		-- rev 156 owner answer 3 (2026-12-09): the Great Ice too (tests/GreatIce.spec, SCAR-06-AC9)
		t.expect(EventIceLogic.referencePace("great")).toBe(true)
		t.expect(EventIceLogic.referencePace("biome")).toBe(false)
		t.expect(EventIceLogic.referencePace("comet")).toBe(false)
		t.expect(EventIceLogic.referencePace("refrozen")).toBe(false)
		t.expect(EventIceLogic.referencePace(nil)).toBe(false)
		local lay = layoutFor(1)
		local canon1 = thawOf(lay, 1)
		local factor = CoreIceLogic.factor(EventIceLogic.dwell(canon1), 1)
		local canon = thawOf(lay, factor)
		for _, k in KITS do
			local own = thawOf(lay, factor, k.heat, k.speed, k.width)
			local pace = EventIceLogic.tracerPace("core", own, canon)
			t.expect(`{k.id} need:{pace.need == canon.need}`).toBe(`{k.id} need:true`)
			t.expect(pace.melt).toBe(canon.melt)
			t.expect(pace.width).toBe(canon.width)
			-- elsewhere the player's own numbers stand
			local mine = EventIceLogic.tracerPace("biome", own, canon)
			t.expect(mine.need).toBe(own.need)
			t.expect(mine.melt).toBe(own.melt)
			t.expect(mine.width).toBe(own.width)
			-- the speed a state is set to: the reference's on Core Ice, the player's elsewhere
			t.expect(EventIceLogic.tracerSpeed("core", k.speed)).toBe(1)
			t.expect(EventIceLogic.tracerSpeed("biome", k.speed)).toBe(k.speed)
		end
	end)

	t.test("COR-03-AC2 a starter and a zone 8 kit spend the same beam time (75 x n^-0.15 s each)", function()
		local report = {}
		for _, n in NS do
			local lay = layoutFor(n)
			local canon1 = thawOf(lay, 1)
			local factor = CoreIceLogic.factor(EventIceLogic.dwell(canon1), n)
			local canon = thawOf(lay, factor)
			local perPlayer = CoreIceLogic.STRENGTH.w1 * n ^ (CoreIceLogic.STRENGTH.exp - 1)
			for _, k in KITS do
				local own = thawOf(lay, factor, k.heat, k.speed, k.width)
				local rate = EventIceLogic.rate(own, canon)
				-- before rev 156 the player traced at its own seconds per spot: the block's n-player work in
				-- (work / rate) of its beam; now at the canon's: the whole block in work(n) seconds alone, so
				-- n tracers share it at work(n) / n each, whatever the kit
				local was = blockSeconds(canon, own.need) / n
				local now = blockSeconds(canon, EventIceLogic.tracerPace("core", own, canon).need) / n
				t.expect(`{k.id} n{n} now:{near(now, perPlayer, 1e-6)}`).toBe(`{k.id} n{n} now:true`)
				if n == 1 then
					table.insert(report, string.format("%s rate %.1f: was %.1f s, now %.1f s", k.id, rate, was, now))
				end
				if k.id == "starter" then
					t.expect(near(rate, 1, 1e-9)).toBe(true) -- the starter is the reference
				end
			end
		end
		-- the numbers the spec revision quotes (n = 1)
		print("[Cor03] solo beam time: " .. table.concat(report, "; "))
		local lay = layoutFor(1)
		local canon1 = thawOf(lay, 1)
		local factor = CoreIceLogic.factor(EventIceLogic.dwell(canon1), 1)
		local canon = thawOf(lay, factor)
		local z8 = thawOf(lay, factor, KITS[3].heat, KITS[3].speed, KITS[3].width)
		-- the problem the owner saw: a zone 8 kit melted a solo block in a few seconds
		t.expect(blockSeconds(canon, z8.need) < 5).toBe(true)
		t.expect(EventIceLogic.rate(z8, canon) > 15).toBe(true)
	end)

	t.test("COR-03-AC2 the rate is the thaw's own: its parts, R14's cap and floor, the P ease", function()
		local lay = layoutFor(4)
		-- at factor 1 the 0.6 s floor does not bind for a mid kit: the rate is the ratio of the needs
		local canon = thawOf(lay, 1)
		local mid = thawOf(lay, 1, IceLogic.heaterHeat(6), 2, 0.5)
		t.expect(near(EventIceLogic.rate(mid, canon), canon.need / mid.need, 1e-9)).toBe(true)
		-- speed and width enter as they are (the caller's speed is already inside the x40 cap)
		local plain = thawOf(lay, 1, NOMINAL, 1, 1)
		t.expect(near(EventIceLogic.rate(plain, canon), 1, 1e-9)).toBe(true)
		t.expect(near(EventIceLogic.rate(thawOf(lay, 1, NOMINAL, 3, 1), canon), 3, 1e-9)).toBe(true)
		t.expect(near(EventIceLogic.rate(thawOf(lay, 1, NOMINAL, 1, 0.5), canon), 2, 1e-9)).toBe(true)
		-- the ease from P 4 to P 1000: at most 1 / (0.15 x 0.5) = x13.3
		local eased = thawOf(lay, 1, NOMINAL * Trace.EASE_FULL, 1, 1)
		local cut = (1 - Trace.EASE_DWELL) * (1 - Trace.EASE_LENGTH)
		t.expect(near(EventIceLogic.rate(eased, canon), 1 / cut, 1e-9)).toBe(true)
		-- the strongest kit possible: cap x floor x full ease, the 0.6 s floor binding on its own need
		local top = thawOf(lay, 1, NOMINAL * 1e6, Economy.SPEED_CAP, Trace.WIDTH_FLOOR)
		local most = Economy.SPEED_CAP / Trace.WIDTH_FLOOR / cut
		t.expect(near(EventIceLogic.rate(top, canon), most, 1e-9)).toBe(true)
		t.expect(canon.need / top.need < most).toBe(true) -- why the rate reads the parts, not the floored need
		-- bad thaws read as the reference
		t.expect(EventIceLogic.rate({ need = 1, melt = 0, width = 1, ratio = 1 }, canon)).toBe(1)
	end)

	t.test("COR-03-AC2 never an instant layer, a meter, brittle or shatter, in any mode or kit", function()
		for _, n in NS do
			local lay = layoutFor(n)
			local canon1 = thawOf(lay, 1)
			local canon = thawOf(lay, CoreIceLogic.factor(EventIceLogic.dwell(canon1), n))
			for _, k in KITS do
				local own = thawOf(lay, canon.melt, k.heat, k.speed, k.width)
				local pace = EventIceLogic.tracerPace("core", own, canon)
				-- Systems/Ice's tool for a Core Ice tracer at the kit's power ratio
				local tool = OverheatLogic.tool({ kind = "core", ratio = own.ratio, shared = true })
				t.expect(tool.band).toBe("fair")
				t.expect(tool.cap).toBe(0)
				for _, mode in { "low", "normal", "overdrive" } do
					local s = TraceLogic.state(canon.layers, canon.scale, pace.need, 1, false, 0)
					TraceLogic.setTool(s, tool, EventIceLogic.tracerSpeed("core", k.speed))
					TraceLogic.setMode(s, mode)
					t.expect(s.meter).toBe(nil)
					for layer = 1, #s.layers do
						local dwell = TraceLogic.layerDwell(s, layer)
						t.expect(`{k.id} n{n} {mode} L{layer}:{dwell >= Trace.INSTANT_SECONDS}`)
							.toBe(`{k.id} n{n} {mode} L{layer}:true`)
					end
					t.expect(TraceLogic.instant(s)).toBe(false)
					-- every kit alike at the canon's need; spec rev 157: no-fail ice melts in Normal whatever
					-- the chosen mode (OverheatLogic.modeFor)
					t.expect(s.mode).toBe("normal")
					t.expect(near(s.need, PowerLogic.scaleNeed(canon.need, 1, "normal"), 1e-12)).toBe(true)
				end
			end
		end
	end)

	t.test("COR-03-AC2 Twin Beam still applies at the reference pace (rev 156 owner answer 2)", function()
		local lay = layoutFor(1)
		local canon1 = thawOf(lay, 1)
		local canon = thawOf(lay, CoreIceLogic.factor(EventIceLogic.dwell(canon1), 1))
		local k = KITS[3] -- a zone 8 kit
		local own = thawOf(lay, canon.melt, k.heat, k.speed, k.width)
		local pace = EventIceLogic.tracerPace("core", own, canon)
		local function stateOf(twin: boolean): any
			local s = TraceLogic.state(
				canon.layers,
				canon.scale,
				pace.need,
				TraceLogic.serverContact(canon.thick, canon.zone),
				twin,
				0
			)
			TraceLogic.setTool(
				s,
				OverheatLogic.tool({ kind = "core", ratio = own.ratio, shared = true }),
				EventIceLogic.tracerSpeed("core", k.speed)
			)
			TraceLogic.setMode(s, "normal")
			return s
		end
		local plain, twin = stateOf(false), stateOf(true)
		t.expect(twin.need).toBe(plain.need) -- Twin Beam is not a pace
		local a, b = layerSeconds(plain), layerSeconds(twin)
		print(string.format("[Cor03] Core Ice layer 1 alone: %.1f s, with Twin Beam %.1f s", a, b))
		t.expect(plain.layer).toBe(2)
		t.expect(twin.layer).toBe(2)
		-- the spill melts the next free line alongside: about half the beam time (7 lines: 4 passes, not 7)
		t.expect(b <= a * 0.66).toBe(true)
		t.expect(b >= a * 0.4).toBe(true)
	end)

	-- COR-03-AC3 -----------------------------------------------------------------------------------------

	t.test("COR-03-AC3 table: U 52 / R 37 / E 10.5 / L 0.5 %, nothing else, in every zone", function()
		local sum = 0
		for id, w in CoreIceLogic.TABLE do
			sum += w
			local tier = Rarities.byId[id].tier
			t.expect(tier >= 2 and tier <= 5).toBe(true) -- Uncommon .. Legendary
		end
		t.expect(near(sum, 100)).toBe(true)
		t.expect(CoreIceLogic.TABLE.legendary).toBe(0.5)
		local closed = CoreIceLogic.closed(nil)
		t.expect(closed.common and closed.mythic and closed.celestial and closed.transcendent and closed.divine)
			.toBe(true)
		t.expect(closed.uncommon or closed.rare or closed.epic or closed.legendary).toBe(nil)
		local want: { [string]: number } = { uncommon = 0.52, rare = 0.37, epic = 0.105, legendary = 0.005 }
		local N = 40000
		for zi, b in Biomes.list do
			-- every release zone has all four tiers: the odds are the table's
			local odds = CoreIceLogic.odds(b.id)
			for id, p in want do
				t.expect(`{b.id} {id}:{near(odds[id] or 0, p, 1e-12)}`).toBe(`{b.id} {id}:true`)
			end
			local rng = Random.new(1000 + zi)
			local count: { [string]: number } = {}
			for _ = 1, N do
				local r = CoreIceLogic.roll(b.id, rng, nil)
				count[r.rarity] = (count[r.rarity] or 0) + 1
				t.expect(Pets.byId[r.sp].biome).toBe(b.id) -- the best zone's species
				t.expect(Pets.byId[r.sp].rarity).toBe(r.rarity)
				t.expect(r.cls).toBe(CoreIceLogic.ROLL_CLASS)
			end
			for id in count do
				t.expect(`{b.id} {id} in table:{want[id] ~= nil}`).toBe(`{b.id} {id} in table:true`)
			end
			for id, p in want do
				local got = (count[id] or 0) / N
				-- 4.5 standard errors
				local se = math.sqrt(p * (1 - p) / N)
				t.expect(`{b.id} {id}:{math.abs(got - p) <= 4.5 * se}`).toBe(`{b.id} {id}:true`)
			end
		end
	end)

	t.test("COR-03-AC3 R35: a resting Legendary falls to the open tiers; one Legendary per event", function()
		local rng = Random.new(31)
		local resting = { legendary = true, mythic = true, celestial = true, transcendent = true, divine = true }
		local count: { [string]: number } = {}
		local N = 30000
		local rested = 0
		for _ = 1, N do
			local r, from = CoreIceLogic.roll("sanctum", rng, resting)
			count[r.rarity] = (count[r.rarity] or 0) + 1
			if from then
				rested += 1
				t.expect(from).toBe("legendary")
			end
		end
		t.expect(count.legendary).toBe(nil)
		t.expect(rested > 0).toBe(true)
		-- the open tiers keep their ratios (52 : 37 : 10.5)
		local open = 99.5
		local ratios: { [string]: number } = { uncommon = 52, rare = 37, epic = 10.5 }
		for id, w in ratios do
			local p = w / open
			local se = math.sqrt(p * (1 - p) / N)
			t.expect(`{id}:{math.abs((count[id] or 0) / N - p) <= 4.5 * se}`).toBe(`{id}:true`)
		end
		-- the event's one Legendary: a second Legendary draw is drawn again (CoreIceLogic.pick)
		local seq = { "legendary", "legendary", "legendary", "epic" }
		local i = 0
		local function roll(): string
			i += 1
			return seq[(i - 1) % #seq + 1]
		end
		local function id(r: string): string
			return r
		end
		local first, rare = CoreIceLogic.pick(roll, id, false)
		t.expect(`{first} {rare}`).toBe("legendary true")
		local second, rare2 = CoreIceLogic.pick(roll, id, true)
		t.expect(`{second} {rare2}`).toBe("epic false")
	end)

	t.test("COR-03-AC3 the species conditions' replacement never leaves the table", function()
		local contexts = {
			{ night = false, weather = "", area = "" },
			{ night = true, weather = "", area = "" },
			{ night = true, weather = "aurora", area = "" },
		}
		local resting = { legendary = true }
		for zi, b in Biomes.list do
			local rng = Random.new(77 + zi)
			for _, ctx in contexts do
				for _ = 1, 600 do
					for _, rest in { nil :: any, resting } do
						local closed = CoreIceLogic.closed(rest)
						local r = CoreIceLogic.roll(b.id, rng, rest)
						r = SpeciesConditions.apply(r, b.id, CoreIceLogic.ROLL_CLASS, rng, ctx, closed)
						t.expect(`{b.id} {r.rarity}:{closed[r.rarity] == nil}`).toBe(`{b.id} {r.rarity}:true`)
						t.expect(SpeciesConditions.holds(Pets.byId[r.sp], ctx)).toBe(true)
					end
				end
			end
		end
	end)

	-- COR-03-AC4 -----------------------------------------------------------------------------------------

	t.test("COR-03-AC4 cooldown: one reward per 900 s of event clock; ready, rest left", function()
		local t0 = 1_800_000_000
		t.expect(CoreIceLogic.ready(0, t0)).toBe(true) -- never rewarded
		t.expect(CoreIceLogic.ready(nil, t0)).toBe(true)
		t.expect(CoreIceLogic.ready(0 / 0, t0)).toBe(true)
		t.expect(CoreIceLogic.ready(t0, t0)).toBe(false) -- the same event again (a rejoin)
		t.expect(CoreIceLogic.ready(t0, t0 + 600)).toBe(false) -- another server's event 10 min later
		t.expect(CoreIceLogic.ready(t0, t0 + 894)).toBe(false)
		t.expect(CoreIceLogic.ready(t0, t0 + 895)).toBe(true) -- COOLDOWN - GRACE
		t.expect(CoreIceLogic.ready(t0, t0 + 900)).toBe(true)
		t.expect(CoreIceLogic.ready(t0, t0 - 60)).toBe(false) -- an older event (rejoined into it)
		t.expect(CoreIceLogic.restLeft(t0, t0 + 600)).toBe(295)
		t.expect(CoreIceLogic.restLeft(t0, t0 + 900)).toBe(0)
		t.expect(CoreIceLogic.restLeft(0, t0)).toBe(0)
		-- a stayer: rises EVERY apart, whole-second clock jitter either way, never refused
		local rng = Random.new(5)
		local last = 0
		local rise = t0
		for _ = 1, 500 do
			t.expect(CoreIceLogic.ready(last, rise)).toBe(true)
			last = rise
			rise += CoreIceLogic.EVERY + rng:NextInteger(-2, 2)
		end
	end)

	t.test("COR-03-AC4 no order of rises across servers pays more than one per COOLDOWN - GRACE", function()
		local step = CoreIceLogic.COOLDOWN - CoreIceLogic.GRACE
		local rng = Random.new(9)
		for _ = 1, 300 do
			-- a hopper who could reach any rise of many servers: rises seconds to minutes apart
			local rises: { number } = {}
			local at = 1_800_000_000
			for _ = 1, 200 do
				at += rng:NextInteger(0, 240)
				table.insert(rises, at)
			end
			local last, paid, first = 0, 0, nil
			for _, r in rises do
				if CoreIceLogic.ready(last, r) then
					paid += 1
					last = r
					first = first or r
				end
			end
			local span = rises[#rises] - (first :: number)
			t.expect(paid <= 1 + math.floor(span / step)).toBe(true)
		end
		-- a stayer over the same hour gets 4: 3600 / 900, the hopper's bound is 3600 / 895 = 4.02
		t.expect(math.floor(3600 / step)).toBe(4)
	end)

	t.test("COR-03-AC4 the profile stamp: version 5, migration from 4, sanitize, never a fresh profile", function()
		t.expect(Migrate.CURRENT).toBe(7)
		t.expect(Template.version).toBe(7)
		t.expect(Template.coreIce.rise).toBe(0)
		-- a version 4 save (the template before rev 156)
		local v4 = deep(Template)
		v4.version = 4
		v4.coreIce = nil
		v4.coins = 777
		Migrate.run(v4)
		t.expect(v4.version).toBe(7)
		t.expect(v4.coreIce.rise).toBe(0)
		t.expect(v4.coins).toBe(777) -- the rest of the save untouched
		-- a version 4 save that somehow holds a non-table
		local odd = deep(Template)
		odd.version = 4
		odd.coreIce = "x"
		Migrate.run(odd)
		t.expect(odd.coreIce.rise).toBe(0)
		-- idempotent: a second load changes nothing
		local again = deep(v4)
		Migrate.run(again)
		t.expect(again.version).toBe(7)
		-- a version 4 server refuses a version 5 save (the player is asked to rejoin, never reset)
		local current = Migrate.CURRENT
		Migrate.CURRENT = 4
		local ok = Migrate.supported({ version = 5 })
		Migrate.CURRENT = current
		t.expect(ok).toBe(false)
		-- sanitize: whole numbers in 0..now
		local now = 1_800_000_000
		local function fix(v: any): (any, { string })
			local d = { coreIce = { rise = v } }
			local r = CoreIceLogic.sanitize(d, now)
			return d.coreIce.rise, r
		end
		t.expect((fix(now - 5))).toBe(now - 5)
		t.expect(#select(2, fix(now - 5))).toBe(0)
		t.expect((fix(-3))).toBe(0)
		t.expect((fix(1.5))).toBe(0)
		t.expect((fix(0 / 0))).toBe(0)
		t.expect((fix(math.huge))).toBe(0)
		t.expect((fix("12"))).toBe(0)
		t.expect((fix(now + 86400))).toBe(now) -- a stamp from the future: one cooldown at most
		local d: any = { coreIce = 5 }
		t.expect(CoreIceLogic.sanitize(d, now)[1]).toBe("coreIce")
		t.expect(d.coreIce.rise).toBe(0)
		t.expect(#CoreIceLogic.sanitize({}, now)).toBe(0) -- missing: the template fill adds it
		local empty: any = { coreIce = {} }
		t.expect(#CoreIceLogic.sanitize(empty, now)).toBe(0) -- a table without a stamp: filled quietly
		t.expect(empty.coreIce.rise).toBe(0)
		-- Migrate.sanitize runs it
		local s = deep(Template)
		s.coreIce.rise = -1
		local repaired = Migrate.sanitize(s)
		t.expect(table.find(repaired, "coreIce.rise") ~= nil).toBe(true)
		t.expect(s.coreIce.rise).toBe(0)
	end)

	-- Studio batch B1 F1 and F4 --------------------------------------------------------------------------

	t.test("F1: presence alone never earns; a closed line needs own melt; reports count the melt", function()
		local canon = thawOf(layoutFor(2), 1)
		local contact = TraceLogic.contact(canon.thick, 80, canon.zone)
		local function stateOf(): any
			return TraceLogic.state(canon.layers, canon.scale, canon.need, contact, false, 0)
		end
		local share = CoThawLogic.newShare(stateOf(), "core")
		local a, w = stateOf(), stateOf()
		CoThawLogic.attach(share, "A", a)
		CoThawLogic.attach(share, "W", w) -- began, never traces: a watcher with a cursor
		-- A melts lines 1 and 2; W's copy follows, W reports nothing
		traceLine(share, "A", a, 1, 3)
		traceLine(share, "A", a, 2, 6)
		t.expect(CoThawLogic.workOf(share, "A").lines).toBe(2)
		t.expect(CoThawLogic.reportsOf(share, "A")).toBe(2)
		t.expect(CoThawLogic.shareContributor(share, "A", 2)).toBe(true)
		-- the watcher's state holds the shared melt but earns nothing from it
		t.expect(w.layers[1][1].open).toBe(0)
		t.expect(share.work.W).toBe(nil)
		t.expect(CoThawLogic.shareOf(share, "W")).toBe(0)
		t.expect(CoThawLogic.shareContributor(share, "W", 2)).toBe(false)
		t.expect(CoThawLogic.reportsOf(share, "W")).toBe(0)
		t.expect(table.find(CoThawLogic.workers(share), "W")).toBe(nil)
		-- an empty report from the watcher (focus without beam) credits nothing either
		CoThawLogic.lock(share, "W", w, 9)
		TraceLogic.replay(w, {}, 1e6)
		CoThawLogic.spread(share, "W", w, 9)
		t.expect(CoThawLogic.shareContributor(share, "W", 2)).toBe(false)
		t.expect(CoThawLogic.reportsOf(share, "W")).toBe(0)
		-- nor a pass over a line A closed (cleared ice takes no beam)
		traceLine(share, "W", w, 1, 12)
		t.expect(CoThawLogic.shareOf(share, "W")).toBe(0)
		t.expect(CoThawLogic.shareContributor(share, "W", 2)).toBe(false)
		-- the rule itself: a closed line without own melt is no contribution
		t.expect(EventIceLogic.contributor(1, 0, 100, 2)).toBe(false)
		t.expect(EventIceLogic.contributor(1, 0 / 0, 100, 2)).toBe(false)
		t.expect(EventIceLogic.contributor(1, 0.01, 100, 2)).toBe(true)
		t.expect(EventIceLogic.contributor(0, 25, 100, 2)).toBe(true)
		t.expect(EventIceLogic.contributor(0, 24.9, 100, 2)).toBe(false)
	end)

	t.test("F4: a full share pays the whole amount; float noise never costs a Coin", function()
		-- the Studio case: 200 x the Scar's base income, share 1.000 from a float sum, n 1
		local amount = CoreIceLogic.coins(0, "sanctum", 1)
		t.expect(amount).toBe(200 * Biomes.byId.sanctum.rules.income)
		t.expect(CoreIceLogic.shareCoins(amount, 0.9999999999999, 1)).toBe(amount)
		t.expect(CoreIceLogic.shareCoins(amount, 0.4999999999999, 2)).toBe(amount)
		t.expect(CoreIceLogic.shareCoins(amount, 1 / 3, 3)).toBe(amount)
		-- a real share keeps its floor
		t.expect(EventIceLogic.coinFactor(0.333333, 3)).toBe(0.999999)
		t.expect(CoreIceLogic.shareCoins(1000, 0.333333, 3)).toBe(999)
		t.expect(CoreIceLogic.shareCoins(1000, 0.16, 7)).toBe(1120)
		-- a whole block melted by one tracer through the share pays exactly the amount
		local canon = thawOf(layoutFor(1), 1)
		local contact = TraceLogic.contact(canon.thick, 80, canon.zone)
		local core = TraceLogic.state(canon.layers, canon.scale, canon.need, contact, false, 0)
		local share = CoThawLogic.newShare(core, "core")
		local s = TraceLogic.state(canon.layers, canon.scale, canon.need, contact, false, 0)
		CoThawLogic.attach(share, "S", s)
		local now = 0
		for _ = 1, 200 do
			local k = openLine(s)
			if TraceLogic.complete(s) or k == 0 then
				break
			end
			now += 3
			traceLine(share, "S", s, k, now)
		end
		t.expect(TraceLogic.complete(s)).toBe(true)
		local mine = CoThawLogic.shareOf(share, "S")
		t.expect(near(mine, 1, 1e-6)).toBe(true)
		t.expect(CoreIceLogic.shareCoins(amount, mine, 1)).toBe(amount)
	end)
end
