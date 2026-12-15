--!strict
-- The developer product receipt router (GAME_SPEC §4 Shop, §10; SHP-01). Systems/Purchases sets
-- MarketplaceService.ProcessReceipt to `process` with the real environment; tests pass fakes. This is
-- the only path from a receipt to goods.
--
-- For one receipt:
--   1. unknown or placeholder product, buyer not on this server, no profile -> NotProcessedYet (a
--      retired product: see below);
--   2. PurchaseId already in the profile ledger -> PurchaseGranted, nothing granted again;
--   3. the ledger holds MAX_RECEIPTS live receipts (PurchaseLogic.ledgerFull) or the handler's `check`
--      refuses (e.g. collection full) -> NotProcessedYet, nothing recorded. A live receipt is never
--      evicted to make room: Roblox may still redeliver it, and an evicted PurchaseId would pay again;
--   4. record PurchaseId + a pending grant in the profile, then save and wait for the save whose
--      stored data holds that PurchaseId;
--   5. save failed or not confirmed in time -> remove both from the profile again, NotProcessedYet;
--   6. saved -> apply the pending grant (profile changes, then runtime effects) -> PurchaseGranted.
-- Goods are applied only after the confirmed save, so a failed save never grants anything. A write
-- that still lands after step 5 gave up (late write, ProfileStore force-load) can leave the receipt
-- and its pending grant in the store; that is safe: the next load applies the pending grant once
-- (`recover`) and the redelivery is then a duplicate. So NotProcessedYet does not mean "not in the
-- store", only "not granted". A crash between the save and the grant also leaves a pending grant.
-- Receipts of one player run one at a time (a redelivery that arrives while the first delivery waits
-- for its save sees the ledger entry once that save finished).
--
-- Retired products (Products.retired, spec rev 128: the Starter Pack and Thaw Charge; "we do not sell
-- pets"): a receipt for one grants nothing. It records its PurchaseId (no pending grant), saves, and
-- returns PurchaseGranted once the save holds it (NotProcessedYet while the ledger is full, step 3, or
-- the save fails); a duplicate is PurchaseGranted at once. Why not
-- NotProcessedYet: Roblox never refunds an unresolved developer product purchase and offers it to
-- ProcessReceipt again at every join and every later purchase (MarketplaceService.ProcessReceipt,
-- "Unresolved Developer Product Purchases", "Retries and Timeouts"), so refusing would loop forever and
-- still not return the Robux. The buyer is told the offer is no longer sold (`onRetired`); the ledger
-- entry is the evidence for a support refund.

local PurchaseLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.PurchaseLogic)
local Products = require(game:GetService("ReplicatedStorage").Shared.Products)

local Receipts = {}

export type Decision = PurchaseLogic.Decision

local GRANTED: Decision = "PurchaseGranted"
local NOT_YET: Decision = "NotProcessedYet"

-- A grant handler per Products `grant` kind (Systems/Purchases builds them).
-- check: before anything is recorded; a refusal keeps the receipt unprocessed (redelivered later).
-- stage: a number fixed at purchase time and stored with the pending grant (coin pack amount).
-- apply: the durable profile change; must not yield; returns false (changing nothing) when it cannot
--   run now, which keeps the grant pending (retried in the session and at the next load). It must be
--   all or nothing: if it raises an error, the profile must be unchanged (the grant stays pending and
--   is applied again later), so a handler that calls a system with side effects checks the profile
--   itself to tell "written" from "not written".
-- after: runtime effects (sync, tool, festival, toasts) once applied; errors are logged only.
export type Handler = {
	check: ((player: any, profile: any, offer: Products.Offer) -> (boolean, string?))?,
	stage: ((player: any, profile: any, offer: Products.Offer) -> number?)?,
	apply: (player: any, profile: any, offer: Products.Offer, entry: PurchaseLogic.Pending) -> boolean,
	after: ((player: any, profile: any, offer: Products.Offer, entry: PurchaseLogic.Pending, purchaseId: string) -> ())?,
}

export type Env = {
	offerForProduct: (productId: number) -> Products.Offer?,
	playerFor: (userId: number) -> any?,
	-- the loaded profile; may yield while it loads; nil when it never does
	profileFor: (player: any) -> any?,
	-- saves now and returns true once a save whose stored data passes `confirm` has finished
	save: (player: any, confirm: (saved: any) -> boolean) -> boolean,
	handlers: { [string]: Handler },
	-- a retired product's id (rev 128), or nil; its receipts grant nothing
	retiredForProduct: ((productId: number) -> Products.Retired?)?,
	-- after PurchaseGranted for a new receipt of a retired product (nothing was granted)
	onRetired: ((player: any, retired: Products.Retired, purchaseId: string, info: any) -> ())?,
	now: () -> number,
	wait: ((seconds: number) -> ())?,
	log: ((message: string) -> ())?,
	-- after PurchaseGranted for a new receipt; `applied` is false when the grant stays pending
	onGranted: ((player: any, offer: Products.Offer, purchaseId: string, info: any, applied: boolean) -> ())?,
}

local busy: { [number]: boolean } = {}

local function log(env: Env, message: string)
	if env.log then
		env.log(message)
	end
end

local function lock(env: Env, userId: number)
	while busy[userId] do
		if env.wait then
			env.wait(0.05)
		else
			task.wait(0.05)
		end
	end
	busy[userId] = true
end

local function unlock(userId: number)
	busy[userId] = nil
end

local function ledgerOf(profile: any): PurchaseLogic.Ledger?
	if type(profile) ~= "table" or type(profile.purchases) ~= "table" or type(profile.pendingGrants) ~= "table" then
		return nil
	end
	return profile :: any
end

-- Applies one pending grant if it can run now. Returns true when it is applied (or was already).
local function applyPending(env: Env, player: any, profile: any, purchaseId: string): (boolean, string?)
	local ledger = ledgerOf(profile)
	if not ledger then
		return false, "profile"
	end
	local entry = ledger.pendingGrants[purchaseId]
	if entry == nil then
		return true
	end
	local offer = Products.byKey[entry.k]
	local handler = offer and offer.grant and env.handlers[offer.grant]
	if not offer or not handler then
		return false, `no handler for {tostring(entry.k)}`
	end
	local ok, applied = pcall(handler.apply, player, profile, offer, entry)
	if not ok then
		return false, `apply error: {applied}`
	end
	if applied ~= true then
		return false, "cannot apply now"
	end
	ledger.pendingGrants[purchaseId] = nil
	local after = handler.after
	if after then
		local afterOk, err = pcall(function(): any
			after(player, profile, offer, entry, purchaseId)
			return nil
		end)
		if not afterOk then
			log(env, `[Receipts] effects of {entry.k} ({purchaseId}) failed: {err}`)
		end
	end
	return true
end

-- A thrown save must unwind the tentative receipt just like a refusal.
-- Otherwise a retry in the same session acknowledges an unconfirmed purchase.
local function persist(env: Env, player: any, ledger: PurchaseLogic.Ledger, purchaseId: string): boolean
	-- Keep the pruning of expired receipts in the same transaction as the new one. The per-player lock
	-- serializes receipt writers. Restore in place so observers retain the same ledger.
	local before = table.clone(ledger.purchases)
	PurchaseLogic.prune(ledger, ledger.purchases[purchaseId], purchaseId)
	local ok, saved = pcall(env.save, player, function(stored: any): boolean
		return type(stored) == "table" and type(stored.purchases) == "table" and stored.purchases[purchaseId] ~= nil
	end)
	if not ok or saved ~= true then
		for id, at in before do
			ledger.purchases[id] = at
		end
		PurchaseLogic.unrecord(ledger, purchaseId)
		return false
	end
	return true
end

local function processLocked(
	info: any,
	env: Env,
	offer: Products.Offer,
	handler: Handler,
	player: any
): (Decision, string)
	local profile = env.profileFor(player)
	local ledger = ledgerOf(profile)
	if not ledger then
		return NOT_YET, "no profile"
	end
	local purchaseId: string = info.PurchaseId
	if PurchaseLogic.hasReceipt(ledger, purchaseId) then
		-- durable already: loaded from the store or confirmed by an earlier delivery's save
		applyPending(env, player, profile, purchaseId)
		return GRANTED, "duplicate"
	end
	local now = env.now()
	if PurchaseLogic.ledgerFull(ledger, now) then
		return NOT_YET, "ledger full"
	end
	if handler.check then
		local ok, reason = handler.check(player, profile, offer)
		if not ok then
			return NOT_YET, reason or "refused"
		end
	end
	local amount = if handler.stage then handler.stage(player, profile, offer) else nil
	PurchaseLogic.record(ledger, purchaseId, offer.key, now, amount)
	if not persist(env, player, ledger, purchaseId) then
		return NOT_YET, "save failed"
	end
	local applied, why = applyPending(env, player, profile, purchaseId)
	if env.onGranted then
		pcall(env.onGranted, player, offer, purchaseId, info, applied)
	end
	if not applied then
		log(env, `[Receipts] {offer.key} ({purchaseId}) saved, grant pending: {why}`)
		return GRANTED, "pending"
	end
	return GRANTED, "granted"
end

-- A receipt of a retired product: recorded and saved like any receipt, nothing granted (rev 128).
local function processRetiredLocked(info: any, env: Env, retired: Products.Retired, player: any): (Decision, string)
	local profile = env.profileFor(player)
	local ledger = ledgerOf(profile)
	if not ledger then
		return NOT_YET, "no profile"
	end
	local purchaseId: string = info.PurchaseId
	if PurchaseLogic.hasReceipt(ledger, purchaseId) then
		-- a grant saved under its key before rev 128 never applies (Data/Migrate drops it at load)
		ledger.pendingGrants[purchaseId] = nil
		return GRANTED, "duplicate"
	end
	local now = env.now()
	if PurchaseLogic.ledgerFull(ledger, now) then
		return NOT_YET, "ledger full"
	end
	PurchaseLogic.recordResolved(ledger, purchaseId, now)
	if not persist(env, player, ledger, purchaseId) then
		return NOT_YET, "save failed"
	end
	if env.onRetired then
		pcall(env.onRetired, player, retired, purchaseId, info)
	end
	log(env, `[Receipts] {retired.key} ({purchaseId}) is retired: resolved, nothing granted`)
	return GRANTED, "retired"
end

local function processRetired(info: any, env: Env, retired: Products.Retired): (Decision, string)
	local player = env.playerFor(info.PlayerId)
	if not player then
		return NOT_YET, "not in server"
	end
	local userId: number = info.PlayerId
	lock(env, userId)
	local decision: Decision, reason = NOT_YET, "error"
	local ok, err = pcall(function()
		decision, reason = processRetiredLocked(info, env, retired, player)
	end)
	unlock(userId)
	if not ok then
		log(env, `[Receipts] {retired.key} ({info.PurchaseId}) error: {err}`)
		return NOT_YET, "error"
	end
	return decision, reason
end

-- Decides one receipt. Returns the decision and a short reason for logs and tests.
function Receipts.process(info: any, env: Env): (Decision, string)
	local valid, why = PurchaseLogic.validReceipt(info)
	if not valid then
		return NOT_YET, `invalid {why}`
	end
	local offer = env.offerForProduct(info.ProductId)
	if not offer then
		local retired = if env.retiredForProduct then env.retiredForProduct(info.ProductId) else nil
		if retired then
			return processRetired(info, env, retired)
		end
		return NOT_YET, "unknown product"
	end
	if offer.kind ~= "product" then
		return NOT_YET, "unknown product"
	end
	local handler = offer.grant and env.handlers[offer.grant]
	if not handler then
		return NOT_YET, "no handler"
	end
	local player = env.playerFor(info.PlayerId)
	if not player then
		return NOT_YET, "not in server"
	end
	local userId: number = info.PlayerId
	lock(env, userId)
	local decision: Decision, reason = NOT_YET, "error"
	local ok, err = pcall(function()
		decision, reason = processLocked(info, env, offer, handler, player)
	end)
	unlock(userId)
	if not ok then
		log(env, `[Receipts] {offer.key} ({info.PurchaseId}) error: {err}`)
		return NOT_YET, "error"
	end
	return decision, reason
end

-- Applies every pending grant of a profile (at load after a crash between save and grant, and during
-- the session for a grant that could not apply yet). Returns how many were applied and their offer
-- keys; the rest stay pending. `quiet` skips the log line per kept grant (periodic retries).
function Receipts.recover(env: Env, player: any, userId: number, profile: any, quiet: boolean?): (number, { string })
	local ledger = ledgerOf(profile)
	if not ledger then
		return 0, {}
	end
	lock(env, userId)
	local keys: { string } = {}
	local ok, err = pcall(function()
		for _, id in PurchaseLogic.pendingIds(ledger) do
			local entry = ledger.pendingGrants[id]
			local done, why = applyPending(env, player, profile, id)
			if done then
				table.insert(keys, entry.k)
			elseif not quiet then
				log(env, `[Receipts] pending grant {id} kept: {why}`)
			end
		end
	end)
	unlock(userId)
	if not ok then
		log(env, `[Receipts] recover error: {err}`)
	end
	return #keys, keys
end

return Receipts
