--!strict
-- OPS-01..OPS-05 (spec rev 164): live operations (Logic/LiveOpsLogic). Validation (kinds, multiplier steps
-- and caps, windows, repeats, schedule horizon, overrides, event arguments, text length), windows and
-- repeats, the boosts active on a server (largest per kind, one server or all, cancelled ops), stacking
-- through the stat pipeline inside the stat caps (Logic/StatLogic), due events and announcements run once
-- inside their window, the record edits (idempotent add, cap, cancel, prune) and the HUD chips
-- (Logic/ShopLogic.liveChips). Codex audit 2026-12-09 M2: the kill switch holds until read, reads retried.
-- Runs offline: lune run tools/sim/run_specs.luau LiveOps.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LiveOpsLogic = require(Shared.Logic.LiveOpsLogic) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local ShopLogic = require(Shared.Logic.ShopLogic) :: any
local Economy = require(Shared.Config.Economy) :: any

local NOW = 1_800_000_000
local H = 3600

local n = 0
local function boost(kind: string, mult: number, seconds: number, extra: { [string]: any }?): any
	n += 1
	local op: { [string]: any } = {
		id = `op{n}xx`,
		kind = "boost",
		by = 1,
		reason = "weekend event",
		created = NOW,
		start = NOW,
		seconds = seconds,
		rep = "none",
		boost = kind,
		mult = mult,
	}
	for k, v in (extra or {}) :: { [string]: any } do
		op[k] = v
	end
	return op
end

local function event(id: string, args: { [string]: any }?, extra: { [string]: any }?): any
	n += 1
	local op: { [string]: any } = {
		id = `ev{n}xx`,
		kind = "event",
		by = 1,
		reason = "test event",
		created = NOW,
		start = NOW,
		seconds = LiveOpsLogic.EVENT_WINDOW,
		event = id,
		args = args or {},
	}
	for k, v in (extra or {}) :: { [string]: any } do
		op[k] = v
	end
	return op
end

local function record(ops: { any }): any
	return { v = 1, rev = #ops, ops = ops }
end

return function(t: any)
	t.test("OPS-02: boosts validate kind, multiplier steps and caps, duration and reason", function()
		t.expect(LiveOpsLogic.validate(boost("coins", 2, H), NOW)).toBe(true)
		t.expect(LiveOpsLogic.validate(boost("coins", 1.25, H), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(boost("coins", 2.25, H), NOW))).toBe(false) -- above the coins max
		t.expect((LiveOpsLogic.validate(boost("coins", 1.3, H), NOW))).toBe(false) -- not a 0.25 step
		t.expect((LiveOpsLogic.validate(boost("coins", 1, H), NOW))).toBe(false) -- below the minimum
		t.expect((LiveOpsLogic.validate(boost("catch", 1.75, H), NOW))).toBe(false) -- catch max 1.5
		t.expect(LiveOpsLogic.validate(boost("catch", 1.5, H), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(boost("luck", 2, H), NOW))).toBe(false) -- no luck stat (deferred)
		t.expect((LiveOpsLogic.validate(boost("coins", 0 / 0, H), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, 59), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, 72 * H + 1), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { reason = "x" }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { start = NOW + 61 * 86400 }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { start = NOW - 3600 }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { name = string.rep("n", 33) }), NOW))).toBe(false)
	end)

	t.test("OPS-03: repeats need a shorter window and an end within 90 days", function()
		t.expect(LiveOpsLogic.validate(boost("coins", 2, 48 * H, { rep = "weekly", untilAt = NOW + 60 * 86400 }), NOW))
			.toBe(true)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, 25 * H, { rep = "daily", untilAt = NOW + 86400 * 3 }), NOW)))
			.toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { rep = "daily" }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { rep = "daily", untilAt = NOW + 91 * 86400 }), NOW)))
			.toBe(false)
		t.expect((LiveOpsLogic.validate(boost("coins", 2, H, { rep = "hourly", untilAt = NOW + 86400 }), NOW)))
			.toBe(false)
	end)

	t.test("OPS-03: windows of a one-off and a weekly boost (weekend x2)", function()
		local once = boost("coins", 2, H)
		t.expect((LiveOpsLogic.windowAt(once, NOW - 1))).toBe(false)
		local on, from, to = LiveOpsLogic.windowAt(once, NOW + 10)
		t.expect(on).toBe(true)
		t.expect(from).toBe(NOW)
		t.expect(to).toBe(NOW + H)
		local off, nextFrom = LiveOpsLogic.windowAt(once, NOW + H)
		t.expect(off).toBe(false)
		t.expect(nextFrom).toBe(nil)
		local weekly = boost("coins", 2, 48 * H, { rep = "weekly", untilAt = NOW + 21 * 86400 })
		t.expect((LiveOpsLogic.windowAt(weekly, NOW + 47 * H))).toBe(true)
		local gap, nextWeek = LiveOpsLogic.windowAt(weekly, NOW + 3 * 86400)
		t.expect(gap).toBe(false)
		t.expect(nextWeek).toBe(NOW + 7 * 86400)
		t.expect((LiveOpsLogic.windowAt(weekly, NOW + 14 * 86400 + 60))).toBe(true)
		-- no window starts at or after untilAt
		local last, after = LiveOpsLogic.windowAt(weekly, NOW + 21 * 86400 + 60)
		t.expect(last).toBe(false)
		t.expect(after).toBe(nil)
		t.expect(LiveOpsLogic.status(weekly, NOW + 3 * 86400)).toBe("scheduled")
		t.expect(LiveOpsLogic.status(weekly, NOW + 22 * 86400)).toBe("ended")
	end)

	t.test("OPS-02: same-kind boosts do not stack (the largest applies); kinds are independent", function()
		local r = record({
			boost("coins", 1.5, 2 * H),
			boost("coins", 2, H),
			boost("thaw", 1.25, H),
			boost("income", 2, H, { cancelled = NOW }),
		})
		local active = LiveOpsLogic.activeBoosts(r, NOW + 10, "job-a")
		t.expect(active.coins.mult).toBe(2)
		t.expect(active.coins.endsAt).toBe(NOW + H)
		t.expect(active.thaw.mult).toBe(1.25)
		t.expect(active.income).toBe(nil) -- cancelled
		-- after the x2 window ends the x1.5 one still runs
		local later = LiveOpsLogic.activeBoosts(r, NOW + H + 10, "job-a")
		t.expect(later.coins.mult).toBe(1.5)
		t.expect(later.thaw).toBe(nil)
	end)

	t.test("OPS-02: an op for one server applies only there", function()
		local r = record({ boost("coins", 2, H, { job = "job-b" }) })
		t.expect(LiveOpsLogic.activeBoosts(r, NOW + 1, "job-a").coins).toBe(nil)
		t.expect(LiveOpsLogic.activeBoosts(r, NOW + 1, "job-b").coins.mult).toBe(2)
	end)

	t.test("OPS-02: live boosts stack with personal boosts inside the stat caps", function()
		local mods = LiveOpsLogic.modifiers({ coins = { kind = "coins", mult = 2, endsAt = NOW + H, id = "x" } })
		t.expect(#mods).toBe(1)
		t.expect(mods[1].stat).toBe("coinMult")
		t.expect(StatLogic.compute("coinMult", 1, {})).toBe(1)
		t.expect(StatLogic.compute("coinMult", 1, { live = mods })).toBe(2)
		t.expect(StatLogic.compute("coinMult", 1, { festival = true, live = mods })).toBe(4)
		-- pass x2, festival x2 and live x2 = 8, clamped to the x6 cap
		t.expect(StatLogic.compute("coinMult", 1, { doubleCoins = true, festival = true, live = mods }))
			.toBe(Economy.COIN_MULT_CAP)
		local thaw = LiveOpsLogic.modifiers({ thaw = { kind = "thaw", mult = 2, endsAt = NOW + H, id = "y" } })
		t.expect(StatLogic.compute("thawSpeed", 30, { heatRush = true, live = thaw })).toBe(Economy.SPEED_CAP)
		local catch = LiveOpsLogic.modifiers({ catch = { kind = "catch", mult = 1.5, endsAt = NOW + H, id = "z" } })
		t.expect(StatLogic.compute("ringRate", 1, { live = catch })).toBe(1.5)
		local income = LiveOpsLogic.modifiers({ income = { kind = "income", mult = 2, endsAt = NOW + H, id = "w" } })
		t.expect(StatLogic.compute("incomeBoost", 1, { incomeRush = true, live = income })).toBe(4)
		-- no live list: every stat is unchanged
		t.expect(StatLogic.compute("ringRate", 1, { live = nil })).toBe(1)
	end)

	t.test("OPS-01: events validate their arguments and the override for rule-bending ones", function()
		t.expect(LiveOpsLogic.validate(event("coreIce", { lead = 30 }), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(event("coreIce", { lead = 61 }), NOW))).toBe(false)
		t.expect(LiveOpsLogic.validate(event("comet", {}), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(event("comet", { zone = "nowhere" }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(event("starfall", {}), NOW))).toBe(false) -- needs the override
		t.expect(LiveOpsLogic.validate(event("starfall", {}, { override = true }), NOW)).toBe(true)
		t.expect(LiveOpsLogic.validate(event("weather", { id = "snowfall", seconds = 600 }), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(event("weather", { id = "aurora" }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(event("weather", { id = "snowfall", seconds = 30 }), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(event("aurora", {}), NOW))).toBe(false)
		t.expect(LiveOpsLogic.validate(event("aurora", {}, { override = true }), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(event("rareOpen", { zone = "lobby" }), NOW))).toBe(false)
		t.expect(LiveOpsLogic.validate(event("rareOpen", { zone = "lobby" }, { override = true }), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(event("meteorShower", {}), NOW))).toBe(false)
		for _, id in LiveOpsLogic.EVENT_ORDER do
			t.expect(LiveOpsLogic.EVENTS[id] ~= nil).toBe(true)
		end
	end)

	t.test("OPS-04: announcements are 1-140 characters", function()
		local function ann(text: string): any
			return {
				id = "ann1xx",
				kind = "announce",
				by = 1,
				reason = "maintenance",
				created = NOW,
				start = NOW,
				seconds = LiveOpsLogic.EVENT_WINDOW,
				text = text,
			}
		end
		t.expect(LiveOpsLogic.validate(ann("Weekend Rush starts now!"), NOW)).toBe(true)
		t.expect((LiveOpsLogic.validate(ann(""), NOW))).toBe(false)
		t.expect((LiveOpsLogic.validate(ann(string.rep("a", 141)), NOW))).toBe(false)
	end)

	t.test("OPS-01: due events run once, inside their window, on the servers they name", function()
		local now1 = event("coreIce", {})
		local later = event("comet", {}, { start = NOW + 600 })
		local other = event("weather", { id = "snowfall" }, { job = "job-b" })
		local gone = event("greatIce", {}, { start = NOW - LiveOpsLogic.EVENT_WINDOW - 1 })
		local cancelled = event("comet", {}, { cancelled = NOW })
		local r = record({ now1, later, other, gone, cancelled })
		local applied = {}
		local due = LiveOpsLogic.due(r, NOW + 5, applied, "job-a")
		t.expect(#due).toBe(1)
		t.expect(due[1].id).toBe(now1.id)
		applied[now1.id] = true
		t.expect(#LiveOpsLogic.due(r, NOW + 6, applied, "job-a")).toBe(0)
		t.expect(#LiveOpsLogic.due(r, NOW + 5, {}, "job-b")).toBe(2) -- the all-server one and its own
		t.expect(#LiveOpsLogic.due(r, NOW + 605, applied, "job-a")).toBe(1)
		-- a server that starts after the window does not replay the event
		t.expect(#LiveOpsLogic.due(r, NOW + 600 + LiveOpsLogic.EVENT_WINDOW, applied, "job-a")).toBe(0)
	end)

	t.test("OPS-03: the record: idempotent add, revision, op cap, cancel and prune", function()
		local op = boost("coins", 2, H)
		local r1, why = LiveOpsLogic.add(nil, op, NOW)
		t.expect(why).toBe(nil)
		t.expect(r1.rev).toBe(1)
		local r2 = LiveOpsLogic.add(r1, op, NOW) -- a retried write
		t.expect(#r2.ops).toBe(1)
		t.expect(r2.rev).toBe(1)
		local bad, badWhy = LiveOpsLogic.add(r1, boost("coins", 3, H), NOW)
		t.expect(bad).toBe(nil)
		t.expect(type(badWhy)).toBe("string")
		local full = nil
		for _ = 1, LiveOpsLogic.MAX_OPS do
			full = LiveOpsLogic.add(full, boost("thaw", 1.5, H), NOW)
		end
		local over, overWhy = LiveOpsLogic.add(full, boost("thaw", 1.5, H), NOW)
		t.expect(over).toBe(nil)
		t.expect(type(overWhy)).toBe("string")
		local c1 = LiveOpsLogic.cancel(r1, op.id, 9, NOW + 5)
		t.expect(c1.ops[1].cancelled).toBe(NOW + 5)
		t.expect(c1.rev).toBe(2)
		local c2 = LiveOpsLogic.cancel(c1, op.id, 9, NOW + 9)
		t.expect(c2.ops[1].cancelled).toBe(NOW + 5)
		t.expect(c2.rev).toBe(2)
		t.expect(LiveOpsLogic.activeBoosts(c2, NOW + 10, nil).coins).toBe(nil)
		t.expect((LiveOpsLogic.cancel(c1, "nope", 9, NOW))).toBe(nil)
		-- ended ops stay listed for a day, then go
		local kept = LiveOpsLogic.prune(r1, NOW + H + 3600)
		t.expect(#kept.ops).toBe(1)
		local pruned = LiveOpsLogic.prune(r1, NOW + H + LiveOpsLogic.KEEP_ENDED + 1)
		t.expect(#pruned.ops).toBe(0)
		-- an unreadable stored value is the empty record
		t.expect(#LiveOpsLogic.read("junk").ops).toBe(0)
	end)

	t.test("OPS-02: players see a chip with a tip per live boost while it runs", function()
		local ctx = {
			now = NOW,
			restricted = false,
			liveBoosts = {
				{ k = "coins", m = 2, u = NOW + 900 },
				{ k = "thaw", m = 1.5, u = NOW + 60, n = "Weekend Rush" },
				{ k = "income", m = 2, u = NOW - 1 },
			},
		}
		local chips = ShopLogic.liveChips(ctx)
		t.expect(#chips).toBe(2)
		t.expect(chips[1].id).toBe("live_coins")
		t.expect(string.find(chips[1].text, "x2", 1, true) ~= nil).toBe(true)
		t.expect(string.find(chips[1].tip, "x2", 1, true) ~= nil).toBe(true)
		t.expect(string.find(chips[2].text, "Weekend Rush", 1, true) ~= nil).toBe(true)
		t.expect(string.find(chips[2].tip, "1.5", 1, true) ~= nil).toBe(true)
		t.expect(#ShopLogic.liveChips({ now = NOW, restricted = false })).toBe(0)
	end)

	t.test("Codex M2: a failed kill-switch read is retried and boosts and ops stay held until it reads", function()
		-- held while paused and until the pause state is known; free only when read and not paused
		t.expect(LiveOpsLogic.holds(false, false)).toBe(true)
		t.expect(LiveOpsLogic.holds(true, true)).toBe(true)
		t.expect(LiveOpsLogic.holds(false, true)).toBe(false)
		-- three failed reads, then a snapshot: the waits follow CONFIG_RETRY and every failure is heard
		local calls, waits, fails = 0, {}, {}
		local snap = LiveOpsLogic.readUntil(function(): (boolean, any)
			calls += 1
			if calls <= 3 then
				return false, `down{calls}`
			end
			return true, "snapshot"
		end, function(seconds: number)
			table.insert(waits, seconds)
		end, function(attempt: number, err: any)
			table.insert(fails, `{attempt}:{err}`)
		end)
		t.expect(snap).toBe("snapshot")
		t.expect(calls).toBe(4)
		t.expect(table.concat(waits, ",")).toBe("2,5,10")
		t.expect(table.concat(fails, ",")).toBe("1:down1,2:down2,3:down3")
		-- the retry never stops: past the list the last delay repeats
		local last = LiveOpsLogic.CONFIG_RETRY[#LiveOpsLogic.CONFIG_RETRY]
		t.expect(LiveOpsLogic.configRetryDelay(100)).toBe(last)
		t.expect(LiveOpsLogic.configRetryDelay(0)).toBe(LiveOpsLogic.CONFIG_RETRY[1])
	end)
end
