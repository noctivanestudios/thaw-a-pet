--!strict
-- Titles (GAME_SPEC R23, §4 Titles; TTL-01, spec rev 46). Server side of the title catalogue
-- (Config/Titles, rules in Logic/TitleLogic):
-- * check(player, event?, quiet?) grants every title whose rule holds and that the player does not
--   own, once: the id goes into `profile.titles.owned` (saved, never removed), TitleUnlocked fires
--   once, and the owner gets one "title" Notify (the unlock toast) unless `quiet`. It runs on profile
--   load (quiet: a title is never announced again after a rejoin; titles a load grants, for example
--   after a catalogue update, are granted silently and show in the tab), after every grant
--   (Rewards: catches; Pets: evolution, QA grants), a zone unlock and a heater bought
--   (Zones, Upgrades). Trades, Core Ice and comets call it when they are built.
-- * TitleEquip(id: string <= 40, "" clears): rate 2/s, burst 4; the id must be an owned catalogue
--   title. Every rejection is logged with its reason (Guard prints the refused and "args" ones, this
--   system the rate and stale ones, at most once a second per player) and the equipped title stays.
-- * The equipped title is published as the Player attribute `Title` (its id, nil when none), which
--   every client reads for the overhead tag and the chat prefix; the owner's state carries `titles`.
-- No title is sold or granted by a purchase: no product, pass or receipt calls this system, and a
-- grant with paid provenance (bound pet or prize) does not trigger a check.
-- Rev 111 (R23, R28; ACH-01): every title is an achievement tier's reward. `onGranted` listeners hear
-- every grant (Systems/Achievements: AchievementDone, the achievement toast), and an announcer set with
-- `announceVia` replaces the "title" Notify, so a title shows one toast (the achievement's), not two.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local TitlesConfig = require(ReplicatedStorage.Shared.Config.Titles)
local TitleLogic = require(ReplicatedStorage.Shared.Logic.TitleLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Analytics = require(script.Parent.Parent.Analytics)
local Sync = require(script.Parent.Sync)
local Pets = require(script.Parent.Pets)
local Rewards = require(script.Parent.Rewards)
local QA = require(script.Parent.QA)

local Titles = {}

Titles.REMOTE = "TitleEquip"
Titles.RATE = Contracts.get(Titles.REMOTE).rate -- 2 a second
Titles.BURST = Contracts.get(Titles.REMOTE).burst -- 4
Titles.ATTRIBUTE = "Title"
Titles.LOG_SIZE = 20 -- rejections kept per player (QA, engine tests)

-- TitleEquip's argument: one string of at most 40 bytes, "" allowed (clears).
Titles.SPECS = Contracts.get(Titles.REMOTE).args :: { Validate.Spec }

local rejections: { [Player]: { string } } = {}
local rejectedTotal: { [Player]: number } = {} -- every rejection this session (the log is trimmed)
local announced: { [Player]: { string } } = {} -- ids sent in the unlock toast this session
local grantedHooks: { (Player, { string }, boolean) -> () } = {}
local announcer: ((Player, { string }) -> ())? = nil

-- Called after every grant with the new ids and whether it was quiet (a load).
function Titles.onGranted(callback: (Player, { string }, boolean) -> ())
	table.insert(grantedHooks, callback)
end

-- Replaces the "title" Notify of a non-quiet grant (rev 111: the achievement toast announces it).
function Titles.announceVia(fn: ((Player, { string }) -> ())?)
	announcer = fn
end
type LogEntry = { at: number, suppressed: number, reason: string, flushing: boolean }
local lastLog: { [Player]: LogEntry } = {} -- printed rate / stale / quiet lines: one a second

-- Reasons Guard does not print (its quiet set); this system prints them for TitleEquip.
local UNPRINTED: { [string]: boolean } = { rate = true, stale = true, quiet = true }

local function titlesOf(profile: any): any
	if type(profile.titles) ~= "table" or type(profile.titles.owned) ~= "table" then
		TitleLogic.repairProfile(profile)
	end
	return profile.titles
end

-- The Player attribute every client reads (overhead tag, chat prefix).
local function publish(player: Player, profile: any)
	local t = TitleLogic.equipped(profile)
	player:SetAttribute(Titles.ATTRIBUTE, if t then t.id else nil)
end

function Titles.check(player: Player, event: any?, quiet: boolean?): { string }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	local titles = titlesOf(profile)
	local ids = TitleLogic.newlyEarned(profile, event)
	if #ids == 0 then
		return ids
	end
	for _, id in ids do
		titles.owned[id] = true
		local t = TitlesConfig.byId[id]
		Analytics.custom(player, "TitleUnlocked", Rarities.get(t.rarity).tier, { id })
		print(`[titles] {player.Name} earned {id}`)
	end
	Sync.markDirty(player)
	if not quiet then
		local list = announced[player] or {}
		announced[player] = list
		for _, id in ids do
			table.insert(list, id)
		end
		if announcer then
			local announce = announcer
			local ok, err = pcall(function()
				announce(player, ids)
			end)
			if not ok then
				warn(`[titles] announcer failed for {player.Name}: {err}`)
			end
		else
			Net.event("Notify"):FireClient(player, "title", { ids = ids })
		end
	end
	for _, hook in grantedHooks do
		local ok, err = pcall(function()
			hook(player, ids, quiet == true)
		end)
		if not ok then
			warn(`[titles] grant hook failed for {player.Name}: {err}`)
		end
	end
	return ids
end

-- TitleEquip's handler (after Guard's rate limit and argument spec). (true) or (false, reason).
function Titles.equip(player: Player, id: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	local titles = titlesOf(profile)
	local ok, reason = TitleLogic.canEquip(profile, id)
	if not ok then
		return false, reason
	end
	if titles.equipped ~= id then
		titles.equipped = id
		Sync.markDirty(player)
	end
	publish(player, profile)
	return true
end

-- The last TitleEquip rejection reasons of a player (oldest first).
function Titles.rejections(player: Player): { string }
	return table.clone(rejections[player] or {})
end

-- How many TitleEquip calls of a player were rejected this session (counts past the trimmed log).
function Titles.rejectedTotal(player: Player): number
	return rejectedTotal[player] or 0
end

-- The ids announced to a player this session (one entry per unlock toast id).
function Titles.announced(player: Player): { string }
	return table.clone(announced[player] or {})
end

-- `count`: how many refusals one call stands for (Guard aggregates rate drops, audit A9).
local function onReject(player: Player, remote: string, reason: string, count: number?)
	-- a call processed after the player left must not re-create their entries (PlayerRemoving)
	if remote ~= Titles.REMOTE or not player:IsDescendantOf(Players) then
		return
	end
	local n = math.max(1, count or 1)
	local list = rejections[player] or {}
	rejections[player] = list
	for _ = 1, math.min(n, Titles.LOG_SIZE) do
		table.insert(list, reason)
	end
	rejectedTotal[player] = (rejectedTotal[player] or 0) + n
	while #list > Titles.LOG_SIZE do
		table.remove(list, 1)
	end
	if not UNPRINTED[reason] then
		return
	end
	local now = os.clock()
	local entry = lastLog[player]
	if entry and now - entry.at < 1 then
		-- within a second of the last line: counted, and one summary line when the second ends
		entry.suppressed += n
		entry.reason = reason
		if not entry.flushing then
			entry.flushing = true
			task.delay(math.max(0, 1 - (now - entry.at)), function()
				entry.flushing = false
				if entry.suppressed > 0 and player:IsDescendantOf(Players) then
					print(`ActionRejected {Titles.REMOTE} {entry.reason} ({player.Name}) x{entry.suppressed} in 1 s`)
					entry.suppressed = 0
					entry.at = os.clock()
				end
			end)
		end
		return
	end
	print(`ActionRejected {Titles.REMOTE} {reason} ({player.Name}){if n > 1 then ` x{n}` else ""}`)
	lastLog[player] = { at = now, suppressed = 0, reason = reason, flushing = false }
end

-- Runs the profile-load step for a player (also what a rejoin runs): quiet grants, the attribute.
function Titles.load(player: Player): { string }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	local ids = Titles.check(player, { kind = "load" }, true)
	publish(player, profile)
	return ids
end

function Titles.start()
	Guard.on("TitleEquip", Titles.equip)
	Guard.onReject(onReject)
	PlayerData.onLoaded(function(player)
		Titles.load(player)
	end)
	Rewards.onGranted(function(prize)
		Titles.check(prize.owner, { kind = "catch", src = prize.src })
	end)
	-- a bound record (paid provenance, R15) never triggers a grant itself; since spec rev 128 no grant
	-- makes one
	Pets.onGranted(function(player, record)
		if type(record) == "table" and record.bd ~= true then
			Titles.check(player, { kind = "pet", src = record.src })
		end
	end)
	Sync.addProvider(function(player, state)
		local profile = PlayerData.get(player)
		if profile then
			local titles = titlesOf(profile)
			state.titles = { owned = table.clone(titles.owned), equipped = titles.equipped }
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		rejections[player] = nil
		rejectedTotal[player] = nil
		announced[player] = nil
		lastLog[player] = nil
	end)

	-- QA (Studio + allowlist): state, a direct grant for screenshots (AC4), a forced check, and
	-- TitleEquip through the remote's own pipeline (AC3 without an exploit client)
	local function qaPlayer(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"titles",
		"titles(userId) owned ids, equipped, attribute, rejections, announced (TTL-01)",
		function(userId)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return nil
			end
			local owned = {}
			for _, t in TitlesConfig.list do
				if TitleLogic.owns(profile, t.id) then
					table.insert(owned, t.id)
				end
			end
			return {
				owned = owned,
				equipped = titlesOf(profile).equipped,
				attribute = p:GetAttribute(Titles.ATTRIBUTE),
				rejections = Titles.rejections(p),
				announced = Titles.announced(p),
			}
		end
	)
	QA.register(
		"titleGrant",
		"titleGrant(userId, id|'all') own a title now (QA profile, Studio only)",
		function(userId, id)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return false
			end
			PlayerData.markQA(p)
			local titles = titlesOf(profile)
			for _, t in TitlesConfig.list do
				if id == "all" or t.id == id then
					titles.owned[t.id] = true
				end
			end
			Sync.markDirty(p)
			return true
		end
	)
	QA.register("titleCheck", "titleCheck(userId) evaluate now, announce new titles -> ids", function(userId)
		local p = qaPlayer(userId)
		return if p then Titles.check(p, { kind = "qa" }) else nil
	end)
	QA.register(
		"titleEquip",
		"titleEquip(userId, value) TitleEquip through the remote pipeline -> {equipped, reason}",
		function(userId, value)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return nil
			end
			local before = Titles.rejectedTotal(p)
			Guard.dispatch(Titles.REMOTE, p, value)
			local list = rejections[p] or {}
			local rejected = Titles.rejectedTotal(p) > before
			return { equipped = titlesOf(profile).equipped, reason = if rejected then list[#list] else nil }
		end
	)
end

return Titles
