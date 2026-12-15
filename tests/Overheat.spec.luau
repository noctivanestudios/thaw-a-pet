--!strict
-- OVH-01 overheat meter, OVH-02's layer burst in TraceLogic and OVH-04 strong tools on weak ice
-- (GAME_SPEC R42, R43, R45, §3 Overheat and tool power; spec rev 106, rev 114). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau Overheat.spec`.
--
-- OVH-01-AC1: miss costs at 60 Hz (rev 125: 0.10 / 0.25 / 0.5 / 0.75 / 1 s -> 0 / 0.3 / 1 / 2 / 3,
--   +/- 0.02), a still or slow miss costs like a sweep (rev 125), the corridor of every drawn line's open
--   spots (open, dim, held by another player; rev 149: cleared ice, a closed line or stretch, is a miss
--   with the same slip and curve, no progress, the same on the server), tracing -0.35 a unit, holding on
--   an open line / lifting / releasing change nothing, mode x (1 - Cooling), capacities, the §3 worked
--   example (0.925 s +/- 0.05), Emergency Cooling.
-- OVH-01-AC2 (unit part): the client sample path and the server replay give the same meter and overheat
--   on the same sample; time beyond the bank adds no heat. (The hand matrix is tools/sim/trace_sim.)
-- OVH-01-AC5 (unit part): the wire checks of the client's heat; a lower client heat never lowers it.
-- OVH-02-AC1 (TraceLogic part): the mode's seconds per spot; Overdrive bursts a pure layer at 75 %
--   closed; a mixed or shared layer needs every line. Spec rev 157: no-fail ice (zone 1, Core Ice,
--   brittle outside Amber, shatter) melts in Normal whatever mode is chosen (OverheatLogic.canFail / modeFor).
-- OVH-04-AC1: the R45 bands from the fixture heaters and blocks; brittle lines require local
--   contact; a shatter tool cracks on the first face sample; Core Ice is never brittle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local PowerLogic = require(Shared.Logic.PowerLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local ONE = Vector2.new(1, 1)
local FRAME = 1 / 60
local CONTACT = 0.06
local NEED = 0.05

local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

local function row(y: number): any
	return seamOf({ Vector2.new(-1.5, y), Vector2.new(1.5, y) })
end

local function close(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- A state on `layers` with the tool of `zone` (no stats unless given), in `mode`.
local function stateFor(layers: { { any } }, zone: string, opts: { [string]: any }?): any
	local o: { [string]: any } = opts or {}
	local s = TraceLogic.state(layers, ONE, o.need or NEED, o.contact or CONTACT)
	local tool = OverheatLogic.tool({
		zone = zone,
		kind = o.kind,
		ratio = o.ratio or 1,
		stats = o.stats,
		shared = o.shared,
	})
	TraceLogic.setTool(s, tool, 1)
	TraceLogic.setMode(s, o.mode or "normal")
	return s
end

-- A horizontal sweep at height y, `seconds` of moving time at `speed` units/s from x0 (starts with a
-- landing unless `cont`). Returns the samples fed (u, v, dt triples).
local function sweep(s: any, y: number, seconds: number, opts: { [string]: any }?): { number }
	local o: { [string]: any } = opts or {}
	local speed = o.speed or 1
	local x = o.x0 or -1.2
	local flat: { number } = {}
	local function feed(u: number, v: number, dt: number)
		TraceLogic.sample(s, u, v, dt)
		table.insert(flat, u)
		table.insert(flat, v)
		table.insert(flat, dt)
	end
	if not o.cont then
		feed(x, y, Trace.START)
	end
	local n = math.floor(seconds / FRAME + 0.5)
	for _ = 1, n do
		x += speed * FRAME
		feed(x, y, FRAME)
	end
	return flat
end

-- The beam held still at (x, y) for `seconds` (one sample per frame, same point).
local function still(s: any, x: number, y: number, seconds: number)
	local n = math.floor(seconds / FRAME + 0.5)
	for _ = 1, n do
		TraceLogic.sample(s, x, y, FRAME)
	end
end

-- Closes line k of the current layer by honest passes (at most 6).
local function closeK(s: any, k: number)
	for i = 1, 6 do
		local l = s.layers[s.layer] and s.layers[s.layer][k]
		if not l or l.open <= 0 then
			return
		end
		TraceHand.pass(s, k, { pace = 0.8, seed = i })
		TraceLogic.sample(s, 0, 0, Trace.LIFT)
	end
end

local function forceClose(l: any)
	for j = 1, #l.melt do
		l.melt[j] = 1
	end
	l.open = 0
end

return function(t: any)
	t.test("OVH-01: cooling at the movement boundary is stable from 30 to 360 Hz", function()
		for _, speed in { 0.399, 0.4, 0.401 } do
			local reference: number? = nil
			for _, fps in { 30, 60, 120, 144, 240, 360 } do
				local s = stateFor({ { row(0) } }, "forge")
				local start = s.meter.cap / 2
				s.meter.heat = start
				TraceLogic.sample(s, Vector2.new(-1.2, 0).X, 0, Trace.START)
				for i = 1, fps do
					local point = Vector2.new(-1.2 + speed * i / fps, 0)
					TraceLogic.sample(s, point.X, point.Y, 1 / fps)
					t.expect(s.moving).toBe(speed >= 0.4)
				end
				local cooling = start - s.meter.heat
				t.expect(s.gain > 0.6).toBe(true)
				t.expect(close(cooling, if speed >= 0.4 then s.gain * OverheatLogic.TRACE else 0, 1e-6)).toBe(true)
				t.expect(close(cooling, reference or cooling, 0.0001)).toBe(true)
				reference = cooling
			end
		end
	end)
	t.test("OVH-01-AC1: EconomyData.overheat holds R42's numbers", function()
		local o = EconomyData.overheat
		-- rev 125 (owner: overheat builds faster): the rev 106 curve about twice as fast
		t.expect(o.slip).toBe(0.10)
		t.expect(o.shortEnd).toBe(0.40)
		t.expect(o.shortRate).toBe(2)
		t.expect(o.longRate).toBe(4)
		t.expect(o.tracePerUnit).toBe(0.35)
		t.expect(o.overdriveHeatPerSecond).toBe(0.18)
		t.expect(o.cooldown).toBe(4)
		t.expect(o.movingSpeed).toBe(0.4)
		local want = { birch = 0, amber = 10, coral = 8, pine = 7, forge = 6, grotto = 5, polar = 4, sanctum = 3 }
		for zone, cap in want do
			t.expect(OverheatLogic.zoneCapacity(zone)).toBe(cap)
		end
	end)

	t.test("OVH-01-AC1: single misses of 0.10 / 0.25 / 0.5 / 0.75 / 1 s cost 0 / 0.3 / 1 / 2 / 3 (+/- 0.02)", function()
		-- rev 125: a 0.5 s miss is one serious error (rev 106: a 1 s sweep)
		local cases = { { 0.10, 0 }, { 0.15, 0.10 }, { 0.25, 0.3 }, { 0.5, 1 }, { 0.75, 2 }, { 1, 3 } }
		for _, c in cases do
			local s = stateFor({ { row(0) } }, "amber")
			sweep(s, 1.0, c[1], { x0 = -1.2 })
			local heat = s.meter.heat
			if not close(heat, c[2], 0.02) then
				error(`sweep {c[1]} s cost {heat}, want {c[2]}`)
			end
		end
	end)

	-- rev 125 (owner 2026-12-06: "I aimed past the crack and it does not register that I missed"; "it
	-- must count the overheat in that case too"): rev 106 counted only moving time
	t.test("OVH-01-AC1: a still or slow miss costs like a sweep; a pause goes on with the same excursion", function()
		local s = stateFor({ { row(0) } }, "amber")
		sweep(s, 1.0, 0.25)
		local mid = s.meter.heat
		still(s, -0.95, 1.0, 0.25)
		t.expect(s.meter.heat > mid + 0.5).toBe(true)
		sweep(s, 1.0, 0.25, { x0 = -0.95, cont = true })
		-- one 0.75 s excursion: cost(0.75) = 2
		t.expect(close(s.meter.heat, OverheatLogic.cost(0.75), 0.03)).toBe(true)
		-- a beam held still off every line from the landing
		local held = stateFor({ { row(0) } }, "amber")
		TraceLogic.sample(held, 0.3, 1.0, Trace.START)
		still(held, 0.3, 1.0, 0.5)
		t.expect(close(held.meter.heat, 1, 0.02)).toBe(true)
		-- a beam under 0.4 units/s (rev 106's "still") costs the same as a sweep
		local slow = stateFor({ { row(0) } }, "amber")
		sweep(slow, 1.0, 0.5, { speed = 0.3 })
		t.expect(close(slow.meter.heat, 1, 0.02)).toBe(true)
		-- the slip grace stays: a still miss shorter than SLIP costs nothing, and the beam turns orange
		local brief = stateFor({ { row(0) } }, "amber")
		TraceLogic.sample(brief, 0.3, 1.0, Trace.START)
		still(brief, 0.3, 1.0, OverheatLogic.SLIP - FRAME)
		t.expect(brief.meter.heat).toBe(0)
		t.expect(brief.meter.slip).toBe(true)
		-- holding still on the line costs nothing however long
		local on = stateFor({ { row(0) } }, "amber", { need = 5 })
		TraceLogic.sample(on, 0.3, 0, Trace.START)
		still(on, 0.3, 0, 2)
		t.expect(on.meter.heat).toBe(0)
		-- a melted-out block waiting for the server's word is no miss
		local done = stateFor({ { row(0) } }, "amber")
		forceClose(done.layers[1][1])
		TraceLogic.sample(done, 0.3, 1.0, Trace.START)
		still(done, 0.3, 1.0, 2)
		t.expect(done.meter.heat).toBe(0)
	end)

	t.test("OVH-01-AC1: the corridor of an open, dim or another player's line costs nothing", function()
		-- open line: sweeping along it inside the contact
		local s = stateFor({ { row(0), row(0.6) } }, "amber")
		sweep(s, 0.03, 2)
		t.expect(s.meter.heat).toBe(0)
		-- rev 149: a closed line is cleared ice, no longer the corridor (rev 106-148: it cost nothing);
		-- the same 2 s sweep along it costs what it costs off every line
		local c = stateFor({ { row(0), row(0.6) } }, "amber")
		forceClose(c.layers[1][1])
		sweep(c, 0, 2)
		local o = stateFor({ { row(0), row(0.6) } }, "amber")
		sweep(o, 1.2, 2)
		t.expect(c.meter.heat > 0).toBe(true)
		t.expect(close(c.meter.heat, o.meter.heat, 1e-9)).toBe(true)
		-- dim line (a rite block lights one line at a time)
		local d = stateFor({ { row(0), row(0.6) } }, "amber")
		TraceLogic.setLit(d, 1)
		sweep(d, 0.6, 2)
		t.expect(d.meter.heat).toBe(0)
		-- a line another player holds (co-thaw lock)
		local b = stateFor({ { row(0), row(0.6) } }, "amber", { shared = true })
		b.blocked = { [b.layers[1][1]] = true }
		sweep(b, 0, 2)
		t.expect(b.meter.heat).toBe(0)
		-- the same sweep off every line costs (1 s: 3 serious errors, rev 125)
		local off = stateFor({ { row(0), row(0.6) } }, "amber")
		sweep(off, 1.2, 1)
		t.expect(close(off.meter.heat, 3, 0.02)).toBe(true)
	end)

	t.test("OVH-01-AC1: rev 105's slip grace counts as on the line; the excursion's own 0.10 s follows it", function()
		local s = stateFor({ { row(0) } }, "amber", { need = 0.5 })
		-- on the line for 0.6 s (the grace is min(SLIP_GRACE, the warm-up gathered, at most WARMUP +
		-- WARM_HOLD)), then a 0.75 s sweep
		sweep(s, 0, 0.6, { x0 = -1.4, speed = 0.5 })
		local before = s.meter.heat
		sweep(s, 0.8, 0.75, { x0 = -1.1, cont = true })
		local grace = math.min(Trace.SLIP_GRACE, Trace.WARMUP + Trace.WARM_HOLD)
		t.expect(close(s.meter.heat - before, OverheatLogic.cost(0.75 - grace), 0.05)).toBe(true)
	end)

	t.test(
		"OVH-01-AC1: tracing lowers the meter 0.35 a unit, never below 0; still on a line, lift and release change nothing",
		function()
			local m = OverheatLogic.meter(OverheatLogic.tool({ zone = "polar" }))
			m.heat = 1
			OverheatLogic.trace(m, 1)
			t.expect(close(m.heat, 0.65, 1e-9)).toBe(true)
			OverheatLogic.trace(m, 5)
			t.expect(m.heat).toBe(0)
			-- in TraceLogic: a traced line lowers it by 0.35 x its melted length (moving), never below 0
			local s = stateFor({ { row(0), row(0.6) } }, "amber", { need = 0.02 })
			s.meter.heat = 2
			closeK(s, 1)
			local l = s.layers[1][1]
			t.expect(l.open).toBe(0)
			t.expect(s.meter.heat < 2).toBe(true)
			t.expect(s.meter.heat >= 2 - 0.35 * l.length - 0.05).toBe(true)
			local h = s.meter.heat
			-- (rev 149: holding still on the closed line is a miss now, `rev 149` tests below)
			TraceLogic.sample(s, 0, 0, Trace.LIFT) -- lifting / releasing
			TraceLogic.sample(s, 1.4, 1.4, Trace.START) -- landing
			t.expect(s.meter.heat).toBe(h)
			-- rev 125: holding still off every line costs (1 s, less rev 105's slip grace: the warm-up
			-- gathered on the closed line, at most SLIP_GRACE)
			still(s, 1.4, 1.4, 1)
			local cost = s.meter.heat - h
			t.expect(cost >= OverheatLogic.cost(1 - Trace.SLIP_GRACE) - 0.03).toBe(true)
			t.expect(cost <= OverheatLogic.cost(1) + 0.03).toBe(true)
		end
	)

	-- Spec rev 149 (owner 2026-12-08: "if I keep pressing on a section I've already cleared, overheat for
	-- some reason doesn't count"): cleared ice (a closed line, or a closed stretch of an open one, with no
	-- open spot of any line under the beam) gives no progress and is an excursion exactly like a miss off
	-- every line: the same slip grace and curve.
	t.test("rev 149: holding still on a cleared line costs exactly what a still miss off every line costs", function()
		for _, seconds in { 0.25, 0.5, 0.75, 1 } do
			local cleared = stateFor({ { row(0), row(0.6) } }, "amber")
			forceClose(cleared.layers[1][1])
			TraceLogic.sample(cleared, 0.3, 0, Trace.START)
			still(cleared, 0.3, 0, seconds)
			local miss = stateFor({ { row(0), row(0.6) } }, "amber")
			TraceLogic.sample(miss, 0.3, 1.2, Trace.START)
			still(miss, 0.3, 1.2, seconds)
			if not close(cleared.meter.heat, miss.meter.heat, 1e-9) then
				error(`{seconds} s: cleared {cleared.meter.heat}, still miss {miss.meter.heat}`)
			end
			if not close(cleared.meter.heat, OverheatLogic.cost(seconds), 0.03) then
				error(`{seconds} s on cleared ice cost {cleared.meter.heat}, want {OverheatLogic.cost(seconds)}`)
			end
		end
		-- the free slip stays: under SLIP nothing, and the slip feedback is set (the beam's own cue)
		local brief = stateFor({ { row(0), row(0.6) } }, "amber")
		forceClose(brief.layers[1][1])
		TraceLogic.sample(brief, 0.3, 0, Trace.START)
		still(brief, 0.3, 0, OverheatLogic.SLIP - FRAME)
		t.expect(brief.meter.heat).toBe(0)
		t.expect(brief.meter.slip).toBe(true)
		-- the client's miss disc and hum follow the same corridor (BeamController.missFeedback)
		t.expect(TraceLogic.inCorridor(brief, 0.3, 0)).toBe(false)
		t.expect(TraceLogic.inCorridor(brief, 0.3, 0.6)).toBe(true)
		t.expect(TraceLogic.inCorridor(brief, 0.3, 1.2)).toBe(false)
	end)

	t.test(
		"rev 149: a closed stretch of an open line is cleared ice; its open part and a still-melting spot are not",
		function()
			local function partly(): any
				local s = stateFor({ { row(0) } }, "amber", { need = 5 })
				local l = s.layers[1][1]
				for j = 1, #l.melt do
					local c = (j - 0.5) * l.h
					if c >= 1.0 and c <= 2.0 then -- arc 1.0..2.0: x -0.5..0.5
						l.melt[j] = 1
						l.open -= 1
					end
				end
				return s
			end
			local s = partly()
			TraceLogic.sample(s, 0, 0, Trace.START)
			still(s, 0, 0, 0.5)
			t.expect(close(s.meter.heat, OverheatLogic.cost(0.5), 0.03)).toBe(true)
			t.expect(TraceLogic.onClosed(s, 0, 0)).toBe(true)
			-- on the open part (a spot still being melted, 5 s per spot): nothing however long, and it melts
			local o = partly()
			TraceLogic.sample(o, -1.2, 0, Trace.START)
			still(o, -1.2, 0, 2)
			t.expect(o.meter.heat).toBe(0)
			t.expect(TraceLogic.inCorridor(o, -1.2, 0)).toBe(true)
			local melted = 0
			for _, v in o.layers[1][1].melt do
				melted += if v < 1 then v else 0
			end
			t.expect(melted > 0).toBe(true)
			-- a stroke along the line from its open part over the cleared stretch and on: free on the open
			-- parts, a miss on the cleared one (its spot closed from x -0.38 to 0.38: 0.76 s at 1 unit/s,
			-- less rev 105's slip grace), no more than those seconds off every line would cost
			local stroke = partly()
			sweep(stroke, 0, 2, { x0 = -1.2, speed = 1 }) -- x -1.2 .. 0.8
			t.expect(stroke.meter.heat >= OverheatLogic.cost(0.76 - Trace.SLIP_GRACE) - 0.05).toBe(true)
			t.expect(stroke.meter.heat <= OverheatLogic.cost(0.76) + 0.05).toBe(true)
		end
	)

	t.test("rev 149: a spot held until it closes, then held on: the slip grace first, then the miss curve", function()
		local s = stateFor({ { row(0) } }, "amber", { need = 0.1 })
		TraceLogic.sample(s, 0, 0, Trace.START)
		local closedAt = nil
		local time = 0
		for _ = 1, 90 do
			TraceLogic.sample(s, 0, 0, FRAME)
			time += FRAME
			if not closedAt and TraceLogic.onClosed(s, 0, 0) then
				closedAt = time
			end
			if closedAt and time - closedAt < OverheatLogic.SLIP then
				t.expect(s.meter.heat).toBe(0) -- inside the slip: free
			end
		end
		t.expect(closedAt ~= nil).toBe(true)
		-- 1.5 s held: the rest after the spot closed costs as a still miss, less at most both graces
		local after = time - (closedAt :: number)
		t.expect(s.meter.heat > 0).toBe(true)
		t.expect(s.meter.heat <= OverheatLogic.cost(after) + 0.03).toBe(true)
		t.expect(s.meter.heat >= OverheatLogic.cost(after - Trace.SLIP_GRACE) - 0.03).toBe(true)
	end)

	t.test("rev 149: cleared ice gives no progress: no melt, no Twin Beam spill onto the next line", function()
		local s = TraceLogic.state({ { row(0), row(0.6) } }, ONE, NEED, CONTACT, true)
		TraceLogic.setTool(s, OverheatLogic.tool({ zone = "amber", ratio = 1 }), 1)
		forceClose(s.layers[1][1])
		TraceLogic.sample(s, 0.3, 0, Trace.START)
		still(s, 0.3, 0, 0.3)
		for _, v in s.layers[1][2].melt do
			t.expect(v).toBe(0)
		end
		t.expect(s.layers[1][2].open).toBe(#s.layers[1][2].melt)
	end)

	t.test(
		"rev 149: the server replay gives the client's meter on cleared ice and overheats on the same report",
		function()
			local client = stateFor({ { row(0), row(0.6) } }, "polar")
			local server = stateFor({ { row(0), row(0.6) } }, "polar")
			forceClose(client.layers[1][1])
			forceClose(server.layers[1][1])
			local flat: { number } = { 0.3, 0, Trace.START }
			TraceLogic.sample(client, 0.3, 0, Trace.START)
			for _ = 1, 90 do
				TraceLogic.sample(client, 0.3, 0, FRAME)
				table.insert(flat, 0.3)
				table.insert(flat, 0)
				table.insert(flat, FRAME)
			end
			TraceLogic.replay(server, flat, 1e9)
			t.expect(client.meter.over).toBe(true) -- Polar: 4 serious errors, a 1.25 s miss
			t.expect(server.meter.over).toBe(true)
			t.expect(close(client.meter.heat, server.meter.heat, 1e-9)).toBe(true)
		end
	)

	t.test("rev 149: zone 1 and Core Ice still cannot fail on cleared ice (no meter)", function()
		for _, o in { { zone = "birch" }, { zone = "sanctum", kind = "core" } } do
			local s = stateFor({ { row(0), row(0.6) } }, o.zone, { kind = o.kind })
			forceClose(s.layers[1][1])
			TraceLogic.sample(s, 0.3, 0, Trace.START)
			still(s, 0.3, 0, 10)
			t.expect(s.meter).toBe(nil)
			t.expect(s.layers[1][2].open > 0).toBe(true)
		end
	end)

	t.test("Overdrive heats a clean moving trace without miss feedback, replay agrees", function()
		local client = stateFor({ { row(0) } }, "forge", { mode = "overdrive", need = 0.35 })
		local server = stateFor({ { row(0) } }, "forge", { mode = "overdrive", need = 0.35 })
		local flat = sweep(client, 0, 1)
		t.expect(client.gain > 0).toBe(true)
		t.expect(close(client.meter.heat, 0.36, 1e-8)).toBe(true)
		t.expect(client.meter.cooled or client.meter.cost or client.meter.slip).toBe(false)
		for _, packet in TraceHand.reports(flat) do
			TraceLogic.replay(server, packet, 1)
		end
		t.expect(close(client.meter.heat, server.meter.heat, 1e-8)).toBe(true)
		TraceLogic.lift(client)
		local held = client.meter.heat
		TraceLogic.sample(client, 0, 0, Trace.START)
		t.expect(client.meter.heat).toBe(held)
		TraceLogic.setMode(client, "normal")
		sweep(client, 0, 0.6, { x0 = 0.1 })
		t.expect(client.meter.heat < held).toBe(true)
	end)

	t.test("Overdrive can vent and overheat on target, but never heats finished ice", function()
		local stats = OverheatLogic.stats({ rows = { emergency = 0.5 } })
		local s = stateFor({ { row(0) } }, "sanctum", { mode = "overdrive", need = 100, stats = stats })
		still(s, 0, 0, 3 / 0.36)
		t.expect(s.meter.vented).toBe(true)
		t.expect(s.meter.over).toBe(false)
		t.expect(close(s.meter.heat, 1.5, 1e-8)).toBe(true)
		still(s, 0, 0, 1.5 / 0.36)
		t.expect(s.meter.over).toBe(true)
		t.expect(s.meter.peak).toBe(s.meter.cap)
		local done = stateFor({ { row(0) } }, "forge", { mode = "overdrive" })
		forceClose(done.layers[1][1])
		still(done, 0, 0, 1)
		t.expect(done.meter.heat).toBe(0)
	end)

	t.test("OVH-01-AC1: misses add their usual cost on top of Overdrive heat", function()
		-- A 0.5 s miss costs one serious error at factor 1, plus active beam heat in Overdrive.
		local want: { [string]: number } = { low = 0.4, normal = 1, overdrive = 2 + 0.18 }
		for mode, f in want do
			local s = stateFor({ { row(0) } }, "amber", { mode = mode })
			sweep(s, 1.2, 0.5)
			if not close(s.meter.heat, f, 0.02) then
				error(`{mode}: {s.meter.heat}, want {f}`)
			end
		end
		local stats = OverheatLogic.stats({ rows = { cooling = 0.5 } })
		local c = stateFor({ { row(0) } }, "amber", { stats = stats })
		sweep(c, 1.2, 0.5)
		t.expect(close(c.meter.heat, 0.5, 0.02)).toBe(true)
		-- Overdrive Mastery 50 % takes half of Overdrive's extra factor (x1.5)
		local mastery = OverheatLogic.stats({ rows = { mastery = 0.5 } })
		local od = stateFor({ { row(0) } }, "amber", { stats = mastery, mode = "overdrive" })
		sweep(od, 1.2, 0.5)
		t.expect(close(od.meter.heat, 1.5 * (1 + 0.18 * 0.5), 0.02)).toBe(true)
	end)

	t.test("OVH-01-AC1: no meter in zone 1 or on Core Ice; capacity x (1 + Overheat Limit)", function()
		t.expect(OverheatLogic.meter(OverheatLogic.tool({ zone = "birch" }))).toBe(nil)
		t.expect(OverheatLogic.meter(OverheatLogic.tool({ zone = "sanctum", kind = "core" }))).toBe(nil)
		local s = stateFor({ { row(0) } }, "birch")
		sweep(s, 1.2, 10)
		t.expect(s.meter).toBe(nil)
		t.expect(TraceLogic.progress(s)).toBe(0)
		local limit = OverheatLogic.stats({ rows = { limit = 0.5 } })
		t.expect(OverheatLogic.tool({ zone = "amber", stats = limit }).cap).toBe(15)
		-- the stat caps (EconomyData.overheat.caps): Overheat Limit at most +100 %
		local big = OverheatLogic.stats({ rows = { limit = 5, cooling = 5 } })
		t.expect(big.limit).toBe(1)
		t.expect(big.cooling).toBe(0.6)
	end)

	-- rev 125: the rev 106 example (1 s sweeps, then a 2 s one overheating at 1.85 s) at the faster curve
	t.test("OVH-01-AC1: the §3 worked example (Polar, Normal) overheats 0.925 s into its 1 s miss", function()
		local m = OverheatLogic.meter(OverheatLogic.tool({ zone = "polar" }))
		local function run(seconds: number): number?
			local t0 = 0
			OverheatLogic.inside(m)
			while t0 < seconds - 1e-9 do
				OverheatLogic.excursion(m, FRAME, 1, 0)
				t0 += FRAME
				if m.over then
					return t0
				end
			end
			OverheatLogic.inside(m)
			return nil
		end
		run(0.5)
		t.expect(close(m.heat, 1, 0.02)).toBe(true)
		OverheatLogic.trace(m, 1)
		t.expect(close(m.heat, 0.65, 0.02)).toBe(true)
		run(0.5)
		t.expect(close(m.heat, 1.65, 0.02)).toBe(true)
		OverheatLogic.trace(m, 1)
		t.expect(close(m.heat, 1.3, 0.02)).toBe(true)
		local at = run(1)
		t.expect(at ~= nil and close(at :: number, 0.925, 0.05)).toBe(true)
		t.expect(m.over).toBe(true)
		t.expect(m.heat).toBe(m.cap)
	end)

	t.test("OVH-01-AC1: Emergency Cooling vents once per attempt to 100 % less its share", function()
		local tool = OverheatLogic.tool({ zone = "amber", stats = OverheatLogic.stats({ rows = { emergency = 0.4 } }) })
		local m = OverheatLogic.meter(tool)
		m.heat = 9.99
		OverheatLogic.excursion(m, 1, 1, tool.emergency)
		t.expect(m.vented).toBe(true)
		t.expect(m.over).toBe(false)
		t.expect(close(m.heat, 6, 1e-9)).toBe(true)
		m.heat = 9.99
		OverheatLogic.inside(m)
		OverheatLogic.excursion(m, 1, 1, tool.emergency)
		t.expect(m.over).toBe(true)
	end)

	t.test("OVH-01-AC1: at capacity the attempt ends: nothing more melts or costs", function()
		local s = stateFor({ { row(0), row(0.6) } }, "sanctum")
		sweep(s, 1.2, 3)
		t.expect(s.meter.over).toBe(true)
		local p = TraceLogic.progress(s)
		closeK(s, 1)
		t.expect(TraceLogic.progress(s)).toBe(p)
	end)

	t.test("OVH-01-AC2: the server replay gives the client's meter and overheats on the same report", function()
		for _, mode in { "low", "normal", "overdrive" } do
			local client = stateFor({ { row(0), row(0.6) }, { row(-0.5) } }, "polar", { mode = mode, need = 0.03 })
			local server = stateFor({ { row(0), row(0.6) }, { row(-0.5) } }, "polar", { mode = mode, need = 0.03 })
			local flat: { number } = {}
			local function add(list: { number })
				table.move(list, 1, #list, #flat + 1, flat)
			end
			client.meter.heat = 0
			add(sweep(client, 0.02, 1.5, { x0 = -1.45, speed = 1.5 }))
			add(sweep(client, 1.0, 1.2, { x0 = -1.2 }))
			add(sweep(client, 0.6, 1.5, { x0 = -1.45, speed = 1.5 }))
			add(sweep(client, -1.2, 3, { x0 = -1.4 }))
			local overAt: number? = nil
			for i, r in TraceHand.reports(flat) do
				TraceLogic.replay(server, r, 1e9)
				if server.meter.over and not overAt then
					overAt = i
				end
			end
			if math.abs(client.meter.heat - server.meter.heat) > 0.02 * server.meter.cap then
				error(`{mode}: client {client.meter.heat} server {server.meter.heat}`)
			end
			t.expect(client.meter.over).toBe(server.meter.over)
			t.expect(math.abs(client.meter.peak - server.meter.peak) <= 0.02 * server.meter.cap).toBe(true)
		end
	end)

	t.test("OVH-01-AC2: samples beyond the bank add no heat", function()
		local client = stateFor({ { row(0) } }, "amber")
		local flat = sweep(client, 1.2, 2)
		local server = stateFor({ { row(0) } }, "amber")
		local used = TraceLogic.replay(server, flat, 0.5)
		t.expect(used <= 0.5 + 1e-6).toBe(true)
		t.expect(close(server.meter.heat, OverheatLogic.cost(0.5), 0.02)).toBe(true)
	end)

	t.test("OVH-01-AC5: the client's heat on the wire: a number 0..1.5 or nothing; drift is 2 % of capacity", function()
		t.expect(OverheatLogic.wireOk(nil)).toBe(true)
		t.expect(OverheatLogic.wireOk(0)).toBe(true)
		t.expect(OverheatLogic.wireOk(1.5)).toBe(true)
		t.expect(OverheatLogic.wireOk(1.51)).toBe(false)
		t.expect(OverheatLogic.wireOk(-0.01)).toBe(false)
		t.expect(OverheatLogic.wireOk(0 / 0)).toBe(false)
		t.expect(OverheatLogic.wireOk("0.5")).toBe(false)
		t.expect(OverheatLogic.wireOk({})).toBe(false)
		local m = OverheatLogic.meter(OverheatLogic.tool({ zone = "amber" }))
		m.heat = 9
		t.expect(OverheatLogic.drifted(m, 0)).toBe(true) -- reported 0 while the server has 90 %
		t.expect(OverheatLogic.drifted(m, 0.89)).toBe(false)
		t.expect(m.heat).toBe(9) -- the client's value is never taken
	end)

	-- rev 124 (owner 2026-12-06: "there was no overheat, I was just thrown out"): no overheat without a
	-- visibly full bar (OverheatLogic.hold; the pipeline gate is trace_sim --only pipe)
	t.test("rev 124: an overheat the client's bar did not show holds the meter at 95 % once", function()
		local function overAt(): any
			local s = stateFor({ { row(1.5) } }, "amber")
			sweep(s, 0, 8, { speed = 1, x0 = -2 }) -- off every line: the meter fills
			t.expect(s.meter.over).toBe(true)
			return s.meter
		end
		-- the bar showed 40 %: the first overheat holds (95 % of capacity, not over)
		local m = overAt()
		t.expect(OverheatLogic.hold(m, 0.4, nil, 10)).toBe(true)
		t.expect(m.over).toBe(false)
		t.expect(close(m.heat, m.cap * 0.95, 1e-9)).toBe(true)
		-- within HOLD_TIME of the hold it holds again; after it the overheat stands
		m.over, m.heat = true, m.cap
		t.expect(OverheatLogic.hold(m, 0.4, 10, 10 + OverheatLogic.HOLD_TIME - 0.01)).toBe(true)
		m.over, m.heat = true, m.cap
		t.expect(OverheatLogic.hold(m, 0.4, 10, 10 + OverheatLogic.HOLD_TIME)).toBe(false)
		t.expect(m.over).toBe(true)
		-- the bar showed it (75 % or more, or full): the overheat stands at once
		local seen = overAt()
		t.expect(OverheatLogic.hold(seen, OverheatLogic.SHOWN_MIN, nil, 0)).toBe(false)
		t.expect(seen.over).toBe(true)
		t.expect(OverheatLogic.hold(overAt(), 1, nil, 0)).toBe(false)
		-- a client that reports no meter: one hold, then the overheat stands
		local mute = overAt()
		t.expect(OverheatLogic.hold(mute, nil, nil, 0)).toBe(true)
		mute.over = true
		t.expect(OverheatLogic.hold(mute, nil, 0, OverheatLogic.HOLD_TIME + 0.1)).toBe(false)
		-- no meter or not over: nothing to hold
		t.expect(OverheatLogic.hold(nil, 0, nil, 0)).toBe(false)
		local calm = OverheatLogic.meter(OverheatLogic.tool({ zone = "amber" }))
		t.expect(OverheatLogic.hold(calm, 0, nil, 0)).toBe(false)
		t.expect(calm.heat).toBe(0)
	end)

	t.test("rev 124: the hold's numbers (shown 75 %, held at 95 %, 0.75 s)", function()
		local O = EconomyData.overheat
		t.expect(OverheatLogic.SHOWN_MIN).toBe(O.shownMin)
		t.expect(OverheatLogic.SHOWN_MIN).toBe(PowerLogic.BAR_PULSE) -- the bar pulses red from here
		t.expect(OverheatLogic.HOLD_AT).toBe(0.95)
		t.expect(OverheatLogic.HOLD_TIME).toBe(0.75)
	end)

	t.test("OVH-02-AC1: the mode's seconds per spot; Overdrive requires every sample", function()
		local base = 0.05
		local factors: { [string]: number } = { low = 0.7, normal = 1, overdrive = 1.5 }
		for mode, f in factors do
			local s = stateFor({ { row(0) } }, "amber", { mode = mode, need = base })
			t.expect(close(s.need, base / f, 1e-9)).toBe(true)
		end
		local tail = stateFor({ { row(0) } }, "amber", { mode = "overdrive", need = 0.02 })
		local line = tail.layers[1][1]
		for j = 1, math.ceil(#line.melt * 0.78) do
			line.melt[j] = 1
			line.open -= 1
		end
		still(tail, 1, 0, 0.5)
		TraceLogic.lift(tail)
		t.expect(line.open > 0).toBe(true)
		t.expect(line.melt[#line.melt]).toBe(0)
		t.expect(tail.odLast).toBe(false)
		closeK(tail, 1)
		t.expect(tail.odLast).toBe(true)
		local four = { row(-0.9), row(-0.3), row(0.3), row(0.9) }
		local od = stateFor({ four, { row(0) } }, "amber", { mode = "overdrive", need = 0.02 })
		closeK(od, 1)
		closeK(od, 2)
		t.expect(od.layer).toBe(1)
		closeK(od, 3)
		t.expect(od.layer).toBe(1) -- three complete lines cannot skip the fourth
		t.expect(od.layers[1][4].open).toBe(#od.layers[1][4].melt)
		closeK(od, 4)
		t.expect(od.layer).toBe(2)
		t.expect(od.odLast).toBe(false)
		closeK(od, 1)
		t.expect(TraceLogic.complete(od)).toBe(true)
		-- Forge still credits pure solo Overdrive on the last layer
		t.expect(od.odLast).toBe(true)
	end)

	t.test("OVH-02-AC1: a mixed or shared layer needs every line; Low and Normal never burst", function()
		local four = { row(-0.9), row(-0.3), row(0.3), row(0.9) }
		local mixed = stateFor({ four, { row(0) } }, "amber", { mode = "normal", need = 0.02 })
		closeK(mixed, 1)
		TraceLogic.setMode(mixed, "overdrive")
		closeK(mixed, 2)
		closeK(mixed, 3)
		t.expect(mixed.layer).toBe(1)
		closeK(mixed, 4)
		t.expect(mixed.layer).toBe(2)
		local shared = stateFor({ four, { row(0) } }, "amber", { mode = "overdrive", need = 0.02, shared = true })
		closeK(shared, 1)
		closeK(shared, 2)
		closeK(shared, 3)
		t.expect(shared.layer).toBe(1)
		for _, mode in { "low", "normal" } do
			local s = stateFor({ four, { row(0) } }, "amber", { mode = mode, need = 0.02 })
			closeK(s, 1)
			closeK(s, 2)
			closeK(s, 3)
			t.expect(s.layer).toBe(1)
		end
	end)

	t.test("Amber unlocks Low and Normal with a working meter even for a returning player", function()
		local zones = { birch = true, amber = true }
		local need = IceLogic.requiredHeat("amber", "small")
		for _, tier in { 2, 6 } do
			local ratio = IceLogic.heaterHeat(tier) / IceLogic.fullHeat("small", need)
			local s = stateFor({ { row(0) } }, "amber", { ratio = ratio })
			local tool = OverheatLogic.fromWire(s.tool)
			t.expect(PowerLogic.controlModes(zones, OverheatLogic.canFail(tool))).toBe(2)
			t.expect(s.meter.cap).toBe(10)
			t.expect(s.mode).toBe("normal")
			sweep(s, 1.2, 0.5)
			t.expect(close(s.meter.heat, 1, 0.02)).toBe(true)
			TraceLogic.lift(s)
			TraceLogic.setMode(s, PowerLogic.sanitize("low", zones))
			t.expect(s.mode).toBe("low")
			sweep(s, 1.2, 0.5)
			t.expect(close(s.meter.heat, 1.4, 0.02)).toBe(true)
			TraceLogic.setMode(s, "normal")
			t.expect(s.mode).toBe("normal")
		end
	end)

	t.test("rev 157: no-fail ice melts in Normal whatever mode is chosen; ice with a meter in the chosen", function()
		-- canFail: a meter on traceable Amber ice, no meter on shatter or events
		t.expect(OverheatLogic.canFail(OverheatLogic.tool({ zone = "amber" }))).toBe(true)
		t.expect(OverheatLogic.canFail(OverheatLogic.tool({ zone = "birch" }))).toBe(false)
		t.expect(OverheatLogic.canFail(OverheatLogic.tool({ zone = "amber", kind = "core" }))).toBe(false)
		t.expect(OverheatLogic.canFail(OverheatLogic.tool({ zone = "amber", ratio = 100 }))).toBe(true)
		t.expect(OverheatLogic.canFail(OverheatLogic.tool({ zone = "amber", ratio = 1000 }))).toBe(false)
		t.expect(OverheatLogic.canFail(nil)).toBe(false)
		-- modeFor: the chosen mode with a meter or without a tool, Normal on no-fail ice, Normal for junk
		local amber = OverheatLogic.tool({ zone = "amber" })
		t.expect(OverheatLogic.modeFor(amber, "overdrive")).toBe("overdrive")
		t.expect(OverheatLogic.modeFor(amber, "low")).toBe("low")
		t.expect(OverheatLogic.modeFor(nil, "overdrive")).toBe("overdrive")
		t.expect(OverheatLogic.modeFor(amber, "turbo")).toBe("normal")
		t.expect(OverheatLogic.modeFor(OverheatLogic.tool({ zone = "birch" }), "overdrive")).toBe("normal")
		-- the trace state: seconds per spot, corridor, overheat factor and burst are Normal's on every kind
		-- of no-fail ice, for Low and Overdrive alike
		local four = { row(-0.9), row(-0.3), row(0.3), row(0.9) }
		local plain = stateFor({ four }, "birch", { mode = "normal", need = 0.02 })
		local cases: { { zone: string, opts: { [string]: any } } } = {
			{ zone = "birch", opts = {} },
			{ zone = "amber", opts = { kind = "core" } },
			{ zone = "pine", opts = { ratio = 100 } },
			{ zone = "pine", opts = { ratio = 1000 } },
		}
		for _, c in cases do
			for _, mode in { "low", "overdrive" } do
				local o = table.clone(c.opts)
				o.mode, o.need = mode, 0.02
				local s = stateFor({ four }, c.zone, o)
				t.expect(`{c.zone} {mode} {s.mode} {s.burstAt}`).toBe(`{c.zone} {mode} normal 1`)
				t.expect(close(s.need, plain.need, 1e-12)).toBe(true)
				t.expect(close(s.cmult, plain.cmult, 1e-12)).toBe(true)
				t.expect(close(s.fac, plain.fac, 1e-12)).toBe(true)
			end
		end
		-- no Overdrive burst on Birch ice: 3 of 4 lines closed keep the layer
		local birchOd = stateFor({ four, { row(0) } }, "birch", { mode = "overdrive", need = 0.02 })
		closeK(birchOd, 1)
		closeK(birchOd, 2)
		closeK(birchOd, 3)
		t.expect(birchOd.layer).toBe(1)
		-- a switch mid-attempt on no-fail ice changes nothing; on Amber it applies
		TraceLogic.setMode(birchOd, "low")
		t.expect(birchOd.mode).toBe("normal")
		local am = stateFor({ four }, "amber", { mode = "normal", need = 0.02 })
		TraceLogic.setMode(am, "overdrive")
		t.expect(am.mode).toBe("overdrive")
		t.expect(close(am.need, 0.02 / 1.5, 1e-9)).toBe(true)
	end)

	t.test("OVH-02-AC7 (TraceLogic part): a last layer burst in Overdrive marks the crack", function()
		local four = { row(-0.9), row(-0.3), row(0.3), row(0.9) }
		local od = stateFor({ four }, "amber", { mode = "overdrive", need = 0.02 })
		closeK(od, 1)
		closeK(od, 2)
		closeK(od, 3)
		t.expect(TraceLogic.complete(od)).toBe(false)
		closeK(od, 4)
		t.expect(TraceLogic.complete(od)).toBe(true)
		t.expect(od.odLast).toBe(true)
		-- it survives a re-sync (the server's snapshot)
		local snap = TraceLogic.snapshot(od)
		t.expect(snap.odLast).toBe(true)
	end)

	t.test("OVH-04-AC1: the R45 bands from the fixture heaters and blocks", function()
		local function p(tier: number, biome: string, cls: string): number
			local need = IceLogic.requiredHeat(biome, cls)
			return IceLogic.heaterHeat(tier) / IceLogic.fullHeat(cls, need)
		end
		-- Magma Cannon (tier 5, 1K) on a Birch Small: P 100, brittle
		t.expect(close(p(5, "birch", "small"), 100, 1e-6)).toBe(true)
		t.expect(OverheatLogic.band(p(5, "birch", "small"))).toBe("brittle")
		-- Comet Torch (tier 8, 30K): Birch Small P 3,000 shatter, Birch Large P 300 brittle
		t.expect(OverheatLogic.band(p(8, "birch", "small"))).toBe("shatter")
		t.expect(close(p(8, "birch", "large"), 300, 1e-6)).toBe(true)
		t.expect(OverheatLogic.band(p(8, "birch", "large"))).toBe("brittle")
		-- Divine Sun (tier 12, 3M) on an Amber Core: P 2,000 shatter
		t.expect(close(p(12, "amber", "core"), 2000, 1e-6)).toBe(true)
		t.expect(OverheatLogic.band(p(12, "amber", "core"))).toBe("shatter")
		t.expect(OverheatLogic.band(99)).toBe("fair")
		t.expect(OverheatLogic.band(999)).toBe("brittle")
		t.expect(OverheatLogic.band(0 / 0)).toBe("fair")
		-- Core Ice is never brittle. Outside the Low introduction, brittle ice still has no meter.
		t.expect(OverheatLogic.tool({ zone = "amber", kind = "core", ratio = 5000 }).band).toBe("fair")
		t.expect(OverheatLogic.meter(OverheatLogic.tool({ zone = "coral", ratio = 100 }))).toBe(nil)
		t.expect(OverheatLogic.meter(OverheatLogic.tool({ zone = "amber", ratio = 1000 }))).toBe(nil)
		-- the mode never changes the band
		local s = stateFor({ { row(0) } }, "amber", { ratio = 100, mode = "overdrive" })
		t.expect(TraceLogic.band(s)).toBe("brittle")
		t.expect(TraceLogic.shatterReady(s)).toBe(false)
	end)

	t.test("R45 rev 136: instant layers only on weak ice (P >= instantFrom); Magma in Pine never", function()
		local function p(tier: number, biome: string, cls: string, bonus: number?): number
			local need = IceLogic.requiredHeat(biome, cls)
			local heat = math.floor(IceLogic.heaterHeat(tier) * (1 + (bonus or 0)) + 1e-6)
			return heat / IceLogic.fullHeat(cls, need)
		end
		t.expect(OverheatLogic.INSTANT_FROM).toBe(EconomyData.overheat.instantFrom)
		t.expect(OverheatLogic.weak(OverheatLogic.INSTANT_FROM - 1e-6)).toBe(false)
		t.expect(OverheatLogic.weak(OverheatLogic.INSTANT_FROM)).toBe(true)
		t.expect(OverheatLogic.weak(nil)).toBe(false)
		t.expect(OverheatLogic.weak(0 / 0)).toBe(false)
		-- review 2026-12-08 low 6: a malformed instantFrom fails closed (no instant layers), a valid one is kept
		t.expect(select(2, OverheatLogic.instantFromOf(EconomyData.overheat.instantFrom))).toBe(true)
		t.expect((OverheatLogic.instantFromOf(30))).toBe(30)
		t.expect((OverheatLogic.instantFromOf(nil))).toBe(OverheatLogic.INSTANT_FALLBACK)
		for _, bad in { 0 / 0, math.huge, -math.huge, 0, -5, "30", true, {} } :: { any } do
			local v, ok = OverheatLogic.instantFromOf(bad)
			t.expect(ok).toBe(false)
			t.expect(v).toBe(OverheatLogic.INSTANT_FALLBACK)
		end
		t.expect(OverheatLogic.INSTANT_FALLBACK).toBe(math.huge)
		-- the owner's case: the Magma Cannon (tier 5) in Pine Gorge, Small, even at the +100 % Heat cap
		local magma = p(5, "pine", "small", EconomyData.heat.cap)
		t.expect(close(magma, 1000 * 2 / 300, 1e-6)).toBe(true)
		t.expect(OverheatLogic.tool({ zone = "pine", ratio = magma }).weak).toBe(false)
		-- every zone with the heater bought half way through it (k + 2) at the Heat cap stays below
		for zi = 1, 8 do
			local biome = EconomyData.zones[zi].id
			local tier = math.min(zi + 2, #EconomyData.heaters)
			t.expect(p(tier, biome, "small", EconomyData.heat.cap) < OverheatLogic.INSTANT_FROM).toBe(true)
		end
		-- one zone back (k + 3, no bonus) is weak; Core Ice keeps the dwell rule
		t.expect(OverheatLogic.weak(p(7, "pine", "small"))).toBe(true)
		t.expect(OverheatLogic.tool({ kind = "core" }).weak).toBe(true)
		-- a layer under INSTANT_SECONDS of dwell (NEED 0.05: 0.63 s) is instant only with a weak tool
		local fair = stateFor({ { row(0) } }, "pine", { ratio = magma })
		t.expect(TraceLogic.layerDwell(fair) < Trace.INSTANT_SECONDS).toBe(true)
		t.expect(TraceLogic.instant(fair)).toBe(false)
		local weak = stateFor({ { row(0) } }, "pine", { ratio = OverheatLogic.INSTANT_FROM })
		t.expect(TraceLogic.instant(weak)).toBe(true)
		-- the client learns it from the server's tool (traceSync), and a snapshot keeps it
		t.expect(OverheatLogic.fromWire(OverheatLogic.tool({ ratio = 40 })).weak).toBe(true)
		t.expect(OverheatLogic.fromWire({ weak = "yes" }).weak).toBe(false)
		local copy = TraceLogic.state({ { row(0) } }, ONE, NEED, CONTACT)
		TraceLogic.restore(copy, TraceLogic.snapshot(weak))
		t.expect(TraceLogic.instant(copy)).toBe(true)
	end)

	t.test("OVH-04-AC1: a brittle seam only melts where touched", function()
		local s = stateFor({ { row(-0.3), row(0.3) }, { row(0) } }, "amber", { ratio = 100, need = 0.02 })
		TraceLogic.sample(s, 0, -0.3, Trace.START)
		still(s, 0, -0.3, 0.8)
		local l = s.layers[1][1]
		t.expect(l.open > 0 and l.open < #l.melt).toBe(true)
		t.expect(l.melt[1]).toBe(0)
		closeK(s, 1)
		t.expect(l.open).toBe(0)
		t.expect(s.layer).toBe(1)
	end)

	t.test("OVH-04: one pass on long brittle seams, with coverage and server time still required", function()
		for _, zone in { "birch", "amber", "coral" } do
			local function make(ratio: number, kind: string?): any
				return stateFor({ { row(0) } }, zone, { ratio = ratio, mode = "low", need = 0.28, kind = kind })
			end
			local predicted = make(100)
			t.expect(TraceLogic.layerDwell(predicted) > Trace.INSTANT_SECONDS).toBe(true)
			local first = sweep(predicted, 0, 0.35, { x0 = -1.5, speed = 6 })
			local server = make(100)
			TraceLogic.replay(server, first, 0.35)
			t.expect(TraceLogic.progress(server) > 0.55).toBe(true)
			t.expect(TraceLogic.complete(server)).toBe(false)
			t.expect(TraceLogic.complete(predicted)).toBe(false)
			local last = sweep(predicted, 0, 0.15, { cont = true, x0 = 0.6, speed = 6 })
			TraceLogic.replay(server, last, 0.15)
			t.expect(TraceLogic.complete(server)).toBe(true)
			t.expect(TraceLogic.complete(predicted)).toBe(true)
			for _, slow in { make(99), make(100, "core") } do
				TraceLogic.replay(slow, first, 0.35)
				TraceLogic.replay(slow, last, 0.15)
				t.expect(TraceLogic.complete(slow)).toBe(false)
			end
			local rushed = make(999)
			TraceLogic.replay(rushed, first, 0.02)
			TraceLogic.replay(rushed, last, 0.01)
			t.expect(TraceLogic.complete(rushed)).toBe(false)
		end
	end)

	t.test("OVH-04-AC1: speed and thaw factor do not change the heater band", function()
		local need = IceLogic.requiredHeat("birch", "small")
		local full = IceLogic.fullHeat("small", need)
		for _, ratio in { 99, 100, 999, 1000, 2000, 3000 } do
			for _, speed in { 1, 2.5 } do
				for _, factor in { 1, 0.6, 1.5 } do
					local thaw = IceLogic.thaw({
						assist = require(Shared.Logic.ThawAssist).player({}),
						layout = IceLogic.layout("common", 106, "small", "birch"),
						rarity = "common",
						seed = 106,
						cls = "small",
						biome = "birch",
						need = need,
						heat = full * ratio,
						speed = speed,
						width = 1,
						factor = factor,
						face = Vector2.new(4, 4),
					})
					t.expect(thaw.ratio).toBe(ratio)
					local expected = if ratio < 100 then "fair" elseif ratio < 1000 then "brittle" else "shatter"
					for _, mode in { "low", "normal", "overdrive" } do
						local s = stateFor({ { row(0) } }, "birch", { ratio = thaw.ratio, mode = mode })
						t.expect(TraceLogic.band(s)).toBe(expected)
					end
				end
			end
		end
	end)

	t.test("OVH-04-AC1: a shatter tool cracks the block on the first face sample", function()
		for _, ratio in { 2000, 3000 } do
			local s = stateFor({ { row(-0.3), row(0.3) }, { row(0) } }, "amber", { ratio = ratio, need = 10 })
			t.expect(TraceLogic.shatterReady(s)).toBe(true)
			TraceLogic.sample(s, 1.9, 1.9, Trace.START)
			t.expect(TraceLogic.shatterReady(s)).toBe(false)
			t.expect(TraceLogic.complete(s)).toBe(true)
			t.expect(TraceLogic.progress(s)).toBe(1)
		end
		-- off the face nothing happens
		local off = stateFor({ { row(0) } }, "amber", { ratio = 3000 })
		TraceLogic.sample(off, 2.5, 0, Trace.START)
		t.expect(TraceLogic.complete(off)).toBe(false)
		t.expect(TraceLogic.shatterReady(off)).toBe(true)
		TraceLogic.setTool(off, OverheatLogic.tool({ zone = "amber", ratio = 1 }))
		t.expect(TraceLogic.shatterReady(off)).toBe(false)
	end)

	t.test("OVH-01: a re-sync carries the tool, mode and meter (client takes the server's)", function()
		local server = stateFor({ { row(0) } }, "pine", { mode = "overdrive" })
		sweep(server, 1.2, 1)
		local snap = TraceLogic.snapshot(server)
		local client = TraceLogic.state({ { row(0) } }, ONE, 0.01, CONTACT)
		TraceLogic.restore(client, snap)
		t.expect(client.mode).toBe("overdrive")
		t.expect(client.meter ~= nil).toBe(true)
		t.expect(client.meter.cap).toBe(7)
		t.expect(close(client.meter.heat, server.meter.heat, 1e-9)).toBe(true)
		t.expect(close(client.need, server.need, 1e-9)).toBe(true)
		t.expect(PowerLogic.toWire(client.mode)).toBe(3)
	end)
end
