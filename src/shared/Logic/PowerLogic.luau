--!strict
-- Power modes Low / Normal / Overdrive (GAME_SPEC R43, §3 Overheat and tool power; spec rev 106 and rev
-- 109: Overdrive opens with the Obsidian Forge; OVH-02). Pure: no Instances, no services. The server
-- (Systems/Power: the saved mode, the PowerSet remote, the unlock check), the trace replay and its client
-- prediction (Logic/TraceLogic with Logic/OverheatLogic, OVH-01) and the tool cluster
-- (Controllers/PowerController) read the same numbers from EconomyData `power`.
--
-- * Modes, in order: low, normal, overdrive. Normal is always open; Low opens when Amber Quarry is
--   unlocked, Overdrive when the Obsidian Forge is (owner 2026-12-05: "режим Overdrive з forge").
--   Restricted accounts (R16) have them too: earned by play, never sold.
-- * On the wire a mode is a whole number 1..3 (WIRE): PowerSet(power) and the trace reports' `power`.
-- * `multipliers(mode, mastery)`: melt speed, corridor, overheat and the burst share of a layer.
--   Overdrive Mastery m (0..MASTERY_MAX) removes the share m of Overdrive's corridor and overheat
--   penalties: corridor 1 - 0.2 (1 - m), overheat 1 + 1.0 (1 - m).
-- * `corridor(mode, mastery)`: the mode's corridor, at most CORRIDOR_MAX
--   (the caller keeps it no narrower than the drawn line).
-- * `meltSpeed(speed, mode)`: the R14 speed factor with the mode's melt, inside Economy.SPEED_CAP.
-- * The overheat bar's look (`bar`) and the ThawModes beam-time tally (`tally`, `addTime`, `rows`).

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local Economy = require(script.Parent.Parent.Config.Economy)

local PowerLogic = {}

export type Mode = "low" | "normal" | "overdrive"
export type Mult = {
	melt: number, -- thaw speed factor (R14 speed x melt, capped)
	corridor: number, -- crack corridor factor
	overheat: number, -- overheat cost factor, before Cooling
	burst: number, -- share of a layer's line length that closes it (1: every line)
}

local P: any = EconomyData.power

-- The modes, lowest first (their ids are saved in settings.power: never rename one).
local ORDER: { Mode } = { "low", "normal", "overdrive" }
local DEFAULT: Mode = "normal"
PowerLogic.ORDER = ORDER
PowerLogic.DEFAULT = DEFAULT
PowerLogic.REASON = "power" -- refusal reason of a locked mode (PowerSet, TraceBegin, TraceUpdate)
PowerLogic.MASTERY_MAX = P.masteryMax :: number
PowerLogic.CORRIDOR_MAX = P.corridorMax :: number
PowerLogic.MAX_WIRE = #ORDER

local INDEX: { [string]: number } = {}
for i, id in ORDER do
	INDEX[id] = i
end

-- Every configured mode's entry (opens, melt, corridor, overheat, burst).
local function entry(mode: string): any
	return P[mode]
end

for i, id in ORDER do
	assert(P.order[i] == id, `EconomyData.power.order must be low, normal, overdrive`)
	local e = entry(id)
	assert(e ~= nil, `EconomyData.power.{id} missing`)
	for _, k in { "melt", "corridor", "overheat", "burst" } do
		local v = e[k]
		assert(type(v) == "number" and v > 0 and v < math.huge, `EconomyData.power.{id}.{k} must be > 0`)
	end
end

function PowerLogic.isMode(v: any): boolean
	return type(v) == "string" and INDEX[v] ~= nil
end

-- The whole number a mode travels as (1 low, 2 normal, 3 overdrive).
function PowerLogic.toWire(mode: string): number
	return INDEX[mode] or INDEX[DEFAULT]
end

-- A wire value back to its mode, or nil for anything but a whole number 1..MAX_WIRE.
function PowerLogic.fromWire(v: any): Mode?
	if type(v) ~= "number" or v ~= v or v ~= math.floor(v) or v < 1 or v > PowerLogic.MAX_WIRE then
		return nil
	end
	return ORDER[v]
end

-- The zone (Config/Biomes id) whose unlock opens the mode; nil: always open.
function PowerLogic.opens(mode: Mode): string?
	local e = entry(mode)
	return if e and type(e.opens) == "string" then e.opens else nil
end

-- Whether `mode` is open for a player whose unlocked zones are `zones` ({ [zoneId]: true }).
function PowerLogic.unlocked(mode: any, zones: any): boolean
	if not PowerLogic.isMode(mode) then
		return false
	end
	local zone = PowerLogic.opens(mode)
	if zone == nil then
		return true
	end
	return type(zones) == "table" and zones[zone] == true
end

-- The open modes, in order.
function PowerLogic.available(zones: any): { Mode }
	local out: { Mode } = {}
	for _, id in ORDER do
		if PowerLogic.unlocked(id, zones) then
			table.insert(out, id)
		end
	end
	return out
end

-- The mode control shows once two modes are open (§8: from Amber Quarry).
function PowerLogic.showsControl(zones: any): boolean
	return #PowerLogic.available(zones) >= 2
end

-- Spec rev 157 (owner 2026-12-09: "why is there power when there is no Overheat mechanic yet"): the
-- buttons the Thaw focus tool cluster lays out (PowerLayout.place `modes`): every open mode while the
-- control shows and the focused ice can overheat (`canFail`, OverheatLogic.canFail of the attempt's
-- tool); 0, no cluster (neither the control nor the overheat bar), on no-fail ice (zone 1, Core Ice,
-- brittle and shatter blocks), where the melt is always Normal (OverheatLogic.modeFor).
function PowerLogic.controlModes(zones: any, canFail: boolean): number
	if not canFail or not PowerLogic.showsControl(zones) then
		return 0
	end
	return #PowerLogic.available(zones)
end

-- A saved or requested mode as the player may use it: unknown or not unlocked -> normal (§5).
function PowerLogic.sanitize(saved: any, zones: any): Mode
	if PowerLogic.unlocked(saved, zones) then
		return saved :: Mode
	end
	return DEFAULT
end

-- The server's check of a mode a client asks for: (true) or (false, "args" | REASON).
function PowerLogic.check(mode: any, zones: any): (boolean, string?)
	if not PowerLogic.isMode(mode) then
		return false, "args"
	end
	if not PowerLogic.unlocked(mode, zones) then
		return false, PowerLogic.REASON
	end
	return true, nil
end

-- One step lower (dir < 0) or higher (dir > 0) among the open modes, no wrap (gamepad L1 / R1). A mode
-- that is not open itself (a stale client mode) steps from normal.
function PowerLogic.step(mode: any, dir: number, zones: any): Mode
	local list = PowerLogic.available(zones)
	local at = table.find(list, PowerLogic.sanitize(mode, zones)) or table.find(list, DEFAULT) or 1
	local i = math.clamp(at + (if dir < 0 then -1 elseif dir > 0 then 1 else 0), 1, #list)
	return list[i]
end

-- Keyboard 1 / 2 / 3: the mode of that number when it is open, else nil (the key does nothing).
function PowerLogic.forKey(n: number, zones: any): Mode?
	local mode: Mode? = PowerLogic.fromWire(n)
	return if mode and PowerLogic.unlocked(mode, zones) then mode else nil
end

-- The mode's factors with Overdrive Mastery `mastery` (0..MASTERY_MAX; other modes have no penalty to
-- remove). An unknown mode gives Normal's.
function PowerLogic.multipliers(mode: any, mastery: any): Mult
	local id: Mode = if PowerLogic.isMode(mode) then mode else DEFAULT
	local e = entry(id)
	local corridor, overheat = e.corridor :: number, e.overheat :: number
	if id == "overdrive" then
		local m = if type(mastery) == "number" and mastery == mastery
			then math.clamp(mastery, 0, PowerLogic.MASTERY_MAX)
			else 0
		if corridor < 1 then
			corridor = 1 - (1 - corridor) * (1 - m)
		end
		if overheat > 1 then
			overheat = 1 + (overheat - 1) * (1 - m)
		end
	end
	return { melt = e.melt :: number, corridor = corridor, overheat = overheat, burst = e.burst :: number }
end

-- The corridor multiplier: the mode's, at most CORRIDOR_MAX. The caller keeps the
-- corridor no narrower than the drawn line (R43).
function PowerLogic.corridor(mode: any, mastery: any): number
	return math.min(PowerLogic.CORRIDOR_MAX, PowerLogic.multipliers(mode, mastery).corridor)
end

-- The R14 speed factor `speed` (passes, boosts, weather, vents: Ice.speedFor) with the mode's melt,
-- inside Economy.SPEED_CAP (x40).
function PowerLogic.meltSpeed(speed: number, mode: any): number
	return math.min(Economy.SPEED_CAP, speed * PowerLogic.multipliers(mode, 0).melt)
end

-- Seconds per spot in the mode, from `need` seconds per spot at `speed` (IceLogic.thaw's `need` for the
-- player's speed without the mode): need x speed / meltSpeed(speed, mode).
function PowerLogic.scaleNeed(need: number, speed: number, mode: any): number
	if not (speed > 0 and speed < math.huge) then
		return need
	end
	return need * speed / PowerLogic.meltSpeed(speed, mode)
end

-- The overheat bar (§8 Overheat and power): fill 0..1 of heat / capacity, the cut positions (one per
-- serious error of the capacity, none above BAR_CUTS_MAX), the colour position along pale yellow ->
-- orange -> red (0..1) and whether it pulses (from BAR_PULSE, never with Reduced Motion: the colour
-- deepens instead). nil when there is no meter (no capacity).
PowerLogic.BAR_CUTS_MAX = 12
PowerLogic.BAR_PULSE = 0.75

export type Bar = { fill: number, cuts: { number }, tint: number, pulse: boolean, deep: boolean }

function PowerLogic.bar(heat: any, capacity: any, reducedMotion: boolean?): Bar?
	if type(capacity) ~= "number" or capacity ~= capacity or capacity <= 0 or capacity == math.huge then
		return nil
	end
	local h = if type(heat) == "number" and heat == heat then heat else 0
	local fill = math.clamp(h / capacity, 0, 1)
	local cuts: { number } = {}
	if capacity <= PowerLogic.BAR_CUTS_MAX then
		for k = 1, math.ceil(capacity) - 1 do
			table.insert(cuts, k / capacity)
		end
	end
	local hot = fill >= PowerLogic.BAR_PULSE
	return {
		fill = fill,
		cuts = cuts,
		tint = fill,
		pulse = hot and reducedMotion ~= true,
		deep = hot and reducedMotion == true,
	}
end

-- ThawModes (§12): beam seconds per mode over a session, sent at leave, one event per mode used.
export type Tally = { [string]: number }

function PowerLogic.tally(): Tally
	return {}
end

-- Adds `seconds` of beam time in `mode` (ignored: an unknown mode, a bad or non-positive time).
function PowerLogic.addTime(t: Tally, mode: any, seconds: any)
	if
		not PowerLogic.isMode(mode)
		or type(seconds) ~= "number"
		or seconds ~= seconds
		or seconds <= 0
		or seconds == math.huge
	then
		return
	end
	t[mode] = (t[mode] or 0) + seconds
end

-- The modes used, in order, with their seconds rounded to 0.1 s.
function PowerLogic.rows(t: Tally): { { mode: Mode, seconds: number } }
	local out: { { mode: Mode, seconds: number } } = {}
	for _, id in ORDER do
		local s = t[id]
		if s and s > 0 then
			local row: { mode: Mode, seconds: number } = { mode = id :: Mode, seconds = math.floor(s * 10 + 0.5) / 10 }
			table.insert(out, row)
		end
	end
	return out
end

return PowerLogic
