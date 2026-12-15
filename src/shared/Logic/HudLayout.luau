--!strict
-- HUD placement (GAME_SPEC §8, CORE-08). Pure: given the safe frame of a screen, the UI scale and
-- the input type, returns where each HUD element goes and which screen areas Roblox reserves, all in
-- logical px (screen px divided by the scale) inside the CoreUI safe frame. The HUD controller places
-- elements from this table and tests/Ui.spec checks it on many screen sizes.
--
-- Reserved zones (roblox-ui-layout skill §1, measured in Studio 0.747): touch thumbstick and jump keep
-- boxes (phone: short side <= 500 px; larger touch screens get the large controls), the chat window
-- (desktop and tablets; phones start with it hidden) and the player list column (desktop, tablet).
--
-- Placement follows the screen, not the active input: a screen that takes touch keeps the touch keep
-- boxes free and its touch scale even while a keyboard is in use, because the touch controls can come
-- back with the next tap. The HUD used to follow PreferredInput and jumped about 130 px whenever the
-- player switched between WASD and touch (owner report, 2026-12-04). Only space is kept free here; no
-- touch UI is shown for a keyboard player.

local UiSizes = require(script.Parent.UiSizes)

local HudLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }

export type Input = {
	stripOverlap: number?, -- physical px without a real top bar inset
	w: number, -- safe frame, screen px
	h: number,
	scale: number, -- UIScale of the HUD (HudLayout.scaleFor with the placement touch flag)
	touch: boolean, -- UserInputService.PreferredInput is Touch (the active input)
	touchCapable: boolean?, -- UserInputService.TouchEnabled: placement keeps the touch keep boxes (nil: touch)
	chatWidthScale: number?, -- TextChatService.ChatWindowConfiguration.WidthScale (default 1)
	tvSafe: boolean?, -- a TV-class display (GuiService.ViewportDisplaySize Large): the TV-safe margin
	-- B68 portrait (owner 2026-12-10, "це поломано"): top-strip buttons that do not fit Roblox's bar on a
	-- portrait frame (HudLayout.barSlots) go to the top of the rail column ("Settings with the other
	-- buttons") instead of floating under the top band. compute places them only where that column fits.
	lead: number?,
}

export type Layout = {
	w: number, -- logical safe frame
	h: number,
	scale: number,
	compact: boolean, -- phone-sized logical frame (short or narrow)
	touch: boolean, -- the active input is touch
	touchCapable: boolean, -- the screen takes touch: the placement keeps the touch keep boxes free
	captions: boolean, -- rail captions shown (large screens; never under 18 px on a touch screen)
	button: number,
	gap: number,
	margin: number,
	rail: { [string]: Rect },
	railRows: number,
	railCols: number,
	lead: { Rect }, -- B68 portrait: the top-strip buttons placed atop the rail column (empty: none)
	portrait: boolean, -- a touch frame taller than wide
	-- B68 (owner 2026-12-10, image 48: "on small screens make these smaller, they are not buttons to
	-- tap; or put them to the side, right"): on phones (short side 500 px or less) the Coins pill, the
	-- Heat counter and the boost chips are compact info chips stacked at the top right; tablets and
	-- desktops keep the top centre
	infoRight: boolean,
	exit: Rect,
	coinsTop: number,
	coinsHeight: number,
	centreMinLeft: number, -- centred items (coins, chips, toasts) start right of this
	centreMaxRight: number, -- and end left of this (the player list column)
	chipsTop: number,
	chipHeight: number,
	toastTop: number, -- top edge of the first toast (toasts stack down) ...
	toastBottom: number?, -- ... or, on phones, the bottom edge (bottom centre, clear of the avatar)
	toastMinLeft: number,
	toastMaxRight: number,
	toastMaxWidth: number,
	reserved: { [string]: Rect },
}

-- No Zones button since 2026-12-04 (zones unlock at their frost barrier). Achievements (rev 111, in the
-- place of rev 85's Field Notes button) comes last, so where three rows fit the four older buttons keep
-- their spots.
HudLayout.RAIL_ORDER = { "Collection", "Album", "Upgrades", "Shop", "Items", "Achievements" }

-- The panel a name opens (G2 D3: HudController.open("Bestiary") built an empty stub panel; the rail key is
-- "Album"). `known`: the registered panels by key; `shown`: their display names by key (UiText.rail). A
-- registered key opens itself; a display name opens its key; anything else opens nothing (nil).
function HudLayout.panelKey(name: any, known: { [string]: any }, shown: { [string]: string }): string?
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if known[name] ~= nil then
		return name
	end
	for key, text in shown do
		if text == name and known[key] ~= nil then
			return key
		end
	end
	return nil
end

local MARGIN = 12
local TOP = 8
HudLayout.CAPTION_SIZE = 16
-- Rev 120 (PAD-02, owner rule "TV-safe area on console"): on a TV-class display every edge keeps 5 % of
-- the screen clear (the middle 90 %, roblox-ui-layout §5: 96 px left and right at 1920 x 1080). One
-- margin for all four edges (the larger side's 5 %): the rail, EXIT, the focus tool cluster
-- (Logic/PowerLayout) and the rare-find banner all place from `margin`.
HudLayout.TV_SAFE = 0.05

-- The edge margin of the logical frame `w` x `h`: MARGIN, or the TV-safe share on a TV.
function HudLayout.marginFor(w: number, h: number, tvSafe: boolean?): number
	if tvSafe then
		return math.max(MARGIN, math.ceil(HudLayout.TV_SAFE * math.max(w, h)))
	end
	return MARGIN
end

-- Gap between buttons: the spec's 14 px at 64 px, else max(12, 0.2 x size) (§8 gap rule).
function HudLayout.gapFor(button: number): number
	return if button >= 64 then math.max(14, math.ceil(0.2 * button)) else math.max(12, math.ceil(0.2 * button))
end

-- The HUD scale for a screen (roblox-ui-layout §4): 1 on phones, 1.5 on a TV-class display.
-- Touch screens whose safe frame's short side is over 500 px (tablets) grow towards the skill's 1.7
-- with their height (short side / 450, so an iPad gets 1.69); a flat 1.7 left a 959 x 541 tablet
-- only 564 logical px between the chat window and the player list. Desktop grows with the window
-- height up to 1.25 (the skill's chunky-genre desktop factor): at 1 a 1080p HUD read small (CORE-08
-- judges, rounds 1-3), while a 710 px laptop window stays at 1.
function HudLayout.scaleFor(w: number, h: number, touch: boolean, largeDisplay: boolean): number
	if largeDisplay then
		return 1.5
	end
	local short = math.min(w, h)
	if touch and short > 500 then
		return math.clamp(short / 450, 1, 1.7)
	end
	if not touch then
		return math.clamp(h / 820, 1, 1.25)
	end
	return 1
end

-- Tablets narrow the default chat window so the centre column (Coins, chips, toasts) stays centred
-- on the screen instead of being pushed right by it (CORE-08 visual debt).
function HudLayout.chatWidthScaleFor(w: number, h: number, touch: boolean): number
	return if touch and math.min(w, h) > 500 then 0.75 else 1
end

-- Leave space for the six desktop buttons without crowding Trophies against the bottom edge.
-- Keep the full chat height on touch screens, short windows and TVs.
function HudLayout.chatHeightScaleFor(h: number, touch: boolean, tvSafe: boolean?): number
	return if not touch and not tvSafe and h >= 720 then 0.75 else 1
end

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The touch flag that placement uses: the screen takes touch, or touch is the active input.
function HudLayout.placesTouch(input: Input): boolean
	return input.touch or input.touchCapable == true
end

function HudLayout.reserved(input: Input): { [string]: Rect }
	local s = input.scale
	local W, H = input.w, input.h -- screen px
	local out: { [string]: Rect } = {}
	local touch = HudLayout.placesTouch(input)
	local small = touch and math.min(W, H) <= 500
	if touch then
		local tw, th = if small then 110 else 215, if small then 100 else 195
		local jw, jh = if small then 95 else 170, if small then 90 else 210
		out.thumbstick = rect(0, (H - th) / s, tw / s, th / s)
		out.jump = rect((W - jw) / s, (H - jh) / s, jw / s, jh / s)
	end
	if not small then
		-- default chat window: 8 px in, 12 px under the bar, width min(0.4 W, 475) x WidthScale,
		-- list 0.25 H + input 45
		local cw = math.min(0.4 * W, 475) * (input.chatWidthScale or 1)
		local height = HudLayout.chatHeightScaleFor(H, touch, input.tvSafe)
		out.chat = rect(8 / s, 12 / s, cw / s, (0.25 * H * height + 45) / s)
		-- player list column, top-right (desktop and tablet)
		out.playerList = rect((W - 210) / s, 0, 210 / s, (H / 2) / s)
	end
	return out
end

-- B68 compact info chips (phones): the Coins pill and the Heat counter 28 px tall (was 44, -36 %) with
-- a 20 px number and icon, thinner padding; boost chips 24 px (was 36, -33 %) with 18 px text (the
-- phone floor) and a 1 px rim. Both read as status, not as buttons.
HudLayout.COMPACT_COINS = 28
HudLayout.COMPACT_BOOST = 24
HudLayout.COMPACT_TEXT = 18 -- boost chip text on phones (Theme.size.textMin)
HudLayout.COMPACT_RIM = 1 -- px: the compact chips' rim (larger screens keep Kit.frost's 2 px)
-- B68 portrait: the rail column keeps up to this much more than the gap from the thumbstick's keep
-- box where the frame has the room (owner: "the rail sits close to the thumbstick")
HudLayout.PORTRAIT_STICK_CLEAR = 24

function HudLayout.compute(input: Input): Layout
	local s = input.scale
	local inset = (input.stripOverlap or 0) / s
	local statsTop = TOP + inset
	local w, h = input.w / s, input.h / s
	local compact = h < 500 or w < 600
	local margin = HudLayout.marginFor(w, h, input.tvSafe)
	local touchCapable = HudLayout.placesTouch(input)
	local portrait = touchCapable and h > w
	-- B68: a phone (a touch screen whose short side is 500 px or less, Roblox's small touch controls):
	-- compact info chips at the top right; tablets and desktops keep the top-centre stats
	local phone = touchCapable and math.min(input.w, input.h) <= 500
	-- the caption floor belongs to the screen too: captions change the button size, so they must not
	-- follow the active input
	local captions = not compact and (not touchCapable or HudLayout.CAPTION_SIZE * s >= 18)
	-- captioned rail buttons get 72 px so a 16 px caption sits under the icon with room (64 was tight)
	local button = if compact then 48 elseif captions then 72 else 64
	local reserved = HudLayout.reserved(input)

	-- left rail: as tall as fits between the chat window and the thumbstick keep box; a grid when
	-- the frame is too short for one column (phones), read row by row in RAIL_ORDER, only the last
	-- row short
	local count = #HudLayout.RAIL_ORDER
	local function column(size: number): (number, number, number, number)
		local g = HudLayout.gapFor(size)
		local t = margin + inset
		if reserved.chat then
			t = math.max(t, reserved.chat.y + reserved.chat.h + g)
		end
		local lim = if reserved.thumbstick then reserved.thumbstick.y - g else h - margin
		return g, t, lim, math.clamp(math.floor((lim - t + g) / (size + g)), 1, count)
	end
	local gap, top, limit, fit = column(button)
	-- §8: captions only "where the screen is tall enough". G2 judge 2026-12-10: a 1365 x 710 laptop
	-- screen (a 652 px safe frame under the top bar) wrapped the captioned column into 2 + 2 + 1 with
	-- Trophies alone in a third row; the uncaptioned 64 px column fits there, so the captions go instead
	if captions and fit < count then
		local g2, t2, lim2, fit2 = column(64)
		if fit2 >= count then
			captions, button = false, 64
			gap, top, limit, fit = g2, t2, lim2, fit2
		end
	end
	-- Use the smallest grid that fits. On short portrait screens reserve a spot for Settings
	-- above the grid if the top bar cannot hold it and the full column would crowd the stick.
	local wantedLead = if portrait then math.max(0, math.floor(input.lead or 0)) else 0
	if wantedLead > 0 and fit == count and (count + wantedLead) * (button + gap) - gap > limit - top then
		fit -= 1
	end
	local cols = math.ceil(count / fit)
	local rows = math.ceil(count / cols)
	local railH = rows * button + (rows - 1) * gap
	-- B68: compact info chips on phones (COMPACT_COINS; rev 107's 44 px before)
	local coinsHeight = if phone then HudLayout.COMPACT_COINS elseif compact then 44 else 52
	-- B68 portrait: the top-strip buttons that miss the bar (`lead`) top the rail column where the
	-- column, one gap per button more, still ends a gap over the thumbstick's keep box
	local leadN = wantedLead
	local colH = railH + leadN * (button + gap)
	local stickRoom = if portrait and reserved.thumbstick then HudLayout.PORTRAIT_STICK_CLEAR else 0
	if leadN > 0 and colH > limit - top + 1e-6 then
		leadN, colH = 0, railH
	end
	if rows == count or leadN > 0 then
		if portrait then
			-- Keep a clear area above the portrait column for the info band and popups. Retain the
			-- thumbstick gap, plus PORTRAIT_STICK_CLEAR where the frame allows it.

			local hi = math.max(top, limit - colH)
			local room = math.max(0, limit - colH - top)
			local offset = if cols == 1 then room * 0.75 else room / 2
			top = math.clamp(top + offset, top, math.max(top, math.min(hi, limit - stickRoom - colH)))
		else
			-- one column: centre it vertically when there is room (§8 "left rail"), in the frame below the
			-- Coins pill (rev 85: five buttons centred on the whole frame rose into the top-centre stack
			-- under the pill on a 320 px portrait frame; under a chat window nothing changes)
			local below = if touchCapable or input.tvSafe then statsTop + coinsHeight else 0
			top = math.clamp((below + h - colH) / 2, top, math.max(top, limit - colH))
		end
	end
	local lead: { Rect } = {}
	for i = 1, leadN do
		lead[i] = rect(margin, top + (i - 1) * (button + gap), button, button)
	end
	top += leadN * (button + gap)
	local rail: { [string]: Rect } = {}
	for i, name in HudLayout.RAIL_ORDER do
		local row = (i - 1) // cols
		local col = (i - 1) % cols
		rail[name] = rect(margin + col * (button + gap), top + row * (button + gap), button, button)
	end
	local railRight = margin + cols * button + (cols - 1) * gap

	-- Thaw focus EXIT: bottom-left above the thumbstick keep box (the rail is hidden in focus)
	local exitH = button
	local exitW = button * 2
	local exitBottom = if reserved.thumbstick then reserved.thumbstick.y - gap else h - margin
	local exit = rect(margin, exitBottom - exitH, exitW, exitH)

	-- centred column: Coins pill, boost chips, toasts; kept right of the rail and the chat window
	-- A portrait grid below the info stack can use its second column without narrowing Coins and boosts.
	local infoBottom = statsTop + coinsHeight + 2 * (HudLayout.COMPACT_BOOST + gap)
	local centreMinLeft = (if portrait and top >= infoBottom then margin + button else railRight) + gap
	if reserved.chat then
		centreMinLeft = math.max(centreMinLeft, reserved.chat.x + reserved.chat.w + gap)
	end
	local chipHeight = if phone then HudLayout.COMPACT_BOOST elseif compact then 36 else 38
	local chipsTop = statsTop + coinsHeight + 12
	local toastTop = chipsTop + chipHeight + 12
	local rightLimit = if reserved.playerList then reserved.playerList.x - gap else w - margin

	-- toasts: under the chips on large screens; on phones at the bottom centre between the touch
	-- controls, because the top column put them over the avatar's head (CORE-08 visual debt)
	local toastBottom: number? = nil
	local toastMinLeft, toastMaxRight = centreMinLeft, rightLimit
	if compact then
		toastBottom = h - 14
		toastMinLeft = (if reserved.thumbstick then reserved.thumbstick.w else 0) + gap
		toastMinLeft = math.max(toastMinLeft, margin)
		toastMaxRight = (if reserved.jump then reserved.jump.x else w) - gap
		toastMaxRight = math.min(toastMaxRight, w - margin)
		if toastMaxRight - toastMinLeft < 240 then
			-- On portrait screens the touch controls leave too little room for words.
			toastBottom = math.min(
				if reserved.thumbstick then reserved.thumbstick.y else h,
				if reserved.jump then reserved.jump.y else h
			) - gap
			toastMinLeft, toastMaxRight = railRight + gap, w - margin
		end
	end
	local toastMaxWidth = math.min(480, toastMaxRight - toastMinLeft)
	-- keep toasts centred on the screen when the column is wide enough
	local symmetric = math.min(2 * (w / 2 - toastMinLeft), 2 * (toastMaxRight - w / 2))
	if symmetric >= 240 then
		toastMaxWidth = math.min(toastMaxWidth, symmetric)
	end

	return {
		w = w,
		h = h,
		scale = s,
		compact = compact,
		touch = input.touch,
		touchCapable = touchCapable,
		captions = captions,
		button = button,
		gap = gap,
		margin = margin,
		rail = rail,
		railRows = rows,
		railCols = cols,
		lead = lead,
		portrait = portrait,
		infoRight = phone,
		exit = exit,
		coinsTop = statsTop,
		coinsHeight = coinsHeight,
		centreMinLeft = centreMinLeft,
		centreMaxRight = rightLimit,
		chipsTop = chipsTop,
		chipHeight = chipHeight,
		toastTop = toastTop,
		toastBottom = toastBottom,
		toastMinLeft = toastMinLeft,
		toastMaxRight = toastMaxRight,
		toastMaxWidth = toastMaxWidth,
		reserved = reserved,
	}
end

-- The icon box of a rail button (HudController: 0.5 of a captioned button at 0.36 down, else 0.68
-- centred). Spec rev 107 (owner 2026-12-05: "the Notes button is broken, remove the red count"): no
-- HUD button carries a count badge any more, so every icon keeps this box (the badge's shrunk and moved
-- clipboard of Codex audit 2026-12-05 N3 is gone with it).
function HudLayout.iconBox(button: number, captions: boolean): Rect
	local s = button * (if captions then 0.5 else 0.68)
	local cy = button * (if captions then 0.36 else 0.5)
	return rect((button - s) / 2, cy - s / 2, s, s)
end

-- Top-bar strip (TopbarSafeInsets, screen px, no UIScale): its buttons left to right, then the status
-- chips right-aligned in what is left. Rev 22-167 also held the Daily reward button; spec rev 168
-- (owner 2026-12-10) removed the daily reward and its button.
HudLayout.TOP_ORDER = { "Home", "Settings" }
HudLayout.TOP_BUTTON = 48 -- the touch floor, even where the strip is shorter

export type TopStrip = {
	button: number,
	gap: number,
	buttons: { [string]: Rect },
	chipsLeft: number, -- the status chips fit between these two x positions
	chipsRight: number,
	chipsY: number, -- the centre line of the chip row
	chipHeight: number, -- the status chips' height: the button's, or COMPACT_CHIP (audit C4)
	chipLines: boolean, -- a chip's second line may show (only at the button's height)
	chipsShown: boolean, -- false: no room for the chips below a short frame's bar (audit C4), hidden
	-- B68 portrait: the chips stack one a row, right-aligned at chipsRight, the first centred on chipsY;
	-- chipsFit of them fit above the play area (the rest hide, Core Ice first)
	chipsStack: boolean?,
	chipsFit: number?,
	overflow: boolean, -- some of it sits in the column below the bar (narrow strips)
	fits: boolean, -- false only when no overflow arrangement fits the room (then the buttons fold)
	-- Codex audit 2026-12-05c #7, no arrangement fits: the More button in the bar's last slot, and the
	-- buttons folded into it (in TOP_ORDER), whose `buttons` rects are its menu, shown only while open
	more: Rect?,
	folded: { string }?,
}

-- Where an overflow column may go below the bar, in strip px: right of `left` (the rail and the
-- centred stack's left edge), between `top` (under the Coins pill and the boost row) and `bottom`
-- (over the jump button). Codex audit 2026-12-05 C4: on phones also beside the jump button, between
-- `sideLeft` (clear of the thumbstick) and `sideRight` (its keep box), down to `floor` (over the
-- bottom toast); nil where there is no such side room.
export type StripRoom = {
	stormPocket: Rect?, -- under the short landscape rail, between touch controls
	left: number,
	top: number,
	bottom: number,
	sideLeft: number?,
	sideRight: number?,
	floor: number?,
	-- audit 05c #7: the frame's left edge plus the margin; the folded menu's rows may reach it
	menuLeft: number?,
	-- B68 portrait: the main layout's spots atop the rail column for the buttons that miss the bar
	-- (Layout.lead, in strip px)
	lead: { Rect }?,
	portrait: boolean?, -- B68: a portrait frame stacks the status chips (`topStrip`)
	playTop: number?, -- B68 portrait: the play area's top (HudLayout.playArea); the status chips end above it
}

-- Status chips need this much of the bar beside the buttons: the weather chip without its second
-- line ("Aurora Night", about 182 px) and a little slack.
HudLayout.TOP_CHIPS_MIN = 200
-- One phone toast (HudController.toast: a 26 px badge, 6 px padding top and bottom), a little slack.
HudLayout.TOAST_LINE = 40
-- Status chips where 48 px ones do not fit under the overflow: one line (the 20 px name; the 18 px
-- second line needs the full height).
HudLayout.COMPACT_CHIP = 36
-- B68 portrait (owner: the zone-event chips sat over the character): the status chips under a
-- portrait frame's info stack, one line at 18 px, stacked at the right edge; at most this many show
-- (Core Ice and the weather)
HudLayout.PORTRAIT_CHIP = 28
HudLayout.STATUS_CHIPS = 2

-- How many TOP_BUTTON buttons fit the bar strip `w` px wide (MARGIN each side, the gap rule).
function HudLayout.barSlots(w: number): number
	local button = HudLayout.TOP_BUTTON
	local gap = HudLayout.gapFor(button)
	return math.clamp(math.floor((w - 2 * MARGIN + gap) / (button + gap)), 0, #HudLayout.TOP_ORDER)
end

-- Some Studio clients never supply a top inset. Their TopbarSafeInsets
-- frame is the entire screen even after the join timeout. Reserve one row
-- without changing the viewport or the coordinates of a centred panel.
function HudLayout.stripHeight(real: boolean, height: number, offset: number): (number, number)
	if real then
		return height, 0
	end
	local fallback = HudLayout.TOP_BUTTON + 10
	return fallback, math.max(0, fallback - math.max(0, offset))
end

-- B68 portrait: how many top-strip buttons the main layout places atop the rail column for a bar
-- strip `w` px wide (HudLayout.compute `lead`): those that miss the bar.
function HudLayout.leadCount(w: number): number
	return #HudLayout.TOP_ORDER - HudLayout.barSlots(w)
end

-- The room below the bar for the main layout `layout` whose frame's origin is (ox, oy) in strip px
-- (Hud.AbsolutePosition - HudTop.AbsolutePosition): right of the centred column's left edge, under
-- the boost row, over the jump button's keep box; on phones (toasts at the bottom) also beside it.
-- `bandBottom` (logical px, HudLayout.stats `bottom`; spec rev 91): the top band's lower edge when it
-- reaches below the boost row's line (the boost row under the Heat counter); nil keeps the boost line.
function HudLayout.stripRoom(layout: Layout, ox: number, oy: number, bandBottom: number?): StripRoom
	local l = layout
	local s = l.scale
	local jump, stick = l.reserved.jump, l.reserved.thumbstick
	local bottom = if jump then jump.y - l.gap else l.h - MARGIN
	-- B68: on phones the boost line may hold the Heat counter, now taller than a boost chip (the Coins
	-- pill's 28 px against 24), so the room starts under the taller and the strip does not shift
	-- when the counter moves to that line
	local line = if l.compact then math.max(l.chipHeight, l.coinsHeight) else l.chipHeight
	local band = math.max(l.chipsTop + line, bandBottom or 0)
	if l.portrait and bandBottom then
		-- B68 portrait: the band as drawn (the info row, the boost stack and its tip), so the status
		-- chips sit right under the info row while no boost shows
		band = math.max(l.coinsTop + l.coinsHeight, bandBottom)
	end
	local room: StripRoom = {
		left = ox + l.centreMinLeft * s,
		top = oy + (band + l.gap) * s,
		bottom = oy + bottom * s,
		menuLeft = ox + MARGIN * s,
		portrait = l.portrait,
	}
	if l.portrait then
		room.playTop = oy + HudLayout.playArea(l).y * s
	end
	if #l.lead > 0 then
		local lead: { Rect } = {}
		for i, r in l.lead do
			lead[i] = rect(ox + r.x * s, oy + r.y * s, r.w * s, r.h * s)
		end
		room.lead = lead
	end
	if jump and stick and l.toastBottom then
		local right = math.min(l.centreMinLeft, jump.x) - l.gap
		local top = 0
		for _, r in l.rail do
			top = math.max(top, r.y + r.h + l.gap)
		end
		if
			(right - stick.x - stick.w - l.gap) * s >= 190
			and (l.toastBottom - HudLayout.TOAST_LINE - l.gap - top) * s >= HudLayout.TOP_BUTTON
		then
			room.stormPocket = rect(ox + right * s - 190, oy + top * s, 190, HudLayout.TOP_BUTTON)
		end
	end
	if jump and l.toastBottom then
		local left = math.max(l.centreMinLeft, if stick then stick.x + stick.w + l.gap else MARGIN)
		room.sideLeft = ox + left * s
		room.sideRight = ox + (jump.x - l.gap) * s
		room.floor = oy + (l.toastBottom - HudLayout.TOAST_LINE - l.gap) * s
	end
	return room
end

-- topStrip's last resort (audit 05c #7): `slots` buttons fit in the bar. The shown buttons fill them
-- in TOP_ORDER; when there are more, the last slot is More and the others are its menu: rows of up to
-- the room's width, right-aligned to More's right edge, starting just under the bar. Nothing goes
-- below the bar at rest; the status chips hide.
local function fold(w: number, h: number, r: StripRoom, slots: number, shown: { [string]: boolean }?): TopStrip
	local button = HudLayout.TOP_BUTTON
	local gap = HudLayout.gapFor(button)
	local y = math.max(0, (h - button) / 2)
	slots = math.max(slots, 1)
	local list: { string } = {}
	for _, name in HudLayout.TOP_ORDER do
		if shown == nil or shown[name] == true then
			table.insert(list, name)
		end
	end
	local buttons: { [string]: Rect } = {}
	local inBar = if #list <= slots then #list else slots - 1
	for i = 1, inBar do
		buttons[list[i]] = rect(MARGIN + (i - 1) * (button + gap), y, button, button)
	end
	local more: Rect? = nil
	local folded: { string }? = nil
	if #list > slots then
		local m = rect(MARGIN + (slots - 1) * (button + gap), y, button, button)
		local names: { string } = {}
		local right = m.x + button
		local cols = math.clamp(math.floor((right - (r.menuLeft or MARGIN) + gap) / (button + gap)), 1, #list - inBar)
		for j = inBar + 1, #list do
			local k = j - inBar - 1
			local row, col = k // cols, k % cols
			local inRow = math.min(cols, #list - inBar - row * cols)
			local x = right - inRow * button - (inRow - 1) * gap + col * (button + gap)
			buttons[list[j]] = rect(x, h + TOP + row * (button + gap), button, button)
			table.insert(names, list[j])
		end
		more, folded = m, names
	end
	local edge = w - MARGIN
	return {
		button = button,
		gap = gap,
		buttons = buttons,
		chipsLeft = edge,
		chipsRight = edge,
		chipsY = h + TOP + button / 2,
		chipHeight = button,
		chipLines = false,
		chipsShown = false,
		overflow = true,
		fits = false,
		more = more,
		folded = folded,
	}
end

-- The strip `w` x `h`. Where the buttons and TOP_CHIPS_MIN of chips fit in the bar, all of it sits
-- there. Narrower strips (portrait phones: Roblox's own buttons leave 112 px on a 320 px screen, and
-- the chips covered Home, Settings and Daily) keep the buttons that fit in the bar; the rest stack in
-- a column at the right edge below the bar (`room`), and the chips go right-aligned under them.
-- Codex audit 2026-12-05 C4: that column ignored the room's bottom, so on a short touch frame (540 x
-- 245 under a 150 px strip) Daily reached into the jump button's area. Now the first arrangement that
-- fits the room is used: the column with the chips under it (portrait phones, unchanged); the buttons
-- in a row with the chips under it; the same two with COMPACT_CHIP chips on one line; the row without
-- the chips; the row beside the jump button, down to the bottom toast, without the chips. Buttons stay
-- 48 px with the gap rule; the chips hide, never shrink below the text floor, when there is no room.
-- Codex audit 2026-12-05c #7: when none of them fits (540 x 210 under a 100 or 150 px strip), the last
-- one was still used and Daily sat on the bottom toast. Now the last resort folds: the bar keeps the
-- shown buttons that fit and its last slot holds More (an icon, no text); the rest are its menu, a row
-- right-aligned under the bar that shows only while it is open (`fold`). `shown` (default: all) names
-- the buttons visible now: Thaw focus shows only Home, which then needs no More.
function HudLayout.topStrip(w: number, h: number, room: StripRoom?, shown: { [string]: boolean }?): TopStrip
	local button = HudLayout.TOP_BUTTON
	local gap = HudLayout.gapFor(button)
	local y = math.max(0, (h - button) / 2)
	local order = HudLayout.TOP_ORDER
	local buttons: { [string]: Rect } = {}
	local rowEnd = MARGIN + #order * button + (#order - 1) * gap
	if rowEnd + gap + HudLayout.TOP_CHIPS_MIN + MARGIN <= w then
		local x = MARGIN
		for _, name in order do
			buttons[name] = rect(x, y, button, button)
			x += button + gap
		end
		return {
			button = button,
			gap = gap,
			buttons = buttons,
			chipsLeft = x - gap + MARGIN,
			chipsRight = w - MARGIN,
			chipsY = h / 2,
			chipHeight = button,
			chipLines = true,
			chipsShown = true,
			overflow = false,
			fits = true,
		}
	end
	local r: StripRoom = room or { left = MARGIN, top = h + TOP, bottom = math.huge }
	local inBar = math.clamp(math.floor((w - 2 * MARGIN + gap) / (button + gap)), 0, #order)
	for i = 1, inBar do
		buttons[order[i]] = rect(MARGIN + (i - 1) * (button + gap), y, button, button)
	end
	local n = #order - inBar -- 0 when the buttons fit the bar but the chips do not
	local edge = w - MARGIN
	-- B68 portrait (owner 2026-12-10, "це поломано": Settings floated mid-right under the top band and
	-- the zone-event chips sat over the character): the buttons that miss the bar take the main layout's
	-- spots atop the rail column (`room.lead`), and the status chips stack small (PORTRAIT_CHIP, one line)
	-- at the right edge one gap under the info band, shown only where STATUS_CHIPS of them fit the room
	local lead = r.lead
	if r.portrait and (n == 0 or (lead ~= nil and #lead >= n)) then
		for j = 1, n do
			buttons[order[inBar + j]] = (lead :: { Rect })[j]
		end
		local chip = HudLayout.PORTRAIT_CHIP
		local limit = math.min(r.bottom, r.playTop or r.bottom)
		local fit = math.clamp(math.floor((limit - r.top + gap + 1e-6) / (chip + gap)), 0, HudLayout.STATUS_CHIPS)
		return {
			button = button,
			gap = gap,
			buttons = buttons,
			chipsLeft = r.left,
			chipsRight = edge,
			chipsY = r.top + chip / 2,
			chipHeight = chip,
			chipLines = false,
			chipsShown = edge - r.left >= HudLayout.TOP_CHIPS_MIN - 1e-6 and fit > 0,
			chipsStack = true,
			chipsFit = fit,
			overflow = true,
			fits = true,
		}
	end
	local chipsWide = edge - r.left >= HudLayout.TOP_CHIPS_MIN
	local row = math.max(n, 1)
	local small = HudLayout.COMPACT_CHIP
	-- chip: the chips' height under the grid (0: hidden)
	type Way = { cols: number, right: number?, left: number?, bottom: number?, chip: number }
	local ways: { Way } = {
		{ cols = 1, right = edge, left = r.left, bottom = r.bottom, chip = button },
		{ cols = row, right = edge, left = r.left, bottom = r.bottom, chip = button },
		{ cols = 1, right = edge, left = r.left, bottom = r.bottom, chip = small },
		{ cols = row, right = edge, left = r.left, bottom = r.bottom, chip = small },
		{ cols = row, right = edge, left = r.left, bottom = r.bottom, chip = 0 },
		{ cols = row, right = r.sideRight, left = r.sideLeft, bottom = r.floor, chip = 0 },
	}
	local function gridWidth(cols: number): number
		local c = math.min(cols, n)
		return if c > 0 then c * button + (c - 1) * gap else 0
	end
	local chosen: Way? = nil
	local fits = false
	for _, way in ways do
		local right, left, bottom = way.right, way.left, way.bottom
		if right and left and bottom then
			chosen = way
			local below = r.top + math.ceil(n / way.cols) * (button + gap) -- top of what comes under the grid
			local used = if way.chip > 0 then below + way.chip elseif n > 0 then below - gap else r.top
			local wide = way.chip == 0 or chipsWide
			if right - gridWidth(way.cols) >= left - 1e-6 and used <= bottom + 1e-6 and wide then
				fits = true
				break
			end
		end
	end
	if not fits then
		return fold(w, h, r, inBar, shown)
	end
	local way = chosen :: Way
	local x0 = (way.right :: number) - gridWidth(way.cols)
	for j = 0, n - 1 do
		local r0, c0 = j // way.cols, j % way.cols
		buttons[order[inBar + 1 + j]] = rect(x0 + c0 * (button + gap), r.top + r0 * (button + gap), button, button)
	end
	local below = r.top + math.ceil(n / way.cols) * (button + gap)
	local chip = if way.chip > 0 then way.chip else button
	return {
		button = button,
		gap = gap,
		buttons = buttons,
		chipsLeft = if way.chip > 0 then r.left else edge,
		chipsRight = edge,
		chipsY = below + chip / 2,
		chipHeight = chip,
		chipLines = chip >= button,
		chipsShown = way.chip > 0,
		overflow = true,
		fits = fits,
	}
end

-- Never fold a storm warning into a single line. Reuse the right stack reserved by
-- the tutorial and move below any buttons that would cross its two-line pill.
function HudLayout.stormStrip(s: TopStrip, room: StripRoom)
	if s.chipsShown and s.chipHeight >= HudLayout.TOP_BUTTON and s.chipLines then
		return
	end
	local left = s.chipsRight - 190
	local y = room.top
	local function clear(r: Rect)
		if r.x + r.w + s.gap > left and r.y < y + HudLayout.TOP_BUTTON + s.gap then
			y = math.max(y, r.y + r.h + s.gap)
		end
	end
	for _, r in s.buttons do
		clear(r)
	end
	if s.more then
		clear(s.more)
	end
	local limit = math.min(room.bottom, room.playTop or math.huge)
	if y + HudLayout.TOP_BUTTON > limit then
		local pocket = room.stormPocket
		if pocket then
			left, y = pocket.x, pocket.y
			s.chipsRight = left + pocket.w
		elseif room.sideRight and room.sideLeft and room.sideRight - room.sideLeft >= 190 then
			s.chipsRight = room.sideRight
			left = s.chipsRight - 190
			y = room.top
			for _, r in s.buttons do
				if r.x < s.chipsRight + s.gap then
					clear(r)
				end
			end
		end
	end
	s.chipsLeft = left
	s.chipsShown = true
	s.chipsStack = true
	s.chipsFit = 1
	s.chipHeight = HudLayout.TOP_BUTTON
	s.chipLines = true
	s.chipsY = y + s.chipHeight / 2
end

-- The top edge a larger screen's panel card keeps (logical px): one gap under the boost row's line, so
-- a boost chip under the Coins pill is never cut by the card (G2 judge 2026-12-10, HUD-01-AC4: at 1365 x
-- 710 the centred card hid half of the "Income Rush" chip; at 1920 x 747 its border clipped it).
function HudLayout.cardTop(layout: Layout): number
	return layout.chipsTop + layout.chipHeight + UiSizes.GAP
end

-- The panel card (logical px): phones get almost the whole frame (it covers the top band whole); larger
-- screens a card about 0.45 x 0.72 of the frame, centred, or moved down to `cardTop` where the centred
-- card would reach into the boost row's line (and shortened only where the frame's foot leaves less,
-- never under the 8 px margin), never wider or taller than the frame allows. The width is the `panel`
-- window tier (Logic/UiSizes, spec rev 53).
local CARD_FOOT = 8
function HudLayout.card(layout: Layout): (number, number)
	local l = layout
	local w = UiSizes.width("panel", l.w, l.compact)
	if l.compact then
		return w, math.max(0, l.h - 16)
	end
	local maxH = math.max(0, math.min(640, l.h - 16))
	local h = math.clamp(l.h * 0.72, math.min(380, maxH), maxH)
	local top = HudLayout.cardTop(l)
	if (l.h - h) / 2 < top then
		h = math.max(0, math.min(h, l.h - CARD_FOOT - top))
	end
	return w, h
end

-- The panel card's rect (logical px) as HudController places it: centred in the safe frame, its top at
-- least `cardTop` on larger screens.
function HudLayout.cardRect(layout: Layout): Rect
	local w, h = HudLayout.card(layout)
	local y = (layout.h - h) / 2
	if not layout.compact then
		y = math.max(y, HudLayout.cardTop(layout))
	end
	return rect((layout.w - w) / 2, y, w, h)
end

-- The HUD top band (logical px): the centre column from the top of the Coins pill to `bottom`, the
-- band's lower edge (the Coins pill's by default; HudController.topBandLogical adds the boost row
-- while it shows).
function HudLayout.topBand(layout: Layout, bottom: number?): Rect
	local b = math.max(bottom or 0, layout.coinsTop + layout.coinsHeight)
	local left = math.min(layout.centreMinLeft, layout.centreMaxRight)
	return rect(left, layout.coinsTop, math.max(0, layout.centreMaxRight - left), b - layout.coinsTop)
end

-- The stats row (spec rev 91; owner 2026-12-05: the HUD shows the player's own Heat so it can be
-- compared with a block's "Needs 15 Heat"): the Coins pill and the Heat counter, top-centre, one place
-- per stat. Both are frosted pills (padding, icon, number in the display font) of one size: spec rev 107
-- (owner 2026-12-05: "the flames' font must be the size of the coins' font, and the field's size too")
-- gives the counter the Coins pill's height, number size and icon size on every frame (rev 91 drew it
-- at the boost chips' height with a smaller number).
--
-- Where the counter sits is chosen per frame for the widest text either pill can show (STAT_CHARS,
-- pinned by tests/HeatHud.spec against Format and HeatLogic), so the HUD never rearranges while the
-- numbers grow: beside the Coins pill ("coins": the two centred together) where both fit the centre
-- column; else under it, in the boost row's line ("boost"; the boost row then takes the line under the
-- counter where that line clears the touch controls and the bottom toast, else the counter steps aside
-- while a boost shows); else nowhere ("none": a column narrower than the counter, the 560 px desktop
-- window between the chat and the player list). Widths are estimated at STAT_EM a character, the
-- display font's figure in UiSizes.estimate (Studio measured less), so the choice errs towards room.
export type StatSize = {
	h: number,
	text: number,
	icon: number,
	padLeft: number,
	padRight: number,
	inner: number, -- between the icon and the number
}

HudLayout.STAT_PAD_LEFT = 6
HudLayout.STAT_PAD_RIGHT = 16
HudLayout.STAT_INNER = 8 -- between the icon and the number
-- B68 compact pills (phones): thinner padding round a 20 px icon and number
HudLayout.COMPACT_PAD = { left = 4, right = 10, inner = 6 }
HudLayout.STAT_GAP = 12 -- between the two pills, and between the band's lines
HudLayout.STAT_EM = 0.6
-- The widest texts (characters): Format.coins up to the 1e18 Coins cap ("99.9Qa"), and the Heat any
-- heater can reach with the bonus at its cap in the block badge's format ("59.9K").
HudLayout.STAT_CHARS = { coins = 6, heat = 5 } :: { [string]: number }

export type StatKind = "coins" | "heat"

-- A pill's height, number size and icon size (logical px), the same for both stats (rev 107). Text
-- never under 18 px on phones. B68 (owner 2026-12-10): phones get compact info pills, 28 px tall with
-- a 20 px number and icon (rev 107's 44 / 26 / 30 covered the player's name).
function HudLayout.statSize(_kind: StatKind, layout: Layout): StatSize
	if layout.infoRight then
		local p = HudLayout.COMPACT_PAD
		return { h = layout.coinsHeight, text = 20, icon = 20, padLeft = p.left, padRight = p.right, inner = p.inner }
	end
	local c = layout.compact
	return {
		h = layout.coinsHeight,
		text = if c then 26 else 30,
		icon = if c then 30 else 38,
		padLeft = HudLayout.STAT_PAD_LEFT,
		padRight = HudLayout.STAT_PAD_RIGHT,
		inner = HudLayout.STAT_INNER,
	}
end

-- A pill's width for a number `textWidth` px wide.
function HudLayout.statWidth(size: StatSize, textWidth: number): number
	return size.padLeft + size.icon + size.inner + textWidth + size.padRight
end

-- A pill's width at its widest text.
function HudLayout.statWidest(kind: StatKind, layout: Layout): number
	local size = HudLayout.statSize(kind, layout)
	return HudLayout.statWidth(size, HudLayout.STAT_CHARS[kind] * HudLayout.STAT_EM * size.text)
end

export type HeatLine = "coins" | "boost" | "none"

-- Where the Heat counter sits on this frame (see the section comment).
function HudLayout.heatLine(layout: Layout): HeatLine
	local column = layout.centreMaxRight - layout.centreMinLeft
	local coins, heat = HudLayout.statWidest("coins", layout), HudLayout.statWidest("heat", layout)
	if coins + HudLayout.STAT_GAP + heat <= column + 1e-6 then
		return "coins"
	end
	if heat <= column + 1e-6 then
		return "boost"
	end
	return "none"
end

-- The centre column's full width at `top` for one line `h` tall (where a centred row may go).
local function columnLine(layout: Layout, top: number, h: number): Rect
	return rect(layout.centreMinLeft, top, math.max(0, layout.centreMaxRight - layout.centreMinLeft), h)
end

-- Whether the boost row may take the line under a Heat counter in the boost line: inside the frame,
-- one gap from the touch keep boxes and from a phone's bottom toast, across the whole column.
function HudLayout.boostLineBelowFits(layout: Layout): boolean
	local g = HudLayout.STAT_GAP
	local hh = HudLayout.statSize("heat", layout).h
	local line = columnLine(layout, layout.chipsTop + hh + g, layout.chipHeight)
	if line.y + line.h > layout.h - MARGIN + 1e-6 then
		return false
	end
	for _, zone in { "thumbstick", "jump" } do
		local z = layout.reserved[zone]
		if z and HudLayout.distance(line, z) < layout.gap - 1e-6 then
			return false
		end
	end
	if layout.toastBottom then
		local toast = HudLayout.toastRect(layout, layout.toastMaxWidth, HudLayout.TOAST_LINE)
		if HudLayout.distance(line, toast) < layout.gap - 1e-6 then
			return false
		end
	end
	return true
end

export type Stats = {
	heatLine: HeatLine,
	coins: Rect,
	heat: Rect?, -- nil: not shown now ("none", or stepped aside for the boost row)
	boostTop: number, -- the boost row's top
	bottom: number, -- the band's lower edge: the pills and, while `boosts`, the boost row
}

-- The Coins pill and the Heat counter placed for their widths now (`coinsW`, `heatW`, logical px) and
-- the boost row's line; `boosts`: the boost row shows.
function HudLayout.stats(layout: Layout, coinsW: number, heatW: number, boosts: boolean): Stats
	local l = layout
	local g = HudLayout.STAT_GAP
	local line: HeatLine = HudLayout.heatLine(l)
	local ch = l.coinsHeight
	local hh = HudLayout.statSize("heat", l).h
	local heat: Rect? = nil
	local coins: Rect
	local boostTop = l.chipsTop
	local bottom = l.coinsTop + ch
	-- B68: phones stack the info at the top right (HudLayout.infoLeft), larger screens centre it
	local place: (Layout, number) -> number = HudLayout.centredLeft
	if l.infoRight then
		place = HudLayout.infoLeft
	end
	if line == "coins" then
		local left = place(l, coinsW + g + heatW)
		coins = rect(left, l.coinsTop, coinsW, ch)
		heat = rect(left + coinsW + g, l.coinsTop + (ch - hh) / 2, heatW, hh)
	else
		coins = rect(place(l, coinsW), l.coinsTop, coinsW, ch)
		if line == "boost" and (not boosts or HudLayout.boostLineBelowFits(l)) then
			heat = rect(place(l, heatW), l.chipsTop, heatW, hh)
			bottom = l.chipsTop + hh
			if boosts then
				boostTop = l.chipsTop + hh + g
			end
		end
	end
	if boosts then
		bottom = math.max(bottom, boostTop + l.chipHeight)
	end
	local out: Stats = { heatLine = line, coins = coins, heat = heat, boostTop = boostTop, bottom = bottom }
	return out
end

-- A popup's rect (logical px; the Away card, spec rev 53; the reveal card): centred in the safe
-- frame, moved just enough to keep one gap from the rail buttons, the touch keep boxes and the top
-- band (Codex audit B7: the Coins pill and the boost row; `bandBottom` as HudLayout.topBand)
-- (UiSizes.place; false: no such spot, centred).
function HudLayout.popupRect(layout: Layout, w: number, h: number, bandBottom: number?): (Rect, boolean)
	local avoid: { Rect } = { HudLayout.topBand(layout, bandBottom) }
	for _, name in HudLayout.RAIL_ORDER do
		local r = layout.rail[name]
		if r then
			table.insert(avoid, r)
		end
	end
	for _, zone in { "thumbstick", "jump" } do
		local r = layout.reserved[zone]
		if r then
			table.insert(avoid, r)
		end
	end
	return UiSizes.place(layout.w, layout.h, w, h, avoid)
end

export type Cover = {
	touch: boolean, -- the card overlaps the thumbstick or jump keep box: hide the touch controls
	rail: boolean, -- the card overlaps a rail button or comes closer than the gap: hide the rail
}

-- What an open panel card covers (roblox-ui-layout, panels and modals: a panel over a touch keep box
-- hides the touch controls while it is open). Rail buttons it covers or nearly touches would peek out beside
-- it as slivers, so the rail hides too; it stays where the card leaves room (desktop).
function HudLayout.panelCover(layout: Layout, panelRect: Rect?): Cover
	local c = panelRect or HudLayout.cardRect(layout)
	local r = layout.reserved
	local stick, jump = r.thumbstick, r.jump
	local touch = (stick ~= nil and HudLayout.overlaps(c, stick)) or (jump ~= nil and HudLayout.overlaps(c, jump))
	local rail = false
	for _, b in layout.rail do
		if HudLayout.overlaps(c, b) or HudLayout.distance(c, b) < layout.gap then
			rail = true
			break
		end
	end
	return { touch = touch, rail = rail }
end

-- Centred element of width `width`: its left edge, kept right of `minLeft` and inside the frame.
function HudLayout.centredLeft(layout: Layout, width: number): number
	local left = (layout.w - width) / 2
	return math.clamp(left, layout.centreMinLeft, math.max(layout.centreMinLeft, layout.centreMaxRight - width))
end

-- B68 (owner 2026-12-10, images 48 and 49: the info chips covered "the centre and the player's name",
-- "over the character"): the play area the phone info stack and the portrait status chips keep out
-- of, the player's character and its name tag as Roblox's default camera shows them (FieldOfView 70,
-- 12.5 studs away, so a stud is (h + the 58 px top bar) / 17.5 px; the head at the screen's centre; the
-- TitleTag 2.3 studs over it and 1.7 tall, a name about 6 studs wide; the feet 4.5 studs under it).
-- A zoomed camera moves it; this is the resting view.
HudLayout.TOP_BAR = 58
function HudLayout.playArea(layout: Layout): Rect
	local l = layout
	local bar = HudLayout.TOP_BAR / l.scale -- logical px; the safe frame starts under the bar
	local screenH = l.h + bar
	local k = screenH / (2 * 12.5 * math.tan(math.rad(35)))
	local head = screenH / 2 - bar
	local up, down, half = (2.3 + 1.7 / 2) * k, 4.5 * k, 3 * k
	return rect(l.w / 2 - half, head - up, 2 * half, up + down)
end

-- B68: a right-aligned info element of width `width` (phones): its left edge, its right edge on the
-- centre column's right end (the frame's margin on phones), never left of `centreMinLeft`.
function HudLayout.infoLeft(layout: Layout, width: number): number
	return math.max(layout.centreMinLeft, layout.centreMaxRight - width)
end

export type BoostRow = {
	rects: { Rect }, -- one per shown chip, in the given order (the first `shown` of them)
	box: Rect, -- their bounding box, the "+N" chip included (zero size without chips)
	shown: number, -- how many chips show; the rest fold into the "+N" chip
	more: Rect?, -- B68 phones: the "+N" chip for the folded ones (nil: none folded)
}

-- B68 phones: the "+N" chip's width for `n` folded chips (HudController draws it at 18 px).
function HudLayout.moreChipWidth(n: number): number
	return 6 + 16 + 4 + 2 + #tostring(n) * 0.55 * HudLayout.COMPACT_TEXT + 0.55 * HudLayout.COMPACT_TEXT + 2 + 10
end

-- The boost chips of widths `widths` (logical px) from the line `top` (HudLayout.stats boostTop).
-- Larger screens: one row centred in the centre column, 12 px apart (as before). B68 phones (owner
-- 2026-12-10, image 48): a stack at the top right under the Coins pill, one chip a row, right-aligned,
-- one gap apart, ending a gap over the jump button's keep box (a tip that would reach it goes beside
-- the stack, ChipTip.placeIn); a full column starts a new one a gap to its left. No chip enters the play
-- area (HudLayout.playArea: the character and its name tag). Chips that fit nowhere fold, in order, into
-- one "+N" chip (`moreW`: its width for a count; its tip lists them), placed as the next chip would be.
function HudLayout.boostRow(layout: Layout, widths: { number }, top: number, moreW: ((number) -> number)?): BoostRow
	local l = layout
	local g = HudLayout.STAT_GAP
	local ch = l.chipHeight
	if #widths == 0 then
		return { rects = {}, box = rect(l.centreMaxRight, top, 0, 0), shown = 0 }
	end
	if not l.infoRight then
		local rects: { Rect } = {}
		local total = 0
		for i, w in widths do
			total += w + (if i > 1 then g else 0)
		end
		local x = HudLayout.centredLeft(l, total)
		for i, w in widths do
			rects[i] = rect(x, top, w, ch)
			x += w + g
		end
		return { rects = rects, box = rect(rects[1].x, top, total, ch), shown = #widths }
	end
	local jump = l.reserved.jump
	local foot = (if jump then jump.y else l.h - MARGIN) - g
	local zone = HudLayout.playArea(l)
	local function fits(r: Rect, first: boolean): boolean
		return r.x >= l.centreMinLeft - 1e-6
			and (first or r.y + r.h <= foot + 1e-6)
			and r.y + r.h <= l.h + 1e-6
			and not HudLayout.overlaps(r, zone)
	end
	-- the first `n` chips, then (when some fold) the "+N" chip; nil where one of them fits nowhere
	local function try(n: number): { Rect }?
		local items: { number } = table.move(widths, 1, n, 1, {})
		if n < #widths then
			table.insert(items, (moreW or HudLayout.moreChipWidth)(#widths - n))
		end
		local out: { Rect } = {}
		local right, y, colW = l.centreMaxRight, top, 0
		for i, w in items do
			local r = rect(right - w, y, w, ch)
			if not fits(r, y <= top + 1e-6) then
				if colW <= 0 then
					return nil
				end
				right -= colW + g
				y, colW = top, 0
				r = rect(right - w, y, w, ch)
				if not fits(r, true) then
					return nil
				end
			end
			out[i] = r
			colW = math.max(colW, w)
			y += ch + g
		end
		return out
	end
	local rects: { Rect } = {}
	local shown = 0
	for n = #widths, 0, -1 do
		local got = try(n)
		if got then
			rects, shown = got, n
			break
		end
	end
	local more: Rect? = nil
	if shown < #widths and rects[shown + 1] then
		more = rects[shown + 1]
		rects[shown + 1] = nil
	end
	local x0, y1 = l.centreMaxRight, top
	for _, r in rects do
		x0, y1 = math.min(x0, r.x), math.max(y1, r.y + r.h)
	end
	if more then
		x0, y1 = math.min(x0, more.x), math.max(y1, more.y + more.h)
	end
	return { rects = rects, box = rect(x0, top, l.centreMaxRight - x0, y1 - top), shown = shown, more = more }
end

-- A toast of width `width`: its left edge, centred on the screen inside the toast column.
function HudLayout.toastLeft(layout: Layout, width: number): number
	local left = (layout.w - width) / 2
	return math.clamp(left, layout.toastMinLeft, math.max(layout.toastMinLeft, layout.toastMaxRight - width))
end

-- The rect a toast of the given size takes (the first one of the stack).
function HudLayout.toastRect(layout: Layout, width: number, height: number): Rect
	local y = if layout.toastBottom then layout.toastBottom - height else layout.toastTop
	return rect(HudLayout.toastLeft(layout, width), y, width, height)
end

function HudLayout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Edge-to-edge distance between two rects (0 when they touch or overlap).
function HudLayout.distance(a: Rect, b: Rect): number
	local dx = math.max(0, math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w))
	local dy = math.max(0, math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h))
	return math.sqrt(dx * dx + dy * dy)
end

return HudLayout
