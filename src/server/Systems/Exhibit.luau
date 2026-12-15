--!strict
-- Bases and exhibits (GAME_SPEC §4 Exhibit, R7, R8; EXH-01). Each joining player gets the free
-- base nearest the zone 1 gate (rev 112: HubLayout.CLAIM_ORDER, Logic/ExhibitLogic.claimBase), freed
-- on leave. Pets on active slots earn Coins into the
-- base collector by elapsed time (ExhibitLogic.accrue, cap 60 min of income); the collector pays
-- out when the owner touches its pad or presses COLLECT at the base (remote, range checked).
--
-- Replication (streaming-safe): the owner's Player carries what every client draws, because a
-- Player is always replicated while pen parts stream in and out:
--   BaseIndex, Exhibit ("slot=species:size:variant:stars:;..."), ExhibitSlots, ExhibitBought,
--   IncomeMult, IncomePerSec, CollectorStored (whole Coins), CollectorCap; rev 50: ExhibitNames
--   ("slot=name;...") and FollowerNames, the server-filtered nicknames (Systems/PetNames).
-- The base model keeps OwnerId / OwnerName and the nameplate text.
--
-- Remote ExhibitAction(action, petId?, slot?), rate 6/s burst 10, argument specs checked by Guard:
--   place(uid, slot)  owned, not in a trade, slot active (a pet on that slot goes off show)
--   remove(petId?, slot) the slot still holds the requested pet
--   auto()            the strongest pets on the active slots (rev 55: BonusLogic.showBest, R36; rev
--                     129: the members of active base huddles stay)
--   collect()         at the base (ExhibitLogic.atCollector from Movement.check's validated
--                     position, audit A5), something to pay
--   buySlot(nil, lvl) the next slot level, through Upgrades.buy (wired by Systems/Upgrades)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local BonusLogic = require(ReplicatedStorage.Shared.Logic.BonusLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local FollowFormation = require(ReplicatedStorage.Shared.Logic.FollowFormation)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Movement = require(script.Parent.Movement)
local StatLogic = require(ReplicatedStorage.Shared.Logic.StatLogic)
local ActivityLogic = require(ReplicatedStorage.Shared.Logic.ActivityLogic) -- spec rev 150 (R8)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Perks = require(script.Parent.Perks)
local Sync = require(script.Parent.Sync)
local Wallet = require(script.Parent.Wallet)

local Exhibit = {}

Exhibit.RATE = Contracts.get("ExhibitAction").rate
Exhibit.BURST = Contracts.get("ExhibitAction").burst
Exhibit.TOUCH_COOLDOWN = 1
-- Player attributes this system writes (all cleared when the base is freed).
Exhibit.ATTRIBUTES = {
	"BaseIndex",
	"Exhibit",
	"ExhibitSlots",
	"ExhibitBought",
	"IncomeMult",
	"IncomePerSec",
	"CollectorStored",
	"CollectorCap",
	"ExhibitNames", -- rev 50: "slot=filtered nickname;..." (Logic/PetNameLogic.encodeShow)
}

local owners: { [number]: Player } = {} -- base index -> player
local baseOf: { [Player]: number } = {}
local assignedHooks: { (Player, number) -> () } = {}
local albumBonusFn: ((Player) -> number)? = nil
-- Pets offered in an open trade cannot go on show (§4 Exhibit abuse). Set by the server bootstrap
-- (Pets.isTradeLocked): Exhibit never requires Pets, Pets requires Exhibit.
local tradeLockedFn: ((Player, string) -> boolean)? = nil
-- Rev 50: a pet's server-filtered nickname, or nil (set by Systems/PetNames; Exhibit never requires it).
local nameFn: ((Player, string) -> string?)? = nil

function Exhibit.setNameLookup(fn: (Player, string) -> string?)
	nameFn = fn
end

local function nameOf(player: Player, petId: string): string?
	return if nameFn then nameFn(player, petId) else nil
end

function Exhibit.onAssigned(callback: (Player, number) -> ())
	table.insert(assignedHooks, callback)
end

function Exhibit.setAlbumBonus(fn: (Player) -> number)
	albumBonusFn = fn
end

function Exhibit.setTradeLockCheck(fn: (Player, string) -> boolean)
	tradeLockedFn = fn
end

-- Rev 55 pet bonuses (Systems/Bonuses; Exhibit never requires it): `publishedHooks` run after the base
-- or the followers are published (pets on show, followers or the pets changed), `huddleIncomeFn` gives
-- the Income fraction of the active huddles for Show best (BonusLogic.showBest), `huddleKeepFn` (spec
-- rev 129) the pets on show that keep an active base huddle active (Show best keeps them).
local publishedHooks: { (Player) -> () } = {}
local huddleIncomeFn: ((Player) -> number)? = nil
local huddleKeepFn: ((Player) -> { [string]: boolean })? = nil

function Exhibit.onPublished(callback: (Player) -> ())
	table.insert(publishedHooks, callback)
end

function Exhibit.setHuddleIncome(fn: (Player) -> number)
	huddleIncomeFn = fn
end

function Exhibit.setHuddleKeep(fn: (Player) -> { [string]: boolean })
	huddleKeepFn = fn
end

local function published(player: Player)
	for _, hook in publishedHooks do
		task.spawn(hook, player)
	end
end

function Exhibit.baseIndex(player: Player): number?
	return baseOf[player]
end

function Exhibit.baseOwner(index: number): Player?
	return owners[index]
end

local function baseModel(index: number): Model?
	local world = Workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local bases = hub and hub:FindFirstChild("Bases")
	local m = bases and bases:FindFirstChild(`Base{index}`)
	return if m and m:IsA("Model") then m else nil
end

function Exhibit.descriptor(rec: any): string
	return ExhibitLogic.descriptor(rec)
end

function Exhibit.slotCount(player: Player): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	return EconomyLogic.slotCount(profile.slotsBought, Perks.get(player))
end

local function petIncome(rec: any): number
	local sp = PetsConfig.byId[rec.sp]
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

-- Income multiplier before the active-play window.
function Exhibit.incomeMult(player: Player): number
	return EconomyLogic.incomeMult(Perks.get(player), if albumBonusFn then albumBonusFn(player) else 0)
end

-- The collector cap in seconds of income (R8: 60 min; rev 55: Collector talents and huddles add
-- minutes through StatLogic "collectorSeconds", at most 120 min).
function Exhibit.capSeconds(player: Player): number
	return StatLogic.compute("collectorSeconds", ExhibitLogic.CAP_SECONDS, Perks.get(player) :: any)
end

-- Value of the active slots before timed boosts and Coin multipliers.
function Exhibit.baseIncome(player: Player, perks: EconomyLogic.Perks, tradeCutoff: number?): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	local slots = EconomyLogic.slotCount(profile.slotsBought, perks)
	local total = 0
	for slotKey, petId in profile.exhibit do
		local slot = ExhibitLogic.slotFromKey(slotKey) -- "0", "-1" or "01" never earn
		local rec = profile.pets[petId]
		if slot and slot <= slots and rec and not (tradeCutoff and rec.src == "trade" and rec.at > tradeCutoff) then
			total += petIncome(rec)
		end
	end
	return total
end

function Exhibit.incomePerSecond(player: Player, tradeCutoff: number?): number
	local perks = Perks.get(player)
	local album = if albumBonusFn then albumBonusFn(player) else 0
	return Exhibit.baseIncome(player, perks, tradeCutoff) * EconomyLogic.incomeMult(perks, album)
end

-- Spec rev 150 (R8 active play): the accrual's factor now (ActivityLogic.MULT for its window after the
-- player's own catch, from Amber Quarry on, inside the x6 coin multiplier cap; else 1). The end lives in
-- Perks (session only).
local function earningFactors(player: Player, perks: EconomyLogic.Perks): (number, number, boolean)
	local profile = PlayerData.get(player)
	if not profile then
		return 1, 1, false
	end
	local album = if albumBonusFn then albumBonusFn(player) else 0
	local steady = EconomyLogic.incomeMult(perks, album)
	local active = 1
	local untilAt = Perks.activeUntil(player)
	if untilAt > 0 then
		local coins = EconomyLogic.coinMult(perks, album)
		active = ActivityLogic.factor(untilAt, os.time(), profile.zones, coins, steady)
	end
	-- Activity divides the remaining room by steady. Multiplying back can
	-- land one ULP below the cap (e.g. a 43% album) and waste a voucher.
	local mult = steady * active
	if mult >= Economy.INCOME_MULT_CAP - 1e-10 then
		mult = Economy.INCOME_MULT_CAP
	end
	-- A running Rush may be extended. A fresh use must have room to help now.
	return mult, active, not perks.incomeRush and mult >= Economy.INCOME_MULT_CAP
end

function Exhibit.activeFactor(player: Player): number
	local _, factor = earningFactors(player, Perks.get(player))
	return factor
end

function Exhibit.rushBlocked(player: Player): boolean
	local _, _, blocked = earningFactors(player, Perks.get(player))
	return blocked
end

-- Remember what the owner actually saw. Boosts may expire without a profile write.
local syncedActivity: { [Player]: number } = {}
local syncedRushBlock: { [Player]: boolean } = {}

function Exhibit.activityForSync(player: Player): number
	local _, active, blocked = earningFactors(player, Perks.get(player))
	syncedActivity[player], syncedRushBlock[player] = active, blocked
	return active
end

-- Use one snapshot for accrual and pedestal labels, even across a boost deadline.
local function earnings(player: Player): (number, number, number, boolean)
	local perks = Perks.get(player)
	local mult, active, blocked = earningFactors(player, perks)
	return Exhibit.baseIncome(player, perks) * mult, mult, active, blocked
end

function Exhibit.earnPerSecond(player: Player): number
	local ips = earnings(player)
	return ips
end

local function setIfChanged(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

-- Collector attributes and the income multiplier (the 1 Hz tick: Income Rush and festivals end by
-- the clock, with no Perks.onChanged, so the pedestal tags must not keep the boosted rate).
local function publishCollector(player: Player, ips: number, mult: number)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	-- rev 150: the shown multiplier includes active play (the pedestal tags show what the pets earn now)
	setIfChanged(player, "IncomeMult", math.floor(mult * 1000 + 0.5) / 1000)
	setIfChanged(player, "IncomePerSec", math.floor(ips * 1000 + 0.5) / 1000)
	setIfChanged(player, "CollectorStored", math.floor(profile.collector.stored))
	setIfChanged(player, "CollectorCap", math.floor(ExhibitLogic.cap(ips, Exhibit.capSeconds(player))))
end

-- Everything a client needs to draw this player's base.
local function publish(player: Player)
	local profile = PlayerData.get(player)
	if not profile or not baseOf[player] then
		return
	end
	local slots = Exhibit.slotCount(player)
	-- the names first: a client that redraws a pen on "Exhibit" reads them already (rev 50)
	setIfChanged(
		player,
		"ExhibitNames",
		PetNameLogic.encodeShow(profile.exhibit, slots, function(id: string): string?
			return nameOf(player, id)
		end)
	)
	setIfChanged(player, "Exhibit", ExhibitLogic.encodeShow(profile.exhibit, profile.pets, slots))
	setIfChanged(player, "ExhibitSlots", slots)
	setIfChanged(player, "ExhibitBought", profile.slotsBought)
	local ips, mult = earnings(player)
	publishCollector(player, ips, mult)
	published(player)
end
Exhibit.publish = publish

-- The followers every client draws (rev 60, R40): `Followers` lists up to 5 "key=descriptor" entries in
-- follow order (FollowFormation.encode; the key is stable from the pet's uid, so its offset and lag
-- are too), `FollowerNames` their filtered nicknames by follow index (PetNameLogic.encodeShow). The
-- names go first: a client that rebuilds on "Followers" reads them already.
local function publishFollower(player: Player)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local entries: { FollowFormation.Entry } = {}
	local byIndex: { [string]: string } = {}
	for _, id in profile.followers do
		local rec = profile.pets[id]
		if type(rec) == "table" then
			table.insert(entries, { key = FollowFormation.seed(id), desc = ExhibitLogic.descriptor(rec) })
			byIndex[tostring(#entries)] = id
		end
	end
	setIfChanged(
		player,
		"FollowerNames",
		PetNameLogic.encodeShow(byIndex, #entries, function(id: string): string?
			return nameOf(player, id)
		end)
	)
	setIfChanged(player, "Followers", FollowFormation.encode(entries))
	-- saves and servers before rev 60 published one follower; nothing reads these any more
	player:SetAttribute("Follower", nil)
	player:SetAttribute("FollowerName", nil)
	published(player)
end
Exhibit.publishFollower = publishFollower

-- Writes the owner's display name (or "Free Pen") on both faces of the base nameplate.
local function setNameplate(m: Model?, text: string)
	local sign = m and m:FindFirstChild("Sign")
	if not sign then
		return
	end
	for _, gui in sign:GetChildren() do
		local label = gui:FindFirstChild("Owner")
		if label and label:IsA("TextLabel") then
			label.Text = text
		end
	end
end

local function assign(player: Player): number?
	local had = baseOf[player]
	if had then
		return had
	end
	-- the free pen nearest the zone 1 gate (rev 112: 16 pens, the far south row last)
	local i = ExhibitLogic.claimBase(owners :: any, player, HubLayout.BASE_COUNT, HubLayout.CLAIM_ORDER)
	if not i then
		warn(`[Exhibit] no free base for {player.Name}`)
		return nil
	end
	baseOf[player] = i
	local m = baseModel(i)
	if m then
		m:SetAttribute("OwnerId", player.UserId)
		m:SetAttribute("OwnerName", player.DisplayName)
		setNameplate(m, `{player.DisplayName}'s Pen`)
	end
	player:SetAttribute("BaseIndex", i)
	publish(player)
	for _, hook in assignedHooks do
		task.spawn(hook, player, i)
	end
	return i
end

local function unassign(player: Player)
	local index = baseOf[player]
	baseOf[player] = nil
	ExhibitLogic.freeBase(owners :: any, player)
	if not index then
		return
	end
	local m = baseModel(index)
	if m then
		m:SetAttribute("OwnerId", nil)
		m:SetAttribute("OwnerName", nil)
		setNameplate(m, "Free Pen")
	end
	-- the player may stay (QA): nothing of the old base is left to draw
	for _, name in Exhibit.ATTRIBUTES do
		player:SetAttribute(name, nil)
	end
end
Exhibit.assign = assign
Exhibit.unassign = unassign

local function tradeSkip(player: Player): (string) -> boolean
	return function(id: string): boolean
		return tradeLockedFn ~= nil and tradeLockedFn(player, id)
	end
end

-- The pets the fills and Show best never take: offered in a trade, or following (R40, rev 60).
local function fillSkip(player: Player, profile: any): (string) -> boolean
	local trade = tradeSkip(player)
	local following = PlaceLogic.followerSet(profile)
	return function(id: string): boolean
		return following[id] == true or trade(id)
	end
end

-- Writes a new slot map into the profile's own table (other code may hold a reference to it).
local function writeExhibit(profile: any, map: ExhibitLogic.Exhibit)
	table.clear(profile.exhibit)
	for key, id in map do
		profile.exhibit[key] = id
	end
end

-- Puts the best pets on free active slots and keeps pets already placed (join, catch, new slot).
function Exhibit.autoFill(player: Player)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local map, changed = ExhibitLogic.fill(
		profile.exhibit,
		profile.pets,
		Exhibit.slotCount(player),
		petIncome,
		fillSkip(player, profile)
	)
	if changed then
		writeExhibit(profile, map)
		Sync.markDirty(player)
	end
	publish(player)
end

-- Pays the collector out (pad touch, remote at the base, QA; rev 55: the Magnet skill from anywhere,
-- `sku` "magnet"). Returns the Coins paid.
function Exhibit.collect(player: Player, sku: string?): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	local amount = ExhibitLogic.collectible(profile.collector.stored, profile.coins)
	if amount <= 0 then
		return 0
	end
	profile.collector.stored -= amount
	local before = profile.coins
	local balance = Wallet.add(player, amount, "Income", sku or "Exhibit")
	if balance == nil then
		profile.collector.stored += amount
		return 0
	end
	local ips, mult = earnings(player)
	publishCollector(player, ips, mult)
	if balance == before then
		return 0 -- SAFE-05 logged this income as withheld. Never emit a payout toast or replay it.
	end
	-- `sku` "magnet" tells the client to skip the text toast (SKL-01-AC6: the coin fly only)
	Net.event("Notify"):FireClient(player, "collected", { amount = amount, sku = if sku == "magnet" then sku else nil })
	return amount
end

-- One accrual step of `dt` seconds for one player (the 1 Hz loop; tests call it directly).
function Exhibit.accrue(player: Player, dt: number)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local ips, mult, active, blocked = earnings(player)
	if syncedActivity[player] and (syncedActivity[player] ~= active or syncedRushBlock[player] ~= blocked) then
		Sync.markDirty(player)
	end
	profile.collector.stored = ExhibitLogic.accrue(profile.collector.stored, ips, dt, Exhibit.capSeconds(player))
	profile.collector.lastAt = os.time()
	publishCollector(player, ips, mult)
end

-- Slot purchase (R7). Systems/Upgrades.start replaces this with its single purchase path
-- (UpgradeLogic prices from EconomyData, Wallet.spend sink "Slot"); until then it refuses.
function Exhibit.buySlot(_player: Player, _expected: any?): (boolean, string?)
	return false, "stale"
end

local function collectorPosition(index: number): Vector3
	return HubLayout.base(index).collector.Position
end

-- Whether the player stands at their own collector, measured from the position Movement.check
-- validated (R21), never from the replicated root a client can teleport (Codex audit A5: both
-- collect paths read the root). Returns (ok, reason): "moved" when the movement check fails (a
-- checked action like a ring tick or an unlock: three failures in 5 s return the character),
-- "too far" outside the pad's reach.
local function atBase(player: Player): (boolean, string?)
	local index = baseOf[player]
	if not index then
		return false, "stale"
	end
	local valid, at = Movement.check(player)
	if not valid or not at then
		return false, "moved"
	end
	if not ExhibitLogic.atCollector(at, collectorPosition(index)) then
		return false, "too far"
	end
	return true, nil
end
Exhibit.atBase = atBase

local function tell(player: Player, payload: { [string]: any })
	Net.event("Notify"):FireClient(player, "exhibit", payload)
end

-- Spec rev 132 (§4 Pet sounds): a set of pets put on the base in one action (Put on base, HuddleBase)
-- tells the client once, so it plays the one base sound, never one per pet.
function Exhibit.tellSet(player: Player)
	tell(player, { action = "set" })
end

-- The ExhibitAction handler (after Guard's rate limit and argument specs). Returns (ok, reason?);
-- a refusal changes nothing.
local function handle(player: Player, action: any, petId: any, slot: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile or not baseOf[player] then
		return false, "stale"
	end
	if action == "collect" then
		local there, why = atBase(player)
		if not there then
			return false, why
		end
		if Exhibit.collect(player) > 0 then
			return true
		end
		return false, "quiet"
	elseif action == "auto" then
		-- a pet offered in the open trade keeps its slot (R40; Codex audit A8: Show best dropped it);
		-- rev 55 (R36): counting talents stay, starrier copies swap in, Income talents only when steady
		-- income rises (BonusLogic.showBest); rev 129: the members of active base huddles stay
		local map, changed = BonusLogic.showBest(
			profile.exhibit,
			profile.pets,
			Exhibit.slotCount(player),
			fillSkip(player, profile),
			tradeSkip(player),
			if huddleIncomeFn then huddleIncomeFn(player) else 0,
			if huddleKeepFn then huddleKeepFn(player) else nil
		)
		if changed then
			writeExhibit(profile, map)
			Sync.markDirty(player)
			publish(player)
		end
		tell(player, { action = "auto", changed = changed })
		return true
	elseif action == "buySlot" then
		return Exhibit.buySlot(player, slot) -- Systems/Upgrades owns slot purchases
	elseif action == "place" then
		local skip = tradeSkip(player)
		local ok, reason = ExhibitLogic.checkPlace(profile.pets, petId, slot, Exhibit.slotCount(player), skip)
		if not ok then
			return false, reason
		end
		local holder = profile.exhibit[tostring(slot)]
		if holder == petId then
			return true -- already there (double tap)
		end
		if holder ~= nil and skip(holder) then
			return false, "in trade" -- R40: an offered pet keeps its place until the trade ends
		end
		local map, replaced = ExhibitLogic.place(profile.exhibit, petId, slot)
		writeExhibit(profile, map)
		Sync.markDirty(player)
		publish(player)
		if PlaceLogic.toShow(profile, petId) then
			publishFollower(player) -- R40: a following pet put on show stops following
		end
		tell(player, { action = "place", slot = slot, replaced = replaced })
		return true
	elseif action == "remove" then
		local ok, reason = ExhibitLogic.checkRemove(profile.exhibit, slot, petId)
		if not ok then
			return false, if reason == "empty" then "quiet" else reason
		end
		if tradeSkip(player)(profile.exhibit[tostring(slot)]) then
			return false, "in trade" -- R40: an offered pet keeps its place until the trade ends
		end
		profile.exhibit[tostring(slot)] = nil
		Sync.markDirty(player)
		publish(player)
		tell(player, { action = "remove", slot = slot })
		return true
	end
	return false, "args"
end
Exhibit.handle = handle

-- Guard argument specs (ExhibitLogic.ARG_SPECS): action name, optional uid, optional whole number
-- 1..MAX_SLOTS (a slot, or for buySlot the slot level being bought); extra arguments are refused.
Exhibit.SPECS = (ExhibitLogic.ARG_SPECS :: any) :: { Validate.Spec }

local touchDebounce: { [Player]: number } = {}

function Exhibit.start()
	Guard.on("ExhibitAction", handle)
	PlayerData.onLoaded(function(player: Player, profile: any)
		assign(player)
		-- returning players see their gallery: empty slots take their best pets
		Exhibit.autoFill(player)
		publishFollower(player)
		profile.collector.lastAt = os.time()
	end)
	Players.PlayerRemoving:Connect(function(player)
		unassign(player)
		touchDebounce[player] = nil
		syncedActivity[player], syncedRushBlock[player] = nil, nil
	end)
	-- a pass, VIP, boost or festival changes slots or income: show it (new slots fill up)
	Perks.onChanged(function(player: Player?)
		if player then
			if baseOf[player] then
				Exhibit.autoFill(player)
			end
		else
			for p in baseOf do
				publish(p)
			end
		end
	end)
	-- collector pads: the owner touching their own pad collects (the character must really stand
	-- there: a forged touch from afar is refused like the remote)
	local function hookPad(pad: Instance)
		if not pad:IsA("BasePart") then
			return
		end
		pad.Touched:Connect(function(hit: BasePart)
			local character = hit.Parent
			local player = character and Players:GetPlayerFromCharacter(character)
			if not player or baseOf[player] ~= pad:GetAttribute("BaseIndex") then
				return
			end
			local now = os.clock()
			if (touchDebounce[player] or 0) > now then
				return
			end
			-- the cooldown first: Touched fires many times a second, the movement check at most once
			touchDebounce[player] = now + Exhibit.TOUCH_COOLDOWN
			if atBase(player) then
				Exhibit.collect(player)
			end
		end)
	end
	for _, pad in CollectionService:GetTagged("Collector") do
		hookPad(pad)
	end
	CollectionService:GetInstanceAddedSignal("Collector"):Connect(hookPad)
	-- income: every second, by the time that really passed since the last step
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			local dt = now - last
			last = now
			for player in baseOf do
				local profile = PlayerData.get(player)
				if profile then
					Exhibit.accrue(player, dt)
					profile.stats.playSeconds += 1
				end
			end
		end
	end)
end

-- Systems that change pets call this so bases and followers stay current.
function Exhibit.refresh(player: Player)
	publish(player)
	publishFollower(player)
end

return Exhibit
