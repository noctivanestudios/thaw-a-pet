--!strict
-- Pet bonuses on the server (GAME_SPEC R36 talents, R37 huddles, R38 follower skills, §4 Bonuses;
-- TAL-01, SKL-01, HDL-01). Owns each player's bonus state, derived from the saved profile by
-- Logic/BonusLogic and never saved; no remote carries a bonus.
--
-- * Recomputed when the base or the followers are published (Exhibit.onPublished: pets on show,
--   followers, evolutions, releases, trades), after a grant, and once a second for everyone, so every
--   change applies within 1 s.
-- * Feeds: Systems/Perks.get `bonus` (Logic/StatLogic applies the entries: exhibit income, catch
--   Coins, ring rate, net radius, Steady, walk speed, the collector cap and the rev 69 line width,
--   BonusLogic.WIDTH_ON); Exhibit's Show best (the huddle Income fraction); Pets.follow (a follower in
--   an active huddle is never replaced, R40).
-- * Skills: Magnet pays the collector into the wallet every interval (Exhibit.collect, sku "magnet");
--   Keen nose marks one block for its owner (the KeenNose remote, fired to the owner alone and only on
--   a change; iteration 3, 2026-12-05: the player attribute `Sense` it replaced replicated the target
--   to every client); Hearth reaches every player
--   within its radius of the owner's validated position (the strongest only; attribute `Hearth` = the
--   owner's strength, for the glow); Sure-foot re-applies the walk speed (Movement.apply) and sets the
--   slick ice limit (`slickAccel` in the synced state); Wide net publishes `NetRadius`; Frost aura (rev
--   106) publishes `Frost` (the owner's strength, for the cold ring everyone sees).
-- * Tool stats (rev 106, R44; OVH-03): `toolStats` is Systems/Overheat's stats source (set in `start`):
--   the Upgrades rows, the tool-kind talents and huddles and the strongest Frost aura near the player
--   (`frostNear`, measured once at each attempt's start, not in the 1 Hz loop).
-- * Huddles: reveals and completions after each change (HuddleLogic.step; the first load backfills
--   quietly), the revealed huddles' views in the synced state (`huddles`, owner only), the
--   "Synergy unlocked!" card through Notify "huddle", HuddleFollow for follow huddles and (spec rev
--   129) HuddleBase for base huddles (Guard: 1/s, burst 2 each). Show best keeps the members of active
--   base huddles on show (Exhibit.setHuddleKeep, BonusLogic.baseKeep).
-- * Client lines: PetsSync "bonus" { [uid]: Line | false } for every Epic-or-rarer pet, changes only.
-- * Studio engine tests (`quietForQA`, re-check 2026-12-05): while a test changes the QA profile's
--   huddles, reveals and completions reach neither the client nor analytics (no card, no
--   HuddleRevealed / HuddleShown) and the synced `huddles` views stay as they were. Before this the
--   HDL engine test emptied the huddle list in the live session, the client got a stray Burrow
--   Buddies card, and its once-per-session check then hid the real Tide Pool card.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local EconomyData = require(ReplicatedStorage.Shared.Config.EconomyData) :: any
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local BonusLogic = require(ReplicatedStorage.Shared.Logic.BonusLogic)
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic)
local HuddleLogic = require(ReplicatedStorage.Shared.Logic.HuddleLogic)
local OverheatLogic = require(ReplicatedStorage.Shared.Logic.OverheatLogic)
local ToolStatsLogic = require(ReplicatedStorage.Shared.Logic.ToolStatsLogic)
local StatLogic = require(ReplicatedStorage.Shared.Logic.StatLogic)
local Analytics = require(script.Parent.Parent.Analytics)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Huddles = require(script.Parent.Parent.PetMeta.Huddles)
local Exhibit = require(script.Parent.Exhibit)
local Heat = require(script.Parent.Heat)
local Movement = require(script.Parent.Movement)
local Overheat = require(script.Parent.Overheat)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Sync = require(script.Parent.Sync)

local Bonuses = {}

Bonuses.REMOTE = "HuddleFollow"
Bonuses.BASE_REMOTE = "HuddleBase" -- spec rev 129: Put on base
Bonuses.RATE = Contracts.get(Bonuses.REMOTE).rate -- 1 a second (HuddleBase the same)
Bonuses.BURST = Contracts.get(Bonuses.REMOTE).burst -- 2
Bonuses.SPECS = Contracts.get(Bonuses.REMOTE).args :: { any } -- a huddle id of at most 40 bytes
Bonuses.TICK = 1 -- seconds between the loop's passes (Keen nose, Hearth, Magnet, recompute)

type PlayerState = {
	state: BonusLogic.State,
	mods: { any },
	signature: string,
	hearth: number, -- the strongest Hearth near the player (thaw fraction)
	lines: { [string]: string }, -- uid -> encoded line last sent
	views: string, -- the huddle views last synced (JSON)
	magnetAt: number?, -- os.clock() of the next Magnet payout
	sense: string, -- the Keen nose target last sent to the owner ("" none)
	shown: { [string]: boolean }, -- huddles reported active this session (HuddleShown)
	ready: boolean, -- the quiet backfill ran (later reveals are loud)
	-- Studio engine tests only (quietForQA): the views the client keeps seeing, and the huddles whose
	-- cards were held back
	quiet: { views: { HuddleLogic.View }, withheld: { string } }?,
}

local players: { [Player]: PlayerState } = {}
local scheduled: { [Player]: boolean } = {}

local function emptyState(): BonusLogic.State
	return { talents = {}, huddles = {}, sums = {}, totals = {}, skills = {}, lines = {} }
end

local function offered(player: Player): { [string]: boolean }
	return Pets.tradeSet(player)
end

-- The member species in each place now (rev 129): following, and on show on an active exhibit slot.
local function placeSets(player: Player, profile: any): BonusLogic.PlaceSets
	return BonusLogic.placeSets(profile, offered(player), Exhibit.slotCount(player))
end

local function encodeLine(line: BonusLogic.Line): string
	return `{line.k}|{line.v}|{line.st}`
end

-- The bonus state now (for other systems and tests).
function Bonuses.state(player: Player): BonusLogic.State
	local ps = players[player]
	return if ps then ps.state else emptyState()
end

function Bonuses.modifiers(player: Player): { any }?
	local ps = players[player]
	return if ps and #ps.mods > 0 then ps.mods else nil
end

-- The huddle views the client gets (owner only; R37: nothing about a hidden huddle).
function Bonuses.views(player: Player): { HuddleLogic.View }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	return HuddleLogic.views(profile, Huddles.list, placeSets(player, profile))
end

-- The huddle views the client is sent (the synced state's `huddles`): the live views, or while a
-- Studio engine test runs quiet, the views from before it.
function Bonuses.clientViews(player: Player): { HuddleLogic.View }
	local ps = players[player]
	local q = ps and ps.quiet
	if q then
		return q.views
	end
	return Bonuses.views(player)
end

-- Studio engine tests: `on` holds back what test data would show the client (huddle cards, changed
-- `huddles` views) and report to analytics (HuddleRevealed, HuddleShown) until switched off. Returns,
-- when switched off, the huddles whose cards were held back. QA only (Studio).
function Bonuses.quietForQA(player: Player, on: boolean): { string }
	assert(RunService:IsStudio(), "QA only")
	local ps = players[player]
	if not ps then
		return {}
	end
	if on then
		if not ps.quiet then
			ps.quiet = { views = Bonuses.views(player), withheld = {} }
		end
		return {}
	end
	local q = ps.quiet
	ps.quiet = nil
	return if q then q.withheld else {}
end

-- The huddles whose cards a quiet Studio test held back so far, or nil when not quiet.
function Bonuses.withheldForQA(player: Player): { string }?
	local ps = players[player]
	local q = ps and ps.quiet
	return if q then table.clone(q.withheld) else nil
end

-- Whether follower `uid` belongs to an active follow huddle (Pets.follow never replaces it, R40). Rev
-- 129: only follow huddles count here; a follower never keeps a base huddle active.
function Bonuses.inActiveHuddle(player: Player, uid: string): boolean
	local profile = PlayerData.get(player)
	local rec = profile and profile.pets[uid]
	if not profile or type(rec) ~= "table" then
		return false
	end
	for _, def in BonusLogic.activeHuddles(profile, Huddles.list, offered(player), nil, "follow") do
		if table.find(def.members, rec.sp) then
			return true
		end
	end
	return false
end

-- The pets on show that keep an active base huddle active (rev 129): Show best keeps them.
function Bonuses.baseKeep(player: Player): { [string]: boolean }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	return BonusLogic.baseKeep(profile, Huddles.list, Exhibit.slotCount(player), offered(player))
end

-- The Income fraction of the active huddles (Show best keeps it: it never moves a follower and keeps
-- the members of active base huddles on show).
function Bonuses.huddleIncome(player: Player): number
	local sum = 0
	for _, h in Bonuses.state(player).huddles do
		if h.kind == "income" then
			sum += h.value
		end
	end
	return sum
end

-- The strongest Frost aura near the player now (rev 106, R38, R44): every Frost aura owner's Cooling,
-- the player's own included, within EconomyData.skills.frostAura.radius studs of the player's
-- validated position (Movement.lastValid, R21); one distance check per owner.
function Bonuses.frostNear(player: Player): number
	local owners: { BonusLogic.FrostOwner } = {}
	for other, ps in players do
		local cooling = BonusLogic.frostOf(ps.state)
		local pos = if cooling > 0 then Movement.lastValid(other) else nil
		if pos then
			table.insert(owners, { pos = pos, cooling = cooling })
		end
	end
	return BonusLogic.frostNear(owners, Movement.lastValid(player), EconomyData.skills.frostAura.radius)
end

-- The player's six tool stats now (rev 106, R44; the Systems/Overheat source, read once at each thaw
-- attempt's start, so a pet moved, a row bought or a Frost aura met mid-attempt counts from the next
-- one): the Upgrades row levels from the profile, the capped tool-kind totals of the talents on show and
-- the huddles following (offered pets count for nothing, BonusLogic) and the strongest Frost aura near
-- the player, combined and capped by ToolStatsLogic.fromSources.
function Bonuses.toolStats(player: Player): OverheatLogic.Stats
	local profile = PlayerData.get(player)
	local ps = players[player]
	return ToolStatsLogic.fromSources({
		totals = if ps then ps.state.totals else nil,
		levels = if profile then { cooling = profile.cooling, capacity = profile.capacity } else nil,
		aura = Bonuses.frostNear(player),
	})
end

-- The slick ice velocity change limit with Sure-foot (studs/s^2), or nil (R32's 20 applies).
function Bonuses.slickAccel(player: Player): number?
	local skill = Bonuses.state(player).skills.sureFoot
	if not skill then
		return nil
	end
	return BonusLogic.skillValues("sureFoot", skill.s).accel
end

-- The net radius the server and the drawn ring use (R19 base x Wide net).
function Bonuses.netRadius(player: Player): number
	local profile = PlayerData.get(player)
	return StatLogic.compute(
		"netRadius",
		CatchLogic.netRadius(if profile then profile.net else 0),
		Perks.get(player) :: any
	)
end

-- Reveals / completes huddles; loud ones report HuddleRevealed and queue the card on completion.
local function stepHuddles(player: Player, profile: any, ps: PlayerState)
	local events = HuddleLogic.step(profile, Huddles.list, Huddles.REVEAL, os.time())
	if not ps.ready or #events == 0 then
		return
	end
	local quiet = ps.quiet
	if quiet then
		-- a Studio engine test's data: no card, no analytics (quietForQA)
		for _, e in events do
			if e.stage == "complete" then
				table.insert(quiet.withheld, e.id)
			end
		end
		return
	end
	local sets = placeSets(player, profile)
	for _, e in events do
		Analytics.custom(player, "HuddleRevealed", 1, { e.id, e.stage })
		if e.stage == "complete" then
			local def = Huddles.byId[e.id]
			local view = def and HuddleLogic.view(profile, def, sets)
			if view then
				Net.event("Notify"):FireClient(player, "huddle", view)
			end
		end
	end
end

-- The Keen nose target to its owner only (SKL-01-AC5: only the owner's client draws the mark): fired
-- to that player alone and only when it changes; `target` is checked (BonusLogic.senseId: a string of
-- 1..64 bytes, else none). No other client ever receives it. The remote is server to client only;
-- nothing listens for it on the server.
local function sendSense(player: Player, ps: PlayerState, target: any)
	local id = BonusLogic.senseId(target)
	if id == ps.sense then
		return
	end
	ps.sense = id
	Net.event("KeenNose"):FireClient(player, id)
end

-- The Keen nose target last sent to `player` ("" none; Studio checks and engine tests).
function Bonuses.senseFor(player: Player): string
	local ps = players[player]
	return if ps then ps.sense else ""
end

local function publishAttributes(player: Player, ps: PlayerState)
	local hearth = ps.state.skills.hearth
	local want = if hearth then math.floor(hearth.s * 100 + 0.5) / 100 else nil
	if player:GetAttribute("Hearth") ~= want then
		player:SetAttribute("Hearth", want)
	end
	-- rev 106 (R38, §4 Bonuses): Frost aura's strength, for the cold ring everyone sees
	local frost = ps.state.skills.frostAura
	local frostWant = if frost then math.floor(frost.s * 100 + 0.5) / 100 else nil
	if player:GetAttribute("Frost") ~= frostWant then
		player:SetAttribute("Frost", frostWant)
	end
	local radius = math.floor(Bonuses.netRadius(player) * 100 + 0.5) / 100
	if player:GetAttribute("NetRadius") ~= radius then
		player:SetAttribute("NetRadius", radius)
	end
	if not ps.state.skills.keenNose then
		sendSense(player, ps, nil)
	end
end

-- Recomputes one player's state now and pushes what changed.
function Bonuses.recompute(player: Player)
	local profile = PlayerData.get(player)
	local ps = players[player]
	if not profile or not ps then
		return
	end
	stepHuddles(player, profile, ps)
	local trade = offered(player)
	local state = BonusLogic.compute(profile, {
		huddles = Huddles.list,
		active = Exhibit.slotCount(player),
		offered = trade,
	})
	local hadWalk = ps.state.skills.sureFoot
	ps.state = state
	Heat.setPets(player, state.totals.heat or 0) -- rev 90: Heat talents and huddles join the Heat
	local mods = BonusLogic.modifiers(state, ps.hearth)
	local signature = BonusLogic.signature(mods)
	local dirty = false
	if signature ~= ps.signature then
		ps.mods = mods
		ps.signature = signature
		dirty = true
		local walk = state.skills.sureFoot
		if (hadWalk and hadWalk.s) ~= (walk and walk.s) then
			Movement.apply(player) -- R38: the server sets WalkSpeed; the R21 budget reads the same value
		end
	end
	-- huddles first seen active this session (not a quiet Studio test's)
	if not ps.quiet then
		for _, h in state.huddles do
			if not ps.shown[h.id] then
				ps.shown[h.id] = true
				Analytics.custom(player, "HuddleShown", 1, { h.id })
			end
		end
	end
	-- the revealed huddles' views (owner only; held while a Studio test runs quiet)
	local viewText = HttpService:JSONEncode(Bonuses.clientViews(player))
	if viewText ~= ps.views then
		ps.views = viewText
		dirty = true
	end
	if dirty then
		Sync.markDirty(player)
	end
	publishAttributes(player, ps)
	-- the Pets detail lines: changes only
	local changes: { [string]: any } = {}
	local any = false
	for uid, line in state.lines do
		local text = encodeLine(line)
		if ps.lines[uid] ~= text then
			ps.lines[uid] = text
			changes[uid] = line
			any = true
		end
	end
	for uid in ps.lines do
		if state.lines[uid] == nil then
			ps.lines[uid] = nil
			changes[uid] = false
			any = true
		end
	end
	if any then
		Net.event("PetsSync"):FireClient(player, "bonus", changes)
	end
end

-- Recomputes on the next resumption cycle, once however many changes come in a frame.
function Bonuses.schedule(player: Player)
	if scheduled[player] then
		return
	end
	scheduled[player] = true
	task.defer(function()
		scheduled[player] = nil
		if players[player] then
			Bonuses.recompute(player)
		end
	end)
end

-- Studio QA (engine tests): the next tick pays the Magnet now instead of after its interval.
function Bonuses.magnetDueForQA(player: Player)
	assert(game:GetService("RunService"):IsStudio(), "QA only")
	local ps = players[player]
	if ps then
		ps.magnetAt = 0
	end
end

-- HuddleFollow(id) (rev 60, R37): one pet of every member species follows. Refusals change nothing.
function Bonuses.follow(player: Player, id: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile or not players[player] then
		return false, "stale"
	end
	if type(id) ~= "string" then
		return false, "args"
	end
	local state = Bonuses.state(player)
	local skilled: { [string]: boolean } = {}
	for _, skill in state.skills do
		skilled[skill.uid] = true
	end
	local plan, reason = HuddleLogic.followPlan(profile, id, {
		list = Huddles.list,
		offered = offered(player),
		skilled = skilled,
		active = Exhibit.slotCount(player),
	})
	if not plan then
		return false, reason
	end
	if HuddleLogic.apply(profile, plan) then
		Sync.markDirty(player)
		Exhibit.refresh(player) -- the followers, a freed slot, income/s; publishes, so bonuses follow
	end
	return true
end

-- HuddleBase(id) (spec rev 129, Put on base): one pet of every member species of a base huddle goes on
-- show, on free active slots first, then in place of the lowest earners that nothing counts (as the Pets
-- detail Base does). Refusals ("hidden", "place", "members", "trade", "slots") change nothing.
function Bonuses.base(player: Player, id: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile or not players[player] or not Exhibit.baseIndex(player) then
		return false, "stale"
	end
	if type(id) ~= "string" then
		return false, "args"
	end
	local skilled: { [string]: boolean } = {}
	for _, skill in Bonuses.state(player).skills do
		skilled[skill.uid] = true
	end
	local plan, reason = HuddleLogic.basePlan(profile, id, {
		list = Huddles.list,
		active = Exhibit.slotCount(player),
		offered = offered(player),
		skilled = skilled,
	})
	if not plan then
		return false, reason
	end
	if HuddleLogic.applyBase(profile, plan) then
		Sync.markDirty(player)
		Exhibit.refresh(player) -- the base, the followers and income/s; publishes, so bonuses follow
		Exhibit.tellSet(player) -- spec rev 132: the one base sound for the whole set
	end
	return true
end

-- Keen nose, Hearth and Magnet: one pass for every player (the 1 Hz loop; tests call it).
function Bonuses.tick(recomputingAll: boolean?)
	local now = os.clock()
	-- Hearth: the strongest owner within the radius of each player (validated positions, R21)
	local owners: { BonusLogic.HearthOwner } = {}
	for player, ps in players do
		local thaw = BonusLogic.hearthOf(ps.state)
		local pos = if thaw > 0 then Movement.lastValid(player) else nil
		if pos then
			table.insert(owners, { pos = pos, thaw = thaw })
		end
	end
	local radius = EconomyData.skills.hearth.radius
	-- Keen nose: the blocks' public data once per pass
	local blocks: { BonusLogic.SenseBlock }? = nil
	local function senseBlocks(): { BonusLogic.SenseBlock }
		if blocks then
			return blocks
		end
		local list: { BonusLogic.SenseBlock } = {}
		for _, part in CollectionService:GetTagged("IceBlock") do
			if not part:IsA("BasePart") then
				continue
			end
			local id = part:GetAttribute("BlockId")
			local rarity = Rarities.byId[part:GetAttribute("Rarity") :: any]
			if type(id) ~= "string" or not rarity then
				continue
			end
			table.insert(list, {
				id = id,
				pos = part.Position,
				tier = rarity.tier,
				heat = tonumber(part:GetAttribute("Heat")) or math.huge,
				owner = tonumber(part:GetAttribute("OwnerId")) or 0,
				reservedBy = tonumber(part:GetAttribute("ReservedBy")) or 0,
				zone = tostring(part:GetAttribute("Biome")),
				cracked = part:GetAttribute("Cracked") == true,
			})
		end
		blocks = list
		return list
	end
	for player, ps in players do
		local profile = PlayerData.get(player)
		if not profile then
			continue
		end
		-- Hearth near this player
		local pos = Movement.lastValid(player)
		local best = BonusLogic.hearthNear(owners, pos, radius)
		if best ~= ps.hearth then
			ps.hearth = best
			-- The regular tick already recomputes all players immediately afterwards.
			if not recomputingAll then
				Bonuses.schedule(player)
			end
		end
		-- Keen nose
		local nose = ps.state.skills.keenNose
		if nose and pos then
			local studs = BonusLogic.skillValues("keenNose", nose.s).studs or 0
			local target = BonusLogic.senseTarget(
				senseBlocks(),
				pos,
				Movement.areaAt(pos),
				studs,
				player.UserId,
				Heat.of(player),
				function(id)
					return Overheat.cooling(player, id) ~= nil
				end
			)
			sendSense(player, ps, target)
		elseif ps.sense ~= "" then
			sendSense(player, ps, nil)
		end
		-- Magnet
		local magnet = ps.state.skills.magnet
		if magnet then
			local minutes = BonusLogic.skillValues("magnet", magnet.s).minutes or math.huge
			if ps.magnetAt == nil then
				ps.magnetAt = now + minutes * 60
			elseif now >= ps.magnetAt then
				ps.magnetAt = now + minutes * 60
				Exhibit.collect(player, "magnet")
			else
				ps.magnetAt = math.min(ps.magnetAt, now + minutes * 60) -- a stronger Magnet shortens the wait
			end
		else
			ps.magnetAt = nil
		end
	end
end

local function totalsText(state: BonusLogic.State): { string }
	local t = state.totals
	local function pct(v: number?): string
		return tostring(math.floor((v or 0) * 1000 + 0.5) / 1000)
	end
	local skills: { string } = {}
	for id in state.skills do
		table.insert(skills, id)
	end
	table.sort(skills)
	return {
		`i={pct(t.income)};t={pct(t.thaw)};c={pct(t.catch)}`,
		`k={pct(t.coins)};m={pct(t.collector)}`,
		`s={table.concat(skills, ",")}`,
	}
end

local function onLoaded(player: Player, profile: any)
	local ps: PlayerState = {
		state = emptyState(),
		mods = {},
		signature = "",
		hearth = 0,
		lines = {},
		views = "",
		magnetAt = nil,
		sense = "",
		shown = {},
		ready = false,
	}
	players[player] = ps
	-- §5 rev 55: the first load reveals and completes quietly (no card, no HuddleRevealed)
	HuddleLogic.step(profile, Huddles.list, Huddles.REVEAL, os.time())
	ps.ready = true
	Bonuses.recompute(player)
end

function Bonuses.start()
	Perks.setBonusProvider(Bonuses.modifiers)
	Overheat.setStatsSource(Bonuses.toolStats) -- rev 106 (R44, OVH-03): the six tool stats per attempt
	Pets.setHuddleCheck(Bonuses.inActiveHuddle)
	Exhibit.setHuddleIncome(Bonuses.huddleIncome)
	Exhibit.setHuddleKeep(Bonuses.baseKeep) -- rev 129: Show best keeps active base huddles on show
	Exhibit.onPublished(Bonuses.schedule)
	Pets.onGranted(function(player: Player)
		Bonuses.schedule(player)
	end)
	Pets.onRemoved(function(player: Player)
		Bonuses.schedule(player)
	end)
	Sync.addProvider(function(player: Player, state: { [string]: any })
		if players[player] then
			state.huddles = Bonuses.clientViews(player)
			state.slickAccel = Bonuses.slickAccel(player)
		end
	end)
	Guard.on("HuddleFollow", Bonuses.follow)
	Guard.on("HuddleBase", Bonuses.base)
	PlayerData.onLoaded(onLoaded)
	for _, player in Players:GetPlayers() do
		local profile = PlayerData.get(player)
		if profile and not players[player] then
			onLoaded(player, profile)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		local ps = players[player]
		if ps then
			Analytics.custom(player, "BonusSnapshot", 1, totalsText(ps.state))
		end
		players[player] = nil
		scheduled[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Bonuses.TICK)
			Bonuses.tick(true)
			for player in players do
				Bonuses.recompute(player)
			end
		end
	end)
end

return Bonuses
