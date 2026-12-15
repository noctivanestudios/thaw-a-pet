--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pace = require(Shared.Logic.EventPace) :: any
local GreatLogic = require(Shared.Logic.GreatIceLogic) :: any
local Core = require(Shared.Logic.CoreIceLogic) :: any
local Great = require(Shared.Config.GreatIce) :: any

local Trace = require(Shared.Logic.TraceLogic) :: any

return function(t: any)
	t.test("Trace sync | the live spot keeps its location before the next input", function()
		local line = { points = { Vector2.new(-1, 0), Vector2.new(1, 0) }, cum = { 0, 2 }, length = 2 }
		local function fresh()
			return Trace.state({ { line } }, Vector2.new(1, 1), 1, 0.2)
		end
		local source = fresh()
		Trace.sample(source, -0.44, 0, 0.08)
		local payload = Trace.syncPayload(source, {})
		local copy = fresh()
		for _, reuse in { false, true } do
			if reuse then
				Trace.lift(copy)
				Trace.sample(copy, 0.6, 0, 0)
			end
			Trace.restore(copy, payload)
			assert(copy.hit == source.hit and copy.hitS == source.hitS, "beam jumped along the seam")
			assert(Trace.spotShare(copy) == Trace.spotShare(source), "wrong progress before replay")
		end
		local invalid: { any } = { false, 0 / 0, math.huge, -1, 1e6 }
		for _, bad in invalid do
			payload.hitS = bad
			Trace.restore(copy, payload)
			assert(copy.hitS == source.hitS, "invalid arc should use the projected last contact")
		end
		Trace.lift(source)
		Trace.restore(copy, Trace.snapshot(source))
		assert(copy.hit == 0 and copy.hitS == 0 and Trace.spotShare(copy) == nil, "stale contact after lift")
	end)

	t.test("Event ice | a change of worker count preserves local work during warm-up", function()
		local line = { points = { Vector2.new(-1, 0), Vector2.new(1, 0) }, cum = { 0, 2 }, length = 2 }
		for _, ratio in { 2, 0.5 } do
			local s = Trace.state({ { line } }, Vector2.new(1, 1), 1, 0.2)
			Trace.sample(s, 0, 0, 0.08)
			assert(s.held and s.melted == 0, "initial warm-up committed")
			local before = assert(Trace.spotShare(s), "missing initial spot")
			assert(math.abs(before - 0.08) < 1e-6, "wrong starting contact")
			Trace.rescaleEvent(s, ratio)
			assert(s.held and s.melted == 0 and s.need == ratio, "scaling changed warm-up")
			assert(math.abs(Trace.spotShare(s) - before) < 1e-6, "previous contact repriced at new difficulty")
			local copy = Trace.state({ { line } }, Vector2.new(1, 1), 1, 0.2)
			Trace.restore(copy, Trace.snapshot(s))
			for _, state in { s, copy } do
				Trace.sample(state, 0, 0, 0.05)
				local share = assert(Trace.spotShare(state), "missing spot after restore")
				assert(math.abs(share - (0.08 + 0.05 / ratio)) < 1e-6, "only new contact changes speed")
				local committed = state.melted
				Trace.rescaleEvent(state, 1 / ratio)
				assert(state.melted == committed and state.need == 1, "committed melt changed")
			end
		end
	end)

	t.test("Event ice | one fixed window from first melt, never from a join or phase change", function()
		for _, limit in { Core.THAW_LIMIT, Great.MAX_LIVE } do
			local state = Pace.new()
			assert(Pace.sample(state, 160, 50, 75, {}, function()
				return true
			end) == nil, "idle timer started")
			assert(Pace.start(state, 170, limit) == 170 + limit, "first deadline wrong")
			assert(Pace.start(state, 175, limit) == nil, "timer refreshed")
			assert(Pace.start(state, 170 + limit, limit) == nil, "timer restarted after expiry")
		end
		assert(Core.THAW_LIMIT == 300 and Great.MAX_LIVE == 600, "unexpected limit")
	end)

	t.test("COR-02 SCAR-06 | the same two contributors can change strength within one layer", function()
		for _, event in { Core, GreatLogic } do
			local state = Pace.new()
			local total, dwell = 36, 240
			local work = { A = { length = 0, lines = 0 }, B = { length = 0, lines = 0 } }
			local function bothPresent()
				return true
			end
			Pace.start(state, 100, 300)
			for tick, workers in { 2, 1, 2 } do
				local seconds = dwell / event.factor(dwell, state.workers)
				local delta = total * 3.5 / seconds
				work.A.length += delta
				work.B.length += if tick == 2 then delta / 50 else delta
				local count = Pace.sample(state, 100 + 4 * tick, total, seconds, work, bothPresent, 5, 1)
				t.expect(count).toBe(workers)
				t.expect(state.layer).toBe(1)
			end
		end
	end)

	t.test("Event ice | no increase for watchers, taps or disconnected workers", function()
		for _, base in { Core.STRENGTH.w1, Great.STRENGTH.w1 } do
			local state = Pace.new()
			Pace.start(state, 100, 300)
			local work = { leader = { length = 4, lines = 0 }, gone = { length = 4, lines = 1 } } :: { [string]: any }
			for i = 1, 16 do
				work[tostring(i)] = { length = i / 50, lines = 0 }
			end
			local function active(who: string): boolean
				return who ~= "gone"
			end
			assert(Pace.sample(state, 101, base, base, work, active) == nil, "premature rescale")
			assert(Pace.sample(state, 104, base, base, work, active) == 1, "bystanders inflated work")
			work.leader.length += 4
			work.helper = { length = 4, lines = 0 }
			assert(Pace.sample(state, 108, base, base, work, active) == 2, "missed real duo")
			-- Same wall time counts even though harder ice melts more slowly.
			work.leader.length += 2
			work.helper.length += 2
			assert(Pace.sample(state, 112, base, base * 2, work, active) == 2, "lost active duo")
			work.leader.length += 2
			assert(Pace.sample(state, 116, base, base * 2, work, active) == 1, "inactive participant counted")
			assert(Pace.sample(state, 120, base, base, work, active) == 1, "stale work counted")
		end
	end)

	t.test("Event ice | ordinary hands count once, with bounded waiting only on blocked lines", function()
		local function scenario()
			local state = Pace.new()
			Pace.start(state, 0, 600)
			local work = {
				a = { length = 3.2, lines = 0 },
				b = { length = 3, lines = 0 },
				c = { length = 3, lines = 0 },
				d = { length = 3.5, lines = 0 },
				tap = { length = 0.05, lines = 0 },
			} :: { [string]: any }
			local function sample(tick: number, open: number, layer: number, gone: string?)
				return Pace.sample(state, tick * 4, 165, 165, work, function(who)
					return who ~= gone
				end, open, layer)
			end
			assert(sample(1, 8, 1) == 4, "ordinary tracers undercounted")
			work.a.length += 4
			return sample, work
		end
		local sample, work = scenario()
		assert(sample(2, 1, 1) == 4, "waiting on last line")
		work.a.length += 4
		assert(sample(3, 8, 2) == 4, "waiting on layer change")
		work.a.length += 4
		assert(sample(4, 8, 2) == 1, "stale credit")
		local free = scenario()
		assert(free(2, 8, 1) == 1, "idle with free lines")
		local leave = scenario()
		assert(leave(2, 1, 1, "c") == 3, "absent player")
		local swap, progress = scenario()
		progress.e = { length = 3.5, lines = 0 }
		assert(swap(2, 1, 1) == 4, "waiting inflated the count")
		progress.a.length += 4
		progress.e.length += 4
		assert(swap(3, 1, 1) == 4, "replacement inflated the count")
	end)
end
