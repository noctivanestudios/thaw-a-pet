--!strict
-- R48. The client selects a type. Only the server chooses a stack and calculates its effect.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Products = require(Shared.Products)
local Config = require(Shared.Config.Vouchers)
local Logic = require(Shared.Logic.VoucherLogic)
local Guard = require(script.Parent.Parent.Net.Guard)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local ItemCases = require(script.Parent.Parent.Data.ItemCases)
local StorePort = require(script.Parent.Parent.Data.StorePort)
local ItemSecurity = require(script.Parent.Parent.Data.ItemSecurity)
local Journal = require(script.Parent.Journal)
local Suspicion = require(script.Parent.Suspicion)
local Analytics = require(script.Parent.Parent.Analytics)
local Purchases = require(script.Parent.Purchases)
local KillSwitch = require(script.Parent.KillSwitch)
local Perks = require(script.Parent.Perks)
local Exhibit = require(script.Parent.Exhibit)
local EconomyGuard = require(script.Parent.EconomyGuard)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local QA = require(script.Parent.QA)

local Vouchers = {}
type Pending = { profile: any, debit: any, cancelled: boolean }
local saving: { [Player]: Pending } = {}
local reservedSeconds = 0
local escrow: (Player, string) -> number = function(_player: Player, _key: string)
	return 0
end

function Vouchers.isSaving(player: Player): boolean
	return saving[player] ~= nil
end

Purchases.setItemSaveProbe(Vouchers.isSaving)

function Vouchers.setEscrowProvider(provider: (Player, string) -> number)
	escrow = provider
end

function Vouchers.offered(player: Player, key: string): number
	return escrow(player, key)
end

local function context(player: Player, key: string, seen: number?): any
	local now = os.time()
	local festivalUntil = Perks.festivalInfo()
	return {
		now = now,
		seen = seen,
		rushBlocked = Config.byKey[key].field == "incomeUntil" and Exhibit.rushBlocked(player),
		amount = if Config.byKey[key].kind == "coins" then Purchases.coinAmount(player, Products.byKey[key]) else nil,
		owned = Perks.owns(player, key),
		restricted = Perks.policy(player).restrictedRandom,
		escrow = escrow(player, key),
		festivalUntil = math.max(now, festivalUntil) + reservedSeconds,
		-- Bought and earned items may be redeemed long after a receipt, even by another owner.
		credit = function(amount: number, origin: string, serial: number, units: number)
			EconomyGuard.debit(player, { sku = key, origin = origin, serial = serial, units = units, amount = amount })
			local ok, _, paid = pcall(Wallet.add, player, amount, "CoinPack", key, `voucher/{origin}/{key}/{serial}`)
			EconomyGuard.debit(player, nil)
			return ok and paid == amount
		end,
	}
end

-- Release runs before EndSession takes its final snapshot. Resolve the provisional
-- debit synchronously, even if the save callback was queued just before disconnect.
function Vouchers.beforeRelease(player: Player, profile: any)
	local pending = saving[player]
	if pending and pending.profile == profile and not pending.cancelled then
		Logic.restoreFestival(profile, pending.debit)
		pending.cancelled = true
	end
end

local function festival(player: Player, profile: any, debit: any, seconds: number): boolean
	local pending: Pending = { profile = profile, debit = debit, cancelled = false }
	saving[player] = pending
	reservedSeconds += seconds
	local ok, confirmed = pcall(PlayerData.saveConfirmed, player, 45, function(saved: any)
		local stats = if debit.origin == "paid" then saved.voucherStats else saved.earnedStats
		return stats ~= nil and stats.used[debit.key] == debit.used
	end)
	reservedSeconds -= seconds
	saving[player] = nil
	if pending.cancelled then
		return false
	end
	if not ok or not confirmed then
		Logic.restoreFestival(profile, debit)
		if PlayerData.get(player) == profile then
			PlayerData.save(player)
		end
		Sync.markDirty(player)
		return false
	end
	Perks.extendFestival(seconds, player.DisplayName)
	Net.event("WorldFx"):FireAllClients("festival", { userId = player.UserId, name = player.DisplayName })
	Sync.markAllDirty()
	return true
end

function Vouchers.use(player: Player, key: string, seen: number?): (boolean, string?)
	local def = Config.byKey[key]
	if not def or (def.kind ~= "coins" and seen ~= nil) then
		return false, "args"
	end
	local paused = KillSwitch.refusal("voucherUse")
	if paused then
		return false, paused
	end
	if saving[player] then
		return false, "busy"
	end
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	local debit, reason = Logic.use(profile, key, context(player, key, seen))
	if not debit then
		Sync.markDirty(player)
		return false, reason
	end
	if def.kind == "festival" then
		if not festival(player, profile, debit, assert(def.minutes, "missing duration") * 60) then
			return false, "error"
		end
	else
		PlayerData.save(player)
		Perks.itemChanged(player)
	end
	Journal.log(
		player,
		"itemOut",
		{ type = key, origin = debit.origin, n = 1, how = "use", ref = `{debit.origin}:{key}:{debit.used}` }
	)
	Sync.markDirty(player)
	if player.Parent == Players then
		Net.event("Notify"):FireClient(player, "itemUsed", { key = key })
	end
	if debit.origin == "paid" then
		Analytics.voucher(player, "sink", Logic.totalPaid(profile), key)
	else
		Analytics.custom(player, "EarnedItemUsed", def.minutes or 1, { key })
	end
	return true, nil
end

local function provider(player: Player, state: { [string]: any })
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local blocked, frozen, release = {}, {}, {}
	local paid, earned, unlocks = {}, {}, {}
	for _, def in Config.list do
		local key = def.key
		paid[key], earned[key], unlocks[key] = profile.vouchers[key], profile.earnedItems[key], profile.unlocks[key]
		local n, m = paid[key] or 0, earned[key] or 0
		if n + m > 0 then
			local _, why = Logic.check(profile, key, context(player, key, if def.kind == "coins" then 0 else nil))
			local held, earliest = Logic.held(profile, key, os.time())
			local locked = math.min(n, Logic.frozen(profile, key, "paid"))
				+ math.min(m, Logic.frozen(profile, key, "earned"))
			if locked > 0 then
				frozen[key] = locked
			end
			if held > 0 and held >= n then
				release[key] = earliest
			end
			blocked[key] = if why == "unavailable" and locked > 0 then "Under review" else why
		end
	end
	state.vouchers, state.earnedItems, state.unlocks = paid, earned, unlocks
	state.voucherBlocked, state.voucherFrozen, state.voucherTradableAt = blocked, frozen, release
end

-- The trade ready step has already settled any pending ledger. Lock excess
-- units synchronously before exposing the profile, even while a case is queued.
function Vouchers.inspect(player: Player, profile: any): (boolean, string?)
	if not PlayerData.USE_MOCK then
		for _, lock in profile.sec.items do
			if lock.drift or lock.r == "item.drift" then
				local ok, record = StorePort.dataStore(PlayerData.NAMES.security).get("S_" .. player.UserId)
				if ok then
					ItemCases.reconcile(profile, record or {})
				end
				break
			end
		end
	end
	for _, change in ItemSecurity.check(profile, os.time()) do
		local tag = change.origin .. ":" .. change.type
		if change.expected > change.held then
			Journal.log(player, "itemShort", change)
			warn(`[Items] ALERT itemShort {player.UserId} {tag} expected {change.expected}, held {change.held}`)
		else
			Suspicion.join(player)
			local function resolve(result: any)
				if result and result.caseId and change.lock then
					change.lock.c = result.caseId
				end
			end
			local result, status = Suspicion.signal(player, "item.drift", { ref = tag }, resolve)
			if status ~= "queued" then
				resolve(result)
				if not result then
					profile.sec.itemDelta[tag] = nil
					warn(`[Items] ALERT item.drift {player.UserId} {tag} not recorded: {status}`)
				end
			end
		end
	end
	return true, nil
end

function Vouchers.start()
	PlayerData.onReleasing(Vouchers.beforeRelease)
	Guard.on("VoucherAction", function(player: Player, action: any, key: any, seen: any)
		if action ~= "use" then
			return false, "args"
		end
		return Vouchers.use(player, key, seen)
	end)
	Sync.addProvider(provider)
	local function target(id: any): Player?
		if type(id) ~= "number" or not QA.allowed(RunService:IsStudio(), id) then
			return nil
		end
		return Players:GetPlayerByUserId(id)
	end
	QA.register("voucher", "voucher(userId, type, n, origin)", function(id, key, n, origin)
		local p = target(id)
		local profile = if p then PlayerData.get(p) else nil
		local def = if type(key) == "string" then Config.byKey[key] else nil
		if
			not p
			or not profile
			or not def
			or (origin ~= "earned" and origin ~= "paid")
			or (origin == "paid" and def.earnedOnly)
			or type(n) ~= "number"
			or n % 1 ~= 0
			or n < 1
			or n > 999
		then
			return false
		end
		PlayerData.markQA(p)
		local ok = Logic.add(profile, key, origin, n)
		if ok then
			Sync.markDirty(p)
		end
		return ok
	end)
	QA.register("vouchers", "vouchers(userId)", function(id)
		local p = target(id)
		local d = if p then PlayerData.get(p) else nil
		return if d
			then {
				paid = d.vouchers,
				earned = d.earnedItems,
				unlocks = d.unlocks,
				stats = d.voucherStats,
				earnedStats = d.earnedStats,
				holds = d.voucherHolds,
			}
			else nil
	end)
end
return Vouchers
