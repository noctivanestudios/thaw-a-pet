--!strict
-- OPS-01..05. Times and expected counts are independent of the implementation.
local Ops = require(game:GetService("ReplicatedStorage").Shared.Logic.LiveOpsLogic) :: any
local NOW = 1800000000
local DAY = 86400

local function op(id: string, kind: string): any
	return { id = id, by = 46, reason = "test fixture", created = NOW, start = NOW, seconds = 120, kind = kind }
end

local function weekly(id: string): any
	local row = op(id, "boost")
	row.rep = "weekly"
	row.boost = "coins"
	row.mult = 1.5
	row.seconds = 2 * DAY
	row.untilAt = NOW + 21 * DAY
	return row
end

return function(t: any)
	t.test("OPS-03 retention ends 24 h after the last eligible window, including a non-aligned cutoff", function()
		for _, cutoff in { 15, 20, 21 } do
			local row = weekly("week")
			row.untilAt = NOW + cutoff * DAY
			local record = assert(Ops.add(nil, row, NOW))
			t.expect(Ops.status(row, NOW + 16 * DAY - 1)).toBe("active")
			t.expect(Ops.status(row, NOW + 16 * DAY)).toBe("ended")
			t.expect(#Ops.prune(record, NOW + 17 * DAY - 1).ops).toBe(1)
			t.expect(#Ops.prune(record, NOW + 17 * DAY).ops).toBe(0)
		end
	end)

	t.test("OPS-03 expired repeats release all 40 slots for the next campaign", function()
		local record = Ops.empty()
		for i = 1, 40 do
			record = assert(Ops.add(record, weekly("week" .. i), NOW))
		end
		local nextOp = op("next", "event")
		nextOp.event = "coreIce"
		nextOp.start = NOW + 17 * DAY
		nextOp.created = nextOp.start
		local after, why = Ops.add(record, nextOp, nextOp.start)
		t.expect(why).toBe(nil)
		t.expect(#after.ops).toBe(1)
		t.expect(after.rev).toBe(41)
	end)

	t.test("OPS-03 cancelling a candidate revision leaves the committed record running", function()
		local row = weekly("week")
		local old = assert(Ops.add(nil, row, NOW))
		local proposed = assert(Ops.cancel(old, row.id, 46, NOW + 1))
		t.expect(Ops.status(old.ops[1], NOW + 2)).toBe("active")
		t.expect(old.rev).toBe(1)
		t.expect(Ops.status(proposed.ops[1], NOW + 2)).toBe("cancelled")
		t.expect(proposed.rev).toBe(2)
		local retried = assert(Ops.cancel(proposed, row.id, 47, NOW + 3))
		t.expect(retried.rev).toBe(2)
		t.expect(retried.ops[1].cancelledBy).toBe(46)
		t.expect(retried.ops[1].cancelled).toBe(NOW + 1)
	end)

	t.test("OPS-04 broadcasts count Unicode characters and reject malformed UTF-8", function()
		local row = op("text", "announce")
		row.text = string.rep("ї", 140)
		t.expect((Ops.validate(row, NOW))).toBe(true)
		row.text ..= "!"
		t.expect((Ops.validate(row, NOW))).toBe(false)
		row.text = string.char(255)
		t.expect((Ops.validate(row, NOW))).toBe(false)
	end)

	t.test("OPS-01 a persisted override cannot be omitted and a duplicate id is due only once", function()
		local event = op("okay", "event")
		event.event = "coreIce"
		local unsafe = op("nogo", "event")
		unsafe.event = "starfall"
		local record = Ops.read({ v = 1, rev = 2, ops = { event, unsafe, table.clone(event) } })
		local due = Ops.due(record, NOW, {}, "job")
		t.expect(#due).toBe(1)
		t.expect(due[1].id).toBe("okay")
		t.expect(#Ops.due(record, NOW + 119, { okay = true }, "job")).toBe(0)
		t.expect(#Ops.due(record, NOW + 120, {}, "job")).toBe(0)
	end)

	t.test("OPS-02 malformed persisted boost cannot stop reconciliation of a healthy active boost", function()
		local bad = weekly("broken")
		bad.seconds = "900"
		local record = Ops.read({ v = 1, rev = 2, ops = { bad, weekly("good") } })
		t.expect(Ops.activeBoosts(record, NOW + 1, "job").coins.id).toBe("good")
		t.expect(#record.ops).toBe(1)
	end)

	t.test("OPS-03 refuse writes against an unsupported record version", function()
		local future = { v = 2, rev = 77, ops = { weekly("future") } }
		t.expect((Ops.add(future, weekly("other"), NOW))).toBe(nil)
		t.expect((Ops.cancel(future, "future", 1, NOW))).toBe(nil)
		t.expect(future.rev).toBe(77)
		t.expect(future.ops[1].cancelled).toBe(nil)
	end)

	t.test("OPS-01 and OPS-04 malformed target or timing never broadcasts to every server immediately", function()
		local function filter(text: string): string
			return text
		end
		local request: any = { kind = "event", event = "coreIce", job = "only-here", args = { lead = 30 } }
		for _, bad in { false, 7, {} } :: { any } do
			request.job = bad
			t.expect((Ops.prepare(request, "job1", 46, NOW, filter))).toBe(nil)
		end
		request.job = "only-here"
		request.start = "next hour"
		t.expect((Ops.prepare(request, "job1", 46, NOW, filter))).toBe(nil)
		request.start = NOW
		request.args = false
		t.expect((Ops.prepare(request, "job1", 46, NOW, filter))).toBe(nil)
		request.args = { lead = 59.5, other = "discard" }
		local row = assert(Ops.prepare(request, "job1", 46, NOW, filter))
		t.expect(row.args).toEqual({ lead = 59.5 })
		local record = assert(Ops.add(nil, row, NOW))
		t.expect(#Ops.due(record, NOW, {}, "only-here")).toBe(1)
		t.expect(#Ops.due(record, NOW, {}, "elsewhere")).toBe(0)
	end)

	t.test("OPS-04 only filtered content survives preview and the persisted round trip", function()
		local raw = string.rep("ї", 140)
		local request =
			{ kind = "announce", text = raw, args = { other = raw }, name = raw, boost = raw, job = "job-a" }
		local calls = 0
		local row = assert(Ops.prepare(request, "msg1", 46, NOW, function(text: string, by: number)
			calls += 1
			t.expect(text).toBe(raw)
			t.expect(by).toBe(46)
			return "filtered"
		end))
		t.expect(calls).toBe(1)
		t.expect(row.text).toBe("filtered")
		t.expect(row.name).toBe(nil)
		t.expect(row.args).toBe(nil)
		t.expect(row.boost).toBe(nil)
		local saved = assert(Ops.add(nil, row, NOW))
		t.expect(Ops.read(saved).ops[1].text).toBe("filtered")
		t.expect(#Ops.due(saved, NOW, {}, "job-b")).toBe(0)
		t.expect(#Ops.due(saved, NOW, {}, "job-a")).toBe(1)
		t.expect(#Ops.due(saved, NOW, { msg1 = true }, "job-a")).toBe(0)
		t.expect((Ops.prepare(request, "msg2", 46, NOW, function()
			return nil
		end))).toBe(nil)
		t.expect((Ops.prepare(request, "msg2", 46, NOW, function()
			return string.rep("a", 141)
		end))).toBe(nil)
	end)

	t.test("OPS-02 exact quarter steps and name limits also hold after filtering", function()
		local request = weekly("beta")
		request.name = string.rep("ї", 32)
		local function pass(text: string): string
			return text
		end
		t.expect(assert(Ops.prepare(request, "boost", 46, NOW, pass)).name).toBe(request.name)
		t.expect((Ops.prepare(request, "boost", 46, NOW, function()
			return string.rep("z", 33)
		end))).toBe(nil)
		for _, value in { 1.25 - 1e-10, 1.5 + 1e-10, 2 + 1e-10 } do
			t.expect(Ops.multOk("coins", value)).toBe(false)
		end
	end)

	t.test("OPS-05 a late poll cannot undo a newer cancellation", function()
		local first = assert(Ops.add(nil, weekly("active"), NOW))
		local cancelled = assert(Ops.cancel(first, "active", 46, NOW + 10))
		local state = Ops.reconcile(Ops.empty(), cancelled)
		local after, issue = Ops.reconcile(state, first)
		t.expect(issue).toBe("stale live-ops revision")
		t.expect(after.rev).toBe(2)
		t.expect(Ops.activeBoosts(after, NOW + 20, nil).coins).toBe(nil)
		t.expect(Ops.activeBoosts(first, NOW + 20, nil).coins.mult).toBe(1.5)
	end)

	t.test("OPS-05 an unreadable pause update is held through retry before applying a new value", function()
		local calls = 0
		local waits = {}
		local known = true
		local paused = Ops.readPause(function(): any
			calls += 1
			if calls == 1 then
				error("refresh failed")
			end
			if calls == 2 then
				return "false"
			end
			return true
		end, function(n: number)
			t.expect(Ops.holds(false, known)).toBe(true)
			table.insert(waits, n)
		end, function()
			known = false
		end)
		t.expect(waits).toEqual({ 2, 5 })
		t.expect(paused).toBe(true)
		local function noFailure()
			error("unexpected retry")
		end
		t.expect(Ops.readPause(function()
			return false
		end, noFailure, noFailure)).toBe(false)
	end)
end
