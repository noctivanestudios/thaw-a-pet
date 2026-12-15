--!strict
-- WTH-02 (GAME_SPEC R22, R14, R25): the weather's effects applied by the server through
-- WeatherLogic.effects (Systems/Weather.effects).
-- Unit (offline, `lune run tools/sim/run_specs.luau Wth02.spec`):
--   AC2 thaw seconds per spot are base, base / 1.15 and base / 0.9 in Clear, Warm Front and Blizzard;
--   the x40 speed cap holds over the weather; Blizzard catch Coins x1.4 inside the x6 coin cap.
--   AC3 Aurora Night doubles the Frost/Golden/Crystal share with the same single draw.
--   AC5 (fixture config) a night-only and a Blizzard-only species over 10,000 prizes per class by day
--   in Clear Skies, at night and in Blizzard; a roll keeps its prize after dawn.
-- Engine (Play with a player): AC1 a zone slot refills 4.5 s (Snowfall) and 6 s (Clear) after its
-- block cracks; AC2 Ice.speedFor / Ice.thawFor / Rewards.coinsFor in each weather; AC3 2,000 shared
-- rolls per weather and a rolled variant kept across a weather change. Each engine test restores the
-- weather it found.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Economy = require(Shared.Config.Economy) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local WeatherLogic = require(Shared.Logic.WeatherLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any

local TraceHand = require(script.Parent.TraceHand) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local Trace = require(Shared.Config.Trace) :: any
local Day = require(Shared.Config.DayNightData) :: any

local N = 10000
local TOLERANCE = 0.15

-- The server's speed factor in a weather (Systems/Ice.speedFor): inside the x40 cap.
local function speedIn(base: number, weather: string): number
	return math.min(Economy.SPEED_CAP, base * WeatherLogic.effects(weather).thawSpeed)
end

-- Seconds per spot of a Birch Medium Epic block for a player at the block's need.
local function needAt(speed: number): number
	local need = IceLogic.requiredHeat("birch", "medium")
	local th = IceLogic.thaw({
		rarity = "epic",
		seed = 4242,
		cls = "medium",
		biome = "birch",
		need = need,
		heat = need,
		speed = speed,
		width = 1,
		factor = 1,
		assist = ThawAssist.player({}),
		face = Vector2.new(6, 5),
	})
	return th.need
end

local function share(rolls: { string }): number
	local n = 0
	for _, va in rolls do
		if va ~= "normal" then
			n += 1
		end
	end
	return n / #rolls
end

-- The classes that spawn in a zone with a table there (classWeights asserts otherwise).
local function classesOf(biomeId: string): { string }
	local out = {}
	for _, cls in IceClasses.list do
		if cls.spawnWeight > 0 and pcall(IceLogic.classWeights, biomeId, cls.id) then
			table.insert(out, cls.id)
		end
	end
	return out
end

local function near(a: number, b: number, rel: number): boolean
	return math.abs(a - b) <= rel * math.abs(b)
end

return function(t: any)
	t.test("WTH-02-AC2 unit: thaw speed per weather inside x40; Blizzard catch Coins inside x6", function()
		local base = needAt(speedIn(1, "clear"))
		t.expect(near(needAt(speedIn(1, "warmFront")), base / 1.15, 0.05)).toBe(true)
		t.expect(near(needAt(speedIn(1, "blizzard")), base / 0.9, 0.05)).toBe(true)
		-- every paid boost (Double Heat x Heat Rush) and the weather stay inside the cap
		local paid = EconomyLogic.speedFactor({ doubleHeat = true, heatRush = true })
		t.expect(speedIn(paid, "warmFront")).toBe(math.min(Economy.SPEED_CAP, paid * 1.15))
		local capped = StatLogic.compute("thawSpeed", 1, {}, {
			{ id = "wth02.test", stat = "thawSpeed", source = "test", when = "always", mult = 100 },
		})
		t.expect(capped).toBe(Economy.SPEED_CAP)
		t.expect(speedIn(capped, "warmFront")).toBe(Economy.SPEED_CAP)
		for _, w in { "clear", "snowfall", "warmFront", "blizzard", "aurora" } do
			t.expect(speedIn(capped, w) <= Economy.SPEED_CAP).toBe(true)
		end
		-- catch Coins (Systems/Rewards.coinsFor): min(x6, coin multiplier x weather)
		local free =
			math.min(Economy.COIN_MULT_CAP, EconomyLogic.coinMult({}, 0) * WeatherLogic.effects("blizzard").catchCoins)
		t.expect(near(free, 1.4, 1e-9)).toBe(true)
		local boosted = EconomyLogic.coinMult({ doubleCoins = true, festival = true }, 0.5) -- 1.5 x 2 x 2 = 6
		t.expect(boosted).toBe(Economy.COIN_MULT_CAP)
		t.expect(math.min(Economy.COIN_MULT_CAP, boosted * WeatherLogic.effects("blizzard").catchCoins)).toBe(6)
		t.expect(WeatherLogic.effects("clear").catchCoins).toBe(1)
	end)

	t.test("WTH-02-AC3 unit: Aurora Night doubles the variant share with one draw", function()
		local clear, aurora = {}, {}
		local a, b = Random.new(77), Random.new(77)
		for _ = 1, 50000 do
			table.insert(clear, IceLogic.rollVariant(a, WeatherLogic.effects("clear").variantChance))
			table.insert(aurora, IceLogic.rollVariant(b, WeatherLogic.effects("aurora").variantChance))
		end
		t.expect(near(share(aurora) / share(clear), 2, 0.05)).toBe(true)
		-- one draw each: both streams are at the same place afterwards
		t.expect(a:NextNumber()).toBe(b:NextNumber())
		-- a block's roll through rollClass: the same draws, only the variant may differ
		local r1 = IceLogic.rollClass("birch", "small", Random.new(5), nil, { variantChance = 1 })
		local r2 = IceLogic.rollClass("birch", "small", Random.new(5), nil, { variantChance = 2 })
		t.expect(r1.sp == r2.sp and r1.sz == r2.sz and r1.rarity == r2.rarity).toBe(true)
	end)

	t.test("WTH-02-AC5 fixture: a night-only and a Blizzard-only species over 10,000 prizes", function()
		-- fixture config: two unconditioned Birch Commons (the launch catalogue has no Blizzard-only
		-- species, design/DECISIONS.md WTH-02); restored afterwards
		local commons = {}
		for _, sp in PetsConfig.byBiomeRarity.birch.common do
			if sp.conditions == nil and IceLogic.holds("small", sp.id) then
				table.insert(commons, sp)
			end
		end
		t.expect(#commons >= 3).toBe(true)
		local nightSp, blizzSp = commons[1], commons[2]
		nightSp.conditions = { time = "night" }
		blizzSp.conditions = { weather = { "blizzard" } }
		local DAY = { night = false, weather = "clear" }
		local NIGHT = { night = true, weather = "clear" }
		local BLIZZARD = { night = false, weather = "blizzard" }
		local ok, err = pcall(function()
			local function tally(ctx: any, seed: number): ({ [string]: number }, { [string]: number })
				local counts: { [string]: number } = {}
				local expected: { [string]: number } = {}
				for ci, cls in classesOf("birch") do
					local rng = Random.new(seed + ci)
					for _ = 1, N do
						local roll = SpeciesConditions.rollClass("birch", cls, rng, ctx)
						counts[roll.sp] = (counts[roll.sp] or 0) + 1
					end
					-- the normal share in this context: each tier's chance spread evenly over the species
					-- of the tier the class may hold whose conditions hold (SpeciesConditions)
					local odds = IceLogic.classOdds("birch", cls)
					for rarity in IceLogic.classWeights("birch", cls) do
						local tier = 0
						for _, sp in IceLogic.allowed("birch", rarity, cls) do
							tier += odds[sp.id] or 0
						end
						local eligible = SpeciesConditions.allowed("birch", rarity, cls, ctx)
						for _, sp in eligible do
							expected[sp.id] = (expected[sp.id] or 0) + tier / #eligible * N
						end
					end
				end
				return counts, expected
			end
			local day = tally(DAY, 500)
			t.expect(day[nightSp.id] or 0).toBe(0)
			t.expect(day[blizzSp.id] or 0).toBe(0)
			local night, atNight = tally(NIGHT, 600)
			t.expect(near(night[nightSp.id] or 0, atNight[nightSp.id], TOLERANCE)).toBe(true)
			t.expect(night[blizzSp.id] or 0).toBe(0)
			local storm, inStorm = tally(BLIZZARD, 700)
			t.expect(storm[nightSp.id] or 0).toBe(0)
			t.expect(near(storm[blizzSp.id] or 0, inStorm[blizzSp.id], TOLERANCE)).toBe(true)
		end)
		nightSp.conditions = nil
		blizzSp.conditions = nil
		if not ok then
			error(err, 0)
		end
	end)

	-- Engine ------------------------------------------------------------------------------------------

	local function server(): (any, any, any, any)
		local S = ServerScriptService.Server.Systems
		return require(S.Weather) :: any, require(S.Ice) :: any, require(S.Rewards) :: any, require(S.RareRest) :: any
	end

	local function starter(Ice: any, p: Player): any
		local target: any = nil
		for _, b in Ice.all() do
			if
				b.kind == "biome"
				and b.biome == "birch"
				and b.cls == "small"
				and not b.cracked
				and not b.reservedBy
				and b.spawnKey
				and (not target or b.spawnKey < target.spawnKey)
			then
				local th = Ice.thawFor(p, b, 1)
				if th and th.need > 0 and th.need < math.huge then
					target = b
				end
			end
		end
		assert(target, "need a free meltable Birch small slot")
		return target
	end

	t.test("WTH-02-AC5 engine: a night-only prize survives dawn on a spawned block", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local _, Ice, _, RareRest = server()
		local epoch = workspace:GetAttribute("DayEpoch")
		local species: any
		for _, sp in PetsConfig.byBiomeRarity.birch.common do
			if sp.conditions == nil and IceLogic.holds("small", sp.id) then
				species = sp
				break
			end
		end
		assert(species, "missing Birch common for night fixture")
		local made
		species.conditions = { time = "night" }
		local ok, err = pcall(function()
			workspace:SetAttribute("DayEpoch", workspace:GetServerTimeNow() - (Day.DAY + Day.CYCLE) / 2)
			t.expect(SpeciesConditions.holds(species, SpeciesConditions.live())).toBe(true)
			local rng = Random.new(9)
			for _ = 1, 500 do
				local roll = RareRest.roll("birch", "small", rng)
				if roll.sp == species.id then
					made = Ice.spawnBlock("birch", "qa", roll, CFrame.new(0, -500, 0), "qa#wth02night", nil)
					break
				end
			end
			assert(made, "no night prize spawned")
			local expected = table.clone(made.roll)
			workspace:SetAttribute("DayEpoch", workspace:GetServerTimeNow() - Day.DAY / 2)
			t.expect(SpeciesConditions.holds(species, SpeciesConditions.live())).toBe(false)
			task.wait()
			for field, attr in { sp = "Species", rarity = "Rarity", va = "Variant", sz = "Size" } do
				t.expect(made.roll[field]).toBe(expected[field])
				t.expect(made.part:GetAttribute(attr)).toBe(expected[field])
			end
		end)
		species.conditions = nil
		workspace:SetAttribute("DayEpoch", epoch)
		if made then
			Ice.remove(made)
		end
		if not ok then
			error(err, 0)
		end
	end)

	t.test("WTH-02-AC1 engine: a zone slot refills 4.5 s (Snowfall) and 6 s (Clear) after the crack", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Weather, Ice = server()
		local PlayerData = require(ServerScriptService.Server.Data.PlayerData) :: any
		local Pets = require(ServerScriptService.Server.Systems.Pets) :: any
		local was, originalEnd = Weather.current(), Weather.endsAt()
		PlayerData.markQA(p)
		local ok, err = pcall(function()
			for _, case in { { weather = "snowfall", want = 4.5 }, { weather = "clear", want = 6 } } do
				Weather.set(case.weather, 600)
				t.expect(Ice.respawnSeconds("small")).toBe(case.want)
				t.expect(Ice.respawnSeconds("core")).toBe(Ice.CORE_RESPAWN)
				if not Pets.hasRoom(p) then
					t.skip("the test player's collection is full")
				end
				-- a standing Small slot block of the starter zone
				local target = starter(Ice, p)
				local key = target.spawnKey
				local okCrack = Ice.crack(p, target, "qa", "instant")
				t.expect(okCrack).toBe(true)
				local t0 = os.clock()
				local got: number? = nil
				while os.clock() - t0 < case.want + 3 do
					for _, b in Ice.all() do
						if b.spawnKey == key and b ~= target and not b.cracked then
							got = os.clock() - t0
						end
					end
					if got then
						break
					end
					task.wait(0.05)
				end
				t.expect(got ~= nil).toBe(true)
				t.expect(math.abs((got :: number) - case.want) <= 0.3).toBe(true)
			end
		end)
		Weather.set(was, math.clamp(originalEnd - workspace:GetServerTimeNow(), 1, 3600))
		if not ok then
			error(err, 0)
		end
	end)

	-- The fresh profile has 10 Heat. A medium Birch block needs 15 and cannot be traced.
	local function traceRoll()
		return IceLogic.fixed("hootlet")
	end

	t.test("WTH-02-AC2 reference block is reachable with the starter heater", function()
		local roll = traceRoll()
		t.expect(IceLogic.requiredHeat("birch", roll.cls) <= IceLogic.heaterHeat(1)).toBe(true)
	end)

	t.test("WTH-02-AC2 engine: Ice.speedFor, thaw time and catch Coins per weather", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Weather, Ice, Rewards = server()
		local Perks = require(ServerScriptService.Server.Systems.Perks) :: any
		local was, originalEnd = Weather.current(), Weather.endsAt()
		local block: any
		local ok, err = pcall(function()
			Weather.set("clear", 600)
			-- Independent of slot contents and rare rolls. Keep this fixture well above
			-- the minimum dwell time even with an upgraded heater and a narrow beam.
			local roll = traceRoll()
			block = Ice.spawnBlock("birch", "qa", roll, CFrame.new(0, -500, 0), "qa#wth02trace", nil)
			block.seed = 2026
			block.layout = IceLogic.layout(roll.rarity, block.seed, block.cls, "birch")
			local base = EconomyLogic.speedFactor(Perks.get(p))
			block.thawFactor = 1 / base
			local ref = Ice.thawFor(p, block, 1)
			assert(ref and ref.need > 0 and ref.need < math.huge, "invalid reference thaw")
			-- Verify clear is in the proportional range, including 15% headroom.
			for _ = 1, 6 do
				block.thawFactor *= 1.15
				local fast = Ice.thawFor(p, block, 1)
				block.thawFactor /= 1.15
				if near(fast.need, ref.need / 1.15, 0.001) then
					break
				end
				block.thawFactor *= 0.5
				ref = Ice.thawFor(p, block, 1)
			end
			local contact = TraceLogic.serverContact(ref.thick, ref.zone)
			local hand = TraceLogic.state(ref.layers, ref.scale, ref.need, contact, false, ref.initial)
			local clearSeconds, samples = TraceHand.trace(hand, { seconds = 60 })
			assert(TraceLogic.complete(hand) and clearSeconds > 0, "baseline trace did not finish")
			for _, w in { "clear", "warmFront", "blizzard" } do
				Weather.set(w, 600)
				local speed = math.min(Economy.SPEED_CAP, base * WeatherLogic.effects(w).thawSpeed)
				t.expect(Ice.speedFor(p, block)).toBe(speed)
				local th = Ice.thawFor(p, block, 1)
				assert(th and th.need > 0 and th.need < math.huge, "no finite thaw time")
				local ratio = math.min(Economy.SPEED_CAP, base) / speed
				t.expect(near(th.need, ref.need * ratio, 0.05)).toBe(true)
				-- Replay the identical path at the predicted speed, rounding dwell up one ppm.
				local state = TraceLogic.state(th.layers, th.scale, th.need, contact, false, th.initial)
				local elapsed = 0
				for _, report in TraceHand.reports(samples) do
					local bank = 0
					for k = 3, #report, 3 do
						if report[k] > 0 then
							report[k] *= ratio * 1.000001
							bank += report[k]
						end
					end
					t.expect(TraceLogic.samplesOk(report)).toBe(true)
					elapsed += TraceLogic.replay(state, report, math.min(bank, Trace.BANK_MAX))
					if TraceLogic.complete(state) then
						break
					end
				end
				t.expect(TraceLogic.complete(state)).toBe(true)
				t.expect(near(elapsed, clearSeconds * ratio, 0.05)).toBe(true)
			end
			-- catch Coins: the same prize pays x1.4 in Blizzard (the coin multiplier inside x6)
			local prize = Rewards.create(p, IceLogic.fixed(block.roll.sp), "qa")
			Weather.set("clear", 600)
			local clear = Rewards.coinsFor(prize)
			Weather.set("blizzard", 600)
			local storm = Rewards.coinsFor(prize)
			Rewards.discard(prize, "test")
			local mult = EconomyLogic.coinMult(Perks.get(p), 0)
			local want = math.min(Economy.COIN_MULT_CAP, mult * 1.4) / mult
			t.expect(math.abs(storm - clear * want) <= 1 + 1e-6 * clear).toBe(true)
		end)
		if block then
			Ice.remove(block)
		end
		Weather.set(was, math.clamp(originalEnd - workspace:GetServerTimeNow(), 1, 3600))
		if not ok then
			error(err, 0)
		end
	end)

	t.test("WTH-02-AC3 engine: 2,000 shared rolls per weather; a variant survives the change", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local Weather, Ice, _, RareRest = server()
		local was, originalEnd = Weather.current(), Weather.endsAt()
		local made
		local ok, err = pcall(function()
			local shares: { [string]: number } = {}
			for _, w in { "clear", "aurora" } do
				Weather.set(w, 600)
				local rolls = {}
				local rng = Random.new(2026)
				for _ = 1, 2000 do
					table.insert(rolls, RareRest.roll("birch", "small", rng).va)
				end
				shares[w] = share(rolls)
			end
			t.expect(near(shares.aurora / shares.clear, 2, TOLERANCE)).toBe(true)
			-- a block rolled in Aurora keeps its variant after the weather changes
			Weather.set("aurora", 600)
			local rng = Random.new(31)
			local roll
			for _ = 1, 500 do
				roll = RareRest.roll("birch", "small", rng)
				if roll.va ~= "normal" then
					break
				end
			end
			t.expect(roll.va ~= "normal").toBe(true)
			made = Ice.spawnBlock("birch", "qa", roll, CFrame.new(0, -500, 0), "qa#wth02", nil)
			Weather.set("clear", 600)
			t.expect(made.roll.va).toBe(roll.va)
			t.expect(made.part:GetAttribute("Variant")).toBe(roll.va)
		end)
		if made then
			Ice.remove(made)
		end
		Weather.set(was, math.clamp(originalEnd - workspace:GetServerTimeNow(), 1, 3600))
		if not ok then
			error(err, 0)
		end
	end)
end
