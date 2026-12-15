--!strict
-- SOC-02 comet blocks (GAME_SPEC §11 Social and retention; R35 comets obey the rare rest; R20, R23).
-- Unit (offline, `lune run tools/sim/run_specs.luau --dom Soc02.spec`): CometLogic picks among the
-- zones the players on the server have unlocked, the class, the 3-minute fade (a reserved comet
-- waits), the timer range; the texts are plain; the comet titles are live.
-- Engine (Play with a player): SOC-02-AC1 one comet lands in an unlocked zone, one announcement, a
-- second one waits, it is a shared block the first trace can reserve, it fades after 3 minutes
-- unclaimed and not while reserved; the grant pays the source `Comet`, counts `stats.comets`, logs
-- `CometClaimed` and grants the Stargazer title.
-- Rev 110 (owner 2026-12-05, comets: "Обидва"; the fall: "with a characteristic BOOM"): the comet's odds
-- one tier up and never below Rare, the rests still binding (SOC-02-AC2), the comet-only Starfall
-- variant (CNT-02-AC5), the Bestiary disclosure, the fall's shared path and timing (SOC-02-AC3). Engine:
-- the block appears only at the impact; QA `comet <zone> starfall`; CometClaimed carries the variant.

local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local CometsConfig = require(Shared.Config.Comets) :: any
local Titles = require(Shared.Config.Titles) :: any
local UiText = require(Shared.Config.UiText) :: any
local CometLogic = require(Shared.Logic.CometLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Economy = require(Shared.Config.Economy) :: any
local Variants = require(Shared.Config.Variants) :: any
local RareLogic = require(Shared.Logic.RareLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local CometFallLogic = require(Shared.Logic.CometFallLogic) :: any
local PetBuilder = require(Shared.PetBuilder) :: any

local RARE = Rarities.byId.rare.tier

-- Tier shares of species odds (IceLogic.classOdds / cometOdds): { [rarity] = share }.
local function tierShares(odds: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for spId, p in odds do
		local r = PetsConfig.byId[spId].rarity
		out[r] = (out[r] or 0) + p
	end
	return out
end

local function meanTier(shares: { [string]: number }): number
	local m = 0
	for id, p in shares do
		m += Rarities.byId[id].tier * p
	end
	return m
end

local function plain(s: string): boolean
	return string.find(s, "\u{00B7}", 1, true) == nil and string.find(s, "\u{2022}", 1, true) == nil
end

return function(t: any)
	t.test("SOC-02 unit: zones from the players on the server, chain order, uniform pick", function()
		local a = { birch = true, amber = true }
		local b = { birch = true, amber = true, coral = true, pine = true }
		t.expect(table.concat(CometLogic.zones({ a, b }), ",")).toBe("birch,amber,coral,pine")
		t.expect(table.concat(CometLogic.zones({ a }), ",")).toBe("birch,amber")
		t.expect(#CometLogic.zones({})).toBe(0)
		t.expect(CometLogic.pick({}, Random.new(1))).toBe(nil)
		local counts: { [string]: number } = {}
		local rng = Random.new(5)
		local zones = CometLogic.zones({ a, b })
		for _ = 1, 8000 do
			local z = CometLogic.pick(zones, rng) :: string
			counts[z] = (counts[z] or 0) + 1
		end
		for _, z in zones do
			t.expect(math.abs(counts[z] - 2000) < 200).toBe(true)
		end
		-- every zone has a comet class with a table there
		for _, biome in Biomes.list do
			local cls = CometLogic.classFor(biome.id)
			t.expect(cls ~= nil).toBe(true)
			t.expect(pcall(IceLogic.classWeights, biome.id, cls)).toBe(true)
		end
	end)

	t.test("SOC-02 unit: a comet fades after 3 minutes unclaimed, never while reserved or cracked", function()
		t.expect(CometsConfig.FADE).toBe(180)
		t.expect(CometLogic.fades(0, 179.9, false, false)).toBe(false)
		t.expect(CometLogic.fades(0, 180, false, false)).toBe(true)
		t.expect(CometLogic.fades(0, 400, false, true)).toBe(false) -- reserved: waits
		t.expect(CometLogic.fades(0, 400, true, false)).toBe(false) -- cracked: claimed
		local rng = Random.new(3)
		for _ = 1, 2000 do
			local s = CometLogic.nextIn(rng)
			t.expect(s >= CometsConfig.EVERY[1] and s <= CometsConfig.EVERY[2] and s == math.floor(s)).toBe(true)
		end
	end)

	t.test("SOC-02 unit: plain announcement texts; the comet titles are live", function()
		for key, s in UiText.comet do
			t.expect(`{key}:{plain(s)}`).toBe(`{key}:true`)
		end
		t.expect(string.format(UiText.comet.landed, "Coral Tide")).toBe("A comet landed in Coral Tide!")
		t.expect(Titles.LIVE.comet).toBe(true)
	end)

	-- Rev 110: the comet's prize -----------------------------------------------------------------------

	t.test("SOC-02-AC2 rev 110 comet odds: one tier up, never below Rare, in every zone", function()
		t.expect(CometsConfig.SHIFT).toBe(1)
		t.expect(CometsConfig.FLOOR).toBe("rare")
		-- Birch Large: Uncommon 50, Rare 35, Epic 10, Legendary 1 (Mythic 0.2 has no Birch species)
		local w = IceLogic.cometWeights("birch", "large")
		t.expect(`{w.rare} {w.epic} {w.legendary} {w.mythic} {w.uncommon}`).toBe("50 35 10 nil nil")
		-- a Small comet (a zone without Large or Medium) is still at least Rare
		local small = IceLogic.cometWeights("birch", "small")
		t.expect(`{small.common} {small.uncommon} {small.rare} {small.epic}`).toBe("nil nil 135 10")
		for _, b in Biomes.list do
			local cls = CometLogic.classFor(b.id) :: string
			local cw = IceLogic.cometWeights(b.id, cls)
			for id, x in cw do
				t.expect(`{b.id} {id} {Rarities.byId[id].tier >= RARE and x > 0}`).toBe(`{b.id} {id} true`)
				-- the floor never needs the fallback: a tier >= Rare holds a species, rests or not
				t.expect(IceLogic.fitTier(b.id, cls, id, IceLogic.COMET_BELOW) ~= nil).toBe(true)
				t.expect(IceLogic.fitTier(b.id, cls, id, IceLogic.cometExcluded(RareLogic.ALL)) ~= nil).toBe(true)
			end
			local odds = IceLogic.cometOdds(b.id, cls)
			local total = 0
			for spId, p in odds do
				total += p
				t.expect(`{spId} {Rarities.byId[PetsConfig.byId[spId].rarity].tier >= RARE}`).toBe(`{spId} true`)
				t.expect(IceLogic.holds(cls, spId)).toBe(true)
			end
			t.expect(math.abs(total - 1) < 1e-9).toBe(true)
			-- about one tier above the same class's ordinary block (Amber and Coral move their Large
			-- Legendary weight to Epic: their Legendaries need a Titan)
			local up = meanTier(tierShares(odds)) - meanTier(tierShares(IceLogic.classOdds(b.id, cls)))
			t.expect(`{b.id} {up >= 0.8 and up <= 1.05}`).toBe(`{b.id} true`)
		end
	end)

	t.test("SOC-02-AC2 rev 110 comet roll: sampled tiers follow the comet odds; Starfall 1 in 10", function()
		for _, id in { "birch", "pine", "polar" } do
			local cls = CometLogic.classFor(id) :: string
			local want = tierShares(IceLogic.cometOdds(id, cls))
			local rng = Random.new(41)
			local n = 20000
			local got: { [string]: number } = {}
			local looks: { [string]: number } = {}
			for _ = 1, n do
				local roll = IceLogic.rollClass(id, cls, rng, nil, { comet = true })
				got[roll.rarity] = (got[roll.rarity] or 0) + 1
				looks[roll.va] = (looks[roll.va] or 0) + 1
				t.expect(Rarities.byId[roll.rarity].tier >= RARE).toBe(true)
			end
			for r, p in want do
				local share = (got[r] or 0) / n
				t.expect(`{id} {r} {math.abs(share - p) < 0.015}`).toBe(`{id} {r} true`)
			end
			-- Starfall 10 %; the usual variants share the other 90 % (Frost 1 in 10 of those)
			t.expect(math.abs((looks.starfall or 0) / n - 0.1) < 0.007).toBe(true)
			t.expect(math.abs((looks.frost or 0) / n - 0.09) < 0.007).toBe(true)
		end
		-- the weather's multiplier (Aurora Night x2) leaves Starfall at 1 in 10
		local rng = Random.new(9)
		local star = 0
		for _ = 1, 20000 do
			if IceLogic.rollClass("birch", "large", rng, nil, { comet = true, variantChance = 2 }).va == "starfall" then
				star += 1
			end
		end
		t.expect(math.abs(star / 20000 - 0.1) < 0.007).toBe(true)
		-- QA `comet <zone> starfall`: the forced roll is Starfall
		for _ = 1, 50 do
			t.expect(IceLogic.rollClass("amber", "large", rng, nil, { comet = true, starfall = true }).va)
				.toBe("starfall")
		end
	end)

	t.test("CNT-02-AC5 rev 110 Starfall is comet-only: never in an ordinary roll; rev 122 earns as Normal", function()
		t.expect(#Economy.COMET_VARIANTS).toBe(1)
		local sf = Economy.COMET_VARIANTS[1]
		t.expect(`{sf.id} {sf.chance}`).toBe("starfall 0.1")
		t.expect(Economy.VARIANT_IDS.starfall).toBe(true)
		local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
		local species = { rarity = "epic", biome = "pine" }
		t.expect(EconomyLogic.petIncome({ sp = "x", sz = 1, va = "starfall", stars = 2, sk = 7 }, species))
			.toBe(EconomyLogic.petIncome({ sp = "x", sz = 1, va = "normal", stars = 2, sk = 7 }, species))
		for _, v in Economy.VARIANTS do
			t.expect(v.id ~= "starfall").toBe(true)
		end
		local rng = Random.new(2)
		for _ = 1, 50000 do
			t.expect(IceLogic.rollVariant(rng, 2) ~= "starfall").toBe(true)
		end
		for _ = 1, 5000 do
			t.expect(IceLogic.rollClass("forge", "titan", rng).va ~= "starfall").toBe(true)
		end
		-- fixed rolls (Core Ice, QA) stay Normal
		t.expect(IceLogic.fixed(PetsConfig.list[1].id).va).toBe("normal")
	end)

	t.test("SOC-02-AC2 rev 110 rests: a comet obeys them; all resting gives Rare or Epic", function()
		for _, b in Biomes.list do
			local cls = CometLogic.classFor(b.id) :: string
			local rng = Random.new(17)
			local rare, n = 0, 8000
			-- by day and in clear weather: night and Aurora species give way, never below Rare
			local day = SpeciesConditions.context(0, nil, "clear")
			for _ = 1, n do
				local roll = IceLogic.rollClass(b.id, cls, rng, nil, { comet = true, resting = RareLogic.ALL })
				roll = SpeciesConditions.apply(roll, b.id, cls, rng, day, IceLogic.cometExcluded(RareLogic.ALL))
				local tier = Rarities.byId[roll.rarity].tier
				t.expect(`{b.id} {roll.rarity} {tier >= RARE and not RareLogic.isRare(roll.rarity)}`)
					.toBe(`{b.id} {roll.rarity} true`)
				if roll.rarity == "rare" then
					rare += 1
				end
			end
			-- Large: Rare 50 / Epic 35 of the open weights = 58.8 / 41.2
			t.expect(`{b.id} {math.abs(rare / n - 50 / 85) < 0.02}`).toBe(`{b.id} true`)
		end
		-- only Legendary resting: a Pine comet can still be Mythic, never Legendary
		local rng = Random.new(23)
		local resting = { legendary = true }
		local mythic = 0
		for _ = 1, 20000 do
			local roll = IceLogic.rollClass("pine", "large", rng, nil, { comet = true, resting = resting })
			t.expect(roll.rarity ~= "legendary").toBe(true)
			if roll.rarity == "mythic" then
				mythic += 1
			end
		end
		t.expect(mythic > 0).toBe(true)
	end)

	t.test("SOC-02-AC2 rev 110 the Bestiary shows the comet odds and Starfall's source", function()
		-- a Birch species of each tier a Large block holds, found, at L1 and L4
		local byTier: { [string]: any } = {}
		for _, sp in PetsConfig.list do
			if sp.biome == "birch" and not byTier[sp.rarity] and IceLogic.holds("large", sp.id) then
				byTier[sp.rarity] = sp
			end
		end
		local comets = AlbumLogic.cometChanceTable("birch")
		local sum = 0
		for _, c in comets do
			sum += c.h
		end
		t.expect(sum).toBe(AlbumLogic.SCALE)
		for _, tier in { "common", "uncommon", "rare", "legendary" } do
			local sp = byTier[tier]
			local album = { [sp.id] = { d = true, v = {} } }
			local e1 = AlbumLogic.entry(album, sp.number, 1)
			local e4 = AlbumLogic.entry(album, sp.number, 4)
			if Rarities.byId[tier].tier < RARE then
				t.expect(`{tier} {#e1.chance} {#e4.chance}`).toBe(`{tier} 1 1`)
			else
				local c = e1.chance[2]
				t.expect(`{tier} {c.comet} {c.h} {c.h > 0}`).toBe(`{tier} true {comets[sp.id].h} true`)
				local line1 = AlbumLogic.chanceLine(c)
				t.expect(line1).toBe(
					string.format("%s of comets in Birch Backwater", AlbumLogic.formatPct(c.h))
						.. (if tier == "legendary" then ", " .. RareLogic.restText("legendary") else "")
				)
				local line4 = AlbumLogic.chanceLine(e4.chance[2])
				t.expect(line4).toBe(line1 .. ", Starfall 10.00%")
			end
		end
		-- the Starfall swatch: no chance in new blocks, its label is its source
		local items = AlbumLogic.variantsOf({ [byTier.rare.id] = { d = true, v = {} } }, byTier.rare.id)
		local at = table.find(AlbumLogic.LOOKS, "starfall") :: number
		local item = items[at]
		t.expect(`{item.id} {item.h} {item.comet}`).toBe("nil 0 true")
		-- rev 147: Starfall is the fifth look; the Great Ice-only Radiant follows it
		t.expect(`{at} {AlbumLogic.LOOKS[#AlbumLogic.LOOKS]}`).toBe("5 radiant")
		t.expect(AlbumLogic.lookLabel("starfall", 0)).toBe("Comets")
		t.expect(AlbumLogic.lookLabel("frost", 1000)).toBe("10.00%")
		for _, key in { "cometChance", "starfallChance", "cometSource" } do
			t.expect(`{key} {plain(UiText.bestiary[key])}`).toBe(`{key} true`)
		end
	end)

	t.test("CNT-02-AC5 rev 110 Starfall: a look like the others, counted in titles and the album", function()
		local sf = Variants.byId.starfall
		-- rev 147: the fifth look (Radiant, Great Ice only, is the sixth)
		t.expect(sf ~= nil and sf.order == 5 and Variants.ids[5] == "starfall").toBe(true)
		t.expect(sf.sparkle ~= nil and sf.rate > 0 and sf.rate <= Variants.byId.crystal.rate).toBe(true)
		t.expect(sf.highlight ~= nil).toBe(true) -- two-tone: the swatch draws a gradient like golden
		local function far(a: Color3, b: Color3): number
			return math.sqrt((a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2) * 255
		end
		for _, id in Variants.ids do
			if id ~= "starfall" then
				local v = Variants.byId[id]
				t.expect(`{id} ice {far(sf.ice, v.ice) >= 15}`).toBe(`{id} ice true`)
				if v.swatch then
					t.expect(`{id} swatch {far(sf.swatch, v.swatch) >= 60}`).toBe(`{id} swatch true`)
				end
			end
		end
		-- a mid grey pet turns night blue, a pale one starlight (the pattern survives as two tones)
		local dark = PetBuilder.variantColor(Color3.fromRGB(90, 90, 90), "starfall")
		local pale = PetBuilder.variantColor(Color3.fromRGB(230, 230, 230), "starfall")
		t.expect(dark.B > dark.R + 0.1 and pale.R > dark.R + 0.3).toBe(true)
		t.expect(UiText.collection.variants.starfall).toBe("Starfall")
		t.expect(UiText.bestiary.looks.starfall).toBe("Starfall")
		-- titles count it (stats.byVariant) and Starstruck asks for one
		local stats: { [string]: any } = {}
		TitleLogic.countCatch(stats, "rare", "starfall", nil)
		t.expect(stats.byVariant.starfall).toBe(1)
		local title = Titles.byId.starstruck
		t.expect(`{title.kind} {title.rule.key} {title.needs} {title.name}`).toBe("variant starfall comet Starstruck")
	end)

	t.test("SOC-02-AC3 rev 110 fall: one shared path, it lands at the impact time, shake only near", function()
		t.expect(CometsConfig.FALL >= 2 and CometsConfig.FALL <= 3).toBe(true)
		local to = Vector3.new(100, 20, -300)
		local rng = Random.new(4)
		local sky = CometsConfig.SKY
		for _ = 1, 2000 do
			local from = CometFallLogic.skyPoint(to, rng)
			t.expect(math.abs(from.Y - to.Y - sky.height) < 1e-3).toBe(true)
			local reach = Vector2.new(from.X - to.X, from.Z - to.Z).Magnitude
			t.expect(reach >= sky.reach[1] - 1e-3 and reach <= sky.reach[2] + 1e-3).toBe(true)
		end
		local from = to + Vector3.new(250, sky.height, 0)
		local at = 1000
		t.expect(CometFallLogic.progress(at - CometsConfig.FALL - 5, at)).toBe(0)
		t.expect(CometFallLogic.progress(at - CometsConfig.FALL, at)).toBe(0)
		t.expect(CometFallLogic.progress(at, at)).toBe(1)
		t.expect(CometFallLogic.progress(at + 3, at)).toBe(1)
		t.expect(CometFallLogic.position(from, to, 0)).toBe(from)
		t.expect(CometFallLogic.position(from, to, 1)).toBe(to)
		local lastY, lastStep = math.huge, 0
		for i = 0, 20 do
			local p =
				CometFallLogic.position(from, to, CometFallLogic.progress(at - CometsConfig.FALL * (1 - i / 20), at))
			t.expect(p.Y <= lastY + 1e-3).toBe(true)
			if i > 0 then
				local step = lastY - p.Y
				t.expect(step >= lastStep - 1e-3).toBe(true) -- it speeds up
				lastStep = step
			end
			lastY = p.Y
		end
		-- the shake: near only, short, none with Reduced Motion
		local S = CometFallLogic.SHAKE
		t.expect(CometFallLogic.shake(0, 0, true)).toBe(0)
		t.expect(CometFallLogic.shake(S.radius, 0, false)).toBe(0)
		t.expect(CometFallLogic.shake(10, S.seconds, false)).toBe(0)
		t.expect(CometFallLogic.shake(10, -0.1, false)).toBe(0)
		t.expect(CometFallLogic.shake(0 / 0, 0, false)).toBe(0)
		t.expect(CometFallLogic.shake(10, 0, false) > CometFallLogic.shake(80, 0, false)).toBe(true)
		t.expect(CometFallLogic.shake(10, 0, false) > CometFallLogic.shake(10, 0.3, false)).toBe(true)
		t.expect(S.seconds <= 0.6 and S.amp <= 0.5).toBe(true)
		local x, y, r = CometFallLogic.offset(0.2, 0)
		t.expect(`{x} {y} {r}`).toBe("0 0 0")
		-- Low effects: no head sparks, fewer chunks and smoke; never more than 60 particles in a burst
		local hi, lo = CometFallLogic.counts(false), CometFallLogic.counts(true)
		t.expect(lo.sparks).toBe(0)
		t.expect(lo.debris < hi.debris and lo.smoke < hi.smoke).toBe(true)
		t.expect(hi.debris + hi.smoke <= 60).toBe(true)
	end)

	t.test("SOC-02-AC3 impact cleanup follows server time even on late frames", function()
		local deadline = CometFallLogic.clearDelay(100, 100)
		t.expect(deadline >= 2 and deadline < 3).toBe(true)
		for _, late in { 0.02, 0.086, 0.25, 1 } do
			local waitFor = CometFallLogic.clearDelay(100 + late, 100)
			t.expect(math.abs(late + waitFor - deadline) < 1e-6).toBe(true)
		end
		t.expect(CometFallLogic.clearDelay(104, 100)).toBe(0)
	end)

	t.test("SOC-02-AC3 unit (closing fix 2026-12-10): the shockwave is a square frame of 4 bars that butt", function()
		local R = CometFallLogic.FX.ring
		local EPS = 1e-4 -- Vector3 and CFrame hold float32 components
		t.expect(R.from < R.to and R.wall[1] < R.wall[2] and R.wall[2] < R.to / 4).toBe(true)
		-- a bar's footprint on the ground (x0, x1, z0, z1)
		local function box(bar: any): { number }
			local c, s = bar.offset.Position, bar.size
			return { c.X - s.X / 2, c.X + s.X / 2, c.Z - s.Z / 2, c.Z + s.Z / 2 }
		end
		-- at the start, at the end and at points between (the tween runs Size and CFrame on one alpha)
		for _, k in { 0, 0.3, 0.75, 1 } do
			local side = R.from + (R.to - R.from) * k
			local wall = R.wall[1] + (R.wall[2] - R.wall[1]) * k
			local bars = CometFallLogic.ringBars(side, wall, R.thick)
			t.expect(#bars).toBe(4)
			local area = 0
			local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
			for i, bar in bars do
				local b = box(bar)
				t.expect(math.abs(bar.size.Y - R.thick) < EPS and math.abs(bar.offset.Position.Y) < EPS).toBe(true)
				area += (b[2] - b[1]) * (b[4] - b[3])
				x0, x1, z0, z1 = math.min(x0, b[1]), math.max(x1, b[2]), math.min(z0, b[3]), math.max(z1, b[4])
				for j = i + 1, 4 do
					local o = box(bars[j])
					local w = math.min(b[2], o[2]) - math.max(b[1], o[1])
					local d = math.min(b[4], o[4]) - math.max(b[3], o[3])
					t.expect(`{i}-{j} overlap {w > EPS and d > EPS}`).toBe(`{i}-{j} overlap false`)
				end
			end
			-- the outer square is the frame's size, the bars cover exactly the band (no gap at a corner)
			t.expect(math.abs((x1 - x0) - side) < EPS and math.abs((z1 - z0) - side) < EPS).toBe(true)
			t.expect(math.abs(area - (side * side - (side - 2 * wall) ^ 2)) < 1e-2).toBe(true)
		end
		-- linear in size and wall: the halfway frame is the average of the start and end frames
		local a = CometFallLogic.ringBars(R.from, R.wall[1], R.thick)
		local b = CometFallLogic.ringBars(R.to, R.wall[2], R.thick)
		local m = CometFallLogic.ringBars((R.from + R.to) / 2, (R.wall[1] + R.wall[2]) / 2, R.thick)
		for i = 1, 4 do
			t.expect((m[i].size - a[i].size:Lerp(b[i].size, 0.5)).Magnitude < EPS).toBe(true)
			local mid = a[i].offset.Position:Lerp(b[i].offset.Position, 0.5)
			t.expect((m[i].offset.Position - mid).Magnitude < EPS).toBe(true)
		end
		-- the head and flash turn: corner first (no face points along the turn's axis)
		local cf = CometFallLogic.CORNER
		for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
			t.expect(math.abs(v.Y) < 0.99 and math.abs(v.Z) < 0.99).toBe(true)
		end
	end)

	-- Engine ------------------------------------------------------------------------------------------

	t.test("SOC-02-AC1 engine: one comet in an unlocked zone, one announcement, reserve, 3 min fade", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local S = ServerScriptService.Server.Systems
		local Comets = require(S.Comets) :: any
		local Ice = require(S.Ice) :: any
		local PlayerData = require(ServerScriptService.Server.Data.PlayerData) :: any
		if Comets.current() then
			t.skip("a comet is out; run again after it ends")
		end
		local before = #Comets.sent()
		local block, why = Comets.land(nil, { instant = true }) -- rev 110: no fall in this test
		t.expect(why).toBe(nil)
		local ok, err = pcall(function()
			-- The landing pool is the union of all players' zones.
			t.expect(block.kind).toBe("comet")
			t.expect(block.owner).toBe(nil)
			local n = 0
			for _, b in Ice.all() do
				if b.kind == "comet" then
					n += 1
				end
			end
			t.expect(n).toBe(1)
			local again, whyAgain = Comets.land(nil, { instant = true })
			t.expect(again).toBe(nil)
			t.expect(whyAgain).toBe("a comet is out")
			-- one announcement per landing; spec rev 158: sent only to the players who have the comet's zone
			local sent = Comets.sent()
			t.expect(#sent - before == 1 or #sent == 10).toBe(true)
			t.expect(sent[#sent].state).toBe("landed")
			t.expect(sent[#sent].zone).toBe(block.biome)
			local to = sent[#sent].sentTo
			local claimant: Player? = nil
			for _, other in Players:GetPlayers() do
				local has = PlayerData.get(other) and PlayerData.get(other).zones[block.biome] == true
				t.expect(`{other.Name}:{table.find(to, other.UserId) ~= nil}`).toBe(`{other.Name}:{has == true}`)
				if has and (not claimant or other == p) then
					claimant = other
				end
			end
			assert(claimant, "no player has the comet zone")
			-- a reserved comet does not fade (R5 reservation: what the first valid trace sets)
			local landed = block.cometLandedAt
			t.expect(Ice.expired(block, landed + CometsConfig.FADE - 0.01)).toBe(false)
			t.expect(Ice.expired(block, landed + CometsConfig.FADE)).toBe(true)
			block.reservedBy = claimant
			t.expect(Ice.expired(block, landed + CometsConfig.FADE + 1)).toBe(false)
			Comets.step(landed + CometsConfig.FADE + 1)
			t.expect(Ice.get(block.id)).toBe(block)
			-- released unclaimed: it fades, with one announcement
			block.reservedBy = nil
			-- A second client cannot reserve a released comet between one-second sweeps.
			block.cometLandedAt = os.clock() - CometsConfig.FADE
			local joined, reason = Ice.handlers.begin(claimant, block.id, 1, 1, nil)
			t.expect(joined).toBe(false)
			t.expect(reason).toBe("stale")
			t.expect(block.reservedBy).toBe(nil)
			Comets.step(os.clock())
			t.expect(Ice.get(block.id)).toBe(nil)
			t.expect(Comets.current()).toBe(nil)
			local after = Comets.sent()
			t.expect(after[#after].state).toBe("faded")
		end)
		if Ice.get(block.id) then
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)

	t.test("SOC-02 engine: a comet grant pays `Comet`, counts stats.comets, logs CometClaimed, Stargazer", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local S = ServerScriptService.Server.Systems
		local Rewards = require(S.Rewards) :: any
		local Pets = require(S.Pets) :: any
		local PlayerData = require(ServerScriptService.Server.Data.PlayerData) :: any
		local Analytics = require(ServerScriptService.Server.Analytics) :: any
		t.expect(Analytics.SOURCES.Comet).toBe(true)
		t.expect(Analytics.CUSTOM.CometClaimed).toBe(true)
		if not Pets.hasRoom(p) then
			t.skip("the test player's collection is full")
		end
		local profile = PlayerData.get(p)
		local comets = profile.stats.comets
		local restore = require(script.Parent.QaRewards).begin(p)
		local events: { string } = {}
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function(_p: Player, flow: string, _c: string, _a: number, _b: number, kind: string)
				table.insert(events, `{flow}:{kind}`)
			end,
			custom = function(_p: Player, name: string, _v: number, fields: any)
				table.insert(events, name)
				if name == "CometClaimed" and type(fields) == "table" then
					table.insert(events, `variant:{tostring(fields.CustomField03)}`)
				end
			end,
		})
		local ok, err = pcall(function()
			-- rev 110: a comet's own roll, forced Starfall (QA `comet <zone> starfall`)
			local roll = IceLogic.rollClass("birch", "large", Random.new(11), 0, { comet = true, starfall = true })
			-- Grant a new variant of a known species. A deferred discovery
			-- could otherwise open Heartwood and send a real toast at 106/107.
			profile.album = { [roll.sp] = { d = true, v = { base = true } } }
			local prize = Rewards.create(p, roll, "comet")
			local granted = Rewards.grant(prize)
			t.expect(granted).toBe(true)
			task.wait(0.2) -- the grant hooks run in their own threads
			t.expect(profile.stats.comets).toBe(comets + 1)
			t.expect(table.find(events, "source:Comet") ~= nil).toBe(true)
			t.expect(table.find(events, "CometClaimed") ~= nil).toBe(true)
			t.expect(table.find(events, "variant:starfall") ~= nil).toBe(true) -- rev 110: the variant field
			t.expect(profile.titles.owned.stargazer ~= nil).toBe(true) -- "Claim a comet." (R23)
			t.expect(profile.titles.owned.starstruck ~= nil).toBe(true) -- rev 110: "Catch a Starfall pet."
			t.expect((profile.stats.byVariant or {}).starfall ~= nil).toBe(true)
			t.expect(profile.album[roll.sp].v.starfall).toBe(true) -- the Bestiary swatch is caught
		end)
		Analytics.setBackend(nil)
		restore()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("SOC-02-AC3 engine rev 110: it falls first; the block appears only at the impact", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local S = ServerScriptService.Server.Systems
		local Comets = require(S.Comets) :: any
		local Ice = require(S.Ice) :: any
		local Workspace = game:GetService("Workspace")
		if Comets.current() then
			t.skip("a comet is out; run again after it ends")
		end
		local function cometBlocks(): number
			local n = 0
			for _, b in Ice.all() do
				if b.kind == "comet" then
					n += 1
				end
			end
			return n
		end
		local hold, why = Comets.land(nil, { starfall = true })
		t.expect(why).toBe(nil)
		local sent = Comets.sent()
		local fall = sent[#sent]
		-- every client gets the same path and the server time of the impact
		t.expect(fall.state).toBe("falling")
		t.expect(typeof(fall.from) == "Vector3" and typeof(fall.to) == "Vector3").toBe(true)
		t.expect(math.abs(fall.at - (Workspace:GetServerTimeNow() + CometsConfig.FALL)) < 0.5).toBe(true)
		t.expect((fall.to - hold.cf.Position).Magnitude < 0.01).toBe(true)
		-- nothing to trace or reserve while it falls
		t.expect(Comets.current().falling).toBe(true)
		t.expect(cometBlocks()).toBe(0)
		local again = Comets.land(nil)
		t.expect(again).toBe(nil)
		task.wait(CometsConfig.FALL + 0.3)
		local now = Comets.current()
		t.expect(now ~= nil and now.falling == nil).toBe(true)
		t.expect(cometBlocks()).toBe(1)
		t.expect(now.variant).toBe("starfall")
		t.expect(Rarities.byId[now.rarity].tier >= RARE).toBe(true)
		local after = Comets.sent()
		t.expect(after[#after].state).toBe("landed")
		local block = Ice.get(now.id)
		t.expect((block.part.Position - fall.to).Magnitude < block.part.Size.Y).toBe(true)
		t.expect(block.part:GetAttribute("Variant")).toBe("starfall") -- the ice tint shows it (R2)
		Ice.remove(block)
		Comets.step(os.clock())
		t.expect(Comets.current()).toBe(nil)
	end)
end
