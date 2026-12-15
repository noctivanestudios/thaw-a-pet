--!strict
-- ZON-04 (GAME_SPEC R25, R33): the prize roll with species conditions (Logic/SpeciesConditions).
-- Pure, runs offline: `lune run tools/sim/run_specs.luau Conditions.spec`.
--
-- AC2: 10000 prizes per block class of Pine by day and at night and of Polar in Clear Skies and in
-- Aurora Night (seeded Random): no night species by day and no Aurora species outside Aurora Night;
-- when every condition holds the roll is IceLogic.rollClass's own, draw for draw, and each
-- conditioned species comes at its normal share (+/- 15 % relative of the spawn tables'
-- IceLogic.classOdds); by day a failed species gives way inside its tier; a roll is fixed once made
-- (the block keeps it); a QA block (IceLogic.fixed) holds its species at any time (rev 151: no Embers).
-- Plus: no zone, class and context leaves a roll without an eligible species; the context reads
-- night from the day cycle the weather slots use; runner eyes glow from half dark.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local WeatherData = require(Shared.Config.WeatherData) :: any
local DayNightData = require(Shared.Config.DayNightData) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any

local N = 10000
local TOLERANCE = 0.15

local DAY = { night = false, weather = "clear" }
local NIGHT = { night = true, weather = "clear" }
local CLEAR_NIGHT = { night = true, weather = "clear" }
local AURORA = { night = true, weather = "aurora" }

-- The classes that spawn in a zone (a class with no tier there has no table: classWeights asserts).
local function classesOf(biomeId: string): { string }
	local out = {}
	for _, cls in IceClasses.list do
		if cls.spawnWeight > 0 and pcall(IceLogic.classWeights, biomeId, cls.id) then
			table.insert(out, cls.id)
		end
	end
	return out
end

type Tally = { counts: { [string]: number }, expected: { [string]: number }, same: boolean }

-- N rolls per class of a zone in `ctx`; when `compare`, the same seed through IceLogic.rollClass must
-- give the same rolls. `expected` sums each species' IceLogic.classOdds share x N over the classes.
local function tally(biomeId: string, ctx: any, seed: number, compare: boolean): Tally
	local counts: { [string]: number } = {}
	local expected: { [string]: number } = {}
	local same = true
	for ci, cls in classesOf(biomeId) do
		local rng = Random.new(seed + ci)
		local ref = Random.new(seed + ci)
		for _ = 1, N do
			local roll = SpeciesConditions.rollClass(biomeId, cls, rng, ctx)
			counts[roll.sp] = (counts[roll.sp] or 0) + 1
			if compare then
				local plain = IceLogic.rollClass(biomeId, cls, ref)
				if plain.sp ~= roll.sp or plain.sz ~= roll.sz or plain.va ~= roll.va or plain.rarity ~= roll.rarity then
					same = false
				end
			end
		end
		for id, p in IceLogic.classOdds(biomeId, cls) do
			expected[id] = (expected[id] or 0) + p * N
		end
	end
	return { counts = counts, expected = expected, same = same }
end

local function within(have: number, want: number): boolean
	return want > 0 and math.abs(have - want) <= TOLERANCE * want
end

return function(t: any)
	t.test("ZON-04-AC2 Pine: no night species by day; at night the normal roll and share", function()
		local night = { "pine_bat", "night_moth", "moon_owl", "midnight_puma", "will_o_wisp" } -- rev 148: + the wisp
		local day = tally("pine", DAY, 4100, false)
		for _, id in night do
			t.expect(`{id} by day:{day.counts[id] or 0}`).toBe(`{id} by day:0`)
		end
		local dark = tally("pine", NIGHT, 4200, true)
		t.expect(dark.same).toBe(true)
		for _, id in night do
			local have, want = dark.counts[id] or 0, dark.expected[id] or 0
			t.expect(`{id} at night {have} vs {math.floor(want)}:{within(have, want)}`)
				.toBe(`{id} at night {have} vs {math.floor(want)}:true`)
		end
		-- by day the other species of the same tiers take the share (Pine keeps every tier for every
		-- class): the rarity mix is the night's, within the tolerance
		local function tiers(tl: Tally): { [string]: number }
			local out: { [string]: number } = {}
			for id, n in tl.counts do
				local r = PetsConfig.byId[id].rarity
				out[r] = (out[r] or 0) + n
			end
			return out
		end
		local dayTiers, nightTiers = tiers(day), tiers(dark)
		for r, n in nightTiers do
			if n >= 400 then
				t.expect(`{r}:{within(dayTiers[r] or 0, n)}`).toBe(`{r}:true`)
			end
		end
	end)

	t.test("ZON-04-AC2 Polar: Aurora species only in Aurora Night, there at their normal share", function()
		local aurora = { "aurora_reindeer", "starlight_moth" }
		for _, ctx in { DAY, CLEAR_NIGHT, { night = false, weather = "snowfall" } } do
			local clear = tally("polar", ctx, 7100, false)
			for _, id in aurora do
				t.expect(`{id} in {ctx.weather}:{clear.counts[id] or 0}`).toBe(`{id} in {ctx.weather}:0`)
			end
		end
		local lit = tally("polar", AURORA, 7200, true)
		t.expect(lit.same).toBe(true)
		-- every species (both Aurora ones included) is the plain roll here; the share check needs
		-- enough rolls to be meaningful: Starlight Moth comes only from Titan and Core blocks, so its
		-- share is checked on 4 more seeds' worth of those classes
		local have, want = lit.counts.aurora_reindeer or 0, lit.expected.aurora_reindeer or 0
		t.expect(`reindeer {have} vs {math.floor(want)}:{within(have, want)}`)
			.toBe(`reindeer {have} vs {math.floor(want)}:true`)
		local moth, mothWant = 0, 0
		for k = 1, 5 do
			for _, cls in { "titan", "core" } do
				local rng = Random.new(7300 + k * 10 + #cls)
				for _ = 1, N do
					if SpeciesConditions.rollClass("polar", cls, rng, AURORA).sp == "starlight_moth" then
						moth += 1
					end
				end
				mothWant += (IceLogic.classOdds("polar", cls).starlight_moth or 0) * N
			end
		end
		t.expect(`moth {moth} vs {math.floor(mothWant)}:{within(moth, mothWant)}`)
			.toBe(`moth {moth} vs {math.floor(mothWant)}:true`)
	end)

	t.test("ZON-04-AC2 a failed species gives way in its tier, else to the nearest tier", function()
		local rng = Random.new(99)
		for _ = 1, 2000 do
			for _, cls in classesOf("pine") do
				local roll = IceLogic.rollClass("pine", cls, rng)
				local copy = table.clone(roll)
				SpeciesConditions.apply(copy, "pine", cls, rng, DAY)
				local sp = PetsConfig.byId[copy.sp]
				t.expect(sp.conditions == nil and copy.rarity == roll.rarity and IceLogic.holds(cls, copy.sp))
					.toBe(true)
				t.expect(copy.sz == roll.sz and copy.va == roll.va and copy.cls == roll.cls).toBe(true)
			end
		end
		-- the release catalogue never needs the tier fallback: wherever a class holds a tier, an
		-- unconditioned species of it is there too (Polar Large Mythic: the Ice Wyvern)
		for _, b in Biomes.list do
			for _, cls in classesOf(b.id) do
				for rarity in IceLogic.classWeights(b.id, cls) do
					local plain = IceLogic.fitTier(b.id, cls, rarity)
					for _, ctx in { DAY, CLEAR_NIGHT } do
						local fit = SpeciesConditions.fitTier(b.id, cls, rarity, ctx)
						t.expect(`{b.id}/{cls}/{rarity}:{fit}`).toBe(`{b.id}/{cls}/{rarity}:{plain}`)
					end
				end
			end
		end
		-- fixture: with the Wyvern night-only too, Polar Large Mythic holds no eligible species by day;
		-- the block gives the nearest tier, on the tie the more common one (Legendary), as
		-- IceLogic.fitTier does, and the roll moves there
		local wyvern = PetsConfig.byId.ice_wyvern
		local saved = wyvern.conditions
		wyvern.conditions = { time = "night" }
		local ok, err = pcall(function()
			t.expect(SpeciesConditions.fitTier("polar", "large", "mythic", DAY)).toBe("legendary")
			t.expect(SpeciesConditions.fitTier("polar", "large", "mythic", AURORA)).toBe("mythic")
			local moved = SpeciesConditions.apply(
				{ sp = "ice_wyvern", rarity = "mythic", sz = 1.5, va = "normal", cls = "large" },
				"polar",
				"large",
				Random.new(3),
				DAY
			)
			t.expect(moved.rarity).toBe("legendary")
			t.expect(PetsConfig.byId[moved.sp].rarity).toBe("legendary")
			t.expect(moved.sz).toBe(1.5)
		end)
		wyvern.conditions = saved
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ZON-04-AC2 no zone, class or context leaves a tier without an eligible species", function()
		local contexts = {}
		for _, w in WeatherData.list do
			table.insert(contexts, { night = false, weather = w.id })
			table.insert(contexts, { night = true, weather = w.id })
		end
		for _, b in Biomes.list do
			for _, cls in classesOf(b.id) do
				for rarity in IceLogic.classWeights(b.id, cls) do
					for _, ctx in contexts do
						local fit = SpeciesConditions.fitTier(b.id, cls, rarity, ctx)
						t.expect(`{b.id}/{cls}/{rarity}/{ctx.weather}/{ctx.night}:{fit ~= nil}`)
							.toBe(`{b.id}/{cls}/{rarity}/{ctx.weather}/{ctx.night}:true`)
					end
				end
			end
		end
	end)

	t.test("ZON-04-AC2 a roll is fixed once made; a fixed (QA) roll holds any time", function()
		-- the roll is made once, when the block spawns (Systems/Ice keeps block.roll and a re-frozen
		-- block its prize, R2/R20); a later dawn or weather change reads nothing back
		local rng = Random.new(5)
		local roll
		repeat
			roll = SpeciesConditions.rollClass("pine", "small", rng, NIGHT)
		until roll.sp == "pine_bat"
		local before = table.clone(roll)
		t.expect(SpeciesConditions.holds(PetsConfig.byId[roll.sp], DAY)).toBe(false)
		t.expect(roll.sp == before.sp and roll.rarity == before.rarity).toBe(true)
		-- a fixed roll (IceLogic.fixed, QA blocks) never passes the condition filter; rev 151 (owner:
		-- Embers removed): no Ember pool exists, conditioned species come only under their condition
		t.expect((AlbumLogic :: any).emberPool).toBe(nil)
		for _, id in { "pine_bat", "midnight_puma", "aurora_reindeer", "starlight_moth" } do
			local fixed = IceLogic.fixed(id)
			t.expect(fixed.sp).toBe(id)
		end
	end)

	t.test("ZON-04 context: night is the cycle's night part; eyes glow from half dark", function()
		local epoch = 1000
		t.expect(SpeciesConditions.context(epoch + 10, epoch, "clear").night).toBe(false)
		t.expect(SpeciesConditions.context(epoch + DayNightData.DAY - 0.01, epoch, "clear").night).toBe(false)
		t.expect(SpeciesConditions.context(epoch + DayNightData.DAY, epoch, "clear").night).toBe(true)
		t.expect(SpeciesConditions.context(epoch + DayNightData.CYCLE - 1, epoch, "aurora").night).toBe(true)
		t.expect(SpeciesConditions.context(epoch + DayNightData.CYCLE + 1, epoch, nil).night).toBe(false)
		-- no clock yet: day, no weather
		local none = SpeciesConditions.context(50, nil, nil)
		t.expect(none.night == false and none.weather == "").toBe(true)
		t.expect(SpeciesConditions.holds(PetsConfig.byId.pine_bat, none)).toBe(false)
		t.expect(SpeciesConditions.holds(PetsConfig.byId.striped_skunk, none)).toBe(true)
		-- deep night glows, midday does not, and the switch sits inside dusk and dawn
		t.expect(SpeciesConditions.eyesGlow(SpeciesConditions.darkness(epoch + DayNightData.DAY + 300, epoch)))
			.toBe(true)
		t.expect(SpeciesConditions.eyesGlow(SpeciesConditions.darkness(epoch + 600, epoch))).toBe(false)
		t.expect(SpeciesConditions.eyesGlow(SpeciesConditions.darkness(epoch, nil))).toBe(false)
		-- the helpers the notes and the Bestiary read
		t.expect(SpeciesConditions.nightOnly(PetsConfig.byId.moon_owl)).toBe(true)
		t.expect(SpeciesConditions.nightOnly(PetsConfig.byId.aurora_reindeer)).toBe(false)
		t.expect(SpeciesConditions.conditioned(PetsConfig.byId.aurora_reindeer)).toBe(true)
		t.expect(SpeciesConditions.conditioned(PetsConfig.byId.nightveil_kitsune)).toBe(false)
	end)

	-- Studio 2026-12-05 (main 14678a3): NightEyesController looked for a part named "Eye" only, so one
	-- eye of each runner glowed; the builder names the second one "Eye2". Every eye part glows now.
	t.test("ZON-04 night eyes: every eye part of a runner glows, never its rim or shine", function()
		t.expect(SpeciesConditions.isEyePart("Eye")).toBe(true)
		t.expect(SpeciesConditions.isEyePart("Eye2")).toBe(true)
		t.expect(SpeciesConditions.isEyePart("Eye12")).toBe(true)
		for _, other in
			{ "EyeRim", "EyeRim2", "EyeShine", "EyeBall", "EyeStalk", "EyePatch", "EyeBump", "Eyes", "BigEye" }
		do
			t.expect(`{other} {SpeciesConditions.isEyePart(other)}`).toBe(`{other} false`)
		end
		local PetBuilder = require(Shared.PetBuilder) :: any
		local checked = 0
		for id in PetsConfig.CONDITIONS do
			local m = PetBuilder.build(id, "normal")
			local eyes, named = 0, 0
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					if SpeciesConditions.isEyePart(d.Name) then
						eyes += 1
					end
					if d.Name == "Eye" then
						named += 1
					end
				end
			end
			-- two eyes on every night and Aurora runner, both lit (the old rule found one); the Grotto's
			-- Glimmeye (spec rev 145) is one big eye, its iris lit
			local want = if PetsConfig.byId[id].p.eye then 1 else 2
			t.expect(`{id} {eyes}`).toBe(`{id} {want}`)
			t.expect(`{id} old rule {named}`).toBe(`{id} old rule 1`)
			m:Destroy()
			checked += 1
		end
		t.expect(checked).toBe(12) -- rev 148: + Will-o'-Wisp (night) and the four inner-part species
	end)

	-- BST-00-AC4 (R25): four Radiant Scar species require an explicit Heartwood context.
	-- With area "inner" and all other conditions met, preserve IceLogic.rollClass's draw.
	t.test('BST-00-AC4 area species: only where the context names their part; never from area ""', function()
		local INNER = { "radiant_sentinel", "gildhorn_stag", "lumenbark_bear", "wandering_bellshrine" }
		local scar = PetsConfig.byId.radiant_sentinel.biome
		for _, id in INNER do
			local sp = PetsConfig.byId[id]
			t.expect(`{id} {sp.biome} {SpeciesConditions.areaOf(sp)}`).toBe(`{id} {scar} inner`)
			t.expect(SpeciesConditions.conditioned(sp)).toBe(true)
			t.expect(SpeciesConditions.nightOnly(sp)).toBe(false)
			for _, ctx in { DAY, NIGHT, AURORA, { night = true, weather = "aurora", area = "" } } do
				t.expect(`{id} {ctx.weather} {ctx.night}:{SpeciesConditions.holds(sp, ctx)}`)
					.toBe(`{id} {ctx.weather} {ctx.night}:false`)
			end
			t.expect(SpeciesConditions.holds(sp, { night = false, weather = "clear", area = "inner" })).toBe(true)
			t.expect(SpeciesConditions.holds(sp, { night = false, weather = "clear", area = "outer" })).toBe(false)
		end
		-- the other species do not care about the area
		t.expect(SpeciesConditions.holds(PetsConfig.byId.templeback, { night = false, weather = "", area = "inner" }))
			.toBe(true)
		t.expect(SpeciesConditions.holds(PetsConfig.byId.pine_bat, { night = true, weather = "", area = "inner" }))
			.toBe(true)
		-- the context carries the area ("" unless a string is given); live() reads none
		t.expect(SpeciesConditions.context(0, nil, "clear").area).toBe("")
		t.expect(SpeciesConditions.context(0, nil, "clear", "inner").area).toBe("inner")
		t.expect(SpeciesConditions.context(0, nil, "clear", 5).area).toBe("")
		-- Outer Scar blocks have no area, even during Aurora Night.
		for i, ctx in { DAY, NIGHT, AURORA } do
			local tl = tally(scar, ctx, 9100 + i, false)
			for _, id in INNER do
				t.expect(`{id} in {ctx.weather}/{ctx.night}:{tl.counts[id] or 0}`)
					.toBe(`{id} in {ctx.weather}/{ctx.night}:0`)
			end
		end
		-- in the inner part with every other condition holding: the plain roll, draw for draw, and the
		-- two Epics come at their normal share
		local inner = tally(scar, { night = true, weather = "aurora", area = "inner" }, 9200, true)
		t.expect(inner.same).toBe(true)
		for _, id in { "radiant_sentinel", "gildhorn_stag" } do
			local have, want = inner.counts[id] or 0, inner.expected[id] or 0
			t.expect(`{id} inner {have} vs {math.floor(want)}:{within(have, want)}`)
				.toBe(`{id} inner {have} vs {math.floor(want)}:true`)
		end
		-- every tier of the Scar keeps an eligible species outside the inner part (no tier fallback)
		for _, cls in classesOf(scar) do
			for rarity in IceLogic.classWeights(scar, cls) do
				t.expect(`{cls}/{rarity}:{SpeciesConditions.fitTier(scar, cls, rarity, DAY)}`)
					.toBe(`{cls}/{rarity}:{IceLogic.fitTier(scar, cls, rarity)}`)
			end
		end
	end)
end
