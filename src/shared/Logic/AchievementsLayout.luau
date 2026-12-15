--!strict
-- Achievements panel layout and texts (ACH-02; GAME_SPEC R28, §8 "Achievements panel" and
-- "Achievement toast"; spec rev 111, rev 117). Pure: logical px under the HUD UIScale, text measured by
-- the caller (TextService on the client, an estimate in tests/AchievementsUi.spec, which pins it on the
-- 13 HUD device frames). Replaces Logic/NotesLayout (rev 85's Field Notes panel).
--
-- * Segments Zones | General | Secrets are the card header's tabs (HudController.setTabs with the
--   HuddlesLayout.tabs rule: 48 px, 12 px apart, one gap short of Close), so the phone body keeps its
--   height for the list (rev 117: on 667 x 375 two full rows show under the zone chips). The Secrets
--   tab exists only while a secret is listed (the view's `secrets` is empty until SEC-01/SEC-02).
-- * Zones (`zones`): the zone chips (48 x 48, 12 px apart, wrapping on narrow bodies), the chosen zone's
--   name beside them where it fits on one line, else under them where two full rows still fit under it,
--   else not drawn (the chosen chip is ringed, minimal text); then the zone's rows.
-- * General (`list` from the top): the general rows.
-- * A row: at least 64 px tall, 12 px apart: a 48 px reward tile left, the name (display font) over the
--   how-to (body font), and a right column as wide as the widest progress of the list: the progress
--   ("3 / 5") of an open tier that needs more than one or a tick when every tier is done; a tiered
--   row's pips (one per tier, done ones filled) under the how-to, so the text keeps its width on the
--   320 px phone. A locked row (a locked zone, or a row waiting for a later zone, rev 117) and a
--   hidden row (a secret general row not done) draw the tile and "??????" only.
-- * Secrets (`secrets`): 72 px tiles in 108 px cells, 12 px apart; a found tile's name (18 px, at most
--   two lines) under it; an unfound tile is a frosted "?" with nothing else. No count line (owner).

local HudLayout = require(script.Parent.HudLayout)
local UiSizes = require(script.Parent.UiSizes)
local AchievementLogic = require(script.Parent.AchievementLogic)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local UiText = require(script.Parent.Parent.Config.UiText)
local Style = require(script.Parent.Parent.Config.Style)
local Format = require(script.Parent.Parent.Format)

local AchievementsLayout = {}

export type Rect = HudLayout.Rect
-- measure(text, width, size, display) -> (width, height) of `text` wrapped at `width` (math.huge: one
-- line) at `size` px in the display font (names) or the bold body font.
export type Measure = (text: string, width: number, size: number, display: boolean) -> (number, number)

AchievementsLayout.GAP = 12
AchievementsLayout.BUTTON = 48
AchievementsLayout.CHIP = 48 -- a zone chip (square)
AchievementsLayout.TILE = 48 -- a row's reward tile
AchievementsLayout.ROW_MIN = 64
AchievementsLayout.PAD_X = 12 -- inside a row, left and right
AchievementsLayout.PAD_Y = 6 -- inside a row, above and below the text
AchievementsLayout.TICK = 28
AchievementsLayout.PIP = 10
AchievementsLayout.PIP_GAP = 6
AchievementsLayout.PIPS_GAP = 6 -- between the how-to and the progress or pips under it
AchievementsLayout.TEXT_MIN_W = 160 -- the text keeps this beside the right column, else it stacks
AchievementsLayout.SECRET_TILE = 72
AchievementsLayout.SECRET_CELL = 108 -- a secret's column: the tile centred, its name under it
AchievementsLayout.SECRET_TEXT = 18
AchievementsLayout.SECRET_LINES = 2
AchievementsLayout.SCROLLBAR_GAP = 12 -- the list keeps this free on its right for the scroll bar
AchievementsLayout.LINE_PAD = UiSizes.LINE_PAD
AchievementsLayout.LINE_GAP = 2 -- between the name and the how-to
AchievementsLayout.WRAP_SLACK = UiSizes.WRAP_SLACK
-- text sizes (§8): name 24 desktop / 20 phone, how-to and progress 20 / 18
AchievementsLayout.TEXT = {
	regular = { name = 24, how = 20 },
	compact = { name = 20, how = 18 },
}
-- the three header segments (HudController panel keys; the first is the rail key)
AchievementsLayout.SEGMENTS = { "Achievements", "AchievementsGeneral", "AchievementsSecrets" }

export type Sizes = { name: number, how: number }

function AchievementsLayout.sizes(compact: boolean): Sizes
	return if compact then AchievementsLayout.TEXT.compact else AchievementsLayout.TEXT.regular
end

-- The tab panels to show: Secrets only while a secret is listed.
function AchievementsLayout.segments(secretCount: number): { string }
	local S = AchievementsLayout.SEGMENTS
	return if secretCount > 0 then { S[1], S[2], S[3] } else { S[1], S[2] }
end

-- Texts ---------------------------------------------------------------------------------------------

-- One row's texts, already formatted. `how` nil: a "??????" row (locked or hidden).
export type RowText = {
	name: string,
	how: string?,
	progress: string?,
	done: boolean?, -- every tier done: the tick
	pips: { boolean }?, -- tiered rows: one pip per tier
	reward: AchievementLogic.RewardView?,
	hidden: boolean?, -- a secret row: "?" tile
}

local A = UiText.achievements

-- The texts of one view row (locked: the "??????" row of a locked zone).
function AchievementsLayout.rowText(row: AchievementLogic.RowView?): RowText
	if row == nil or row.locked == true then
		return { name = A.locked }
	end
	if row.hidden == true or row.id == nil then
		return { name = A.locked, hidden = true }
	end
	local tiers = row.tiers or 1
	local t = row.tier or tiers
	local d = AchievementLogic.describe(row.id, t)
	if not d then
		return { name = A.locked }
	end
	local need = row.need or 1
	local progress = if row.tier ~= nil and need > 1
		then string.format(A.progress, Format.coins(row.have or 0), Format.coins(need))
		else nil
	return {
		name = d.name,
		how = d.how,
		progress = progress,
		done = row.tier == nil,
		pips = if tiers > 1 then row.pips else nil,
		reward = d.reward,
	}
end

-- The toast line of a Notify("achievement") payload (§8): one item names itself and its reward; more
-- merge into "N trophies" (spec rev 158). nil: nothing to show (no items, or a Studio test fixture's).
function AchievementsLayout.toastText(payload: any): string?
	if type(payload) ~= "table" or payload.test == true or type(payload.items) ~= "table" then
		return nil
	end
	local items: { any } = {}
	for _, item in payload.items do
		if type(item) == "table" and type(item.name) == "string" then
			table.insert(items, item)
		end
	end
	if #items == 0 then
		return nil
	elseif #items > 1 then
		-- A fairy chase can also be the first catch. Keep both titles visible
		-- in the one batch toast regardless of the server's grant order.
		local first, fairy = false, false
		for _, item in items do
			local reward = item.reward
			if type(reward) == "table" and reward.kind == "title" then
				first = first or reward.id == "firstThaw"
				fairy = fairy or reward.id == "sheWasAFairy"
			end
		end
		if first and fairy then
			return string.format(A.doneWithPair, #items, UiText.titleName.firstThaw, UiText.titleName.sheWasAFairy)
		elseif first or fairy then
			local name = if first then UiText.titleName.firstThaw else UiText.titleName.sheWasAFairy
			return string.format(A.doneWithTitle, #items, name)
		end
		return string.format(A.doneMany, #items)
	end
	local item = items[1]
	if item.scope == "secret" then
		return string.format(A.toastSecret, item.name)
	end
	local r = if type(item.reward) == "table" then item.reward else {}
	local k = r.kind
	if k == "coins" and type(r.coins) == "number" and r.coins > 0 then
		return string.format(A.toastCoins, item.name, Format.coins(r.coins))
	elseif k == "beam" then
		return string.format(A.toastBeam, item.name)
	elseif k == "decor" then
		return string.format(A.toastDecor, item.name)
	elseif k == "boost" and type(r.minutes) == "number" then
		if r.id == "incomeRush10" or r.id == "incomeRush15" then
			return string.format(A.toastEarned, r.minutes)
		end
		return string.format(A.toastBoost, item.name, r.minutes)
	elseif k == "title" and type(r.name) == "string" then
		if item.name == r.name then
			return string.format(UiText.titles.unlocked, r.name)
		end
		return string.format(A.toastTitle, item.name, r.name)
	end
	return string.format(A.done, item.name)
end

export type Notice = { text: string, icon: string, section: string? }

-- Keep the one-line summary for callers that need it. The live HUD presents every grant,
-- including the reward behind a secret. Names come from the grant or its catalogue entry.
function AchievementsLayout.rewardNotices(payload: any): { Notice }
	local out: { Notice } = {}
	if type(payload) ~= "table" or payload.test == true or type(payload.items) ~= "table" then
		return out
	end
	for _, item in payload.items do
		if type(item) ~= "table" or type(item.name) ~= "string" then
			continue
		end
		local r = if type(item.reward) == "table" then item.reward else {}
		local k = r.kind
		local name = if type(r.name) == "string" then r.name else nil
		local section: string? = nil
		local icon = "Achievements"
		local title = item.name
		local detail = ""
		if k == "beam" or k == "decor" or k == "title" then
			local entry = if k == "beam" then Style.lookById[r.id] elseif k == "decor" then Style.itemById[r.id] else nil
			local display: string = name or (if entry then entry.name else item.name)
			local target = if k == "beam" then "beams" elseif k == "decor" then "decor" else "titles"
			name, section = display, target
			icon = if k == "beam" then "Crystal" elseif k == "decor" then "Home" else "Achievements"
			title = if k == "beam" then "New beam look" elseif k == "decor" then "New pen decor" else "New title"
			detail = display .. "\nItems | Style | " .. UiText.style[target]
		elseif k == "boost" and type(r.minutes) == "number" then
			section, icon = "items", "Boost"
			detail = string.format(A.toastEarned, r.minutes)
		elseif k == "coins" and type(r.coins) == "number" and r.coins > 0 then
			icon = "Coin"
			detail = "+" .. Format.coins(r.coins) .. " Coins"
		end
		if item.scope == "secret" then
			title = string.format(A.toastSecret, item.name)
		elseif section and section ~= "items" and item.name ~= name then
			title ..= " | " .. item.name
		end
		table.insert(out, {
			text = if detail ~= "" then title .. "\n" .. detail else title,
			icon = icon,
			section = section,
		})
	end
	return out
end

-- Whether a toast payload carries a title (the feedback plays the title cue instead of the milestone).
function AchievementsLayout.hasTitle(payload: any): boolean
	if type(payload) ~= "table" or type(payload.items) ~= "table" then
		return false
	end
	for _, item in payload.items do
		if type(item) == "table" and type(item.reward) == "table" and item.reward.kind == "title" then
			return true
		end
	end
	return false
end

-- The coin tile's amount ("720", "12B").
function AchievementsLayout.coinText(reward: AchievementLogic.RewardView?): string
	return if reward and type(reward.coins) == "number" then Format.coins(reward.coins) else ""
end

-- The Income Rush tile's minutes ("15m").
function AchievementsLayout.boostText(reward: AchievementLogic.RewardView?): string
	return if reward and type(reward.minutes) == "number" then string.format(A.boostTile, reward.minutes) else ""
end

-- The zone the panel opens on (§8): the zone the player stands in when it is unlocked, else the newest
-- unlocked zone (the hub), else the first zone.
function AchievementsLayout.startZone(view: AchievementLogic.View?, location: any): string
	local newest = Biomes.list[1].id
	if view then
		for _, z in view.zones do
			if z.open then
				newest = z.zone
				if z.zone == location then
					return z.zone
				end
			end
		end
	end
	return newest
end

-- Rects ---------------------------------------------------------------------------------------------

export type RowRects = {
	y: number,
	h: number,
	frame: Rect,
	tile: Rect,
	name: Rect,
	how: Rect?,
	progress: Rect?,
	tick: Rect?,
	pips: { Rect }?,
}
export type List = { w: number, top: number, rows: { RowRects }, height: number }
export type Zones = { chips: { Rect }, name: Rect?, list: List, height: number }
export type SecretCell = { tile: Rect, name: Rect }
export type Secrets = { cells: { SecretCell }, cols: number, height: number }

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

local function oneLine(measure: Measure, text: string, size: number, display: boolean): number
	local w = measure(text, math.huge, size, display)
	return w
end

local function wrapped(measure: Measure, text: string, width: number, size: number, display: boolean): number
	local _, h = measure(text, math.max(1, width - AchievementsLayout.WRAP_SLACK), size, display)
	return h + AchievementsLayout.LINE_PAD
end

-- The rows of a list `w` logical px wide, from `top`. The progress and the ticks share one right
-- column while the text keeps TEXT_MIN_W beside it; on narrower bodies (the 320 px phone) they go
-- under the how-to instead ("stacked"), so no word is wider than its block.
function AchievementsLayout.list(w: number, top: number, rows: { RowText }, compact: boolean, measure: Measure): List
	local G = AchievementsLayout.GAP
	local PX, PY = AchievementsLayout.PAD_X, AchievementsLayout.PAD_Y
	local PIP, SG = AchievementsLayout.PIP, AchievementsLayout.PIPS_GAP
	local s = AchievementsLayout.sizes(compact)
	local W = math.max(0, w - AchievementsLayout.SCROLLBAR_GAP)
	local lineH = s.how + AchievementsLayout.LINE_PAD
	local function progressW(text: string): number
		return math.ceil(oneLine(measure, text, s.how, false) + AchievementsLayout.WRAP_SLACK)
	end
	local rightW = 0
	for _, r in rows do
		if r.progress then
			rightW = math.max(rightW, progressW(r.progress))
		end
		if r.done then
			rightW = math.max(rightW, AchievementsLayout.TICK)
		end
	end
	local textX = PX + AchievementsLayout.TILE + G
	local fullW = math.max(0, W - PX - textX)
	local stacked = rightW > 0 and fullW - rightW - G < AchievementsLayout.TEXT_MIN_W
	local textW = if rightW > 0 and not stacked then fullW - rightW - G else fullW
	local rightX = W - PX - rightW
	local out: { RowRects } = {}
	local y = top
	for _, r in rows do
		local nameH = wrapped(measure, r.name, textW, s.name, true)
		local howH = if r.how then wrapped(measure, r.how, textW, s.how, false) else 0
		local hasPips = r.pips ~= nil and #r.pips > 1
		local textBottom = nameH + (if r.how then AchievementsLayout.LINE_GAP + howH else 0)
		local statusH = if not stacked
			then 0
			elseif r.progress then lineH
			elseif r.done then AchievementsLayout.TICK
			else 0
		local statusY = textBottom + (if statusH > 0 then SG else 0)
		local pipsY = statusY + statusH + SG
		local textH = if hasPips then pipsY + PIP else statusY + statusH
		local rightH = if stacked then 0 elseif r.progress then lineH elseif r.done then AchievementsLayout.TICK else 0
		local h =
			math.max(AchievementsLayout.ROW_MIN, AchievementsLayout.TILE + 2 * PY, textH + 2 * PY, rightH + 2 * PY)
		local ty = y + math.max(PY, (h - textH) / 2)
		local row: RowRects = {
			y = y,
			h = h,
			frame = rect(0, y, W, h),
			tile = rect(PX, y + (h - AchievementsLayout.TILE) / 2, AchievementsLayout.TILE, AchievementsLayout.TILE),
			name = rect(textX, ty, textW, nameH),
		}
		if r.how then
			row.how = rect(textX, ty + nameH + AchievementsLayout.LINE_GAP, textW, howH)
		end
		if stacked then
			if r.progress then
				row.progress = rect(textX, ty + statusY, math.min(textW, progressW(r.progress)), lineH)
			elseif r.done then
				row.tick = rect(textX, ty + statusY, AchievementsLayout.TICK, AchievementsLayout.TICK)
			end
		else
			local ry = y + math.max(PY, (h - rightH) / 2)
			if r.progress then
				row.progress = rect(rightX, ry, rightW, lineH)
			elseif r.done then
				row.tick = rect(
					rightX + rightW - AchievementsLayout.TICK,
					ry,
					AchievementsLayout.TICK,
					AchievementsLayout.TICK
				)
			end
		end
		local pips = r.pips
		if hasPips and pips then
			local list: { Rect } = {}
			for i = 1, #pips do
				list[i] = rect(textX + (i - 1) * (PIP + AchievementsLayout.PIP_GAP), ty + pipsY, PIP, PIP)
			end
			row.pips = list
		end
		table.insert(out, row)
		y += h + G
	end
	return { w = W, top = top, rows = out, height = if #out > 0 then y - G else top }
end

-- The Zones segment for a body w x h: `n` chips, the chosen zone's `name`, its rows.
function AchievementsLayout.zones(
	w: number,
	h: number,
	n: number,
	name: string,
	rows: { RowText },
	compact: boolean,
	measure: Measure
): Zones
	local G, C = AchievementsLayout.GAP, AchievementsLayout.CHIP
	local s = AchievementsLayout.sizes(compact)
	local W = math.max(0, w - AchievementsLayout.SCROLLBAR_GAP)
	local perRow = math.max(1, math.floor((W + G) / (C + G)))
	local chips: { Rect } = {}
	for i = 1, n do
		local col, line = (i - 1) % perRow, (i - 1) // perRow
		chips[i] = rect(col * (C + G), line * (C + G), C, C)
	end
	local lines = math.max(1, math.ceil(n / perRow))
	local chipsBottom = lines * C + (lines - 1) * G
	local lastLine = n - (lines - 1) * perRow
	local usedRight = lastLine * C + (lastLine - 1) * G
	local nameW = oneLine(measure, name, s.name, true) + AchievementsLayout.WRAP_SLACK
	local nameH = s.name + AchievementsLayout.LINE_PAD
	local nameRect: Rect? = nil
	local top = chipsBottom + G
	-- beside the last chip line when one line fits there
	local besideX = usedRight + G
	if lines == 1 and W - besideX >= nameW then
		nameRect = rect(besideX, (C - nameH) / 2, W - besideX, nameH)
	else
		-- under the chips (wrapped to the list's width on narrow bodies) when two full rows still fit
		-- under it
		local underH = math.max(nameH, wrapped(measure, name, W, s.name, true))
		local probe = AchievementsLayout.list(w, top + underH + G, rows, compact, measure)
		local second = probe.rows[math.min(2, #probe.rows)]
		local fits = second == nil or second.y + second.h <= h
		if fits then
			nameRect = rect(0, top, W, underH)
			top += underH + G
		end
	end
	local list = AchievementsLayout.list(w, top, rows, compact, measure)
	return { chips = chips, name = nameRect, list = list, height = math.max(chipsBottom, list.height) }
end

-- The Secrets segment for a body `w` wide with `n` tiles.
function AchievementsLayout.secrets(w: number, n: number): Secrets
	local G = AchievementsLayout.GAP
	local cellW, tile = AchievementsLayout.SECRET_CELL, AchievementsLayout.SECRET_TILE
	local W = math.max(0, w - AchievementsLayout.SCROLLBAR_GAP)
	local cols = math.max(1, math.floor((W + G) / (cellW + G)))
	local nameH = AchievementsLayout.SECRET_LINES * AchievementsLayout.SECRET_TEXT + AchievementsLayout.LINE_PAD
	local cellH = tile + 4 + nameH
	local cells: { SecretCell } = {}
	for i = 1, n do
		local col, line = (i - 1) % cols, (i - 1) // cols
		local x, y = col * (cellW + G), line * (cellH + G)
		cells[i] = {
			tile = rect(x + (cellW - tile) / 2, y, tile, tile),
			name = rect(x, y + tile + 4, cellW, nameH),
		}
	end
	local lines = math.ceil(n / cols)
	return { cells = cells, cols = cols, height = math.max(0, lines * cellH + (lines - 1) * G) }
end

return AchievementsLayout
