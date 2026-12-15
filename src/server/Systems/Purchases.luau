--!strict
-- Product prompts, durable receipts and current coin pack previews. Use is handled in Vouchers.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local Products = require(ReplicatedStorage.Shared.Products)
local PurchaseLogic = require(ReplicatedStorage.Shared.Logic.PurchaseLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local JournalLogic = require(script.Parent.Parent.Data.JournalLogic)
local Analytics = require(script.Parent.Parent.Analytics)
local Journal = require(script.Parent.Journal) -- spec rev 164: receipts in the player journal
local Guard = require(script.Parent.Parent.Net.Guard)
local Receipts = require(script.Parent.Receipts)
local Perks = require(script.Parent.Perks)
local VoucherLogic = require(ReplicatedStorage.Shared.Logic.VoucherLogic)
local Sync = require(script.Parent.Sync)
local SteadyIncome = require(script.Parent.SteadyIncome)
local VipDaily = require(script.Parent.VipDaily)
local QA = require(script.Parent.QA)
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): `shop` stops prompts, never receipts

local Purchases = {}

Purchases.SAVE_TIMEOUT = 45 -- seconds a receipt waits for the save that holds its PurchaseId (per-key write limits can queue it)
Purchases.PROFILE_WAIT = 110 -- a receipt delivered during the join waits for the profile (load deadline 100 s)
Purchases.MAX_KEY = 48 -- bytes of a ShopAction Products key (the longest key is 11; Net/Contracts ShopAction)
-- One purchase of a product at a time per player (PurchaseLogic `inProgress`): an open prompt holds
-- the offer for up to PROMPT_HOLD seconds, a prompt closed as bought until its receipt is granted or
-- RECEIPT_HOLD seconds pass. Prompt gating only; PromptProductPurchaseFinished never grants anything.
Purchases.PROMPT_HOLD = 300
Purchases.RECEIPT_HOLD = 90
Purchases.PENDING_RETRY = 15 -- seconds between in-session retries of grants that could not apply yet

local IS_STUDIO = RunService:IsStudio()

-- Studio QA: test ProductIds that stand in for an offer (or a retired product, rev 128) whose real id
-- is still a placeholder.
local qaProductIds: { [number]: string } = {}
local qaIdByKey: { [string]: number } = {}
local nextQaId = 9000000001

-- Products with an open prompt or an unresolved receipt, per player: offer key -> os.clock() expiry.
local inFlight: { [Player]: { [string]: number } } = {}

local function hold(player: Player, key: string, seconds: number?)
	local mine = inFlight[player]
	if seconds == nil then
		if mine then
			mine[key] = nil
		end
		return
	end
	if not mine then
		mine = {}
		inFlight[player] = mine
	end
	mine[key] = os.clock() + seconds
end

local function held(player: Player, key: string): boolean
	local mine = inFlight[player]
	local expiry = mine and mine[key]
	return expiry ~= nil and os.clock() < expiry
end

type PromptBackend = { product: (Player, number) -> (), pass: (Player, number) -> () }
local defaultPrompt: PromptBackend = {
	product = function(player: Player, id: number)
		MarketplaceService:PromptProductPurchase(player, id)
	end,
	pass = function(player: Player, id: number)
		MarketplaceService:PromptGamePassPurchase(player, id)
	end,
}
local promptBackend: PromptBackend = defaultPrompt

local function notify(player: Player, reason: string)
	if player.Parent == Players then
		Net.event("Notify"):FireClient(player, "reject", { remote = "Purchase", reason = reason })
	end
end

local function offerForProduct(productId: number): Products.Offer?
	local offer = Products.offerForProduct(productId)
	if offer then
		return offer
	end
	if IS_STUDIO then
		local key = qaProductIds[productId]
		return if key then Products.byKey[key] else nil
	end
	return nil
end

-- A retired product (rev 128) by its id, or nil (Studio: also its QA test id).
local function retiredForProduct(productId: number): Products.Retired?
	local retired = Products.retiredForProduct(productId)
	if retired then
		return retired
	end
	if IS_STUDIO then
		local key = qaProductIds[productId]
		return if key then Products.retiredByKey[key] else nil
	end
	return nil
end

-- Coin packs -------------------------------------------------------------------------------------

-- The Coins a pack gives this player right now (§10), or nil. The income is the steady one (no
-- Income Rush or festival: §2 rev 55, "income-based Coin Packs" read it like the VIP daily reward,
-- Systems/SteadyIncome), so buying a boost first never makes a pack bigger.
function Purchases.coinAmount(player: Player, offer: Products.Offer, income: number?): number?
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	local perSecond = income or SteadyIncome.get(player, true)
	return PurchaseLogic.coinPackAmount(offer, perSecond, PurchaseLogic.bestZoneBase(profile.zones))
end

-- A provisional festival debit may still be rolled back. Reserve that space until it resolves.
local savingItem: (Player) -> boolean = function(_player: Player)
	return false
end

function Purchases.setItemSaveProbe(probe: (Player) -> boolean)
	savingItem = probe
end

Purchases.handlers = {
	voucher = {
		check = function(player: Player, profile: any, _offer: Products.Offer): (boolean, string?)
			if savingItem(player) then
				return false, "busy"
			end
			if profile.pendingTrade and profile.pendingTrade ~= "" then
				return false, "trade closing"
			end
			return true, nil
		end,
		apply = function(player: Player, profile: any, offer: Products.Offer, entry: any): boolean
			if savingItem(player) then
				return false
			end
			if profile.pendingTrade and profile.pendingTrade ~= "" then
				return false
			end
			return VoucherLogic.purchase(profile, offer.key, entry.at)
		end,
		after = function(player: Player, profile: any, offer: Products.Offer, _entry: any, purchaseId: string)
			Journal.log(player, "itemIn", JournalLogic.purchaseItem(offer.key, purchaseId))
			Sync.markDirty(player)
			Analytics.voucher(player, "source", VoucherLogic.totalPaid(profile), offer.key)
		end,
	},
} :: { [string]: Receipts.Handler }

-- Receipts ---------------------------------------------------------------------------------------

local function waitProfile(player: Player): any?
	local deadline = os.clock() + Purchases.PROFILE_WAIT
	while player.Parent == Players and os.clock() < deadline do
		local profile = PlayerData.get(player)
		if profile then
			return profile
		end
		task.wait(0.1)
	end
	return PlayerData.get(player)
end

Purchases.env = {
	offerForProduct = offerForProduct,
	playerFor = function(userId: number): any?
		return Players:GetPlayerByUserId(userId)
	end,
	profileFor = waitProfile,
	save = function(player: any, confirm: (saved: any) -> boolean): boolean
		return PlayerData.saveConfirmed(player, Purchases.SAVE_TIMEOUT, confirm)
	end,
	handlers = Purchases.handlers,
	retiredForProduct = retiredForProduct,
	-- rev 128: a retired product's receipt was resolved with nothing granted; the buyer is told
	onRetired = function(player: any, retired: Products.Retired, purchaseId: string, info: any)
		local spent = if type(info.CurrencySpent) == "number" then info.CurrencySpent else 0
		Analytics.custom(player, "PurchaseRetired", spent, { retired.key })
		warn(`[Purchases] {player.Name}: receipt {purchaseId} of the retired {retired.key}; nothing granted`)
		notify(player, "retired")
	end,
	now = os.time,
	log = function(message: string)
		warn(message)
	end,
	onGranted = function(player: any, offer: Products.Offer, purchaseId: string, info: any, applied: boolean)
		local prompt = held(player, offer.key)
		hold(player, offer.key, nil)
		local spent = if type(info.CurrencySpent) == "number" then info.CurrencySpent else offer.price
		Analytics.custom(player, "PurchaseConfirmed", spent, { offer.key })
		if spent < offer.price then
			Analytics.custom(player, "VoucherDiscount", spent, { offer.key, tostring(offer.price) })
			warn("Voucher price below catalogue for " .. offer.key)
		end
		-- spec rev 164 (ANL-01): every granted receipt in the player's journal
		Journal.log(player, "buy", {
			r = tostring(purchaseId),
			p = offer.key,
			pid = info.ProductId,
			price = spent,
			ok = applied,
		})
		if not applied then
			notify(player, "grant waiting")
		elseif player.Parent == Players then
			Net.event("Notify"):FireClient(player, "purchase", { key = offer.key, prompt = prompt })
		end
	end,
} :: Receipts.Env

-- The ProcessReceipt callback.
function Purchases.processReceipt(info: any): Enum.ProductPurchaseDecision
	local decision, reason = Receipts.process(info, Purchases.env)
	local id = if type(info) == "table" then `{tostring(info.PurchaseId)} product {tostring(info.ProductId)}` else "?"
	if decision == "PurchaseGranted" then
		print(`[Purchases] receipt {id}: granted ({reason})`)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if reason ~= "not in server" then
		warn(`[Purchases] receipt {id}: not processed ({reason})`)
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Prompts ----------------------------------------------------------------------------------------

-- Why this player may not be prompted for the offer now (UiText.reason key), or nil.
function Purchases.refusal(player: Player, offer: Products.Offer?): string?
	local profile = PlayerData.get(player)
	if not profile then
		return "stale"
	end
	return PurchaseLogic.promptRefusal(offer, {
		restricted = Perks.policy(player).restrictedRandom,
		ownsPass = offer ~= nil and offer.kind == "pass" and Perks.ownsPass(player, offer.key),
		-- a saved purchase still waiting for its grant counts as bought
		oneTimeDone = offer ~= nil
			and (profile.oneTime[offer.key] == true or PurchaseLogic.hasPendingKey(profile :: any, offer.key)),
		inProgress = offer ~= nil and offer.kind == "product" and held(player, offer.key),
		-- a receipt bought now could not settle until older ones pass the 90-day retention
		receiptsFull = PurchaseLogic.ledgerFull(profile :: any, os.time()),
		now = os.time(),
		voucherCount = if offer then profile.vouchers[offer.key] else nil,
	})
end

-- Opens the Roblox purchase prompt for an offer key after the server checks. (ok) or (false, reason).
function Purchases.prompt(player: Player, key: any): (boolean, string?)
	if type(key) ~= "string" then
		return false, "args"
	end
	local paused = KillSwitch.refusal("shop")
	if paused then
		return false, paused
	end
	local offer = Products.byKey[key]
	local reason = Purchases.refusal(player, offer)
	if reason or not offer then
		return false, reason or "option"
	end
	local ok, err = pcall(function()
		promptBackend.product(player, offer.id)
	end)
	if not ok then
		warn(`[Purchases] prompt {key} failed for {player.Name}: {err}`)
		return false, "error"
	end
	if offer.kind == "product" then
		hold(player, offer.key, Purchases.PROMPT_HOLD)
	end
	return true
end

-- A product prompt closed (gating only: a purchase is never granted from this signal).
function Purchases.promptFinished(player: Player, productId: number, isPurchased: boolean)
	local offer = offerForProduct(productId)
	if not offer then
		return
	end
	hold(player, offer.key, if isPurchased then Purchases.RECEIPT_HOLD else nil)
end

-- Retries grants that were saved but could not apply yet (a grant whose apply could not run then).
function Purchases.retryPending(player: Player): number
	local profile = PlayerData.get(player)
	if not profile or next(profile.pendingGrants) == nil then
		return 0
	end
	local applied, keys = Receipts.recover(Purchases.env, player, player.UserId, profile, true)
	for _, key in keys do
		if player.Parent == Players then
			Net.event("Notify"):FireClient(player, "purchase", { key = key })
		end
	end
	return applied
end

-- Studio QA ----------------------------------------------------------------------------------------

-- Replaces the prompt calls (engine tests count prompts without opening Roblox dialogs).
function Purchases.setPromptBackendForQA(backend: PromptBackend?)
	assert(IS_STUDIO, "QA only")
	promptBackend = backend or defaultPrompt
end

-- Clears the one-at-a-time prompt holds of a player (engine tests open prompts on a fake backend).
function Purchases.releaseHoldsForQA(player: Player)
	assert(IS_STUDIO, "QA only")
	inFlight[player] = nil
end

-- A Studio-only ProductId that resolves to the offer, so receipts can be simulated before the real
-- id exists. Never resolves outside Studio.
function Purchases.testProductIdForQA(key: string): number?
	assert(IS_STUDIO, "QA only")
	local offer = Products.byKey[key]
	if (not offer or offer.kind ~= "product") and Products.retiredByKey[key] == nil then
		return nil
	end
	local existing = qaIdByKey[key]
	if existing then
		return existing
	end
	local id: number = nextQaId
	nextQaId += 1
	qaIdByKey[key] = id
	qaProductIds[id] = key
	return id
end

-- Runs a receipt for the offer through the real router as if Roblox delivered it (Studio only).
function Purchases.simulateReceiptForQA(player: Player, key: string, purchaseId: string?): (string, string, string)
	assert(IS_STUDIO, "QA only")
	local productId = Purchases.testProductIdForQA(key)
	if not productId then
		return "NotProcessedYet", "unknown product", ""
	end
	local offer = Products.byKey[key]
	local id = purchaseId or `qa-{player.UserId}-{key}-{os.clock()}`
	PlayerData.markQA(player) -- QA purchases are rolled back with the rest of the QA session
	local decision, reason = Receipts.process({
		PurchaseId = id,
		PlayerId = player.UserId,
		ProductId = productId,
		PlaceIdWherePurchased = game.PlaceId,
		CurrencySpent = if offer then offer.price else 0,
		CurrencyType = Enum.CurrencyType.Robux,
	}, Purchases.env)
	return decision, reason, id
end

-- Start ------------------------------------------------------------------------------------------

local function registerQA()
	local function target(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"receipt",
		"receipt(userId, key, purchaseId?) simulate a developer product receipt through the router (SHP-01)",
		function(userId, key, purchaseId)
			local p = target(userId)
			if not p or type(key) ~= "string" then
				return nil
			end
			local decision, reason, id =
				Purchases.simulateReceiptForQA(p, key, if type(purchaseId) == "string" then purchaseId else nil)
			return { decision = decision, reason = reason, purchaseId = id }
		end
	)
	QA.register("failNextSave", "failNextSave(userId) the next receipt save fails (SHP-01)", function(userId)
		local p = target(userId)
		if not p then
			return false
		end
		PlayerData.failNextSaveForQA(p.UserId)
		return true
	end)
	QA.register("promptOffer", "promptOffer(userId, key) the ShopAction buy path as the player", function(userId, key)
		local p = target(userId)
		if not p then
			return nil
		end
		local ok, reason = Purchases.prompt(p, key)
		return { ok = ok, reason = reason }
	end)
	QA.register("festivalEnd", "festivalEnd() end the server festival now (SHP-03)", function()
		Perks.resetFestivalForQA()
		return true
	end)
	QA.register("purchases", "purchases(userId) receipt ledger, pending grants, boosts", function(userId)
		local p = target(userId)
		local profile = p and PlayerData.get(p)
		if not p or not profile then
			return nil
		end
		local count = 0
		for _ in profile.purchases do
			count += 1
		end
		return {
			receipts = count,
			pending = PurchaseLogic.pendingIds(profile :: any),
			boosts = table.clone(profile.boosts),
			oneTime = table.clone(profile.oneTime),
			restricted = Perks.policy(p).restrictedRandom,
		}
	end)
end

function Purchases.start()
	MarketplaceService.ProcessReceipt = Purchases.processReceipt
	-- ShopAction("buy", key): open a purchase prompt; ShopAction("vipDaily"): claim the VIP daily reward
	-- (SHP-03, Systems/VipDaily). One rate limit for all. The second argument is a Products key (buy),
	-- checked below (rev 128: the Thaw Charge actions "chargeLook" and "charge" are gone). Net/Contracts:
	-- 1 a second, burst 3; ("buy" | "vipDaily", a key of at most MAX_KEY bytes or nothing).
	Guard.on("ShopAction", function(player: Player, action: any, key: any)
		if action == "buy" then
			if Products.byKey[key] == nil then
				return false, "args"
			end
			return Purchases.prompt(player, key)
		elseif action == "vipDaily" then
			if key ~= nil then
				return false, "args"
			end
			local ok, reason = VipDaily.claim(player)
			return ok, reason
		end
		return false, "option"
	end)
	-- pending grants left by a crash between a receipt's save and its grant
	PlayerData.onLoaded(function(player: Player, profile: any)
		-- Migration settles durable receipts before any system sees the save. Report only
		-- the new inventory sources here. The original sale was already recorded.
		local recovered = PlayerData.recoveredVouchers(player)
		if recovered then
			local ids = assert(PlayerData.recoveredPurchaseIds(player))
			local before = VoucherLogic.totalPaid(profile) - #recovered
			for i, key in recovered do
				Journal.log(player, "itemIn", JournalLogic.purchaseItem(key, ids[i], true))
				Analytics.voucher(player, "source", before + i, key)
			end
		end
		local applied = Receipts.recover(Purchases.env, player, player.UserId, profile)
		if applied > 0 then
			print(`[Purchases] {player.Name}: {applied} pending grant(s) applied at load`)
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, isPurchased: boolean)
			local player = Players:GetPlayerByUserId(userId)
			if player then
				Purchases.promptFinished(player, productId, isPurchased)
			end
		end
	)
	task.spawn(function()
		while true do
			task.wait(Purchases.PENDING_RETRY)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(Purchases.retryPending, player)
				if not ok then
					warn(`[Purchases] pending retry failed for {player.Name}: {err}`)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		inFlight[player] = nil
	end)
	-- read-only shop numbers for the UI (SHP-02): the coin pack amounts now
	Sync.addProvider(function(player: Player, state: { [string]: any })
		local profile = PlayerData.get(player)
		local packs = {}
		local income = if profile then SteadyIncome.get(player, true) else 0 -- once per snapshot
		for _, offer in Products.list do
			if offer.useKind == "coins" then
				packs[offer.key] = Purchases.coinAmount(player, offer, income)
			end
		end
		state.coinPacks = packs
	end)
	VipDaily.start() -- SHP-03: the VIP daily reward (Sync provider, QA vipClaim / vipReset)
	registerQA()
end

return Purchases
