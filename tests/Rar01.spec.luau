--!strict
-- RAR-01 rare rest (GAME_SPEC R35, §3 Rare rest, §4 Bestiary, §8 Rare beacon, §12).
-- Unit (offline, `lune run tools/sim/run_specs.luau --dom Rar01.spec`):
--   AC1 10,000 simulated server hours per zone, a Large/Titan/Core prize roll every second (event
--   skipping: the next rare second is drawn geometrically from the open tiers' chance, clocks open on
--   their end times): spacing, per-tier minimum rests, uniform rest lengths (chi-square), resting
--   weights zeroed with the §3 ratios, fresh clocks in their start ranges.
--   AC3 a first-fill roll (every rare tier resting) never gives a Legendary-or-rarer prize.
--   AC4 RareLogic.coreEvent with 6 contributors; a comet-style roll obeys and starts the rests.
--   AC5 the beacon look (RareLogic.beaconLook): pixel width at 150-188 studs on a phone, rim and colour.
--   AC6 the Bestiary rest line, the zone table still sums to 100.00 %, the analytics allowlist.
-- Engine (Play with a player): AC2 QA rare open/roll in Coral then 50 Large/Titan/Core refills, the
-- exempt blocks, no clock in any attribute; AC3 the first fill; AC4 a comet obeys; AC6 RareSpawn and
-- RareRested through a recording analytics backend.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Pets = require(Shared.Config.Pets) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local RareWindows = require(Shared.Config.RareWindows) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local RareLogic = require(Shared.Logic.RareLogic) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any

local HOURS = 10000
local BUSY = { "large", "titan", "core" }
local CHI_CRIT_9 = 21.666 -- chi-square, 9 degrees of freedom, p = 0.01

local function classWeights(biomeId: string, cls: string): { [string]: number }?
	local ok, w = pcall(IceLogic.classWeights, biomeId, cls)
	return if ok then w else nil
end

-- The busy classes a zone has, with their spawn weights.
local function busyMix(biomeId: string): { { cls: string, w: number, weights: { [string]: number } } }
	local out = {}
	for _, cls in BUSY do
		local weights = classWeights(biomeId, cls)
		if weights then
			table.insert(out, { cls = cls, w = IceClasses.get(cls).spawnWeight, weights = weights })
		end
	end
	return out
end

-- Chance that one roll of `weights` gives each rare tier while `resting` rests (R35: resting tiers
-- weigh 0, the others keep their ratios).
local function rareChances(weights: { [string]: number }, resting: { [string]: boolean }): { [string]: number }
	local open = RareLogic.zero(weights, resting)
	local total = 0
	for _, w in open do
		total += w
	end
	local out: { [string]: number } = {}
	for id, w in open do
		if RareLogic.isRare(id) and total > 0 then
			out[id] = w / total
		end
	end
	return out
end

-- The first busy class of a zone that can hold a Legendary species (Coral's Legendaries need a Titan).
local function holdsLegendary(biomeId: string): string?
	for _, cls in BUSY do
		local w = classWeights(biomeId, cls)
		if w and w.legendary and #IceLogic.allowed(biomeId, "legendary", cls) > 0 then
			return cls
		end
	end
	return nil
end

local function chiSquare(values: { number }, lo: number, hi: number): number
	local bins = table.create(10, 0)
	local width = (hi - lo + 1) / 10
	for _, v in values do
		local k = math.clamp(math.floor((v - lo) / width) + 1, 1, 10)
		bins[k] += 1
	end
	local expect = #values / 10
	local chi = 0
	for _, n in bins do
		chi += (n - expect) ^ 2 / expect
	end
	return chi
end

return function(t: any)
	t.test("RAR-01-AC1 unit: 10,000 server hours per zone obey the rests; rests uniform; fresh clocks", function()
		local spawns, sharedRests = 0, {}
		local ownRests: { [string]: { number } } = {}
		for zi, b in Biomes.list do
			local mix = busyMix(b.id)
			if #mix == 0 then
				continue
			end
			local mixTotal = 0
			for _, m in mix do
				mixTotal += m.w
			end
			local rng = Random.new(1000 + zi)
			local clock = RareLogic.newClock(0, rng)
			-- fresh clocks: shared 0-30 min left, each own clock 0 to its tier's minimum
			t.expect(clock.shared >= 0 and clock.shared <= RareLogic.START_SHARED[2] * 60).toBe(true)
			for tier, r in RareLogic.OWN do
				t.expect(clock.own[tier] >= 0 and clock.own[tier] <= r[1] * 60).toBe(true)
			end
			local lastAny = -math.huge
			local lastOf: { [string]: number } = {}
			local now = 0
			local stop = HOURS * 3600
			while now < stop do
				local resting = RareLogic.resting(clock, now)
				-- the chance per second of each rare tier (the class drawn by spawn weight, then its tier)
				local per: { [string]: number } = {}
				local p = 0
				for _, m in mix do
					for id, c in rareChances(m.weights, resting) do
						local v = m.w / mixTotal * c
						per[id] = (per[id] or 0) + v
						p += v
					end
				end
				-- the next time a resting clock ends
				local opens = math.huge
				if clock.shared > now then
					opens = clock.shared
				end
				for _, e in clock.own do
					if e > now then
						opens = math.min(opens, e)
					end
				end
				local gap = math.huge
				if p > 0 then
					-- whole seconds until the next rare roll (geometric, at least 1)
					gap = math.max(1, math.ceil(math.log(1 - rng:NextNumber()) / math.log(1 - p)))
				end
				if now + gap >= opens then
					now = opens
					continue
				end
				now += gap
				-- which rare tier this roll gave
				local pick = rng:NextNumber() * p
				local tier = ""
				for _, id in RareWindows.TIERS do
					local v = per[id]
					if v then
						tier = id
						pick -= v
						if pick <= 0 then
							break
						end
					end
				end
				t.expect(RareLogic.isOpen(clock, tier, now)).toBe(true)
				if now - lastAny < RareLogic.SHARED[1] * 60 then
					error(`{b.id}: two rare spawns {now - lastAny} s apart`)
				end
				local own = RareLogic.OWN[tier]
				local minGap = if own then own[1] * 60 else RareLogic.SHARED[1] * 60
				if lastOf[tier] and now - lastOf[tier] < minGap then
					error(`{b.id}: two {tier} spawns {now - lastOf[tier]} s apart`)
				end
				lastAny, lastOf[tier] = now, now
				local shared, ownSecs = RareLogic.spawned(clock, tier, now, rng)
				table.insert(sharedRests, shared)
				if own then
					ownRests[tier] = ownRests[tier] or {}
					table.insert(ownRests[tier], ownSecs)
				end
				spawns += 1
			end
		end
		t.expect(spawns > 1000).toBe(true)
		-- rest lengths uniform over their ranges (chi-square, 10 bins, p > 0.01)
		t.expect(chiSquare(sharedRests, RareLogic.SHARED[1] * 60, RareLogic.SHARED[2] * 60) < CHI_CRIT_9).toBe(true)
		for tier, list in ownRests do
			if #list >= 200 then
				local r = RareLogic.OWN[tier]
				local chi = chiSquare(list, r[1] * 60, r[2] * 60)
				t.expect(`{tier}:{chi < CHI_CRIT_9}`).toBe(`{tier}:true`)
			end
		end
	end)

	t.test("RAR-01-AC1 unit: resting tiers weigh 0; Large 52.6/36.8/10.5, Titan 62.5/37.5, Core Epic 100 %", function()
		local want: { [string]: { [string]: number } } = {
			large = { uncommon = 52.6, rare = 36.8, epic = 10.5 },
			titan = { rare = 62.5, epic = 37.5 },
			core = { epic = 100 },
		}
		for _, b in Biomes.list do
			for cls, shares in want do
				local weights = classWeights(b.id, cls)
				if not weights then
					continue
				end
				local open = RareLogic.zero(weights, RareLogic.ALL)
				local total = 0
				for _, w in open do
					total += w
				end
				for id, w in open do
					t.expect(RareLogic.isRare(id)).toBe(false)
					local pct = math.floor(w / total * 1000 + 0.5) / 10
					t.expect(`{b.id}/{cls}/{id}:{pct}`).toBe(`{b.id}/{cls}/{id}:{shares[id]}`)
				end
				-- the other tiers keep their ratios to each other
				local ids = {}
				for id in open do
					table.insert(ids, id)
				end
				if #ids >= 2 then
					t.expect(math.abs(open[ids[1]] / open[ids[2]] - weights[ids[1]] / weights[ids[2]]) < 1e-9)
						.toBe(true)
				end
				-- the roll itself: no rare tier while all rest, the open tiers at their ratios
				local rng = Random.new(77)
				local counts: { [string]: number } = {}
				local n = 4000
				for _ = 1, n do
					local roll, fell = IceLogic.rollClass(b.id, cls, rng, nil, { resting = RareLogic.ALL })
					t.expect(RareLogic.isRare(roll.rarity)).toBe(false)
					if fell ~= nil then
						t.expect(RareLogic.isRare(fell)).toBe(true)
					end
					counts[roll.rarity] = (counts[roll.rarity] or 0) + 1
				end
				for id, pct in shares do
					local got = (counts[id] or 0) / n * 100
					t.expect(`{b.id}/{cls}/{id}:{math.abs(got - pct) < 3}`).toBe(`{b.id}/{cls}/{id}:true`)
				end
			end
		end
		-- one tier resting: only it is gone
		local w = classWeights("coral", "large") or classWeights(Biomes.list[1].id, "large")
		if w and w.legendary then
			local open = RareLogic.zero(w, { legendary = true })
			t.expect(open.legendary).toBe(nil)
			for id, v in w do
				if id ~= "legendary" then
					t.expect(open[id]).toBe(v)
				end
			end
		end
	end)

	t.test("RAR-01-AC3 unit: a first-fill roll never holds a Legendary-or-rarer prize", function()
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				if cls.spawnWeight <= 0 or not classWeights(b.id, cls.id) then
					continue
				end
				local rng = Random.new(b.index * 31 + #cls.id)
				for _ = 1, 500 do
					local roll = IceLogic.rollClass(b.id, cls.id, rng, nil, { resting = RareLogic.ALL })
					roll = SpeciesConditions.apply(
						roll,
						b.id,
						cls.id,
						rng,
						{ night = true, weather = "aurora" },
						RareLogic.ALL
					)
					if RareLogic.isRare(roll.rarity) then
						error(`{b.id}/{cls.id}: first fill rolled {roll.rarity}`)
					end
				end
			end
		end
	end)

	t.test("RAR-01-AC4 unit: Core Ice gives at most one rare per event, random order, Titan fallback", function()
		local who = { "a", "b", "c", "d", "e", "f" }
		local firstCount: { [string]: number } = {}
		local rareEvents = 0
		for e = 1, 3000 do
			local rng = Random.new(e)
			local clock = RareLogic.newClock(0, rng)
			local now = if e % 2 == 0 then 0 else 1e7 -- half the events with every lobby clock open
			-- a draw that is always rare (the worst case) and the Titan table's open tiers
			local function draw(_resting: any): string
				return "mythic"
			end
			local function fallback(resting: any): string
				local weights = RareLogic.zero(IceLogic.classWeights("coral", "titan"), resting)
				for _, id in { "epic", "rare" } do
					if weights[id] then
						return id
					end
				end
				return "rare"
			end
			local out = RareLogic.coreEvent(clock, who, now, rng, draw, fallback)
			t.expect(#out).toBe(6)
			local rare = 0
			for _, r in out do
				if RareLogic.isRare(r.tier) then
					rare += 1
				end
			end
			t.expect(rare <= 1).toBe(true)
			if now == 0 then
				t.expect(rare).toBe(0) -- the lobby rests at its start: every rare roll fell to the Titan table
			else
				t.expect(rare).toBe(1)
				rareEvents += 1
				t.expect(RareLogic.isRare(out[1].tier)).toBe(true) -- the first rolled got it
				t.expect(RareLogic.isOpen(clock, "mythic", now)).toBe(false) -- and started the rests
			end
			firstCount[out[1].who] = (firstCount[out[1].who] or 0) + 1
		end
		t.expect(rareEvents).toBe(1500)
		for _, w in who do
			t.expect(math.abs((firstCount[w] or 0) - 500) < 100).toBe(true) -- random order
		end
	end)

	t.test("RAR-01-AC4 unit: a comet roll obeys the zone's rests and starts them", function()
		local rng = Random.new(4)
		local clock = RareLogic.newClock(0, rng)
		RareLogic.open(clock, 0)
		local now = 0
		local got = nil
		local cls = holdsLegendary("coral") :: string
		t.expect(cls ~= nil).toBe(true)
		for _ = 1, 20000 do
			local roll = IceLogic.rollClass("coral", cls, rng, nil, { resting = RareLogic.resting(clock, now) })
			if RareLogic.isRare(roll.rarity) then
				RareLogic.spawned(clock, roll.rarity, now, rng)
				got = roll.rarity
				break
			end
		end
		t.expect(got ~= nil).toBe(true)
		-- the zone rests now: the next comet-style rolls hold no rare tier
		for _ = 1, 2000 do
			local roll = IceLogic.rollClass("coral", cls, rng, nil, { resting = RareLogic.resting(clock, now) })
			t.expect(RareLogic.isRare(roll.rarity)).toBe(false)
		end
	end)

	t.test("RAR-01-AC6 unit: the Bestiary rest line; Common to Epic unchanged; tables sum to 100.00 %", function()
		local want = {
			legendary = "at most 1 per zone every 30-60 min",
			mythic = "at most 1 per zone every 1-2 h",
			celestial = "at most 1 per zone every 2-4 h",
			transcendent = "at most 1 per zone every 4-8 h",
			divine = "at most 1 per zone every 6-12 h",
		}
		for _, r in Rarities.list do
			t.expect(`{r.id}:{RareLogic.restText(r.id)}`).toBe(`{r.id}:{want[r.id]}`)
		end
		for _, b in Biomes.list do
			local sum = 0
			for _, c in AlbumLogic.chanceTable(b.id) do
				sum += c.h
			end
			t.expect(`{b.id}:{sum}`).toBe(`{b.id}:{AlbumLogic.SCALE}`)
		end
		local plain = AlbumLogic.chanceLine({ h = 1234, name = "Coral Tide" })
		t.expect(plain).toBe("12.34% of new blocks in Coral Tide")
		local rare = AlbumLogic.chanceLine({ h = 12, name = "Coral Tide", rest = RareLogic.restText("legendary") })
		t.expect(rare).toBe("0.12% of new blocks in Coral Tide, at most 1 per zone every 30-60 min")
		-- through the view: a Legendary species' line carries its rest, an Epic one none
		local seen: { [string]: boolean } = { legendary = false, epic = false }
		for n, id in Pets.NUMBERED do
			local sp = Pets.byId[id]
			if sp and (sp.rarity == "legendary" or sp.rarity == "epic") and not seen[sp.rarity] then
				local view = AlbumLogic.entry({}, n, 4)
				local chance = view.chance
				if type(chance) == "table" and chance[1] then
					seen[sp.rarity] = true
					local line = AlbumLogic.chanceLine(chance[1])
					local hasRest = string.find(line, "at most 1 per zone", 1, true) ~= nil
					t.expect(`{sp.rarity}:{hasRest}`).toBe(`{sp.rarity}:{sp.rarity == "legendary"}`)
				end
			end
		end
		t.expect(seen.legendary and seen.epic).toBe(true)
	end)

	-- Engine ------------------------------------------------------------------------------------------

	local function server(): (any, any, any)
		local S = ServerScriptService.Server.Systems
		return require(S.RareRest) :: any, require(S.Ice) :: any, require(S.Comets) :: any
	end

	local function legendaryOf(biomeId: string): any
		for _, sp in Pets.list do
			if sp.biome == biomeId and sp.rarity == "legendary" then
				return IceLogic.fixed(sp.id)
			end
		end
		return nil
	end

	-- Studio round 5 (AC5 phone): the Legendary column, gold drawn additively at Brightness 2, read as
	-- a thin near-white line from 150-188 studs on a bright sky. The look (RareLogic.beaconLook): true
	-- colour (no clipped channel), a darker rim of the same hue, at least ~8 px wide far off; within the
	-- budget (3 beacons, 2 beams each, Low effects too).
	t.test("RAR-01-AC5 unit: the beacon reads at 150-188 studs on a phone, full and Low effects", function()
		local Theme = require(Shared.Theme) :: any
		local B = RareWindows.BEACON
		local PX_PER_RAD = 375 / (2 * math.tan(math.rad(70) / 2)) -- 667x375 phone, vertical FOV 70
		-- bright day backdrops (cloud, snow, frost haze) and a night sky
		local bright = { Color3.fromHex("#EAF0F6"), Theme.world.snow, Theme.world.frost, Color3.fromHex("#BFD8F0") }
		local night = Theme.world.silhouette
		local colors: { [string]: Color3 } = { comet = RareWindows.COMET_COLOR }
		for _, id in RareWindows.TIERS do
			colors[id] = Rarities.byId[id].color
		end
		-- no HDR: a channel above 1 clips the hue towards white (and blooms over LightingData's threshold)
		t.expect(B.brightness <= 1).toBe(true)
		t.expect(B.max * B.beams <= 6).toBe(true)
		for id, color in colors do
			for _, dist in { 0, 20, 65, 150, 188, 250 } do
				local full = RareLogic.beaconLook(color, dist, false)
				local reduced = RareLogic.beaconLook(color, dist, true)
				t.expect(reduced.width0).toBe(reduced.width1)
				t.expect(reduced.width0 < full.width1 and reduced.rim0 < full.rim1).toBe(true)
			end
			for _, low in { false, true } do
				for _, dist in { 150, 188 } do
					local look = RareLogic.beaconLook(color, dist, low)
					local px = look.width0 / dist * PX_PER_RAD
					t.expect(`{id}:{low}:{dist}:{px >= 7.5}`).toBe(`{id}:{low}:{dist}:true`)
					t.expect(look.rim0 > look.width0 and look.rim1 > look.width1).toBe(true)
				end
				local look = RareLogic.beaconLook(color, 150, low)
				t.expect(look.core).toBe(color)
				-- the rim outlines the column on a bright sky, the column stands in its rim and on a night sky
				for _, sky in bright do
					local c = Theme.contrast(look.rim, sky)
					t.expect(`{id} rim on sky {math.floor(c * 10) / 10}:{c >= 3}`)
						.toBe(`{id} rim on sky {math.floor(c * 10) / 10}:true`)
				end
				local inner = Theme.contrast(look.core, look.rim)
				t.expect(`{id} core in rim {math.floor(inner * 10) / 10}:{inner >= 3}`)
					.toBe(`{id} core in rim {math.floor(inner * 10) / 10}:true`)
				t.expect(`{id} on night:{Theme.contrast(look.core, night) >= 3}`).toBe(`{id} on night:true`)
			end
		end
		-- near, the column keeps its base widths: full tapers, Low is straight
		local nearFull = RareLogic.beaconLook(colors.legendary, 20, false)
		t.expect(nearFull.width0).toBe(B.width)
		t.expect(math.abs(nearFull.width1 - B.width * B.taper) < 1e-9).toBe(true)
		local nearLow = RareLogic.beaconLook(colors.legendary, 10, true)
		t.expect(nearLow.width0).toBe(B.lowWidth)
		t.expect(nearLow.width1).toBe(B.lowWidth)
		-- the old look fails the same reading: 2.6 studs at 188 studs is under 4 px
		t.expect(2.6 / 188 * PX_PER_RAD < 4).toBe(true)
		-- a bad distance falls back to the near widths
		t.expect(RareLogic.beaconLook(colors.legendary, 0 / 0, false).width0).toBe(B.width)
	end)

	t.test("RAR-01-AC2 engine: QA rare open/roll in Coral, then 50 refills; exempt blocks start no rest", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local RareRest, Ice = server()
		t.expect(type(RareRest.qa("open", "coral"))).toBe("table")
		t.expect(type(RareRest.qa("roll", "coral"))).toBe("table")
		local rng = Random.new(2026)
		local rare = {}
		local first = RareRest.roll("coral", "large", rng)
		t.expect(first.rarity).toBe("legendary")
		for k = 1, 50 do
			local roll = RareRest.roll("coral", BUSY[(k % 3) + 1], rng)
			if RareLogic.isRare(roll.rarity) then
				table.insert(rare, roll.rarity)
			end
		end
		t.expect(#rare).toBe(0)
		t.expect(RareRest.isOpen("coral", "legendary")).toBe(false)
		-- exempt: QA and re-frozen Legendaries neither check nor start a rest (rev 151: no Ember blocks)
		RareRest.qa("open", "coral")
		local roll = legendaryOf("coral")
		t.expect(roll ~= nil).toBe(true)
		local qaBlock = Ice.spawnBlock("coral", "qa", roll, CFrame.new(0, -600, 0), "qa#rar01", nil)
		t.expect(RareRest.isOpen("coral", "legendary")).toBe(true)
		Ice.remove(qaBlock)
		local Rewards = require(ServerScriptService.Server.Systems.Rewards) :: any
		local prize = Rewards.create(p, roll, "thaw")
		local frozen = Ice.spawnRefrozen(p, prize, CFrame.new(0, -620, 0), "coral")
		t.expect(RareRest.isOpen("coral", "legendary")).toBe(true)
		if frozen then
			Ice.remove(frozen)
		end
		Rewards.discard(prize, "test")
		-- no clock in any attribute (Workspace, the blocks, the players)
		local function noClock(inst: Instance)
			for key in inst:GetAttributes() do
				local k = string.lower(key)
				if string.find(k, "rest", 1, true) or string.find(k, "rareclock", 1, true) then
					error(`{inst:GetFullName()} carries attribute {key}`)
				end
			end
		end
		noClock(Workspace)
		noClock(ReplicatedStorage)
		for _, b in Ice.all() do
			noClock(b.part)
		end
		noClock(p)
	end)

	t.test("RAR-01-AC3 engine: no zone's first fill held a Legendary-or-rarer block", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local RareRest = server()
		local fill = RareRest.firstFill()
		for _, b in Biomes.list do
			local f = fill[b.id]
			t.expect(`{b.id}:{f ~= nil and f.n > 0}`).toBe(`{b.id}:true`)
			t.expect(`{b.id}:{f and f.rare}`).toBe(`{b.id}:0`)
		end
	end)

	t.test("RAR-01-AC4 engine: a comet obeys the zone's rests and starts them", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local RareRest, Ice, Comets = server()
		if Comets.current() then
			t.skip("a comet is out; run again after it ends")
		end
		RareRest.qa("open", "coral")
		RareRest.qa("roll", "coral")
		local block, why = Comets.land("coral", { instant = true }) -- rev 110: no fall
		t.expect(why).toBe(nil)
		t.expect(block.kind).toBe("comet")
		t.expect(block.roll.rarity).toBe("legendary")
		t.expect(RareRest.isOpen("coral", "legendary")).toBe(false)
		Ice.remove(block)
	end)

	t.test("RAR-01-AC6 engine: RareSpawn per rare shared spawn, RareRested per zone and tier", function()
		if not RunService:IsRunning() or not QaTarget.player() then
			t.skip("needs Play with a player")
		end
		local RareRest = server()
		local Analytics = require(ServerScriptService.Server.Analytics) :: any
		t.expect(Analytics.CUSTOM.RareSpawn).toBe(true)
		t.expect(Analytics.CUSTOM.RareRested).toBe(true)
		local got: { { name: string, value: number, fields: any } } = {}
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player: Player, name: string, value: number, fields: any)
				table.insert(got, { name = name, value = value, fields = fields })
			end,
		})
		local ok, err = pcall(function()
			RareRest.flush() -- empty the sums gathered so far
			table.clear(got)
			RareRest.spawned("coral", "legendary", "large")
			RareRest.spawned("coral", "epic", "large")
			t.expect(#got).toBe(1)
			t.expect(got[1].name).toBe("RareSpawn")
			t.expect(got[1].value).toBe(Rarities.get("legendary").tier)
			-- rolls that fall while Legendary rests are summed and logged once per zone and tier
			table.clear(got)
			RareRest.qa("open", "coral")
			RareRest.qa("roll", "coral")
			local rng = Random.new(9)
			RareRest.roll("coral", "large", rng) -- the forced Legendary starts the rests
			for _ = 1, 400 do
				RareRest.roll("coral", "large", rng)
			end
			RareRest.flush()
			local seen: { [string]: number } = {}
			for _, e in got do
				if e.name == "RareRested" then
					local key = `{e.fields.CustomField01}/{e.fields.CustomField02}`
					seen[key] = (seen[key] or 0) + 1
					t.expect(e.value > 0).toBe(true)
				end
			end
			t.expect((seen["coral/legendary"] or 0) <= 1).toBe(true)
			for _, n in seen do
				t.expect(n).toBe(1)
			end
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)
end
