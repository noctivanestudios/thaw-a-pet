--!strict
-- Rare finds and rare chases (JUI-01; GAME_SPEC §11 Social, §8, §13; spec rev 45; skill
-- roblox-fun-effects §6). Pure rules shared by the server (who is announced, what the payload holds)
-- and the client (the banner queue, its lines and layout, which beacons draw), so tests/Jui01.spec
-- pins them offline.
--
-- * Find: a granted pet of Mythic or rarer (SparkView.rareFind; rev 45 amendment: not S+) is announced to
--   every client once. The payload holds who, the species and its rarity: never the grade (rev 45:
--   the grade shows only in the Pets panel, so no client may receive it).
-- * Chase: a Mythic or rarer runner is announced once and carries a beacon while it runs. The rarity
--   alone decides: a runner's grade is still secret (rev 45), so an S+ Common gets no beacon.
-- * Banner: one at a time, SHOW seconds each, GAP between; at most MAX_QUEUE wait (the oldest chase
--   goes first, else the oldest); a queued one older than EXPIRE is dropped; the same event twice is
--   shown once; a find replaces its own pet's waiting chase banner. It waits (the clock stops)
--   while the player's reveal card is open, in Thaw focus or with a panel open.

local HudLayout = require(script.Parent.HudLayout)
local SparkView = require(script.Parent.SparkView)
local SparkDisplay = require(script.Parent.Parent.Config.SparkDisplay)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local PetsConfig = require(script.Parent.Parent.Config.Pets)
local UiText = require(script.Parent.Parent.Config.UiText)

local T = UiText.rareFind

local RareFindLogic = {}

export type Kind = "rareFind" | "rareChase"

-- WorldFx("rareFind" | "rareChase", Payload): exactly these keys (tests check it).
export type Payload = {
	id: string, -- the prize id (one event per pet)
	userId: number,
	name: string, -- the finder's DisplayName
	sp: string,
	rarity: string,
}
RareFindLogic.PAYLOAD_KEYS = { "id", "name", "rarity", "sp", "userId" }

export type Item = {
	key: string, -- kind .. ":" .. id
	kind: Kind,
	id: string,
	userId: number,
	name: string,
	sp: string,
	rarity: string,
	at: number, -- local clock when it arrived
}

export type Queue = {
	items: { Item },
	current: Item?,
	shown: number, -- seconds the current banner has been on screen
	gap: number, -- seconds left before the next one
	seen: { [string]: number }, -- key -> local clock it arrived (dedupe)
}

export type Text = {
	header: string,
	rich: string, -- RichText: the pet in the rarity colour
	plain: string, -- the same line without markup (measuring)
	color: Color3,
}

export type Rect = HudLayout.Rect

export type Banner = {
	rect: Rect,
	padX: number,
	padY: number,
	header: boolean, -- false: no room for the header row, the line alone
	headerSize: number,
	headerH: number, -- 0 without the header
	lineSize: number,
	lineH: number,
	lines: number,
	truncated: boolean, -- the line needs more rows than fit: the label truncates
}

export type BeaconCandidate = { key: string, pos: Vector3 }

RareFindLogic.SHOW = 4 -- s on screen
RareFindLogic.FADE = 0.3 -- s in and out (inside SHOW)
RareFindLogic.GAP = 0.5 -- s between two banners
RareFindLogic.MAX_QUEUE = 3
RareFindLogic.EXPIRE = 45 -- s a banner may wait
RareFindLogic.SEEN_KEEP = 600 -- s an event key is remembered
RareFindLogic.MAX_NAME = 32 -- characters of a name shown (DisplayNames are at most 20)

RareFindLogic.MAX_W = 460
RareFindLogic.MIN_W = 240
RareFindLogic.MAX_LINES = 5 -- narrow portrait frames wrap the longest line to 5 rows
RareFindLogic.GAP_PX = 12 -- the §8 gap rule
RareFindLogic.TOAST_H = 40 -- a one-line toast at the bottom centre (phones), kept clear
-- Text sizes (logical px): the header, and the line's sizes from the preferred one down (phones never
-- under 18 px, §8).
RareFindLogic.SIZES = {
	compact = { header = 18, lines = { 20, 18 } },
	regular = { header = 20, lines = { 22, 20 } },
}
RareFindLogic.PAD_X = 16
RareFindLogic.PAD_Y = 8
-- The plate: near black (Theme.palette.stroke) so every rarity colour reads on it at >= 4.5:1, the
-- line in ice white (Theme.ICE_WHITE); tests/Jui01.spec checks the contrast.
RareFindLogic.FILL = Color3.fromHex("#0E121B")
RareFindLogic.TEXT = Color3.fromHex("#F2F7FF")

RareFindLogic.BEACON_MAX = 3 -- beacons drawn at once, the nearest first (§13)
RareFindLogic.BEACON_MAX_LOW = 1 -- with Low effects
RareFindLogic.BEACON_RANGE = 600 -- studs from the camera
RareFindLogic.BEACON_HEIGHT = 40 -- studs of light over the runner

-- Server rules ------------------------------------------------------------------------------------

local function tierOf(rarity: any): number?
	local r = if type(rarity) == "string" then Rarities.byId[rarity] else nil
	return r and r.tier
end

-- A granted pet is announced: Mythic or rarer.
function RareFindLogic.isFind(rarity: string, sk: any): boolean
	local tier = tierOf(rarity)
	return tier ~= nil and SparkView.rareFind(tier, sk)
end

-- A runner is announced and gets a beacon: Mythic or rarer by rarity only (its grade is secret).
function RareFindLogic.isChase(rarity: string): boolean
	local tier = tierOf(rarity)
	return tier ~= nil and tier >= SparkDisplay.RARE_FIND_TIER
end

-- The broadcast payload. Never a grade, a record or anything else from the pet.
function RareFindLogic.payload(id: string, userId: number, name: string, sp: string, rarity: string): Payload
	return { id = id, userId = userId, name = name, sp = sp, rarity = rarity }
end

-- Client: checking what arrived ------------------------------------------------------------------

local function shortName(s: string): string
	local n = utf8.len(s)
	if not n then
		return "?"
	end
	if n <= RareFindLogic.MAX_NAME then
		return s
	end
	local cut = utf8.offset(s, RareFindLogic.MAX_NAME + 1)
	return string.sub(s, 1, (cut or #s + 1) - 1)
end

-- A WorldFx event as a banner item, or nil when it is not a rare find / chase or is malformed.
function RareFindLogic.parse(kind: any, payload: any, now: number): Item?
	if kind ~= "rareFind" and kind ~= "rareChase" then
		return nil
	end
	if type(payload) ~= "table" then
		return nil
	end
	local id, userId, name, sp = payload.id, payload.userId, payload.name, payload.sp
	if type(id) ~= "string" or #id == 0 or #id > 64 then
		return nil
	end
	if type(userId) ~= "number" or userId ~= userId or userId ~= math.floor(userId) then
		return nil
	end
	local species = if type(sp) == "string" then PetsConfig.byId[sp] else nil
	if not species then
		return nil
	end
	local rarity = if type(payload.rarity) == "string" and Rarities.byId[payload.rarity]
		then payload.rarity
		else species.rarity
	local item: Item = {
		key = `{kind}:{id}`,
		kind = kind,
		id = id,
		userId = userId,
		name = if type(name) == "string" and #name > 0 then shortName(name) else "?",
		sp = species.id,
		rarity = rarity,
		at = now,
	}
	return item
end

-- The chaser gets no chase banner (they see their own runner); everyone gets every find.
function RareFindLogic.wants(item: Item, localUserId: number): boolean
	return not (item.kind == "rareChase" and item.userId == localUserId)
end

-- Queue ------------------------------------------------------------------------------------------

function RareFindLogic.newQueue(): Queue
	return { items = {}, current = nil, shown = 0, gap = 0, seen = {} }
end

-- Adds an item; false when the same event came before (or nothing changed).
function RareFindLogic.push(q: Queue, item: Item, now: number): boolean
	for key, at in q.seen do
		if now - at > RareFindLogic.SEEN_KEEP then
			q.seen[key] = nil
		end
	end
	if q.seen[item.key] then
		return false
	end
	q.seen[item.key] = now
	if item.kind == "rareFind" then
		-- the find is the newer news about the same pet: its waiting chase banner goes
		for i = #q.items, 1, -1 do
			local other = q.items[i]
			if other.kind == "rareChase" and other.id == item.id then
				table.remove(q.items, i)
			end
		end
	end
	table.insert(q.items, item)
	while #q.items > RareFindLogic.MAX_QUEUE do
		local drop = 1
		for i, other in q.items do
			if other.kind == "rareChase" then
				drop = i
				break
			end
		end
		table.remove(q.items, drop)
	end
	return true
end

-- Advances the queue by `dt`; returns the banner to show now (nil: none) and how long it has shown.
-- `paused` stops the clocks: the current banner keeps its place and waits.
function RareFindLogic.step(q: Queue, dt: number, paused: boolean, now: number): (Item?, number)
	if paused then
		return q.current, q.shown
	end
	local current = q.current
	if current then
		q.shown += dt
		if q.shown < RareFindLogic.SHOW then
			return current, q.shown
		end
		q.current = nil
		q.shown = 0
		q.gap = RareFindLogic.GAP
		return nil, 0
	end
	if q.gap > 0 then
		q.gap = math.max(0, q.gap - dt)
		return nil, 0
	end
	while #q.items > 0 and now - q.items[1].at > RareFindLogic.EXPIRE do
		table.remove(q.items, 1)
	end
	local nextItem = table.remove(q.items, 1)
	if not nextItem then
		return nil, 0
	end
	q.current = nextItem
	q.shown = 0
	return nextItem, 0
end

-- Text -------------------------------------------------------------------------------------------

function RareFindLogic.article(word: string): string
	local first = string.lower(string.sub(word, 1, 1))
	return if string.find("aeiou", first, 1, true) and first ~= "" then "an" else "a"
end

-- RichText-safe text (a name is player text: never markup).
function RareFindLogic.escape(s: string): string
	return (
		string.gsub(s, "[&<>\"']", {
			["&"] = "&amp;",
			["<"] = "&lt;",
			[">"] = "&gt;",
			['"'] = "&quot;",
			["'"] = "&apos;",
		})
	)
end

-- The banner's header and line for `item` as seen by `localUserId`.
function RareFindLogic.text(item: Item, localUserId: number): Text
	local rarity = Rarities.byId[item.rarity] or Rarities.list[1]
	local species = PetsConfig.byId[item.sp]
	local petName = if species then species.name else item.sp
	local pet = string.format(T.pet, rarity.name, petName)
	local article = RareFindLogic.article(rarity.name)
	local hex = rarity.color:ToHex()
	local richPet = `<font color="#{hex}">{RareFindLogic.escape(pet)}</font>`
	local mine = item.userId == localUserId
	local header = if item.kind == "rareChase" then T.chaseHeader else T.findHeader
	local plain, rich
	if item.kind == "rareChase" then
		plain = string.format(T.chasing, item.name, article, pet)
		rich = string.format(T.chasing, RareFindLogic.escape(item.name), article, richPet)
	elseif mine then
		plain = string.format(T.youFound, article, pet)
		rich = string.format(T.youFound, article, richPet)
	else
		plain = string.format(T.found, item.name, article, pet)
		rich = string.format(T.found, RareFindLogic.escape(item.name), article, richPet)
	end
	return { header = header, rich = rich, plain = plain, color = rarity.color }
end

-- Layout -----------------------------------------------------------------------------------------

-- Where the banner may go for a top edge at `top`: its left and right limits and its top. Normally
-- the top-centre column under the band (right of the rail and the chat window, left of the player
-- list). Where that column is narrower than MIN_W (a narrow desktop window squeezed between the chat
-- and the player list) it spans from the rail to the right margin, under the chat and the list.
function RareFindLogic.column(l: HudLayout.Layout, top: number): (number, number, number)
	if l.centreMaxRight - l.centreMinLeft >= RareFindLogic.MIN_W then
		return l.centreMinLeft, l.centreMaxRight, top
	end
	local left = l.margin
	for _, b in l.rail do
		left = math.max(left, b.x + b.w + l.gap)
	end
	local y = top
	for _, name in { "chat", "playerList" } do
		local z = l.reserved[name]
		if z then
			y = math.max(y, z.y + z.h + RareFindLogic.GAP_PX)
		end
	end
	-- On narrow tablets this fallback begins below the player list, already
	-- level with the touch controls. Keep the full banner between both boxes.
	local right = l.w - l.margin
	local stick, jump = l.reserved.thumbstick, l.reserved.jump
	if stick and jump then
		local lo = math.max(left, stick.x + stick.w + RareFindLogic.GAP_PX)
		local hi = math.min(right, jump.x - RareFindLogic.GAP_PX)
		if hi - lo >= RareFindLogic.MIN_W then
			left, right = lo, hi
		end
	end
	return left, right, y
end

-- The banner's width: centred on the screen inside its column, at most MAX_W.
function RareFindLogic.width(l: HudLayout.Layout, top: number): number
	local left, right = RareFindLogic.column(l, top)
	local w = math.min(RareFindLogic.MAX_W, right - left)
	local symmetric = math.min(2 * (l.w / 2 - left), 2 * (right - l.w / 2))
	if symmetric >= RareFindLogic.MIN_W then
		w = math.min(w, symmetric)
	end
	return math.max(0, math.floor(w))
end

-- The width the line may use inside the banner.
function RareFindLogic.textWidth(l: HudLayout.Layout, top: number): number
	return RareFindLogic.width(l, top) - 2 * RareFindLogic.PAD_X
end

-- The lowest y (logical px) the banner may reach: clear of the phone toast row, else the frame.
function RareFindLogic.bottomLimit(l: HudLayout.Layout): number
	if l.toastBottom then
		return l.toastBottom - RareFindLogic.TOAST_H - RareFindLogic.GAP_PX
	end
	return l.h - l.margin
end

-- How many rows a line needs at text size `size` in `width` px (the client measures with TextService;
-- tests estimate).
export type Measure = (size: number, width: number) -> number

-- The banner under the HUD's top band: `top` is the logical y of its top edge (12 px under the Coins
-- pill and the boost chips, and under any other top-centre element). The line takes the largest
-- size of the layout's ladder whose rows fit above the bottom limit; when even the smallest does not
-- fit, the header row goes (short phones with the boost chips shown), and only then does the line
-- keep the rows that fit and truncate.
function RareFindLogic.layout(l: HudLayout.Layout, wantTop: number, measure: Measure): Banner
	local s = if l.compact then RareFindLogic.SIZES.compact else RareFindLogic.SIZES.regular
	local padX, padY = RareFindLogic.PAD_X, RareFindLogic.PAD_Y
	local left, right, top = RareFindLogic.column(l, wantTop)
	-- Below the list on a short tablet, keep room for the header and five lines.
	if l.reserved.jump and top > wantTop then
		padY = 6
	end
	local w = RareFindLogic.width(l, wantTop)
	local tw = w - 2 * padX
	local ladder: { number } = s.lines
	local function try(headerH: number): (number, number, number, boolean)
		local fixed = 2 * padY + (if headerH > 0 then headerH + 2 else 0)
		local size, lineH, shown, truncated = ladder[1], ladder[1] + 4, 1, false
		for i, candidate in ladder do
			local h = candidate + 4
			local room = math.floor((RareFindLogic.bottomLimit(l) - top - fixed) / h)
			local fit = math.clamp(room, 1, RareFindLogic.MAX_LINES)
			local need = measure(candidate, tw)
			need = math.max(1, math.floor(if need == need then need else 1))
			size, lineH = candidate, h
			if need <= fit or i == #ladder then
				shown = math.min(need, fit)
				truncated = need > fit
				if need <= fit then
					break
				end
			end
		end
		return size, lineH, shown, truncated
	end
	local headerH = s.header + 4
	local size, lineH, shown, truncated = try(headerH)
	if truncated then
		local size2, lineH2, shown2, truncated2 = try(0)
		if not truncated2 or shown2 > shown then
			headerH, size, lineH, shown, truncated = 0, size2, lineH2, shown2, truncated2
		end
	end
	local fixed = 2 * padY + (if headerH > 0 then headerH + 2 else 0)
	-- centred on the screen, kept inside the column
	local x = math.clamp((l.w - w) / 2, left, math.max(left, right - w))
	local rect = { x = x, y = top, w = w, h = fixed + shown * lineH }
	return {
		rect = rect,
		padX = padX,
		padY = padY,
		header = headerH > 0,
		headerSize = s.header,
		headerH = headerH,
		lineSize = size,
		lineH = lineH,
		lines = shown,
		truncated = truncated,
	}
end

-- Beacons ----------------------------------------------------------------------------------------

-- Which marked runners draw a beacon for a camera at `from`: the nearest within range, at most
-- BEACON_MAX (BEACON_MAX_LOW with Low effects); ties by key so every pick is the same.
function RareFindLogic.beacons(list: { BeaconCandidate }, from: Vector3, low: boolean): { [string]: boolean }
	local near: { { key: string, d: number } } = {}
	for _, c in list do
		local d = (c.pos - from).Magnitude
		if d == d and d <= RareFindLogic.BEACON_RANGE then
			table.insert(near, { key = c.key, d = d })
		end
	end
	table.sort(near, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.key < b.key
	end)
	local out: { [string]: boolean } = {}
	local max = if low then RareFindLogic.BEACON_MAX_LOW else RareFindLogic.BEACON_MAX
	for i = 1, math.min(#near, max) do
		out[near[i].key] = true
	end
	return out
end

return RareFindLogic
