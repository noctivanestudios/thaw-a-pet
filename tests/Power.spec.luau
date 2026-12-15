--!strict
-- OVH-02 power modes and the tool cluster (GAME_SPEC R43, §3 Overheat and tool power, §8 Overheat and
-- power; spec rev 106 and rev 109) and the ZON-06 Forge warm vents that stay. Pure, runs offline:
-- `lune run tools/sim/run_specs.luau Power.spec`.
--
-- AC1 (pure part): Logic/PowerLogic mode factors: melt x0.7 / x1 / x1.5 inside the x40 cap (with the
--   vent, weather and every boost); corridor x1.4 / x1 / x0.8 (x0.9 at Mastery 50 %),
--   at most x1.8; overheat x0.4 / x1 / x2.0 (x1.5 at Mastery 50 %); all samples required in every mode.
--   (The layer burst itself and the mixed / shared layers are TraceLogic's: overheat part A.)
-- AC2 (pure part): wire values 1..3 only; Low opens with Amber Quarry, Overdrive with the Obsidian Forge
--   (rev 109); a locked mode is refused "power"; settings.power: Template "normal", Migrate.sanitize
--   loads an unknown or locked mode as "normal".
-- AC4 (map part): Config/InputMap: 1 / 2 / 3 and L1 / R1 only in the Power context, F only thaws,
--   ButtonY only the Menu (no focus action), no key with two actions in one context; L1 / R1 step
--   without wrap, locked modes skipped.
-- AC5: Logic/PowerLayout on the 13 HUD frames (spec rev 121: centred at the bottom, 56 px buttons, no
--   keyboard number glyphs).
-- AC7 (pure part): the Forge note "Thaw a block in Overdrive", ThawModes tally.
-- ZON-06-AC3 (pure part): a block within 14 studs of a vent is warm, x1.2 (+/- 2 %).
-- Spec rev 157 (owner 2026-12-09): the tool cluster only on ice that can overheat (PowerLogic.controlModes;
--   the melt there is Normal, OverheatLogic.modeFor, in Overheat.spec); the three icons told apart by
--   shape (Config/PowerIcons: the bolt only on Overdrive, Low the lowest glyph, 6 px clear of the button's
--   edge, no colour brighter than ICE_WHITE).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PowerLogic = require(Shared.Logic.PowerLogic) :: any
local PowerLayout = require(Shared.Logic.PowerLayout) :: any
local VentLogic = require(Shared.Logic.VentLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local Modifiers = require(Shared.Config.Modifiers) :: any
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local InputMap = require(Shared.Config.InputMap) :: any
local Achievements = require(Shared.Config.Achievements) :: any
local UiText = require(Shared.Config.UiText) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local DataFolder = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Data")
local Template = require(DataFolder:WaitForChild("Template")) :: any
local PowerIcons = require(Shared.Config.PowerIcons) :: any
local Theme = require(Shared.Theme) :: any
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any

local GAP = 12
local EPS = 1e-6

-- HUD device frames (as tests/Titles.spec).
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

local function layoutOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
end

-- What the focus controls must keep GAP from on a frame with the controls `p` placed (nil: none): the
-- jump keep box only while it shows, a phone's bottom toast line where it is (lifted over a centred
-- cluster, PowerLayout.liftedToast).
local function others(l: any, p: any?): { { name: string, r: any } }
	local out: { { name: string, r: any } } = {
		{ name = "EXIT", r = l.exit },
		{ name = "top band", r = HudLayout.topBand(l, l.chipsTop + l.chipHeight) },
	}
	for _, zone: string in { "thumbstick", "jump", "chat", "playerList" } do
		local r = l.reserved[zone]
		if r and not (zone == "jump" and p and p.jumpHidden) then
			local name: string = zone
			table.insert(out, { name = name, r = r })
		end
	end
	if l.toastBottom then
		local lifted = if p then PowerLayout.liftedToast(l, p) else nil
		table.insert(out, { name = "toast", r = lifted or HudLayout.toastRect(l, l.toastMaxWidth, 40) })
	end
	return out
end

-- Studio's camera viewport is the safe frame plus the 58 px top bar in Play (roblox-ui-layout §6:
-- 705 x 338 against 705 x 280 on the Galaxy A06, 1366 x 768 against 1365 x 710 on Average Windows);
-- FocusKeep takes its shares of that viewport (BeamController.focusMargin).
local TOP_BAR = 58

local function inFrame(l: any, r: any): boolean
	return r.x >= l.margin - EPS
		and r.y >= UiSizes.EDGE - EPS
		and r.x + r.w <= l.w - l.margin + EPS
		and r.y + r.h <= l.h - UiSizes.EDGE + EPS
end

local function inside(inner: any, outer: any): boolean
	return inner.x >= outer.x - EPS
		and inner.y >= outer.y - EPS
		and inner.x + inner.w <= outer.x + outer.w + EPS
		and inner.y + inner.h <= outer.y + outer.h + EPS
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local function near(a: number, b: number, tol: number?): boolean
	return math.abs(a - b) <= (tol or 1e-9)
end

local ALL = {} :: { [string]: boolean }
for _, b in Biomes.list do
	ALL[b.id] = true
end

return function(t: any)
	-- AC1 ------------------------------------------------------------------------------------------
	t.test("OVH-02-AC1: mode factors are the spec's (melt, corridor, overheat, burst)", function()
		local low, normal, od =
			PowerLogic.multipliers("low"), PowerLogic.multipliers("normal"), PowerLogic.multipliers("overdrive")
		t.expect(`{low.melt} {low.corridor} {low.overheat} {low.burst}`).toBe("0.7 1.4 0.4 1")
		t.expect(`{normal.melt} {normal.corridor} {normal.overheat} {normal.burst}`).toBe("1 1 1 1")
		t.expect(`{od.melt} {od.corridor} {od.overheat} {od.burst}`).toBe("1.5 0.8 2 1")
		-- an unknown mode reads as Normal
		t.expect(PowerLogic.multipliers("turbo").melt).toBe(1)
	end)

	t.test("OVH-02-AC1: Overdrive Mastery removes up to half of Overdrive's penalties, nothing else", function()
		local m0 = PowerLogic.multipliers("overdrive", 0)
		local m50 = PowerLogic.multipliers("overdrive", 0.5)
		t.expect(near(m0.corridor, 0.8) and near(m0.overheat, 2.0)).toBe(true)
		t.expect(near(m50.corridor, 0.9) and near(m50.overheat, 1.5)).toBe(true)
		-- the formula at m = 0.25: corridor 1 - 0.2 x 0.75, overheat 1 + 1.0 x 0.75
		local m25 = PowerLogic.multipliers("overdrive", 0.25)
		t.expect(near(m25.corridor, 0.85) and near(m25.overheat, 1.75)).toBe(true)
		-- capped at 50 %, and bad values count as 0
		local over = PowerLogic.multipliers("overdrive", 0.9)
		t.expect(near(over.corridor, 0.9) and near(over.overheat, 1.5)).toBe(true)
		t.expect(near(PowerLogic.multipliers("overdrive", 0 / 0).overheat, 2.0)).toBe(true)
		t.expect(near(PowerLogic.multipliers("overdrive", -1).corridor, 0.8)).toBe(true)
		-- the melt and the burst stay; Low and Normal have nothing to remove
		t.expect(m50.melt).toBe(1.5)
		t.expect(m50.burst).toBe(1)
		t.expect(PowerLogic.multipliers("low", 0.5).corridor).toBe(1.4)
		t.expect(PowerLogic.multipliers("low", 0.5).overheat).toBe(0.4)
	end)

	t.test("OVH-02-AC1: the corridor, at most x1.8", function()
		t.expect(near(PowerLogic.corridor("normal", 0), 1)).toBe(true)
		t.expect(near(PowerLogic.corridor("low", 0), 1.4)).toBe(true)
		t.expect(near(PowerLogic.corridor("overdrive", 0), 0.8)).toBe(true)
		t.expect(near(PowerLogic.corridor("overdrive", 0.5), 0.9)).toBe(true)
		t.expect(PowerLogic.CORRIDOR_MAX).toBe(1.8)
	end)

	t.test("OVH-02-AC1 / ZON-06-AC3: melt speed inside the x40 cap with the vent, weather and every boost", function()
		t.expect(near(PowerLogic.meltSpeed(1, "low"), 0.7)).toBe(true)
		t.expect(near(PowerLogic.meltSpeed(1, "normal"), 1)).toBe(true)
		t.expect(near(PowerLogic.meltSpeed(1, "overdrive"), 1.5)).toBe(true)
		-- the warm vent x1.2 (+/- 2 %), with Overdrive x1.8
		local warm = EconomyLogic.speedFactor({ warm = true } :: any)
		t.expect(math.abs(warm - 1.2) <= 1.2 * 0.02).toBe(true)
		t.expect(near(PowerLogic.meltSpeed(warm, "overdrive"), 1.8, 1e-6)).toBe(true)
		-- every thaw speed flag at once, the strongest weather, Overdrive: still 40
		local all: { [string]: any } = {}
		for _, m in Modifiers.list or Modifiers do
			if type(m) == "table" and m.stat == "thawSpeed" and type(m.when) == "string" then
				all[m.when] = true
			end
		end
		t.expect(all.warm).toBe(true)
		t.expect(all.overdrive).toBe(nil) -- the rev 39 Overdrive modifier is gone
		local f = EconomyLogic.speedFactor(all :: any)
		t.expect(f <= Economy.SPEED_CAP + EPS).toBe(true)
		local capped = math.min(Economy.SPEED_CAP, f * 2) -- Ice.speedFor's weather product, any weather
		t.expect(PowerLogic.meltSpeed(capped, "overdrive") <= Economy.SPEED_CAP + EPS).toBe(true)
		t.expect(PowerLogic.meltSpeed(39, "overdrive")).toBe(Economy.SPEED_CAP)
		local huge = StatLogic.compute(
			"thawSpeed",
			1,
			all,
			{ { id = "test.huge", stat = "thawSpeed", source = "skill", when = "always", mult = 100 } }
		)
		t.expect(PowerLogic.meltSpeed(huge, "overdrive")).toBe(Economy.SPEED_CAP)
		-- seconds per spot follow the melt: x1/1.5 in Overdrive, x1/0.7 in Low, capped at 40 in total
		t.expect(near(PowerLogic.scaleNeed(3, 1, "overdrive"), 2)).toBe(true)
		t.expect(near(PowerLogic.scaleNeed(0.7, 1, "low"), 1)).toBe(true)
		t.expect(near(PowerLogic.scaleNeed(1, 30, "overdrive"), 30 / 40)).toBe(true)
		t.expect(PowerLogic.scaleNeed(2, 0, "overdrive")).toBe(2)
	end)

	-- AC2 ------------------------------------------------------------------------------------------
	t.test("OVH-02-AC2: wire values are whole numbers 1..3; anything else is malformed", function()
		t.expect(PowerLogic.fromWire(1)).toBe("low")
		t.expect(PowerLogic.fromWire(2)).toBe("normal")
		t.expect(PowerLogic.fromWire(3)).toBe("overdrive")
		for _, v in { 0, 4, 2.5, -1, 0 / 0, math.huge, "2", "normal", true, {} } :: { any } do
			t.expect(`{tostring(v)}:{tostring(PowerLogic.fromWire(v))}`).toBe(`{tostring(v)}:nil`)
		end
		for i, id in PowerLogic.ORDER do
			t.expect(PowerLogic.toWire(id)).toBe(i)
		end
		t.expect(PowerLogic.MAX_WIRE).toBe(3)
	end)

	t.test("OVH-02-AC2 (rev 109): Low opens with Amber Quarry, Overdrive with the Obsidian Forge", function()
		t.expect(PowerLogic.opens("low")).toBe("amber")
		t.expect(PowerLogic.opens("normal")).toBe(nil)
		t.expect(PowerLogic.opens("overdrive")).toBe("forge")
		local function open(z: { [string]: boolean }): string
			return table.concat(PowerLogic.available(z), ",")
		end
		t.expect(open({ birch = true })).toBe("normal")
		t.expect(open({ birch = true, amber = true })).toBe("low,normal")
		t.expect(open({ birch = true, amber = true, coral = true, pine = true })).toBe("low,normal")
		t.expect(open({ birch = true, amber = true, coral = true, pine = true, forge = true }))
			.toBe("low,normal,overdrive")
		t.expect(open({})).toBe("normal")
		t.expect(PowerLogic.showsControl({ birch = true })).toBe(false)
		t.expect(PowerLogic.showsControl({ birch = true, amber = true })).toBe(true)
		-- spec rev 157: the cluster's buttons only on ice that can overheat, none on no-fail ice
		local amber = { birch = true, amber = true }
		local forge = { birch = true, amber = true, coral = true, pine = true, forge = true }
		t.expect(PowerLogic.controlModes(amber, true)).toBe(2)
		t.expect(PowerLogic.controlModes(forge, true)).toBe(3)
		t.expect(PowerLogic.controlModes(forge, false)).toBe(0)
		t.expect(PowerLogic.controlModes({ birch = true }, true)).toBe(0)
		t.expect(PowerLogic.controlModes({ birch = true }, false)).toBe(0)
		-- the server's check: a locked mode "power", an unknown one "args"
		local pine = { birch = true, amber = true, coral = true, pine = true }
		local ok, why = PowerLogic.check("overdrive", pine)
		t.expect(`{ok} {why}`).toBe("false power")
		ok, why = PowerLogic.check("low", { birch = true })
		t.expect(`{ok} {why}`).toBe("false power")
		ok, why = PowerLogic.check("turbo", ALL)
		t.expect(`{ok} {why}`).toBe("false args")
		t.expect((PowerLogic.check("overdrive", ALL))).toBe(true)
		t.expect((PowerLogic.check("normal", {}))).toBe(true)
	end)

	t.test("OVH-02-AC2: settings.power saves low, normal or overdrive; locked or unknown loads as normal", function()
		t.expect(Template.settings.power).toBe("normal")
		local function load(power: any, zones: { [string]: boolean }): (any, boolean)
			-- a deep copy: sanitize writes into nested tables (stats, titles), and a shallow clone would
			-- change the shared Template for every later spec
			local data = deepCopy(Template)
			data.settings.power = power
			data.zones = zones
			local repaired = Migrate.sanitize(data)
			return data.settings.power, table.find(repaired, "settings.power") ~= nil
		end
		local forge = { birch = true, amber = true, coral = true, pine = true, forge = true }
		local cases: { { any } } = {
			{ "overdrive", forge, "overdrive", false },
			{ "low", forge, "low", false },
			{ "normal", { birch = true }, "normal", false },
			{ "overdrive", { birch = true, amber = true, coral = true, pine = true }, "normal", true },
			{ "low", { birch = true }, "normal", true },
			{ "turbo", forge, "normal", true },
			{ 3, forge, "normal", true },
			{ true, forge, "normal", true },
		}
		for _, c in cases do
			local got, fixed = load(c[1], c[2])
			t.expect(`{tostring(c[1])} -> {tostring(got)} {fixed}`).toBe(`{tostring(c[1])} -> {c[3]} {c[4]}`)
		end
		-- a missing mode is left for Reconcile (the template default)
		local got, fixed = load(nil, forge)
		t.expect(`{tostring(got)} {fixed}`).toBe("nil false")
		-- at runtime the same rule (Systems/Power.get)
		t.expect(PowerLogic.sanitize("overdrive", { birch = true })).toBe("normal")
		t.expect(PowerLogic.sanitize("overdrive", forge)).toBe("overdrive")
	end)

	-- AC4 ------------------------------------------------------------------------------------------
	t.test("OVH-02-AC4: no key has two actions in one context; mode keys only in the Power context", function()
		local where: { [string]: { string } } = {}
		for _, ctx in InputMap.CONTEXTS do
			local seen: { [string]: string } = {}
			for _, a in ctx.actions do
				for _, key in a.keys do
					local k = key.Name
					t.expect(`{ctx.name}.{k}:{seen[k] or "-"}`).toBe(`{ctx.name}.{k}:-`)
					seen[k] = a.name
					where[k] = where[k] or {}
					table.insert(where[k], `{ctx.name}.{a.name}`)
				end
			end
		end
		local function at(k: string): string
			return table.concat(where[k] or {}, ",")
		end
		t.expect(at("One")).toBe("Power.PowerLow")
		t.expect(at("Two")).toBe("Power.PowerNormal")
		t.expect(at("Three")).toBe("Power.PowerOverdrive")
		t.expect(at("ButtonL1")).toBe("Power.PowerDown")
		t.expect(at("ButtonR1")).toBe("Power.PowerUp")
		t.expect(at("F")).toBe("Play.Thaw") -- rev 106: F only thaws
		t.expect(at("ButtonY")).toBe("Play.Menu") -- ButtonY stays the Menu; nothing binds it in focus
		t.expect(at("ButtonR2")).toBe("Play.Thaw")
		t.expect(at("ButtonA")).toBe("Focus.FocusThaw")
		t.expect(at("Q")).toBe("Play.Exit")
		t.expect(at("ButtonB")).toBe("Play.Exit")
		t.expect(at("C")).toBe("Play.Collect")
		t.expect(at("ButtonX")).toBe("Play.Collect")
		t.expect(at("M")).toBe("Play.Menu")
		-- the Power context sits above Focus and sinks its keys
		t.expect(InputMap.POWER.priority > InputMap.FOCUS.priority and InputMap.POWER.sink).toBe(true)
		-- the keys' mode numbers are the wire numbers
		t.expect(PowerLogic.fromWire(InputMap.MODE_KEY.PowerLow)).toBe("low")
		t.expect(PowerLogic.fromWire(InputMap.MODE_KEY.PowerNormal)).toBe("normal")
		t.expect(PowerLogic.fromWire(InputMap.MODE_KEY.PowerOverdrive)).toBe("overdrive")
	end)

	t.test("OVH-02-AC4: 1/2/3 pick open modes only; L1/R1 step one mode without wrap", function()
		local amber = { birch = true, amber = true }
		t.expect(PowerLogic.forKey(1, amber)).toBe("low")
		t.expect(PowerLogic.forKey(2, amber)).toBe("normal")
		t.expect(PowerLogic.forKey(3, amber)).toBe(nil) -- Overdrive locked: the key does nothing
		t.expect(PowerLogic.forKey(3, ALL)).toBe("overdrive")
		t.expect(PowerLogic.forKey(1, { birch = true })).toBe(nil)
		t.expect(PowerLogic.step("normal", -1, ALL)).toBe("low")
		t.expect(PowerLogic.step("low", -1, ALL)).toBe("low") -- no wrap
		t.expect(PowerLogic.step("normal", 1, ALL)).toBe("overdrive")
		t.expect(PowerLogic.step("overdrive", 1, ALL)).toBe("overdrive") -- no wrap
		t.expect(PowerLogic.step("normal", 1, amber)).toBe("normal") -- Overdrive locked: skipped
		t.expect(PowerLogic.step("low", 1, amber)).toBe("normal")
		t.expect(PowerLogic.step("overdrive", -1, amber)).toBe("low") -- a stale mode steps from normal
		t.expect(PowerLogic.step("normal", -1, { birch = true })).toBe("normal")
	end)

	-- AC5 ------------------------------------------------------------------------------------------
	t.test(
		"OVH-02-AC5 (rev 121): the tool cluster centred at the bottom on the 13 HUD frames, 56 px modes, 12 px clear",
		function()
			local bad = {}
			for _, dev in DEVICES do
				local l = layoutOf(dev)
				local portrait = dev.h > dev.w
				for _, opts in { { modes = 2 }, { modes = 3 } } do
					local p = PowerLayout.place(l, opts)
					local tag = `{dev.name} ({opts.modes} modes)`
					if not p.cluster or not p.bar or #p.modes ~= opts.modes then
						table.insert(bad, `{tag}: controls missing`)
						continue
					end
					-- the bar on top, as wide as the mode control, 16 px, 12 px over the buttons
					local first, last = p.modes[1], p.modes[#p.modes]
					if p.bar.h ~= 16 or not near(p.bar.x, first.x) or not near(p.bar.x + p.bar.w, last.x + last.w) then
						table.insert(bad, `{tag}: the bar is not as wide as the mode control`)
					end
					if not near(first.y - (p.bar.y + p.bar.h), GAP) then
						table.insert(bad, `{tag}: bar {first.y - (p.bar.y + p.bar.h)} px over the buttons`)
					end
					-- rev 121 (owner: "bigger icons"): 56 px buttons, at least 48 screen px, 12 px apart (the
					-- portrait corner fallback keeps rev 106's 48 px)
					local size = if p.centred then 56 else 48
					for i, b in p.modes do
						if b.w ~= size or b.h ~= size or b.w * l.scale < 48 then
							table.insert(bad, `{tag}: a mode button is {b.w}x{b.h}`)
						end
						local nxt = p.modes[i + 1]
						if nxt and not near(nxt.x - (b.x + b.w), GAP) then
							table.insert(bad, `{tag}: {nxt.x - (b.x + b.w)} px between mode buttons`)
						end
					end
					if opts.modes == 3 and p.bar.w ~= 3 * size + 2 * GAP then
						table.insert(bad, `{tag}: the bar is {p.bar.w} px wide ({3 * size + 2 * GAP})`)
					end
					-- rev 121 (owner: "the power choice must be at the bottom centre of the screen"): centred on
					-- every landscape frame (the game's orientation), its bottom edge at the frame's bottom margin
					-- or GAP over the touch keep boxes; the jump button stays. A portrait frame keeps the rev 106
					-- corner where EXIT and both keep boxes fill the bottom centre (320 px wide, 3 modes).
					local r = l.reserved
					local bottom = p.cluster.y + p.cluster.h
					if not portrait and not p.centred then
						table.insert(bad, `{tag}: the landscape frame does not centre the cluster`)
					end
					if p.centred then
						if math.abs(p.cluster.x + p.cluster.w / 2 - l.w / 2) > 1 then
							table.insert(
								bad,
								`{tag}: the cluster is not centred ({p.cluster.x + p.cluster.w / 2} of {l.w})`
							)
						end
						local keepTop = math.min(
							if r.thumbstick then r.thumbstick.y else math.huge,
							if r.jump then r.jump.y else math.huge
						)
						if not near(bottom, l.h - l.margin) and not near(bottom, keepTop - GAP) then
							table.insert(bad, `{tag}: the cluster's bottom at {bottom} is not at the bottom`)
						end
						if p.jumpHidden then
							table.insert(bad, `{tag}: hides the jump button`)
						end
						-- the owner's phone (667 x 375): right at the bottom, between the thumbstick and the jump button
						if dev.name == "667x375 phone" and not near(bottom, l.h - l.margin) then
							table.insert(bad, `{tag}: lifted off the bottom`)
						end
					elseif (r.jump ~= nil) ~= p.jumpHidden then
						table.insert(bad, `{tag}: the portrait frame does not keep the rev 106 corner`)
					end
					-- 12 px from EXIT, the keep boxes in use, chat, player list, top band, toast and each other
					local shown = { { name = "bar", r = p.bar } }
					for i, b in p.modes do
						table.insert(shown, { name = `mode{i}`, r = b })
					end
					local around = others(l, p)
					for i, a in shown do
						if not inFrame(l, a.r) then
							table.insert(bad, `{tag}: {a.name} leaves the safe frame`)
						end
						for _, o in around do
							local d = HudLayout.distance(a.r, o.r)
							if d < GAP - EPS then
								table.insert(bad, `{tag}: {a.name} {math.floor(d)} px from {o.name}`)
							end
						end
						for j = i + 1, #shown do
							local d = HudLayout.distance(a.r, shown[j].r)
							if d < GAP - EPS then
								table.insert(bad, `{tag}: {a.name} {d} px from {shown[j].name}`)
							end
						end
					end
					-- a phone's toast line lifted over the centred cluster stays in the frame, under the top band
					-- and clear of EXIT and the touch keep boxes (and, above, of the cluster)
					local lifted = PowerLayout.liftedToast(l, p)
					if lifted then
						t.expect(PowerLayout.toastFloor(l, p)).toBe(lifted.y + lifted.h)
						if not inFrame(l, lifted) then
							table.insert(bad, `{tag}: the lifted toast line leaves the safe frame`)
						end
						for _, o in others(l, nil) do
							if o.name ~= "toast" and HudLayout.distance(lifted, o.r) < GAP - EPS then
								table.insert(bad, `{tag}: the lifted toast line is near {o.name}`)
							end
						end
					elseif l.toastBottom and p.centred then
						local line = HudLayout.toastRect(l, l.toastMaxWidth, 40)
						if HudLayout.distance(line, p.cluster) < GAP - EPS then
							table.insert(bad, `{tag}: the toast line stays on the cluster`)
						end
					end
					-- the focus camera keeps them clear: the kept edge's share of the camera viewport fits
					-- FocusFrame's margin
					local right, bottomKeep = PowerLayout.keep(l, p)
					local W, H = l.w * l.scale, l.h * l.scale + TOP_BAR
					local rs, bs = right * l.scale / (W / 2), bottomKeep * l.scale / (H / 2)
					local useRight = rs <= bs
					local share = if useRight then rs else bs
					if p.centred and useRight then
						table.insert(bad, `{tag}: the centred cluster keeps the right edge`)
					end
					local m =
						FocusFrame.margin(0, dev.touch, if useRight then rs else nil, if useRight then nil else bs)
					local left, top = p.cluster.x, p.cluster.y
					local clear = if useRight
						then m.right * W / 2 >= (l.w - left) * l.scale - EPS
						else m.bottom * H / 2 >= (l.h - top) * l.scale - EPS
					if share > FocusFrame.KEEP_MAX or not clear then
						table.insert(bad, `{tag}: the focus keep {share} cannot hold the cluster`)
					end
				end
			end
			if #bad > 0 then
				error(table.concat(bad, "\n"))
			end
		end
	)

	t.test("OVH-02-AC5: no cluster with one open mode (rev 128: no Charge button)", function()
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local none = PowerLayout.place(l, { modes = 1 })
			t.expect(`{dev.name}:{none.cluster == nil and #none.modes == 0 and not none.jumpHidden}`)
				.toBe(`{dev.name}:true`)
			t.expect(PowerLayout.keep(l, none)).toBe(0)
		end
	end)

	t.test(
		"OVH-02-AC5 (rev 121): no number glyphs for the keyboard; L1 / R1 inside the end buttons, 18 px text",
		function()
			local l = layoutOf(DEVICES[10])
			local p = PowerLayout.place(l, { modes = 3 })
			-- the owner: "without the 1 and 2, it looks odd"; the keys 1 / 2 / 3 still choose (AC4)
			t.expect(#PowerLayout.glyphs(p, { 1, 2, 3 }, "keyboard")).toBe(0)
			t.expect(#PowerLayout.glyphs(PowerLayout.place(l, { modes = 2 }), { 1, 2 }, "keyboard")).toBe(0)
			local pad = PowerLayout.glyphs(p, { 1, 2, 3 }, "gamepad")
			t.expect(#pad).toBe(2)
			t.expect(pad[1].text .. pad[2].text).toBe("L1R1")
			t.expect(inside(pad[1].rect, p.modes[1]) and inside(pad[2].rect, p.modes[3])).toBe(true)
			t.expect(#PowerLayout.glyphs(p, { 1, 2, 3 }, "none")).toBe(0)
			t.expect(PowerLayout.GLYPH_TEXT >= 18).toBe(true)
			t.expect(InputMap.MODE_KEY ~= nil).toBe(true)
		end
	)

	-- the bar's look -------------------------------------------------------------------------------
	t.test(
		"OVH-02-AC6 (pure part): the bar cuts per serious error, pulses from 75 %, deepens with Reduced Motion",
		function()
			t.expect(PowerLogic.bar(1, nil)).toBe(nil)
			t.expect(PowerLogic.bar(1, 0)).toBe(nil)
			local b = PowerLogic.bar(5, 10) :: any
			t.expect(b.fill).toBe(0.5)
			t.expect(#b.cuts).toBe(9)
			t.expect(near(b.cuts[1], 0.1) and near(b.cuts[9], 0.9)).toBe(true)
			t.expect(b.pulse or b.deep).toBe(false)
			t.expect(#(PowerLogic.bar(0, 13) :: any).cuts).toBe(0) -- no cuts above 12
			t.expect(#(PowerLogic.bar(0, 12) :: any).cuts).toBe(11)
			local frac = PowerLogic.bar(0, 7.7) :: any -- Pine 7 x (1 + 10 % Overheat Limit)
			t.expect(#frac.cuts).toBe(7)
			t.expect(near(frac.cuts[7], 7 / 7.7)).toBe(true)
			local hot = PowerLogic.bar(7.5, 10) :: any
			t.expect(hot.pulse and not hot.deep).toBe(true)
			local calm = PowerLogic.bar(7.5, 10, true) :: any
			t.expect(calm.deep and not calm.pulse).toBe(true)
			t.expect((PowerLogic.bar(20, 10) :: any).fill).toBe(1)
			t.expect((PowerLogic.bar(-1, 10) :: any).fill).toBe(0)
			t.expect((PowerLogic.bar(0 / 0, 10) :: any).fill).toBe(0)
		end
	)

	-- AC7 ------------------------------------------------------------------------------------------
	t.test("OVH-02-AC7: ThawModes counts beam seconds per mode used, in mode order", function()
		local tally = PowerLogic.tally()
		PowerLogic.addTime(tally, "overdrive", 2.04)
		PowerLogic.addTime(tally, "normal", 10)
		PowerLogic.addTime(tally, "overdrive", 1)
		PowerLogic.addTime(tally, "turbo", 5)
		PowerLogic.addTime(tally, "low", -1)
		PowerLogic.addTime(tally, "low", 0 / 0)
		PowerLogic.addTime(tally, "low", math.huge)
		local rows = PowerLogic.rows(tally)
		t.expect(#rows).toBe(2)
		t.expect(`{rows[1].mode} {rows[1].seconds} {rows[2].mode} {rows[2].seconds}`).toBe("normal 10 overdrive 3")
		t.expect(#PowerLogic.rows(PowerLogic.tally())).toBe(0)
	end)

	t.test(
		"OVH-02-AC7: the Forge achievement 'Burst a layer in Overdrive' counts only an Overdrive burst crack",
		function()
			-- rev 111 (ACH-01): the Forge note is the zone achievement `forge.overdrive` (Config/Notes went with
			-- the Field Notes panel in ACH-02)
			local ach = Achievements.byId["forge.overdrive"]
			t.expect(ach.zone).toBe("forge")
			t.expect(ach.tiers[1].rule.kind).toBe("overdrive")
			t.expect(ach.needs).toBe("overdrive")
			t.expect(UiText.achievements.how["forge.overdrive"]).toBe("Burst a layer in Overdrive")
			local live = table.clone(Achievements.MECHANICS)
			live.overdrive = true
			-- a crack whose last layer burst in Overdrive (Systems/Power.burst) counts; a Normal crack in the
			-- Forge (a plain catch event there) does not
			local rule = ach.tiers[1].rule
			t.expect(AchievementLogic.matches(rule, { kind = "overdrive", zone = "forge" }, "forge")).toBe(true)
			t.expect(AchievementLogic.matches(rule, { kind = "catch", zone = "forge", cls = "large" }, "forge"))
				.toBe(false)
			local forge = { birch = true, amber = true, coral = true, pine = true, forge = true }
			local profile = { zones = forge, achievements = { done = {}, counts = {}, steps = {} } }
			t.expect(AchievementLogic.open(profile, ach, live)).toBe(true)
			local done = AchievementLogic.collect(profile, { kind = "overdrive", zone = "forge" }, live)
			t.expect(#done == 1 and done[1].ach.id == "forge.overdrive").toBe(true)
			-- hidden before Overdrive is unlocked: the Forge's rows open only with the Forge, which opens
			-- Overdrive (rev 109)
			local pine = {
				zones = { birch = true, amber = true, coral = true, pine = true },
				achievements = { done = {}, counts = {}, steps = {} },
			}
			t.expect(AchievementLogic.open(pine, ach, live)).toBe(false)
			t.expect(PowerLogic.unlocked("overdrive", pine.zones)).toBe(false)
			for _, zones in { forge, ALL } do
				t.expect(PowerLogic.unlocked("overdrive", zones)).toBe(true)
			end
		end
	)

	-- ZON-06 vents ---------------------------------------------------------------------------------
	t.test(
		"ZON-06-AC3: a block within 14 studs (horizontal) of a vent is warm; numbers in EconomyData vents",
		function()
			t.expect(VentLogic.RADIUS).toBe(14)
			t.expect(VentLogic.MULT).toBe(1.2)
			t.expect(VentLogic.TAG).toBe("WarmVent")
			t.expect(EconomyData.overdrive).toBe(nil)
			local vents = { Vector3.new(100, 0, 100), Vector3.new(-40, 0, 20) }
			t.expect(VentLogic.warmAt(Vector3.new(100, 0, 100), vents)).toBe(true)
			t.expect(VentLogic.warmAt(Vector3.new(114, 0, 100), vents)).toBe(true)
			t.expect(VentLogic.warmAt(Vector3.new(100 + 14.01, 0, 100), vents)).toBe(false)
			t.expect(VentLogic.warmAt(Vector3.new(109.8, 0, 109.8), vents)).toBe(true) -- 13.86 studs
			t.expect(VentLogic.warmAt(Vector3.new(110, 0, 110), vents)).toBe(false) -- 14.14 studs
			t.expect(VentLogic.warmAt(Vector3.new(100, 30, 100), vents)).toBe(true) -- height does not count
			t.expect(VentLogic.warmAt(Vector3.new(-40, 0, 33), vents)).toBe(true)
			t.expect(VentLogic.warmAt(Vector3.new(0, 0, 0), {})).toBe(false)
		end
	)
	-- spec rev 157 -----------------------------------------------------------------------------------
	t.test("rev 157: the three mode icons differ by shape, fit the button and stay under ICE_WHITE", function()
		-- a part's extent from its centre along x and y (a rounded box: the inner box turned, plus the
		-- corner radius)
		local function extent(p: any): (number, number)
			local rr = p.radius * math.min(p.w, p.h)
			local a = math.rad(p.rot)
			local iw, ih = (p.w - 2 * rr) / 2, (p.h - 2 * rr) / 2
			return math.abs(iw * math.cos(a)) + math.abs(ih * math.sin(a)) + rr,
				math.abs(iw * math.sin(a)) + math.abs(ih * math.cos(a)) + rr
		end
		local margin = 6 / PowerLayout.BUTTON / PowerIcons.BOX -- 6 px of the 56 px button
		local white = Theme.luminance(Theme.ICE_WHITE)
		local heights: { [string]: number } = {}
		local widths: { [string]: number } = {}
		local bolts: { [string]: number } = {}
		for _, id in PowerLogic.ORDER do
			local parts = PowerIcons.parts(id)
			t.expect(#parts > 0).toBe(true)
			local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
			local lastZ = -math.huge
			bolts[id] = 0
			for _, p in parts do
				local ex, ey = extent(p)
				t.expect(p.cx - ex >= margin - 1e-9 and p.cx + ex <= 1 - margin + 1e-9).toBe(true)
				t.expect(p.cy - ey >= margin - 1e-9 and p.cy + ey <= 1 - margin + 1e-9).toBe(true)
				x0, x1 = math.min(x0, p.cx - ex), math.max(x1, p.cx + ex)
				y0, y1 = math.min(y0, p.cy - ey), math.max(y1, p.cy + ey)
				t.expect(Theme.luminance(Color3.fromHex(p.color)) <= white + 1e-9).toBe(true)
				t.expect(p.z >= lastZ).toBe(true) -- lowest layer first
				lastZ = p.z
				if p.color == PowerIcons.COLORS.bolt then
					bolts[id] += 1
				end
			end
			heights[id] = y1 - y0
			widths[id] = x1 - x0
		end
		-- the bolt only on Overdrive (rev 106-156: speed marks; one flame at three sizes)
		t.expect(`{bolts.low} {bolts.normal} {bolts.overdrive > 0}`).toBe("0 0 true")
		-- Low the lowest glyph (a low, wide flame bed), Normal and Overdrive tall; review round 3: Overdrive
		-- clearly wider and taller than Normal (it read as Normal's teardrop with a bolt)
		t.expect(heights.low < 0.75 * heights.normal).toBe(true)
		t.expect(widths.low > 1.3 * heights.low).toBe(true)
		t.expect(heights.overdrive >= heights.normal + 0.05).toBe(true)
		t.expect(widths.overdrive >= widths.normal + 0.15).toBe(true)
		-- an unknown id draws Normal's
		t.expect(PowerIcons.parts("turbo")).toBe(PowerIcons.parts("normal"))
	end)
end
