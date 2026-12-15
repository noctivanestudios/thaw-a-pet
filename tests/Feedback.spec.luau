--!strict
-- AUD-01 feel layer (owner 2026-12-04: sounds for almost every action, effects so they do not feel
-- flat): Config/FeedbackBank is complete and consistent with Config/SoundBank, and Logic/FeedbackLogic
-- keeps its budgets (cooldowns, escalation slower than the odds, Low effects, one step per frame).
-- Pure: runs under Lune (tools/sim/run_specs.luau Feedback.spec).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeedbackBank = require(Shared.Config.FeedbackBank) :: any
local FeedbackLogic = require(Shared.Logic.FeedbackLogic) :: any
local SoundBank = require(Shared.Config.SoundBank) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local KINDS = { sparkle = true, puff = true, ring = true, pillar = true, shards = true, uiRing = true, uiDots = true }
local THAW = { thaw_sizzle = true, ice_crackle = true, ice_shatter = true }

return function(t: any)
	t.test("AUD-01 bank: every action names a SoundBank role, a cooldown and known effect kinds", function()
		local n = 0
		for name, a in FeedbackBank.actions do
			n += 1
			if a.sound then
				t.expect(SoundBank[a.sound] ~= nil).toBe(true)
				t.expect(THAW[a.sound]).toBe(nil) -- the thaw's sounds stay the thaw's
			end
			t.expect(a.group == "UI" or a.group == "SFX").toBe(true)
			t.expect(type(a.cooldown) == "number" and a.cooldown > 0).toBe(true)
			t.expect(a.at == "self" or a.at == "target" or a.at == "screen").toBe(true)
			for _, v in a.vfx or {} do
				t.expect(KINDS[v.kind]).toBe(true)
			end
			if a.escalate then
				t.expect(a.escalate.max >= 1 and a.escalate.max <= 2.5).toBe(true)
			end
			t.expect(type(name)).toBe("string")
		end
		t.expect(n >= 35).toBe(true)
		for _, role in FeedbackBank.reveal.bands do
			t.expect(SoundBank[role] ~= nil).toBe(true)
		end
		t.expect(#FeedbackBank.reveal.bands).toBe(9)
		for _, role in FeedbackBank.steps.roles do
			t.expect(SoundBank[role] ~= nil).toBe(true)
		end
	end)

	t.test("AUD-01 music: a looped track for the hub and every biome", function()
		local tracks = FeedbackBank.music.tracks
		t.expect(tracks.hub ~= nil).toBe(true)
		for _, b in Biomes.list do
			local role = tracks[b.id]
			t.expect(role ~= nil).toBe(true)
			t.expect(SoundBank[role].looped).toBe(true)
		end
		t.expect(FeedbackBank.music.fade > 0).toBe(true)
	end)

	t.test("AUD-01 unproven ids stay silent: every feel entry starts unverified until Studio proves it", function()
		-- a verified entry must carry a measured length (the probe's TimeLength), never a listing's 0
		for role, e in SoundBank do
			if not THAW[role] and e.verified then
				t.expect(e.length > 0).toBe(true)
			end
		end
	end)

	t.test("AUD-01 cooldown gate: an action passes once per cooldown, per key", function()
		local g = FeedbackLogic.newGate()
		t.expect(FeedbackLogic.pass(g, "ui_tap", 0, 0.06)).toBe(true)
		t.expect(FeedbackLogic.pass(g, "ui_tap", 0.03, 0.06)).toBe(false)
		t.expect(FeedbackLogic.pass(g, "ui_open", 0.03, 0.15)).toBe(true)
		t.expect(FeedbackLogic.pass(g, "ui_tap", 0.07, 0.06)).toBe(true)
	end)

	t.test("AUD-01 escalation: grows with the step, capped, slower than the odds", function()
		local esc = { step = 0.18, max = 2.4 }
		local last = 0
		for tier = 1, 9 do
			local s = FeedbackLogic.escalate(esc, tier)
			t.expect(s.count >= last).toBe(true)
			t.expect(s.count <= 2.4).toBe(true)
			t.expect(math.abs(s.size - math.sqrt(s.count)) < 1e-9).toBe(true)
			last = s.count
		end
		t.expect(FeedbackLogic.escalate(esc, 1).count).toBe(1)
		t.expect(FeedbackLogic.escalate(nil, 5).count).toBe(1)
		t.expect(FeedbackLogic.escalate(esc, 0 / 0).count).toBe(1)
		local p = FeedbackLogic.escalate({ step = 0, max = 1, pitchStep = 0.12 }, 3)
		t.expect(math.abs(p.pitch - 0.24) < 1e-9).toBe(true)
		t.expect(FeedbackLogic.amountStep(5)).toBe(1)
		t.expect(FeedbackLogic.amountStep(50)).toBe(2)
		t.expect(FeedbackLogic.amountStep(5000)).toBe(4)
	end)

	t.test("AUD-01 Low effects: counts halved (at least 1), heavy effects off, a cap of 60", function()
		t.expect(FeedbackLogic.count(16, 1, false)).toBe(16)
		t.expect(FeedbackLogic.count(16, 1, true)).toBe(8)
		t.expect(FeedbackLogic.count(1, 1, true)).toBe(1)
		t.expect(FeedbackLogic.count(nil, 1, false)).toBe(0)
		t.expect(FeedbackLogic.count(50, 2.4, false)).toBe(60)
		t.expect(FeedbackLogic.draws({ heavy = true }, true)).toBe(false)
		t.expect(FeedbackLogic.draws({ heavy = true }, false)).toBe(true)
		t.expect(FeedbackLogic.draws({}, true)).toBe(true)
	end)

	t.test("AUD-01 reveal plan: four sound bands, riser from Rare, duck and pillar from Legendary", function()
		local cfg = FeedbackBank.reveal
		local common = FeedbackLogic.reveal(cfg, 1)
		t.expect(common.band).toBe("reveal_t1")
		t.expect(common.build).toBe(false)
		t.expect(common.world).toBe(false)
		local rare = FeedbackLogic.reveal(cfg, 3)
		t.expect(rare.band).toBe("reveal_t2")
		t.expect(rare.build).toBe(true)
		t.expect(rare.duck).toBe(false)
		local leg = FeedbackLogic.reveal(cfg, 5)
		t.expect(leg.band).toBe("reveal_t3")
		t.expect(leg.duck).toBe(true)
		t.expect(leg.pillar).toBe(true)
		t.expect(FeedbackLogic.reveal(cfg, 9).band).toBe("reveal_t4")
		t.expect(FeedbackLogic.reveal(cfg, 99).band).toBe("reveal_t4")
		t.expect(FeedbackLogic.reveal(cfg, 0 / 0).band).toBe("reveal_t1")
	end)

	t.test("AUD-01 music choice: the area's track, else the hub's, else none; equal-power crossfade", function()
		local tracks = { hub = "m_hub", birch = "m_birch" }
		local all = function(_r: string): boolean
			return true
		end
		local hubOnly = function(r: string): boolean
			return r == "m_hub"
		end
		local none = function(_r: string): boolean
			return false
		end
		t.expect(FeedbackLogic.musicFor(tracks, "hub", "birch", all)).toBe("m_birch")
		t.expect(FeedbackLogic.musicFor(tracks, "hub", "birch", hubOnly)).toBe("m_hub")
		t.expect(FeedbackLogic.musicFor(tracks, "hub", "nowhere", all)).toBe("m_hub")
		t.expect(FeedbackLogic.musicFor(tracks, "hub", "birch", none)).toBe(nil)
		local o0, i0 = FeedbackLogic.crossfade(0, 2.5)
		t.expect(o0).toBe(1)
		t.expect(i0).toBe(0)
		local o1, i1 = FeedbackLogic.crossfade(2.5, 2.5)
		t.expect(math.abs(o1) < 1e-9).toBe(true)
		t.expect(i1).toBe(1)
		local om, im = FeedbackLogic.crossfade(1.25, 2.5)
		t.expect(math.abs(om * om + im * im - 1) < 1e-9).toBe(true) -- constant power through the fade
	end)

	t.test("AUD-01 footsteps: surface by material, stride by speed, at most one step per frame", function()
		t.expect(FeedbackLogic.surface("Snow")).toBe("snow")
		t.expect(FeedbackLogic.surface("Glacier")).toBe("ice")
		t.expect(FeedbackLogic.surface("Ice")).toBe("ice")
		t.expect(FeedbackLogic.surface("WoodPlanks")).toBe("wood")
		t.expect(FeedbackLogic.surface("Slate")).toBe("stone")
		t.expect(FeedbackLogic.surface("SomethingNew")).toBe("stone")
		t.expect(FeedbackLogic.surface("Air")).toBe(nil)
		t.expect(FeedbackLogic.surface(nil)).toBe(nil)
		t.expect(FeedbackLogic.stride(0.5)).toBe(nil)
		local walk = FeedbackLogic.stride(16) :: number
		t.expect(walk >= 2.2 and walk <= 4.5).toBe(true)
		t.expect((FeedbackLogic.stride(100) :: number) <= 4.5).toBe(true)
		-- 2 s of walking at 16 studs/s in 60 Hz frames: one step per stride, never two in a frame
		local acc, steps = 0, 0
		for _ = 1, 120 do
			local fired
			acc, fired = FeedbackLogic.stepAdvance(acc, 16 / 60, walk)
			if fired then
				steps += 1
			end
		end
		t.expect(math.abs(steps - math.floor(32 / walk)) <= 1).toBe(true)
		-- a 1 s hitch fires one step, not a burst
		local _, once = FeedbackLogic.stepAdvance(0, 16, walk)
		t.expect(once).toBe(true)
		local a2 = FeedbackLogic.stepAdvance(0, 16, walk)
		t.expect(a2 <= walk).toBe(true)
		-- standing still resets
		t.expect((FeedbackLogic.stepAdvance(1, 0, walk))).toBe(0)
	end)

	t.test("AUD-01 catch ring ticks: the highest quarter passed, nothing going down", function()
		t.expect(FeedbackLogic.ringTick(0, 0.2)).toBe(nil)
		t.expect(FeedbackLogic.ringTick(0.2, 0.3)).toBe(1)
		t.expect(FeedbackLogic.ringTick(0.3, 0.8)).toBe(3)
		t.expect(FeedbackLogic.ringTick(0.8, 0.5)).toBe(nil)
		t.expect(FeedbackLogic.ringTick(0.75, 0.99)).toBe(nil)
		t.expect(FeedbackLogic.coinTick(10, 1, 0.5)).toBe(true)
		t.expect(FeedbackLogic.coinTick(10, 0.2, 0.5)).toBe(false)
		t.expect(FeedbackLogic.coinTick(-5, 1, 0.5)).toBe(false)
	end)

	t.test("SKL-01-AC6 Magnet's collector payout makes no toast; a pad collect does", function()
		t.expect(FeedbackLogic.collectToast({ amount = 500, sku = "magnet" })).toBe(false)
		t.expect(FeedbackLogic.collectToast({ amount = 500 })).toBe(true)
		t.expect(FeedbackLogic.collectToast(nil)).toBe(false)
	end)

	-- Studio round 4 (2026-12-05), levels as raw peak x bank volume against the catch pop's 122: loud
	-- reveal_t3/t4 (226/337), refreeze 287, title_unlock 164, weather_gust 137, ui_open 114; near silent
	-- pet_lock 8, pet_release 11, glint 13, ui_close 19. FEEL.md "Loudness band".
	t.test("AUD-01 loudness band: every proven feel role's level sits in its class band (Fixes R4)", function()
		local band = FeedbackBank.loudness
		local pop = SoundBank[band.pop]
		t.expect(pop ~= nil and type(pop.peak) == "number").toBe(true)
		local popLevel = pop.peak * pop.volume
		local outside: { string } = {}
		local checked = 0
		for role, e in SoundBank do
			if THAW[role] or not e.verified or string.sub(role, 1, 6) == "music_" or role == band.pop then
				continue
			end
			-- every proven feel role carries its measured peak, so its level is known
			if type(e.peak) ~= "number" or e.peak <= 0 then
				table.insert(outside, `{role} has no measured peak`)
				continue
			end
			local class = if string.sub(role, 1, 3) == "ui_"
				then band.ui
				elseif string.sub(role, 1, 5) == "step_" then band.step
				else band.sfx
			local share = e.peak * e.volume / popLevel
			checked += 1
			if share < class[1] - 1e-3 or share > class[2] + 1e-3 then
				table.insert(outside, `{role} at {string.format("%.2f", share)} x the pop`)
			end
		end
		t.expect(table.concat(outside, "; ")).toBe("")
		t.expect(checked >= 40).toBe(true)
	end)

	t.test("AUD-01 reveal levels rise with the tier (band sound level x the plan's volume)", function()
		local cfg = FeedbackBank.reveal
		local prev = 0
		for tier = 1, #cfg.bands do
			local plan = FeedbackLogic.reveal(cfg, tier)
			local e = SoundBank[plan.band]
			local level = e.peak * e.volume * plan.volume
			t.expect(`tier {tier} {level >= prev - 1e-6}`).toBe(`tier {tier} true`)
			prev = level
		end
	end)

	t.test("AUD-01 weather: every turn to a new weather sounds its cue, one cooldown per weather", function()
		local WeatherData = require(Shared.Config.WeatherData) :: any
		local a = FeedbackBank.actions.weather_change
		t.expect(SoundBank[a.sound].verified).toBe(true)
		local g = FeedbackLogic.newGate()
		local now = 0
		local prev = WeatherData.FIRST
		-- Studio round 4: a turn to Snowfall soon after another turn made no sound (one shared 20 s key)
		for _, w in WeatherData.list do
			if w.id ~= prev then
				local key = FeedbackLogic.weatherKey(prev, w.id)
				t.expect(key ~= nil).toBe(true)
				t.expect(`{w.id} {FeedbackLogic.pass(g, key, now, a.cooldown)}`).toBe(`{w.id} true`)
				prev = w.id
				now += 1 -- one second apart, well inside the cooldown
			end
		end
		t.expect(FeedbackLogic.weatherKey(nil, "snowfall")).toBe(nil) -- the first value is no turn
		t.expect(FeedbackLogic.weatherKey("snowfall", "snowfall")).toBe(nil)
		t.expect(FeedbackLogic.weatherKey("clear", 5)).toBe(nil)
		-- the same weather again inside its cooldown stays quiet
		t.expect(FeedbackLogic.pass(g, FeedbackLogic.weatherKey("clear", "snowfall"), now, a.cooldown)).toBe(false)
	end)
end
