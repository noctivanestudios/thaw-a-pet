--!strict
-- Achievements on the server (GAME_SPEC R28, R23, §4 Achievements, §5, §12; spec rev 111; ACH-01,
-- ZON-03; replaces Systems/Notes). Catalogue Config/Achievements (zone and general rows) and the
-- server-only Secrets/Catalogue; rules in Logic/AchievementLogic; style data in Logic/StyleLogic.
-- There is no remote: rows progress only from server events, and the client reads the `achievements`
-- view and `style` in the state snapshot.
--
-- Events (event tiers count them; `record`):
-- * catch: every granted prize (Rewards.onGranted; rev 128: none is bought, the Thaw Charge is gone):
--   zone, species, rarity, class, Spark grade, variant, the server's night, and the flags
--   the catch flag readers add (`Achievements.catchFlags`: shell and rite from Systems/Seams, warm from
--   Systems/Vents, slick from Systems/Catch; OVH-01 adds `peak`, OVH-02 `mode`).
-- * evolve: every evolution result (Pets.onGranted, src "evolve", not bound).
-- * overdrive (Systems/Power.burst: a crack whose last layer burst in Overdrive, OVH-02), ray
--   (Systems/Seams): the systems call `record` themselves.
-- State tiers (species found, pets on show, follow slots, research level, huddles) are checked after
-- those events and after an exhibit change and an upgrade bought (one deferred check per player; spec
-- rev 168: the Daily claim hook went with the daily reward), every SWEEP seconds (zone unlocks,
-- huddles) and quietly on every load (the first load after the version 4 step is the one-time
-- backfill: `achievements.backfilled`).
-- Title tiers are done when the title is owned (Systems/Titles grants it; `Titles.onGranted` tells this
-- system, which fires AchievementDone and announces the title in the achievement toast instead of the
-- "title" Notify).
--
-- Completing a saved tier: the tier is marked first and its reward granted in the same step (no
-- yield): Coins through Wallet (source "Milestone", sku = the id; the 36 carried Field Notes only),
-- the rest written to the profile (style, earnedItems). A refused grant undoes the
-- mark (one event short) and is logged. Then AchievementDone, the owner's toast (Notify "achievement",
-- every completion of one frame merged into one payload) and a save. Newly completed load tiers
-- are buffered until GetProfile. No state tier pays Coins (Config/Achievements asserts it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local AchievementsConfig = require(ReplicatedStorage.Shared.Config.Achievements)
local TitlesConfig = require(ReplicatedStorage.Shared.Config.Titles)
local AchievementLogic = require(ReplicatedStorage.Shared.Logic.AchievementLogic)
local StyleLogic = require(ReplicatedStorage.Shared.Logic.StyleLogic)
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
local TitleLogic = require(ReplicatedStorage.Shared.Logic.TitleLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Secrets = require(script.Parent.Parent.Secrets.Catalogue)
local Wallet = require(script.Parent.Wallet)
local Journal = require(script.Parent.Journal)
local Sync = require(script.Parent.Sync)
local Rewards = require(script.Parent.Rewards)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local Titles = require(script.Parent.Titles)
local Upgrades = require(script.Parent.Upgrades)
local QA = require(script.Parent.QA)

type Achievement = AchievementsConfig.Achievement
type Item = AchievementLogic.Item

local Achievements = {}

Achievements.NOTIFY = "achievement" -- Notify kind of the toast: { items = { Item }, test = true? }
Achievements.SWEEP = 5 -- seconds between the safety-net state checks of every player

-- Catch flag readers (shell, warm, rite, slick: booleans; mode: string; peak: number 0..1): a feature
-- adds one that returns the flags of a granted prize, e.g. from the block it came from.
Achievements.catchFlags = {} :: { (Rewards.Prize) -> { [string]: any }? }

local paid: { [Player]: { string } } = {} -- "id:tier" completed this session (QA, engine tests)
local fixtures: { [Player]: boolean } = {} -- a Studio test fixture causes this player's events now
local pending: { [Player]: { Item } } = {} -- toast items of this frame
local sent: { [Player]: { number } } = {} -- items per toast payload sent this session (QA, engine tests)
local checkQueued: { [Player]: boolean } = {}
local grantedHooks: { (Player, { Item }) -> () } = {}

-- Listeners for completed tiers and found secrets (STY-01 redraws the beam and the pen decor). Also
-- called for quiet completions (a load), with the items that would have been toasted.
function Achievements.onGranted(callback: (Player, { Item }) -> ())
	table.insert(grantedHooks, callback)
end

-- Studio engine tests: while on, the player's payouts are logged "[achievements][test]" and their toast
-- carries `test` (the client shows none). Studio and the QA allowlist only; returns whether it was set.
function Achievements.fixtureForQA(player: Player, on: boolean): boolean
	if not RunService:IsStudio() or not QA.allowed(true, player.UserId) then
		return false
	end
	if on then
		fixtures[player] = true
	else
		fixtures[player] = nil
	end
	return true
end

local function zoneIndex(zone: string?): string
	local b = if zone then Biomes.byId[zone] else nil
	return if b then tostring(b.index) else "0"
end

local function flush(player: Player)
	local items = pending[player]
	pending[player] = nil
	if not items or #items == 0 or player.Parent ~= Players then
		return
	end
	Sync.reward(player, Achievements.NOTIFY, { items = items, test = fixtures[player] })
	local log = sent[player] or {}
	sent[player] = log
	table.insert(log, #items)
end

-- The toast payloads sent to a player this session: how many items each carried (QA, engine tests).
function Achievements.toasts(player: Player): { number }
	return table.clone(sent[player] or {})
end

-- Queues toast items; every completion of this frame goes out as one Notify.
local function announce(player: Player, items: { Item })
	if #items == 0 then
		return
	end
	local list = pending[player]
	if not list then
		list = {}
		pending[player] = list
		task.defer(flush, player)
	end
	for _, item in items do
		table.insert(list, item)
	end
end

local function notifyGranted(player: Player, items: { Item })
	if #items == 0 then
		return
	end
	for _, hook in grantedHooks do
		local ok, err = pcall(function()
			hook(player, items)
		end)
		if not ok then
			warn(`[achievements] grant hook failed for {player.Name}: {err}`)
		end
	end
end

local function remember(player: Player, key: string)
	local list = paid[player] or {}
	paid[player] = list
	table.insert(list, key)
end

-- Marks one saved tier done and grants its reward (one step, no yield). Returns its toast item, or nil
-- when the grant was refused (the mark undone, logged).
local function complete(player: Player, profile: any, c: AchievementLogic.Completion): Item?
	local ach, t = c.ach, c.tier
	local reward = ach.tiers[t].reward
	AchievementLogic.markDone(profile, ach, t, c.count)
	local granted: AchievementLogic.RewardView
	if reward.kind == "coins" then
		local coins = AchievementLogic.coins(ach)
		local ok, balance, credited = pcall(Wallet.add, player, coins, "Milestone", ach.id)
		if not ok or balance == nil then
			AchievementLogic.unmark(profile, ach, t)
			local why = if ok then "no balance" else tostring(balance)
			warn(`[achievements] pay failed for {player.Name} {ach.id} (+{coins}): {why}; it stays open`)
			return nil
		end
		granted = { kind = "coins", coins = credited }
		local tag = if fixtures[player] then "[achievements][test]" else "[achievements]"
		local zone = if AchievementLogic.zoneOpen(profile, ach.zone) then "open" else "LOCKED"
		print(`{tag} {player.Name} completed {ach.id} (+{credited}) zone {ach.zone} {zone}`)
	else
		local ok, view = pcall(AchievementLogic.applyReward, profile, ach, reward, os.time())
		if not ok then
			AchievementLogic.unmark(profile, ach, t)
			warn(`[achievements] grant failed for {player.Name} {ach.id} tier {t}: {view}; it stays open`)
			return nil
		end
		granted = view
	end
	if granted.kind == "boost" then
		Journal.log(
			player,
			"itemIn",
			{ type = granted.id, origin = "earned", n = 1, how = "achievement", ref = ach.id }
		)
	end
	Analytics.custom(player, "AchievementDone", t, { ach.id, ach.scope, zoneIndex(ach.zone) })
	remember(player, `{ach.id}:{t}`)
	return AchievementLogic.item(ach, t, granted)
end

local function finish(player: Player, items: { Item }, quiet: boolean)
	Sync.markDirty(player)
	if #items == 0 then
		return
	end
	notifyGranted(player, items)
	if not quiet then
		announce(player, items)
	else
		Sync.reward(player, Achievements.NOTIFY, { items = items, test = fixtures[player] }, true)
	end
	PlayerData.save(player)
end

-- A quiet load only buffers new grants while the client is joining.
function Achievements.check(player: Player, quiet: boolean?): { string }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	local due = AchievementLogic.due(profile)
	if #due == 0 then
		return {}
	end
	local items: { Item } = {}
	local ids: { string } = {}
	for _, c in due do
		local item = complete(player, profile, c)
		if item then
			table.insert(items, item)
			table.insert(ids, c.ach.id)
		end
	end
	finish(player, items, quiet == true)
	return ids
end

-- One deferred state check per player (several events in a frame share it).
local function queueCheck(player: Player)
	if checkQueued[player] then
		return
	end
	checkQueued[player] = true
	task.defer(function()
		checkQueued[player] = nil
		if player.Parent == Players then
			Achievements.check(player)
		end
	end)
end

-- The catch event of a granted prize.
function Achievements.catchEvent(prize: Rewards.Prize): AchievementLogic.Event
	local record = prize.record
	local e: AchievementLogic.Event = {
		kind = "catch",
		zone = prize.biome,
		sp = prize.roll.sp,
		rarity = prize.roll.rarity,
		cls = prize.roll.cls,
		grade = if type(record) == "table" and type(record.sk) == "number" then record.sk else prize.roll.sk,
		variant = if type(record) == "table" and type(record.va) == "string" then record.va else prize.roll.va,
		night = SpeciesConditions.live().night,
	}
	for _, reader in Achievements.catchFlags do
		local ok, flags = pcall(reader, prize)
		if ok and type(flags) == "table" then
			e.shell = if flags.shell == true then true else e.shell
			e.warm = if flags.warm == true then true else e.warm
			e.rite = if flags.rite == true then true else e.rite
			e.slick = if flags.slick == true then true else e.slick
			if type(flags.mode) == "string" and AchievementsConfig.MODES[flags.mode] then
				e.mode = flags.mode
			end
			if type(flags.peak) == "number" and flags.peak == flags.peak then
				e.peak = math.clamp(flags.peak, 0, 1)
			end
		end
	end
	return e
end

-- Applies one server event; completes, grants and announces each tier it completes, then checks the
-- state tiers. Returns the completed row ids. Server code only (no remote reaches it).
function Achievements.record(player: Player, event: AchievementLogic.Event): { string }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	local completing, changed = AchievementLogic.collect(profile, event)
	local ids: { string } = {}
	local items: { Item } = {}
	for _, c in completing do
		local item = complete(player, profile, c)
		if item then
			table.insert(items, item)
			table.insert(ids, c.ach.id)
		end
	end
	if changed then
		finish(player, items, false)
	end
	queueCheck(player)
	return ids
end

-- Title tiers (rev 111, R23): a granted title is its general row's tier, done. Secret titles (Lantern
-- Keeper, Star Reader) are their secret's reward: the secret's own toast and AchievementDone cover them.
local function onTitles(player: Player, ids: { string }, quiet: boolean)
	local items: { Item } = {}
	for _, id in ids do
		local ach, t = AchievementLogic.titleTier(id)
		if ach and t then
			Analytics.custom(player, "AchievementDone", t, { ach.id, ach.scope, "0" })
			remember(player, `{ach.id}:{t}`)
			local title = TitlesConfig.byId[id]
			table.insert(
				items,
				AchievementLogic.item(ach, t, { kind = "title", id = id, name = if title then title.name else id })
			)
		end
	end
	notifyGranted(player, items)
	if not quiet then
		announce(player, items)
	elseif #items > 0 then
		Sync.reward(player, Achievements.NOTIFY, { items = items, test = fixtures[player] }, true)
	end
end

-- Secrets (SEC-01 calls these; no remote) ---------------------------------------------------------------

local function secretsLive(): boolean
	return AchievementsConfig.MECHANICS.secrets == true
end

local function findSecret(player: Player, id: string, force: boolean): boolean
	local s = Secrets.byId[id]
	local profile = PlayerData.get(player)
	if not s or not profile or (not force and (not s.built or not secretsLive())) then
		return false
	end
	if AchievementLogic.isDone(profile, id) then
		return false
	end
	local reward = s.reward
	if not reward then
		-- (owner 2026-12-09: a secret removed with its place and its reward; it stays unfound)
		return false
	end
	local a = AchievementLogic.data(profile)
	a.done[id] = 1
	a.steps[id] = nil
	local granted: AchievementLogic.RewardView
	if reward.kind == "title" then
		granted = AchievementLogic.rewardView(nil, reward, profile)
	else
		local ok, view = pcall(AchievementLogic.applyReward, profile, nil, reward, os.time())
		if not ok then
			a.done[id] = nil
			warn(`[achievements] secret grant failed for {player.Name} {id}: {view}; it stays unfound`)
			return false
		end
		granted = view
	end
	if granted.kind == "boost" then
		Journal.log(player, "itemIn", { type = granted.id, origin = "earned", n = 1, how = "achievement", ref = id })
	end
	Analytics.custom(player, "AchievementDone", 1, { id, "secret", "0" })
	remember(player, `{id}:1`)
	print(`[achievements] {player.Name} found {id}`)
	local item: Item = { tier = 1, scope = "secret", name = s.name, reward = granted }
	finish(player, { item }, false)
	-- the secret's title and the secrets-found titles (Wanderer, Secret Keeper) after the mark
	Titles.check(player, { kind = "secret", id = id })
	return true
end

-- A secret found (SEC-01 decided the find on the server). Marks it once, grants its reward once, fires
-- AchievementDone and shows one toast. Returns whether it was found now.
function Achievements.secretFound(player: Player, id: string): boolean
	return findSecret(player, id, false)
end

-- Step `step` (1-based) of chain secret `id` done, in order: the next step advances (SecretStep once
-- per step), the last finds the secret. A repeated, skipped or unknown step changes nothing (false).
function Achievements.secretStep(player: Player, id: string, step: number): boolean
	local s = Secrets.byId[id]
	local profile = PlayerData.get(player)
	if not s or not s.steps or not s.built or not secretsLive() or not profile then
		return false
	end
	if AchievementLogic.isDone(profile, id) then
		return false
	end
	local a = AchievementLogic.data(profile)
	local have = if type(a.steps[id]) == "number" then a.steps[id] else 0
	if step ~= have + 1 then
		return false
	end
	Analytics.custom(player, "SecretStep", step, { id })
	if step >= s.steps then
		return findSecret(player, id, false)
	end
	a.steps[id] = step
	Sync.markDirty(player)
	return true
end

-- Read helpers -------------------------------------------------------------------------------------------

-- What the client sees (state `achievements`).
function Achievements.view(player: Player): AchievementLogic.View?
	local profile = PlayerData.get(player)
	return if profile then AchievementLogic.view(profile, nil, Secrets.list) else nil
end

-- "id:tier" completed this session (QA, engine tests).
function Achievements.paid(player: Player): { string }
	return table.clone(paid[player] or {})
end

local function styleSnapshot(player: Player, profile: any)
	local s = StyleLogic.snapshot(profile)
	local t = TitleLogic.equipped(profile)
	Analytics.custom(
		player,
		"StyleSnapshot",
		1,
		{ if s.beam ~= "" then s.beam else "heater", tostring(StyleLogic.shownCount(profile)), if t then t.id else "" }
	)
end

function Achievements.start()
	Titles.announceVia(function() end) -- the achievement toast announces titles (onTitles)
	Titles.onGranted(onTitles)
	Rewards.onGranted(function(prize)
		Achievements.record(prize.owner, Achievements.catchEvent(prize))
	end)
	Pets.onGranted(function(player, record)
		if type(record) ~= "table" or record.bd == true then
			return
		end
		if record.src == "evolve" then
			Achievements.record(player, { kind = "evolve", stars = record.stars })
		else
			queueCheck(player) -- species found (trades, other grants)
		end
	end)
	Exhibit.onPublished(queueCheck) -- pets on show
	Upgrades.onBought(function(player)
		queueCheck(player) -- follow slots, research level
	end)
	PlayerData.onLoaded(function(player, profile)
		-- quiet on every load; the first after the version 4 step is the one-time backfill (§5)
		Achievements.check(player, true)
		local a = AchievementLogic.data(profile)
		if a.backfilled ~= true then
			a.backfilled = true
			print(`[achievements] {player.Name} backfill ran`)
		end
	end)
	PlayerData.onReleasing(function(player, profile)
		pcall(styleSnapshot, player, profile)
	end)
	Sync.addProvider(function(player, state)
		local profile = PlayerData.get(player)
		if not profile then
			return
		end
		state.achievements = AchievementLogic.view(profile, nil, Secrets.list)
		state.style = StyleLogic.snapshot(profile)
	end)
	Players.PlayerRemoving:Connect(function(player)
		paid[player] = nil
		fixtures[player] = nil
		pending[player] = nil
		checkQueued[player] = nil
		sent[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Achievements.SWEEP)
			for _, player in Players:GetPlayers() do
				if PlayerData.get(player) then
					local ok, err = pcall(Achievements.check, player)
					if not ok then
						warn(`[achievements] sweep failed for {player.Name}: {err}`)
					end
				end
			end
		end
	end)

	-- QA (Studio + allowlist)
	local function qaPlayer(userId: unknown): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"ach",
		"ach(userId) achievements done, counts, steps, open ids, paid this session, style (ACH-01)",
		function(userId)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return nil
			end
			local a = AchievementLogic.data(profile)
			local open = {}
			for _, ach in AchievementsConfig.list do
				if AchievementLogic.open(profile, ach) then
					table.insert(open, ach.id)
				end
			end
			return {
				done = table.clone(a.done),
				counts = table.clone(a.counts),
				steps = table.clone(a.steps),
				backfilled = a.backfilled == true,
				open = open,
				paid = Achievements.paid(p),
				style = StyleLogic.snapshot(profile),
			}
		end
	)
	QA.register(
		"achGrant",
		"achGrant(userId, id, tier?) complete a saved tier through the live path (QA profile, Studio only)",
		function(userId, id, tier)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			local ach = if type(id) == "string" then AchievementsConfig.byId[id] else nil
			if not p or not profile or not ach then
				return nil
			end
			local t = if type(tier) == "number" then math.clamp(math.floor(tier), 1, #ach.tiers) else 1
			if ach.tiers[t].rule.kind == "title" or AchievementLogic.tierDone(profile, ach, t) then
				return nil
			end
			PlayerData.markQA(p)
			local item = complete(p, profile, { ach = ach, tier = t })
			finish(p, if item then { item } else {}, false)
			return item
		end
	)
	QA.register(
		"secret",
		"secret(userId, id) find a secret, built or not (QA profile, Studio only)",
		function(userId, id)
			local p = qaPlayer(userId)
			if not p or type(id) ~= "string" then
				return false
			end
			PlayerData.markQA(p)
			return findSecret(p, id, true)
		end
	)
	QA.register(
		"achReset",
		"achReset(userId) clear the player's achievements and style (QA profile, Studio only)",
		function(userId)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return false
			end
			PlayerData.markQA(p)
			profile.achievements = { done = {}, counts = {}, steps = {}, backfilled = true }
			profile.style = StyleLogic.empty()
			paid[p] = nil
			Sync.markDirty(p)
			return true
		end
	)
end

return Achievements
