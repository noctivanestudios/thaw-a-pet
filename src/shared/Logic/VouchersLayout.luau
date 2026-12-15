--!strict
-- Items panel and redemption previews from the read-only StateSync view (R48).
local Format = require(script.Parent.Parent.Format)
local Vouchers = require(script.Parent.Parent.Config.Vouchers)
local HudLayout = require(script.Parent.HudLayout)
local ShopLogic = require(script.Parent.ShopLogic)
local UiSizes = require(script.Parent.UiSizes)

local VouchersLayout = {}

VouchersLayout.NAME = "Items"
VouchersLayout.FILTERS = { "All", "Boosts", "Unlocks", "Coins" }
VouchersLayout.GAP = UiSizes.GAP
VouchersLayout.TEXT = 18
VouchersLayout.BOUND = "Earned. Can't be traded."
VouchersLayout.GUTTER = 8
VouchersLayout.CARD_PAD = 12
VouchersLayout.TICKET = 42

local BLOCKED = {
	["restricted"] = "Not available for your account",
	["festival full"] = "Festival full here (2 h max)",
	["trade in progress"] = "In trade",
	["in trade"] = "In trade",
	["pending trade"] = "In trade",
	["paused"] = "Item use is paused right now.",
	["boost full"] = "Boost full (4 h max)",
	["coins full"] = "Coins full",
	["already yours"] = "Already yours",
	["under review"] = "Under review",
} :: { [string]: string }

local GROUPS = { unlock = "Unlocks", boost = "Boosts", festival = "Boosts", coins = "Coins" } :: { [string]: string }
local FILTER_WIDTHS = { 48, 53, 64, 48 }
local ORDER = {}
for _, section in ShopLogic.SECTIONS do
	for _, key in section.keys do
		table.insert(ORDER, key)
		if key == "incomeRush" then
			table.insert(ORDER, "incomeRush10")
			table.insert(ORDER, "incomeRush15")
		end
	end
end

type State = { [string]: any }
export type Card = {
	key: string,
	group: string,
	paid: number,
	earned: number,
	total: number,
	frozen: number,
	tradable: string?,
	blocked: string?,
}

local function from(map: any, key: string): any
	return if type(map) == "table" then map[key] else nil
end

local function count(map: any, key: string): number
	local n = from(map, key)
	return if type(n) == "number" and n >= 1 and n < math.huge then math.floor(n) else 0
end

function VouchersLayout.reason(reason: string): string
	return BLOCKED[string.lower(reason)] or reason
end

function VouchersLayout.card(state: State, key: string, now: number): Card?
	local definition = Vouchers.byKey[key]
	if not definition then
		return nil
	end
	local paid = count(state.vouchers, key)
	local earned = count(state.earnedItems, key)
	local total = paid + earned
	if total == 0 then
		return nil
	end
	local blocked = from(state.voucherBlocked, key)
	local frozen = count(state.voucherFrozen, key)
	local release = count(state.voucherTradableAt, key)
	if frozen >= total then
		blocked = "Under review"
	elseif type(blocked) ~= "string" then
		if definition.kind == "unlock" and (from(state.unlocks, key) == true or from(state.perks, key) == true) then
			blocked = "Already yours"
		elseif definition.rateBoost and from(state.policy, "restrictedRandom") ~= false then
			blocked = "Restricted"
		elseif definition.kind == "coins" and count(state.coinPacks, key) == 0 then
			blocked = "Waiting for the Coin amount."
		end
	end
	local hours = math.ceil((release - now) / 3600)
	return {
		key = key,
		group = GROUPS[definition.kind],
		paid = paid,
		earned = earned,
		total = total,
		frozen = frozen,
		tradable = if hours > 0 and paid > 0 then `Tradable in {hours} h` else nil,
		blocked = if type(blocked) == "string" then VouchersLayout.reason(blocked) else nil,
	}
end

function VouchersLayout.cards(state: State, now: number): ({ Card }, boolean)
	local cards: { Card } = {}
	local firstGroup: string? = nil
	local multiple = false
	for _, key in ORDER do
		local card = VouchersLayout.card(state, key, now)
		if card then
			firstGroup = firstGroup or card.group
			multiple = multiple or card.group ~= firstGroup
			table.insert(cards, card)
		end
	end
	return cards, multiple
end

local COIN_SUFFIX = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- Use the game's compact notation when it preserves the whole quote. A value between compact
-- increments is written in full so the number the player approves is the number the server sees.
local function exactCoins(n: number): string
	local compact = Format.coins(n)
	local magnitude, suffix = string.match(compact, "^(%d+%.?%d*)(%a+)$")
	local index = if suffix then table.find(COIN_SUFFIX, suffix) else nil
	if index and (tonumber(magnitude) or 0) * 1000 ^ index ~= n then
		local digits = string.format("%.0f", n)
		return (digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	end
	return compact
end

local function minutesLeft(seconds: number): string
	if seconds > 0 and seconds < 60 then
		return "<1 min"
	end
	local min = math.ceil(seconds / 60)
	return if min >= 60 then `{min // 60} h {min % 60} min` else `{min} min`
end

function VouchersLayout.preview(state: State, key: string, now: number, players: number): (string?, number?)
	local definition = Vouchers.byKey[key]
	if not definition then
		return nil, nil
	end
	if definition.kind == "coins" then
		local seen = count(state.coinPacks, key)
		return if seen > 0 then `+{exactCoins(seen)} Coins` else nil, if seen > 0 then seen else nil
	end
	local minutes = definition.minutes or 0
	if definition.kind == "boost" and definition.field then
		local left = math.max(0, count(state.boosts, definition.field) - now)
		local effect = if definition.field == "heatUntil" then "Thaw speed x2" else "Up to x2 | x24 cap"
		return `{effect}: {minutesLeft(left)} left → {minutesLeft(left + 60 * minutes)} left`, nil
	end
	if definition.kind == "festival" then
		local audience = if players == 1 then "1 player" else `{players} players`
		return `Coins x2 for everyone in this server ({audience}) for {minutes} min`, nil
	end
	return definition.effect, nil
end

function VouchersLayout.filterRects(width: number): { UiSizes.Rect }
	local rects = {}
	local gap = VouchersLayout.GAP
	local extra = (width - 3 * gap - 213) / 4
	local x = 0
	for i, base in FILTER_WIDTHS do
		local w = base + extra
		rects[i] = { x = x, y = 0, w = w, h = UiSizes.BUTTON }
		x += w + gap
	end
	return rects
end

export type View = "inventory" | "empty" | "confirmation"

function VouchersLayout.inlineAction(width: number): boolean
	return width - 2 * VouchersLayout.CARD_PAD >= 350
end

function VouchersLayout.panelRect(
	layout: HudLayout.Layout,
	view: View?,
	confirmHeight: number?,
	centreOffset: number?
): HudLayout.Rect
	local card = HudLayout.cardRect(layout)
	local stick, jump = layout.reserved.thumbstick, layout.reserved.jump
	local bottom = layout.h - UiSizes.EDGE
	local top = if layout.compact then UiSizes.EDGE else HudLayout.cardTop(layout)
	if layout.touchCapable then
		card.w = math.min(600 / layout.scale, card.w)
	end
	if view == "confirmation" or view == "empty" then
		card.w = math.min(520, card.w)
		card.h = math.min(if view == "empty" then 218 else confirmHeight or 244, card.h)
	elseif not layout.compact then
		if not layout.touchCapable then
			card.w = math.min(layout.w - 2 * UiSizes.MARGIN, math.clamp(layout.w * 0.64, 620, 928))
		end
		-- Items and Style share one centred frame. The HUD hides covered counters.
		local offset = math.clamp(centreOffset or 0, -layout.h / 4, layout.h / 4)
		card.h = math.min(692, layout.h - 2 * (UiSizes.EDGE + math.abs(offset)))
		card.y = (layout.h - card.h) / 2 + offset
		card.x = (layout.w - card.w) / 2
		return card
	end
	if layout.compact and stick and jump then
		if layout.w > layout.h then
			local side = math.max(stick.w, jump.w) + UiSizes.GAP
			card.w = math.min(card.w, layout.w - 2 * side)
		else
			bottom = math.min(stick.y, jump.y) - UiSizes.GAP
		end
	end
	card.h = math.min(card.h, bottom - top)
	card.y = math.max(top, (bottom + UiSizes.EDGE - card.h) / 2)
	card.x = (layout.w - card.w) / 2
	return card
end

return VouchersLayout
