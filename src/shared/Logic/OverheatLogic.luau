--!strict
-- Overheat meter, tool stats and the weak-ice bands (GAME_SPEC R42, R44, R45, §3 Overheat and tool power;
-- spec rev 106, rev 109, rev 114; OVH-01, OVH-04). Pure: no Instances, no services. It runs inside
-- Logic/TraceLogic's state (TraceLogic.setTool, setMode), so the client's prediction (BeamController) and
-- the server's replay (Systems/Ice) step the same meter from the same beam samples. Numbers: EconomyData
-- `overheat` (and `power` through Logic/PowerLogic).
--
-- * Meter, in serious errors (rev 125: one 0.5 s miss off the lines; rev 106: 1 s). An excursion starts
--   when the beam, while on, leaves the corridor of every drawn line of the layer (TraceLogic decides
--   that); its time counts moving or still (rev 125, owner: "it must count the overheat in that case
--   too"; rev 106 counted only moving time). Its cost: nothing for the first SLIP seconds, then
--   SHORT_RATE a second up to SHORT_END, then LONG_RATE a second (`cost`), x the attempt's overheat
--   factor (the mode's x (1 - Cooling)). Back in the corridor, a lift or a melted-out block ends the
--   excursion. Low and Normal cool by TRACE per unit melted while moving. Overdrive gains heat
--   per active beam second instead, even on a clean line. A miss adds its usual excursion cost.
-- * Emergency Cooling (R44, the owner's Second Chance): the first time in an attempt the meter would
--   reach its capacity it drops to capacity x (1 - share) instead; the next time it overheats (`over`).
-- * Capacity (R42): the zone's serious errors (owner's table; Birch and Core Ice none) x (1 + Overheat
--   Limit). The Low unlock zone keeps its meter on brittle ice. Shatter never has a meter.
-- * Tool stats (R44): four inputs with neutral defaults (0). Part C (OVH-03: Upgrades rows, talents,
--   huddles, Frost aura) fills them through `stats`; Systems/Overheat.setStatsSource is the server hook.
-- * Bands (R45): P = Heat / full-speed heat; brittle from BRITTLE, shatter from SHATTER (`band`).
--   Rev 136 (owner 2026-12-06: "with a Magma Cannon I must not thaw Pine Gorge segments at once"):
--   rev 105's instant layers need P >= INSTANT_FROM as well (`weak`), so speed alone (Thaw Speed,
--   talents, Overdrive, paid boosts) never pops a layer of the zone a player is working through.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local PowerLogic = require(script.Parent.PowerLogic)

local OverheatLogic = {}

local O: any = EconomyData.overheat

OverheatLogic.MOVING = O.movingSpeed :: number
OverheatLogic.SLIP = O.slip :: number
OverheatLogic.SHORT_END = O.shortEnd :: number
OverheatLogic.SHORT_RATE = O.shortRate :: number
OverheatLogic.LONG_RATE = O.longRate :: number
OverheatLogic.TRACE = O.tracePerUnit :: number
OverheatLogic.OVERDRIVE_RATE = O.overdriveHeatPerSecond :: number -- before mode and Cooling
OverheatLogic.COOLDOWN = O.cooldown :: number
OverheatLogic.BRITTLE = O.brittle :: number
OverheatLogic.SHATTER = O.shatter :: number
-- Review 2026-12-08 (low 6): `instantFrom` is read once here, and a value that is not a finite number
-- above 0 would make `weak` wrong for every attempt (nil errors the compare, NaN or -inf opens instant
-- layers for every tool). Such a value fails closed: INSTANT_FALLBACK (no instant layers) and a warning.
OverheatLogic.INSTANT_FALLBACK = math.huge
function OverheatLogic.instantFromOf(v: unknown): (number, boolean)
	if type(v) == "number" and v == v and v > 0 and v < math.huge then
		return v, true
	end
	return OverheatLogic.INSTANT_FALLBACK, false
end
do
	local v, ok = OverheatLogic.instantFromOf(O.instantFrom)
	if not ok then
		warn(
			`[OverheatLogic] EconomyData overheat.instantFrom is not a finite number above 0 ({O.instantFrom}); no instant layers`
		)
	end
	OverheatLogic.INSTANT_FROM = v
end
OverheatLogic.SYNC_GAP = O.syncGap :: number
OverheatLogic.WIRE_MAX = O.wireMax :: number
OverheatLogic.AURA_CAP = O.auraCap :: number
OverheatLogic.SHOWN_MIN = O.shownMin :: number
OverheatLogic.HOLD_AT = O.holdAt :: number
OverheatLogic.HOLD_TIME = O.holdTime :: number
OverheatLogic.REASON = "cooldown" -- TraceBegin refusal on a block in the player's cooldown (rev 128: no Thaw Charge)

export type Band = "fair" | "brittle" | "shatter"

-- The six tool stats (R44), shares 0..their caps. Every field 0 is the neutral tool (no part C yet).
export type Stats = {
	cooling: number, -- overheat costs x (1 - cooling)
	limit: number, -- Overheat Limit: capacity x (1 + limit)
	emergency: number, -- Emergency Cooling: the one vent drops the meter by this share of capacity
	mastery: number, -- Overdrive Mastery: share of Overdrive's penalties removed
}

local STATS = { "cooling", "limit", "emergency", "mastery" }
OverheatLogic.STATS = STATS

-- What one attempt's tool is (fixed at its start, R42; sent in every traceSync for the client).
export type Tool = {
	cap: number, -- capacity in serious errors (0: no meter)
	band: Band,
	-- rev 136 (R45): P >= INSTANT_FROM, or Core Ice: rev 105's instant layers (a layer whose dwell is
	-- under Trace.INSTANT_SECONDS closes where the beam passes) are allowed; below it every layer melts
	-- by its dwell however fast the player's speed makes it
	weak: boolean,
	shared: boolean, -- a shared melt (co-thaw helpers, Core Ice): no Overdrive burst (R43)
	cooling: number,
	emergency: number,
	mastery: number,
}

-- The meter of one attempt.
export type Meter = {
	cap: number, -- capacity (serious errors)
	heat: number, -- 0..cap
	age: number, -- moving seconds of the current excursion (0: none)
	vented: boolean, -- Emergency Cooling used this attempt
	over: boolean, -- the tool overheated (the attempt ends)
	peak: number, -- the highest heat this attempt (ThawHeat)
	-- feedback for the client (the server ignores them): the last step was a free slip, a costly sweep,
	-- lowered the meter, or vented
	slip: boolean,
	cost: boolean,
	cooled: boolean,
	vent: boolean,
}

local function share(v: any, cap: number): number
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.clamp(v, 0, cap)
end

-- The stat totals (R44): per stat the pets' sum capped (petCaps), then the Upgrades row added, then
-- the total cap (caps); Frost aura (`aura`, the strongest near the player) adds Cooling up to
-- AURA_CAP after the pets' cap. Every input is optional; missing ones count 0 (the neutral tool).
export type StatInput = { pets: { [string]: number }?, rows: { [string]: number }?, aura: number? }
function OverheatLogic.stats(input: StatInput?): Stats
	local pets = if input and type(input.pets) == "table" then input.pets else {}
	local rows = if input and type(input.rows) == "table" then input.rows else {}
	local out: { [string]: number } = {}
	for _, k in STATS do
		local v = share(pets[k], O.petCaps[k])
		if k == "cooling" and input then
			v += share(input.aura, OverheatLogic.AURA_CAP)
		end
		v += share(rows[k], O.caps[k])
		out[k] = math.min(v, O.caps[k])
	end
	return out :: any
end

-- The neutral stats (all 0).
function OverheatLogic.none(): Stats
	return OverheatLogic.stats(nil)
end

-- The zone's capacity in serious errors before Overheat Limit (0: no meter; unknown zones 0).
function OverheatLogic.zoneCapacity(zone: string?): number
	local v = if zone then O.capacity[zone] else nil
	return if type(v) == "number" and v > 0 then v else 0
end

-- The power ratio band (R45) of P = Heat / full-speed heat.
function OverheatLogic.band(ratio: number?): Band
	if type(ratio) ~= "number" or ratio ~= ratio then
		return "fair"
	end
	if ratio >= OverheatLogic.SHATTER then
		return "shatter"
	elseif ratio >= OverheatLogic.BRITTLE then
		return "brittle"
	end
	return "fair"
end

-- Whether P = Heat / full-speed heat makes the ice weak enough for instant layers (R45 rev 136).
function OverheatLogic.weak(ratio: number?): boolean
	return type(ratio) == "number" and ratio == ratio and ratio >= OverheatLogic.INSTANT_FROM
end

-- One attempt's tool: the block's zone and kind (Core Ice: no meter, never brittle; R12), its band, the
-- player's stats (fixed now) and whether the melt is shared.
export type ToolInput = { zone: string?, kind: string?, ratio: number?, stats: Stats?, shared: boolean? }
function OverheatLogic.tool(input: ToolInput): Tool
	local st = input.stats or OverheatLogic.none()
	local core = input.kind == "core"
	local band: Band = if core then "fair" else OverheatLogic.band(input.ratio)
	-- Keep the tutorial for switching power available with upgraded heaters, even on small blocks.
	local metered = band == "fair" or (band == "brittle" and input.zone == PowerLogic.opens("low"))
	local cap = if core or not metered then 0 else OverheatLogic.zoneCapacity(input.zone) * (1 + st.limit)
	return {
		cap = cap,
		band = band,
		-- Core Ice keeps rev 105's rule (its melt is everyone's; R12): instant by dwell alone
		weak = core or OverheatLogic.weak(input.ratio),
		shared = core or input.shared == true,
		cooling = st.cooling,
		emergency = st.emergency,
		mastery = st.mastery,
	}
end

-- A tool from a traceSync payload (client): every field checked; nil when it is not one.
function OverheatLogic.fromWire(v: any): Tool?
	if type(v) ~= "table" then
		return nil
	end
	local function num(x: any, hi: number): number
		return if type(x) == "number" and x == x then math.clamp(x, 0, hi) else 0
	end
	local band: Band = if v.band == "brittle" then "brittle" elseif v.band == "shatter" then "shatter" else "fair"
	return {
		cap = num(v.cap, 1000),
		band = band,
		weak = v.weak == true,
		shared = v.shared == true,
		cooling = num(v.cooling, O.caps.cooling),
		emergency = num(v.emergency, O.caps.emergency),
		mastery = num(v.mastery, O.caps.mastery),
	}
end

-- The attempt's capacity includes the zone and band rules on both prediction and server sync.
function OverheatLogic.canFail(tool: Tool?): boolean
	return tool ~= nil and tool.cap > 0 and tool.band ~= "shatter"
end

-- Spec rev 157 (owner 2026-12-09: "why is there power when there is no Overheat mechanic yet"): the
-- mode a tool melts in. The chosen mode on ice that can overheat; Normal on no-fail ice, where the
-- mode control is hidden (§8), so a hidden choice never changes the melt speed, the corridor or the
-- Overdrive burst, and Overdrive is never a risk-free x1.5. No tool (a bare TraceLogic state): the
-- chosen mode. The saved choice (`settings.power`) is untouched and applies again on the next ice that
-- can overheat.
function OverheatLogic.modeFor(tool: Tool?, mode: any): PowerLogic.Mode
	local default: PowerLogic.Mode = PowerLogic.DEFAULT :: any
	if tool ~= nil and not OverheatLogic.canFail(tool) then
		return default
	end
	return if PowerLogic.isMode(mode) then mode :: PowerLogic.Mode else default
end

-- A mode's numbers with the tool's stats: melt (x the R14 speed, PowerLogic.meltSpeed), corridor (the
-- mode's, at most CORRIDOR_MAX), overheat factor (the mode's x (1 - Cooling)) and the
-- burst share (1 on a shared melt). Rev 157: in the tool's mode (`modeFor`: Normal on no-fail ice).
export type ModeNumbers = { melt: number, corridor: number, overheat: number, burst: number }
function OverheatLogic.mode(tool: Tool?, chosen: any): ModeNumbers
	local mode = OverheatLogic.modeFor(tool, chosen)
	local mastery = if tool then tool.mastery else 0
	local m = PowerLogic.multipliers(mode, mastery)
	local cooling = if tool then tool.cooling else 0
	return {
		melt = m.melt,
		corridor = PowerLogic.corridor(mode, mastery),
		overheat = m.overheat * (1 - cooling),
		burst = if tool and tool.shared then 1 else m.burst,
	}
end

-- A fresh meter for the tool, or nil when it has none.
function OverheatLogic.meter(tool: Tool?): Meter?
	if not tool or not OverheatLogic.canFail(tool) then
		return nil
	end
	return {
		cap = tool.cap,
		heat = 0,
		age = 0,
		vented = false,
		over = false,
		peak = 0,
		slip = false,
		cost = false,
		cooled = false,
		vent = false,
	}
end

-- What an excursion of `t` seconds costs in serious errors at factor 1 (rev 125: 0.10 / 0.25 / 0.5 /
-- 0.75 / 1 s -> 0 / 0.3 / 1 / 2 / 3; rev 106 took twice as long).
function OverheatLogic.cost(t: number): number
	if t <= OverheatLogic.SLIP then
		return 0
	end
	if t <= OverheatLogic.SHORT_END then
		return (t - OverheatLogic.SLIP) * OverheatLogic.SHORT_RATE
	end
	return (OverheatLogic.SHORT_END - OverheatLogic.SLIP) * OverheatLogic.SHORT_RATE
		+ (t - OverheatLogic.SHORT_END) * OverheatLogic.LONG_RATE
end

-- The heat reached capacity: the attempt's one vent (Emergency Cooling) or the overheat.
local function full(m: Meter, emergency: number)
	if emergency > 0 and not m.vented then
		m.vented = true
		m.vent = true
		m.heat = m.cap * (1 - emergency)
	else
		m.heat = m.cap
		m.over = true
	end
end

local function addHeat(m: Meter, amount: number, emergency: number)
	m.heat += amount
	if m.heat >= m.cap - 1e-9 then
		full(m, emergency)
	end
	m.peak = math.max(m.peak, m.heat)
end

-- Deliberate heat does not set the miss feedback or advance the excursion clock.
function OverheatLogic.overdrive(m: Meter, dt: number, factor: number, emergency: number)
	if not m.over and dt > 0 then
		addHeat(m, OverheatLogic.OVERDRIVE_RATE * factor * dt, emergency)
	end
end

-- `dt` seconds out of the corridor (rev 125: moving or still), at overheat factor `factor` (the mode's x (1 -
-- Cooling)); `emergency` the tool's Emergency Cooling share. Returns the cost added.
function OverheatLogic.excursion(m: Meter, dt: number, factor: number, emergency: number): number
	if m.over or dt <= 0 then
		return 0
	end
	local before = OverheatLogic.cost(m.age)
	m.age += dt
	local d = (OverheatLogic.cost(m.age) - before) * math.max(factor, 0)
	if d > 0 then
		m.cost = true
		addHeat(m, d, emergency)
	else
		m.slip = true
	end
	return d
end

-- A new frame's feedback (the client clears it before the frame's samples; the server ignores it).
function OverheatLogic.clearFeedback(m: Meter?)
	if m then
		m.slip, m.cost, m.cooled, m.vent = false, false, false, false
	end
end

-- The beam is back in the corridor or lifted: the excursion ends (its cost stays).
function OverheatLogic.inside(m: Meter)
	m.age = 0
end

-- `length` units of line melted while moving: the meter drops by TRACE a unit, never below 0.
function OverheatLogic.trace(m: Meter, length: number)
	if m.over or length <= 0 or m.heat <= 0 then
		return
	end
	m.heat = math.max(0, m.heat - OverheatLogic.TRACE * length)
	m.cooled = true
end

-- The meter's share of capacity (0..1; the bar and the report's `heat`).
function OverheatLogic.fraction(m: Meter?): number?
	if not m or m.cap <= 0 then
		return nil
	end
	return math.clamp(m.heat / m.cap, 0, 1)
end

-- Whether a client's reported share `heat` differs from the server's meter by more than SYNC_GAP of the
-- capacity (the server then re-syncs; it never takes the client's value).
function OverheatLogic.drifted(m: Meter?, heat: any): boolean
	if not m or type(heat) ~= "number" then
		return false
	end
	return math.abs((OverheatLogic.fraction(m) or 0) - heat) > OverheatLogic.SYNC_GAP
end

-- The meter for a traceSync (heat, excursion age, vent used, overheated, peak).
function OverheatLogic.snapshot(m: Meter?): { [string]: any }?
	if not m then
		return nil
	end
	return { heat = m.heat, age = m.age, vented = m.vented, over = m.over, peak = m.peak }
end

-- Takes a server meter snapshot into `m` (fields checked).
function OverheatLogic.restore(m: Meter?, snap: any)
	if not m or type(snap) ~= "table" then
		return
	end
	local function num(x: any, hi: number): number?
		return if type(x) == "number" and x == x and x >= 0 and x < math.huge then math.min(x, hi) else nil
	end
	m.heat = num(snap.heat, m.cap) or m.heat
	m.age = num(snap.age, 1e6) or m.age
	m.peak = num(snap.peak, m.cap) or m.peak
	m.vented = snap.vented == true
	m.over = snap.over == true
end

-- Rev 124 (owner 2026-12-06: "there was no overheat, I was just thrown out"): no overheat without a
-- visibly full bar. The server's replay overheated `m` (m.over); `seen` is the meter share the client
-- last reported (what its bar showed, nil: unknown), `heldAt` when this attempt's hold began (nil: none
-- yet), `now` the server clock. When the client's bar was under SHOWN_MIN and no hold ran yet, or a hold
-- runs (HOLD_TIME s), the meter stays at HOLD_AT of capacity instead (true: the caller re-syncs at the
-- first hold, so the bar shows it nearly full). Otherwise the overheat stands (false). One hold per
-- attempt: a client that never reports its meter delays an overheat by HOLD_TIME s at most.
function OverheatLogic.hold(m: Meter?, seen: number?, heldAt: number?, now: number): boolean
	if not m or not m.over then
		return false
	end
	local holding = if heldAt == nil
		then not (type(seen) == "number" and seen >= OverheatLogic.SHOWN_MIN)
		else now - heldAt < OverheatLogic.HOLD_TIME
	if not holding then
		return false
	end
	m.over = false
	m.heat = m.cap * OverheatLogic.HOLD_AT
	m.peak = math.max(m.peak, m.heat)
	return true
end

-- Whether a report's `heat` argument is acceptable (nil, or a finite number 0..WIRE_MAX).
function OverheatLogic.wireOk(heat: any): boolean
	return heat == nil or (type(heat) == "number" and heat == heat and heat >= 0 and heat <= OverheatLogic.WIRE_MAX)
end

return OverheatLogic
