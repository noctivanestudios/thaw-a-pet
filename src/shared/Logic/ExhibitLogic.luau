--!strict
-- Pure exhibit rules (GAME_SPEC §4 Exhibit, R7, R8; EXH-01). No Instances, no services: the server
-- system (Systems/Exhibit), the client drawing (Controllers/ExhibitController), the Collection panel
-- and the tests call the same code.
--
-- * Bases: 16 pens (rev 112; was 10), the free one nearest the zone 1 gate goes to a joining player
--   (HubLayout.CLAIM_ORDER) and is freed on leave.
-- * Slots: profile.exhibit maps the slot index as a string to a pet id (DECISIONS: a sparse array is
--   not DataStore safe). Slots 1..active earn; pedestal i shows slot i.
-- * Collector: income accrues by elapsed time (stored + income x dt), capped at 60 min of the
--   current income; a store above the cap (income dropped) is kept, never cut.
-- * Replication: one descriptor per pet ("species:size:variant:stars:", shared with the
--   follower) and one string per base ("slot=descriptor;..."), written as player attributes so every
--   client can draw every exhibit regardless of streaming.

local Economy = require(script.Parent.Parent.Config.Economy)
local ExhibitSize = require(script.Parent.Parent.Config.ExhibitSize)
local Format = require(script.Parent.Parent.Format)
local HubLayout = require(script.Parent.Parent.HubLayout)
local SparkLogic = require(script.Parent.SparkLogic)

local ExhibitLogic = {}

ExhibitLogic.MAX_SLOTS = Economy.MAX_SLOTS
ExhibitLogic.CAP_SECONDS = Economy.COLLECTOR_CAP_SECONDS
ExhibitLogic.UID_MAX = 64
-- The remote collect works at the base only (R8 "pressing COLLECT at the base"): the character's
-- root within this many studs (horizontal) of its own collector pad, at most MAX_DY above or below.
ExhibitLogic.COLLECT_RANGE = 14
ExhibitLogic.COLLECT_MAX_DY = 10
-- Largest accrual step the server applies at once (a stalled server never pays a burst).
ExhibitLogic.MAX_STEP = 5

ExhibitLogic.ACTIONS = {
	place = true,
	remove = true,
	auto = true,
	collect = true,
	buySlot = true,
} :: { [string]: boolean }

-- ExhibitAction argument specs (Net/Validate.Spec shape; Guard refuses anything else before the
-- handler runs): the action name, an optional uid, an optional whole number 1..MAX_SLOTS (a slot,
-- or for buySlot the slot level being bought). Extra arguments are refused.
ExhibitLogic.ARG_SPECS = {
	{ kind = "enum", options = ExhibitLogic.ACTIONS },
	{ kind = "string", maxLength = ExhibitLogic.UID_MAX, optional = true },
	{ kind = "int", min = 1, max = ExhibitLogic.MAX_SLOTS, optional = true },
} :: { { [string]: any } }

export type Exhibit = { [string]: string } -- slot index as a string -> pet id
export type IncomeOf = (record: any) -> number
export type Desc = { sp: string, sz: number, va: string, stars: number, sk: number? }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Whole slot index 1..MAX_SLOTS.
function ExhibitLogic.isSlot(value: any): boolean
	return finite(value) and math.floor(value) == value and value >= 1 and value <= ExhibitLogic.MAX_SLOTS
end

function ExhibitLogic.isUid(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= ExhibitLogic.UID_MAX
end

-- The slot a profile key stands for: only the canonical "1".."14". Keys like "0", "-1", "01" or
-- "1.0" (a damaged or hand-edited save) earn nothing, are never drawn and are dropped by `fill`.
function ExhibitLogic.slotFromKey(key: any): number?
	local n = if type(key) == "string" then tonumber(key) else nil
	if n and ExhibitLogic.isSlot(n) and tostring(n) == key then
		return n
	end
	return nil
end

-- Bases ----------------------------------------------------------------------------------------------

-- Gives `who` the first free base (or the one it already holds); nil when all `count` are taken.
-- `owners` maps the base index to its holder and is updated in place. `order` (rev 112,
-- HubLayout.CLAIM_ORDER: nearest the zone 1 gate first) lists the indices in the order they are handed
-- out; without it the lowest free index goes first. Indices outside 1..count in `order` are skipped.
function ExhibitLogic.claimBase(owners: { [number]: any }, who: any, count: number, order: { number }?): number?
	for i = 1, count do
		if owners[i] == who then
			return i
		end
	end
	if order then
		for _, i in order do
			if i >= 1 and i <= count and owners[i] == nil then
				owners[i] = who
				return i
			end
		end
		return nil
	end
	for i = 1, count do
		if owners[i] == nil then
			owners[i] = who
			return i
		end
	end
	return nil
end

-- Frees the base `who` holds; returns its index (nil when it held none).
function ExhibitLogic.freeBase(owners: { [number]: any }, who: any): number?
	for i, holder in owners do
		if holder == who then
			owners[i] = nil
			return i
		end
	end
	return nil
end

-- Collector ------------------------------------------------------------------------------------------

-- The collector cap: 60 min of the current income (R8). `seconds` (rev 55, R36 Collector talents and
-- huddles): the cap in seconds of income when bonuses raise it (StatLogic "collectorSeconds").
function ExhibitLogic.cap(incomePerSecond: number, seconds: number?): number
	if not finite(incomePerSecond) or incomePerSecond <= 0 then
		return 0
	end
	local span = if finite(seconds) and (seconds :: number) > 0 then seconds :: number else ExhibitLogic.CAP_SECONDS
	return math.min(Economy.MAX_COINS, incomePerSecond * span)
end

-- Reserve only the whole Coins that fit. A later visit can pick up the rest.
function ExhibitLogic.collectible(stored: number, balance: number): number
	if not finite(stored) or stored < 1 or not finite(balance) or balance < 0 or balance >= Economy.MAX_COINS then
		return 0
	end
	local room = Economy.MAX_COINS - math.ceil(balance)
	-- Old saves can exceed the exact integer range. Round the withdrawal down to
	-- a representable step so even a one-Coin opening cannot pay without a debit.
	if stored > Economy.MAX_COINS then
		local step = 2
		while stored / step > Economy.MAX_COINS do
			step *= 2
		end
		return math.floor(room / step) * step
	end
	return math.min(math.floor(stored), room)
end

-- The store after `dt` seconds at `ips` Coins/s. Time is measured, not counted in ticks, so a tick
-- that wakes late pays for the time it really covered (EXH-01-AC2: 1 + 2 + 4 for 60 s = 420).
function ExhibitLogic.accrue(stored: number, ips: number, dt: number, capSeconds: number?): number
	local s = if finite(stored) and stored > 0 then stored else 0
	if not finite(ips) or ips <= 0 or not finite(dt) or dt <= 0 then
		return s
	end
	local step = math.min(dt, ExhibitLogic.MAX_STEP)
	local cap = ExhibitLogic.cap(ips, capSeconds)
	return math.min(s + ips * step, math.max(cap, s))
end

-- What a collector board shows `elapsed` seconds after the server's last store update: counts on
-- between the 1 Hz updates (at most 1.5 s ahead) and never past the cap. `cap` (rev 55): the server's
-- CollectorCap attribute when it has one (Collector bonuses raise it), else 60 min of `ips`.
function ExhibitLogic.shownStored(stored: number, ips: number, elapsed: number, cap: number?): number
	local s = if finite(stored) and stored > 0 then stored else 0
	if not finite(ips) or ips <= 0 or not finite(elapsed) or elapsed <= 0 then
		return s
	end
	local limit = if finite(cap) and (cap :: number) > 0 then cap :: number else ExhibitLogic.cap(ips)
	return math.min(s + ips * math.min(elapsed, 1.5), math.max(math.min(limit, Economy.MAX_COINS), s))
end

-- Whether a character root at `root` stands at the collector pad at `pad` (horizontal range).
function ExhibitLogic.atCollector(root: Vector3, pad: Vector3): boolean
	local dx, dz = root.X - pad.X, root.Z - pad.Z
	return dx * dx + dz * dz <= ExhibitLogic.COLLECT_RANGE * ExhibitLogic.COLLECT_RANGE
		and math.abs(root.Y - pad.Y) <= ExhibitLogic.COLLECT_MAX_DY
end

-- Slots -----------------------------------------------------------------------------------------------

-- The slot holding `petId` (lowest when listed twice), or nil.
function ExhibitLogic.slotOf(exhibit: Exhibit, petId: string): number?
	local best: number? = nil
	for key, id in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if id == petId and slot and (best == nil or slot < best) then
			best = slot
		end
	end
	return best
end

-- Pets on active slots (slot <= active) that exist in `pets`.
function ExhibitLogic.activeCount(exhibit: Exhibit, pets: { [string]: any }, active: number): number
	local n = 0
	for key, id in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if slot and slot <= active and pets[id] ~= nil then
			n += 1
		end
	end
	return n
end

type Candidate = { id: string, income: number }

-- Owned pets not skipped, strongest first (ties by id, so the order is the same everywhere).
local function ranked(pets: { [string]: any }, incomeOf: IncomeOf, skip: ((string) -> boolean)?): { Candidate }
	local list: { Candidate } = {}
	for id, rec in pets do
		if not (skip and skip(id)) then
			local v = incomeOf(rec)
			table.insert(list, { id = id, income = if finite(v) then v else 0 })
		end
	end
	table.sort(list, function(a, b)
		if a.income ~= b.income then
			return a.income > b.income
		end
		return a.id < b.id
	end)
	return list
end

-- Auto-fill (join, catch, new slot): empty active slots take the strongest pets that are not on
-- show yet, lowest slot first. Pets already on show stay where they are (the player's choice).
-- Entries with a malformed key or a missing pet are dropped. Returns the new map and whether it
-- changed; `exhibit` itself is not modified.
function ExhibitLogic.fill(
	exhibit: Exhibit,
	pets: { [string]: any },
	active: number,
	incomeOf: IncomeOf,
	skip: ((string) -> boolean)?
): (Exhibit, boolean)
	local out: Exhibit = {}
	local placed: { [string]: boolean } = {}
	for key, id in exhibit do
		if pets[id] ~= nil and not placed[id] and ExhibitLogic.slotFromKey(key) then
			out[key] = id
			placed[id] = true
		end
	end
	local changed = false
	local ci = 1
	local list = ranked(pets, incomeOf, function(id)
		return placed[id] == true or (skip ~= nil and skip(id))
	end)
	for slot = 1, active do
		local key = tostring(slot)
		if out[key] == nil and list[ci] then
			out[key] = list[ci].id
			ci += 1
			changed = true
		end
	end
	for key, id in exhibit do
		if out[key] ~= id then
			changed = true
		end
	end
	return out, changed
end

-- "Best pets" (ExhibitAuto): the strongest `active` pets go on show. A pet that makes the cut keeps
-- its slot; the others fill the freed slots, lowest first. Slots above `active` are cleared.
-- `locked` (Codex audit A8): pets that keep the slot they hold whatever their strength (a pet offered
-- in the open trade keeps its place until the trade ends, R40); an active slot they hold is not
-- free for the others, and they are never placed anywhere else.
function ExhibitLogic.best(
	exhibit: Exhibit,
	pets: { [string]: any },
	active: number,
	incomeOf: IncomeOf,
	skip: ((string) -> boolean)?,
	locked: ((string) -> boolean)?
): (Exhibit, boolean)
	local out: Exhibit = {}
	local kept: { [string]: boolean } = {}
	local lockedActive = 0
	if locked then
		for key, id in exhibit do
			local slot = ExhibitLogic.slotFromKey(key)
			if slot and pets[id] ~= nil and not kept[id] and locked(id) then
				out[key] = id
				kept[id] = true
				if slot <= active then
					lockedActive += 1
				end
			end
		end
	end
	local list = ranked(pets, incomeOf, function(id: string): boolean
		return kept[id] == true or (locked ~= nil and locked(id)) or (skip ~= nil and skip(id))
	end)
	local top: { [string]: boolean } = {}
	for i = 1, math.min(active - lockedActive, #list) do
		top[list[i].id] = true
	end
	for key, id in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if slot and slot <= active and top[id] and not kept[id] then
			out[key] = id
			kept[id] = true
		end
	end
	local ci = 1
	for slot = 1, active do
		local key = tostring(slot)
		if out[key] == nil then
			while list[ci] and (kept[list[ci].id] or not top[list[ci].id]) do
				ci += 1
			end
			if list[ci] then
				out[key] = list[ci].id
				kept[list[ci].id] = true
				ci += 1
			end
		end
	end
	local changed = false
	for key, id in exhibit do
		if out[key] ~= id then
			changed = true
		end
	end
	for key, id in out do
		if exhibit[key] ~= id then
			changed = true
		end
	end
	return out, changed
end

-- Where "Show" puts a pet that is not on show: the lowest free active slot, else the slot of the
-- weakest pet on show (it is swapped out; returned as the second value). nil when `active` is 0.
function ExhibitLogic.showTarget(
	exhibit: Exhibit,
	pets: { [string]: any },
	active: number,
	incomeOf: IncomeOf
): (number?, string?)
	local weakSlot: number? = nil
	local weakIncome = math.huge
	local weakId: string? = nil
	for slot = 1, active do
		local id = exhibit[tostring(slot)]
		local rec = id and pets[id]
		if not rec then
			return slot, nil
		end
		local v = incomeOf(rec)
		v = if finite(v) then v else 0
		if v < weakIncome or (v == weakIncome and weakId ~= nil and (id :: string) < weakId) then
			weakSlot, weakIncome, weakId = slot, v, id
		end
	end
	return weakSlot, weakId
end

-- Remote validation (the abuse cases of §4 Exhibit) --------------------------------------------------

-- Placing: a uid string the player owns, a whole slot 1..MAX that is active, not offered in a trade.
-- Reasons: "args", "slot locked", "not owned", "in trade".
function ExhibitLogic.checkPlace(
	pets: { [string]: any },
	petId: any,
	slot: any,
	active: number,
	tradeLocked: ((string) -> boolean)?
): (boolean, string?)
	if not ExhibitLogic.isUid(petId) or not ExhibitLogic.isSlot(slot) then
		return false, "args"
	end
	if slot > active then
		return false, "slot locked"
	end
	if pets[petId] == nil then
		return false, "not owned"
	end
	if tradeLocked and tradeLocked(petId) then
		return false, "in trade"
	end
	return true, nil
end

-- Puts `petId` on `slot` (moving it off any other slot; the pet that held `slot` goes off show).
-- Returns the new map and the id it replaced (nil when the slot was empty or held this pet).
function ExhibitLogic.place(exhibit: Exhibit, petId: string, slot: number): (Exhibit, string?)
	local out: Exhibit = {}
	for key, id in exhibit do
		if id ~= petId then
			out[key] = id
		end
	end
	local key = tostring(slot)
	local replaced = out[key]
	out[key] = petId
	return out, replaced
end

-- Taking off: a whole slot 1..MAX ("args") that holds a pet ("empty": the UI was stale).
function ExhibitLogic.checkRemove(exhibit: Exhibit, slot: any, expectedId: string?): (boolean, string?)
	if not ExhibitLogic.isSlot(slot) then
		return false, "args"
	end
	if exhibit[tostring(slot)] == nil then
		return false, "empty"
	end
	if expectedId ~= nil and exhibit[tostring(slot)] ~= expectedId then
		return false, "stale"
	end
	return true, nil
end

-- Locked pedestals (R7: 4 free, 6 for Coins, 3 from the Exhibit Pass, 1 from VIP) -------------------

export type SlotState = "open" | "buy" | "pass" | "vip" | "locked"
export type SlotInfo = { state: SlotState, level: number?, price: number?, next: boolean? }

-- What pedestal 1..MAX_SLOTS stands for, given the active slot count and the slots bought: open, a
-- Coin slot (its level and price; `next` for the one the player can buy now), a pass or VIP slot.
-- An unexplained remainder (a future modifier) reads "locked".
function ExhibitLogic.slotPlan(active: number, bought: number): { SlotInfo }
	local max = ExhibitLogic.MAX_SLOTS
	local prices = Economy.SLOT_COSTS
	local b = if finite(bought) then math.clamp(math.floor(bought), 0, #prices) else 0
	local a = if finite(active) then math.clamp(math.floor(active), 0, max) else 0
	local plan: { SlotInfo } = {}
	for i = 1, a do
		plan[i] = { state = "open" }
	end
	local i = a + 1
	for level = b + 1, #prices do
		if i > max then
			break
		end
		plan[i] = { state = "buy", level = level, price = prices[level], next = level == b + 1 }
		i += 1
	end
	local rest = max - i + 1
	local pass, vip = Economy.PASS_SLOTS, Economy.VIP_SLOTS
	local passLeft = if rest == pass + vip or rest == pass then pass else 0
	local vipLeft = if rest == pass + vip or rest == vip then vip else 0
	while i <= max do
		if passLeft > 0 then
			plan[i] = { state = "pass" }
			passLeft -= 1
		elseif vipLeft > 0 then
			plan[i] = { state = "vip" }
			vipLeft -= 1
		else
			plan[i] = { state = "locked" }
		end
		i += 1
	end
	return plan
end

-- Replication -------------------------------------------------------------------------------------------

-- "species:size:variant:stars:" (the follower uses the same descriptor), then ":grade" when the
-- record has a Spark grade (rev 39), so the pen's income text includes its factor like the server's.
-- The fifth field held the season stamp until rev 51; it stays empty so the grade keeps its place.
function ExhibitLogic.descriptor(rec: any): string
	local base = `{rec.sp}:{rec.sz}:{rec.va}:{rec.stars or 1}:`
	return if SparkLogic.isGrade(rec.sk) then `{base}:{rec.sk}` else base
end

-- A descriptor back into its fields (size clamped 0.5..3, stars 1..5); nil without a species.
function ExhibitLogic.parseDescriptor(desc: any): Desc?
	if type(desc) ~= "string" or desc == "" then
		return nil
	end
	local parts = string.split(desc, ":")
	local sp = parts[1]
	if not sp or sp == "" then
		return nil
	end
	local sz = tonumber(parts[2])
	local stars = tonumber(parts[4])
	local va = parts[3]
	local sk = tonumber(parts[6]) -- parts[5]: the removed stamp (rev 51), ignored
	return {
		sp = sp,
		sz = if sz and finite(sz) then math.clamp(sz, 0.5, 3) else 1,
		va = if va and va ~= "" then va else "normal",
		stars = if stars and finite(stars) then math.clamp(math.floor(stars), 1, Economy.MAX_STAR) else 1,
		sk = if SparkLogic.isGrade(sk) then sk else nil,
	}
end

-- The pets on active slots as one attribute string: "1=desc;3=desc" (slots ascending).
function ExhibitLogic.encodeShow(exhibit: Exhibit, pets: { [string]: any }, active: number): string
	local parts = {}
	for slot = 1, math.min(active, ExhibitLogic.MAX_SLOTS) do
		local id = exhibit[tostring(slot)]
		local rec = id and pets[id]
		if rec then
			table.insert(parts, `{slot}={ExhibitLogic.descriptor(rec)}`)
		end
	end
	return table.concat(parts, ";")
end

-- The attribute string back into slot -> descriptor; malformed entries are skipped.
function ExhibitLogic.decodeShow(text: any): { [number]: string }
	local out: { [number]: string } = {}
	if type(text) ~= "string" or text == "" then
		return out
	end
	for _, entry in string.split(text, ";") do
		local key, desc = string.match(entry, "^(%d+)=(.+)$")
		local slot = tonumber(key)
		if slot and desc and ExhibitLogic.isSlot(slot) then
			out[slot] = desc
		end
	end
	return out
end

-- Drawing (client; pure parts) --------------------------------------------------------------------------

-- Exhibit size (spec rev 130, owner 2026-12-06: real relative sizes on the pen; Config/ExhibitSize). A
-- pet on show is drawn at ExhibitSize.baseScale of its world size (PetLogic.worldScale), so a bigger pet
-- stands bigger; only a pet too big for its slot is capped, by the slot's room (slotRoom). Rev 38's
-- pedestal fit (size 0.8 -> 0.85, 2.6 -> 1.25 of the size-1 scale; Studio round 4: the footprint on the
-- 3.2-stud top) made every pet about one size; a big pet now overhangs its pedestal top (as a big
-- animal on a small plinth), never another slot's room, the step, the wall, the awning or its tag.
ExhibitLogic.TURN_ANGLE = 0.35 -- radians either way: the idle look left and right (idleYaw)
ExhibitLogic.TAG_H = 1.15 -- the pet tag's height in studs (ExhibitController draws it)

-- max over |t| <= turn of a cos t + b sin t (a, b >= 0): one axis of a turned rectangle's half-extent
local function sweep(a: number, b: number, turn: number): number
	local phi = math.atan2(b, a)
	if phi <= turn then
		return math.sqrt(a * a + b * b)
	end
	return a * math.cos(turn) + b * math.sin(turn)
end

-- The larger half-extent (studs from the pivot, along the pen's X or Z) of a `width` x `length`
-- footprint centred on the pivot (PetBuilder's bottom-centre pivot) as it turns up to `turn` radians
-- either way (default TURN_ANGLE).
function ExhibitLogic.footprintHalf(width: number, length: number, turn: number?): number
	local t = if turn and finite(turn) then math.abs(turn) else ExhibitLogic.TURN_ANGLE
	local hw = if finite(width) then math.abs(width) / 2 else 0
	local hl = if finite(length) then math.abs(length) / 2 else 0
	return math.max(sweep(hw, hl, t), sweep(hl, hw, t))
end

-- A slot's room in the pen's frame (X across, Z along the pet's facing, Y up from the pedestal top):
-- the pet's footprint, turned by the idle look, stays within `halfWidth` across and `halfLength` along
-- of the pedestal's centre, and its resting top within `height` of the pedestal top (HEADROOM more is kept
-- over it for its idle on show).
export type Room = { halfWidth: number, halfLength: number, height: number }

local rooms: { Room }? = nil

-- The 14 rooms from HubLayout's pen (pure numbers; tests/ExhibitSize.spec checks them against the built
-- pens). Rooms never overlap and keep ExhibitSize.gap / 2 off every boundary:
-- * across: half the way to the nearest pedestal of its row; the side fence beyond the end ones;
-- * along: half the way to the other row's pedestal of its column; the front row also stops at the high
--   step's riser behind it, the back row at that step's back edge (the back wall and the back decor
--   slots are behind it);
-- * up: the pet's tag stays TAG_GAP over its resting head (tagHeights holds a front-row tag at most at
--   TAG_CEILING - ROW_GAP and a back-row one, unless its pet is taller, at TAG_CEILING), and the back
--   row, bobbing, stays under the awning (HubLayout.GALLERY_CLEAR).
local function computeRooms(): { Room }
	local P = HubLayout.PEDESTAL_OFFSETS
	local low = ExhibitLogic.LOW_ROW
	local g = ExhibitSize.gap / 2
	local riser = HubLayout.TIER_HIGH_Z - HubLayout.TIER_DEPTH / 2
	-- the back row stays over its step: behind it the pen floor holds the back decor slots (Config/Style
	-- S5, S6) in front of the back wall
	local stepBack =
		math.min(HubLayout.TIER_HIGH_Z + HubLayout.TIER_DEPTH / 2, HubLayout.BASE_DEPTH / 2 - HubLayout.BACK_WALL)
	local fence = HubLayout.BASE_WIDTH / 2
	local out: { Room } = {}
	for i, o in P do
		local front = i <= low
		local across = fence - math.abs(o.X)
		for j, q in P do
			if j ~= i and (j <= low) == front then
				across = math.min(across, math.abs(q.X - o.X) / 2)
			end
		end
		-- the tallest resting pet: its tag (tagHeights puts it TAG_GAP over the resting head; the bob,
		-- under TAG_GAP, never reaches it) is not held down below that; and, bobbing, under the awning
		local along, tall
		if front then
			along = math.min((P[i + low].Z - o.Z) / 2, riser - o.Z)
			tall = ExhibitLogic.TAG_CEILING - ExhibitLogic.ROW_GAP - ExhibitLogic.TAG_GAP - ExhibitLogic.TAG_H / 2
		else
			along = math.min((o.Z - P[i - low].Z) / 2, stepBack - o.Z)
			tall = math.min(
				ExhibitLogic.TAG_CEILING - ExhibitLogic.TAG_GAP - ExhibitLogic.TAG_H / 2,
				HubLayout.GALLERY_CLEAR - g - ExhibitLogic.HEADROOM
			)
		end
		table.insert(out, {
			halfWidth = across - g,
			halfLength = along - g,
			height = tall - o.Y,
		})
	end
	return out
end

-- The room of pedestal `slot` (1..MAX_SLOTS); any other value: the tightest of them all (each side the
-- smallest any slot has), so a pet drawn in it fits every slot.
function ExhibitLogic.slotRoom(slot: any): Room
	local all = rooms or computeRooms()
	rooms = all
	local r = if type(slot) == "number" then all[slot] else nil
	if r then
		return table.clone(r)
	end
	local tight = { halfWidth = math.huge, halfLength = math.huge, height = math.huge }
	for _, x in all do
		tight.halfWidth = math.min(tight.halfWidth, x.halfWidth)
		tight.halfLength = math.min(tight.halfLength, x.halfLength)
		tight.height = math.min(tight.height, x.height)
	end
	return tight
end

-- The PetBuilder scale of a pet on show: `world` (PetLogic.worldScale at its rolled size) x
-- ExhibitSize.baseScale, at least `floor` (a scale: PetLook.exhibitScale passes a flyer's, from
-- ExhibitSize.minFlyerSpan), capped so its box stays in `room`: the `width` x `length` footprint (round the
-- bottom-centre pivot, at scale 1) turned by the idle look either way, and its `height`. Returns the
-- scale and whether the room capped it. Missing or bad sizes do not cap; a bad `world` counts as 1, a bad
-- `floor` as none.
function ExhibitLogic.showScale(
	world: any,
	width: any,
	length: any,
	height: any,
	room: Room,
	floor: any?
): (number, boolean)
	local w = if finite(world) and world > 0 then world else 1
	local s = w * ExhibitSize.baseScale
	if finite(floor) and floor > s then
		s = floor
	end
	local t = ExhibitLogic.TURN_ANGLE
	local hw = if finite(width) and width > 0 then width / 2 else 0
	local hl = if finite(length) and length > 0 then length / 2 else 0
	local cap = math.huge
	local x, z = sweep(hw, hl, t), sweep(hl, hw, t)
	if x > 0 then
		cap = math.min(cap, room.halfWidth / x)
	end
	if z > 0 then
		cap = math.min(cap, room.halfLength / z)
	end
	if finite(height) and height > 0 then
		cap = math.min(cap, room.height / height)
	end
	if s > cap then
		return cap, true
	end
	return s, false
end

-- Idle motion on a pedestal: a slow look left and right round the pivot, which stays on the pedestal top.
-- Studio B68-2 (ANM-01-AC4 FAIL, D1): the pivot also bobbed 0.2 studs (BOB_HEIGHT) on top of PetAnim's own
-- idle on show, so every family's lowest part rose 0.24-0.25 studs off its pedestal; the AC allows 0.1. The
-- vertical idle is now PetAnim's alone, per family (breathing, a slime's pulse, a flyer's or a swimmer's
-- float within PetAnim.EXHIBIT_RISE). `phase` (0..2 pi) keeps neighbours out of step.
ExhibitLogic.TURN_PERIOD = 9
-- studs kept over a resting pet's top in its room (slotRoom) for its idle on show: PetAnim's float and a
-- slime's pulse (0.2, the old bob's height, so the rooms and every pet's show size stay as they were)
ExhibitLogic.HEADROOM = 0.2

-- The idle look's yaw (radians, within TURN_ANGLE either way) at clock `t`.
function ExhibitLogic.idleYaw(t: number, phase: number): number
	local tt = if finite(t) then t else 0
	local p = if finite(phase) then phase else 0
	return ExhibitLogic.TURN_ANGLE * math.sin(2 * math.pi * tt / ExhibitLogic.TURN_PERIOD + p * 1.7)
end

-- Where a pet on show is pivoted, relative to its pedestal's top (ExhibitController: top * idlePivot): the
-- idle look only, never a lift (PetAnim.spec "ANM-01-AC4 B68-2" composes it with every species' idle).
function ExhibitLogic.idlePivot(t: number, phase: number): CFrame
	return CFrame.Angles(0, ExhibitLogic.idleYaw(t, phase), 0)
end

-- A stable phase per base and slot (no Random: every client draws the same motion).
function ExhibitLogic.phase(base: number, slot: number): number
	return ((base * 7 + slot * 3) % 11) / 11 * 2 * math.pi
end

-- Labels (owner review 2026-12-04: front- and back-row tags overlapped and were unreadable) ---------

ExhibitLogic.TAG_RANGE = 30 -- pet tags show within this many studs of the camera ...
ExhibitLogic.TAG_FADE_FROM = 20 -- ... and fade out from here
ExhibitLogic.LOW_ROW = 7 -- slots 1..7 stand in the front (low) row; slot s + 7 stands behind slot s
ExhibitLogic.TAG_GAP = 0.3 -- between a pet's head and the bottom of its tag
-- A back-row tag's centre sits at least ROW_GAP above the front-row tag of its column (measured: no
-- overlap from the plaza for any camera pitch 0-35 degrees within 30 studs) ...
ExhibitLogic.ROW_GAP = 2.5
-- ... but no higher than this over the pen floor (the awning's valance hangs at about 9.5), unless
-- the pet's own head is higher. What is left over is hidden by `declutter`.
ExhibitLogic.TAG_CEILING = 9.5

-- Tag centre heights over the pen floor for the pets on show: `heads` maps a slot to the top of its
-- pet (pedestal top + pet height); `tagH` is the tag's height in studs. A front-row tag with a pet
-- behind it stays at most at TAG_CEILING - ROW_GAP (a very tall pet's ears may reach into it), so the
-- back-row tag always has room for the full gap under the awning.
function ExhibitLogic.tagHeights(heads: { [number]: number }, tagH: number): { [number]: number }
	local out: { [number]: number } = {}
	local half = if finite(tagH) and tagH > 0 then tagH / 2 else 0
	for slot, head in heads do
		if finite(head) and slot <= ExhibitLogic.LOW_ROW then
			local y = head + ExhibitLogic.TAG_GAP + half
			local behind = heads[slot + ExhibitLogic.LOW_ROW]
			if behind and finite(behind) then
				y = math.min(y, ExhibitLogic.TAG_CEILING - ExhibitLogic.ROW_GAP)
			end
			out[slot] = y
		end
	end
	for slot, head in heads do
		if finite(head) and slot > ExhibitLogic.LOW_ROW then
			local own = head + ExhibitLogic.TAG_GAP + half
			local front = out[slot - ExhibitLogic.LOW_ROW]
			out[slot] = if front
				then math.min(math.max(own, front + ExhibitLogic.ROW_GAP), math.max(own, ExhibitLogic.TAG_CEILING))
				else own
		end
	end
	return out
end

-- A pet tag's text transparency at `dist` studs from the camera: solid to TAG_FADE_FROM, gone at
-- TAG_RANGE.
function ExhibitLogic.tagFade(dist: number): number
	if not finite(dist) then
		return 1
	end
	local span = ExhibitLogic.TAG_RANGE - ExhibitLogic.TAG_FADE_FROM
	return math.clamp((dist - ExhibitLogic.TAG_FADE_FROM) / span, 0, 1)
end

-- A label's box on screen: centre x, y, size w, h (pixels), depth from the camera (studs); a pinned
-- label (the focus card, a collector board) always shows.
export type Rect = { x: number, y: number, w: number, h: number, depth: number, pinned: boolean? }

-- Screen-space declutter: pinned labels first, then nearest first; a label whose box (grown by `pad`
-- pixels on every side) overlaps a label already shown is hidden. Returns one flag per rect, so no
-- two shown labels ever overlap, except two pinned ones.
function ExhibitLogic.declutter(rects: { Rect }, pad: number): { boolean }
	local order: { number } = {}
	for i, r in rects do
		if finite(r.x) and finite(r.y) and finite(r.w) and finite(r.h) and finite(r.depth) then
			table.insert(order, i)
		end
	end
	table.sort(order, function(a, b)
		local ra, rb = rects[a], rects[b]
		local pa, pb = ra.pinned == true, rb.pinned == true
		if pa ~= pb then
			return pa
		end
		if ra.depth ~= rb.depth then
			return ra.depth < rb.depth
		end
		return a < b
	end)
	local shown = table.create(#rects, false)
	local kept: { Rect } = {}
	local gap = if finite(pad) and pad > 0 then pad else 0
	for _, i in order do
		local r = rects[i]
		local free = true
		if not r.pinned then
			for _, k in kept do
				if math.abs(r.x - k.x) * 2 < r.w + k.w + 2 * gap and math.abs(r.y - k.y) * 2 < r.h + k.h + 2 * gap then
					free = false
					break
				end
			end
		end
		if free then
			shown[i] = true
			table.insert(kept, r)
		end
	end
	return shown
end

-- Income text: one decimal below 100 ("0.9", "12.5"), whole numbers to 9,999, then K/M/B.
function ExhibitLogic.incomeText(ips: number): string
	if not finite(ips) or ips <= 0 then
		return "0"
	end
	if ips < 100 then
		local text = string.format("%.1f", math.floor(ips * 10 + 1e-6) / 10)
		return (string.gsub(text, "%.0$", ""))
	end
	return Format.coins(ips)
end

-- B68 D8 (the phone audit: the pen's focus card sat behind the HUD chips): how many px the focus card
-- (its box `top`..`top + h`, viewport px) moves down so its top clears `band` (viewport px: the HUD
-- band's bottom edge; 0: no band) by CARD_GAP, never past the screen's bottom edge (`viewH`) less
-- CARD_GAP. 0 when it already clears the band.
ExhibitLogic.CARD_GAP = 12
function ExhibitLogic.cardDrop(top: number, h: number, band: number, viewH: number): number
	if band <= 0 then
		return 0
	end
	local want = band + ExhibitLogic.CARD_GAP - top
	if want <= 0 then
		return 0
	end
	return math.max(0, math.min(want, viewH - ExhibitLogic.CARD_GAP - (top + h)))
end

return ExhibitLogic
