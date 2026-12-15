--!strict
-- Coin upgrades (GAME_SPEC §4 Upgrades, UPG-01): heater tiers, Beam, Boots (shown as Speed), Net,
-- exhibit slots, Bestiary research (ALB-01, rev 35), follow slots (FOL-02, rev 60: each opened by a
-- zone unlock, refused as "zone" before it; a bought follow slot saves at once) and the tool rows
-- Cooling, Overheat Limit (OVH-03, rev 106: level n opens with zone n + 1, sink Tool, sku
-- <row><n>, saved at once; the new level counts from the player's next thaw attempt, because
-- Systems/Overheat fixes the stats at each attempt's start). One server path for
-- every purchase: Logic/UpgradeLogic.check (known kind, next level only, below the max, zone gate,
-- enough Coins) -> Wallet.spend with the track's sink -> UpgradeLogic.apply -> the track's effect (heater
-- Tool, walk speed, exhibit slots; Bestiary research and follow slots have none, their readers use the
-- level). A refusal returns a reason and changes nothing. Remote: BuyUpgrade(kind, level) where `level`
-- is the level the client is buying (a double tap that arrives after the first purchase is refused as
-- "stale" instead of buying twice); Guard specs refuse a kind that is not a short string and a level
-- that is not a whole number 1..LEVEL_MAX ("args"). Every refusal of the remote, the quiet ones too, is
-- kept per player (`rejections`: QA and engine tests).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local UpgradeLogic = require(ReplicatedStorage.Shared.Logic.UpgradeLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Guard = require(script.Parent.Parent.Net.Guard)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local Exhibit = require(script.Parent.Exhibit)
local Movement = require(script.Parent.Movement)
local HeaterTool = require(script.Parent.HeaterTool)
local QA = require(script.Parent.QA)
local Titles = require(script.Parent.Titles) -- TTL-01: heater titles after a heater is bought
local Ice = require(script.Parent.Ice) -- the FTUE funnel step with its timing (Ice.ftue)

local Upgrades = {}

Upgrades.REMOTE = "BuyUpgrade"
-- Net/Contracts: 4 purchases a second, burst 6; (kind: a string of at most 16, level: whole 1..LEVEL_MAX)
Upgrades.RATE = Contracts.get(Upgrades.REMOTE).rate
Upgrades.BURST = Contracts.get(Upgrades.REMOTE).burst
Upgrades.SPECS = Contracts.get(Upgrades.REMOTE).args :: { Validate.Spec }
Upgrades.LEVEL_MAX = 100 -- above every track's max (Boots 48, rev 100): a level outside 1..100 is malformed

-- The last BuyUpgrade refusals of each player, oldest first (fed by Guard.onReject).
Upgrades.LOG = 20
local rejects: { [Player]: { string } } = {}

-- `count`: how many refusals one call stands for (Guard aggregates rate drops, audit A9); at most
-- LOG entries are added.
function Upgrades.noteReject(player: Player, reason: string, count: number?)
	if not player:IsDescendantOf(Players) then
		return -- processed after the player left: never re-create the entry
	end
	local list = rejects[player] or {}
	rejects[player] = list
	for _ = 1, math.clamp(count or 1, 1, Upgrades.LOG) do
		table.insert(list, reason)
	end
	while #list > Upgrades.LOG do
		table.remove(list, 1)
	end
end

function Upgrades.rejections(player: Player): { string }
	return table.clone(rejects[player] or {})
end

Players.PlayerRemoving:Connect(function(player: Player)
	rejects[player] = nil
end)

-- Applies a track's level to the world: the held heater, the walk speed, the exhibit slots.
function Upgrades.applyEffect(player: Player, kind: UpgradeLogic.Kind)
	if kind == "heater" then
		HeaterTool.equip(player)
	elseif kind == "boots" then
		Movement.apply(player)
	elseif kind == "slot" then
		Exhibit.autoFill(player) -- fills the new slot and republishes the base
	end
end

-- Called after every purchase with the kind and the new level (rev 111: Systems/Achievements, Pack
-- Leader and Deep Research).
local boughtHooks: { (Player, string, number) -> () } = {}
function Upgrades.onBought(callback: (Player, string, number) -> ())
	table.insert(boughtHooks, callback)
end

-- Buys the next level of `kind` for the player. Returns (true) or (false, reason) with no change.
function Upgrades.buy(player: Player, kind: any, expected: any?): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	local ok, reason, price, nextLevel = UpgradeLogic.check(profile :: any, kind, expected)
	if not ok or price == nil or nextLevel == nil then
		return false, reason or "refused"
	end
	local k: UpgradeLogic.Kind = kind
	local track = UpgradeLogic.TRACKS[k]
	local sku = UpgradeLogic.sku(k, nextLevel)
	local paid, why = Wallet.spend(player, price, track.sink, sku)
	if not paid then
		return false, why
	end
	-- no yield between the spend and the level change: one purchase, one level
	UpgradeLogic.apply(profile :: any, k)
	Sync.markDirty(player)
	if k == "follow" or UpgradeLogic.isToolRow(k) then
		-- follow slots: at most four in a profile's life; tool rows (rev 106, OVH-03-AC2): 21; the later
		-- ones worth billions of Coins: saved at once
		PlayerData.save(player)
	end
	Ice.ftue(player, "FirstUpgrade") -- funnel step 7, with its time from handoff (FTU-01-AC6: the Heat Gun)
	if k == "heater" then
		Analytics.custom(player, "HeaterBought", nextLevel, { EconomyLogic.heater(nextLevel).id })
		task.spawn(Titles.check, player, { kind = "heater", tier = nextLevel }) -- own thread: an error cannot stop the buy
	end
	Upgrades.applyEffect(player, k)
	Net.event("Notify"):FireClient(player, "upgrade", { kind = k, level = nextLevel })
	for _, hook in boughtHooks do
		task.spawn(hook, player, k, nextLevel) -- own thread: an error cannot stop the buy
	end
	return true
end

-- Studio QA: sets a track to a level (clamped) without Coins, then applies its effect.
function Upgrades.setForQA(player: Player, kind: any, level: any): boolean
	local profile = PlayerData.get(player) :: any
	if not profile or not UpgradeLogic.isKind(kind) or type(level) ~= "number" or level ~= level then
		return false
	end
	local track = UpgradeLogic.TRACKS[kind]
	PlayerData.markQA(player)
	local value = math.clamp(math.floor(level), track.min, track.max)
	if kind == "follow" then
		PlaceLogic.setSlots(profile, value) -- R40: followers beyond the new count are stored
		Exhibit.refresh(player)
	else
		profile[track.field] = value
	end
	Sync.markDirty(player)
	Upgrades.applyEffect(player, kind)
	return true
end

function Upgrades.start()
	-- remotes must name the level they buy: a repeated or double-tapped request is then "stale"
	-- instead of a second purchase (Codex checkpoint 2, finding 1)
	Guard.on("BuyUpgrade", function(player, kind, level)
		if type(level) ~= "number" then
			return false, "args"
		end
		return Upgrades.buy(player, kind, level)
	end)
	Guard.onReject(function(player: Player, remote: string, reason: string, count: number)
		if remote == Upgrades.REMOTE then
			Upgrades.noteReject(player, reason, count)
		end
	end)
	-- ExhibitAction "buySlot" (EXH-01 path) buys through the same rules; its slot argument is the
	-- slot level being bought
	Exhibit.buySlot = function(player: Player, expected: any?): (boolean, string?)
		if type(expected) ~= "number" then
			return false, "args"
		end
		return Upgrades.buy(player, "slot", expected)
	end
	local function target(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"setUpgrade",
		"setUpgrade(userId, kind, level) heater|beam|boots|net|slot|bestiary|follow|cooling|capacity level, effect applied (UPG-01, FOL-02, OVH-03)",
		function(userId, kind, level)
			local p = target(userId)
			return p ~= nil and Upgrades.setForQA(p, kind, level)
		end
	)
	QA.register("buyUpgrade", "buyUpgrade(userId, kind) buy through the server path", function(userId, kind)
		local p = target(userId)
		if not p then
			return false, "player"
		end
		return Upgrades.buy(p, kind)
	end)
end

return Upgrades
