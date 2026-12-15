--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Logic = require(Shared.Logic.ThunderLogic)
local Weather = require(Shared.Logic.WeatherLogic)
local data = require(Shared.Config.WeatherData)
local Config = data.THUNDER
local Hub = require(Shared.HubLayout)
local Biomes = require(Shared.Config.Biomes)

return function(t: any)
	t.test("Thundershow is rare after clear, cannot repeat and has no economy modifiers", function()
		local picks = 0
		for i = 1, 10000 do
			local roll = (i - 0.5) / 10000
			if Weather.next("clear", roll, false) == "thundershow" then
				picks += 1
			end
			assert(Weather.next("thundershow", roll, true) ~= "thundershow", "storm repeated")
		end
		t.expect(picks > 300 and picks < 400).toBe(true)
		local effects = Weather.effects("thundershow")
		t.expect(effects.catchCoins * effects.thawSpeed * effects.variantChance).toBe(1)
		t.expect(effects.respawnSeconds == nil).toBe(true)
	end)

	t.test("The lightning storm is a snowstorm, with daylight obscured and no Blizzard rewards", function()
		local storm = data.byId.thundershow.look
		local snow = data.byId.blizzard.look
		for _, key in { "snow", "gust", "streaks", "wind", "haze", "density" } do
			t.expect((storm :: any)[key] >= (snow :: any)[key]).toBe(true)
		end
		t.expect((storm.density or 0) >= require(Shared.Config.SkyData).BODY_HIDE_DENSITY).toBe(true)
		t.expect(storm.stars).toBe(0)
		t.expect((storm.haze or 0) > (snow.haze or 0)).toBe(true)
		t.expect((storm.density or 0) > (snow.density or 0)).toBe(true)
		t.expect(storm.cloudCover).toBe(1)
		t.expect(storm.clouds).toBe(1)
		for _, tint in { storm.cloudTint, storm.nightCloudTint } do
			assert(tint and math.max(tint.R, tint.G, tint.B) < 0.2, "storm clouds should be charcoal")
		end
		t.expect((storm.exposureDelta or 0) <= -0.9).toBe(true)
		t.expect((storm.nightExposureDelta or 0) <= -1.6).toBe(true)
	end)

	t.test("Storm intensity increases strike frequency without changing the dodge window", function()
		local light, heavy = Config.light, Config.heavy
		assert(Config.heavyChance > 0 and Config.heavyChance < 1, "both storm intensities must be possible")
		assert(heavy.rodMax < light.rodMin and heavy.fieldMax < light.fieldMin, "severe storms strike more often")
		for _, p in { light, heavy } do
			assert(p.rodMin > Config.towerWarning and p.rodMax < p.fieldMin, "rod charge cannot overlap")
			assert(p.fieldMin > Config.warning + Config.stun, "allow a dodge between strikes")
		end
		t.expect(Config.warning).toBe(2)
		local mild, severe = data.LIGHT_STORM, data.byId.thundershow.look
		assert(mild.cloudCover == 1 and mild.stars == 0, "light storm hides sky")
		assert((mild.density or 0) < (severe.density or 0), "severe fog is denser")
		assert((mild.gust or 0) < (severe.gust or 0), "severe gusts are stronger")
	end)

	t.test("Every biome and the Heartwood get their own ground strikes, including empty fields", function()
		t.expect(#Logic.fields).toBe(#Biomes.list + 1)
		for _, field in Logic.fields do
			for _, u in { 0, 0.5, 1 } do
				for _, v in { 0, 0.5, 1 } do
					local pos = Logic.choose(field, {}, 0, u, v)
					t.expect(Logic.fieldAt(pos)).toBe(field.id)
				end
			end
		end
	end)

	t.test("Presence redirects a share of strikes to residents and chooses either player fairly", function()
		local field = Logic.fields[1]
		local a = field.origin + Vector3.new(20, 3, 30)
		local b = field.origin - Vector3.new(20, -3, 30)
		local targeted = 0
		for i = 1, 1000 do
			local pos = Logic.choose(field, { a, b }, (i - 0.5) / 1000, (i % 2) * 0.75, 0.5)
			if pos == a or pos == b then
				targeted += 1
				t.expect(pos).toBe(if i % 2 == 0 then a else b)
			end
		end
		t.expect(targeted).toBe(Config.targetChance * 1000)
	end)

	t.test("Only current bodies inside the telegraph can be hit and the entire lobby is safe", function()
		local field = Logic.fields[1]
		local p = field.origin
		t.expect(Logic.hits(field.id, p, p + Vector3.new(0, 3, Config.radius))).toBe(true)
		t.expect(Logic.hits(field.id, p, p + Vector3.new(0, 3, Config.radius + 0.1))).toBe(false)
		t.expect(Logic.hits(field.id, p, p + Vector3.new(0, 12, 0))).toBe(false)
		t.expect(Logic.hits(Logic.fields[2].id, p, p)).toBe(false)
		for _, at in { Hub.CENTER_SPAWN.Position, Hub.LIGHTNING_TIP, Vector3.new(0, 0, Hub.LOBBY_MIN_Z) } do
			t.expect(Logic.fieldAt(at) == nil).toBe(true)
			t.expect(Logic.hits(field.id, at, at)).toBe(false)
		end
	end)
end
