--!strict
-- Gamepad glyph hints and menu discoverability (GAME_SPEC §8 Input map, rev 120; PAD-02). Owner gamepad
-- session 2026-12-05: "Як переходити в меню?" (how do I get to the menu?); the owner pressed the D-pad,
-- R1 and L1 and never Y. Pure: Controllers/PadHintsController draws what `shown` returns and asks
-- `opensRail` / `backsOut` what a press does; tests/PadHints.spec checks it offline.
--
-- Glyphs show only while UserInputService.PreferredInput is Gamepad (the pad was the last input); none
-- on touch, keyboard and mouse, or a MicroGamepad remote. No captions and no sentences:
-- * Menu: ButtonY in the first rail button's top-left corner, in idle while the rail shows, no panel is
--   open and the selection is not on the HUD yet.
-- * Exit: ButtonB at the EXIT button's left end in Thaw focus (the label moves right of it), and on the
--   panel card's Close button in place of its X while a panel is open (B closes it).
-- * Thaw: ButtonR2 and ButtonA side by side beside the gamepad cursor in Thaw focus while neither is
--   held (the pair goes away while the beam heats).
-- * Power: L1 / R1 at the mode control's ends (Logic/PowerLayout.glyphs, Controllers/PowerController).
-- Glyph art is the connected pad's own (UserInputService:GetImageForKeyCode: Xbox or PlayStation); where
-- no image comes back the engine's name for the button, shortened by `label`.
--
-- Menu presses: ButtonY (the Menu action) puts the selection on the first rail button, or takes it off
-- the HUD again (HudController.selectRail). The D-pad and L1 / R1 (Config/InputMap.MENU_OPEN) only put it
-- there, and only in idle with no panel open, nothing selected, no text box focused, no Roblox menu open
-- and the rail shown; once something is selected the D-pad navigates as Roblox does. In Thaw focus none
-- of them touches the menu: L1 / R1 stay the power steps (InputMap.POWER). ButtonB with the selection on
-- the HUD and no panel open takes the selection off (`backsOut`); with a panel open it closes the panel.
--
-- TV-safe area (console, a Large display): the rail, EXIT, the tool cluster and the toast limits keep
-- 5 % of the screen's larger side from the edges (HudLayout.marginFor; the top band sits under Roblox's
-- 87 px console top bar); the glyphs sit inside their buttons, and the cursor's pair keeps the same
-- margin (`thawRect`).

local InputMap = require(script.Parent.Parent.Config.InputMap)

local PadHints = {}

PadHints.GLYPH = 24 -- glyph height; the width of an image or one-character glyph
PadHints.GLYPH_WIDE = 30 -- a two-character text glyph (L1, R2)
PadHints.TEXT = 18 -- glyph text (the phone floor)
PadHints.INSET = 2 -- a corner glyph from its button's edges
PadHints.EXIT_INSET = 6 -- the EXIT glyph from the button's left edge
PadHints.PAIR_GAP = 4 -- between the two glyphs of the pair
PadHints.CURSOR_GAP = 6 -- from the cursor dot to the pair
PadHints.EDGE = 12 -- screen edge margin off a TV
PadHints.TV_SAFE = 0.05 -- console: every edge keeps 5 % of the screen (the middle 90 %)

export type Input = "gamepad" | "keyboard" | "touch" | "none"
export type Rect = { x: number, y: number, w: number, h: number }

-- The hint input from an Enum.PreferredInput name. MicroGamepad (a remote without the face buttons this
-- game uses) gets no glyphs.
function PadHints.input(preferred: string): Input
	if preferred == "Gamepad" then
		return "gamepad"
	elseif preferred == "KeyboardAndMouse" then
		return "keyboard"
	elseif preferred == "Touch" then
		return "touch"
	end
	return "none"
end

export type State = {
	input: Input,
	mode: string, -- HudController.mode(): "idle" | "focus"
	panel: boolean, -- a HUD panel is open
	selected: boolean, -- something is selected (GuiService.SelectedObject)
	railShown: boolean, -- the rail is visible
	thawHeld: boolean, -- Thaw (R2 / A) is held
	cursor: boolean, -- the gamepad cursor shows (Thaw focus)
}

export type Shown = { menu: boolean, exit: boolean, close: boolean, thaw: boolean }

function PadHints.shown(s: State): Shown
	local pad = s.input == "gamepad"
	local idle = s.mode == "idle"
	local focus = s.mode == "focus"
	return {
		menu = pad and idle and s.railShown and not s.panel and not s.selected,
		exit = pad and focus,
		close = pad and s.panel and not focus,
		thaw = pad and focus and s.cursor and not s.thawHeld,
	}
end

-- The keys that only open the rail (InputMap.MENU_OPEN), by KeyCode name.
local OPENS: { [string]: boolean } = {}
for _, key in InputMap.MENU_OPEN do
	OPENS[key.Name] = true
end

export type Press = {
	key: string, -- KeyCode name
	mode: string,
	panel: boolean,
	selected: boolean, -- anything selected
	typing: boolean, -- a TextBox has focus
	robloxMenu: boolean, -- GuiService.MenuIsOpen or the emotes menu (GetEmotesMenuOpen)
	railShown: boolean,
}

-- Whether `key` (a KeyCode name) is one of the keys that only open the rail.
function PadHints.isMenuKey(key: string): boolean
	return OPENS[key] == true
end

-- Whether a D-pad or shoulder press puts the selection on the first rail button.
function PadHints.opensRail(p: Press): boolean
	return OPENS[p.key] == true
		and p.mode == "idle"
		and not p.panel
		and not p.selected
		and not p.typing
		and not p.robloxMenu
		and p.railShown
end

-- Whether the Exit press (B, Q) only takes the selection off the HUD: idle, no panel open, the selection
-- on a HUD button (the rail or the top strip; a card's own buttons are left to that card).
function PadHints.backsOut(mode: string, panel: boolean, selectedOnHud: boolean): boolean
	return mode == "idle" and not panel and selectedOnHud
end

-- Short glyph text where the pad has no image: the engine's string without "Button" when that is one
-- or two characters ("ButtonY" -> "Y", "ButtonRB" -> "RB"), else the KeyCode's own short name.
local SHORT: { [string]: string } = {
	ButtonA = "A",
	ButtonB = "B",
	ButtonX = "X",
	ButtonY = "Y",
	ButtonL1 = "L1",
	ButtonR1 = "R1",
	ButtonL2 = "L2",
	ButtonR2 = "R2",
	ButtonL3 = "L3",
	ButtonR3 = "R3",
	DPadUp = "Up",
	DPadDown = "Dn",
	DPadLeft = "Lt",
	DPadRight = "Rt",
}

function PadHints.label(keyName: string, engine: string?): string
	if engine and engine ~= "" then
		local s = if engine:sub(1, 6) == "Button" then engine:sub(7) else engine
		if #s >= 1 and #s <= 2 then
			return s
		end
	end
	local short = SHORT[keyName]
	if short then
		return short
	end
	local s = if keyName:sub(1, 6) == "Button" then keyName:sub(7) else keyName
	return s:sub(1, 2)
end

-- A glyph's width: an image or one character is square, two characters take GLYPH_WIDE.
function PadHints.width(text: string?): number
	if text == nil or #text <= 1 then
		return PadHints.GLYPH
	end
	return PadHints.GLYPH_WIDE
end

-- A corner glyph `w` wide in a button `bw` x `bh` (its own px): top-left, or top-right with `right`.
function PadHints.corner(bw: number, _bh: number, w: number, right: boolean?): Rect
	local g, inset = PadHints.GLYPH, PadHints.INSET
	return { x = if right then bw - inset - w else inset, y = inset, w = w, h = g }
end

-- A glyph `w` wide in a glyph slot `slot` (Logic/PowerLayout.glyphs' L1 / R1 rects, GLYPH_WIDE wide):
-- at the slot's left end, or its right end with `right` (R1 keeps the last button's outer corner), so
-- an image glyph (GLYPH) and a text glyph (up to GLYPH_WIDE) both stay inside the slot.
function PadHints.fit(slot: Rect, w: number, right: boolean?): Rect
	return { x = if right then slot.x + slot.w - w else slot.x, y = slot.y, w = w, h = slot.h }
end

-- The EXIT glyph `w` wide in an EXIT button `bw` x `bh`: at its left end, vertically centred; the
-- label's left padding so the word sits centred in the rest.
function PadHints.exitGlyph(_bw: number, bh: number, w: number): (Rect, number)
	local g = PadHints.GLYPH
	local x = PadHints.EXIT_INSET
	return { x = x, y = (bh - g) / 2, w = w, h = g }, x + w
end

-- The thaw pair's box for glyphs `w1` and `w2` wide (each glyph on its own plate, PAIR_GAP apart).
function PadHints.pairSize(w1: number, w2: number): (number, number)
	return w1 + PadHints.PAIR_GAP + w2, PadHints.GLYPH
end

-- The screen margin the cursor's pair keeps (screen px): 5 % of the larger side on a TV, else EDGE.
function PadHints.margin(viewW: number, viewH: number, tv: boolean): number
	if tv then
		return math.max(PadHints.EDGE, math.ceil(PadHints.TV_SAFE * math.max(viewW, viewH)))
	end
	return PadHints.EDGE
end

-- Where the thaw pair goes (screen px) for the cursor dot centred at (cx, cy), `dot` px wide, in a view
-- `viewW` x `viewH`: right of the dot, vertically centred on it; left of it where the right side would
-- leave the margin; pulled inside the margin vertically. Never over the dot.
function PadHints.thawRect(
	cx: number,
	cy: number,
	dot: number,
	pw: number,
	ph: number,
	viewW: number,
	viewH: number,
	margin: number
): Rect
	local half = dot / 2
	local gap = PadHints.CURSOR_GAP
	local x = cx + half + gap
	if x + pw > viewW - margin then
		x = cx - half - gap - pw
	end
	local y = math.clamp(cy - ph / 2, margin, math.max(margin, viewH - margin - ph))
	return { x = x, y = y, w = pw, h = ph }
end

return PadHints
