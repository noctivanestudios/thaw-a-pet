--!strict
-- Face-to-face trading rules (GAME_SPEC R11, §4 Trade, §8 Trade window; TRD-01). Pure: the server
-- (Systems/Trade) runs every check here before it changes anything, the client uses the same numbers
-- for the Trade prompt, the offer picker and the countdown. The durable commit is Data/TradeJournal
-- (TRD-02).
--
-- Session: both players build an offer (0..6 pet or voucher cells each). Any change to an offer clears both Ready and
-- both Confirm states. Both press Ready, then both Confirm; a COUNTDOWN follows, and any change (offer,
-- Ready off, a cancel) stops it. When it ends the server commits through the trade ledger.
--
-- Reason codes are the strings the server logs (`ActionRejected <remote> <reason>`) and the client
-- maps to toasts (Config/UiText.reason, the TRD-01 block).

local PetsConfig = require(script.Parent.Parent.Config.Pets)

local VoucherConfig = require(script.Parent.Parent.Config.Vouchers)
local Freeze = require(script.Parent.FreezeLogic)
local VoucherLogic = require(script.Parent.VoucherLogic)

local TradeLogic = {}

TradeLogic.MAX_PETS = 6 -- per side (R11)
TradeLogic.PROMPT_RANGE = 10 -- studs: the client shows the Trade prompt this close (R11)
TradeLogic.INVITE_RANGE = 12 -- studs: the server's invite and accept checks (R11, a little slack)
TradeLogic.INVITE_TTL = 15 -- s an invite waits for Accept / Decline
TradeLogic.INVITE_COOLDOWN = 5 -- s between two invites of one player (§4 Trade abuse)
TradeLogic.MAX_PENDING = 3 -- invites one player may have waiting at once
TradeLogic.COUNTDOWN = 3 -- s after both Confirm (any change cancels)
TradeLogic.SAVE_TIMEOUT = 15 -- s the commit waits for each pendingTrade save (§4 commit step 2)
TradeLogic.HISTORY_MAX = 20 -- trade history entries kept per profile (§5)
TradeLogic.UID_MAX = 64 -- bytes of a pet uid (Guard specs elsewhere use the same bound)
TradeLogic.ID_MAX = 64 -- bytes of an invite id or trade id
-- Security audit 2026-12-04 (M1, M2): anti-scam hold and commit budget
TradeLogic.READY_HOLD = 3 -- s the client keeps Ready and Confirm disabled after the partner changes the offer
TradeLogic.COMMIT_GAP = 20 -- s between two commits of one player
TradeLogic.COMMITS_PER_HOUR = 60 -- commits one player may start in any hour
TradeLogic.MIN_BUDGET = 12 -- UpdateAsync requests the server must have left to start a commit

export type State = "open" | "countdown" | "committing" | "closed"

export type VoucherOffer = { [string]: number }

export type Side = {
	userId: number,
	offer: { string },
	vouchers: VoucherOffer,
	ready: boolean,
	confirmed: boolean,
}

export type Session = {
	id: string,
	sides: { Side }, -- [1] the inviter, [2] the player who accepted
	state: State,
	endsAt: number?, -- countdown end (server clock) while state == "countdown"
	version: number, -- bumps on every change; a countdown timer checks it before committing
	offer: number, -- bumps only when an offer changes; Ready and Confirm carry the one the player saw (M1)
	changedAt: number,
}

-- Offers --------------------------------------------------------------------------------------------

local function isArray(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local n = 0
	for k in value do
		if type(k) ~= "number" then
			return false
		end
		n += 1
	end
	return n == #value
end

-- TradeSetOffer(uids, vouchers?): an array of 0..MAX_PETS uid
-- strings (1..UID_MAX bytes) without repeats. Returns the list or nil and a reason: "args" (shape),
-- "offer full" (more than MAX_PETS), "duplicate".
function TradeLogic.parseOffer(argCount: number, value: any, vouchers: any?): ({ string }?, string?, VoucherOffer?)
	if (argCount ~= 1 and argCount ~= 2) or not isArray(value) or (argCount == 2 and type(vouchers) ~= "table") then
		return nil, "args"
	end
	if #value > TradeLogic.MAX_PETS then
		return nil, "offer full"
	end
	local seen: { [string]: boolean } = {}
	local list: { string } = {}
	for _, uid in value do
		if type(uid) ~= "string" or #uid == 0 or #uid > TradeLogic.UID_MAX then
			return nil, "args"
		end
		if seen[uid] then
			return nil, "duplicate"
		end
		seen[uid] = true
		table.insert(list, uid)
	end
	local voucherOffer: VoucherOffer = {}
	local cells = #list
	for key, n in vouchers or {} do
		if type(key) ~= "string" or type(n) ~= "number" then
			return nil, "args"
		end
		local def = VoucherConfig.byKey[key]
		if not def then
			return nil, "unknown voucher"
		elseif def.earnedOnly then
			return nil, "bound"
		elseif n < 1 or n > VoucherConfig.TRADE_MAX or n % 1 ~= 0 then
			return nil, "voucher count"
		end
		cells += 1
		if cells > TradeLogic.MAX_PETS then
			return nil, "offer full"
		end
		voucherOffer[key] = n
	end
	return list, nil, voucherOffer
end

function TradeLogic.checkVouchers(profile: any, offered: VoucherOffer, now: number): string?
	if Freeze.blocked(profile, now) then
		return "locked"
	end
	for key, n in offered do
		if VoucherLogic.tradable(profile, key, now) < n then
			return "not enough vouchers"
		end
	end
	return nil
end

function TradeLogic.vouchersFit(profile: any, give: VoucherOffer, get: VoucherOffer): boolean
	for key, n in get do
		local held = if type(profile.vouchers) == "table" then profile.vouchers[key] or 0 else 0
		if held - (give[key] or 0) + n > VoucherConfig.MAX_STACK then
			return false
		end
	end
	return true
end

function TradeLogic.voucherPolicy(first: number?, second: number?): boolean
	return not VoucherConfig.PRICE_LEVEL_GATE
		or (first ~= nil and second ~= nil and math.abs(first - second) <= VoucherConfig.PRICE_LEVEL_TOLERANCE)
end

-- Whether one pet may be offered: owned by this profile, not locked (R10), not bound (R15), not of a
-- shelved species (spec rev 159, Config/Pets.SHELVED: none is ever granted; a pet saved before rev 159
-- stays where it is). Reasons: "not owned" (forged or another player's uid), "locked", "trade bound",
-- "shelved".
function TradeLogic.offerBlock(profile: any, uid: string): string?
	local pets = if type(profile) == "table" then profile.pets else nil
	local rec = if type(pets) == "table" then pets[uid] else nil
	if type(rec) ~= "table" then
		return "not owned"
	elseif rec.lk == true or rec.fz or Freeze.blocked(profile, os.time()) then
		return "locked"
	elseif rec.bd == true then
		return "trade bound"
	elseif PetsConfig.isShelved(rec.sp) then
		return "shelved"
	end
	return nil
end

-- A whole offer against the player's profile (after parseOffer). (true) or (false, reason).
function TradeLogic.checkOffer(profile: any, uids: { string }): (boolean, string?)
	if Freeze.blocked(profile, os.time()) then
		return false, "locked"
	end
	if #uids > TradeLogic.MAX_PETS then
		return false, "offer full"
	end
	for _, uid in uids do
		local block = TradeLogic.offerBlock(profile, uid)
		if block then
			return false, block
		end
	end
	return true, nil
end

-- Room after the swap (R6: 500): `count` pets now, `give` leave, `get` arrive.
function TradeLogic.hasRoom(count: number, give: number, get: number, cap: number): boolean
	return count - give + get <= cap
end

-- Sessions ------------------------------------------------------------------------------------------

function TradeLogic.newSession(id: string, inviter: number, accepter: number, now: number): Session
	return {
		id = id,
		sides = {
			{ userId = inviter, offer = {}, vouchers = {}, ready = false, confirmed = false },
			{ userId = accepter, offer = {}, vouchers = {}, ready = false, confirmed = false },
		},
		state = "open",
		endsAt = nil,
		version = 0,
		offer = 0,
		changedAt = now,
	}
end

function TradeLogic.sideIndex(s: Session, userId: number): number?
	if s.sides[1].userId == userId then
		return 1
	elseif s.sides[2].userId == userId then
		return 2
	end
	return nil
end

function TradeLogic.other(index: number): number
	return if index == 1 then 2 else 1
end

-- Clears both Ready and Confirm states and stops a running countdown (every change does this).
local function reset(s: Session, now: number)
	for _, side in s.sides do
		side.ready = false
		side.confirmed = false
	end
	s.state = "open"
	s.endsAt = nil
	s.version += 1
	s.changedAt = now
end

local function sameList(a: { string }, b: { string }): boolean
	if #a ~= #b then
		return false
	end
	for i, v in a do
		if b[i] ~= v then
			return false
		end
	end
	return true
end

local function sameVouchers(a: VoucherOffer, b: VoucherOffer): boolean
	for key, n in a do
		if b[key] ~= n then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- A new offer for one side (already parsed and checked against the profile). An identical offer is
-- a no-op (it clears nothing). Refused while the trade commits or after it closed ("trade closing").
-- Returns (ok, reason?, changed).
function TradeLogic.setOffer(
	s: Session,
	userId: number,
	uids: { string },
	now: number,
	vouchers: VoucherOffer?
): (boolean, string?, boolean)
	local i = TradeLogic.sideIndex(s, userId)
	if not i then
		return false, "no trade", false
	end
	if s.state == "committing" or s.state == "closed" then
		return false, "trade closing", false
	end
	local side = s.sides[i]
	local nextVouchers: VoucherOffer = vouchers or {}
	if sameList(side.offer, uids) and sameVouchers(side.vouchers, nextVouchers) then
		return true, nil, false
	end
	side.offer = table.clone(uids)
	side.vouchers = table.clone(nextVouchers)
	s.offer += 1
	reset(s, now)
	return true, nil, true
end

-- Ready on or off. Off (or on again) during the countdown stops it and clears both Confirm states.
-- `seen`: the offer version the player's window showed (M1, security audit 2026-12-04); a Ready on
-- for an older version is refused "changed", so a Ready sent before a last-moment swap never counts
-- for the new offer. Ready off is always accepted. Returns (ok, reason?, changed).
function TradeLogic.setReady(
	s: Session,
	userId: number,
	on: boolean,
	now: number,
	seen: number
): (boolean, string?, boolean)
	local i = TradeLogic.sideIndex(s, userId)
	if not i then
		return false, "no trade", false
	end
	if s.state == "committing" or s.state == "closed" then
		return false, "trade closing", false
	end
	if on and seen ~= s.offer then
		return false, "changed", false
	end
	local side = s.sides[i]
	if side.ready == on then
		return true, nil, false -- a repeat changes nothing (and never stops a running countdown)
	end
	if not on then
		reset(s, now) -- any Ready off clears both, so the other player sees the change
		return true, nil, true
	end
	side.ready = true
	s.version += 1
	s.changedAt = now
	return true, nil, true
end

-- Whether both sides have pressed Ready and at least one pet is offered.
function TradeLogic.bothReady(s: Session): boolean
	return s.sides[1].ready and s.sides[2].ready
end

function TradeLogic.petCount(s: Session): number
	return #s.sides[1].offer + #s.sides[2].offer
end

-- Confirm (after both Ready). The second Confirm starts the countdown. A repeated Confirm is a no-op
-- (double confirm never starts a second countdown or a second commit). Reasons: "not ready" (both
-- must be Ready), "empty" (no pet on either side), "trade closing", "changed" (`seen` is not the
-- current offer version, M1). Returns (ok, reason?, started).
function TradeLogic.confirm(s: Session, userId: number, now: number, seen: number): (boolean, string?, boolean)
	local i = TradeLogic.sideIndex(s, userId)
	if not i then
		return false, "no trade", false
	end
	if s.state == "committing" or s.state == "closed" then
		return false, "trade closing", false
	end
	if seen ~= s.offer then
		return false, "changed", false
	end
	if s.state == "countdown" or s.sides[i].confirmed then
		return true, nil, false
	end
	if not TradeLogic.bothReady(s) then
		return false, "not ready", false
	end
	if TradeLogic.petCount(s) == 0 and next(s.sides[1].vouchers) == nil and next(s.sides[2].vouchers) == nil then
		return false, "empty", false
	end
	s.sides[i].confirmed = true
	s.version += 1
	s.changedAt = now
	if s.sides[TradeLogic.other(i)].confirmed then
		s.state = "countdown"
		s.endsAt = now + TradeLogic.COUNTDOWN
		return true, nil, true
	end
	return true, nil, false
end

-- The countdown ended for this exact version of the session: the server commits now.
function TradeLogic.due(s: Session, version: number, now: number): boolean
	return s.state == "countdown" and s.version == version and s.endsAt ~= nil and now >= s.endsAt
end

-- Starts the commit once (a second call is refused, so a commit never runs twice).
function TradeLogic.beginCommit(s: Session): boolean
	if s.state ~= "countdown" then
		return false
	end
	s.state = "committing"
	s.version += 1
	return true
end

-- Commit pacing per player (M2, security audit 2026-12-04: commits cost 4 profile writes and a ledger
-- key). `times`: the times this player's commits started, oldest first. Returns nil, "trade cooldown"
-- (less than COMMIT_GAP s since the last) or "trade limit" (COMMITS_PER_HOUR in the last hour).
function TradeLogic.paceBlock(times: { number }?, now: number): string?
	if not times or #times == 0 then
		return nil
	end
	if now - times[#times] < TradeLogic.COMMIT_GAP then
		return "trade cooldown"
	end
	local n = 0
	for _, at in times do
		if now - at < 3600 then
			n += 1
		end
	end
	return if n >= TradeLogic.COMMITS_PER_HOUR then "trade limit" else nil
end

-- The list after a commit starts at `now`: entries older than an hour dropped, `now` appended.
function TradeLogic.notePace(times: { number }?, now: number): { number }
	local out: { number } = {}
	local list: { number } = times or {}
	for _, at in list do
		if now - at < 3600 then
			table.insert(out, at)
		end
	end
	table.insert(out, now)
	return out
end

-- Every uid offered in the session (both sides).
function TradeLogic.offered(s: Session): { string }
	local list = table.clone(s.sides[1].offer)
	for _, uid in s.sides[2].offer do
		table.insert(list, uid)
	end
	return list
end

-- Invites ---------------------------------------------------------------------------------------------

export type InviteContext = {
	self: boolean, -- the target is the inviter
	present: boolean, -- the target is in this server (and loaded)
	fromOpen: boolean, -- the inviter accepts requests (settings.tradeRequests)
	toOpen: boolean, -- the target accepts requests
	fromAllowed: boolean, -- PolicyService IsPaidItemTradingAllowed of the inviter (false while unknown)
	toAllowed: boolean,
	distance: number?, -- studs between the two characters (nil: a character is missing)
	fromBusy: boolean, -- the inviter is in a trade or has an unresolved pendingTrade
	toBusy: boolean,
	sinceLast: number?, -- s since the inviter's last accepted invite (nil: none)
	pending: number, -- invites the inviter has waiting
	duplicate: boolean, -- the inviter already has an invite waiting for this target
	toFocus: boolean?, -- the target is thawing (holds a block reservation: Thaw focus; audit L5) or chasing
	fromFocus: boolean?, -- the inviter is thawing or chasing (Codex audit 2026-12-04 #5)
}

-- TradeInvite(userId). Reasons, in the order checked: "self", "absent", "your trade off", "trade off",
-- "trade policy", "you trading", "trading", "you focus", "trade focus", "invite pending", "invite limit",
-- "invite cooldown", "trade far".
function TradeLogic.checkInvite(c: InviteContext): (boolean, string?)
	if c.self then
		return false, "self"
	elseif not c.present then
		return false, "absent"
	elseif not c.fromOpen then
		return false, "your trade off"
	elseif not c.toOpen then
		return false, "trade off"
	elseif not c.fromAllowed or not c.toAllowed then
		return false, "trade policy"
	elseif c.fromBusy then
		return false, "you trading"
	elseif c.toBusy then
		return false, "trading"
	elseif c.fromFocus == true then
		return false, "you focus"
	elseif c.toFocus == true then
		return false, "trade focus"
	elseif c.duplicate then
		return false, "invite pending"
	elseif c.pending >= TradeLogic.MAX_PENDING then
		return false, "invite limit"
	elseif c.sinceLast ~= nil and c.sinceLast < TradeLogic.INVITE_COOLDOWN then
		return false, "invite cooldown"
	elseif c.distance == nil or c.distance ~= c.distance or c.distance > TradeLogic.INVITE_RANGE then
		return false, "trade far"
	end
	return true, nil
end

export type AcceptContext = {
	exists: boolean, -- the invite id is open (not declined, cancelled, used or expired and removed)
	mine: boolean, -- the responder is the invite's target
	age: number, -- s since the invite was sent
	fromPresent: boolean, -- the inviter is still in this server
	fromOpen: boolean,
	toOpen: boolean,
	fromAllowed: boolean,
	toAllowed: boolean,
	distance: number?,
	fromBusy: boolean,
	toBusy: boolean,
	-- Codex audit 2026-12-04 #5: thawing (a block reservation) or chasing, re-checked at accept for both
	fromFocus: boolean?,
	toFocus: boolean?,
}

-- TradeRespond(inviteId, true). Reasons: "invite gone", "invite not yours", "invite expired",
-- "absent", "trade off" (either side turned requests off), "trade policy", "trading", "you trading",
-- "trade focus" (the inviter is thawing or chasing), "you focus" (the responder is), "trade far"
-- (re-checked at accept, R11).
function TradeLogic.checkAccept(c: AcceptContext): (boolean, string?)
	if not c.exists then
		return false, "invite gone"
	elseif not c.mine then
		return false, "invite not yours"
	elseif c.age > TradeLogic.INVITE_TTL then
		return false, "invite expired"
	elseif not c.fromPresent then
		return false, "absent"
	elseif not c.fromOpen or not c.toOpen then
		return false, "trade off"
	elseif not c.fromAllowed or not c.toAllowed then
		return false, "trade policy"
	elseif c.fromBusy then
		return false, "trading"
	elseif c.toBusy then
		return false, "you trading"
	elseif c.fromFocus == true then
		return false, "trade focus"
	elseif c.toFocus == true then
		return false, "you focus"
	elseif c.distance == nil or c.distance ~= c.distance or c.distance > TradeLogic.INVITE_RANGE then
		return false, "trade far"
	end
	return true, nil
end

-- TraceBegin's trade check (Codex audit 2026-12-05 N2): a player in a trade window, or whose trade is
-- being settled, begins no trace ("you trading"). With checkAccept's focus checks the two start paths
-- exclude each other in either order: thaw first refuses the accept, accept first refuses the thaw.
function TradeLogic.checkThaw(trading: boolean): (boolean, string?)
	if trading then
		return false, "you trading"
	end
	return true, nil
end

-- The request card on the client (Codex audit 2026-12-04 #5): never over Thaw focus or a chase.
-- `age` s since the request arrived, `ttl` its life, `busy` the player is thawing or chasing now.
-- "hold" keeps it back (the bar keeps running), "show" puts it up, "drop" forgets an expired one.
function TradeLogic.requestStep(age: number, ttl: number, busy: boolean): "show" | "hold" | "drop"
	if age ~= age or age >= ttl then
		return "drop"
	end
	return if busy then "hold" else "show"
end

-- Pet records in transit ----------------------------------------------------------------------------

-- The fields a trade card and the ledger carry (QLT-03: the Spark grade `sk` travels with the pet).
-- Never the nickname (rev 50: player text of another player, not filtered for this viewer).
function TradeLogic.card(rec: any): { [string]: any }
	return {
		id = rec.id,
		sp = rec.sp,
		sz = rec.sz,
		va = rec.va,
		stars = rec.stars,
		sk = rec.sk,
		zn = rec.zn,
	}
end

-- A pet as it arrives with its new owner: same uid, species, size, variant, stars and Spark grade
-- (R26, QLT-03), its catch zone; no nickname (rev 50), unlocked, not bound, src "trade", obtained `at`.
function TradeLogic.received(rec: any, at: number): { [string]: any }
	return {
		id = rec.id,
		sp = rec.sp,
		sz = rec.sz,
		va = rec.va,
		stars = rec.stars,
		sk = rec.sk,
		lk = false,
		bd = false,
		src = "trade",
		at = at,
		zn = rec.zn,
	}
end

-- A history line's pet: species, variant, stars and the Spark grade (QLT-03-AC1).
function TradeLogic.historyPet(rec: any): { [string]: any }
	return { sp = rec.sp, va = rec.va, stars = rec.stars, sk = rec.sk }
end

-- Load repair of tradeHistory and pendingTrade. Legacy profile fields remain untouched.
-- tradeHistory is an array of tables (newest first) of at most HISTORY_MAX, pendingTrade a string id up to ID_MAX bytes
-- ("" when none). Returns the repaired field names.
function TradeLogic.repair(data: any): { string }
	local repaired: { string } = {}
	local h = data.tradeHistory
	local cleanH: { any } = {}
	local hChanged = not isArray(h)
	if type(h) == "table" then
		for _, e in h do
			if type(e) == "table" and #cleanH < TradeLogic.HISTORY_MAX then
				table.insert(cleanH, e)
			else
				hChanged = true
			end
		end
	end
	if hChanged then
		data.tradeHistory = cleanH
		table.insert(repaired, "tradeHistory")
	end
	local p = data.pendingTrade
	if p == nil or (type(p) == "string" and #p <= TradeLogic.ID_MAX) then
		if p == nil then
			data.pendingTrade = ""
		end
	else
		data.pendingTrade = ""
		table.insert(repaired, "pendingTrade")
	end
	return repaired
end

return TradeLogic
