--!strict
-- Power modes Low / Normal / Overdrive on the server (GAME_SPEC R43, §3 Overheat and tool power, §5
-- settings.power, §12 ThawModes; spec rev 106 and rev 109; OVH-02). Rules in Logic/PowerLogic.
--
-- * The player's mode is saved in `profile.settings.power` ("low" | "normal" | "overdrive", default
--   "normal"; Data/Template, Data/Migrate.sanitize: an unknown or locked saved mode loads as normal) and
--   reaches the client in every state snapshot (`settings`, Systems/Sync; Logic/StateMirror).
-- * Remote `PowerSet(power)` (Net/Guard: one whole number 1..3, rate RATE/s burst BURST): any time, also
--   in the middle of an attempt (owner 2026-12-05); a locked mode is refused with "power" (quiet: the
--   client never offers one). Restricted accounts (R16) have the modes too: earned by play, never sold.
-- * The trace replay (OVH-01, `Systems/Ice` TraceBegin / TraceUpdate, part A) carries the report's own
--   mode and checks it with `Power.allowed`; it replays each report's samples in that mode
--   (PowerLogic.multipliers / meltSpeed / scaleNeed / corridor) and may save it with `Power.use`.
-- * ThawModes (§12): beam seconds per mode (`beamTime`, called from the replay with the seconds it
--   accepted), sent at leave, one event per mode used (value = seconds, field = mode).
-- * The Forge achievement "Burst a layer in Overdrive" (`forge.overdrive`): `burst(player, zone)`
--   when a crack's last layer burst in Overdrive (OVH-02-AC7; the burst rule is TraceLogic's).
--
-- Ice requires this module, so it requires neither Ice nor Achievements nor QA at load
-- (Achievements -> QA -> Ice).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PowerLogic = require(ReplicatedStorage.Shared.Logic.PowerLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Analytics = require(script.Parent.Parent.Analytics)
local Sync = require(script.Parent.Sync)

local Power = {}

Power.REMOTE = "PowerSet"
-- Net/Contracts: 4 calls a second (the client sends only changes, at most one per 0.25 s), burst 6;
-- one whole number 1..PowerLogic.MAX_WIRE
Power.RATE = Contracts.get(Power.REMOTE).rate
Power.BURST = Contracts.get(Power.REMOTE).burst
Power.SPECS = Contracts.get(Power.REMOTE).args :: { any }

local tallies: { [Player]: PowerLogic.Tally } = {}
local listeners: { (Player, PowerLogic.Mode) -> () } = {}
local notes: any = nil -- Systems/Achievements (rev 111; was Systems/Notes), required in start (cycle through QA and Ice)

local function zonesOf(profile: any): any
	return if type(profile) == "table" then profile.zones else nil
end

-- The player's mode now (normal without a profile, or when the saved one is not open).
function Power.get(player: Player): PowerLogic.Mode
	local profile = PlayerData.get(player)
	if not profile then
		return PowerLogic.sanitize(nil, nil)
	end
	return PowerLogic.sanitize((profile.settings :: any).power, zonesOf(profile))
end

-- Whether the player may use `mode` now: (true) or (false, "args" | "power" | "stale"). The trace
-- remotes check their report's mode with it (ThawRejected "power").
function Power.allowed(player: Player, mode: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	return PowerLogic.check(mode, zonesOf(profile))
end

-- Saves `mode` as the player's mode when it is open: (true) or (false, reason). No change is a success.
function Power.use(player: Player, mode: any): (boolean, string?)
	local ok, reason = Power.allowed(player, mode)
	if not ok then
		return false, reason
	end
	local profile = PlayerData.get(player) :: any
	local settings = profile.settings
	if settings.power ~= mode then
		settings.power = mode
		Sync.markDirty(player)
		for _, fn in listeners do
			task.spawn(fn, player, mode :: PowerLogic.Mode)
		end
	end
	return true, nil
end

-- PowerSet(power): the remote's handler (Guard has checked the whole number 1..MAX_WIRE).
function Power.set(player: Player, power: any): (boolean, string?)
	local mode = PowerLogic.fromWire(power)
	if not mode then
		return false, "args"
	end
	return Power.use(player, mode)
end

-- fn(player, mode) after the saved mode changed (PowerSet or the trace replay's `use`).
function Power.onChanged(fn: (Player, PowerLogic.Mode) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- The trace replay accepted `seconds` of beam time in `mode` (default: the player's saved mode).
function Power.beamTime(player: Player, seconds: number, mode: PowerLogic.Mode?)
	if player.Parent ~= Players then
		return
	end
	local t = tallies[player]
	if not t then
		t = PowerLogic.tally()
		tallies[player] = t
	end
	PowerLogic.addTime(t, mode or Power.get(player), seconds)
end

-- ThawModes at leave: one event per mode used this session. Returns the events sent.
function Power.flush(player: Player): number
	local t = tallies[player]
	tallies[player] = nil
	if not t then
		return 0
	end
	local rows = PowerLogic.rows(t)
	for _, row in rows do
		local field: string = row.mode
		Analytics.custom(player, "ThawModes", row.seconds, { field })
	end
	return #rows
end

-- The beam seconds per mode so far this session (QA, engine tests): a copy.
function Power.tallyOf(player: Player): PowerLogic.Tally
	return table.clone(tallies[player] or {})
end

-- The crack of a block in `zone` whose last layer burst in Overdrive (TraceLogic's burst rule, OVH-02):
-- the Forge note "Thaw a block in Overdrive" counts it (Notes `overdrive` event).
function Power.burst(player: Player, zone: string)
	if notes then
		task.spawn(notes.record, player, { kind = "overdrive", zone = zone })
	end
end

function Power.start()
	notes = require(script.Parent.Achievements) :: any
	Guard.on("PowerSet", function(player: Player, power: any)
		return Power.set(player, power)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Power.flush(player)
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"power",
		"power(userId?, mode?) the saved mode and the open modes; mode sets it (OVH-02)",
		function(userId: any, mode: any): any
			local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
			if not p or not QA.allowed(true, p.UserId) then
				return nil
			end
			local ok, reason = true, nil
			if mode ~= nil then
				ok, reason = Power.use(p, mode)
			end
			local profile = PlayerData.get(p)
			return {
				mode = Power.get(p),
				saved = if profile then (profile.settings :: any).power else nil,
				open = PowerLogic.available(zonesOf(profile)),
				ok = ok,
				reason = reason,
				beam = Power.tallyOf(p),
			}
		end
	)
end

return Power
