--!strict
-- VIP daily reward (GAME_SPEC §10 VIP, §11; SHP-03): once per UTC day a VIP owner claims a fixed reward
-- of 20 minutes of their steady income, at least 500 Coins, shown exactly (Logic/ShopLogic.vipAmount).
--
-- * Server-computed: the amount comes from Systems/SteadyIncome (the HUD income without timed boosts,
--   §2 rev 55) and the profile; the claim takes no argument from the client (ShopAction "vipDaily").
-- * Shown exactly: the Sync provider sends the amount and remembers it; a claim within PROMISE_SECONDS
--   pays at least what was sent.
-- * Real ownership: Coins are a saved benefit, so a free trial must not earn them (passes guide,
--   2026-12-04). The claim asks MarketplaceService:GetPassOwnershipAsync(player, id).Owned; that
--   method is in the passes guide but not in the engine API reference yet (UNVERIFIED). When the
--   engine does not have it (checked once), or a call errors or answers without a boolean `Owned`,
--   the claim asks UserOwnsGamePassAsync instead, which is right while the VIP pass has free trials
--   off (owner setting, docs/notes/SHP-01.md). If that lookup fails too, the claim is refused (try
--   again later); nothing is written before the check.
-- * One claim at a time per player (the check yields), one per UTC day (`profile.vip.lastDaily`).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Net = require(ReplicatedStorage.Shared.Net)
local Products = require(ReplicatedStorage.Shared.Products)
local DailyLogic = require(ReplicatedStorage.Shared.Logic.DailyLogic)
local PurchaseLogic = require(ReplicatedStorage.Shared.Logic.PurchaseLogic)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Perks = require(script.Parent.Perks)
local SteadyIncome = require(script.Parent.SteadyIncome)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local QA = require(script.Parent.QA)
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): the `vipDaily` switch

local VipDaily = {}

VipDaily.PROMISE_SECONDS = 600 -- a claim pays at least the amount synced this recently
VipDaily.RETRY_DELAYS = { 1, 2 }

local IS_STUDIO = RunService:IsStudio()

local sent: { [Player]: { n: number, at: number } } = {}
local claiming: { [Player]: boolean } = {}

-- Ownership lookup (swapped by the engine tests).
export type Lookup = (player: Player, passId: number) -> (boolean, boolean) -- (answered, owned)

local passOwnership: boolean? = nil -- whether the engine has GetPassOwnershipAsync (checked once)

local function hasPassOwnership(): boolean
	if passOwnership == nil then
		-- indexing a member the engine does not have errors ("is not a valid member")
		local ok, fn = pcall(function()
			return (MarketplaceService :: any).GetPassOwnershipAsync
		end)
		passOwnership = ok and type(fn) == "function"
		if not passOwnership then
			warn("[VipDaily] GetPassOwnershipAsync is not available: VIP ownership uses UserOwnsGamePassAsync")
		end
	end
	return passOwnership == true
end

local function platformLookup(player: Player, passId: number): (boolean, boolean)
	if hasPassOwnership() then
		local ok, result = pcall(function()
			return (MarketplaceService :: any):GetPassOwnershipAsync(player, passId)
		end)
		if ok and type(result) == "table" and type(result.Owned) == "boolean" then
			return true, result.Owned
		end
		warn(
			`[VipDaily] GetPassOwnershipAsync gave no usable answer for {player.Name} ({result}): asking UserOwnsGamePassAsync`
		)
	end
	-- the pass check (right while VIP has free trials off)
	local ok2, owns = PurchaseLogic.retry(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end, VipDaily.RETRY_DELAYS)
	if not ok2 then
		warn(`[VipDaily] ownership lookup failed for {player.Name}: {owns}`)
	end
	return ok2, ok2 and owns == true
end

local lookup: Lookup = platformLookup

-- Whether the player really owns VIP (bought, not a trial). Placeholder id: only a Studio QA pass.
function VipDaily.confirmOwned(player: Player): (boolean, string?)
	local profile = PlayerData.get(player)
	if profile and profile.unlocks.vip then
		return true, nil
	end
	if not Perks.ownsPass(player, "vip") then
		return false, "not vip"
	end
	local offer = Products.legacyByKey.vip
	local qa = if IS_STUDIO then Perks.passOverrideForQA(player, "vip") else nil
	if qa ~= nil then
		return qa, if qa then nil else "not vip"
	end
	if not offer or Products.isPlaceholder(offer) then
		return false, "not vip" -- never owned before the owner registers the pass
	end
	local answered, owned = lookup(player, offer.id)
	if not answered then
		return false, "error"
	end
	return owned, if owned then nil else "not vip"
end

-- The reward now (the steady income, Systems/SteadyIncome).
function VipDaily.amount(player: Player): number
	return ShopLogic.vipAmount(SteadyIncome.get(player))
end

-- The amount the last sync promised this player and when (a copy; nil: none). A claim pays at least it, so
-- tests/SecurityFuzz.spec counts it as authoritative state: only an answered GetProfile (or a sync) of a VIP
-- owner writes it, and a refused call never does.
function VipDaily.promiseOf(player: Player): { n: number, at: number }?
	local s = sent[player]
	return if s then table.clone(s) else nil
end

function VipDaily.claimable(player: Player, now: number?): boolean
	local profile = PlayerData.get(player)
	return profile ~= nil and DailyLogic.canClaim(profile.vip.lastDaily, now or os.time())
end

-- (ok, reason?, amount?). Reasons are UiText.reason keys.
function VipDaily.claim(player: Player, now: number?): (boolean, string?, number?)
	do
		local paused = KillSwitch.refusal("vipDaily")
		if paused then
			return false, paused, nil -- the claim stays open for later
		end
	end
	if claiming[player] then
		return false, "in progress", nil
	end
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale", nil
	end
	if not DailyLogic.canClaim(profile.vip.lastDaily, now or os.time()) then
		return false, "vip claimed", nil
	end
	claiming[player] = true
	local ok, owned, why = pcall(VipDaily.confirmOwned, player)
	claiming[player] = nil
	if not ok then
		warn(`[VipDaily] ownership check error for {player.Name}: {owned}`)
		return false, "error", nil
	end
	if not owned then
		return false, why or "not vip", nil
	end
	-- re-read after the yield: the session may have ended or another path claimed meanwhile
	profile = PlayerData.get(player)
	local t = now or os.time()
	if not profile or player.Parent ~= Players then
		return false, "stale", nil
	end
	if not DailyLogic.canClaim(profile.vip.lastDaily, t) then
		return false, "vip claimed", nil
	end
	local amount = VipDaily.amount(player)
	local promise = sent[player]
	if promise and t - promise.at >= 0 and t - promise.at <= VipDaily.PROMISE_SECONDS then
		amount = math.max(amount, promise.n)
	end
	-- Ownership can yield. Recheck both switches and wallet room before spending the claim.
	local paused = KillSwitch.refusal("vipDaily")
	if paused then
		return false, paused, nil
	end
	if profile.coins > Economy.MAX_COINS - amount then
		return false, "Coins full", nil
	end
	local expected = profile.coins + amount
	if Wallet.add(player, amount, "VipDaily", "vip") ~= expected then
		return false, "error", nil
	end
	profile.vip.lastDaily = t
	sent[player] = nil
	Sync.markDirty(player)
	Net.event("Notify"):FireClient(player, "vipDaily", { amount = amount })
	return true, nil, amount
end

-- Sync provider: the next reward's amount for a VIP (remembered as the promise), nil otherwise.
local function provide(player: Player, state: { [string]: any })
	if player.Parent ~= Players or not Perks.owns(player, "vip") then
		state.vipDaily = nil
		return
	end
	local n = VipDaily.amount(player)
	sent[player] = { n = n, at = os.time() }
	state.vipDaily = n
end

-- Engine tests: replace the platform lookup (nil restores it).
function VipDaily.setLookupForQA(fn: Lookup?)
	assert(IS_STUDIO, "QA only")
	lookup = fn or platformLookup
end

local function registerQA()
	local function target(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register("vipClaim", "vipClaim(userId) claim the VIP daily reward as the player (SHP-03)", function(userId)
		local p = target(userId)
		if not p then
			return nil
		end
		local ok, reason, amount = VipDaily.claim(p)
		return { ok = ok, reason = reason, amount = amount }
	end)
	QA.register("vipReset", "vipReset(userId) make today's VIP reward claimable again (SHP-03)", function(userId)
		local p = target(userId)
		local profile = p and PlayerData.get(p)
		if not p or not profile then
			return false
		end
		PlayerData.markQA(p)
		profile.vip.lastDaily = 0
		Sync.markDirty(p)
		return true
	end)
end

function VipDaily.start()
	Sync.addProvider(provide)
	Players.PlayerRemoving:Connect(function(player)
		sent[player] = nil
		claiming[player] = nil
	end)
	registerQA()
end

return VipDaily
