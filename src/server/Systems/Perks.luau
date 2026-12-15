--!strict
-- What a player currently benefits from: owned passes (checked with MarketplaceService at join and
-- on purchase), timed boosts stored in the profile, the server-wide festival and PolicyService
-- flags. Every multiplier the game applies is read through Perks.get (GAME_SPEC R14, R16).
--
-- Rev 55 pet bonuses (R36 talents, R37 huddles, R38 skills): Systems/Bonuses registers a provider, and
-- Perks.get carries its Modifier entries as `bonus` (Logic/StatLogic applies them), so every stat read
-- through Perks.get (income, walk speed, line width, catch stats) includes them. A bonus change does
-- not fire onChanged: its handlers refill the exhibit, and R40 says nothing moves by itself.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Products = require(ReplicatedStorage.Shared.Products)
local PurchaseLogic = require(ReplicatedStorage.Shared.Logic.PurchaseLogic)
local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)

local Perks = {}

type Policy = { restrictedRandom: boolean, paidTrading: boolean }

local passes: { [Player]: { [string]: boolean } } = {}
local policies: { [Player]: Policy } = {}
local qaPasses: { [Player]: { [string]: boolean } } = {}
local festivalUntil = 0
local festivalBy = ""
local changed: { (Player?) -> () } = {}
local bonusProvider: ((Player) -> { any }?)? = nil
-- COR-02 (R12 rev 147 (f)): Core Warmth's end (os.time) per player, session only (never saved), set
-- only by Systems/CoreIce for a rewarded contributor (and its Studio-only QA command)
local warmthUntil: { [Player]: number } = {}
-- Spec rev 150 (R8): active play's end (os.time) per player, session only (never saved, never sold), set only
-- by Systems/Activity after the player's own catch (and its Studio-only QA command). Not a Perks.get flag: it
-- raises the exhibit accrual alone (Systems/Exhibit, Logic/ActivityLogic), never the steady income that
-- milestones and Core Ice shares read through EconomyLogic.incomeMult.
local activeUntil: { [Player]: number } = {}

-- Systems/Bonuses: the player's current pet bonus entries (Logic/BonusLogic.modifiers), or nil.
function Perks.setBonusProvider(fn: (Player) -> { any }?)
	bonusProvider = fn
end

-- Spec rev 164 (OPS-02): Systems/LiveOps provides the server-wide live boosts (modifier entries, the same
-- for every player on the server) and calls `liveChanged` when they start or end.
local liveProvider: (() -> { any }?)? = nil
function Perks.setLiveProvider(fn: () -> { any }?)
	liveProvider = fn
end

function Perks.onChanged(callback: (Player?) -> ())
	table.insert(changed, callback)
end

local function fire(player: Player?)
	for _, cb in changed do
		task.spawn(cb, player)
	end
end

function Perks.ownsPass(player: Player, key: string): boolean
	local q = qaPasses[player]
	if q and q[key] ~= nil then
		return q[key]
	end
	local p = passes[player]
	return p ~= nil and p[key] == true
end

function Perks.owns(player: Player, key: string): boolean
	local profile = PlayerData.get(player)
	return (profile ~= nil and profile.unlocks[key] ~= nil) or Perks.ownsPass(player, key)
end

function Perks.itemChanged(player: Player)
	fire(player)
end

function Perks.hasAbility(player: Player, abilityId: string): boolean
	local ability = Abilities.byId[abilityId]
	if not ability then
		return false
	end
	local key = ability.grantedBy.key
	if ability.grantedBy.kind == "unlock" and key then
		return Perks.owns(player, key)
	end
	return false
end

function Perks.festivalActive(): boolean
	return os.time() < festivalUntil
end

function Perks.festivalInfo(): (number, string)
	return festivalUntil, festivalBy
end

-- Systems/Vouchers reserves the full duration against the cap before saving the debit.
function Perks.extendFestival(seconds: number, byName: string)
	local now = os.time()
	festivalUntil = PurchaseLogic.extendPaid(festivalUntil, now, seconds)
	festivalBy = byName
	fire(nil)
	-- SHP-03: everyone re-syncs when it ends (the perk flag and the banner drop); a later extension
	-- moves the end, so only the wake-up at or after the current end fires
	local endsAt = festivalUntil
	task.delay(endsAt - now + 1, function()
		if festivalUntil == endsAt and os.time() >= festivalUntil then
			fire(nil)
		end
	end)
end

function Perks.get(player: Player): EconomyLogic.Perks
	local profile = PlayerData.get(player)
	local now = os.time()
	return {
		wideBeam = Perks.owns(player, "wideBeam"),
		doubleCoins = Perks.owns(player, "doubleCoins"),
		exhibitPlus = Perks.owns(player, "exhibitPlus"),
		doubleHeat = Perks.owns(player, "doubleHeat"),
		twinBeam = Perks.owns(player, "twinBeam"),
		vip = Perks.owns(player, "vip"),
		heatRush = profile ~= nil and profile.boosts.heatUntil > now,
		incomeRush = profile ~= nil and profile.boosts.incomeUntil > now,
		festival = now < festivalUntil,
		bonus = if bonusProvider then bonusProvider(player) else nil,
		coreWarmth = now < (warmthUntil[player] or 0),
		live = if liveProvider then liveProvider() else nil,
	}
end

-- Spec rev 164 (OPS-02): a live boost started or ended; every listener re-reads (sync, exhibit income).
function Perks.liveChanged()
	fire(nil)
end

-- COR-02 (R12 rev 147 (f)): Core Warmth runs for `player` until `untilAt` (os.time; refreshed, never
-- stacked: the caller passes the new end, CoreIceLogic.warmthUntil). Everyone listening to onChanged
-- (the state sync's speed and the boost chip) hears it now and again when it ends.
function Perks.setCoreWarmth(player: Player, untilAt: number)
	if player.Parent ~= Players or not (untilAt == untilAt and untilAt < math.huge) then
		return
	end
	warmthUntil[player] = untilAt
	fire(player)
	task.delay(math.max(0, untilAt - os.time()) + 1, function()
		if warmthUntil[player] == untilAt and os.time() >= untilAt then
			warmthUntil[player] = nil
			if player.Parent == Players then
				fire(player)
			end
		end
	end)
end

-- Spec rev 150 (R8): active play runs for `player` until `untilAt` (os.time; the caller passes the new end,
-- refreshed by every catch, never stacked). No onChanged: the exhibit's 1 Hz accrual reads it.
function Perks.setActiveUntil(player: Player, untilAt: number)
	if player.Parent ~= Players or not (untilAt == untilAt and untilAt < math.huge) then
		return
	end
	activeUntil[player] = untilAt
end

-- Active play's end for `player` (os.time), or 0 when none runs.
function Perks.activeUntil(player: Player): number
	local untilAt = activeUntil[player]
	return if untilAt and os.time() < untilAt then untilAt else 0
end

-- Core Warmth's end for `player` (os.time), or 0 when none runs.
function Perks.coreWarmthUntil(player: Player): number
	local untilAt = warmthUntil[player]
	return if untilAt and os.time() < untilAt then untilAt else 0
end

function Perks.policy(player: Player): Policy
	return policies[player] or { restrictedRandom = true, paidTrading = false }
end

function Perks.markPassOwned(player: Player, key: string)
	local p = passes[player]
	if p then
		p[key] = true
		fire(player)
	end
end

-- Studio QA: force a pass on or off without a purchase.
function Perks.setPassForQA(player: Player, key: string, owned: boolean?)
	assert(RunService:IsStudio(), "QA only")
	local q = qaPasses[player]
	if not q then
		q = {}
		qaPasses[player] = q
	end
	if owned == nil then
		q[key] = nil
	else
		q[key] = owned
	end
	fire(player)
end

-- Studio QA: end the festival now (engine tests leave no festival running).
function Perks.resetFestivalForQA()
	assert(RunService:IsStudio(), "QA only")
	festivalUntil = 0
	festivalBy = ""
	fire(nil)
end

-- The Studio QA override of a pass (true / false), or nil when none is set (VipDaily: a QA pass stands
-- in for the platform's ownership answer).
function Perks.passOverrideForQA(player: Player, key: string): boolean?
	local q = qaPasses[player]
	return if q then q[key] else nil
end

function Perks.setPolicyForQA(player: Player, restrictedRandom: boolean, paidTrading: boolean)
	assert(RunService:IsStudio(), "QA only")
	policies[player] = { restrictedRandom = restrictedRandom, paidTrading = paidTrading }
	fire(player)
end

-- SHP-01: platform lookups are retried (1 s, 2 s, 4 s); a lookup that still fails denies the pass
-- (Roblox passes guide: "If a call fails, deny access") or keeps the restrictive policy default.
Perks.RETRY_DELAYS = { 1, 2, 4 }
-- A join-time pass check that still failed is asked again later in the session (denied meanwhile).
Perks.RECHECK_DELAYS = { 30, 60, 120 }

-- Whether the player owns the pass, asked of the platform (pcall + retry), and whether the platform
-- answered (false: the lookup failed and the pass is denied for now). Placeholder ids are never asked
-- about.
function Perks.checkPassAsync(player: Player, offer: Products.Offer): (boolean, boolean)
	if offer.kind ~= "pass" or Products.isPlaceholder(offer) then
		return false, true
	end
	local ok, owns = PurchaseLogic.retry(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, offer.id)
	end, Perks.RETRY_DELAYS)
	if not ok then
		warn(`[Perks] pass check {offer.key} failed for {player.Name}: {owns}`)
		return false, false
	end
	return owns == true, true
end

local function loadPlayer(player: Player)
	local owned: { [string]: boolean } = {}
	passes[player] = owned
	policies[player] = nil
	for _, offer in Products.legacyPasses do
		if offer.kind == "pass" and not Products.isPlaceholder(offer) then
			task.spawn(function()
				local owns, known = Perks.checkPassAsync(player, offer)
				local attempt = 0
				while not known and attempt < #Perks.RECHECK_DELAYS do
					attempt += 1
					task.wait(Perks.RECHECK_DELAYS[attempt])
					if passes[player] ~= owned then
						return -- left (or reloaded) meanwhile
					end
					owns, known = Perks.checkPassAsync(player, offer)
				end
				if owns and passes[player] == owned then
					owned[offer.key] = true
					fire(player)
				end
			end)
		end
	end
	task.spawn(function()
		local ok, info = PurchaseLogic.retry(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end, Perks.RETRY_DELAYS)
		if passes[player] ~= owned then
			return -- left or reloaded during the lookup
		end
		if ok and type(info) == "table" then
			policies[player] = {
				-- R16. A missing or malformed flag still means unknown.
				restrictedRandom = info.ArePaidRandomItemsRestricted ~= false,
				paidTrading = info.IsPaidItemTradingAllowed == true,
			}
		else
			-- Unknown policy: the safe default blocks restricted offers until the next check.
			policies[player] = { restrictedRandom = true, paidTrading = false }
			warn(`[Perks] policy lookup failed for {player.Name}: {info}`)
		end
		fire(player)
	end)
end

function Perks.start()
	for _, player in Players:GetPlayers() do
		loadPlayer(player)
	end
	Players.PlayerAdded:Connect(loadPlayer)
	Players.PlayerRemoving:Connect(function(player)
		passes[player] = nil
		policies[player] = nil
		qaPasses[player] = nil
		warmthUntil[player] = nil
		activeUntil[player] = nil
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			if not purchased then
				return
			end
			local offer = Products.offerForPass(passId)
			if offer then
				-- Re-check with the platform instead of trusting the signal alone (the event updates the
				-- UserOwnsGamePassAsync cache, so the check sees the purchase at once). Pass benefits are
				-- runtime only and never saved, so a free trial (also reported as purchased) gives them
				-- for that session only.
				if Perks.checkPassAsync(player, offer) then
					Perks.markPassOwned(player, offer.key)
				end
			end
		end
	)
end

return Perks
