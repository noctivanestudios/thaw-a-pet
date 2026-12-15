--!strict
-- The Great Ice (GAME_SPEC R47, §4 Great Ice, §12; spec rev 147, SCAR-06): the Heartwood's chapter-end
-- event. Rules in Logic/GreatIceLogic, numbers in Config/GreatIce.
--
-- * Clock (server memory, never replicated): occupied seconds count down while at least one player whose
--   Heartwood is open stands in it (ZoneLogic.partAt). The gap is min(120, 10 + Exp(50)) minutes, drawn
--   from this server's own Random when the clock starts and after every event. The same 1 Hz pass adds
--   each such player's presence (lost on leaving).
-- * Announcement, LEAD (45 s) before the rise: eligibility is fixed now (open, presence >= 600 s, under
--   the daily cap); the view's `soon` holds the rise's server time (the tree's announcement glow); every
--   player who can reach the Heartwood gets one Notify `greatIceSoon` (the toast).
-- * Rise: a SIZE-stud cube of the Core class in the court (HeartwoodLayout.COURT), a shared event block
--   (Systems/Ice kind "great", Ice.openShared: no reserver, no Heat need, a line held 2 s by whoever last
--   advanced it). Solo start. Only substantial recent work raises its strength. The first melt
--   starts a fixed ten-minute clock. Unclaimed blocks still sink after three minutes.
--   Spec rev 156 (owner answer 3, 2026-12-09): every tracer melts at the reference pace, as on Core Ice
--   (EventIceLogic.REFERENCE; Systems/Ice beginShared and startAttempt), so each participant spends about
--   165 x n^-0.1 s of beam whatever their kit and a zone 8 kit no longer blitzes it; Twin Beam still
--   applies per tracer (spec rev 157: the melt is Normal whatever the power mode, no-fail ice). Each
--   tracer's own R14 rate is kept for QA `state` (`rates`).
--   The view's `live`, `phase` (1..3) and `progress` (0..1, never down, at most 4 Hz) drive the client's
--   tree reactions and the court view (Controllers/GreatIceController).
-- * Spec rev 158 (owner 2026-12-09: no info about events from zones the player has not unlocked): the
--   view { live, soon, phase, progress } (was the Workspace attributes GreatIceLive, GreatIceSoon,
--   GreatIcePhase, GreatIceProgress, which every client got) goes as WorldFx `greatIce` only to players
--   who can reach the Heartwood (Logic/EventGate: the Scar unlocked and the Heartwood open), on each
--   change and, for a player who joins or opens the Heartwood mid-event, within the next 1 s step.
-- * End: cracked (every melter rewarded once), or sunk after three minutes untouched,
--   or MAX_LIVE (10 min) after the first melt. A new gap starts either way; GreatIceEnd is logged once.
-- * Reward (GreatIceLogic.outcome): a full reward (eligible, still under the cap, a contributor) is a
--   sleepy Legendary-or-rarer Radiant pet (the R6 grant with its reveal card, src "great") and the full
--   Coins; it counts toward the daily cap when the pet is granted (a full collection gets the Coins and a
--   toast and keeps the day's count). Any other melter gets half the Coins; a watcher or a leaver nothing
--   (their melt stays in the total). R35 exempt: no rest is checked or started.
-- * No remote: the clients only trace through the usual TraceBegin / TraceUpdate (Systems/Ice); nothing
--   they send names a reward, a share or the clock.
-- * QA (Studio + allowlist): greatIce('now' [lead] | 'spawn' [n] | 'presence' userId s | 'cap' userId n |
--   'reset' userId | 'sink' | 'state').

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local GreatIceConfig = require(ReplicatedStorage.Shared.Config.GreatIce)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local TraceLogic = require(ReplicatedStorage.Shared.Logic.TraceLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
local CoThawLogic = require(ReplicatedStorage.Shared.Logic.CoThawLogic)
local EventIceLogic = require(ReplicatedStorage.Shared.Logic.EventIceLogic)
local EventGate = require(ReplicatedStorage.Shared.Logic.EventGate)
local GreatIceLogic = require(ReplicatedStorage.Shared.Logic.GreatIceLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Ice = require(script.Parent.Ice)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local Rewards = require(script.Parent.Rewards)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local QA = require(script.Parent.QA)

local GreatIce = {}

local C = GreatIceConfig

-- What the live event is set for (QA, engine specs): as Systems/CoreIce's Strength.
export type Strength = {
	n0: number, -- initial difficulty (solo unless QA override)
	eligibleIn: number, -- the eligible players in the Heartwood at the rise (GreatIceRise's value)
	n: number, -- the strength's n now (recent effective workers)
	lines: number,
	dwell: number,
	factor: number,
	phase: number,
	bursts: { { layer: number, n: number, factor: number } },
}

export type Reward = {
	kind: string, -- "full" | "coins"
	reason: string, -- "ok" | "presence" | "cap" | "share"
	coins: number,
	pet: boolean,
	rarity: string?,
	species: string?,
	share: number,
	n: number,
}

export type EndInfo = { seconds: number, participants: number, phases: number, outcome: string }

local rng = Random.new() -- the gaps (R47: the server's own stream)
local rollRng = Random.new() -- the reward rolls
local sparkRng = Random.new() -- Spark grades (R26: their own stream)

local state = "wait" -- "wait" | "soon" | "live"
local left = 0 -- occupied seconds until the next announcement (server memory only)
local riseAt = 0 -- os.clock() of the announced rise
local live: Ice.Block? = nil
local strength: Strength? = nil
local risenAt = 0 -- server time it rose
local shownProgress = 0
local lastStep = os.clock()
local presence: { [Player]: number } = {} -- seconds in this server's Heartwood (open), lost on leaving
local eligible: { [Player]: boolean } = {} -- fixed at the announcement, cleared at the end
local toasted: { Player } = {} -- who got the last announcement's toast (engine specs)
local rewarded: { [string]: boolean } = {} -- block ids already paid (the crack hook runs once; a guard)
local lastRewards: { [Player]: Reward } = {}
local lastEnd: EndInfo? = nil
local rates: { [Player]: number } = {} -- rev 156: each tracer's own R14 rate the reference pace divides out (QA)

-- Spec rev 158: what the clients of players who can reach the Heartwood are told (WorldFx C.FX). Fields:
-- live (true while a block stands), soon (the announced rise's server time), phase (1..3), progress (0..1).
export type View = { live: boolean?, soon: number?, phase: number?, progress: number? }
local view: View = {}
local viewVersion = 0
local sentVersion: { [Player]: number } = {}
local pushQueued = false
local viewListeners: { (string, any) -> () } = {}

-- Whether a player may hear of the Great Ice (EventGate: the Scar unlocked and the Heartwood open).
local function reaches(p: Player): boolean
	return EventGate.sees(PlayerData.get(p), nil, EventGate.INNER)
end

-- Sends the view to every player who may hear of it and has not had this version yet.
local function pushView()
	pushQueued = false
	for _, p in Players:GetPlayers() do
		if sentVersion[p] ~= viewVersion and reaches(p) then
			sentVersion[p] = viewVersion
			Net.event("WorldFx"):FireClient(p, C.FX, table.clone(view))
		end
	end
end

-- Sets one field of the view; the send is deferred, so several fields set together go as one.
local function put(name: string, value: any)
	local v = view :: any
	if v[name] == value then
		return
	end
	v[name] = value
	viewVersion += 1
	for _, fn in viewListeners do
		task.spawn(fn, name, value)
	end
	if not pushQueued then
		pushQueued = true
		task.defer(pushView)
	end
end

local function isPlayer(who: any): boolean
	return typeof(who) == "Instance" and who:IsA("Player")
end

local function present(who: any): boolean
	return isPlayer(who) and (who :: Player).Parent == Players
end

local function rootOf(p: Player): BasePart?
	local character = p.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Where a player stands for the clock and the presence: in the Heartwood (its part), and open for them.
local function spotOf(p: Player): GreatIceLogic.Spot
	local root = rootOf(p)
	local profile = PlayerData.get(p)
	return {
		inside = root ~= nil and ZoneLogic.partAt(root.Position) == C.AREA,
		open = GreatIceLogic.open(profile),
	}
end

local function newGap()
	left = GreatIceLogic.draw(rng)
end

local function publish()
	local block = live
	local isLive = state == "live" and block ~= nil and not block.cracked
	put("live", if isLive then true else nil)
	put("soon", if state == "soon" then Workspace:GetServerTimeNow() + math.max(0, riseAt - os.clock()) else nil)
	local st = strength
	put("phase", if isLive and st then st.phase else nil)
end

-- One analytics event of the server's (the event has no owner): from the first player here.
local function serverEvent(name: string, value: number, fields: { string })
	local someone = Players:GetPlayers()[1]
	if someone then
		Analytics.custom(someone, name, value, fields)
	end
end

-- The court floor under the block (the world's court, SCAR-05; 0 when nothing is there yet).
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
local function courtFloor(): number
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local world = Workspace:FindFirstChild("World")
	local iceFolder = world and world:FindFirstChild("Ice")
	if iceFolder then
		table.insert(ignore, iceFolder)
	end
	groundParams.FilterDescendantsInstances = ignore
	local c = HeartwoodLayout.COURT.centre
	local hit = Workspace:Raycast(Vector3.new(c.X, 40, c.Z), Vector3.new(0, -80, 0), groundParams)
	return if hit then hit.Position.Y else 0
end

local function refreshStrength(block: Ice.Block, now: number)
	local st = strength
	if not st then
		return
	end
	local n = Ice.eventWorkers(block, st.dwell / st.factor, now)
	if n and n ~= st.n then
		st.n = n
		st.factor = GreatIceLogic.factor(st.dwell, n)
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
	Ice.startEventClock(block, C.MAX_LIVE)
	while st.phase < m.layer and st.phase < #m.layers do
		local burst = st.phase
		st.phase += 1
		local n = st.n
		table.insert(st.bursts, { layer = burst, n = n, factor = st.factor })
		put("phase", st.phase)
		print(`[greatIce] {block.id} layer {burst} burst: n {n}, factor {string.format("%.3f", st.factor)}`)
	end
end

-- Fixes eligibility now (the announcement; R47). Returns the eligible players.
local function fixEligibility(): { Player }
	table.clear(eligible)
	local out: { Player } = {}
	local now = os.time()
	for _, p in Players:GetPlayers() do
		local profile = PlayerData.get(p)
		if not profile then
			continue
		end
		local ok = GreatIceLogic.eligible({
			open = GreatIceLogic.open(profile),
			presence = presence[p] or 0,
			record = (profile :: any).greatIce,
			now = now,
		})
		if ok then
			eligible[p] = true
			table.insert(out, p)
		end
	end
	return out
end

-- Starts the announcement now for a rise in `lead` seconds (the clock: LEAD; QA may pass less).
function GreatIce.announce(lead: number?)
	if state ~= "wait" then
		return
	end
	local riseIn = math.max(0, lead or C.LEAD)
	state = "soon"
	riseAt = os.clock() + riseIn
	local list = fixEligibility()
	table.clear(toasted)
	-- spec rev 158: the toast to every player who can reach the Heartwood (EventGate, as the view)
	for _, p in Players:GetPlayers() do
		if reaches(p) then
			table.insert(toasted, p)
			Net.event("Notify"):FireClient(p, C.NOTIFY_SOON, {})
		end
	end
	publish()
	print(`[greatIce] rising in {riseIn} s; {#list} eligible, {#toasted} told`)
end

-- The block rises now (the clock's step after the announcement, or QA). `n`: the players it is set for
-- (QA or engine specs only, defaults to solo); `at`: elsewhere (engine
-- specs; the centre of its bottom face). nil while one stands.
function GreatIce.rise(n: number?, at: CFrame?): Ice.Block?
	if state == "live" then
		return nil
	end
	if state == "wait" then
		fixEligibility() -- QA spawn without an announcement: eligibility as at an announcement now
	end
	local eligibleIn = 0
	for p in eligible do
		if present(p) and spotOf(p).inside then
			eligibleIn += 1
		end
	end
	local count = EventIceLogic.players(n or 1)
	local plan = GreatIceLogic.plan(count)
	-- a stand-in roll only fills the block record; the block shows no pet and grants none (rewards are
	-- rolled per melter at the crack)
	local okRoll, roll = pcall(function(): IceLogic.Roll
		return (IceLogic.rollClass(C.ZONE, C.CLASS, rollRng, os.time()))
	end)
	if not okRoll then
		roll = (IceLogic.rollClass(C.ZONE, "large", rollRng, os.time()))
	end
	local stand = table.clone(roll :: IceLogic.Roll)
	stand.cls = C.CLASS
	stand.va = "normal"
	local c = HeartwoodLayout.COURT.centre
	local cf = at or CFrame.new(c.X, courtFloor(), c.Z)
	local block = Ice.spawnBlock(C.ZONE, C.KIND, stand, cf, C.SPAWN_KEY, nil)
	local edge = C.SIZE
	block.part.Size = Vector3.new(edge, edge, edge)
	block.part.CFrame = cf * CFrame.new(0, edge / 2, 0)
	-- the layout biome's styles and metric (Config/GreatIce.LAYOUT_BIOME); no heat need; no pet on show
	block.biome = C.LAYOUT_BIOME
	block.heat = 0
	block.roll = table.clone(block.roll)
	block.roll.rarity = C.RARITY
	block.layout = IceLogic.layout(C.RARITY, block.seed, block.cls, C.LAYOUT_BIOME, plan.counts)
	block.part:SetAttribute("Biome", C.LAYOUT_BIOME)
	block.part:SetAttribute("Rarity", C.RARITY)
	block.part:SetAttribute("Heat", 0)
	block.part:SetAttribute("Species", "")
	block.part:SetAttribute("Variant", "normal")
	block.part:SetAttribute("Spark", nil)
	block.part:SetAttribute("LineCounts", IceLogic.countsAttribute(plan.counts))
	Ice.openShared(block, C.FADE)
	local thaw = block.thaw
	local dwell = if thaw then EventIceLogic.dwell(thaw) else plan.work
	local factor = GreatIceLogic.factor(dwell, count)
	Ice.setThawFactor(block, factor)
	strength = {
		n0 = count,
		eligibleIn = eligibleIn,
		n = count,
		lines = plan.lines,
		dwell = dwell,
		factor = factor,
		phase = 1,
		bursts = {},
	}
	live = block
	state = "live"
	table.clear(rates)
	risenAt = Workspace:GetServerTimeNow()
	shownProgress = 0
	put("progress", 0)
	publish()
	serverEvent("GreatIceRise", eligibleIn, { tostring(count), tostring(plan.lines) })
	print(`[greatIce] rose {block.id}: n {count} ({eligibleIn} eligible here), {plan.lines} lines x 3`)
	return block
end

-- Pays every melter of a cracked Great Ice block once (R47; GreatIceLogic.settle). Returns the players
-- paid.
function GreatIce.reward(block: Ice.Block): { Player }
	local paid: { Player } = {}
	local share = block.share
	if not share or rewarded[block.id] then
		return paid
	end
	rewarded[block.id] = true
	local list: { Player } = {}
	for _, who in CoThawLogic.workers(share) do
		if present(who) then
			table.insert(list, who :: Player)
		end
	end
	table.sort(list, function(a: Player, b: Player): boolean
		return a.UserId < b.UserId
	end)
	table.clear(lastRewards)
	local now = os.time()
	-- server state only: eligibility from the announcement, the profile's day count, the server's income
	local payouts = GreatIceLogic.settle(share.work, share.total, list, function(who: any): GreatIceLogic.Standing?
		local p = who :: Player
		local profile = PlayerData.get(p) :: any
		if not profile then
			return nil
		end
		return {
			eligible = eligible[p] == true and GreatIceLogic.open(profile),
			underCap = GreatIceLogic.underCap(profile.greatIce, now),
			amount = GreatIceLogic.amount(Exhibit.incomePerSecond(p), EconomyLogic.coinMult(Perks.get(p))),
		}
	end)
	local ctx = GreatIceLogic.context(SpeciesConditions.live())
	for _, p in list do
		local pay = payouts[p]
		local profile = PlayerData.get(p) :: any
		if not pay or not profile then
			continue -- a watcher: nothing
		end
		local kind, reason, coins, mine, n = pay.kind, pay.reason, pay.coins, pay.share, pay.n
		if coins > 0 then
			local _, credited = Wallet.add(p, coins, C.SOURCE, C.SKU, block.id)
			coins = credited
		end
		local gotPet, full = false, false
		local roll: IceLogic.Roll? = nil
		if kind == "full" then
			local r = GreatIceLogic.roll(rollRng, ctx)
			r.sk = SparkLogic.roll(sparkRng)
			roll = r
			if Pets.hasRoom(p) then
				local prize = Rewards.create(p, r, C.SRC)
				prize.biome = C.ZONE
				prize.blockId = block.id
				local ok, _why, outcome = Rewards.release(prize, "instant")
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
			full = not gotPet
			-- the day's count: only a granted pet uses one of the CAP (a full collection keeps it)
			if gotPet then
				profile.greatIce = GreatIceLogic.recordFull(profile.greatIce, now)
			end
			if type(profile.stats) == "table" then
				profile.stats.greatIce = (tonumber(profile.stats.greatIce) or 0) + 1
			end
		end
		Sync.markDirty(p)
		Analytics.custom(p, "GreatIceReward", math.floor(mine * 100 + 0.5), { kind, reason })
		Net.event("Notify"):FireClient(p, C.NOTIFY, { coins = coins, kind = kind, full = full })
		lastRewards[p] = {
			kind = kind,
			reason = reason,
			coins = coins,
			pet = gotPet,
			rarity = if roll then roll.rarity else nil,
			species = if roll then roll.sp else nil,
			share = mine,
			n = n,
		}
		table.insert(paid, p)
	end
	print(`[greatIce] {block.id} paid {#paid} of {#list} here`)
	return paid
end

local function ended(block: Ice.Block, outcome: string)
	local share = block.share
	local n = if share then CoThawLogic.participants(share, present) else 0
	local st = strength
	local phases = if st then #st.bursts + (if outcome == "cracked" then 1 else 0) else 0
	local seconds = math.max(0, Workspace:GetServerTimeNow() - risenAt)
	lastEnd = { seconds = seconds, participants = n, phases = phases, outcome = outcome }
	serverEvent("GreatIceEnd", math.floor(seconds + 0.5), { tostring(n), tostring(phases), outcome })
	live = nil
	strength = nil
	state = "wait"
	table.clear(eligible)
	newGap()
	publish()
	-- the clients' tree shows the crack (live gone with progress 1) for RESTORE seconds; a sunk block
	-- clears it at once
	put("progress", if outcome == "cracked" then 1 else nil)
	if outcome == "cracked" then
		task.delay(C.RESTORE, function()
			if state == "wait" then
				put("progress", nil)
			end
		end)
	end
	print(`[greatIce] {block.id} {outcome} after {math.floor(seconds)} s; next gap drawn`)
end

-- The shared progress (0..1, never down while live), at most PROGRESS_RATE times a second.
function GreatIce.publishProgress()
	local block = live
	local m = block and block.melt
	if state ~= "live" or not block or block.cracked or not m then
		return
	end
	local p = math.max(shownProgress, math.floor(TraceLogic.progress(m) * 1000) / 1000)
	if p ~= shownProgress then
		shownProgress = p
		put("progress", p)
	end
end

-- One clock step (the 1 s loop; engine specs call it). `dt`: the seconds it adds (default the time since
-- the last step, at most STEP_MAX); `now`: os.clock() for the rise and sink checks (engine specs).
function GreatIce.step(dt: number?, now: number?)
	local t = now or os.clock()
	local d: number
	if dt then
		d = dt -- engine specs: the real loop's own measure is left alone
	else
		local c = os.clock()
		d = math.clamp(c - lastStep, 0, C.STEP_MAX)
		lastStep = c
	end
	-- presence and the occupied clock: one pass over the players
	local spots: { GreatIceLogic.Spot } = {}
	for _, p in Players:GetPlayers() do
		local spot = spotOf(p)
		table.insert(spots, spot)
		presence[p] = GreatIceLogic.presence(presence[p] or 0, spot, d)
	end
	if state == "wait" then
		left = GreatIceLogic.tick(left, GreatIceLogic.occupied(spots), d)
		if GreatIceLogic.due(left) then
			GreatIce.announce(C.LEAD)
		end
	elseif state == "soon" then
		if t >= riseAt then
			GreatIce.rise()
		end
	elseif state == "live" then
		local block = live
		if not block then
			state = "wait"
			newGap()
			publish()
		elseif block.cracked then
			-- the crack hook ends it; a block cracked without it (removed mid-crack) ends here
			if Ice.get(block.id) ~= block then
				ended(block, "cracked")
			end
		elseif Ice.get(block.id) ~= block then
			ended(block, "sunk")
		elseif Ice.expired(block, t) then
			print(`[greatIce] {block.id} sank back`)
			Ice.remove(block)
			ended(block, "sunk")
		else
			refreshStrength(block, t)
		end
	end
end

-- QA / engine specs ---------------------------------------------------------------------------------------

function GreatIce.live(): Ice.Block?
	return live
end

function GreatIce.strength(): Strength?
	return strength
end

function GreatIce.lastRewards(): { [Player]: Reward }
	return table.clone(lastRewards)
end

function GreatIce.lastEnd(): EndInfo?
	return lastEnd
end

function GreatIce.toasted(): { Player }
	return table.clone(toasted)
end

function GreatIce.presenceOf(p: Player): number
	return presence[p] or 0
end

function GreatIce.isEligible(p: Player): boolean
	return eligible[p] == true
end

function GreatIce.phase(): string
	return state
end

-- Spec rev 158: the view the clients of players who can reach the Heartwood get (a copy), and a listener
-- for its changes (engine specs); the listener's return disconnects it.
function GreatIce.view(): View
	return table.clone(view)
end

function GreatIce.onView(fn: (string, any) -> ()): () -> ()
	table.insert(viewListeners, fn)
	return function()
		local i = table.find(viewListeners, fn)
		if i then
			table.remove(viewListeners, i)
		end
	end
end

-- Spec rev 158: the players the current view went to (engine specs).
function GreatIce.viewSentTo(): { Player }
	local out: { Player } = {}
	for p, v in sentVersion do
		if v == viewVersion and p.Parent == Players then
			table.insert(out, p)
		end
	end
	return out
end

-- Sets a player's presence (QA `presence`; engine specs).
function GreatIce.setPresence(p: Player, seconds: number)
	presence[p] = math.clamp(seconds, 0, 24 * 3600)
end

-- Rev 156: a tracer's own R14 rate against the reference (QA state and engine specs; its melt is at 1).
function GreatIce.rateOf(p: Player): number?
	return rates[p]
end

-- The occupied seconds left (QA state and engine specs only; never replicated).
function GreatIce.left(): number
	return left
end

function GreatIce.start()
	newGap()
	lastStep = os.clock()
	Ice.onShareCracked(function(block: Ice.Block, _holder: Player?)
		if block.kind == C.KIND then
			put("progress", 1)
			GreatIce.reward(block)
			if live == block then
				ended(block, "cracked")
			end
		end
	end)
	Ice.onShareProgress(onProgress)
	Ice.onJoined(function(player: Player, block: Ice.Block)
		-- rev 156: the rate the reference pace divides out (QA state; the melt itself is the canon's)
		if block.kind == C.KIND and block == live and rates[player] == nil then
			local own = Ice.thawFor(player, block, 1)
			local canon = block.thaw
			if own and canon then
				rates[player] = EventIceLogic.rate(own, canon)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- R47: presence and eligibility are server memory; leaving forfeits both
		presence[player] = nil
		eligible[player] = nil
		lastRewards[player] = nil
		rates[player] = nil
		sentVersion[player] = nil
		local i = table.find(toasted, player)
		if i then
			table.remove(toasted, i)
		end
	end)
	-- nothing about the clock is published: `soon` appears only at the announcement (R47)
	publish()
	task.spawn(function()
		while true do
			task.wait(C.STEP)
			local ok, err = pcall(function()
				GreatIce.step()
				-- spec rev 158: a player who joined or opened the Heartwood since the last send gets the view
				pushView()
			end)
			if not ok then
				warn(`[greatIce] step failed: {err}`)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1 / C.PROGRESS_RATE)
			local ok, err = pcall(function()
				GreatIce.publishProgress()
			end)
			if not ok then
				warn(`[greatIce] progress failed: {err}`)
			end
		end
	end)
	local function qaPlayer(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"greatIce",
		"greatIce('now' [lead] | 'spawn' [n] | 'presence' userId s | 'cap' userId n | 'reset' userId | 'sink' | 'state') the Great Ice now, its rise, a player's presence or daily count, or its state (SCAR-06)",
		function(cmd: any, a: any, b: any): any
			if not RunService:IsStudio() then
				return nil
			end
			if cmd == "now" then
				GreatIce.announce(if type(a) == "number" then math.clamp(a, 0, 60) else nil)
				return view.soon
			elseif cmd == "spawn" then
				local count = if type(a) == "number" then math.clamp(math.floor(a), 1, 16) else nil
				local blk = GreatIce.rise(count)
				return if blk then blk.id else nil
			elseif cmd == "presence" then
				local p = qaPlayer(a)
				if not p or type(b) ~= "number" or b ~= b then
					return nil
				end
				GreatIce.setPresence(p, b)
				return GreatIce.presenceOf(p)
			elseif cmd == "cap" or cmd == "reset" then
				local p = qaPlayer(a)
				local profile = if p then PlayerData.get(p) :: any else nil
				if not p or not profile then
					return nil
				end
				PlayerData.markQA(p)
				local count = if cmd == "cap"
						and type(b) == "number"
						and b == b
					then math.clamp(math.floor(b), 0, C.CAP)
					else 0
				profile.greatIce = { day = GreatIceLogic.day(os.time()), n = count }
				Sync.markDirty(p)
				return table.clone(profile.greatIce)
			elseif cmd == "sink" then
				local blk = live
				if blk and not blk.cracked then
					Ice.remove(blk)
					GreatIce.step(0)
				end
				return lastEnd
			end
			local blk = live
			local share = blk and blk.share
			local n = if share then CoThawLogic.participants(share, present) else 0
			local work = {}
			if share then
				for who, w in share.work do
					if isPlayer(who) then
						work[(who :: Player).Name] = {
							lines = w.lines,
							length = w.length,
							share = CoThawLogic.shareOf(share, who),
							contributor = CoThawLogic.shareContributor(share, who, n),
						}
					end
				end
			end
			local people = {}
			for _, p in Players:GetPlayers() do
				local profile = PlayerData.get(p) :: any
				people[p.Name] = {
					presence = presence[p] or 0,
					eligible = eligible[p] == true,
					open = GreatIceLogic.open(profile),
					today = if profile then GreatIceLogic.today(profile.greatIce, os.time()) else nil,
					total = if profile and type(profile.stats) == "table" then profile.stats.greatIce else nil,
				}
			end
			local rewards = {}
			for p, r in lastRewards do
				rewards[p.Name] = r
			end
			local rateOf = {}
			for p, r in rates do
				rateOf[p.Name] = r
			end
			local st = strength
			return {
				phase = state,
				left = left, -- QA only: the occupied seconds to the next announcement
				live = if blk then blk.id else nil,
				soon = view.soon,
				progress = view.progress,
				stage = view.phase,
				viewLive = view.live,
				told = #GreatIce.viewSentTo(), -- spec rev 158: players the view went to
				lineCounts = if blk then blk.part:GetAttribute("LineCounts") else nil,
				strength = if st then table.clone(st) else nil,
				total = if share then share.total else 0,
				participants = n,
				work = work,
				players = people,
				rewards = rewards,
				rates = rateOf, -- rev 156: each tracer's own R14 rate (x the reference); its melt is at 1
				lastEnd = lastEnd,
			}
		end
	)
end

return GreatIce
