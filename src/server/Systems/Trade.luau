--!strict
-- Face-to-face trading (GAME_SPEC R11, R40, §4 Trade, §8 Trade window; TRD-01, TRD-02, QLT-03).
-- Server-authoritative escrow: a player sends intent only (invite, respond, offer, Ready, Confirm,
-- Cancel); every remote goes through Guard (rate limit, argument specs) and every rule is
-- re-checked here from server state (Logic/TradeLogic). Offered pets are trade-locked (Pets.setTradeLocked:
-- no follow, show, evolve, release, rename or lock change) and unlock when the trade ends without a
-- commit. The commit is Data/TradeJournal over Data/TradeStore's ledger; a pendingTrade left by a
-- crash, a leave or a failed save is settled before the profile's next use (PlayerData ready step).
--
-- Player attributes for every client: `TradeOpen` (accepts requests: Settings "Trade requests" On and
-- PolicyService IsPaidItemTradingAllowed; false while unknown) and `Trading` (in a trade window).
-- Restricted accounts (IsPaidItemTradingAllowed false or not known): no Trade prompt on or for them,
-- every trade remote refused ("trade policy"), checked again at accept and at commit
-- (docs/research/MONETIZATION_POLICY.md §3 recommended default).
-- No player text crosses: names are Roblox display names; nicknames never leave their owner (rev 50).
-- Kill switch `trade` (spec rev 166, SAFE-05; Systems/KillSwitch, fail-closed): invite, accept, offer, Ready and
-- Confirm refuse "paused" (or "starting" before this server read any kill state); turning it on closes every
-- open window and invite with nothing moved, and a countdown that reaches its commit closes the same way; a
-- commit already in TradeJournal.commit settles as usual. Decline and Cancel always work.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Net)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Freeze = require(ReplicatedStorage.Shared.Logic.FreezeLogic)
local PetRegistry = require(script.Parent.PetRegistry)
local TradeLogic = require(ReplicatedStorage.Shared.Logic.TradeLogic)
local VoucherConfig = require(ReplicatedStorage.Shared.Config.Vouchers)
local VoucherLogic = require(ReplicatedStorage.Shared.Logic.VoucherLogic)
local Format = require(ReplicatedStorage.Shared.Format)
local Products = require(ReplicatedStorage.Shared.Products)
local Validate = require(script.Parent.Parent.Net.Validate)
local Guard = require(script.Parent.Parent.Net.Guard)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remotes' contracts
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local TradeJournal = require(script.Parent.Parent.Data.TradeJournal)
local ItemSecurity = require(script.Parent.Parent.Data.ItemSecurity)
local TradeStore = require(script.Parent.Parent.Data.TradeStore)
local Analytics = require(script.Parent.Parent.Analytics)
local Sync = require(script.Parent.Sync)
local Perks = require(script.Parent.Perks)
local Purchases = require(script.Parent.Purchases)
local Vouchers = require(script.Parent.Vouchers)
local Pets = require(script.Parent.Pets)
local Ice = require(script.Parent.Ice)
local Catch = require(script.Parent.Catch)
local Exhibit = require(script.Parent.Exhibit)
local Settings = require(script.Parent.Settings)
local Titles = require(script.Parent.Titles)
local QA = require(script.Parent.QA)
local Journal = require(script.Parent.Journal) -- spec rev 164 (ANL-01, ANL-02): journal events, trade index
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): the `trade` kill switch
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)

local Trade = {}

local REMOTES = { "TradeInvite", "TradeRespond", "TradeSetOffer", "TradeReady", "TradeConfirm", "TradeCancel" }

-- Guard rate limits per player (requests per second, burst) and argument specs, from Net/Contracts
-- (TradeSetOffer takes a table parsed by TradeLogic.parseOffer). The invite
-- also has TradeLogic's 5 s cooldown and 3-pending cap.
Trade.RATES = {} :: { [string]: { number } }
Trade.SPECS = {} :: { [string]: { Validate.Spec } }
for _, name in REMOTES do
	local contract = Contracts.get(name)
	Trade.RATES[name] = { contract.rate, contract.burst }
	Trade.SPECS[name] = contract.args
end

-- Settles an unknown commit in the session: tries again after these delays (s), then every last delay
-- for as long as the player stays (audit L8); the pets stay locked and pendingTrade stays set until the
-- ledger answers, and the next load settles it if the player leaves first.
Trade.RESOLVE_DELAYS = { 10, 20, 40, 60, 120, 300 }

type Invite = { id: string, from: Player, to: Player, at: number }

local priceLevels: { [Player]: number } = {}
local sessions: { [Player]: TradeLogic.Session } = {}
local partners: { [TradeLogic.Session]: { Player } } = {} -- [1] inviter, [2] accepter
local lastSent: { [TradeLogic.Session]: { [number]: any } } = {}
local invites: { [string]: Invite } = {}
local lastInvite: { [Player]: number } = {}
local resolving: { [Player]: string } = {} -- trade id whose ledger answer is unknown
local rejections: { [Player]: { string } } = {} -- "<remote> <reason>" for engine tests

local IS_STUDIO = RunService:IsStudio()

-- Test and Studio QA ports of the commit. Read only in Studio (audit L9): a live server ignores them.
Trade.env = {
	crashAt = nil :: string?, -- TradeJournal step name: the commit raises there (a crash)
	failSave = {} :: { [number]: boolean }, -- userId: the next pendingTrade save throws
	budget = nil :: number?, -- the DataStore request budget the commit sees (nil: the real one)
	clock = os.clock,
	priceLevels = {} :: { [number]: number }, -- Studio simulated players have no regional price level
	-- SAFE-05 engine tests (Codex S5-H2): called at the commit's steps ("beforeLock" right before the kill
	-- switch re-check, then every TradeJournal step name such as "decided") so a test can turn a switch on there
	onStep = nil :: ((name: string) -> ())?,
	-- SAFE-05 engine tests: the `trade` switch leaves windows and invites open, so each step's own gate is
	-- tested on a live session (the live game always closes them: Trade.pauseAll)
	keepOpenOnPause = false,
}

local function testStep(name: string)
	local fn = Trade.env.onStep
	if IS_STUDIO and fn then
		fn(name)
	end
end

local function clock(): number
	return if IS_STUDIO then Trade.env.clock() else os.clock()
end

-- Commit pacing (audit M2): the times each user's commits started on this server, by UserId so a
-- rejoin keeps them (an hour at most; TradeLogic.notePace prunes).
local paces: { [number]: { number } } = {}

-- State ---------------------------------------------------------------------------------------------

local function profileOf(player: Player): any?
	return PlayerData.get(player)
end

local function pendingOf(profile: any): string
	local p = profile and profile.pendingTrade
	return if type(p) == "string" then p else ""
end

-- Accepts requests: loaded, Trade requests On, paid item trading allowed.
function Trade.isOpen(player: Player): boolean
	local profile = profileOf(player)
	if not profile or type(profile.settings) ~= "table" then
		return false
	end
	return not Freeze.blocked(profile, os.time())
		and profile.settings.tradeRequests ~= false
		and Perks.policy(player).paidTrading == true
end

local function allowed(player: Player): boolean
	return not Freeze.blocked(profileOf(player), os.time()) and Perks.policy(player).paidTrading == true
end

local function voucherAllowed(first: Player, second: Player): boolean
	local levels = if IS_STUDIO then Trade.env.priceLevels else nil
	local firstLevel = (levels and levels[first.UserId]) or priceLevels[first]
	local secondLevel = (levels and levels[second.UserId]) or priceLevels[second]
	return allowed(first) and allowed(second) and TradeLogic.voucherPolicy(firstLevel, secondLevel)
end

-- Settings "Trade requests" On (R11; default On).
local function requestsOn(player: Player): boolean
	local profile = profileOf(player)
	return profile ~= nil and type(profile.settings) == "table" and profile.settings.tradeRequests ~= false
end

-- In a trade window, or holding an unsettled pendingTrade.
function Trade.isBusy(player: Player): boolean
	if sessions[player] ~= nil or resolving[player] ~= nil then
		return true
	end
	local profile = profileOf(player)
	return profile ~= nil and pendingOf(profile) ~= ""
end

local function publish(player: Player)
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("TradeOpen", Trade.isOpen(player))
	player:SetAttribute("Trading", sessions[player] ~= nil)
end

function Trade.refreshReview(player: Player)
	publish(player)
	local profile = profileOf(player)
	local block = profile and profile.sec and profile.sec.tradeBlock
	if type(block) == "table" and type(block.untilAt) == "number" and block.untilAt > os.time() then
		task.delay(block.untilAt - os.time() + 0.1, function()
			local current = profileOf(player)
			if current and current.sec and current.sec.tradeBlock == block then
				publish(player)
			end
		end)
	end
end

local function root(player: Player): BasePart?
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	return if part and part:IsA("BasePart") then part else nil
end

function Trade.distance(a: Player, b: Player): number?
	local ra, rb = root(a), root(b)
	if not ra or not rb then
		return nil
	end
	return (ra.Position - rb.Position).Magnitude
end

local function send(player: Player, kind: string, payload: any)
	if player.Parent == Players then
		Net.event("TradeSync"):FireClient(player, kind, payload)
	end
end

-- Invites -------------------------------------------------------------------------------------------

local function pendingCount(player: Player): number
	local n = 0
	for _, inv in invites do
		if inv.from == player then
			n += 1
		end
	end
	return n
end

local function dropInvite(inv: Invite, why: string)
	if invites[inv.id] ~= inv then
		return
	end
	invites[inv.id] = nil
	send(inv.to, "inviteGone", { id = inv.id, reason = why })
	send(inv.from, "inviteGone", { id = inv.id, reason = why, name = inv.to.DisplayName })
end

-- Cancels every open invite from or to `player` (requests turned Off, a trade opened, a leave).
local function dropInvitesOf(player: Player, why: string)
	for _, inv in invites do
		if inv.from == player or inv.to == player then
			dropInvite(inv, why)
		end
	end
end

-- Thaw focus on the server (audit L5): the player holds a block reservation (Systems/Ice), which a
-- trace begins and its end, a crack or the 8 s timeout releases, or helps on one (a co-thaw helper or
-- a Core Ice tracer, rev 93: in Thaw focus too, so it counts; integration decision 2026-12-05).
local function thawing(player: Player): boolean
	return Ice.inFocus(player)
end

-- Not free for a trade (Codex audit 2026-12-04 #5): thawing or chasing the player's own runner.
local function focused(player: Player): boolean
	return thawing(player) or Catch.active(player)
end

function Trade.invite(player: Player, userId: number): (boolean, string?)
	local paused = KillSwitch.refusal("trade")
	if paused then
		return false, paused
	end
	local target = Players:GetPlayerByUserId(userId)
	local duplicate = false
	if target then
		for _, inv in invites do
			if inv.from == player and inv.to == target then
				duplicate = true
			end
		end
	end
	local last = lastInvite[player]
	local ok, reason = TradeLogic.checkInvite({
		self = userId == player.UserId,
		present = target ~= nil and profileOf(target) ~= nil,
		fromOpen = requestsOn(player),
		toOpen = target ~= nil and requestsOn(target),
		fromAllowed = allowed(player),
		toAllowed = target ~= nil and allowed(target),
		distance = if target then Trade.distance(player, target) else nil,
		fromBusy = Trade.isBusy(player),
		toBusy = target ~= nil and Trade.isBusy(target),
		sinceLast = if last then clock() - last else nil,
		pending = pendingCount(player),
		duplicate = duplicate,
		toFocus = target ~= nil and focused(target),
		fromFocus = focused(player),
	})
	if not ok or not target then
		return false, reason
	end
	local inv: Invite = { id = HttpService:GenerateGUID(false), from = player, to = target, at = clock() }
	invites[inv.id] = inv
	lastInvite[player] = clock()
	send(target, "invite", {
		id = inv.id,
		from = player.UserId,
		name = player.DisplayName,
		user = player.Name,
		ttl = TradeLogic.INVITE_TTL,
	})
	send(player, "sent", { id = inv.id, to = target.UserId, name = target.DisplayName, user = target.Name })
	task.delay(TradeLogic.INVITE_TTL + 0.5, function()
		dropInvite(inv, "expired")
	end)
	return true, nil
end

-- Session views ---------------------------------------------------------------------------------------

local function voucherView(
	player: Player,
	side: TradeLogic.Side,
	incoming: TradeLogic.VoucherOffer
): (TradeLogic.VoucherOffer, { [string]: string })
	local available: TradeLogic.VoucherOffer = {}
	local notes: { [string]: string } = {}
	local profile = profileOf(player)
	if not profile then
		return available, notes
	end
	local now = os.time()
	for _, def in VoucherConfig.list do
		local key = def.key
		local free = VoucherLogic.tradable(profile, key, now) - (side.vouchers[key] or 0)
		if free > 0 then
			available[key] = free
		end
		if incoming[key] then
			if def.kind == "unlock" and Perks.owns(player, key) then
				notes[key] = "Already yours"
			elseif def.rateBoost and Perks.policy(player).restrictedRandom then
				notes[key] = "You can't use this"
			elseif def.kind == "coins" then
				local amount = Purchases.coinAmount(player, Products.byKey[key])
				if amount then
					notes[key] = "\u{2248} +" .. Format.coins(amount) .. " Coins for you"
				end
			end
		end
	end
	return available, notes
end

local function viewFor(s: TradeLogic.Session, i: number): { [string]: any }
	local pair = partners[s]
	local me, them = s.sides[i], s.sides[TradeLogic.other(i)]
	local other = pair[TradeLogic.other(i)]
	local otherProfile = profileOf(other)
	local cards = {}
	for _, uid in them.offer do
		local rec = otherProfile and otherProfile.pets[uid]
		if rec then
			table.insert(cards, TradeLogic.card(rec)) -- species, size, variant, stars, Spark (QLT-03); no nickname
		end
	end
	local available, notes = voucherView(pair[i], me, them.vouchers)
	local endsIn = if s.state == "countdown" and s.endsAt then math.max(0, s.endsAt - clock()) else nil
	return {
		id = s.id,
		state = s.state,
		offer = s.offer, -- the offer version: Ready and Confirm send it back (audit M1)
		endsIn = endsIn,
		serverNow = Workspace:GetServerTimeNow(),
		me = {
			offer = table.clone(me.offer),
			vouchers = table.clone(me.vouchers),
			voucherAvailable = available,
			incomingVoucherNotes = notes,
			ready = me.ready,
			confirmed = me.confirmed,
		},
		them = {
			userId = other.UserId,
			name = other.DisplayName,
			user = other.Name, -- the @username beside the display name (audit L5: a copied display name)
			offer = cards,
			vouchers = table.clone(them.vouchers),
			ready = them.ready,
			confirmed = them.confirmed,
		},
	}
end

-- Refresh private voucher details without editing the agreed offer. A held stack can
-- unlock by time alone, and spending an unreserved copy need not change either offer.
local function sendView(s: TradeLogic.Session, i: number, player: Player)
	local payload = viewFor(s, i)
	send(player, "session", payload)
	lastSent[s][i] = payload.me
end

local function push(s: TradeLogic.Session)
	local pair = partners[s]
	if not pair then
		return
	end
	for i, p in pair do
		sendView(s, i, p)
	end
end

local function refreshPrivate(s: TradeLogic.Session)
	local pair = partners[s]
	if not pair or s.state == "committing" then
		return
	end
	for i, p in pair do
		local previous = lastSent[s][i]
		local free, notes = voucherView(p, s.sides[i], s.sides[TradeLogic.other(i)].vouchers)
		for _, def in VoucherConfig.list do
			local key = def.key
			if previous.voucherAvailable[key] ~= free[key] or previous.incomingVoucherNotes[key] ~= notes[key] then
				sendView(s, i, p)
				break
			end
		end
	end
	task.delay(0.5, refreshPrivate, s)
end

local function lockOffers(s: TradeLogic.Session)
	local pair = partners[s]
	for i, p in pair do
		Pets.setTradeLocked(p, if #s.sides[i].offer > 0 then s.sides[i].offer else nil)
		Sync.markDirty(p)
	end
end

-- Ends a session without a commit: pets unlock, both windows close with `why`.
local function close(s: TradeLogic.Session, why: string, by: Player?)
	local pair = partners[s]
	if not pair then
		return
	end
	s.state = "closed"
	s.version += 1
	partners[s] = nil
	lastSent[s] = nil
	for _, p in pair do
		if sessions[p] == s then
			sessions[p] = nil
		end
		if resolving[p] == nil then
			Pets.setTradeLocked(p, nil)
		end
		Journal.log(p, "tradeTry", { id = s.id, r = why })
		publish(p)
		Sync.markDirty(p)
		send(p, "closed", { reason = why, name = if by and by ~= p then by.DisplayName else nil })
	end
end

function Trade.respond(player: Player, inviteId: string, accept: boolean): (boolean, string?)
	local inv = invites[inviteId]
	if not accept then
		if not inv then
			return false, "invite gone"
		elseif inv.to ~= player then
			return false, "invite not yours"
		end
		dropInvite(inv, "declined")
		return true, nil
	end
	local paused = KillSwitch.refusal("trade")
	if paused then
		return false, paused
	end
	local from = if inv then inv.from else nil
	local ok, reason = TradeLogic.checkAccept({
		exists = inv ~= nil,
		mine = inv ~= nil and inv.to == player,
		age = if inv then clock() - inv.at else math.huge,
		fromPresent = from ~= nil and from.Parent == Players and profileOf(from) ~= nil,
		fromOpen = from ~= nil and requestsOn(from),
		toOpen = requestsOn(player),
		fromAllowed = from ~= nil and allowed(from),
		toAllowed = allowed(player),
		distance = if from then Trade.distance(player, from) else nil,
		fromBusy = from ~= nil and Trade.isBusy(from),
		toBusy = Trade.isBusy(player),
		fromFocus = from ~= nil and focused(from),
		toFocus = focused(player),
	})
	if inv and inv.to == player and (reason == "trade focus" or reason == "you focus") then
		dropInvite(inv, "focus") -- quietly: the inviter gets no toast for it (TradeController)
	end
	if not ok or not inv or not from then
		return false, reason
	end
	invites[inv.id] = nil
	dropInvitesOf(from, "busy")
	dropInvitesOf(player, "busy")
	local s = TradeLogic.newSession(HttpService:GenerateGUID(false), from.UserId, player.UserId, clock())
	sessions[from] = s
	sessions[player] = s
	partners[s] = { from, player }
	lastSent[s] = {}
	task.delay(0.5, refreshPrivate, s)
	publish(from)
	publish(player)
	push(s)
	return true, nil
end

-- Offers, Ready, Confirm ------------------------------------------------------------------------------

local function sessionOf(player: Player): (TradeLogic.Session?, number?)
	local s = sessions[player]
	if not s then
		return nil, nil
	end
	return s, TradeLogic.sideIndex(s, player.UserId)
end

-- A review lock rescinds consent on both sides, without touching a sealed deal.
function Trade.reviewLock(player: Player, uid: string?): (string?, Player?)
	local s, i = sessionOf(player)
	if not s or not i then
		return nil, nil
	end
	local side = s.sides[i]
	local at = if uid then table.find(side.offer, uid) else nil
	if uid and not at then
		return nil, nil
	end
	if s.state == "committing" then
		return s.id, partners[s][3 - i]
	end
	if not uid then
		close(s, "locked", player)
	elseif at then
		local nextOffer = table.clone(side.offer)
		table.remove(nextOffer, at)
		local _, _, changed = TradeLogic.setOffer(s, player.UserId, nextOffer, clock(), side.vouchers)
		if changed then
			lockOffers(s)
			push(s)
		end
	end
	return nil, nil
end

function Trade.setOffer(player: Player, ...: any): (boolean, string?)
	do
		local paused = KillSwitch.refusal("trade")
		if paused then
			return false, paused
		end
	end
	local s, i = sessionOf(player)
	if not s or not i then
		return false, "no trade"
	end
	local uids, offered = ...
	local list, why, voucherOffer = TradeLogic.parseOffer(select("#", ...), uids, offered)
	if not list or not voucherOffer then
		return false, why
	end
	local otherIndex = TradeLogic.other(i)
	local other = partners[s][otherIndex]
	local profile, otherProfile = profileOf(player), profileOf(other)
	if not profile or not otherProfile then
		return false, "stale"
	end
	if not allowed(player) or not allowed(other) then
		return false, "trade policy"
	end
	local ok, reason = TradeLogic.checkOffer(profile, list)
	if not ok then
		return false, reason
	end
	if next(voucherOffer) ~= nil then
		local paused = KillSwitch.refusal("tradeVouchers")
		if paused then
			return false, paused
		end
		if not voucherAllowed(player, other) then
			return false, "voucher policy"
		end
		local refusal = TradeLogic.checkVouchers(profile, voucherOffer, os.time())
		if refusal then
			return false, refusal
		end
		if not TradeLogic.vouchersFit(otherProfile, s.sides[otherIndex].vouchers, voucherOffer) then
			return false, "their vouchers full"
		end
	end
	local done, refusal, changed = TradeLogic.setOffer(s, player.UserId, list, clock(), voucherOffer)
	if not done then
		return false, refusal
	end
	if changed then
		lockOffers(s)
		push(s)
	end
	return true, nil
end

function Trade.setReady(player: Player, on: boolean, seen: number): (boolean, string?)
	local paused = KillSwitch.refusal("trade")
	if paused then
		return false, paused
	end
	local s = sessionOf(player)
	if not s then
		return false, "no trade"
	end
	local ok, reason, changed = TradeLogic.setReady(s, player.UserId, on, clock(), seen)
	if ok and changed then
		push(s)
	end
	return ok, reason
end

local commit: (TradeLogic.Session) -> ()

local function room(s: TradeLogic.Session): (boolean, Player?, string?)
	local pair = partners[s]
	for i, p in pair do
		local profile = profileOf(p)
		if not profile then
			return false, p
		end
		local n = 0
		for _ in profile.pets do
			n += 1
		end
		local mine, theirs = s.sides[i], s.sides[TradeLogic.other(i)]
		if not TradeLogic.hasRoom(n, #mine.offer, #theirs.offer, Economy.COLLECTION_CAP) then
			return false, p
		end
		if not TradeLogic.vouchersFit(profile, mine.vouchers, theirs.vouchers) then
			return false, p, "their vouchers full"
		end
	end
	return true, nil
end

local function schedule(s: TradeLogic.Session)
	local version = s.version
	local function check()
		if s.state ~= "countdown" or s.version ~= version then
			return
		end
		if TradeLogic.due(s, version, clock()) then
			commit(s)
		else
			task.delay(math.max(0.05, (s.endsAt or 0) - clock()), check)
		end
	end
	task.delay(TradeLogic.COUNTDOWN, check)
end

-- Commit pacing of both players (audit M2): nil, or the refusal for `player`.
local function paceRefusal(s: TradeLogic.Session, player: Player): string?
	local own = TradeLogic.paceBlock(paces[player.UserId], clock())
	if own then
		return own
	end
	for _, p in partners[s] do
		if p ~= player and TradeLogic.paceBlock(paces[p.UserId], clock()) then
			return "partner cooldown"
		end
	end
	return nil
end

function Trade.confirm(player: Player, seen: number): (boolean, string?)
	local paused = KillSwitch.refusal("trade")
	if paused then
		return false, paused
	end
	local s = sessionOf(player)
	if not s then
		return false, "no trade"
	end
	local fits, full, roomReason = room(s)
	if not fits then
		return false, roomReason or (if full == player then "collection full" else "partner full")
	end
	local paced = paceRefusal(s, player)
	if paced then
		return false, paced
	end
	local ok, reason, started = TradeLogic.confirm(s, player.UserId, clock(), seen)
	if not ok then
		return false, reason
	end
	if started then
		schedule(s)
	end
	push(s)
	return true, nil
end

function Trade.cancel(player: Player): (boolean, string?)
	local s = sessionOf(player)
	if not s then
		return false, "no trade"
	end
	if s.state == "committing" then
		return false, "trade closing"
	end
	close(s, "cancelled", player)
	return true, nil
end

-- The commit -----------------------------------------------------------------------------------------

local function savePending(pair: { [number]: Player }, userIds: { number }, id: string): { [number]: boolean }
	local result: { [number]: boolean } = {}
	local waiting = #userIds
	for _, uid in userIds do
		task.spawn(function()
			local p = pair[uid]
			local ok, saved = pcall(function(): boolean
				if IS_STUDIO and Trade.env.failSave[uid] then
					Trade.env.failSave[uid] = nil
					error("QA: save failure")
				end
				return PlayerData.saveConfirmed(p, TradeLogic.SAVE_TIMEOUT, function(data: any): boolean
					return data.pendingTrade == id
				end)
			end)
			if not ok then
				warn(`[Trade] pendingTrade save for {p.Name} threw: {saved}`)
			end
			result[uid] = ok and saved == true
			waiting -= 1
		end)
	end
	local deadline = os.clock() + TradeLogic.SAVE_TIMEOUT + 2
	while waiting > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
	return result
end

-- The DataStore request budget for a whole commit (audit M2): two pendingTrade saves, a ledger decision
-- (up to 4 tries) and two saves, all UpdateAsync, which draws on both the standard read and write
-- budgets (Creator Docs, data store limits; the legacy `UpdateAsync` request type is documented as
-- "should not be used"). Mock data (Studio) has no budget; Trade.env.budget stands in for tests.
local function budgetOk(): boolean
	if IS_STUDIO and Trade.env.budget ~= nil then
		return Trade.env.budget >= TradeLogic.MIN_BUDGET
	end
	if PlayerData.USE_MOCK then
		return true
	end
	local ok, left = pcall(function(): number
		return math.min(
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead),
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
		)
	end)
	if not ok then
		warn(`[Trade] request budget unknown: {left}`)
		return false
	end
	return left >= TradeLogic.MIN_BUDGET
end

local function journalEnv(pair: { [number]: Player }, players: { Player }): TradeJournal.Env
	return {
		profile = function(userId: number): any?
			local p = pair[userId]
			if p and p.Parent == Players then
				return PlayerData.get(p)
			end
			return nil
		end,
		savePending = function(userIds: { number }, id: string): { [number]: boolean }
			return savePending(pair, userIds, id)
		end,
		decide = TradeStore.decide,
		save = function(userId: number)
			local p = pair[userId]
			if p then
				PlayerData.save(p)
			end
		end,
		discover = Pets.discover,
		step = function(name: string)
			testStep(name)
			if IS_STUDIO and Trade.env.crashAt == name then
				Trade.env.crashAt = nil
				error(`QA crash at {name}`)
			end
		end,
		now = os.time,
		cap = Economy.COLLECTION_CAP,
		budgetOk = budgetOk,
		duplicate = PetRegistry.duplicate,
		-- spec rev 164 (ANL-02): where the trade was decided, and each pet's income per second and rarity
		meta = function(): { [string]: any }
			return {
				job = string.sub(game.JobId, 1, 40),
				place = game.PlaceId,
				ch = PlayerData.CHANNEL,
			}
		end,
		value = function(rec: any): (number?, string?)
			local sp = PetsConfig.byId[rec.sp]
			if not sp then
				return nil, nil
			end
			return EconomyLogic.petIncome(rec, sp :: any), (sp :: any).rarity
		end,
		-- Codex audit 2026-12-09 M1: both indexes list the trade before its ledger can exist
		index = Journal.indexOpen,
		voucherSettled = function(userId: number): boolean
			return not Vouchers.isSaving(pair[userId])
		end,
		voucherPause = function(): string?
			return KillSwitch.refusal("tradeVouchers")
		end,
		voucherAllowed = function(): boolean
			return voucherAllowed(players[1], players[2])
		end,
	}
end

-- SAFE-03 (Detection, hard signal `trade.anomaly`): `fn(player, tradeId, missing)` when a commit applied a
-- side whose given pets were already gone (the giver is the one scored).
local anomalyListeners: { (Player, string, { string }) -> () } = {}
function Trade.onAnomaly(fn: (Player, string, { string }) -> ())
	table.insert(anomalyListeners, fn)
end

-- A missing debit is discovered at the giver. The paid units are now at the
-- receiver, who may already have left or be settling the same ledger elsewhere.
local function reviewReceived(entry: any)
	local receiver = Players:GetPlayerByUserId(entry.with)
	local data: any = if receiver then PlayerData.get(receiver) else nil
	for key, n in entry.gaveVouchers or {} do
		local now = os.time()
		if receiver and data and data.pendingTrade ~= entry.id then
			local ok, why = ItemSecurity.anomaly(data, key, n, entry.id, now)
			if ok then
				Sync.markDirty(receiver)
				PlayerData.save(receiver)
			else
				warn(`[Trade] ALERT {entry.id} receiver {entry.with} {key}: {why}`)
			end
		else
			local message = {
				kind = "admin",
				ch = PlayerData.CHANNEL,
				id = HttpService:GenerateGUID(false),
				by = 0,
				byName = "System",
				reason = "Automatic review | trade.anomaly",
				at = now,
				act = {
					k = "freeze",
					scope = "item",
					sku = key,
					origin = "paid",
					n = n,
					on = true,
					code = "trade.anomaly",
					caseId = entry.id,
				},
			}
			task.spawn(PlayerData.sendReview, entry.with, message)
		end
	end
end

-- After a commit applied this player's side: tell the client and the systems that listen.
local function journalApplied(player: Player, res: TradeJournal.Applied, load: boolean?)
	local got = {}
	for _, pet in res.added do
		PetRegistry.note(pet, res.entry.id, res.entry.at, "trade", res.entry.with, player.UserId)
		table.insert(got, pet.id)
		-- Immediate settlement goes through Pets.onGranted. Load recovery
		-- applies directly to the profile before the player's systems start.
		if load then
			Journal.petIn(player, pet)
		end
	end
	for _, card in res.removedCards do
		Journal.petOut(player, card, "trade", res.entry.id)
	end
	local entry = res.entry
	Journal.log(player, "trade", {
		id = entry.id,
		w = entry.with,
		gave = res.removed,
		got = got,
		load = load,
		gaveVouchers = entry.gaveVouchers,
		gotVouchers = entry.gotVouchers,
		vo = entry.vo,
	})
	if entry.vo == "paid" then
		for key, n in entry.gaveVouchers do
			local debited = n - (res.missingVouchers[key] or 0)
			if debited > 0 then
				Journal.log(
					player,
					"itemOut",
					{ type = key, origin = "paid", n = debited, how = "trade", ref = entry.id }
				)
			end
		end
		for key, n in entry.gotVouchers do
			Journal.log(player, "itemIn", { type = key, origin = "paid", n = n, how = "trade", ref = entry.id })
		end
		Analytics.voucherTraded(player, entry.gaveVouchers, entry.gotVouchers, res.gift)
	end
	local missing = table.clone(res.missing)
	local missingUnits = #missing
	for key, units in res.missingVouchers do
		table.insert(missing, ("voucher %s x%d"):format(key, units))
		missingUnits += units
	end
	if missingUnits > 0 then
		reviewReceived(entry)
		warn(
			("[Trade] ALERT trade %s: %s gave %s already gone"):format(
				entry.id,
				player.Name,
				table.concat(missing, ", ")
			)
		)
		Analytics.custom(player, "TradeAnomaly", missingUnits, { tostring(entry.id) })
		for _, fn in anomalyListeners do
			task.spawn(fn, player, tostring(entry.id), table.clone(missing))
		end
	end
end

local function afterApply(player: Player, res: TradeJournal.Applied)
	Pets.announceTrade(player, res.removed, res.followerLeft, res.added, res.isNew)
	if #res.added > 0 then
		Exhibit.autoFill(player) -- received pets arrive Stored; the free-slot fill may show them (R40)
	end
	Exhibit.refresh(player)
	Titles.check(player)
	Analytics.custom(player, "TradeCompleted", #res.added, { tostring(#res.removed), tostring(#res.added) })
	journalApplied(player, res)
	Sync.markDirty(player)
end

local function unlock(player: Player)
	Pets.setTradeLocked(player, nil)
	Pets.setPendingGives(player, nil)
end

-- Keeps the pets of an undecided trade locked and asks the ledger again later: RESOLVE_DELAYS, then
-- every last delay for as long as the player stays (audit L8). A decided ledger unlocks; the next load
-- settles it if the player leaves first.
local function resolveLater(player: Player, id: string, uids: { string })
	resolving[player] = id
	Pets.setTradeLocked(player, uids)
	Pets.setPendingGives(player, id, uids)
	task.spawn(function()
		local tries = 0
		while true do
			tries += 1
			task.wait(Trade.RESOLVE_DELAYS[math.min(tries, #Trade.RESOLVE_DELAYS)])
			if resolving[player] ~= id or player.Parent ~= Players then
				return
			end
			local profile = profileOf(player)
			if not profile or pendingOf(profile) ~= id then
				resolving[player] = nil
				unlock(player)
				publish(player)
				return
			end
			local ok, what, res = TradeJournal.recover({
				decide = TradeStore.decide,
				discover = Pets.discover,
				now = os.time,
			}, profile, player.UserId)
			if ok then
				print(`[Trade] {player.Name}: trade {id} settled later ({what})`)
				resolving[player] = nil
				unlock(player)
				if res then
					-- The original commit lost its acknowledgement and left an
					-- open index entry, just as on a pending trade at load.
					Journal.indexOne(player.UserId, res.entry.id, res.entry.at, res.entry.with, "committed")
					afterApply(player, res)
					send(player, "done", { entry = res.entry })
				elseif what == "aborted" then
					Journal.log(player, "tradeTry", { id = id, r = "settled aborted" })
				end
				PlayerData.save(player)
				publish(player)
				return
			end
			if tries == #Trade.RESOLVE_DELAYS then
				warn(
					`[Trade] {player.Name}: trade {id} still undecided; retrying every {Trade.RESOLVE_DELAYS[tries]} s`
				)
			end
		end
	end)
end

commit = function(s: TradeLogic.Session)
	if not TradeLogic.beginCommit(s) then
		return
	end
	local pair = partners[s]
	push(s)
	local byId: { [number]: Player } = {}
	local parties: { TradeJournal.Party } = {}
	for i, p in pair do
		byId[p.UserId] = p
		parties[i] = {
			userId = p.UserId,
			name = p.DisplayName,
			give = table.clone(s.sides[i].offer),
			uname = p.Name,
			vouchers = table.clone(s.sides[i].vouchers),
		}
	end
	-- restricted accounts are checked again at the commit (policy §3)
	for _, p in pair do
		if not allowed(p) then
			close(s, "trade policy")
			return
		end
	end
	-- the kill switch is checked again here, before anything is locked or written (SAFE-05)
	testStep("beforeLock")
	if KillSwitch.refusal("trade") then
		close(s, "paused")
		return
	end
	-- pacing (audit M2): every commit that starts counts; entries older than an hour drop out
	local now = clock()
	for uid, times in paces do
		if now - times[#times] >= 3600 then
			paces[uid] = nil
		end
	end
	for i, p in pair do
		paces[p.UserId] = TradeLogic.notePace(paces[p.UserId], now)
		-- the gives stay locked for every removal path while pendingTrade holds this id (audit M3)
		Pets.setPendingGives(p, s.id, parties[i].give)
	end
	task.spawn(function()
		local ok, outcome = pcall(TradeJournal.commit, journalEnv(byId, pair), s.id, parties)
		partners[s] = nil
		lastSent[s] = nil
		s.state = "closed"
		for _, p in pair do
			if sessions[p] == s then
				sessions[p] = nil
			end
		end
		if not ok or (outcome :: any).result == "unknown" then
			-- a crash in the commit (Studio QA) or no ledger answer: nothing is assumed; the pets stay
			-- locked while pendingTrade is set, the ledger settles it (now or at the next load)
			warn(`[Trade] trade {s.id} undecided: {if ok then "ledger unknown" else outcome}`)
			for _, p in pair do
				Journal.log(p, "tradeTry", { id = s.id, r = "checking" })
			end
			for i, p in pair do
				local profile = profileOf(p)
				if p.Parent == Players and profile and pendingOf(profile) == s.id then
					resolveLater(p, s.id, parties[i].give)
				else
					unlock(p)
				end
				publish(p)
				Sync.markDirty(p)
				send(p, "closed", { reason = "checking" })
			end
			return
		end
		local result = outcome :: TradeJournal.Outcome
		for _, p in pair do
			if resolving[p] == nil then
				unlock(p)
			end
			publish(p)
			Sync.markDirty(p)
		end
		if result.result == "done" then
			print(`[Trade] trade {s.id} committed: {pair[1].Name} <-> {pair[2].Name}`)
			-- spec rev 164 (ANL-02): both players' trade index, whether or not they are still here
			local at = if type(result.ledger) == "table" and type(result.ledger.at) == "number"
				then result.ledger.at
				else os.time()
			Journal.indexTrade({ pair[1].UserId, pair[2].UserId }, s.id, at, "committed")
			for _, p in pair do
				local res = result.applied[p.UserId]
				if res and p.Parent == Players then
					afterApply(p, res)
					send(p, "done", { entry = res.entry })
				end
			end
		else
			print(`[Trade] trade {s.id} aborted: {result.reason}`)
			for _, p in pair do
				send(p, "closed", { reason = result.reason or "aborted" })
				Journal.log(p, "tradeTry", { id = s.id, r = result.reason or "aborted" })
			end
		end
	end)
end

-- Kill switch (SAFE-05) ------------------------------------------------------------------------------

-- The `trade` switch turned on here: every open window and countdown closes with nothing moved ("paused"),
-- every invite goes. Sessions already committing are left to settle. Returns how many windows closed.
function Trade.pauseAll(): number
	local open: { TradeLogic.Session } = {}
	for s in partners do
		if s.state ~= "committing" then
			table.insert(open, s)
		end
	end
	for _, s in open do
		close(s, "paused")
	end
	for _, inv in invites do
		dropInvite(inv, "paused")
	end
	return #open
end

local function pauseVoucherTrades()
	local open: { TradeLogic.Session } = {}
	for s in partners do
		if s.state ~= "committing" and (next(s.sides[1].vouchers) or next(s.sides[2].vouchers)) then
			table.insert(open, s)
		end
	end
	for _, s in open do
		close(s, "paused")
	end
end

-- Leaving, settings and policy ----------------------------------------------------------------------

-- A player leaves (PlayerRemoving; engine tests call it to simulate a leave): an open trade or a
-- countdown is cancelled (TRD-02-AC2); a commit already running decides on its own (the leaver's side
-- applies at their next load). Invites go, the locks go.
function Trade.onLeave(player: Player)
	priceLevels[player] = nil
	local s = sessions[player]
	if s and s.state ~= "committing" then
		close(s, "left", player)
	end
	dropInvitesOf(player, "left")
	sessions[player] = nil
	lastInvite[player] = nil
	resolving[player] = nil
	rejections[player] = nil
	unlock(player)
end

-- TradeOpen follows the setting; Off cancels every invite to or from the player (R11).
local function onSetting(player: Player, key: string, value: any)
	if key ~= "tradeRequests" then
		return
	end
	if value == false then
		dropInvitesOf(player, "off")
	end
	publish(player)
end

-- The PlayerData ready step (registered by the server bootstrap before the first load): repairs the
-- trade fields and settles a pendingTrade from the ledger before any system sees the profile.
function Trade.settle(player: Player, data: any): (boolean, string?)
	local repaired = TradeLogic.repair(data)
	if #repaired > 0 then
		warn(`[Trade] repaired trade fields for {player.Name}: {table.concat(repaired, ", ")}`)
	end
	local pending = if type(data.pendingTrade) == "string" then data.pendingTrade else ""
	local ok, what, res = TradeJournal.recover({
		decide = TradeStore.decide,
		discover = Pets.discover,
		now = os.time,
	}, data, player.UserId)
	if not ok then
		return false, what
	end
	-- spec rev 164 (ANL-01, ANL-02): a trade settled at load is journaled and indexed for this side
	if res then
		journalApplied(player, res, true)
		Journal.indexOne(player.UserId, res.entry.id, res.entry.at, res.entry.with, "committed")
	elseif what == "aborted" and pending ~= "" then
		Journal.log(player, "tradeTry", { id = pending, r = "settled aborted" })
	end
	if what ~= "none" then
		print(`[Trade] {player.Name}: pending trade settled at load ({what})`)
	end
	return true, nil
end

-- Engine tests and QA -----------------------------------------------------------------------------------

function Trade.sessionOf(player: Player): TradeLogic.Session?
	return sessions[player]
end

-- Studio tests inspect what was sent, not a newly computed view.
function Trade.lastSentForQA(player: Player): any
	assert(IS_STUDIO, "Studio only")
	local s, i = sessionOf(player)
	return if s and i and lastSent[s] then lastSent[s][i] else nil
end

function Trade.view(player: Player): { [string]: any }?
	local s, i = sessionOf(player)
	if not s or not i then
		return nil
	end
	return viewFor(s, i)
end

function Trade.invitesOf(player: Player): { { id: string, from: number, to: number } }
	local list = {}
	for _, inv in invites do
		if inv.from == player or inv.to == player then
			table.insert(list, { id = inv.id, from = inv.from.UserId, to = inv.to.UserId })
		end
	end
	return list
end

function Trade.rejections(player: Player): { string }
	return table.clone(rejections[player] or {})
end

function Trade.clearForTests(player: Player)
	assert(RunService:IsStudio(), "QA only")
	Trade.onLeave(player)
	lastInvite[player] = nil
	paces[player.UserId] = nil -- engine cases trade back to back (the 20 s pacing is tested on its own)
	publish(player)
end

function Trade.isResolving(player: Player): string?
	return resolving[player]
end

-- Roblox price levels are session-scoped and never sent to the client.
local function loadPriceLevel(player: Player)
	local ok, levels = pcall(function()
		return MarketplaceService:GetUsersPriceLevelsAsync({ player.UserId })
	end)
	if not ok or type(levels) ~= "table" or player.Parent ~= Players then
		return
	end
	for _, row in levels do
		local level = if type(row) == "table" then row.PriceLevel else nil
		if
			type(level) == "number"
			and row.UserId == player.UserId
			and level >= 1
			and level <= 1000
			and level % 1 == 0
		then
			priceLevels[player] = level
			return
		end
	end
end

function Trade.start()
	Vouchers.setEscrowProvider(function(player: Player, key: string): number
		local session, i = sessionOf(player)
		return if session and i then session.sides[i].vouchers[key] or 0 else 0
	end)
	if VoucherConfig.PRICE_LEVEL_GATE then
		Players.PlayerAdded:Connect(loadPriceLevel)
		for _, player in Players:GetPlayers() do
			task.spawn(loadPriceLevel, player)
		end
	end
	KillSwitch.onChanged(function(id: string, on: boolean)
		if id == "trade" and on and not (IS_STUDIO and Trade.env.keepOpenOnPause) then
			local n = Trade.pauseAll()
			if n > 0 then
				print(`[Trade] kill switch: {n} open trade(s) closed, nothing moved`)
			end
		elseif id == "tradeVouchers" and on and not (IS_STUDIO and Trade.env.keepOpenOnPause) then
			pauseVoucherTrades()
		end
	end)
	-- Codex audit 2026-12-05 N2: the thaw side of the mutual exclusion (accept re-checks focus above;
	-- TraceBegin asks this): a trade window open, or its trade being settled, refuses the trace
	Ice.setTradeCheck(function(player: Player): string?
		return (select(2, TradeLogic.checkThaw(sessions[player] ~= nil or resolving[player] ~= nil)))
	end)
	Guard.on("TradeInvite", function(player, userId)
		return Trade.invite(player, userId)
	end)
	Guard.on("TradeRespond", function(player, inviteId, accept)
		return Trade.respond(player, inviteId, accept)
	end)
	Guard.on("TradeSetOffer", function(player, ...)
		return Trade.setOffer(player, ...)
	end)
	Guard.on("TradeReady", function(player, value, seen)
		return Trade.setReady(player, value, seen)
	end)
	Guard.on("TradeConfirm", function(player, seen)
		return Trade.confirm(player, seen)
	end)
	Guard.on("TradeCancel", function(player)
		return Trade.cancel(player)
	end)
	local isTrade: { [string]: boolean } = {}
	for _, name in REMOTES do
		isTrade[name] = true
	end
	Guard.onReject(function(player: Player, remote: string, reason: string, _count: number)
		-- a delayed rate-drop report can arrive after the leave: never re-create the entry (audit L7)
		if isTrade[remote] and player.Parent == Players then
			local list = rejections[player] or {}
			rejections[player] = list
			table.insert(list, `{remote} {reason}`)
			if #list > 50 then
				table.remove(list, 1)
			end
		end
	end)

	PlayerData.onLoaded(function(player: Player)
		if not sessions[player] and not resolving[player] then
			Pets.setTradeLocked(player, nil) -- a reload (Studio QA) starts with no locks of the old session
		end
		Trade.refreshReview(player)
	end)
	Settings.onChanged(onSetting)
	Perks.onChanged(function(player: Player?)
		if player then
			publish(player)
		else
			for _, p in Players:GetPlayers() do
				publish(p)
			end
		end
	end)
	Players.PlayerRemoving:Connect(Trade.onLeave)

	-- Studio QA (audit L9): QA.call already refuses outside Studio; commands that act on a player also
	-- need that player on the QA allowlist (Studio test players or the studio account), as elsewhere.
	local function qaPlayer(userId: any): Player?
		if type(userId) ~= "number" or not QA.allowed(IS_STUDIO, userId) then
			return nil
		end
		return Players:GetPlayerByUserId(userId)
	end
	QA.register(
		"trade",
		"trade(userId) the player's trade state: session view, invites, pendingTrade, resolving, history size",
		function(userId: number)
			local p = qaPlayer(userId)
			local profile = p and profileOf(p)
			if not p or not profile then
				return nil
			end
			return {
				view = Trade.view(p),
				invites = Trade.invitesOf(p),
				pendingTrade = pendingOf(profile),
				resolving = resolving[p],
				history = #profile.tradeHistory,
				open = Trade.isOpen(p),
				rejections = Trade.rejections(p),
			}
		end
	)
	QA.register(
		"tradePolicy",
		"tradePolicy(userId, allowed) set IsPaidItemTradingAllowed for the session",
		function(userId: number, allow: boolean)
			local p = qaPlayer(userId)
			if not p then
				return false
			end
			Perks.setPolicyForQA(p, Perks.policy(p).restrictedRandom, allow == true)
			return true
		end
	)
	QA.register(
		"tradeCrashAt",
		"tradeCrashAt(step?) the next commit raises after: checked, pendingSet, pendingSaved, decided, applied1, applied2",
		function(step: string?)
			if not QA.allowed(IS_STUDIO, nil) then
				return false
			end
			Trade.env.crashAt = if type(step) == "string" then step else nil
			return true
		end
	)
	QA.register(
		"tradeFailSave",
		"tradeFailSave(userId) the next pendingTrade save of this user throws",
		function(userId: number)
			if not qaPlayer(userId) then
				return false
			end
			Trade.env.failSave[userId] = true
			return true
		end
	)
	QA.register(
		"tradeFailLedger",
		"tradeFailLedger(n) the next n ledger attempts throw (4 attempts per decide)",
		function(n: number)
			if not QA.allowed(IS_STUDIO, nil) or type(n) ~= "number" or n ~= n then
				return false
			end
			TradeStore.failNextForQA(math.clamp(math.floor(n), 0, 100))
			return true
		end
	)
	QA.register("tradeLedger", "tradeLedger(id) read a ledger entry (support)", function(id: string)
		if not QA.allowed(IS_STUDIO, nil) or type(id) ~= "string" or #id > TradeLogic.ID_MAX then
			return nil
		end
		return TradeStore.read(id)
	end)
end

return Trade
