--!strict
-- PAD-02 gamepad glyph hints and menu discoverability (GAME_SPEC §8 Input map, rev 120; owner gamepad
-- session 2026-12-05: looked for the menu with the D-pad, R1 and L1). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau PadHints.spec`.
--
-- AC1: glyphs only while the gamepad is the input (Enum.PreferredInput Gamepad): Y on the rail in idle
--   (rail shown, no panel, nothing selected), B on EXIT in focus and on Close with a panel, R2 + A
--   beside the cursor in focus while Thaw is not held; none on touch, keyboard and mouse or a remote.
-- AC2: the D-pad and L1 / R1 put the selection on the first rail button only in idle with nothing
--   selected, no panel, no text box, no Roblox menu and the rail shown; never in Thaw focus (L1 / R1
--   stay the power steps); none of them is bound in an input context (Roblox's selection navigation
--   keeps the D-pad); ButtonY stays the Menu; B takes a HUD selection off with no panel open.
-- AC3 (features.json PAD-02-AC3: TV-safe area and glyph geometry): short texts, corner glyphs inside
--   48 px buttons clear of the badge dot, L1 / R1 inside the rev 121 centred selector's end buttons, the
--   EXIT word fits beside its glyph on every HUD frame, the cursor pair never covers the dot and stays
--   inside the screen margin; on a TV-class display the rail, EXIT and the focus tool cluster keep 5 % of
--   the screen on every edge (96 px at 1920 x 1080); other frames are laid out exactly as before.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PadHints = require(Shared.Logic.PadHints) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local PowerLayout = require(Shared.Logic.PowerLayout) :: any
local InputMap = require(Shared.Config.InputMap) :: any
local UiText = require(Shared.Config.UiText) :: any

local EPS = 1e-6

-- HUD device frames (as tests/Power.spec).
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

local function layoutOf(dev: any, tv: boolean?): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch, tvSafe = tv })
end

local function base(): any
	return {
		input = "gamepad",
		mode = "idle",
		panel = false,
		selected = false,
		railShown = true,
		thawHeld = false,
		cursor = false,
	}
end

local function with(over: { [string]: any }): any
	local s = base()
	for k, v in over do
		s[k] = v
	end
	return s
end

local function shownText(s: any): string
	local r = PadHints.shown(s)
	local out = {}
	for _, k in { "menu", "exit", "close", "thaw" } do
		if r[k] then
			table.insert(out, k)
		end
	end
	return if #out > 0 then table.concat(out, ",") else "-"
end

local function press(key: string, over: { [string]: any }?): any
	local p: any = {
		key = key,
		mode = "idle",
		panel = false,
		selected = false,
		typing = false,
		robloxMenu = false,
		railShown = true,
	}
	local o: { [string]: any } = over or {}
	for k, v in o do
		p[k] = v
	end
	return p
end

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w - EPS and b.x < a.x + a.w - EPS and a.y < b.y + b.h - EPS and b.y < a.y + a.h - EPS
end

local function inside(inner: any, outer: any): boolean
	return inner.x >= outer.x - EPS
		and inner.y >= outer.y - EPS
		and inner.x + inner.w <= outer.x + outer.w + EPS
		and inner.y + inner.h <= outer.y + outer.h + EPS
end

return function(t: any)
	-- AC1 ------------------------------------------------------------------------------------------
	t.test("PAD-02-AC1: the hint input follows Enum.PreferredInput (Gamepad only)", function()
		t.expect(PadHints.input("Gamepad")).toBe("gamepad")
		t.expect(PadHints.input("KeyboardAndMouse")).toBe("keyboard")
		t.expect(PadHints.input("Touch")).toBe("touch")
		t.expect(PadHints.input("MicroGamepad")).toBe("none")
		t.expect(PadHints.input("")).toBe("none")
	end)

	t.test("PAD-02-AC1: no glyph on touch, keyboard and mouse or a remote, in any state", function()
		for _, input in { "touch", "keyboard", "none" } do
			for _, mode in { "idle", "focus" } do
				for _, panel in { false, true } do
					for _, cursor in { false, true } do
						local s = with({ input = input, mode = mode, panel = panel, cursor = cursor })
						t.expect(`{input} {mode} {panel} {cursor}: {shownText(s)}`)
							.toBe(`{input} {mode} {panel} {cursor}: -`)
					end
				end
			end
		end
	end)

	t.test("PAD-02-AC1: gamepad idle: Y on the rail until something is selected or a panel opens", function()
		t.expect(shownText(base())).toBe("menu")
		t.expect(shownText(with({ selected = true }))).toBe("-") -- the selection is on the HUD: Y's job is done
		t.expect(shownText(with({ panel = true }))).toBe("close") -- B closes the panel
		t.expect(shownText(with({ panel = true, selected = true }))).toBe("close")
		t.expect(shownText(with({ railShown = false }))).toBe("-") -- a card covers the rail
		-- the cursor and Thaw do nothing outside focus
		t.expect(shownText(with({ cursor = true, thawHeld = true }))).toBe("menu")
	end)

	t.test("PAD-02-AC1: gamepad focus: B on EXIT; R2 + A beside the cursor while Thaw is not held", function()
		t.expect(shownText(with({ mode = "focus", cursor = true }))).toBe("exit,thaw")
		t.expect(shownText(with({ mode = "focus", cursor = true, thawHeld = true }))).toBe("exit")
		t.expect(shownText(with({ mode = "focus", cursor = false }))).toBe("exit")
		-- no Y in focus (the rail is hidden and the Menu does nothing there)
		t.expect(shownText(with({ mode = "focus", cursor = true, railShown = true }))).toBe("exit,thaw")
	end)

	-- AC2 ------------------------------------------------------------------------------------------
	t.test("PAD-02-AC2: the D-pad and L1 / R1 open the rail in idle with nothing selected", function()
		local keys = {}
		for _, key in InputMap.MENU_OPEN do
			table.insert(keys, key.Name)
			t.expect(`{key.Name} {PadHints.opensRail(press(key.Name))}`).toBe(`{key.Name} true`)
		end
		t.expect(table.concat(keys, " ")).toBe("DPadUp DPadDown DPadLeft DPadRight ButtonL1 ButtonR1")
		-- Y is the Menu action (it toggles), the face buttons and R2 never open it here
		for _, key in { "ButtonY", "ButtonA", "ButtonB", "ButtonX", "ButtonR2", "ButtonL2", "Thumbstick1" } do
			t.expect(`{key} {PadHints.opensRail(press(key))}`).toBe(`{key} false`)
		end
	end)

	t.test("PAD-02-AC2: never in Thaw focus (L1 / R1 stay the power steps), nor over a panel or a selection", function()
		for _, key in { "DPadUp", "DPadDown", "DPadLeft", "DPadRight", "ButtonL1", "ButtonR1" } do
			local cases: { any } = {
				{ name = "focus", over = { mode = "focus" } },
				{ name = "panel", over = { panel = true } },
				{ name = "selected", over = { selected = true } },
				{ name = "typing", over = { typing = true } },
				{ name = "roblox menu", over = { robloxMenu = true } },
				{ name = "rail hidden", over = { railShown = false } },
			}
			for _, case in cases do
				t.expect(`{key} {case.name} {PadHints.opensRail(press(key, case.over))}`)
					.toBe(`{key} {case.name} false`)
			end
		end
	end)

	t.test("PAD-02-AC2: the input map: menu-open keys unbound, L1 / R1 power steps in focus, Y the Menu", function()
		local where: { [string]: { string } } = {}
		for _, ctx in InputMap.CONTEXTS do
			for _, a in ctx.actions do
				for _, key in a.keys do
					where[key.Name] = where[key.Name] or {}
					table.insert(where[key.Name], `{ctx.name}.{a.name}`)
				end
			end
		end
		local function at(k: string): string
			return table.concat(where[k] or {}, ",")
		end
		-- the D-pad is in no context: Roblox's selection navigation gets every press
		for _, k in { "DPadUp", "DPadDown", "DPadLeft", "DPadRight" } do
			t.expect(`{k}:{at(k)}`).toBe(`{k}:`)
		end
		-- in Thaw focus the Power context (above Focus, sinking) owns L1 / R1
		t.expect(at("ButtonL1")).toBe("Power.PowerDown")
		t.expect(at("ButtonR1")).toBe("Power.PowerUp")
		t.expect(InputMap.POWER.sink and InputMap.POWER.priority > InputMap.PLAY.priority).toBe(true)
		-- Y the Menu (no focus action); B Exit; R2 and A (focus) Thaw
		t.expect(at("ButtonY")).toBe("Play.Menu")
		t.expect(at("ButtonB")).toBe("Play.Exit")
		t.expect(at("ButtonR2")).toBe("Play.Thaw")
		t.expect(at("ButtonA")).toBe("Focus.FocusThaw")
	end)

	t.test("PAD-02-AC2: B takes a HUD selection off only in idle with no panel open", function()
		t.expect(PadHints.backsOut("idle", false, true)).toBe(true)
		t.expect(PadHints.backsOut("idle", true, true)).toBe(false) -- B closes the panel instead
		t.expect(PadHints.backsOut("idle", false, false)).toBe(false) -- a card's own selection: the card's
		t.expect(PadHints.backsOut("focus", false, true)).toBe(false) -- B leaves focus
	end)

	-- AC3 ------------------------------------------------------------------------------------------
	t.test("PAD-02-AC3: glyph texts are short and never Xbox names hardcoded over the engine's", function()
		t.expect(PadHints.label("ButtonY", "ButtonY")).toBe("Y")
		t.expect(PadHints.label("ButtonR1", "ButtonRB")).toBe("RB") -- Xbox
		t.expect(PadHints.label("ButtonR1", "ButtonR1")).toBe("R1") -- PlayStation
		t.expect(PadHints.label("ButtonR2", "ButtonRT")).toBe("RT")
		t.expect(PadHints.label("ButtonY", "ButtonTriangle")).toBe("Y") -- too long: the key's short name
		t.expect(PadHints.label("ButtonB", "")).toBe("B")
		t.expect(PadHints.label("ButtonR2", nil)).toBe("R2")
		t.expect(PadHints.label("ButtonSelect", nil)).toBe("Se")
		t.expect(PadHints.width("Y")).toBe(PadHints.GLYPH)
		t.expect(PadHints.width("R2")).toBe(PadHints.GLYPH_WIDE)
		t.expect(PadHints.width(nil)).toBe(PadHints.GLYPH) -- an image
		t.expect(PadHints.TEXT >= 18).toBe(true) -- the phone text floor
	end)

	t.test("PAD-02-AC3: corner glyphs sit inside a 48 px button, clear of its badge dot", function()
		-- the badge dot: 16 px centred 7 px in from the top-right corner (HudController setDot)
		local b = 48
		local dot = { x = b - 7 - 8, y = 7 - 8, w = 16, h = 16 }
		for _, w in { PadHints.GLYPH, PadHints.GLYPH_WIDE } do
			local r = PadHints.corner(b, b, w)
			t.expect(`{w}: inside {inside(r, { x = 0, y = 0, w = b, h = b })}`).toBe(`{w}: inside true`)
			t.expect(`{w}: over the dot {overlaps(r, dot)}`).toBe(`{w}: over the dot false`)
			local right = PadHints.corner(b, b, w, true)
			t.expect(right.x + right.w).toBe(b - PadHints.INSET)
		end
	end)

	t.test("PAD-02-AC3: the EXIT word fits beside its B glyph on every HUD frame", function()
		-- EXIT's text: 20 px on compact frames, else 24 (HudController.relayout); the display font's
		-- capitals are at most 0.65 em wide (a generous offline estimate)
		local word = #UiText.exit
		for _, dev in DEVICES do
			for _, tv in { false, true } do
				local l = layoutOf(dev, tv and dev.large == true)
				local size = if l.compact then 20 else 24
				local need = word * 0.65 * size
				for _, w in { PadHints.GLYPH, PadHints.GLYPH_WIDE } do
					local r, padLeft = PadHints.exitGlyph(l.exit.w, l.exit.h, w)
					local ok = inside(r, { x = 0, y = 0, w = l.exit.w, h = l.exit.h })
						and l.exit.w - padLeft >= need + 4
						and padLeft >= r.x + r.w - EPS
					t.expect(`{dev.name} {w}: {ok}`).toBe(`{dev.name} {w}: true`)
				end
			end
		end
	end)

	t.test("PAD-02-AC3: the R2 + A pair never covers the cursor and stays inside the margin", function()
		local w, h = PadHints.pairSize(PadHints.GLYPH_WIDE, PadHints.GLYPH)
		t.expect(`{w} {h}`).toBe(`{PadHints.GLYPH_WIDE + PadHints.PAIR_GAP + PadHints.GLYPH} {PadHints.GLYPH}`)
		local DOT = 22 -- BeamController's cursor dot
		for _, view in
			{
				{ w = 667, h = 375, tv = false },
				{ w = 1920, h = 1080, tv = false },
				{ w = 1920, h = 1080, tv = true },
			}
		do
			local m = PadHints.margin(view.w, view.h, view.tv)
			local frame = { x = m, y = m, w = view.w - 2 * m, h = view.h - 2 * m }
			for fx = 0, 1, 0.05 do
				for fy = 0, 1, 0.1 do
					local cx, cy = fx * view.w, fy * view.h
					local r = PadHints.thawRect(cx, cy, DOT, w, h, view.w, view.h, m)
					local dot = { x = cx - DOT / 2, y = cy - DOT / 2, w = DOT, h = DOT }
					local tag = `{view.w}x{view.h}{if view.tv then " TV" else ""} at {cx},{cy}`
					t.expect(`{tag}: over the dot {overlaps(r, dot)}`).toBe(`{tag}: over the dot false`)
					-- inside the margin wherever the cursor itself is (the cursor may reach the screen edge)
					if inside(dot, frame) then
						t.expect(`{tag}: inside {inside(r, frame)}`).toBe(`{tag}: inside true`)
					end
				end
			end
		end
		-- a TV keeps 96 px at 1920 x 1080 (5 %), other screens 12 px
		t.expect(PadHints.margin(1920, 1080, true)).toBe(96)
		t.expect(PadHints.margin(667, 375, false)).toBe(12)
	end)

	t.test("PAD-02-AC3 (rev 121 selector): L1 / R1 sit inside the centred selector's end buttons", function()
		-- PowerController draws each plate (an image GLYPH wide, a text up to GLYPH_WIDE) with PadHints.fit
		-- in PowerLayout.glyphs' slots: L1 at the first button's top-left, R1 at the last one's top-right
		local GAP, inset = PowerLayout.GAP, PadHints.INSET
		local MUST_CENTRE = { ["667x375 phone"] = true, ["HD 1080"] = true, ["Console 1080 (Large)"] = true }
		for _, dev in DEVICES do
			local tv = dev.large == true
			local l = layoutOf(dev, tv)
			local s = l.scale
			for _, opts in { { modes = 2 }, { modes = 3 } } do
				local p = PowerLayout.place(l, opts)
				local n = #p.modes
				local ids = if n == 3 then { 1, 2, 3 } else { 1, 2 }
				local tag = `{dev.name} {n}`
				if MUST_CENTRE[dev.name] then
					t.expect(`{tag}: centred {p.centred == true}`).toBe(`{tag}: centred true`)
				end
				-- the buttons keep 12 px between them and under the bar
				local gaps = true
				for i = 2, n do
					gaps = gaps and p.modes[i].x - (p.modes[i - 1].x + p.modes[i - 1].w) >= GAP - EPS
				end
				if p.bar then
					gaps = gaps and p.modes[1].y - (p.bar.y + p.bar.h) >= GAP - EPS
				end
				t.expect(`{tag}: gaps {gaps}`).toBe(`{tag}: gaps true`)
				-- no glyph for any input but the gamepad
				for _, input in { "keyboard", "touch", "none" } do
					t.expect(`{tag} {input}: {#PowerLayout.glyphs(p, ids, input)}`).toBe(`{tag} {input}: 0`)
				end
				local slots = PowerLayout.glyphs(p, ids, "gamepad")
				t.expect(`{tag}: {#slots}`).toBe(`{tag}: 2`)
				local first, last = p.modes[1], p.modes[n]
				for _, w in { PadHints.GLYPH, PadHints.GLYPH_WIDE } do
					local l1 = PadHints.fit(slots[1].rect, w, false)
					local r1 = PadHints.fit(slots[2].rect, w, true)
					local wtag = `{tag} w{w}`
					t.expect(`{wtag}: inside {inside(l1, first)} {inside(r1, last)}`).toBe(`{wtag}: inside true true`)
					t.expect(`{wtag}: outer corners {l1.x - first.x} {last.x + last.w - (r1.x + r1.w)}`)
						.toBe(`{wtag}: outer corners {inset} {inset}`)
					t.expect(`{wtag}: L1 over R1 {overlaps(l1, r1)}`).toBe(`{wtag}: L1 over R1 false`)
					local over = p.bar ~= nil and (overlaps(l1, p.bar) or overlaps(r1, p.bar))
					t.expect(`{wtag}: over the bar {over}`).toBe(`{wtag}: over the bar false`)
					-- inside the frame's margin (the TV-safe 5 % on a TV: the middle 90 % in screen px)
					for _, g in { l1, r1 } do
						local ok = g.x >= l.margin - EPS
							and g.x + g.w <= l.w - l.margin + EPS
							and g.y + g.h <= l.h - l.margin + EPS
						if tv then
							ok = ok
								and g.x * s >= 0.05 * dev.w - 0.5
								and (g.x + g.w) * s <= 0.95 * dev.w + 0.5
								and (g.y + g.h) * s <= 0.95 * dev.h + 0.5
						end
						t.expect(`{wtag}: safe {ok}`).toBe(`{wtag}: safe true`)
					end
				end
			end
		end
	end)

	-- AC3: TV-safe area -----------------------------------------------------------------------------
	t.test("PAD-02-AC3 (TV-safe): on a TV the rail, EXIT and the tool cluster keep 5 % of the screen clear", function()
		local dev = { w = 1919, h = 1021, touch = false, large = true }
		local l = layoutOf(dev, true)
		local s = l.scale
		-- screen px: the middle 90 % of the safe frame
		local minX, maxX = 0.05 * dev.w - 0.5, 0.95 * dev.w + 0.5
		local maxY = dev.h - 0.05 * dev.h + 0.5
		local function screenOk(r: any): boolean
			return r.x * s >= minX and (r.x + r.w) * s <= maxX and (r.y + r.h) * s <= maxY
		end
		for name, r in l.rail do
			t.expect(`rail {name}: {screenOk(r)}`).toBe(`rail {name}: true`)
		end
		t.expect(`EXIT: {screenOk(l.exit)}`).toBe("EXIT: true")
		for _, opts in { { modes = 2 }, { modes = 3 } } do
			local p = PowerLayout.place(l, opts)
			for _, part in { "cluster", "bar" } do
				local r = (p :: any)[part]
				if r then
					t.expect(`{opts.modes} {part}: {screenOk(r)}`).toBe(`{opts.modes} {part}: true`)
				end
			end
			for i, r in p.modes do
				t.expect(`{opts.modes} mode {i}: {screenOk(r)}`).toBe(`{opts.modes} mode {i}: true`)
			end
		end
		-- the margin itself: 5 % of the larger side
		t.expect(l.margin).toBe(HudLayout.marginFor(l.w, l.h, true))
		t.expect(l.margin * s >= 0.05 * dev.w - 0.5).toBe(true)
	end)

	t.test("PAD-02-AC3 (TV-safe): frames that are not a TV are laid out exactly as before", function()
		local function same(a: any, b: any): boolean
			if type(a) ~= "table" or type(b) ~= "table" then
				return a == b
			end
			for k, v in a do
				if not same(v, b[k]) then
					return false
				end
			end
			for k in b do
				if a[k] == nil then
					return false
				end
			end
			return true
		end
		for _, dev in DEVICES do
			local old = layoutOf(dev, nil)
			local off = layoutOf(dev, false)
			t.expect(`{dev.name}: {same(old, off)} {old.margin}`).toBe(`{dev.name}: true 12`)
		end
		t.expect(HudLayout.marginFor(1279, 681, false)).toBe(12)
		t.expect(HudLayout.marginFor(1279, 681, nil)).toBe(12)
	end)
end
