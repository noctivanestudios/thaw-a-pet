--!strict
-- The only place Coins change (GAME_SPEC §4 Extension seams, ARC-01). Every source goes through
-- `add`, every sink through `spend`; each change updates the earned stat, logs its source or sink
-- to analytics and marks the profile for sync. Data migrations (Data/Migrate sanitising a loaded
-- save) are the one exception: they repair stored data before any player session uses it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Sync = require(script.Parent.Sync)
local Analytics = require(script.Parent.Parent.Analytics)
local Journal = require(script.Parent.Journal) -- spec rev 164 (ANL-01): Coins per minute in the journal
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): paused income sources

local Wallet = {}

local function wholeNonNegative(n: any): boolean
	return type(n) == "number" and n == n and n >= 0 and n ~= math.huge and n == math.floor(n)
end

function Wallet.balance(player: Player): number
	local profile = PlayerData.get(player)
	return if profile then profile.coins else 0
end

-- Analytics and sync after a committed change: logged, never raised, so a caller's all-or-nothing
-- step (Receipts apply, Rewards.grant) never sees an error after Coins changed (Codex audit A3).
local function afterChange(
	player: Player,
	flow: "source" | "sink",
	amount: number,
	balance: number,
	kind: string,
	sku: string,
	ref: string?
)
	local ok, err = pcall(function()
		Analytics.economy(player, flow, amount, balance, kind, sku)
	end)
	if not ok then
		warn(`[wallet] analytics for {player.Name} failed: {err}`)
	end
	local logged, lerr = pcall(function(): any
		Journal.coins(player, flow, amount, kind, sku, balance, ref)
		return nil
	end)
	if not logged then
		warn(`[wallet] journal for {player.Name} failed: {lerr}`)
	end
	local synced, why = pcall(function()
		Sync.markDirty(player)
	end)
	if not synced then
		warn(`[wallet] sync for {player.Name} failed: {why}`)
	end
end

-- Adds Coins from a source (Analytics.SOURCES type, sku names the item). Returns the new balance,
-- or nil when the player has no profile or the amount is not a whole non-negative number. A source paused
-- by a kill switch (SAFE-05) adds nothing and returns the unchanged balance.
-- Everything is computed and checked first, then the balance and the earned counter are written
-- together with nothing that can raise between them (a malformed counter is repaired here, not
-- left to throw after the Coins moved: Codex audit A3).
-- The second result is the actual payout, including partial credits at the wallet ceiling.
function Wallet.add(player: Player, amount: number, source: string, sku: string, ref: string?): (number?, number)
	local profile = PlayerData.get(player)
	if not profile or not wholeNonNegative(amount) then
		return nil, 0
	end
	if amount == 0 then
		return profile.coins, 0
	end
	if type(profile.stats) ~= "table" then
		return nil, 0 -- Data/Migrate.sanitize rebuilds it at load; never credit without the counter
	end
	-- spec rev 166 (SAFE-05): a paused income source pays 0 (fail-open: only a read switch withholds; CoinPack
	-- never is); the journal's Coins window counts the withheld amount, the player hears it once
	if KillSwitch.withholds(source) then
		local logged, lerr = pcall(function(): any
			Journal.coins(player, "held", amount, source, sku, profile.coins)
			KillSwitch.tellWithheld(player)
			return nil, 0
		end)
		if not logged then
			warn(`[wallet] withheld {source} for {player.Name}: {lerr}`)
		end
		return profile.coins, 0
	end
	local earned = profile.stats.coinsEarned
	local balance = EconomyLogic.addCoins(profile.coins, amount)
	local credited = balance - profile.coins
	if credited <= 0 then
		return profile.coins, 0
	end
	local previous = if wholeNonNegative(earned) then earned else 0
	local total = math.max(previous, EconomyLogic.addCoins(previous, credited))
	profile.coins = balance
	profile.stats.coinsEarned = total
	afterChange(player, "source", credited, balance, source, sku, ref)
	return balance, credited
end

-- Spends Coins on a sink (Analytics.SINKS type). Refuses without a change when the balance is short.
function Wallet.spend(player: Player, amount: number, sink: string, sku: string): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	if not wholeNonNegative(amount) then
		return false, "args"
	end
	if profile.coins < amount then
		return false, "not enough coins"
	end
	profile.coins -= amount
	afterChange(player, "sink", amount, profile.coins, sink, sku)
	return true, nil
end

-- Studio QA only (callers are gated by QA.allowed): sets the balance and marks the profile as a QA
-- profile so it never reaches production stats. Logged, not sent to analytics.
function Wallet.setForQA(player: Player, amount: number): boolean
	local profile = PlayerData.get(player)
	if not profile or type(amount) ~= "number" or amount ~= amount or amount < 0 then
		return false
	end
	PlayerData.markQA(player)
	local before = profile.coins
	profile.coins = math.min(math.floor(amount), Economy.MAX_COINS)
	print(`[wallet] QA set {player.UserId}: {before} -> {profile.coins}`)
	Sync.markDirty(player)
	return true
end

return Wallet
