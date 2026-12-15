--!strict
-- ZON-07 co-thaw and COR-01 Core Ice (GAME_SPEC R31, R12, R35 Core Ice; spec rev 93). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau CoThaw.spec`.
--
-- ZON-07-AC2: only Titan and Core blocks of shared zone blocks in zones 6-8 take helpers; a block whose
-- reserver turned Helpers off, or with 2 helpers, refuses with `helpers`; Warm Hands at 25 helped; the
-- setting defaults on. ZON-07-AC1 (offline part of the multiplayer rule, Logic/CoThawLogic with
-- TraceLogic): a line advanced by another player in the last 2 s is refused, each helper melts at its
-- own seconds per spot, what one melts reaches everyone's melt (a closed layer moves everyone on), the
-- closer of a line completes it (the helper reward). COR-01-AC1 (offline): two players tracing different
-- lines are both contributors and are rewarded once; a watcher is not; 25 % of the total length counts.
-- Logic/CoreIceLogic: the clock, the fade, the Coins floor, one rare reward per event, the order.
-- The Grotto glow choice (ZON-07-AC3 logic part).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Titles = require(Shared.Config.Titles) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local DataFolder = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Data")
local Template = require(DataFolder:WaitForChild("Template")) :: any

local ONE = Vector2.new(1, 1)
local CONTACT = 0.06

local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

-- three parallel lines in layer 1, one in layer 2 (far enough apart that a spot touches one only)
local function layout(): { { any } }
	return {
		{
			seamOf({ Vector2.new(-1.5, -1.2), Vector2.new(1.5, -1.2) }),
			seamOf({ Vector2.new(-1.5, 0), Vector2.new(1.5, 0) }),
			seamOf({ Vector2.new(-1.5, 1.2), Vector2.new(1.5, 1.2) }),
		},
		{ seamOf({ Vector2.new(-1.5, 0.6), Vector2.new(1.5, 0.6) }) },
	}
end

local function sumOf(l: any): number
	local s = 0
	for _, m in l.melt do
		s += math.min(m, 1)
	end
	return s
end

-- A client-side copy of a server state (the same lines, need and contact) at its current melt: the
-- hand traces it and returns the samples the client would report.
local function mirror(s: any): any
	local layers = {}
	for i, lines in s.layers do
		layers[i] = {}
		for k, l in lines do
			local pts = {}
			for j = 1, #l.xs do
				pts[j] = Vector2.new(l.xs[j] / s.sx, l.ys[j] / s.sy)
			end
			layers[i][k] = seamOf(pts)
		end
	end
	local c = TraceLogic.state(layers, Vector2.new(s.sx, s.sy), s.need, s.contact, false, 0)
	TraceLogic.restore(c, TraceLogic.snapshot(s))
	c.contact = s.contact
	return c
end

-- The server side of one report: lock, replay (bank large enough), spread. Returns the lines closed.
local function report(share: any, who: any, s: any, flat: { number }, now: number): number
	CoThawLogic.lock(share, who, s, now)
	TraceLogic.replay(s, flat, 1e6)
	return CoThawLogic.spread(share, who, s, now)
end

-- A participant tracing line k of its current layer: the client copy's samples, replayed on the server.
local function traceLine(share: any, who: any, s: any, k: number, now: number, pace: number?): number
	local c = mirror(s)
	local flat = TraceHand.pass(c, k, { pace = pace or 0.8 })
	return report(share, who, s, flat, now)
end

-- A server state for one participant on the shared layout at its own seconds per spot.
local function stateFor(need: number): any
	return TraceLogic.state(layout(), ONE, need, CONTACT, false, 0)
end

-- F-g (two-client Studio batch 2026-12-09): `players` tracing the shared layout in lockstep. Each frame
-- every honest hand (TraceHand) takes a sample on its own client copy; every ROUND frames all reports
-- reach the server, in turn first (the arrival order changes nothing), then each client takes the
-- server's melt and, with `steer`, the holds of its traceSync (spec rev 161b: CoThawLogic.heldLines ->
-- readHeld -> heldAt -> TraceLogic.setHeld, as Systems/Ice and BeamController do). Without `steer`
-- the client is never told, as before rev 161b. Counts the rounds, the rounds in which one or several
-- players advanced, each player's work, and `creep`: a client copy that melted a line someone else
-- held (its own prediction; the server melts nothing there and its next sync pulls it back).
type Lockstep = {
	rounds: number,
	both: number,
	one: number,
	creep: number,
	done: boolean,
	work: { [string]: number },
}
local ROUND = 6

local function lockstep(players: { string }, steer: boolean): Lockstep
	local sv: { [string]: any } = {}
	for _, who in players do
		sv[who] = stateFor(0.4)
	end
	local share = CoThawLogic.newShare(sv[players[1]], players[1])
	for i = 2, #players do
		CoThawLogic.attach(share, players[i], sv[players[i]])
	end
	local cl: { [string]: any }, hands: { [string]: any } = {}, {}
	for _, who in players do
		cl[who] = mirror(sv[who])
		hands[who] = TraceHand.new()
	end
	local run: Lockstep = { rounds = 0, both = 0, one = 0, creep = 0, done = false, work = {} }
	local now = 0
	for round = 1, 400 do
		-- the lines another player holds at the round's start, on each client copy, and their melt
		local heldMelt: { [string]: { [any]: number } } = {}
		for _, who in players do
			local c = cl[who]
			local sums: { [any]: number } = {}
			for k, l in c.layers[c.layer] do
				if CoThawLogic.heldByOther(share, who, c.layer, k, now) then
					sums[l] = sumOf(l)
				end
			end
			heldMelt[who] = sums
		end
		local flats: { [string]: { number } } = {}
		for _, who in players do
			flats[who] = {}
		end
		for _ = 1, ROUND do
			now += 1 / 60
			for _, who in players do
				local c = cl[who]
				local u, v, d = TraceHand.next(c, hands[who], 1 / 60)
				TraceLogic.sample(c, u, v, d)
				local f = flats[who]
				table.insert(f, u)
				table.insert(f, v)
				table.insert(f, d)
			end
		end
		for _, who in players do
			for l, s0 in heldMelt[who] do
				if sumOf(l) > s0 + 1e-9 then
					run.creep += 1
				end
			end
		end
		local order = table.clone(players)
		if round % 2 == 0 then
			table.sort(order, function(a: string, b: string): boolean
				return a > b
			end)
		end
		local advanced = 0
		for _, who in order do
			local w0 = CoThawLogic.workOf(share, who).length
			report(share, who, sv[who], flats[who], now)
			if CoThawLogic.workOf(share, who).length > w0 + 1e-12 then
				advanced += 1
			end
		end
		if advanced >= 2 then
			run.both += 1
		elseif advanced == 1 then
			run.one += 1
		end
		run.rounds = round
		if TraceLogic.complete(sv[players[1]]) then
			run.done = true
			break
		end
		for _, who in players do
			local c = mirror(sv[who])
			if steer then
				local wire = CoThawLogic.heldLines(share, who, c.layer, now)
				TraceLogic.setHeld(c, CoThawLogic.heldAt(CoThawLogic.readHeld(wire, now), now))
			end
			cl[who] = c
		end
	end
	for _, who in players do
		run.work[who] = CoThawLogic.workOf(share, who).length
	end
	return run
end

return function(t: any)
	t.test("ZON-07-AC2 only Titan and Core zone blocks in Grotto, Polar and the Sanctuary take helpers", function()
		local zones = { grotto = true, polar = true, sanctum = true }
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				for _, shared in { true, false } do
					local want = shared and zones[b.id] == true and (cls.id == "titan" or cls.id == "core")
					t.expect(CoThawLogic.eligible(b.id, cls.id, shared)).toBe(want)
				end
			end
			t.expect(CoThawLogic.zoneGlows(b.id)).toBe(b.id == "grotto")
		end
		-- the lobby (Core Ice) is not a co-thaw zone: its block has its own rules (every tracer joins)
		t.expect(CoThawLogic.eligible(CoreIceLogic.LOBBY, "core", true)).toBe(false)
	end)

	t.test("ZON-07-AC2 Helpers off or two helpers refuse with `helpers`; other blocks stay `reserved`", function()
		local function r(eligible: boolean, on: boolean, count: number, already: boolean): any
			return CoThawLogic.joinRefusal({ eligible = eligible, helpersOn = on, count = count, already = already })
		end
		t.expect(r(true, true, 0, false)).toBe(nil)
		t.expect(r(true, true, 1, false)).toBe(nil)
		t.expect(r(true, true, 2, false)).toBe("helpers") -- a third helper
		t.expect(r(true, false, 0, false)).toBe("helpers") -- the reserver turned helpers off
		t.expect(r(false, true, 0, false)).toBe("reserved") -- not a co-thaw block
		t.expect(r(true, true, 2, true)).toBe(nil) -- a helper re-entering keeps its place
		t.expect(CoThawLogic.MAX_HELPERS).toBe(2)
	end)

	t.test("ZON-07-AC2 the Helpers setting defaults on; Warm Hands at 25 helped, Helping Hand at 1", function()
		t.expect(Template.settings.helpers).toBe(true)
		t.expect(Titles.LIVE.cothaw).toBe(true)
		t.expect(Titles.LIVE.core).toBe(true)
		local function profile(helped: number): any
			local p = table.clone(Template)
			p.stats = table.clone(Template.stats)
			p.stats.helped = helped
			p.titles = { owned = {}, equipped = "" }
			return p
		end
		local warm, hand = Titles.byId.warmHands, Titles.byId.helpingHand
		t.expect(TitleLogic.earned(profile(24), warm)).toBe(false)
		t.expect(TitleLogic.earned(profile(25), warm)).toBe(true)
		t.expect(TitleLogic.earned(profile(0), hand)).toBe(false)
		t.expect(TitleLogic.earned(profile(1), hand)).toBe(true)
	end)

	t.test("ZON-07-AC1 offline: a line another player advanced in the last 2 s melts nothing for a helper", function()
		local a, b = stateFor(0.4), stateFor(0.4)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		-- A melts part of line 2 (a short held spot) at t = 10
		local u, v = TraceHand.at(a, 1, 2, 1.0)
		local held = { u, v, Trace.START }
		for _ = 1, 40 do
			table.insert(held, u)
			table.insert(held, v)
			table.insert(held, 1 / 60)
		end
		report(share, "A", a, held, 10)
		local before = sumOf(a.layers[1][2])
		t.expect(before > 0).toBe(true)
		t.expect(sumOf(b.layers[1][2])).toBe(before) -- B sees A's melt
		-- B holds the same spot 1 s later: refused (the line is A's), nothing melts anywhere
		local bu, bv = TraceHand.at(b, 1, 2, 2.0)
		local bheld = { bu, bv, Trace.START }
		for _ = 1, 60 do
			table.insert(bheld, bu)
			table.insert(bheld, bv)
			table.insert(bheld, 1 / 60)
		end
		report(share, "B", b, bheld, 11)
		t.expect(sumOf(b.layers[1][2])).toBe(before)
		t.expect(sumOf(a.layers[1][2])).toBe(before)
		t.expect(CoThawLogic.workOf(share, "B").length).toBe(0)
		t.expect(CoThawLogic.heldByOther(share, "B", 1, 2, 11.5)).toBe(true)
		-- 2 s after A's last advance the line is free for B
		t.expect(CoThawLogic.heldByOther(share, "B", 1, 2, 12.01)).toBe(false)
		report(share, "B", b, bheld, 12.5)
		t.expect(sumOf(b.layers[1][2]) > before).toBe(true)
		t.expect(sumOf(a.layers[1][2])).toBe(sumOf(b.layers[1][2]))
		-- and now A is refused on it for 2 s
		t.expect(CoThawLogic.heldByOther(share, "A", 1, 2, 13)).toBe(true)
	end)

	t.test("ZON-07-AC1 offline: each participant melts at its own seconds per spot", function()
		local fast, slow = stateFor(1.0), stateFor(2.0)
		local share = CoThawLogic.newShare(fast, "A")
		CoThawLogic.attach(share, "B", slow)
		local function hold(s: any, k: number): { number }
			local u, v = TraceHand.at(s, 1, k, 1.5)
			local flat = { u, v, Trace.START }
			for _ = 1, 45 do -- 0.75 s: past the 0.4 s warm-up, short of closing either spot
				table.insert(flat, u)
				table.insert(flat, v)
				table.insert(flat, 1 / 60)
			end
			return flat
		end
		report(share, "A", fast, hold(fast, 1), 1)
		report(share, "B", slow, hold(slow, 3), 1)
		local a1, b3 = sumOf(fast.layers[1][1]), sumOf(fast.layers[1][3])
		t.expect(a1 > 0 and b3 > 0).toBe(true)
		-- the same beam time melts half as much at twice the seconds per spot
		t.expect(math.abs(b3 * 2 - a1) < 1e-6).toBe(true)
	end)

	t.test("A teammate bursting the layer clears my old spot before sync", function()
		local a, b = stateFor(1), stateFor(1)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		for _, k in { 2, 3 } do
			t.expect(traceLine(share, "A", a, k, k)).toBe(1)
		end
		TraceLogic.sample(b, -0.66, -1.2, 0.08)
		assert(b.hit == 1 and b.hitS > 0 and TraceLogic.spotShare(b) > 0, "missing warm-up on first layer")
		t.expect(traceLine(share, "A", a, 1, 4)).toBe(1)
		local fresh = stateFor(1)
		TraceLogic.restore(fresh, TraceLogic.syncPayload(b, {}))
		for _, s in { b, fresh } do
			assert(s.layer == 2 and s.onFor == 0, "old warm-up carried into layer two")
			assert(s.hit == 0 and s.hitS == 0 and TraceLogic.spotShare(s) == nil, "old spot survived shared burst")
			assert(sumOf(s.layers[2][1]) == 0, "unearned heat on new layer")
		end
	end)

	t.test("ZON-07-AC1 offline: helpers close their own lines; a closed layer moves everyone on", function()
		local a, b, c = stateFor(0.3), stateFor(0.45), stateFor(0.6)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		CoThawLogic.attach(share, "C", c)
		t.expect(traceLine(share, "A", a, 1, 1)).toBe(1)
		t.expect(traceLine(share, "B", b, 2, 1)).toBe(1)
		t.expect(a.layer).toBe(1)
		t.expect(traceLine(share, "C", c, 3, 1)).toBe(1)
		-- layer 1 closed under C: everyone is on layer 2
		t.expect(a.layer).toBe(2)
		t.expect(b.layer).toBe(2)
		t.expect(c.layer).toBe(2)
		t.expect(CoThawLogic.fullLine(share, "B")).toBe(true)
		t.expect(CoThawLogic.fullLine(share, "C")).toBe(true)
		-- B closes the last layer: the block (the reserver's melt) is complete
		t.expect(traceLine(share, "B", b, 1, 5)).toBe(1)
		t.expect(TraceLogic.complete(a)).toBe(true)
		t.expect(TraceLogic.complete(c)).toBe(true)
		t.expect(CoThawLogic.workOf(share, "B").lines).toBe(2)
		t.expect(CoThawLogic.workOf(share, "A").lines).toBe(1)
		-- a participant who leaves keeps the work it did
		CoThawLogic.detach(share, "C")
		t.expect(CoThawLogic.fullLine(share, "C")).toBe(true)
		t.expect(share.states.C).toBe(nil)
	end)

	-- F-g (two-client Studio batch 2026-12-09, Low: "two tracers in lockstep on one line do not progress").
	-- The rule stays (rev 93: a line belongs for 2 s to whoever last advanced it). Root cause: only the
	-- server knew the holds. The second tracer's own prediction kept melting the held line (`creep`), the
	-- server melted nothing there and each re-sync pulled it back, and nothing moved its beam: in
	-- lockstep two beams gave one player's progress, never both in one round, so a hand that gives up on
	-- a line after a few passes left lines part-melted (the QA's 0.6). Rev 161b: every traceSync carries
	-- the holds, the client skips and dims those lines, and the honest hand takes a free one.
	t.test("F-g offline: in lockstep the holder's line always advances; the second beam melts nothing on it", function()
		local solo = lockstep({ "A" }, false)
		local ls = lockstep({ "A", "B" }, false)
		print(
			`[F-g] solo {solo.rounds} rounds; lockstep {ls.rounds} rounds, both {ls.both}, one {ls.one}, creep {ls.creep}, A {ls.work.A}, B {ls.work.B}`
		)
		t.expect(solo.done and ls.done).toBe(true)
		-- one holder per line: never two players advancing in the same round, and the holder never stalls
		-- (the lockstep pair is exactly as fast as one tracer)
		t.expect(ls.both).toBe(0)
		t.expect(ls.rounds).toBe(solo.rounds)
		-- the second tracer, not told, predicted melt on the held line (the creep the next sync pulls back)
		t.expect(ls.creep > 0).toBe(true)
	end)

	t.test("F-g offline (rev 161b): told the holds, the second tracer takes a free line and both progress", function()
		local solo = lockstep({ "A" }, false)
		local st = lockstep({ "A", "B" }, true)
		print(
			`[F-g] steered {st.rounds} rounds (solo {solo.rounds}), both {st.both}, one {st.one}, creep {st.creep}, A {st.work.A}, B {st.work.B}`
		)
		t.expect(st.done).toBe(true)
		t.expect(st.creep).toBe(0) -- its prediction never melts a held line: no creep, no pull-back
		t.expect(st.both > 0).toBe(true) -- both beams advance in the same rounds
		t.expect(st.work.A > 0 and st.work.B > 0).toBe(true)
		t.expect(st.rounds < solo.rounds).toBe(true)
	end)

	t.test("F-g offline (rev 161b): the holds a traceSync carries, read and applied on the client", function()
		local a, b = stateFor(0.4), stateFor(0.4)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		local u, v = TraceHand.at(a, 1, 2, 1.0)
		local held = { u, v, Trace.START }
		for _ = 1, 40 do
			table.insert(held, u)
			table.insert(held, v)
			table.insert(held, 1 / 60)
		end
		report(share, "A", a, held, 10)
		-- the holder is told nothing about its own line; anyone else gets { line, seconds left }
		t.expect(#CoThawLogic.heldLines(share, "A", 1, 10.5)).toBe(0)
		local wire = CoThawLogic.heldLines(share, "B", 1, 10.5)
		t.expect(`{wire[1]} {wire[2]} {#wire}`).toBe("2 1.5 2")
		t.expect(#CoThawLogic.heldLines(share, "B", 1, 12.01)).toBe(0) -- the hold ended
		t.expect(#CoThawLogic.heldLines(share, "B", 2, 10.5)).toBe(0) -- another layer
		-- the client: line -> the end of its hold on its own clock; malformed entries are left out
		local at = CoThawLogic.readHeld(wire, 100)
		t.expect(at[2]).toBe(101.5)
		t.expect(table.concat(CoThawLogic.heldAt(at, 101), ",")).toBe("2")
		t.expect(#CoThawLogic.heldAt(at, 101.6)).toBe(0)
		t.expect(next(CoThawLogic.readHeld({ 0, 1, 2.5, 1, "x", 1, 3, 0 / 0, 99, 1, 4, -1 } :: { any }, 0))).toBe(nil)
		t.expect(next(CoThawLogic.readHeld("held", 0))).toBe(nil)
		-- the server sees B's beam on the held line before the replay (and tells B at once)
		CoThawLogic.lock(share, "B", b, 11)
		t.expect(TraceLogic.onBlocked(b, held)).toBe(true)
		CoThawLogic.spread(share, "B", b, 11)
		CoThawLogic.lock(share, "A", a, 11)
		t.expect(TraceLogic.onBlocked(a, held)).toBe(false)
		CoThawLogic.spread(share, "A", a, 11)
		-- the client copy skips and dims the held line; a spot held there melts nothing
		local c = mirror(b)
		table.clear(c.dirty)
		t.expect(TraceLogic.setHeld(c, CoThawLogic.heldAt(at, 101))).toBe(true)
		t.expect(c.dirty[c.layers[1][2]]).toBe(true) -- drawn again (faint)
		t.expect(`{TraceLogic.held(c, 1)} {TraceLogic.held(c, 2)} {TraceLogic.held(c, 3)}`).toBe("false true false")
		t.expect(TraceLogic.setHeld(c, { 2 })).toBe(false)
		local s0 = sumOf(c.layers[1][2])
		for i = 1, #held - 2, 3 do
			TraceLogic.sample(c, held[i], held[i + 1], held[i + 2])
		end
		t.expect(sumOf(c.layers[1][2])).toBe(s0)
		-- the hold ends: the line takes the beam again and is drawn again
		table.clear(c.dirty)
		t.expect(TraceLogic.setHeld(c, {})).toBe(true)
		t.expect(c.dirty[c.layers[1][2]]).toBe(true)
		t.expect(TraceLogic.held(c, 2)).toBe(false)
		t.expect(c.blocked).toBe(nil)
	end)

	t.test("F-g offline (rev 161b): a report that only warmed a line never pulls the shared melt back", function()
		local a, b = stateFor(0.4), stateFor(0.4)
		local share = CoThawLogic.newShare(a, "A")
		CoThawLogic.attach(share, "B", b)
		local u, v = TraceHand.at(a, 1, 2, 1.0)
		local held = { u, v, Trace.START }
		for _ = 1, 40 do
			table.insert(held, u)
			table.insert(held, v)
			table.insert(held, 1 / 60)
		end
		report(share, "A", a, held, 10)
		local before = sumOf(a.layers[1][2])
		t.expect(before > 0).toBe(true)
		-- B's copy of the line lags (as if it missed a copy) and B's report only marks it changed (a warm-up
		-- glow): nothing of it is B's work, lock or melt to copy
		local bl = b.layers[1][2]
		for j in bl.melt do
			bl.melt[j] = 0
		end
		bl.open = #bl.melt
		b.dirty[bl] = true
		CoThawLogic.spread(share, "B", b, 20)
		t.expect(sumOf(a.layers[1][2])).toBe(before)
		t.expect(CoThawLogic.workOf(share, "B").length).toBe(0)
		t.expect(CoThawLogic.heldByOther(share, "A", 1, 2, 20)).toBe(false) -- B took no lock
	end)

	t.test("COR-01-AC1 offline: two players on different lines are contributors; a watcher is not", function()
		local seed = 4242
		local lay = IceLogic.layout(CoreIceLogic.RARITY, seed, CoreIceLogic.CLASS, CoreIceLogic.LOBBY)
		local thaw = IceLogic.thaw({
			rarity = CoreIceLogic.RARITY,
			seed = seed,
			cls = CoreIceLogic.CLASS,
			biome = CoreIceLogic.LOBBY,
			need = 500,
			heat = 500,
			speed = 1,
			width = 1,
			factor = 1,
			assist = ThawAssist.player(nil),
			face = Vector2.new(6, 6),
			layout = lay,
		})
		local contact = TraceLogic.contact(thaw.thick, 80, thaw.zone)
		local canon = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, thaw.initial)
		local share = CoThawLogic.newShare(canon, "core")
		local p1 = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, 0)
		local p2 = TraceLogic.state(thaw.layers, thaw.scale, thaw.need * 1.5, contact, false, 0)
		CoThawLogic.attach(share, "P1", p1)
		CoThawLogic.attach(share, "P2", p2)
		t.expect(#canon.layers[1] >= 2).toBe(true)
		t.expect(traceLine(share, "P1", p1, 1, 1)).toBe(1)
		t.expect(traceLine(share, "P2", p2, 2, 1)).toBe(1)
		t.expect(CoThawLogic.contributor(share, "P1")).toBe(true)
		t.expect(CoThawLogic.contributor(share, "P2")).toBe(true)
		t.expect(CoThawLogic.contributor(share, "watcher")).toBe(false)
		-- the reward pass sees each contributor once (workers), never the canon or a watcher
		local seen: { [string]: number } = {}
		for _, who in CoThawLogic.workers(share) do
			seen[who] = (seen[who] or 0) + 1
		end
		t.expect(seen.P1).toBe(1)
		t.expect(seen.P2).toBe(1)
		t.expect(seen.watcher).toBe(nil)
		t.expect(seen.core).toBe(nil)
		local online = { P1 = true, P2 = true, watcher = true }
		local function present(who: string): boolean
			return online[who] == true
		end
		t.expect(CoThawLogic.participants(share, present)).toBe(2)
		CoThawLogic.detach(share, "P1")
		t.expect(CoThawLogic.participants(share, present)).toBe(2)
		online.P1 = false
		t.expect(CoThawLogic.participants(share, present)).toBe(1)
		online.P2 = false
		t.expect(CoThawLogic.participants(share, present)).toBe(0)
		t.expect(#CoThawLogic.workers(share)).toBe(2)
		-- R12: 25 % of the total line length also makes a contributor, without a full line
		share.work.Q = { length = 0.25 * share.total, lines = 0 }
		share.work.R = { length = 0.24 * share.total, lines = 0 }
		t.expect(CoThawLogic.contributor(share, "Q")).toBe(true)
		t.expect(CoThawLogic.contributor(share, "R")).toBe(false)
	end)

	t.test("COR-01-AC2 offline: a solo player traces every line and completes the Core Ice", function()
		local seed = 777
		local lay = IceLogic.layout(CoreIceLogic.RARITY, seed, CoreIceLogic.CLASS, CoreIceLogic.LOBBY)
		local thaw = IceLogic.thaw({
			rarity = CoreIceLogic.RARITY,
			seed = seed,
			cls = CoreIceLogic.CLASS,
			biome = CoreIceLogic.LOBBY,
			need = 500,
			heat = 500,
			speed = 1,
			width = 1,
			factor = 1,
			assist = ThawAssist.player(nil),
			face = Vector2.new(6, 6),
			layout = lay,
		})
		local contact = TraceLogic.contact(thaw.thick, 80, thaw.zone)
		local canon = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, thaw.initial)
		local share = CoThawLogic.newShare(canon, "core")
		local solo = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, 0)
		CoThawLogic.attach(share, "S", solo)
		local now = 0
		for _ = 1, 200 do
			if TraceLogic.complete(canon) then
				break
			end
			local k = 0
			for i, l in solo.layers[solo.layer] do
				if l.open > 0 then
					k = i
					break
				end
			end
			if k == 0 then
				break
			end
			now += 3
			traceLine(share, "S", solo, k, now, 0.7)
		end
		t.expect(TraceLogic.complete(canon)).toBe(true)
		t.expect(CoThawLogic.contributor(share, "S")).toBe(true)
	end)

	t.test("COR-01 clock, fade, Coins floor, one rare reward per event, random order", function()
		-- spec rev 156: first at 5 min, then every 15 min (was 2 and 7)
		t.expect(CoreIceLogic.nextAt(nil)).toBe(300)
		t.expect(CoreIceLogic.nextAt(300)).toBe(1200)
		t.expect(CoreIceLogic.fades(0, 179.9)).toBe(false)
		t.expect(CoreIceLogic.fades(0, 180)).toBe(true)
		-- 3 min of income, at least 200 x the best zone's base income x the coin multiplier
		local birch = Biomes.byId.birch.rules.income
		t.expect(CoreIceLogic.coins(0, "birch", 1)).toBe(200 * birch)
		t.expect(CoreIceLogic.coins(0, "birch", 2)).toBe(400 * birch)
		t.expect(CoreIceLogic.coins(10 * birch, "birch", 1)).toBe(math.max(1800 * birch, 200 * birch))
		t.expect(CoreIceLogic.coins(0 / 0, "birch", 1)).toBe(200 * birch)
		t.expect(CoreIceLogic.bestZone({ birch = true, amber = true })).toBe("amber")
		t.expect(CoreIceLogic.bestZone(nil)).toBe(Biomes.starter.id)
		-- the first rare reward closes the event's rare: later rolls fall to the open tiers
		local seq = { "legendary", "epic", "mythic", "rare" }
		local i = 0
		local function roll(): string
			i += 1
			return seq[(i - 1) % #seq + 1]
		end
		local function id(r: string): string
			return r
		end
		local r1, rare1 = CoreIceLogic.pick(roll, id, false)
		t.expect(r1).toBe("legendary")
		t.expect(rare1).toBe(true)
		local r2, rare2 = CoreIceLogic.pick(roll, id, true)
		t.expect(r2).toBe("epic")
		t.expect(rare2).toBe(false)
		local r3, rare3 = CoreIceLogic.pick(roll, id, true) -- mythic is drawn again: rare
		t.expect(r3).toBe("rare")
		t.expect(rare3).toBe(false)
		-- the order is a permutation
		local list = { 1, 2, 3, 4, 5 }
		local out = CoreIceLogic.shuffle(list, Random.new(3))
		table.sort(out)
		t.expect(out).toEqual(list)
		t.expect(CoreIceLogic.countdown(65)).toBe("1:05")
	end)

	t.test("ZON-07-AC3 logic: the Grotto glow by rarity; Low effects only Epic+ and at most 12", function()
		local items = {}
		for n = 1, 20 do
			table.insert(items, { dist = 100 - n, tier = (n % 9) + 1 })
		end
		local full = CoThawLogic.glow(items, false)
		for n, it in items do
			t.expect(full[n]).toBe(if it.tier <= 3 then "faint" else "bright")
		end
		local low = CoThawLogic.glow(items, true)
		local count, far = 0, -1
		for n, how in low do
			count += 1
			t.expect(how).toBe("bright")
			t.expect(items[n].tier >= 4).toBe(true)
			far = math.max(far, items[n].dist)
		end
		t.expect(count <= CoThawLogic.LOW_MAX).toBe(true)
		-- every Epic+ block left out is farther than every one that glows
		for n, it in items do
			if it.tier >= 4 and low[n] == nil then
				t.expect(it.dist >= far).toBe(true)
			end
		end
	end)
end
