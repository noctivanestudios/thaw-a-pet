--!strict
-- Pure purchase rules (GAME_SPEC §10, R14, R16; SHP-01; rev 128: no offer grants a pet). No Instances, no services: the server
-- router (Systems/Receipts), the purchase system (Systems/Purchases), the shop UI (SHP-02) and the
-- tests call the same functions with plain tables.
--
-- Receipt ledger in the profile (§5):
--   purchases[PurchaseId] = os.time() the receipt was recorded (kept 90 days; at most 300 live entries:
--     a new receipt waits as NotProcessedYet while 300 are live, a live one is never evicted)
--   pendingGrants[PurchaseId] = { k = offer key, at = time, n = staged amount? } while its goods are
--     not applied yet. A receipt is recorded together with its pending grant, saved, and only then
--     applied; a pending grant left by a crash is applied when the profile loads again.
--   A receipt of a retired product (Products.retired, rev 128) is recorded with no pending grant.

local Products = require(script.Parent.Parent.Products)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local DailyLogic = require(script.Parent.DailyLogic)

local PurchaseLogic = {}

PurchaseLogic.RETENTION_SECONDS = 90 * 24 * 3600 -- §4 Shop: age-based retention 90 days
PurchaseLogic.MAX_RECEIPTS = 300 -- live receipts held at most (save size; SHP-01-AC1 needs > 150)
PurchaseLogic.MAX_PURCHASE_ID = 128 -- characters
PurchaseLogic.BOOST_MAX_SECONDS = 4 * 3600 -- R14: timed boosts store at most 4 h
PurchaseLogic.FESTIVAL_MAX_SECONDS = 2 * 3600 -- §4 Festival: extends, max 2 h
PurchaseLogic.QUOTE_SECONDS = 600 -- a coin pack amount shown before the prompt stays valid 10 min

-- Profile field of each timed boost product.
PurchaseLogic.BOOST_FIELD = { heatRush = "heatUntil", incomeRush = "incomeUntil" } :: { [string]: string }

export type Decision = "PurchaseGranted" | "NotProcessedYet"

PurchaseLogic.GRANTED = "PurchaseGranted" :: Decision
PurchaseLogic.NOT_YET = "NotProcessedYet" :: Decision
export type Pending = { k: string, at: number, n: number? }
export type Ledger = { purchases: { [string]: number }, pendingGrants: { [string]: Pending } }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function wholeNonNegative(n: any): boolean
	return finite(n) and n >= 0 and math.floor(n) == n
end

-- Calls `fn` in pcall; after a failure waits delays[i] seconds and tries again (1 + #delays tries in
-- all). Returns (true, result) from the first success, or (false, last error). `wait` defaults to
-- task.wait (tests pass a no-op).
function PurchaseLogic.retry(fn: () -> any, delays: { number }, wait: ((number) -> ())?): (boolean, any)
	local ok, result = pcall(fn)
	for _, delay in delays do
		if ok then
			break
		end
		if wait then
			wait(delay)
		else
			task.wait(delay)
		end
		ok, result = pcall(fn)
	end
	return ok, result
end

-- Receipt dictionary from MarketplaceService.ProcessReceipt: PurchaseId (string), PlayerId and
-- ProductId (positive whole numbers; Studio test players have negative UserIds).
function PurchaseLogic.validReceipt(info: any): (boolean, string?)
	if type(info) ~= "table" then
		return false, "receipt"
	end
	local id = info.PurchaseId
	if type(id) ~= "string" or #id == 0 or #id > PurchaseLogic.MAX_PURCHASE_ID then
		return false, "purchase id"
	end
	if not finite(info.PlayerId) or math.floor(info.PlayerId) ~= info.PlayerId or info.PlayerId == 0 then
		return false, "player id"
	end
	if not wholeNonNegative(info.ProductId) or info.ProductId == 0 then
		return false, "product id"
	end
	return true
end

-- Ledger -------------------------------------------------------------------------------------------

function PurchaseLogic.hasReceipt(ledger: Ledger, purchaseId: string): boolean
	return ledger.purchases[purchaseId] ~= nil
end

-- True while Roblox may still redeliver this receipt: settled within the retention (§4 Shop), its time
-- in the future (another server's clock ahead), or its grant still pending.
local function live(ledger: Ledger, id: string, at: any, now: number): boolean
	return ledger.pendingGrants[id] ~= nil or (finite(at) and now - at <= PurchaseLogic.RETENTION_SECONDS)
end

-- Drops receipts older than the retention; nothing else, so the result does not depend on the order
-- receipts arrived in, on equal timestamps or on how full the ledger is. MAX_RECEIPTS is enforced
-- before a receipt is recorded (`ledgerFull`), never by evicting a live receipt: an evicted PurchaseId
-- that is redelivered later would be granted again. A receipt whose grant is still pending is never
-- dropped. `protectId` (the receipt being saved) is never dropped either. Returns how many were removed.
function PurchaseLogic.prune(ledger: Ledger, now: number, protectId: string?): number
	local removed = 0
	for id, at in ledger.purchases do
		if id ~= protectId and not live(ledger, id, at, now) then
			ledger.purchases[id] = nil
			removed += 1
		end
	end
	return removed
end

-- Live receipts (those `prune` keeps) plus pending grants without a receipt entry.
function PurchaseLogic.liveCount(ledger: Ledger, now: number): number
	local n = 0
	for id, at in ledger.purchases do
		if live(ledger, id, at, now) then
			n += 1
		end
	end
	for id in ledger.pendingGrants do
		if ledger.purchases[id] == nil then
			n += 1
		end
	end
	return n
end

-- True when no new receipt fits: MAX_RECEIPTS live receipts are held. The router then answers
-- NotProcessedYet (Roblox redelivers the receipt later; it fits once older ones pass the retention)
-- and the shop refuses product prompts, so nobody pays into a full ledger.
function PurchaseLogic.ledgerFull(ledger: Ledger, now: number): boolean
	return PurchaseLogic.liveCount(ledger, now) >= PurchaseLogic.MAX_RECEIPTS
end

-- Records a receipt with its pending grant (before the save that makes it durable).
function PurchaseLogic.record(ledger: Ledger, purchaseId: string, key: string, now: number, amount: number?)
	ledger.purchases[purchaseId] = now
	ledger.pendingGrants[purchaseId] = { k = key, at = now, n = amount }
end

-- Records a receipt that grants nothing (a retired product, rev 128): its PurchaseId only, so a
-- redelivery is a duplicate.
function PurchaseLogic.recordResolved(ledger: Ledger, purchaseId: string, now: number)
	ledger.purchases[purchaseId] = now
end

-- Drops the pending grants of retired products (rev 128: the Starter Pack and Thaw Charge never grant
-- again). Their receipts stay in the ledger, so a redelivery is a duplicate and grants nothing.
-- Returns the dropped PurchaseIds.
function PurchaseLogic.dropRetired(ledger: Ledger): { string }
	local dropped: { string } = {}
	for id, entry in ledger.pendingGrants do
		if type(entry) == "table" and Products.retiredByKey[entry.k] ~= nil then
			table.insert(dropped, id)
		end
	end
	table.sort(dropped)
	for _, id in dropped do
		ledger.pendingGrants[id] = nil
	end
	return dropped
end

-- Undoes `record` after a failed save: nothing of this receipt stays in the profile.
function PurchaseLogic.unrecord(ledger: Ledger, purchaseId: string)
	ledger.purchases[purchaseId] = nil
	ledger.pendingGrants[purchaseId] = nil
end

-- Pending grant ids, oldest first (the order they are applied in).
function PurchaseLogic.pendingIds(ledger: Ledger): { string }
	local ids = {}
	for id in ledger.pendingGrants do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ea, eb = ledger.pendingGrants[a], ledger.pendingGrants[b]
		if ea.at ~= eb.at then
			return ea.at < eb.at
		end
		return a < b
	end)
	return ids
end

-- Whether a saved purchase of this offer is still waiting for its grant.
function PurchaseLogic.hasPendingKey(ledger: Ledger, key: string): boolean
	for _, entry in ledger.pendingGrants do
		if entry.k == key then
			return true
		end
	end
	return false
end

-- Timed boosts and the festival ---------------------------------------------------------------------

-- New end time when `seconds` are granted for free (achievement rushes): extends from the later of now and
-- the current end, never beyond now + maxSeconds (R14: extends, never multiplies), and never shortens an end
-- a paid grant put past the cap (extendPaid).
function PurchaseLogic.extendUntil(current: number, now: number, seconds: number, maxSeconds: number): number
	local from = if finite(current) then math.max(current, now) else now
	return math.max(from, math.min(from + seconds, now + maxSeconds))
end

-- New end time when a receipt grants `seconds` (Codex audit 2026-12-09 M3): the whole bought time, from the
-- later of now and the current end. The cap gates the prompt (hasRoom, "boost full"), never the receipt: a
-- receipt can settle after the stored time grew (redelivered after a failed save, a stuck receipt past
-- RECEIPT_HOLD, bought outside the game, a festival on another server), and capping it then silently cut
-- paid minutes. Spec rev 163 (draft) replaces this path with vouchers, whose use is refused when it does not fit.
function PurchaseLogic.extendPaid(current: number, now: number, seconds: number): number
	local from = if finite(current) then math.max(current, now) else now
	return from + (if finite(seconds) then math.max(0, seconds) else 0)
end

-- True when buying `seconds` more fits under the cap in full (a purchase is never partly wasted).
function PurchaseLogic.hasRoom(current: number, now: number, seconds: number, maxSeconds: number): boolean
	local left = if finite(current) then math.max(current - now, 0) else 0
	return left + seconds <= maxSeconds
end

-- Coin packs ----------------------------------------------------------------------------------------

-- Base income of the best unlocked zone (zone 1: 1, zone 2: 10, ...), at least the starter zone's.
function PurchaseLogic.bestZoneBase(zones: { [string]: boolean }?): number
	local best = Biomes.starter.rules.income
	for _, b in Biomes.list do
		if zones and zones[b.id] == true and b.rules.income > best then
			best = b.rules.income
		end
	end
	return best
end

-- Coins a pack gives (§10): `minutes` of exhibit income at the moment of purchase, at least the
-- pack's minimum x the best zone base. Whole Coins; nil for an offer that is not a coin pack.
-- SHP-02 ("exact amount shown before buying"): the income term is rounded half up to 2 significant
-- digits (DailyLogic.nice, as the VIP daily reward), so the shop's short number (41K, 1.3M) is the amount
-- paid. The callers pass the steady income (no timed boosts, §2 rev 55).
function PurchaseLogic.coinPackAmount(offer: Products.Offer, incomePerSecond: number, zoneBase: number): number?
	local minimum = Products.COIN_PACK_MIN[offer.key]
	local minutes = offer.minutes
	if offer.useKind ~= "coins" or minimum == nil or minutes == nil then
		return nil
	end
	local income = if finite(incomePerSecond) and incomePerSecond > 0 then incomePerSecond else 0
	local base = if finite(zoneBase) and zoneBase > 0 then zoneBase else 1
	return math.max(DailyLogic.nice(minutes * 60 * income), DailyLogic.nice(minimum * base, true))
end

-- Prompt checks -------------------------------------------------------------------------------------

export type PromptContext = {
	restricted: boolean, -- PolicyService ArePaidRandomItemsRestricted (true while unknown)
	ownsPass: boolean?,
	oneTimeDone: boolean?,
	-- a prompt for this product is open or its receipt is not resolved yet: one at a time, so a
	-- one-time offer cannot be bought twice and a boost cap is checked against the settled end time
	inProgress: boolean?,
	-- the receipt ledger holds MAX_RECEIPTS live receipts (`ledgerFull`): a new receipt could not settle
	receiptsFull: boolean?,
	voucherCount: number?,
	now: number?,
	boostUntil: number?, -- current end of this offer's timed boost
	festivalUntil: number?,
	-- festival prompts other players have open or unresolved: the festival is one per server, so their
	-- minutes count against the 2 h cap too (no buyer pays for minutes the cap would cut)
	festivalPending: number?,
}

-- Why the player may not be prompted for this offer now, or nil when the prompt may open. Reasons are
-- UiText.reason keys.
function PurchaseLogic.promptRefusal(offer: Products.Offer?, ctx: PromptContext): string?
	if offer == nil then
		return "option"
	end
	if offer.withdrawn or Products.isPlaceholder(offer) then
		return "unavailable"
	end
	if offer.rateBoost and ctx.restricted then
		return "restricted" -- R16: "Not available for your account"
	end
	if offer.kind == "pass" then
		return if ctx.ownsPass then "owned" else nil
	end
	if ctx.inProgress then
		return "in progress"
	end
	if ctx.receiptsFull then
		return "unavailable"
	end
	if offer.grant == "voucher" then
		return if (ctx.voucherCount or 0) >= 999 then "vouchers full" else nil
	end
	if offer.oneTime and ctx.oneTimeDone then
		return "owned"
	end
	local now = ctx.now or 0
	local seconds = (offer.minutes or 0) * 60
	if offer.useKind == "boost" and ctx.boostUntil ~= nil then
		if not PurchaseLogic.hasRoom(ctx.boostUntil, now, seconds, PurchaseLogic.BOOST_MAX_SECONDS) then
			return "boost full"
		end
	end
	if offer.useKind == "festival" and ctx.festivalUntil ~= nil then
		local pending = ctx.festivalPending or 0
		local festivalEnd = ctx.festivalUntil
		if pending > 0 then
			festivalEnd = math.max(festivalEnd, now) + pending * seconds
		end
		if not PurchaseLogic.hasRoom(festivalEnd, now, seconds, PurchaseLogic.FESTIVAL_MAX_SECONDS) then
			return "boost full"
		end
	end
	return nil
end

return PurchaseLogic
