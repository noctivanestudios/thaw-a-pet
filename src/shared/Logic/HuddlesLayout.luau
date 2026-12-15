--!strict
-- Collection -> Synergies tab and the "Synergy unlocked!" card (HDL-02; GAME_SPEC R37, §8 "Talents,
-- skills, huddles and rare blocks": Huddles tab, Huddle card; spec rev 115: the player sees "Synergy",
-- the code keeps "huddle"). Pure: given the panel body's logical
-- size (px under the HUD UIScale) or the HUD layout and a text measure, returns every rect, so
-- tests/Huddles.spec pins them on the 13 HUD device frames, as TitlesLayout and CollectionLayout do.
--
-- * Header tabs (`tabs`): "Pets | Synergies | Builds" once a huddle is revealed (`tabNames`; rev 111:
--   was "Pets | Huddles | Titles").
--   TitlesLayout.tabs' equal tabs at its 22 px text wherever every label fits; else tabs as wide as
--   their labels at the largest text from 22 px down to the 18 px floor (the 320 px phone): 48 px
--   tall, 12 px apart, one gap short of Close.
-- * Huddles tab (`rows`, `stack`): one plate per revealed huddle, 12 px apart; no count line and no
--   progress bar (R37: the "?" slots are the honest state). A plate: the name, the member tiles (48 px:
--   the found members, then one "?" per member never found, `slots`), the effect ("Catch speed
--   +15%"), the place icon (spec rev 129: a paw for a follow synergy, a house for a base one,
--   `kindIcon`) before the state ("Active", "1/3 following" or "1/3 on base", `stateText`) and the
--   action (48 px, `showAction`, `actionText`: Follow them or Put on base). Wide bodies: the name and
--   the action on the first row; the tiles, then the effect over the icon and state, on the second.
--   Narrow bodies (portrait phones): name, tiles, effect, icon and state, then the action across the
--   plate.
-- * Card (`card`): its state's title ("Synergy unlocked!" or "Synergy active!", `cardTitle`), the
--   name, the member tiles (from the completion, `cardView`), the place icon beside the effect, one
--   plain line on where its pets must be (`cardAbout`), the action and Close.
--   Placed like a popup (UiSizes.place) clear of the top band, the rail, the touch keep boxes, the
--   chat window and the player list: the tall form first, then a short form (the tiles beside the
--   effect, the buttons side by side) for short frames; with the boost row hidden if that makes room;
--   else centred, and the controller hides the rail, the touch controls and the boost row it covers.
-- * Card queue (`newQueue`, `push`, `step`, `close`): each huddle's card once, one at a time, shown
--   SETTLE seconds after nothing else (the catch reveal card, Thaw focus, a chase, another card) is up;
--   a card steps aside to the front of the queue when something comes up while it shows.

local HudLayout = require(script.Parent.HudLayout)
local UiSizes = require(script.Parent.UiSizes)
local TitlesLayout = require(script.Parent.TitlesLayout)
local BonusText = require(script.Parent.BonusText)
local UiText = require(script.Parent.Parent.Config.UiText)
local PetsConfig = require(script.Parent.Parent.Config.Pets)
local Theme = require(script.Parent.Parent.Theme)

local HuddlesLayout = {}

export type Rect = HudLayout.Rect
-- measure(text, width, size, display) -> the (width, height) of `text` wrapped at `width` at `size`
-- px: the display font (names, titles, tabs) or the bold body font (the rest). The client passes
-- TextService:GetTextSize; tests pass a conservative estimate (`estimate`).
export type Measure = (text: string, width: number, size: number, display: boolean) -> (number, number)

HuddlesLayout.GAP = UiSizes.GAP -- 12, between buttons and blocks
HuddlesLayout.BUTTON = UiSizes.BUTTON -- 48, the touch floor
HuddlesLayout.PAD = 12 -- inside a plate
HuddlesLayout.ICON = 48 -- a member tile in the tab (the Bestiary row icon's size)
HuddlesLayout.CARD_ICON = 64 -- the largest member tile on the card
HuddlesLayout.MAX_MEMBERS = 4 -- R37: 2-4 members
HuddlesLayout.NAME_TEXT = 22 -- a plate's name (display font)
HuddlesLayout.TEXT = 22 -- the bonus and progress share the same measured size
HuddlesLayout.TEXT_MIN = 18
HuddlesLayout.BUTTON_TEXT = UiSizes.TEXT.regular.button -- 20, Follow them in a plate
HuddlesLayout.BUTTON_PAD = 12 -- each side of a button's text
HuddlesLayout.KIND_GAP = 6 -- spec rev 129: between the place icon and its text (one element, not a button gap)
HuddlesLayout.TAB_PAD_MIN = 2 -- conservative width estimate, 48px touch minimum still applies
HuddlesLayout.NAME_MAX = 16 -- characters: the longest name a plate keeps on one line (spec: catalogue)
HuddlesLayout.EM = 0.5 -- `estimate`: a character is this many em (the fonts measure 0.38-0.44 em)
-- s with nothing else up before a card shows. Spec rev 115 (owner 2026-12-06: "why does it appear so
-- late"): 0.25, a beat after the catch reveal card has slid away (rev 56: 0.6, and a HUD panel held it
-- back too, so it often came long after the catch).
HuddlesLayout.SETTLE = 0.25

local G = HuddlesLayout.GAP
local B = HuddlesLayout.BUTTON
local EPS = 1e-6
local T = UiText.huddles

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The plate name's text size range in screen px (its UITextSizeConstraint) for the panel's UI scale
-- `scale`. The name is TextScaled so a long one shrinks instead of clipping, and the constraint's
-- sizes are screen px that UIScale does not touch: a fixed 20 px cap kept names at 20 px on an iPad
-- while the effect and state lines grew to 18 x 1.69 = 30 px (petmeta-final 2026-12-05, LOW). Both
-- ends follow the scale; a phone (scale 1) keeps NAME_TEXT down to TEXT_MIN (18) px.
function HuddlesLayout.nameTextRange(scale: number): (number, number)
	local s = if type(scale) == "number" and scale >= 1 and scale <= 4 then scale else 1
	local max = math.floor(HuddlesLayout.NAME_TEXT * s + 0.5)
	local min = math.min(max, math.max(HuddlesLayout.TEXT_MIN, math.floor(HuddlesLayout.TEXT_MIN * s + 0.5)))
	return min, max
end

-- A conservative stand-in for TextService (offline specs, the header tabs): greedy word wrap at EM a
-- character, lines as tall as the text size.
function HuddlesLayout.estimate(text: string, width: number, size: number, _display: boolean): (number, number)
	local cw = HuddlesLayout.EM * size
	local lines, widest = 0, 0
	for _, para in string.split(text, "\n") do
		lines += 1
		local x = 0
		for _, word in string.split(para, " ") do
			local ww = (utf8.len(word) or #word) * cw
			if x > 0 and x + cw + ww > width then
				lines += 1
				widest = math.max(widest, x)
				x = ww
			else
				x += (if x > 0 then cw else 0) + ww
			end
		end
		widest = math.max(widest, x)
	end
	return widest, lines * size
end

-- Views (the server's HuddleLogic.View) ----------------------------------------------------------------

export type Member = { id: string?, owned: boolean? }
export type ViewLike = {
	members: { Member },
	place: string?, -- spec rev 129: "follow" (the default) or "base"
	active: boolean,
	placed: number, -- member species in its place now
	canPlace: boolean, -- every member owned
}
export type Slot = { kind: "pet" | "unknown", id: string?, dim: boolean }

-- The header's tabs: the Huddles tab only once a huddle is revealed (R37: before that the client
-- does not know huddles exist). Rev 111 (STY-01, §8 "tabs Pets | Style (| Huddles)"): the Titles tab
-- is the Style wardrobe and Huddles comes last, so Style keeps its place when Huddles appears.
function HuddlesLayout.tabNames(revealed: number): { string }
	if revealed > 0 then
		return { "Collection", "Huddles", "Builds" }
	end
	return { "Collection", "Builds" }
end

-- Member tile backing. Studio QA 2026-12-05 gave a dark-bodied member the light frost plate; owner
-- 2026-12-06 ("чому позначати петів білим - не треба"): every member tile is the Bestiary's dark plate,
-- found or not. The icon's own viewport lighting carries a dark body (as in the Bestiary).
HuddlesLayout.TILE_DARK = Theme.palette.panel

local function luminance(c: Color3): number
	local function linear(v: number): number
		return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(c.R) + 0.7152 * linear(c.G) + 0.0722 * linear(c.B)
end

-- The WCAG 2 contrast ratio of two colours (1 to 21).
function HuddlesLayout.contrast(a: Color3, b: Color3): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- The species' main body colour, or nil for an unknown species.
function HuddlesLayout.bodyColor(speciesId: string?): Color3?
	local sp = if speciesId then PetsConfig.byId[speciesId] else nil
	local hex = sp and sp.c and sp.c[1]
	return if type(hex) == "string" then Color3.fromHex(hex) else nil
end

-- The tile colour behind a member's icon: always the dark plate (owner 2026-12-06).
function HuddlesLayout.tileColor(_speciesId: string?): Color3
	return HuddlesLayout.TILE_DARK
end

-- What each member tile shows: a found member's pet (dimmed while the player owns none of it), or
-- the plain "?" (never found: no id, no rarity, no zone). At most MAX_MEMBERS.
function HuddlesLayout.slots(view: ViewLike): { Slot }
	local out: { Slot } = {}
	for _, m in view.members do
		if #out >= HuddlesLayout.MAX_MEMBERS then
			break
		end
		if type(m) == "table" and type(m.id) == "string" then
			table.insert(out, { kind = "pet", id = m.id, dim = m.owned ~= true })
		else
			table.insert(out, { kind = "unknown", id = nil, dim = false })
		end
	end
	return out
end

-- The card's view (spec rev 115, owner 2026-12-05: a "complete" card showed a "?" member): the members
-- of the completion the server sent (`payload`: every member found and owned), the follow state of the
-- synced view of the same huddle when there is one (it may be newer). Rev 56 drew the synced view
-- instead, which can lag the Notify (a member still unknown in it) or be a Studio test's quiet view.
function HuddlesLayout.cardView(payload: any, synced: any?): any
	local view = table.clone(payload)
	if type(synced) == "table" and synced.id == payload.id then
		view.active = synced.active
		view.placed = synced.placed
		view.canPlace = synced.canPlace
		local members = {}
		for k, m in payload.members do
			local cur = synced.members and synced.members[k]
			if type(m) == "table" and type(m.id) == "string" then
				-- owned as the synced view says, when it knows this member
				local owned = if type(cur) == "table" and cur.id == m.id then cur.owned else m.owned
				members[k] = { id = m.id, owned = owned }
			elseif type(cur) == "table" and type(cur.id) == "string" then
				members[k] = cur
			else
				members[k] = m
			end
		end
		view.members = members
	end
	return view
end

-- The card's title (spec rev 115, owner 2026-12-06: "why Completed if it is only Available?"): owning
-- every member unlocks the synergy; it is active only while every member is in its place (following,
-- or on base, rev 129).
function HuddlesLayout.cardTitle(view: ViewLike): string
	return if view.active then T.activeTitle else T.unlocked
end

-- Whether a view is a base synergy (spec rev 129); anything else is a follow one (rev 60).
function HuddlesLayout.isBase(view: ViewLike): boolean
	return view.place == "base"
end

-- The action (Follow them or Put on base) shows once every member is owned (rev 56, rev 60), and not
-- while the huddle is already active (every member is in its place: the button would do nothing).
function HuddlesLayout.showAction(view: ViewLike): boolean
	return view.canPlace == true and view.active ~= true
end

-- The card's action (HDL-02-AC1: "the action and Close"; §8 Huddle card: "The action button shows only
-- while the synergy is not active", rev 115): every card that is not active offers it, whatever the
-- synced ownership says (G2 judge 2026-12-10, image 26: a base card whose members were found but not
-- all owned showed only Close). The server checks the members again and refuses with a toast
-- (UiText.huddleReason / huddleBaseReason "members"). The tab rows keep `showAction` (§8 Huddles tab:
-- "once every member is owned").
function HuddlesLayout.cardAction(view: ViewLike): boolean
	return view.active ~= true
end

-- The card's member tiles: the completion's members at full colour (G2 judge 2026-12-10: dimmed models
-- on the card's dark plate read as dark, low-contrast icons). Only the tab dims a member none is owned of.
function HuddlesLayout.cardSlots(view: ViewLike): { Slot }
	local out = HuddlesLayout.slots(view)
	for _, s in out do
		s.dim = false
	end
	return out
end

-- The action's label: "Follow them" (rev 60) or "Put on base" (rev 129).
function HuddlesLayout.actionText(view: ViewLike): string
	return if HuddlesLayout.isBase(view) then T.putOnBase else T.followThem
end

-- A missing member has no action. Keep the reason in its place, including unknown species.
function HuddlesLayout.blocked(view: ViewLike, slots: number?, reason: string?): string?
	if view.active then
		return nil
	end
	if not view.canPlace then
		local count = 0
		for _, member in view.members do
			if not member.owned then
				count += 1
			end
		end
		return if count > 1 then string.format(T.missingMany, count) else T.missingOne
	end
	local base = HuddlesLayout.isBase(view)
	if slots and slots < #view.members then
		return string.format(if base then T.baseSpace else T.followSpace, #view.members)
	end
	if reason == "slots" then
		return if base then T.baseFull else T.followFull
	elseif reason == "trade" then
		return T.inTrade
	elseif reason == "members" then
		return T.missingOne
	end
	return if reason then T.wait else nil
end

-- The action's remote: HuddleFollow (rev 60) or HuddleBase (rev 129).
function HuddlesLayout.actionRemote(view: ViewLike): string
	return if HuddlesLayout.isBase(view) then "HuddleBase" else "HuddleFollow"
end

-- The place icon (UI/Kit icon names, drawn from frames): a paw for a follow synergy, a house for a base
-- one (rev 129).
function HuddlesLayout.kindIcon(view: ViewLike): string
	return if HuddlesLayout.isBase(view) then "Home" else "Collection"
end

-- The card's plain line on where the pets must be (rev 115; rev 129: per place).
function HuddlesLayout.cardAbout(view: ViewLike): string
	return if HuddlesLayout.isBase(view) then T.cardAboutBase else T.cardAbout
end

-- "Active", "1/3 following" (rev 60) or "1/3 on base" (rev 129).
function HuddlesLayout.stateText(view: ViewLike): string
	if view.active then
		return T.active
	end
	local n = #view.members
	local fmt = if HuddlesLayout.isBase(view) then T.onBase else T.following
	return string.format(fmt, math.clamp(math.floor(view.placed or 0), 0, n), n)
end

-- Header tabs ----------------------------------------------------------------------------------------

-- The tab buttons in a panel card `cardW` wide (relative to the card) and their text size, for
-- `labels` left to right. Where TitlesLayout.tabs' equal tabs hold every label at TAB_TEXT they are
-- used as they are (the Pets | Style header never changes); else each tab is as wide as its label
-- plus padding (the spare width shared out), from the body edge or, when that leaves too little
-- room, from the close button's inset, at the largest text size that fits.
function HuddlesLayout.tabs(cardW: number, labels: { string }, measure: Measure?): ({ Rect }, number)
	local m: Measure = measure or HuddlesLayout.estimate
	local n = #labels
	local function textW(s: string, size: number): number
		local w = m(s, math.huge, size, true)
		return w
	end
	local equal = TitlesLayout.tabs(cardW, n)
	local fits = true
	for i, s in labels do
		if textW(s, TitlesLayout.TAB_TEXT) + 2 * TitlesLayout.TAB_PAD > equal[i].w + EPS then
			fits = false
			break
		end
	end
	if fits then
		return equal, TitlesLayout.TAB_TEXT
	end
	local right = cardW - UiSizes.CLOSE_INSET - UiSizes.CLOSE - G
	for _, left in { TitlesLayout.CARD_INSET, UiSizes.CLOSE_INSET } do
		for size = TitlesLayout.TAB_TEXT, HuddlesLayout.TEXT_MIN, -2 do
			for _, pad in { TitlesLayout.TAB_PAD, HuddlesLayout.TAB_PAD_MIN } do
				local widths: { number } = {}
				local total = (n - 1) * G
				for i, s in labels do
					widths[i] = math.max(B, textW(s, size) + 2 * pad)
					total += widths[i]
				end
				local room = right - left
				if total <= room + EPS then
					local spare = (room - total) / math.max(1, n)
					local out: { Rect } = {}
					local x = left
					for i = 1, n do
						local w = math.max(widths[i], math.min(TitlesLayout.TAB_W, widths[i] + spare))
						out[i] = rect(x, UiSizes.CLOSE_INSET, w, B)
						x += w + G
					end
					return out, size
				end
			end
		end
	end
	return equal, HuddlesLayout.TEXT_MIN -- narrower than every HUD frame: equal tabs at the floor
end

-- Huddles tab ----------------------------------------------------------------------------------------

export type Rows = {
	wide: boolean,
	top: number, -- first plate starts immediately beneath the tabs
	rowW: number, -- a plate's width (the body less the scroll bar's gap)
	rowH: number, -- a plate without Follow them
	rowHFollow: number, -- a plate with it
	icon: number, -- a member tile's size
	-- inside a plate (plate px)
	name: Rect, -- beside Follow them (wide bodies) or across the plate
	nameFull: Rect, -- without Follow them
	icons: { Rect }, -- MAX_MEMBERS slots, left to right
	effect: Rect,
	kind: Rect, -- rev 129: the place icon (a square as tall as a text line) before the state
	state: Rect,
	follow: Rect, -- the action (Follow them or Put on base)
}

-- The texts the plates are sized for: a NAME_MAX name, every talent kind's effect with a 3-digit
-- value, every state of both places, both actions.
function HuddlesLayout.reference(): { name: string, effects: { string }, states: { string }, actions: { string } }
	local effects: { string } = {}
	for kind in UiText.petMeta.kind do
		table.insert(effects, BonusText.effect(kind, if kind == "collector" then 100.5 else 1.005))
	end
	table.sort(effects)
	local states = { T.active }
	for n = 2, HuddlesLayout.MAX_MEMBERS do
		table.insert(states, string.format(T.following, n, n))
		table.insert(states, string.format(T.onBase, n, n))
	end
	return {
		name = string.rep("n", HuddlesLayout.NAME_MAX),
		effects = effects,
		states = states,
		actions = { T.followThem, T.putOnBase },
	}
end

-- The plates for a body of w x h logical px.
function HuddlesLayout.rows(w: number, _h: number, measure: Measure?): Rows
	local m: Measure = measure or HuddlesLayout.estimate
	local ref = HuddlesLayout.reference()
	local P = HuddlesLayout.PAD
	local MAX = HuddlesLayout.MAX_MEMBERS
	local rowW = math.max(0, math.max(w, 0) - G) -- the right gap holds the scroll bar
	local iw = math.max(0, rowW - 2 * P)
	local icon = math.min(HuddlesLayout.ICON, math.max(0, math.floor((iw - (MAX - 1) * G) / MAX)))
	local iconsW = MAX * icon + (MAX - 1) * G
	local followTextW = 0
	for _, s in ref.actions do
		local aw = m(s, math.huge, HuddlesLayout.BUTTON_TEXT, false)
		followTextW = math.max(followTextW, aw)
	end
	local followW = math.ceil(followTextW) + 2 * HuddlesLayout.BUTTON_PAD
	local nameW, nameTextH = m(ref.name, math.huge, HuddlesLayout.NAME_TEXT, true)
	local effectTextW, stateTextW, lineTextH = 0, 0, 0
	for _, s in ref.effects do
		local tw, th = m(s, math.huge, HuddlesLayout.TEXT, false)
		effectTextW = math.max(effectTextW, tw)
		lineTextH = math.max(lineTextH, th)
	end
	for _, s in ref.states do
		local tw, th = m(s, math.huge, HuddlesLayout.TEXT, false)
		stateTextW = math.max(stateTextW, tw)
		lineTextH = math.max(lineTextH, th)
	end
	local lineH = lineTextH + UiSizes.LINE_PAD
	-- rev 129: the place icon, a line tall, before the state
	local kindW = lineH + HuddlesLayout.KIND_GAP
	local textW = math.max(effectTextW + UiSizes.WRAP_SLACK, kindW + stateTextW)
	local top = 0
	local colW = iw - iconsW - G
	local wide = colW + EPS >= textW and iw - G - followW + EPS >= nameW
	local icons: { Rect } = {}
	if wide then
		local y1 = P
		local y2 = y1 + B + G
		local row2H = math.max(icon, 2 * lineH + UiSizes.LINE_GAP)
		for k = 1, MAX do
			icons[k] = rect(P + (k - 1) * (icon + G), y2 + (row2H - icon) / 2, icon, icon)
		end
		local tx = P + iconsW + G
		local ty = y2 + (row2H - (2 * lineH + UiSizes.LINE_GAP)) / 2
		local rowH = y2 + row2H + P
		return {
			wide = true,
			top = top,
			rowW = rowW,
			rowH = rowH,
			rowHFollow = rowH,
			icon = icon,
			name = rect(P, y1, math.max(0, iw - G - followW), B),
			nameFull = rect(P, y1, iw, B),
			icons = icons,
			effect = rect(tx, ty, colW, lineH),
			kind = rect(tx, ty + lineH + UiSizes.LINE_GAP, lineH, lineH),
			state = rect(tx + kindW, ty + lineH + UiSizes.LINE_GAP, math.max(0, colW - kindW), lineH),
			follow = rect(P + iw - followW, y1, followW, B),
		}
	end
	-- narrow: one block under the other; the effect may wrap
	local y = P
	local nameH = nameTextH + UiSizes.LINE_PAD
	local name = rect(P, y, iw, nameH)
	y += nameH + G
	for k = 1, MAX do
		icons[k] = rect(P + (k - 1) * (icon + G), y, icon, icon)
	end
	y += icon + G
	local effectH = lineH
	for _, s in ref.effects do
		local _, th = m(s, math.max(1, iw - UiSizes.WRAP_SLACK), HuddlesLayout.TEXT, false)
		effectH = math.max(effectH, th + UiSizes.LINE_PAD)
	end
	local effect = rect(P, y, iw, effectH)
	y += effectH + UiSizes.LINE_GAP
	local kind = rect(P, y, lineH, lineH)
	local state = rect(P + kindW, y, math.max(0, iw - kindW), lineH)
	y += lineH
	return {
		wide = false,
		top = top,
		rowW = rowW,
		rowH = y + P,
		rowHFollow = y + G + B + P,
		icon = icon,
		name = name,
		nameFull = name,
		icons = icons,
		effect = effect,
		kind = kind,
		state = state,
		follow = rect(P, y + G, iw, B),
	}
end

-- The plates' rects in the scrolling body (one gap apart) for plates with or
-- without Follow them, and the content height.
function HuddlesLayout.stack(g: Rows, follows: { boolean }): ({ Rect }, number)
	local out: { Rect } = {}
	local y = g.top
	for i, f in follows do
		local h = if f then g.rowHFollow else g.rowH
		out[i] = rect(0, y, g.rowW, h)
		y += h + G
	end
	return out, math.max(0, y - G)
end

-- Card -----------------------------------------------------------------------------------------------

-- `title`: the state's title (`cardTitle`; default the unlocked one); `about`: the plain line (default
-- UiText.huddles.cardAbout; `cardAbout`); `follow`: whether the action shows (Follow them or Put on
-- base: the button is sized for the longer of the two, rev 129).
export type CardContent = {
	name: string,
	effect: string,
	members: number,
	follow: boolean,
	title: string?,
	about: string?,
}

export type Card = {
	form: "tall" | "short",
	rect: Rect, -- in the logical safe frame
	clear: boolean, -- one gap from the top band, the rail, the touch keep boxes, the chat and player list
	-- what the card covers or comes closer to than a gap (the controller hides these while it shows)
	coversRail: boolean,
	coversTouch: boolean, -- the thumbstick or jump keep box
	coversBoost: boolean, -- the boost row's spot under the Coins pill
	coversCoins: boolean, -- the Coins pill (never on the HUD frames, Huddles.spec)
	fits: boolean, -- false: taller than the frame allows (never on the HUD frames)
	-- inside the card (card px)
	title: Rect,
	titleSize: number,
	name: Rect,
	nameSize: number,
	icon: number,
	icons: { Rect }, -- one per member
	effect: Rect,
	effectSize: number,
	kind: Rect, -- rev 129: the place icon beside the effect
	about: Rect, -- rev 115: what a synergy is and what to do
	aboutSize: number,
	follow: Rect?, -- nil: no action (Follow them or Put on base)
	close: Rect,
	buttonSize: number,
}

type Form = {
	form: "tall" | "short",
	w: number,
	h: number,
	valid: boolean,
	title: Rect,
	titleSize: number,
	name: Rect,
	nameSize: number,
	icon: number,
	icons: { Rect },
	effect: Rect,
	effectSize: number,
	kind: Rect,
	about: Rect,
	aboutSize: number,
	follow: Rect?,
	close: Rect,
	buttonSize: number,
}

-- The two buttons on a row of `inner` px from x = `x`, or stacked when they do not fit side by side;
-- Close alone is centred. Returns the rects and the y under them.
local function buttons(
	x: number,
	y: number,
	inner: number,
	follow: boolean,
	bw: number,
	stack: boolean
): (Rect?, Rect, number)
	if not follow then
		local cw = math.min(inner, math.max(bw, (inner - G) / 2))
		return nil, rect(x + (inner - cw) / 2, y, cw, B), y + B
	end
	local half = (inner - G) / 2
	if half + EPS >= bw or not stack then
		return rect(x, y, half, B), rect(x + half + G, y, half, B), y + B
	end
	return rect(x, y, inner, B), rect(x, y + B + G, inner, B), y + 2 * B + G
end

local function buildForm(
	kind: "tall" | "short",
	frameW: number,
	compact: boolean,
	content: CardContent,
	m: Measure
): Form
	local Tx = UiSizes.text(compact)
	local P = UiSizes.PAD
	local slack = UiSizes.WRAP_SLACK
	local n = math.clamp(content.members, 1, HuddlesLayout.MAX_MEMBERS)
	local function width(s: string, size: number, display: boolean): number
		local w = m(s, math.huge, size, display)
		return w
	end
	local function height(s: string, wrapAt: number, size: number, display: boolean): number
		local _, h = m(s, math.max(1, wrapAt - slack), size, display)
		return h + UiSizes.LINE_PAD
	end
	local titleText = content.title or T.unlocked
	local aboutText = content.about or T.cardAbout
	local bw = math.max(
		width(T.followThem, Tx.button, false),
		width(T.putOnBase, Tx.button, false),
		width(T.close, Tx.button, false)
	) + 2 * HuddlesLayout.BUTTON_PAD
	-- rev 129: the place icon is a square as tall as one line of the effect, KIND_GAP before it
	local _, lineTextH = m("Ag", math.huge, Tx.body, false)
	local K = lineTextH + UiSizes.LINE_PAD
	local KG = HuddlesLayout.KIND_GAP
	local popupW = UiSizes.width("popup", frameW, compact)
	if kind == "tall" then
		local w = popupW
		local inner = w - 2 * P
		local y = P
		local titleH = height(titleText, inner, Tx.title, true)
		local title = rect(P, y, inner, titleH)
		y += titleH + UiSizes.LINE_GAP
		local nameH = height(content.name, inner, Tx.body, true)
		local name = rect(P, y, inner, nameH)
		y += nameH + G
		local maxMembers = HuddlesLayout.MAX_MEMBERS
		local icon = math.clamp(
			math.floor((inner - (maxMembers - 1) * G) / maxMembers),
			HuddlesLayout.ICON,
			HuddlesLayout.CARD_ICON
		)
		local total = n * icon + (n - 1) * G
		local icons: { Rect } = {}
		for k = 1, n do
			icons[k] = rect((w - total) / 2 + (k - 1) * (icon + G), y, icon, icon)
		end
		y += icon + G
		-- the place icon and the effect, centred as one group (the effect wraps beside the icon when
		-- the group is wider than the card)
		local effectW = width(content.effect, Tx.body, false)
		local groupW = K + KG + effectW + slack
		local effect, kindR
		local effectH
		if groupW <= inner + EPS then
			local x0 = P + (inner - groupW) / 2
			effectH = height(content.effect, math.huge, Tx.body, false)
			kindR = rect(x0, y + math.max(0, (effectH - K) / 2), K, K)
			effect = rect(x0 + K + KG, y, effectW + slack, effectH)
		else
			local ew = math.max(1, inner - K - KG)
			effectH = height(content.effect, ew, Tx.body, false)
			kindR = rect(P, y, K, K)
			effect = rect(P + K + KG, y, ew, effectH)
		end
		y += math.max(effectH, K) + UiSizes.LINE_GAP
		local aboutH = height(aboutText, inner, Tx.body, false)
		local about = rect(P, y, inner, aboutH)
		y += aboutH + G
		local follow, close, bottom = buttons(P, y, inner, content.follow, bw, true)
		return {
			form = "tall",
			w = w,
			h = bottom + P,
			valid = total <= inner + EPS,
			title = title,
			titleSize = Tx.title,
			name = name,
			nameSize = Tx.body,
			icon = icon,
			icons = icons,
			effect = effect,
			effectSize = Tx.body,
			kind = kindR,
			about = about,
			aboutSize = Tx.body,
			follow = follow,
			close = close,
			buttonSize = Tx.button,
		}
	end
	-- short: one line each, the tiles beside the effect, the buttons side by side, 12 px top and bottom.
	-- Rev 115: the name beside the title when both fit on one row (the about line takes the row the
	-- name had, no taller than before on the 280 px tall phones), else under it
	local PV = G
	local icon = HuddlesLayout.ICON
	local iconsW = n * icon + (n - 1) * G
	local effectW = width(content.effect, Tx.body, false)
	local aboutW = width(aboutText, Tx.body, false)
	local titleW = width(titleText, Tx.title, true)
	local nameW = width(content.name, Tx.body, true)
	-- the width every row needs (the title over the name), and wider for the title and name on one row
	local need = math.max(
		titleW + slack,
		nameW + slack,
		iconsW + G + K + KG + effectW + slack,
		aboutW + slack,
		if content.follow then 2 * bw + G else bw
	)
	local want = math.max(need, titleW + slack + G + nameW + slack)
	local w = math.clamp(want + 2 * P, popupW, math.max(popupW, UiSizes.width("wide", frameW, compact)))
	local inner = w - 2 * P
	local y = PV
	local titleH = height(titleText, math.huge, Tx.title, true)
	local nameH = height(content.name, math.huge, Tx.body, true)
	local title, name
	if titleW + slack + G + nameW + slack <= inner + EPS then
		local rowH = math.max(titleH, nameH)
		title = rect(P, y + (rowH - titleH) / 2, titleW + slack, titleH)
		name = rect(P + titleW + slack + G, y + (rowH - nameH) / 2, inner - titleW - slack - G, nameH)
		y += rowH + UiSizes.LINE_GAP
	else
		title = rect(P, y, inner, titleH)
		y += titleH + UiSizes.LINE_GAP
		name = rect(P, y, inner, nameH)
		y += nameH + UiSizes.LINE_GAP
	end
	local aboutH = height(aboutText, math.huge, Tx.body, false)
	local about = rect(P, y, inner, aboutH)
	y += aboutH + G
	local icons: { Rect } = {}
	for k = 1, n do
		icons[k] = rect(P + (k - 1) * (icon + G), y, icon, icon)
	end
	local effectH = height(content.effect, math.huge, Tx.body, false)
	local kindR = rect(P + iconsW + G, y + (icon - K) / 2, K, K)
	local ex = P + iconsW + G + K + KG
	local effect = rect(ex, y + (icon - effectH) / 2, math.max(0, P + inner - ex), effectH)
	y += math.max(icon, effectH) + G
	local follow, close, bottom = buttons(P, y, inner, content.follow, bw, false)
	return {
		form = "short",
		w = w,
		h = bottom + PV,
		valid = need <= inner + EPS
			and titleW <= title.w - slack + EPS
			and nameW <= name.w - slack + EPS
			and effectW <= effect.w - slack + EPS
			and aboutW <= about.w - slack + EPS,
		title = title,
		titleSize = Tx.title,
		name = name,
		nameSize = Tx.body,
		icon = icon,
		icons = icons,
		effect = effect,
		effectSize = Tx.body,
		kind = kindR,
		about = about,
		aboutSize = Tx.body,
		follow = follow,
		close = close,
		buttonSize = Tx.button,
	}
end

-- Everything a card keeps one gap from: the top band (to `bandBottom`), the rail, the touch keep
-- boxes, the chat window and the player list.
function HuddlesLayout.avoid(layout: HudLayout.Layout, bandBottom: number?): { Rect }
	local avoid: { Rect } = { HudLayout.topBand(layout, bandBottom) }
	for _, name in HudLayout.RAIL_ORDER do
		local r = layout.rail[name]
		if r then
			table.insert(avoid, r)
		end
	end
	for _, zone in { "thumbstick", "jump", "chat", "playerList" } do
		local r = layout.reserved[zone]
		if r then
			table.insert(avoid, r)
		end
	end
	return avoid
end

-- What only Roblox draws and the game cannot hide (the chat window, the player list), plus the Coins
-- pill when `coins`.
local function fixed(layout: HudLayout.Layout, coins: boolean): { Rect }
	local out: { Rect } = {}
	if coins then
		table.insert(out, HudLayout.topBand(layout, nil))
	end
	for _, zone in { "chat", "playerList" } do
		local r = layout.reserved[zone]
		if r then
			table.insert(out, r)
		end
	end
	return out
end

local function closeTo(r: Rect, other: Rect?): boolean
	return other ~= nil and HudLayout.distance(r, other) < G - EPS
end

-- The card for `content` on the HUD's logical safe frame (`bandBottom`: HudController.topBandLogical,
-- the Coins pill and the boost row while it shows). The first spot that is clear wins, the tall form
-- before the short one: clear of everything; of everything with the boost row hidden; of the Coins
-- pill, the chat and the player list (the rail and the touch controls hide); of the chat and the
-- player list; else centred. The `covers*` flags tell the controller what to hide.
function HuddlesLayout.card(
	layout: HudLayout.Layout,
	bandBottom: number?,
	content: CardContent,
	measure: Measure?
): Card
	local m: Measure = measure or HuddlesLayout.estimate
	local maxH = math.max(0, layout.h - 2 * UiSizes.EDGE)
	local forms: { Form } = {}
	for _, f in
		{
			buildForm("tall", layout.w, layout.compact, content, m),
			buildForm("short", layout.w, layout.compact, content, m),
		}
	do
		if f.valid then
			table.insert(forms, f)
		end
	end
	local coinsBottom = layout.coinsTop + layout.coinsHeight
	local band = math.max(bandBottom or coinsBottom, coinsBottom)
	local function finish(f: Form, r: Rect): Card
		local rail = false
		for _, b in layout.rail do
			rail = rail or closeTo(r, b)
		end
		local res = layout.reserved
		local touch = closeTo(r, res.thumbstick) or closeTo(r, res.jump)
		local coins = closeTo(r, HudLayout.topBand(layout, nil))
		local boost = band > coinsBottom + EPS and closeTo(r, HudLayout.topBand(layout, band))
		local roblox = closeTo(r, res.chat) or closeTo(r, res.playerList)
		return {
			form = f.form,
			rect = r,
			clear = not (rail or touch or coins or boost or roblox),
			coversRail = rail,
			coversTouch = touch,
			coversBoost = boost,
			coversCoins = coins,
			fits = f.h <= maxH + EPS,
			title = f.title,
			titleSize = f.titleSize,
			name = f.name,
			nameSize = f.nameSize,
			icon = f.icon,
			icons = f.icons,
			effect = f.effect,
			effectSize = f.effectSize,
			kind = f.kind,
			about = f.about,
			aboutSize = f.aboutSize,
			follow = f.follow,
			close = f.close,
			buttonSize = f.buttonSize,
		}
	end
	local passes: { { Rect } } = { HuddlesLayout.avoid(layout, band) }
	if band > coinsBottom + EPS then
		table.insert(passes, HuddlesLayout.avoid(layout, coinsBottom)) -- the boost row hides
	end
	table.insert(passes, fixed(layout, true)) -- the rail and the touch controls hide
	table.insert(passes, fixed(layout, false))
	for _, avoid in passes do
		for _, f in forms do
			if f.h <= maxH + EPS then
				local r, clear = UiSizes.place(layout.w, layout.h, f.w, f.h, avoid)
				if clear then
					return finish(f, r)
				end
			end
		end
	end
	-- nowhere clear (narrower than every HUD frame): the smallest form, centred
	local pick = forms[1] or buildForm("tall", layout.w, layout.compact, content, m)
	for _, f in forms do
		if f.h < pick.h then
			pick = f
		end
	end
	local h = math.min(pick.h, maxH)
	return finish(pick, rect((layout.w - pick.w) / 2, math.max(UiSizes.EDGE, (layout.h - h) / 2), pick.w, pick.h))
end

-- Card queue -----------------------------------------------------------------------------------------

export type Queue = {
	items: { any }, -- waiting, oldest first; each has an `id`
	seen: { [string]: boolean }, -- every huddle queued this session
	shown: any?, -- the card on screen
	clear: number, -- s nothing else has been up
}

function HuddlesLayout.newQueue(): Queue
	return { items = {}, seen = {}, shown = nil, clear = 0 }
end

-- Queues a completion's card; false for a huddle already queued or shown this session. Keyed by the
-- huddle id only, so it never holds back a different huddle. In real play the server sends a huddle's
-- card once per profile (Systems/Bonuses: on the completion that sets its saved `f`, which release,
-- trade and load keep), so this only drops a repeat of the same card; a second card for one huddle in
-- a session can only come from test data, which Bonuses.quietForQA keeps off the client.
function HuddlesLayout.push(q: Queue, item: any): boolean
	local id = if type(item) == "table" then item.id else nil
	if type(id) ~= "string" or q.seen[id] then
		return false
	end
	q.seen[id] = true
	table.insert(q.items, item)
	return true
end

-- One frame: `busy` while anything else is up (the reveal card, Thaw focus, a chase, a panel or
-- another card). Returns "show" and the item when a card should appear, "aside" and the item when
-- the shown card must step aside (it goes back to the front of the queue), or nil.
function HuddlesLayout.step(q: Queue, dt: number, busy: boolean): (("show" | "aside")?, any?)
	local shown = q.shown
	if shown ~= nil then
		if busy then
			q.shown = nil
			q.clear = 0
			table.insert(q.items, 1, shown)
			return "aside", shown
		end
		return nil, nil
	end
	if busy or #q.items == 0 then
		q.clear = 0
		return nil, nil
	end
	q.clear += math.max(0, dt)
	if q.clear + EPS < HuddlesLayout.SETTLE then
		return nil, nil
	end
	q.clear = 0
	local item = table.remove(q.items, 1)
	q.shown = item
	return "show", item
end

-- The shown card closed (Close or Follow them): the next one waits SETTLE again.
function HuddlesLayout.close(q: Queue)
	q.shown = nil
	q.clear = 0
end

-- The shown card could not be drawn (no HUD layout yet): it goes back to the front of the queue and
-- shows on a later step, so a card the server sent once is never spent unseen (re-check 2026-12-05).
function HuddlesLayout.back(q: Queue)
	local shown = q.shown
	if shown ~= nil then
		q.shown = nil
		q.clear = 0
		table.insert(q.items, 1, shown)
	end
end

return HuddlesLayout
