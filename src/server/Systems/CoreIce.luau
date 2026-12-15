--!strict
-- Core Ice shared event (GAME_SPEC R12, §4 CoreIce, R35 Core Ice, §8 HUD chip; spec rev 93; COR-01;
-- spec rev 147, COR-02).
--
-- Every 15 min (the first 5 min after the server starts; rev 156, was 7 and 2) a Core Ice block appears in
-- the hub crater:
-- lobby seam styles, no heat requirement (each tracer needs at most their own Heat, Ice.needFor), no
-- pet inside and no reserver. Any number of players trace it at once through the usual TraceBegin /
-- TraceUpdate (Systems/Ice: every tracer has its own cursor on the shared melt, a line another player
-- advanced in the last 2 s melts nothing for them; one line each at a time). Unclaimed for 3 min (no
-- progress by anyone) it fades. At most one Legendary-or-rarer reward per event; the lobby's rest
-- clocks (R35, RAR-01) plug in through CoreIce.setLobbyRest.
--
-- Rev 147 (COR-02; owner: "Core Ice лишити, але поправити", keep it but fix it):
-- * Announcement: LEAD (20 s) before the rise the Workspace attribute CoreIceSoon holds the server time
--   of the rise; every client shows one "Core Ice rising" toast, the chip reads "Soon" and the crater
--   glows and cracks (Controllers/CoThawController, Effects/CoreIceFx).
-- * Solo start. Only substantial recent work raises the block's strength. First melt starts a
--   fixed five-minute clock. The 180-second idle fade applies only before any progress.
-- * Shared progress: CoreIceProgress (0..1, the block's melt, at most PROGRESS_RATE times a second,
--   never down) and CoreIcePhase (the layer being melted, 1..3) for the court ring, the chip's fill
--   bar, the phase bursts and the Heat Tower's coil glow.
-- * Reward: every contributor (a closed line or half a fair share, n = the players still here who
--   melted; CoThawLogic.shareContributor) gets the rev 93 Coins x clamp(share x n, 0.5, 1.5), the same
--   Titan-table pet roll (one Legendary-or-rarer per event, the lobby rests), the Core Ice titles'
--   counter (stats.coresJoined) and Core Warmth (x1.2 melt for 5 min, Systems/Perks, session only).
-- * CoreIceEnd (analytics) once per event: seconds from the rise, the participants at the end and the
--   outcome (cracked / faded).
--
-- Spec rev 156 (owner 2026-12-09, the Core Ice rebalance):
-- * Reference pace: every tracer melts at the canon's seconds per spot (Systems/Ice beginShared,
--   EventIceLogic.tracerPace), so the work each participant faces is scaled by their own R14 rate and
--   everyone spends about 75 x n^-0.15 s of beam whatever their Heat; a zone 8 kit no longer blitzes it.
-- * Reward pet: CoreIceLogic.roll (Uncommon 52 %, Rare 37 %, Epic 10.5 %, Legendary 0.5 %, nothing
--   rarer), species from the best zone; the one-Legendary rule and the lobby rests hold.
-- * Per-account cooldown: a contributor whose profile `coreIce.rise` (the os.time() of their last
--   rewarded event's rise) is under CoreIceLogic.COOLDOWN before this rise may help but gets nothing:
--   no pet, Coins, Warmth or title count. One "coreIceRest" toast when they start tracing; analytics
--   CoreIceRested. A reward stamps this rise into the profile (it saves with the reward).
-- * Studio batch B1 F1: a reward needs a trace begun on this event's block and own melt
--   (EventIceLogic.contributor); in Studio every worker's share.work is printed at the reward.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local TraceLogic = require(ReplicatedStorage.Shared.Logic.TraceLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
local CoThawLogic = require(ReplicatedStorage.Shared.Logic.CoThawLogic)
local CoreIceLogic = require(ReplicatedStorage.Shared.Logic.CoreIceLogic)
local EventIceLogic = require(ReplicatedStorage.Shared.Logic.EventIceLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Ice = require(script.Parent.Ice)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local Rewards = require(script.Parent.Rewards)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local Titles = require(script.Parent.Titles)
local QA = require(script.Parent.QA)

local CoreIce = {}

CoreIce.SPAWN_KEY = "core#lobby"
CoreIce.FLOOR = 0.7 -- studs: the crater's ice sheet top over HubLayout.CORE_CENTER (world/Hub)
CoreIce.NOTIFY = "coreIce" -- Notify kind: { coins, full, cores, title, goal } to a rewarded contributor
CoreIce.NOTIFY_REST = "coreIceRest" -- rev 156: Notify kind {} to a tracer on the cooldown (one toast)
CoreIce.SKU = "reward"

-- R35 (RAR-01, Systems/RareRest.lobbyRest, set by the server init): the lobby's rest clocks.
-- `resting()` is the set of Legendary-or-rarer tier ids resting now (a contributor's Titan-table roll
-- falls to the table's open tiers, R35 Core Ice); `spawned(rarity)` starts the lobby's rests after a rare
-- reward. Nil: only the one-rare-per-event rule applies.
export type LobbyRest = { resting: () -> { [string]: boolean }, spawned: (rarity: string) -> () }
local lobbyRest: LobbyRest? = nil
function CoreIce.setLobbyRest(hook: LobbyRest?)
	lobbyRest = hook
end

-- What the live event is set for (rev 147): the initial group size, the strength now, the layout's own
-- work at the reference rate, the phase and the bursts seen (QA, engine specs).
export type Strength = {
	n0: number, -- initial difficulty (solo unless QA override)
	n: number, -- the strength's n now (recent effective workers)
	lines: number, -- lines per layer
	dwell: number, -- the layout's melt at the reference rate (player-seconds), EventIceLogic.dwell
	factor: number, -- the block's melt factor now (Ice.setThawFactor)
	phase: number, -- the layer being melted (1..3)
	bursts: { { layer: number, n: number, factor: number } },
}

local live: Ice.Block? = nil
local risenAt = 0 -- server time (Workspace:GetServerTimeNow) the live one appeared
local riseOs = 0 -- rev 156: os.time() the live one appeared (the cooldown's clock, stamped in profiles)
local lastSpawn: number? = nil -- seconds after start the last one appeared
local startedAt = os.clock()
local soonFor: number? = nil -- the clock time of the rise the announcement is running for
local strength: Strength? = nil
local shownProgress = 0 -- the last CoreIceProgress (never goes down while live)
local joined: { [Player]: boolean } = {} -- players who traced the live one (CoreIceJoined once each)
local rates: { [Player]: number } = {} -- rev 156: each tracer's own R14 rate the reference pace divides out
local restTold: { [Player]: boolean } = {} -- rev 156: the cooldown toast, once per event
local rng = Random.new()
local sparkRng = Random.new()
-- the last event's rewards (QA `coreIce` state, engine specs): player -> { coins, rarity }
export type Reward = { coins: number, rarity: string, pet: boolean, share: number, n: number, rested: boolean }
local lastRewards: { [Player]: Reward } = {}
-- the last event's end (QA, engine specs): CoreIceEnd's numbers
local lastEnd: { seconds: number, participants: number, outcome: string }? = nil

local function clock(): number
	return os.clock() - startedAt
end

local function publish()
	local block = live
	local isLive = block ~= nil and not block.cracked
	if not isLive then
		Workspace:SetAttribute("CoreIceParticipants", 0)
	end
	Workspace:SetAttribute("CoreIceLive", isLive)
	local wait = math.max(0, CoreIceLogic.nextAt(lastSpawn) - clock())
	Workspace:SetAttribute("CoreIceNext", Workspace:GetServerTimeNow() + wait)
	-- rev 147: the announcement holds the rise's server time; the shared progress and the phase show
	-- only while one stands
	local soon = soonFor
	Workspace:SetAttribute(
		"CoreIceSoon",
		if soon and not isLive then Workspace:GetServerTimeNow() + math.max(0, soon - clock()) else nil
	)
	local st = strength
	Workspace:SetAttribute("CoreIcePhase", if isLive and st then st.phase else nil)
	if not isLive then
		Workspace:SetAttribute("CoreIceProgress", nil)
	end
end

local function isPlayer(who: any): boolean
	return typeof(who) == "Instance" and who:IsA("Player")
end

local function present(who: any): boolean
	return isPlayer(who) and (who :: Player).Parent == Players
end

-- CoreIceEnd (§12 rev 147): once per event, from one player in the server (the event has no owner).
local function logEnd(block: Ice.Block, outcome: string)
	local share = block.share
	local n = if share then CoThawLogic.participants(share, present) else 0
	local seconds = math.max(0, Workspace:GetServerTimeNow() - risenAt)
	lastEnd = { seconds = seconds, participants = n, outcome = outcome }
	local someone = Players:GetPlayers()[1]
	if someone then
		Analytics.custom(someone, "CoreIceEnd", math.floor(seconds + 0.5), { tostring(n), outcome })
	end
end

-- A reward roll in `zone` (R35: the contributor's best unlocked zone; rev 156: the Core Ice table,
-- CoreIceLogic.roll, was the Titan table), night and Aurora species under their conditions like a zone
-- spawn (never leaving the table: CoreIceLogic.closed), with its Spark grade (R26: Core prizes roll one
-- too). `resting` (R35, the lobby's clocks): a draw on those tiers falls to the open tiers.
local function rewardRoll(zone: string, resting: { [string]: boolean }?): IceLogic.Roll
	local closed = CoreIceLogic.closed(resting)
	local ok, roll = pcall(function(): IceLogic.Roll
		local r = CoreIceLogic.roll(zone, rng, resting)
		return SpeciesConditions.apply(r, zone, CoreIceLogic.ROLL_CLASS, rng, SpeciesConditions.live(), closed)
	end)
	local out: IceLogic.Roll = if ok then roll else CoreIceLogic.roll(Biomes.starter.id, rng, resting)
	out = table.clone(out)
	out.sk = SparkLogic.roll(sparkRng)
	return out
end

-- Rev 156: the player's Core Ice stamp (the profile's `coreIce` table, made when a save lacks it).
local function stampOf(profile: any): { rise: number }
	local c = profile.coreIce
	if type(c) ~= "table" then
		c = { rise = 0 }
		profile.coreIce = c
	end
	return c
end

-- Studio batch B1 F1 (Studio only, debug): every worker's share.work at the reward, so a reward is traced
-- to the reports that earned it.
local function logWork(block: Ice.Block, share: CoThawLogic.Share, n: number)
	if not RunService:IsStudio() then
		return
	end
	for who, w in share.work do
		if isPlayer(who) then
			local p = who :: Player
			print(
				string.format(
					"[coreIce] %s work %s: began %s, reports %d, lines %d, length %.3f, share %.4f, contributor %s, present %s, rate %.2f",
					block.id,
					p.Name,
					tostring(joined[p] == true),
					CoThawLogic.reportsOf(share, p),
					w.lines,
					w.length,
					CoThawLogic.shareOf(share, p),
					tostring(CoThawLogic.shareContributor(share, p, n)),
					tostring(present(p)),
					rates[p] or 0
				)
			)
		end
	end
	-- a tracer who began but has no work (it melted nothing of its own): no share, no reward
	for p in joined do
		if share.work[p] == nil then
			print(`[coreIce] {block.id} work {p.Name}: began true, no work, contributor false`)
		end
	end
end

local function refreshStrength(block: Ice.Block, now: number)
	local st = strength
	if not st then
		return
	end
	local n = Ice.eventWorkers(block, st.dwell / st.factor, now)
	if n and n ~= st.n then
		st.n = n
		st.factor = CoreIceLogic.factor(st.dwell, n)
		Ice.setThawFactor(block, st.factor)
	end
end

-- Report a phase change independently of contributor sampling.
local function onProgress(block: Ice.Block)
	local st = strength
	local m = block.melt
	local share = block.share
	if block ~= live or not st or not m or not share or block.cracked then
		return
	end
	Ice.startEventClock(block, CoreIceLogic.THAW_LIMIT)
	while st.phase < m.layer and st.phase < #m.layers do
		local burst = st.phase
		st.phase += 1
		local n = st.n
		table.insert(st.bursts, { layer = burst, n = n, factor = st.factor })
		Workspace:SetAttribute("CoreIcePhase", st.phase)
		print(`[coreIce] {block.id} layer {burst} burst: n {n}, factor {string.format("%.3f", st.factor)}`)
	end
end

-- Spawns the Core Ice block now (R12) in the hub crater (`at`: elsewhere, for the engine specs; the
-- centre of its bottom face). `n`: the players it is set for (engine specs; defaults to solo).
-- nil while one still stands.
function CoreIce.spawn(at: CFrame?, n: number?): Ice.Block?
	local current = live
	if current and not current.cracked and Ice.get(current.id) == current then
		return nil
	end
	local starter = Biomes.starter.id
	-- a stand-in roll only fills the block record; the block shows no pet and grants none (rewards are
	-- rolled per contributor)
	-- (rollClass also returns the tier a rest moved; only the roll is kept)
	local okRoll, roll = pcall(function(): IceLogic.Roll
		return (IceLogic.rollClass(starter, CoreIceLogic.CLASS, rng, os.time()))
	end)
	if not okRoll then
		roll = (IceLogic.rollClass(starter, "large", rng, os.time()))
	end
	local stand = table.clone(roll :: IceLogic.Roll)
	stand.cls = CoreIceLogic.CLASS
	local cf = at or CFrame.new(HubLayout.CORE_CENTER + Vector3.new(0, CoreIce.FLOOR, 0))
	local block = Ice.spawnBlock(starter, "core", stand, cf, CoreIce.SPAWN_KEY, nil)
	-- rev 147: a cube, so every side face holds the same lines at the scale (1, 1) the lobby's layout
	-- metric is made for (Config/Trace SEAM_METRIC.lobby)
	local edge = CoreIceLogic.SIZE
	block.part.Size = Vector3.new(edge, edge, edge)
	block.part.CFrame = cf * CFrame.new(0, edge / 2, 0)
	-- Solo start in production. An explicit size is for controlled QA probes only.
	local count = EventIceLogic.players(n or 1)
	local plan = CoreIceLogic.plan(count)
	-- the lobby's lines; no heat requirement; no pet and no rarity on show
	block.biome = CoreIceLogic.LOBBY
	block.heat = 0
	block.roll = table.clone(block.roll)
	block.roll.rarity = CoreIceLogic.RARITY
	block.layout = IceLogic.layout(CoreIceLogic.RARITY, block.seed, block.cls, CoreIceLogic.LOBBY, plan.counts)
	block.part:SetAttribute("Biome", CoreIceLogic.LOBBY)
	block.part:SetAttribute("Rarity", CoreIceLogic.RARITY)
	block.part:SetAttribute("Heat", 0)
	block.part:SetAttribute("Species", "")
	block.part:SetAttribute("Spark", nil)
	block.part:SetAttribute("LineCounts", IceLogic.countsAttribute(plan.counts))
	Ice.openShared(block, CoreIceLogic.FADE)
	-- the strength's work (75 x n^0.85 player-seconds) through the melt factor
	local thaw = block.thaw
	local dwell = if thaw then EventIceLogic.dwell(thaw) else plan.work
	local factor = CoreIceLogic.factor(dwell, count)
	Ice.setThawFactor(block, factor)
	strength = {
		n0 = count,
		n = count,
		lines = plan.lines,
		dwell = dwell,
		factor = factor,
		phase = 1,
		bursts = {},
	}
	live = block
	risenAt = Workspace:GetServerTimeNow()
	riseOs = os.time()
	lastSpawn = clock()
	soonFor = nil
	shownProgress = 0
	Workspace:SetAttribute("CoreIceProgress", 0)
	table.clear(joined)
	table.clear(rates)
	table.clear(restTold)
	publish()
	print(`[coreIce] spawned {block.id}: n {count}, {plan.lines} lines x 3, factor {string.format("%.3f", factor)}`)
	return block
end

-- Pays every contributor of a cracked Core Ice block once (R12, §4 CoreIce, R35; rev 147 (e), (f)).
-- Returns the players rewarded, in the order their pets were rolled (rev 156: without the ones on the
-- cooldown, who get nothing).
function CoreIce.reward(block: Ice.Block): { Player }
	local share = block.share
	local list: { Player } = {}
	-- rev 156: only the live event pays (its rise is the cooldown's clock; a test's own core block pays
	-- nobody)
	if not share or block ~= live then
		return list
	end
	local n = CoThawLogic.participants(share, present)
	logWork(block, share, n)
	for _, who in CoThawLogic.workers(share) do
		if present(who) then
			local p = who :: Player
			-- rev 156 (Studio batch B1 F1): only a player who began a trace on this event's block, with its
			-- own melt (EventIceLogic.contributor); work without a begin is a fault, logged
			if CoThawLogic.shareContributor(share, p, n) then
				if joined[p] then
					table.insert(list, p)
				else
					warn(`[coreIce] {block.id}: {p.Name} has work but began no trace; no reward`)
				end
			end
		end
	end
	table.sort(list, function(a: Player, b: Player): boolean
		return a.UserId < b.UserId
	end)
	local order = CoreIceLogic.shuffle(list, rng)
	local paid: { Player } = {}
	local rareGiven = false
	table.clear(lastRewards)
	for _, p in order do
		local profile = PlayerData.get(p)
		if not profile then
			continue
		end
		local mine = CoThawLogic.shareOf(share, p)
		-- rev 156: the per-account cooldown (one reward per 15 min of event clock, across servers)
		local stamp = stampOf(profile)
		if not CoreIceLogic.ready(stamp.rise, riseOs) then
			Analytics.custom(p, "CoreIceRested", CoreIceLogic.restLeft(stamp.rise, riseOs))
			if not restTold[p] then
				restTold[p] = true
				Net.event("Notify"):FireClient(p, CoreIce.NOTIFY_REST, {})
			end
			lastRewards[p] = { coins = 0, rarity = "", pet = false, share = mine, n = n, rested = true }
			continue
		end
		stamp.rise = riseOs
		local zone = CoreIceLogic.bestZone(profile.zones)
		local rest = lobbyRest
		-- R35: the lobby's resting tiers weigh 0 in the roll; after this event's rare reward every rare
		-- draw is drawn again (CoreIceLogic.pick)
		local resting = if rest then rest.resting() else nil
		local roll, rare = CoreIceLogic.pick(function(): IceLogic.Roll
			return rewardRoll(zone, resting)
		end, function(r: IceLogic.Roll): string
			return r.rarity
		end, rareGiven)
		if rare then
			rareGiven = true
			if rest then
				rest.spawned(roll.rarity)
			end
		end
		-- rev 147 (e): the rev 93 amount x clamp(share x n, 0.5, 1.5)
		local perks = Perks.get(p)
		local amount = CoreIceLogic.coins(Exhibit.incomePerSecond(p), zone, EconomyLogic.coinMult(perks))
		local coins = CoreIceLogic.shareCoins(amount, mine, n)
		if coins > 0 then
			local _, credited = Wallet.add(p, coins, "CoreIce", CoreIce.SKU, block.id)
			coins = credited
		end
		-- the sleepy pet: no chase (R6), its own reveal card
		local gotPet = false
		if Pets.hasRoom(p) then
			local prize = Rewards.create(p, roll, "core")
			prize.biome = zone
			prize.blockId = block.id
			local ok, _reason, outcome = Rewards.release(prize, "instant")
			if ok and outcome and outcome.record then
				gotPet = true
				Net.event("BlockCracked"):FireClient(
					p,
					block.id,
					outcome.record,
					outcome.coins or 0,
					outcome.isNew == true,
					Rewards.reveal(outcome)
				)
			else
				Rewards.discard(prize, "collection full")
			end
		end
		profile.stats.coresJoined += 1
		-- rev 147 (f): Core Warmth from now (refreshed, never stacked; session only)
		Perks.setCoreWarmth(p, CoreIceLogic.warmthUntil(os.time()))
		Sync.markDirty(p)
		Analytics.custom(p, "CoreIceRewarded", Rarities.get(roll.rarity).tier, { roll.rarity, zone })
		Titles.check(p, { kind = "core" })
		-- the Core Ice titles' counter (owner 2026-12-08: "both"): the next title and its count
		local cores = profile.stats.coresJoined
		local title, goal = CoreIceLogic.nextTitle(cores)
		Net.event("Notify"):FireClient(p, CoreIce.NOTIFY, {
			coins = coins,
			full = not gotPet,
			cores = cores,
			title = title,
			goal = goal,
		})
		lastRewards[p] = { coins = coins, rarity = roll.rarity, pet = gotPet, share = mine, n = n, rested = false }
		table.insert(paid, p)
	end
	return paid
end

-- The live Core Ice block, or nil (QA, engine specs).
function CoreIce.live(): Ice.Block?
	return live
end

-- Rev 156: the os.time() of the live (or last) event's rise, the cooldown's clock (QA, engine specs).
function CoreIce.rise(): number
	return riseOs
end

-- The live event's strength (QA, engine specs), or nil.
function CoreIce.strength(): Strength?
	return strength
end

-- What each player got from the last event (QA, engine specs).
function CoreIce.lastRewards(): { [Player]: Reward }
	return table.clone(lastRewards)
end

-- The last event's CoreIceEnd numbers (QA, engine specs), or nil.
function CoreIce.lastEnd(): { seconds: number, participants: number, outcome: string }?
	return lastEnd
end

-- Rev 147: the shared progress (0..1, never down while live), at most PROGRESS_RATE times a second.
function CoreIce.publishProgress()
	local block = live
	local m = block and block.melt
	if not block or block.cracked or not m then
		return
	end
	local share = block.share
	local participants = if share then CoThawLogic.participants(share, present) else 0
	if Workspace:GetAttribute("CoreIceParticipants") ~= participants then
		Workspace:SetAttribute("CoreIceParticipants", participants)
	end
	local p = math.max(shownProgress, math.floor(TraceLogic.progress(m) * 1000) / 1000)
	if p ~= shownProgress then
		shownProgress = p
		Workspace:SetAttribute("CoreIceProgress", p)
	end
end

-- Starts the announcement now for a rise in `lead` seconds (QA; the clock does it LEAD before a rise).
function CoreIce.announce(lead: number?)
	local current = live
	if current and not current.cracked then
		return
	end
	local riseIn = math.max(0, lead or CoreIceLogic.LEAD)
	local riseAt = clock() + riseIn
	soonFor = riseAt
	-- the next rise is when the announcement says (QA may move it closer)
	lastSpawn = riseAt - CoreIceLogic.EVERY
	publish()
	print(`[coreIce] rising in {riseIn} s`)
end

local function ended(block: Ice.Block, outcome: string)
	logEnd(block, outcome)
	live = nil
	strength = nil
	publish()
	if outcome == "cracked" then
		-- the clients' ring and Tower coils show the crack (CoreIceLive false with progress 1); the next
		-- announcement or rise clears it
		Workspace:SetAttribute("CoreIceProgress", 1)
	end
end

-- One clock step (the 1 s loop; engine specs call it): a cracked or gone block ends the event, an
-- unclaimed one fades, the announcement starts LEAD before the rise and the next one appears on time.
function CoreIce.step()
	local block = live
	if block then
		if block.cracked or Ice.get(block.id) ~= block then
			if not block.cracked then
				ended(block, "faded")
			else
				live = nil
				strength = nil
				publish()
			end
		elseif Ice.expired(block) then
			print(`[coreIce] {block.id} timed out`)
			Ice.remove(block)
			ended(block, "faded")
		else
			refreshStrength(block, os.clock())
		end
	end
	if live == nil then
		local t = clock()
		if soonFor == nil and t >= CoreIceLogic.soonAt(lastSpawn) and t < CoreIceLogic.nextAt(lastSpawn) then
			soonFor = CoreIceLogic.nextAt(lastSpawn)
			publish()
		end
		if t >= CoreIceLogic.nextAt(lastSpawn) then
			CoreIce.spawn()
		end
	end
end

function CoreIce.start()
	startedAt = os.clock()
	Ice.onShareCracked(function(block: Ice.Block, _holder: Player?)
		if block.kind == "core" then
			Workspace:SetAttribute("CoreIceProgress", 1)
			CoreIce.reward(block)
			if live == block then
				ended(block, "cracked")
			end
		end
	end)
	Ice.onShareProgress(onProgress)
	Ice.onJoined(function(player: Player, block: Ice.Block)
		if block.kind == "core" and block == live and not joined[player] then
			joined[player] = true
			Analytics.custom(player, "CoreIceJoined", 1)
			-- rev 156: the rate the reference pace divides out (the QA log), and the cooldown toast now, so a
			-- tracer on it knows before it melts (one per event)
			local own = Ice.thawFor(player, block, 1)
			local canon = block.thaw
			if own and canon then
				rates[player] = EventIceLogic.rate(own, canon)
			end
			local profile = PlayerData.get(player)
			if profile and not CoreIceLogic.ready(stampOf(profile).rise, riseOs) and not restTold[player] then
				restTold[player] = true
				Net.event("Notify"):FireClient(player, CoreIce.NOTIFY_REST, {})
			end
		end
	end)
	-- rev 147 (f): the state sync carries Core Warmth's end for the boost chip (0: none)
	Sync.addProvider(function(player: Player, state: { [string]: any })
		state.coreWarmthUntil = Perks.coreWarmthUntil(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		joined[player] = nil
		lastRewards[player] = nil
		rates[player] = nil
		restTold[player] = nil
	end)
	publish()
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(function()
				CoreIce.step()
			end)
			if not ok then
				warn(`[coreIce] step failed: {err}`)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1 / CoreIceLogic.PROGRESS_RATE)
			local ok, err = pcall(function()
				CoreIce.publishProgress()
			end)
			if not ok then
				warn(`[coreIce] progress failed: {err}`)
			end
		end
	end)
	-- QA (Studio + allowlist through the QA remote): spawn one now (optionally set for n players),
	-- announce one, grant Core Warmth to a test player, or read the state
	QA.register(
		"coreIce",
		"coreIce('spawn' [n] | 'soon' [seconds] | 'warmth' [userId] | 'ready' [userId] | 'state') Core Ice now, its announcement, Core Warmth, clear a player's reward cooldown, or its state (COR-01, COR-02, rev 156)",
		function(cmd: any, arg: any): any
			if not RunService:IsStudio() then
				return nil
			end
			if cmd == "spawn" then
				local count = if type(arg) == "number" then math.clamp(math.floor(arg), 1, 16) else nil
				local b = CoreIce.spawn(nil, count)
				return if b then b.id else nil
			elseif cmd == "soon" then
				CoreIce.announce(if type(arg) == "number" then math.clamp(arg, 0, 60) else nil)
				return Workspace:GetAttribute("CoreIceSoon")
			elseif cmd == "warmth" then
				local p = if type(arg) == "number" then Players:GetPlayerByUserId(arg) else Players:GetPlayers()[1]
				if not p or not QA.allowed(true, p.UserId) then
					return nil
				end
				Perks.setCoreWarmth(p, CoreIceLogic.warmthUntil(os.time()))
				return Perks.coreWarmthUntil(p)
			elseif cmd == "ready" then
				-- rev 156: clear a test player's cooldown (the profile's coreIce.rise)
				local p = if type(arg) == "number" then Players:GetPlayerByUserId(arg) else Players:GetPlayers()[1]
				local profile = p and PlayerData.get(p)
				if not p or not profile or not QA.allowed(true, p.UserId) then
					return nil
				end
				stampOf(profile).rise = 0
				return 0
			end
			local b = live
			local work = {}
			local share = b and b.share
			local n = if share then CoThawLogic.participants(share, present) else 0
			if share then
				for who, w in share.work do
					if isPlayer(who) then
						work[(who :: Player).Name] = {
							lines = w.lines,
							length = w.length,
							reports = CoThawLogic.reportsOf(share, who),
							began = joined[who :: Player] == true,
							share = CoThawLogic.shareOf(share, who),
							contributor = CoThawLogic.shareContributor(share, who, n),
						}
					end
				end
			end
			local rewards = {}
			for p, r in lastRewards do
				rewards[p.Name] = r
			end
			-- rev 156: each player's cooldown stamp and whether this event (or the next rise) pays them
			local cooldown = {}
			local at = if b then riseOs else os.time()
			for _, p in Players:GetPlayers() do
				local profile = PlayerData.get(p)
				if profile then
					local rise = stampOf(profile).rise
					cooldown[p.Name] =
						{ rise = rise, ready = CoreIceLogic.ready(rise, at), left = CoreIceLogic.restLeft(rise, at) }
				end
			end
			local rateOf = {}
			for p, r in rates do
				rateOf[p.Name] = r
			end
			local st = strength
			return {
				live = if b then b.id else nil,
				next = Workspace:GetAttribute("CoreIceNext"),
				soon = Workspace:GetAttribute("CoreIceSoon"),
				progress = Workspace:GetAttribute("CoreIceProgress"),
				phase = Workspace:GetAttribute("CoreIcePhase"),
				lineCounts = if b then b.part:GetAttribute("LineCounts") else nil,
				strength = if st then table.clone(st) else nil,
				total = if share then share.total else 0,
				participants = n,
				work = work,
				rewards = rewards,
				lastEnd = lastEnd,
				rise = riseOs,
				cooldown = cooldown,
				rates = rateOf,
			}
		end
	)
end

return CoreIce
