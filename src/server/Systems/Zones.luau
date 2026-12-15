--!strict
-- Zones (GAME_SPEC R13, §4 Zones, ZON-01). Unlocking: `ZoneAction("unlock", zoneId)` (rate 1/s) from
-- the frost barrier's prompt (the only entry point since 2026-12-04: no Zones screen or rail
-- button); the server checks the zone, the chain order, any
-- extra conditions and the price (Logic/ZoneLogic through Logic/UnlockLogic), runs the R21 movement
-- check, refuses ("range") unless the validated position is at that zone's barrier
-- (ZoneLogic.atBarrier, rev 40), spends through Systems/Wallet (sink "Zone"), marks the zone unlocked and syncs it. The
-- client then makes that barrier passable and melted for its own player only. Any other action
-- ("travel" included, rev 12) is refused with a reason; no remote moves a character.
-- Presence: every second the server returns a player standing in a zone they have not unlocked to
-- their last safe spot (the lobby or an unlocked zone), else to their pen (Movement.returnTo). Rev 141:
-- the same return for a player outside the walled world (beyond the walls, above the boundary walls'
-- top or under the ground; Logic/WorldLimits) once they have been out for ZoneLogic.OUTSIDE_GRACE,
-- counted from the first check that saw them out and never from before their last server move
-- (spawn, return, QA teleport: Movement.movedAt). No toast: a locked-zone toast would be wrong there.
-- Spec rev 147 (R46, SCAR-04): the Heartwood, part `inner` of the Scar, is no Coins unlock and has no
-- prompt or remote. The server opens it (Logic/HeartwoodLogic) on every new discovery (Pets.onDiscovered)
-- and on every load: the first time the player has found ceil(70 %) of the Overworld set it stamps
-- `areas.inner` (never removed), replicates `areas` (a Sync provider), logs HeartwoodOpened and, for a
-- discovery, sends one toast (a load opens quietly). The target is the gate's attribute `Need`. A player
-- in the Heartwood or its gate passage whose Heartwood is not open is returned at once, like from a
-- locked zone, with no toast (reason "part"); `Zones.state` reports the part and the progress.
-- Spec rev 150 (R13 species gate): an unlock also needs the previous zone's species gate (Logic/ZoneLogic
-- through Logic/ZoneGateLogic, from the profile's album): short, the request is refused with "species" before
-- the range check and before any Coins move. ZoneGateBlocked is logged once per player, zone and reason a
-- session when a player stands at the next zone's barrier (or asks to unlock it) while its gate is short.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local HeartwoodLogic = require(ReplicatedStorage.Shared.Logic.HeartwoodLogic)
local ZoneGateLogic = require(ReplicatedStorage.Shared.Logic.ZoneGateLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Journal = require(script.Parent.Journal)
local Guard = require(script.Parent.Parent.Net.Guard)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local Movement = require(script.Parent.Movement)
local Exhibit = require(script.Parent.Exhibit)
local QA = require(script.Parent.QA)
local Titles = require(script.Parent.Titles) -- TTL-01: zone titles after an unlock
local Pets = require(script.Parent.Pets) -- SCAR-04: the discovery hook (Pets never requires Zones)

local Zones = {}

Zones.PERIOD = 1 -- presence check interval (R13: every second)

-- last safe position per player (sampled by the presence check), and their last return (QA, tests)
local lastSafe: { [Player]: Vector3? } = {}
local lastReturn: { [Player]: { at: number, to: Vector3, from: string?, why: string } } = {} -- why: "zone" | "outside"
-- since when (os.clock()) each player has been outside the world without a break (rev 141)
local outSince: { [Player]: number? } = {}
-- SCAR-04: this session's Heartwood openings and toasts per player (checks: each must be at most 1)
local heartwoodOpened: { [Player]: number } = {}
local heartwoodToasts: { [Player]: number } = {}
-- rev 150: ZoneGateBlocked keys ("zone:reason") already logged this session per player
local gateLogged: { [Player]: { [string]: boolean } } = {}

local function root(player: Player): BasePart?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

-- Where a player with no safe spot goes back to: their pen, else the lobby centre.
local function home(player: Player): Vector3
	local index = Exhibit.baseIndex(player)
	return if index then HubLayout.base(index).spawn.Position else HubLayout.CENTER_SPAWN.Position
end

-- The first zone of the chain the profile has not unlocked (the one whose barrier it walks up to), or nil.
local function nextLocked(profile: any): Biomes.Biome?
	for _, b in Biomes.list do
		if profile.zones[b.id] ~= true then
			return b
		end
	end
	return nil
end

-- Spec rev 150: logs ZoneGateBlocked for `zoneId` when its species gate is short for `player`, once per
-- zone and reason ("species": Coins in hand, "both": Coins short too) a session. Returns true when it logged.
function Zones.noteGate(player: Player, zoneId: any): boolean
	local profile = PlayerData.get(player)
	local b = if type(zoneId) == "string" then Biomes.byId[zoneId] else nil
	if not profile or not b or profile.zones[b.id] == true then
		return false
	end
	local gate = ZoneGateLogic.progress(profile, b.id)
	if not gate or gate.met then
		return false
	end
	local coins = profile.coins
	local reason = if type(coins) == "number" and coins >= b.unlock then "species" else "both"
	local key = `{b.id}:{reason}`
	local logged = gateLogged[player]
	if not logged then
		logged = {}
		gateLogged[player] = logged
	end
	if logged[key] then
		return false
	end
	logged[key] = true
	Analytics.custom(player, "ZoneGateBlocked", gate.found, { b.id, reason, tostring(gate.need) })
	return true
end

-- Spec rev 150: the 1 Hz look at the barrier of the player's next locked zone (the root as the server sees it;
-- analytics only, it decides nothing).
function Zones.observeGate(player: Player): boolean
	local profile = PlayerData.get(player)
	local r = root(player)
	if not profile or not r then
		return false
	end
	local b = nextLocked(profile)
	if not b or not ZoneLogic.atBarrier(r.Position, b.id) then
		return false
	end
	return Zones.noteGate(player, b.id)
end

-- The ZoneAction handler (Guard calls it; tests and QA call it too). Returns (true) or (false,
-- reason) with nothing changed.
function Zones.handle(player: Player, action: any, target: any, ...: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	local ok, reason, zoneId, price = ZoneLogic.request(profile :: any, action, target, select("#", ...))
	if not ok or zoneId == nil or price == nil then
		if reason == "species" then
			Zones.noteGate(player, target) -- rev 150 (the client foresees it; a stale or forged request)
		end
		return false, reason or "refused"
	end
	if not root(player) then
		return false, "cooldown" -- respawning: try again in a moment
	end
	-- R21: the movement check runs before an unlock
	local valid, at = Movement.check(player)
	if not valid or not at then
		return false, "moved"
	end
	-- rev 40 (Codex audit 1.4): only at that zone's frost barrier, where its prompt is (rev 17),
	-- measured from the validated position, before any Coins move
	if not ZoneLogic.atBarrier(at, zoneId) then
		return false, "range"
	end
	local paid, why = Wallet.spend(player, price, "Zone", zoneId)
	if not paid then
		return false, why
	end
	-- no yield between the spend and the unlock: one payment, one zone
	profile.zones[zoneId] = true
	Sync.markDirty(player)
	local b = Biomes.get(zoneId)
	Analytics.custom(player, "ZoneUnlocked", b.index, { zoneId })
	Journal.log(player, "zone", { z = zoneId }) -- spec rev 164 (ANL-01)
	if b.index >= 2 then
		Analytics.funnel(player, "SecondZone", profile.ftue)
	end
	Net.event("Notify"):FireClient(player, "zone", { id = zoneId })
	task.spawn(Titles.check, player, { kind = "zone", id = zoneId }) -- own thread: an error cannot stop the unlock
	print(`[zones] {player.Name} unlocked {zoneId} for {price}`)
	return true
end

-- Seconds the player at `pos` has been outside the world without a break (nil inside): from the first
-- check that saw them out, or from their last server move when that came later (rev 141).
local function outsideFor(player: Player, pos: Vector3, now: number): number?
	if ZoneLogic.inWorld(pos) then
		outSince[player] = nil
		return nil
	end
	local since = outSince[player] or now
	local moved = Movement.movedAt(player)
	if moved and moved > since then
		since = moved
	end
	outSince[player] = since
	return math.max(0, now - since)
end

-- R13 presence check for one player. Returns true when the player was sent back.
function Zones.checkPresence(player: Player): boolean
	local profile = PlayerData.get(player)
	local r = root(player)
	if not profile or not r then
		return false
	end
	local pos = r.Position
	local outside = outsideFor(player, pos, os.clock())
	local target, last, why =
		ZoneLogic.presence(pos, profile.zones, lastSafe[player], home(player), outside, profile.areas)
	lastSafe[player] = last
	if not target or not why then
		return false
	end
	local from = ZoneLogic.partAt(pos) or ZoneLogic.areaAt(pos)
	if not Movement.returnTo(player, target, why) then
		return false
	end
	outSince[player] = nil
	lastReturn[player] = { at = os.clock(), to = target, from = from, why = why }
	if why == "outside" then
		local p = Vector3.new(math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z))
		print(
			`[zones] returned {player.Name} from outside the world at {p} ({string.format("%.1f", outside or 0)} s out)`
		)
	elseif why == "part" then
		-- rev 147 (R46): the Heartwood while it is not open for them; no toast (no legitimate play gets
		-- there: its seal collides for them)
		print(`[zones] returned {player.Name} from the closed part {from}`)
	else
		Net.event("Notify"):FireClient(player, "zoneReturn", { id = from })
		print(`[zones] returned {player.Name} from locked zone {from}`)
	end
	return true
end

-- For checks: what the presence check knows about a player.
function Zones.state(player: Player): { [string]: any }
	local r = root(player)
	local profile = PlayerData.get(player)
	local pos = r and r.Position
	local last = lastSafe[player]
	local ret = lastReturn[player]
	local unlocked = {}
	if profile then
		for _, b in Biomes.list do
			if profile.zones[b.id] == true then
				table.insert(unlocked, b.id)
			end
		end
	end
	local since = outSince[player]
	local nb = if profile then nextLocked(profile) else nil
	return {
		nextZone = if nb then nb.id else nil, -- rev 150: the next locked zone and its species gate
		gate = if profile and nb then ZoneGateLogic.progress(profile, nb.id) else nil,
		gateLogged = if gateLogged[player] then table.clone(gateLogged[player] :: any) else {},
		area = if pos then ZoneLogic.areaAt(pos) else nil,
		lobby = if pos then ZoneLogic.inLobby(pos) else nil,
		allowed = if pos and profile then ZoneLogic.allowed(pos, profile.zones, profile.areas) else nil,
		inWorld = if pos then ZoneLogic.inWorld(pos) else nil, -- rev 141
		outsideFor = if since then os.clock() - since else nil,
		pos = pos,
		part = if pos then ZoneLogic.partAt(pos) else nil, -- rev 147: "inner" in the Heartwood
		heartwood = if profile then HeartwoodLogic.progress(profile) else nil,
		heartwoodOpened = heartwoodOpened[player] or 0, -- this session
		heartwoodToasts = heartwoodToasts[player] or 0,
		lastSafe = last,
		lastSafeArea = if last then (ZoneLogic.areaAt(last) or "lobby") else nil,
		lastReturnAgo = if ret then os.clock() - ret.at else nil,
		lastReturnFrom = if ret then ret.from else nil,
		lastReturnTo = if ret then ret.to else nil,
		lastReturnWhy = if ret then ret.why else nil, -- "zone" | "outside" | "part"
		unlocked = unlocked,
	}
end

-- Studio QA: a server move of the character (to test R13 on purpose). Not reachable from a remote.
function Zones.moveForQA(player: Player, where: any): Vector3?
	local c = player.Character
	if not c or not root(player) then
		return nil
	end
	local cf: CFrame
	if where == "home" then
		cf = CFrame.new(home(player))
	elseif where == HeartwoodLayout.PART then
		cf = HeartwoodLayout.ARRIVAL -- rev 147: into the Heartwood (closed too, to test the return)
	elseif type(where) == "string" and Biomes.byId[where] then
		cf = HubLayout.zoneArrival(where)
	else
		return nil
	end
	c:PivotTo(cf)
	Movement.reset(player)
	return cf.Position
end

-- Studio QA: lock or unlock one zone without Coins (the starter zone always stays open).
function Zones.setForQA(player: Player, zoneId: any, unlocked: any): boolean
	local profile = PlayerData.get(player)
	if not profile or type(zoneId) ~= "string" or not Biomes.byId[zoneId] then
		return false
	end
	if zoneId == Biomes.starter.id and unlocked ~= true then
		return false
	end
	PlayerData.markQA(player)
	local zones: { [string]: boolean? } = profile.zones
	zones[zoneId] = if unlocked == true then true else nil
	Sync.markDirty(player)
	return true
end

-- The Heartwood (spec rev 147, R46, SCAR-04) ----------------------------------------------------------

-- The target now (the catalogue at the time of the check): the gate's `Need`.
function Zones.heartwoodNeed(): number
	local _, size = HeartwoodLogic.set()
	return HeartwoodLogic.target(size)
end

-- Opens the Heartwood for `player` when the rule holds and it is not open yet: stamps `areas.inner`,
-- replicates it, logs HeartwoodOpened and, unless `quiet` (the load check), sends the one toast.
-- Returns true when it opened. No remote leads here; a closed profile never opens any other way.
function Zones.checkHeartwood(player: Player, quiet: boolean): boolean
	local profile = PlayerData.get(player)
	if not profile then
		return false
	end
	local prog = HeartwoodLogic.progress(profile)
	if prog.open or not prog.meets then
		return false
	end
	-- no yield between the check and the stamp: one opening
	if not HeartwoodLogic.stamp(profile, os.time()) then
		return false
	end
	heartwoodOpened[player] = (heartwoodOpened[player] or 0) + 1
	Sync.markDirty(player)
	local seconds = profile.stats.playSeconds
	local hours = if type(seconds) == "number"
			and seconds == seconds
			and seconds >= 0
		then math.floor(seconds / 3600)
		else 0
	Analytics.custom(player, "HeartwoodOpened", prog.found, { tostring(prog.size), tostring(hours) })
	if not quiet then
		heartwoodToasts[player] = (heartwoodToasts[player] or 0) + 1
		Net.event("Notify"):FireClient(player, "heartwood", { found = prog.found, need = prog.need })
	end
	local how = if quiet then " (load)" else ""
	print(`[zones] the Heartwood opened for {player.Name} at {prog.found} / {prog.need} of {prog.size}{how}`)
	return true
end

-- Pets.onDiscovered: the profile's owner, when that profile is the one in play (a trade settled while
-- a profile loads is checked by the load instead).
local function onDiscovered(profile: any)
	for _, p in Players:GetPlayers() do
		if PlayerData.get(p) == profile then
			Zones.checkHeartwood(p, false)
			return
		end
	end
end

-- Studio QA: open (stamp now, with the toast) or close (remove the stamp; R46 never does this in play)
-- the Heartwood without the rule. Marks the session as QA, so the tester's real data is restored.
function Zones.setHeartwoodForQA(player: Player, open: any): boolean
	local profile = PlayerData.get(player)
	if not profile then
		return false
	end
	PlayerData.markQA(player)
	if type(profile.areas) ~= "table" then
		profile.areas = {}
	end
	if open == true then
		if HeartwoodLogic.stamp(profile, os.time()) then
			Net.event("Notify"):FireClient(player, "heartwood", { qa = true })
		end
	else
		profile.areas[HeartwoodLayout.PART] = nil
	end
	Sync.markDirty(player)
	return true
end

-- The gate's `Need` (R46): the server's target, on every gate model the world has (and gets).
local function setGateNeed(gate: Instance)
	gate:SetAttribute("Need", Zones.heartwoodNeed())
end

function Zones.start()
	-- Net/Contracts: 1 request a second, burst 2 (GAME_SPEC §4 Zones); (action, zone id)
	Guard.on("ZoneAction", Zones.handle)
	Players.PlayerRemoving:Connect(function(player)
		lastSafe[player] = nil
		lastReturn[player] = nil
		outSince[player] = nil
		heartwoodOpened[player] = nil
		heartwoodToasts[player] = nil
		gateLogged[player] = nil
	end)
	-- rev 147 (R46): `areas` to the owner, the gate's target, the checks on discovery and on load
	Sync.addProvider(function(player: Player, state: { [string]: any })
		local profile = PlayerData.get(player)
		state.areas = if profile and type(profile.areas) == "table" then table.clone(profile.areas) else {}
	end)
	for _, gate in CollectionService:GetTagged(HeartwoodLayout.GATE_TAG) do
		setGateNeed(gate)
	end
	CollectionService:GetInstanceAddedSignal(HeartwoodLayout.GATE_TAG):Connect(setGateNeed)
	Pets.onDiscovered(onDiscovered)
	PlayerData.onLoaded(function(player: Player)
		Zones.checkHeartwood(player, true) -- the first load after SCAR-04 opens a qualifying profile quietly
	end)
	task.spawn(function()
		while true do
			task.wait(Zones.PERIOD)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(Zones.checkPresence, player)
				if not ok then
					warn(`[zones] presence check failed for {player.Name}: {err}`)
				end
				local gok, gerr = pcall(Zones.observeGate, player) -- rev 150: ZoneGateBlocked
				if not gok then
					warn(`[zones] gate check failed for {player.Name}: {gerr}`)
				end
			end
		end
	end)

	local function qaPlayer(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	local function horizontal(a: Vector3?, b: Vector3?): number?
		if not a or not b then
			return nil
		end
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	QA.register(
		"zone",
		"zone(userId, action, target, extra?) ZoneAction as the player -> {ok, reason, moved studs} (ZON-01)",
		function(userId, action, target, extra)
			local p = qaPlayer(userId)
			if not p then
				return { ok = false, reason = "player" }
			end
			local r = root(p)
			local before = r and r.Position
			local ok, reason
			if extra ~= nil then
				ok, reason = Zones.handle(p, action, target, extra)
			else
				ok, reason = Zones.handle(p, action, target)
			end
			local after = r and r.Position
			return { ok = ok, reason = reason, moved = horizontal(before, after) }
		end
	)
	QA.register(
		"zoneMove",
		"zoneMove(userId, zoneId|'home') QA move to a zone's entry (locked too, to test the R13 return)",
		function(userId, where)
			local p = qaPlayer(userId)
			return if p then Zones.moveForQA(p, where) else nil
		end
	)
	QA.register("setZone", "setZone(userId, zoneId, unlocked) lock/unlock one zone, no Coins", function(userId, id, on)
		local p = qaPlayer(userId)
		return p ~= nil and Zones.setForQA(p, id, on)
	end)
	QA.register("zoneState", "zoneState(userId) area, allowed, last safe spot, last R13 return", function(userId)
		local p = qaPlayer(userId)
		return if p then Zones.state(p) else nil
	end)
	QA.register(
		"heartwood",
		"heartwood(userId, 'open'|'close'|'check'|'move'|'state') open or close the Heartwood without the rule, "
			.. "run the rule's check, move into it (closed too) or read its progress (SCAR-04)",
		function(userId, action)
			local p = qaPlayer(userId)
			if not p then
				return nil
			end
			if action == "open" or action == "close" then
				return Zones.setHeartwoodForQA(p, action == "open")
			elseif action == "check" then
				return Zones.checkHeartwood(p, false)
			elseif action == "move" then
				return Zones.moveForQA(p, HeartwoodLayout.PART)
			elseif action == "state" then
				local st = Zones.state(p)
				return {
					progress = st.heartwood,
					need = Zones.heartwoodNeed(),
					part = st.part,
					opened = st.heartwoodOpened,
					toasts = st.heartwoodToasts,
				}
			end
			return nil
		end
	)
end

return Zones
