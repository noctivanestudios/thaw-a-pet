--!strict
-- SAFE-03 (spec rev 166, §4 Security "Detection: signals and score"; rev 169 `item.drift`): AC1, AC2 and the
-- offline half of AC3. Every expected number is a literal from the spec (GAME_SPEC §4 Security,
-- docs/notes/ANTICHEAT-RBAC-166.md 4.1), never read back from Config/Security, so a wrong config fails here.
--   AC1  Logic/SuspicionLogic with fixture streams: the taxonomy, weights and caps per 10 minutes, the 7-day
--        half-life, tiers 20 / 50 / 100 with restrict needing 2 categories and 2 sessions, a hard signal alone
--        at review with a case and never restrict, security_tuning (valid overrides, invalid ignored and
--        logged), NaN / negative / unknown refused; detectors at their boundaries; the record and review list.
--   AC2  tests/SuspicionReplay: 30-minute honest sessions on every tests/LagModel profile (plus stalls,
--        hitches, respawns, an old client's args, a ledge fall) through Systems/Suspicion's source functions
--        stay under watch with no move, thaw, flood or catch points; stale, error and paused refusals and a
--        DeviceTrustLevel of None add nothing; jumps under high ping, in the spawn grace and in a hitch are
--        not counted. Positive controls prove each detector fires on cheating.
--   AC3  (offline half) Systems/Suspicion with a fake clock and a memory store: Studio mode keeps everything
--        in memory with no effects; with a store port the record is written on the crossing, on a hard
--        signal and at leave (moved by 5 or more), never twice in 60 s, merged with what another server
--        wrote, the review list holds the player; nothing bans or kicks.
-- Runs offline: lune run tools/sim/run_specs.luau --dom Suspicion.spec (also in Studio: it swaps the live
-- module's seams and restores them).

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local SuspicionLogic = require(Server:WaitForChild("Logic"):WaitForChild("SuspicionLogic")) :: any
local Suspicion = require(Server:WaitForChild("Systems"):WaitForChild("Suspicion")) :: any
local StorePort = require(Server:WaitForChild("Data"):WaitForChild("StorePort")) :: any
local Replay = require(script.Parent:WaitForChild("SuspicionReplay")) :: any
local LagModel = require(script.Parent:WaitForChild("LagModel")) :: any

local T0 = 1_800_000_000
local DAY = 86400

-- The spec's table: category, weight, cap per 10 minutes.
local SIGNALS: { [string]: { any } } = {
	["net.args"] = { "net", 1, 5 },
	["net.flood"] = { "net", 3, 9 },
	["net.forge"] = { "net", 4, 12 },
	["move.return"] = { "move", 2, 10 },
	["move.teleport"] = { "move", 6, 18 },
	["thaw.replay"] = { "thaw", 1, 5 },
	["thaw.rate"] = { "thaw", 6, 18 },
	["catch.reach"] = { "catch", 3, 9 },
	["econ.rate"] = { "econ", 10, 20 },
	["econ.pets"] = { "econ", 10, 20 },
	["econ.drift"] = { "econ", 50, 50 },
	["econ.impossible"] = { "econ", 50, 50 },
	["trade.anomaly"] = { "trade", 50, 50 },
	["pet.dupe"] = { "trade", 50, 50 },
	["item.drift"] = { "econ", 50, 50 }, -- rev 169; category: an assumption (items are the economy)
}
local HARD = { "econ.drift", "econ.impossible", "trade.anomaly", "pet.dupe", "item.drift" }
local LAGGED = { "move.return", "move.teleport", "thaw.replay", "thaw.rate" }
local UNLAGGED = { "net.args", "net.flood", "net.forge", "catch.reach", "econ.rate", "econ.pets", "trade.anomaly" }

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local function fresh(): (any, any)
	return SuspicionLogic.empty(), SuspicionLogic.defaults()
end

-- Adds each (id, count) at `t` in session `n`; returns the last result.
local function addAll(rec: any, cfg: any, list: { { any } }, t: number, n: number): any
	local res = nil
	for _, e in list do
		for _ = 1, e[2] or 1 do
			res = SuspicionLogic.add(rec, cfg, e[1], t, n)
		end
	end
	return res
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- A fake server around Systems/Suspicion: a clock, inline spawns, captured logs and listeners.
type H = {
	t: number,
	clk: number,
	studio: boolean,
	ping: number,
	since: number?,
	trust: string?,
	logs: { string },
	warns: { string },
	cases: { any },
	tiers: { any },
	deferred: { () -> () }?,
	restore: () -> (),
}

local nextId = 1000
local function stand(name: string?): any
	nextId += 1
	return { UserId = nextId, Name = name or `p{nextId}` }
end

local function harness(mode: any, studio: boolean?): H
	local saved = table.clone(Suspicion.env)
	local h: H = {
		t = T0,
		clk = 0,
		studio = studio == true,
		ping = 0.05,
		since = nil,
		trust = nil,
		logs = {},
		warns = {},
		cases = {},
		tiers = {},
		deferred = nil,
		restore = function() end,
	}
	Suspicion.reset()
	Suspicion.env.now = function(): number
		return h.t
	end
	Suspicion.env.clock = function(): number
		return h.clk
	end
	Suspicion.env.studio = function(): boolean
		return h.studio
	end
	Suspicion.env.ping = function(_p: any): number?
		return h.ping
	end
	Suspicion.env.sincePlaced = function(_p: any): number?
		return h.since
	end
	Suspicion.env.trust = function(_p: any): string?
		return h.trust
	end
	Suspicion.env.spawn = function(fn: () -> ())
		if h.deferred then
			table.insert(h.deferred, fn)
		else
			fn()
		end
	end
	Suspicion.env.log = function(line: string)
		table.insert(h.logs, line)
	end
	Suspicion.env.warn = function(line: string)
		table.insert(h.warns, line)
	end
	Suspicion.setTestMode(mode)
	local offCase = Suspicion.onCase(function(p: any, c: any)
		table.insert(h.cases, { p = p, c = c })
	end)
	local offTier = Suspicion.onTier(function(p: any, tier: string)
		table.insert(h.tiers, { p = p, tier = tier })
	end)
	h.restore = function()
		offCase()
		offTier()
		for k, v in saved do
			Suspicion.env[k] = v
		end
		Suspicion.setTestMode(nil)
		Suspicion.reset()
		-- in a Studio test server the live players get their (memory) records back
		for _, p in Players:GetPlayers() do
			Suspicion.join(p)
		end
	end
	return h
end

-- Runs `fn(h)` in a harness and always restores the module.
local function with(mode: any, studio: boolean?, fn: (H) -> ())
	local h = harness(mode, studio)
	local ok, err = pcall(function()
		fn(h)
	end)
	h.restore()
	if not ok then
		error(err, 0)
	end
end

-- One replay of tests/SuspicionReplay through the module's source functions for player `p`.
local function replay(h: H, p: any, case: any): any
	return Replay.run(case, {
		setTime = function(t: number)
			h.t = T0 + t
			h.clk = t
		end,
		setPing = function(ping: number)
			h.ping = ping
		end,
		placed = function(t: number)
			local at = t
			Suspicion.env.sincePlaced = function(_p: any): number?
				return h.clk - at
			end
		end,
		frame = function(dt: number)
			Suspicion.noteFrame(dt)
		end,
		sample = function(move: number, walk: number, dt: number)
			Suspicion.fromSample(p, move, walk, dt)
		end,
		returned = function(why: string)
			Suspicion.fromReturn(p, why)
		end,
		correction = function(reason: string, excess: number)
			Suspicion.fromCorrection(p, reason, excess)
		end,
		rateWindow = function(remote: string)
			Suspicion.fromRateWindow(p, remote)
		end,
		refusal = function(remote: string, reason: string, n: number, class: string)
			Suspicion.fromRefusal(p, remote, reason, n, class)
		end,
		reach = function(beyond: boolean, dt: number)
			Suspicion.fromReach(p, beyond, dt)
		end,
	})
end

-- Points per signal in a record's cap windows and log (what scored).
local function pointsOf(rec: any): { [string]: number }
	local out: { [string]: number } = {}
	for _, e in rec.log do
		out[e.s] = (out[e.s] or 0) + e.p
	end
	return out
end

return function(t: any)
	-- AC1 ------------------------------------------------------------------------------------------------------

	t.test("SAFE-03-AC1 the signal taxonomy, weights and caps match the spec", function()
		local cfg = SuspicionLogic.defaults()
		t.expect(count(cfg.signals)).toBe(count(SIGNALS))
		for id, row in SIGNALS do
			local s = cfg.signals[id]
			t.expect(`{id} {s and s.cat} {s and s.w} {s and s.cap}`).toBe(`{id} {row[1]} {row[2]} {row[3]}`)
			local hard = table.find(HARD, id) ~= nil
			t.expect(`{id} hard {s.hard == true}`).toBe(`{id} hard {hard}`)
		end
		t.expect(`{cfg.tiers.watch} {cfg.tiers.review} {cfg.tiers.restrict}`).toBe("20 50 100")
		t.expect(`{cfg.halfLifeDays} {cfg.restrictCategories} {cfg.restrictSessions}`).toBe("7 2 2")
		t.expect(`{cfg.pingMax} {cfg.spawnGrace} {cfg.autoRestrict}`).toBe("0.35 10 false")
	end)

	t.test("SAFE-03-AC1 each signal scores its weight up to its cap per rolling 10 minutes", function()
		for id, row in SIGNALS do
			local rec, cfg = fresh()
			local w, cap = row[2], row[3]
			local total = 0
			for i = 1, math.ceil(cap / w) + 2 do
				local res = SuspicionLogic.add(rec, cfg, id, T0, 1)
				t.expect(`{id} #{i} ok {res.ok}`).toBe(`{id} #{i} ok true`)
				local expect = if total + w <= cap then w else math.max(0, cap - total)
				t.expect(`{id} #{i} pts {res.pts}`).toBe(`{id} #{i} pts {expect}`)
				total += res.pts
			end
			t.expect(`{id} total {total}`).toBe(`{id} total {cap}`)
			t.expect(`{id} counted {rec.cnt[id]}`).toBe(`{id} counted {math.ceil(cap / w) + 2}`)
			-- 599 s later the window still holds them; at 600 s the first ones have left it
			t.expect(`{id} 599 {SuspicionLogic.add(rec, cfg, id, T0 + 599, 1).pts}`).toBe(`{id} 599 0`)
			t.expect(`{id} 600 {SuspicionLogic.add(rec, cfg, id, T0 + 600, 1).pts}`).toBe(`{id} 600 {w}`)
		end
		-- rolling, not fixed buckets: 5 net.args spread over 10 minutes block a sixth until the oldest leaves
		local rec, cfg = fresh()
		for i = 0, 4 do
			t.expect(SuspicionLogic.add(rec, cfg, "net.args", T0 + i * 100, 1).pts).toBe(1)
		end
		t.expect(SuspicionLogic.add(rec, cfg, "net.args", T0 + 599, 1).pts).toBe(0)
		t.expect(SuspicionLogic.add(rec, cfg, "net.args", T0 + 600, 1).pts).toBe(1)
		t.expect(SuspicionLogic.add(rec, cfg, "net.args", T0 + 650, 1).pts).toBe(0)
		-- a count stands for several occurrences (Guard's aggregated refusals) and is capped as a whole
		local r2, c2 = fresh()
		t.expect(SuspicionLogic.add(r2, c2, "net.forge", T0, 1, { count = 2 }).pts).toBe(8)
		t.expect(SuspicionLogic.add(r2, c2, "net.forge", T0, 1, { count = 5 }).pts).toBe(4)
		t.expect(r2.cnt["net.forge"]).toBe(7)
	end)

	t.test("SAFE-03-AC1 the score halves in 7 days and decays before each add", function()
		local rec, cfg = fresh()
		SuspicionLogic.add(rec, cfg, "trade.anomaly", T0, 1)
		t.expect(SuspicionLogic.score(rec, cfg, T0)).toBe(50)
		t.expect(near(SuspicionLogic.score(rec, cfg, T0 + 7 * DAY), 25)).toBe(true)
		t.expect(near(SuspicionLogic.score(rec, cfg, T0 + 14 * DAY), 12.5)).toBe(true)
		t.expect(near(SuspicionLogic.score(rec, cfg, T0 + 3.5 * DAY), 50 / math.sqrt(2))).toBe(true)
		SuspicionLogic.add(rec, cfg, "net.forge", T0 + 7 * DAY, 2)
		t.expect(near(rec.sc, 29)).toBe(true)
		t.expect(near(rec.cat.trade, 25)).toBe(true)
		t.expect(near(rec.cat.net, 4)).toBe(true)
		-- Late evidence and the stored score use the same time base, even if another server ran ahead.
		SuspicionLogic.add(rec, cfg, "net.args", T0 + 7 * DAY - 100, 2)
		t.expect(near(rec.sc, 29 + 0.5 ^ (100 / (7 * DAY)))).toBe(true)
		t.expect(rec.at).toBe(T0 + 7 * DAY)
	end)

	t.test("SAFE-03-AC1 tiers are 20, 50 and 100 at their boundaries", function()
		local rec, cfg = fresh()
		local res = addAll(rec, cfg, { { "net.forge", 3 }, { "move.teleport", 1 }, { "net.args", 1 } }, T0, 1)
		t.expect(rec.sc).toBe(19)
		t.expect(res.to).toBe("none")
		res = SuspicionLogic.add(rec, cfg, "net.args", T0, 1)
		t.expect(`{rec.sc} {res.from} {res.to} {res.crossed}`).toBe("20 none watch true")
		res = addAll(rec, cfg, { { "econ.rate", 2 }, { "catch.reach", 3 } }, T0, 1)
		t.expect(`{rec.sc} {res.to} {res.crossed}`).toBe("49 watch false")
		res = SuspicionLogic.add(rec, cfg, "net.args", T0, 1)
		t.expect(`{rec.sc} {res.from} {res.to} {res.crossed}`).toBe("50 watch review true")
		t.expect(SuspicionLogic.tierOf(rec, cfg, T0 + 1)).toBe("watch") -- 49.99994: under review a second later
		-- 99.99 with 2 categories in 2 sessions stays review; exactly 100 is restrict
		local r2, c2 = fresh()
		SuspicionLogic.add(r2, c2, "trade.anomaly", T0, 1)
		res = SuspicionLogic.add(r2, c2, "econ.drift", T0 + 60, 2)
		t.expect(r2.sc < 100 and r2.sc > 99.99).toBe(true)
		t.expect(`{res.to} {r2.cand}`).toBe("review nil")
		local r3, c3 = fresh()
		SuspicionLogic.add(r3, c3, "trade.anomaly", T0, 1)
		res = SuspicionLogic.add(r3, c3, "econ.drift", T0, 2)
		t.expect(`{r3.sc} {res.to} {res.crossed} {res.restrict} {r3.cand} {r3.rat == T0}`)
			.toBe("100 restrict true true true true")
		res = SuspicionLogic.add(r3, c3, "net.args", T0, 2)
		t.expect(`{res.to} {res.restrict}`).toBe("restrict false") -- the candidate is marked once
	end)

	t.test("SAFE-03-AC1 restrict needs signals from 2 categories and 2 sessions", function()
		-- 100 points in one category over 2 sessions: review
		local rec, cfg = fresh()
		SuspicionLogic.add(rec, cfg, "econ.drift", T0, 1)
		local res = SuspicionLogic.add(rec, cfg, "econ.impossible", T0, 2)
		t.expect(`{rec.sc} {SuspicionLogic.categories(rec, cfg, T0)} {SuspicionLogic.sessions(rec, T0)} {res.to}`)
			.toBe("100 1 2 review")
		-- 2 categories in one session: review; a signal in a second session makes it restrict
		local r2, c2 = fresh()
		SuspicionLogic.add(r2, c2, "trade.anomaly", T0, 1)
		res = SuspicionLogic.add(r2, c2, "econ.drift", T0, 1)
		t.expect(`{r2.sc} {SuspicionLogic.categories(r2, c2, T0)} {SuspicionLogic.sessions(r2, T0)} {res.to}`)
			.toBe("100 2 1 review")
		res = SuspicionLogic.add(r2, c2, "net.args", T0 + 5, 2)
		t.expect(`{SuspicionLogic.sessions(r2, T0 + 5)} {res.to}`).toBe("2 restrict")
		-- a category counts while its decayed points are at least 0.5 (one net.args: exactly 7 days)
		local r3, c3 = fresh()
		SuspicionLogic.add(r3, c3, "net.args", T0, 1)
		t.expect(SuspicionLogic.categories(r3, c3, T0 + 7 * DAY)).toBe(1)
		t.expect(SuspicionLogic.categories(r3, c3, T0 + 7 * DAY + 60)).toBe(0)
		-- a session counts for 14 days after its newest scored signal
		t.expect(SuspicionLogic.sessions(r3, T0 + 14 * DAY)).toBe(1)
		t.expect(SuspicionLogic.sessions(r3, T0 + 14 * DAY + 1)).toBe(0)
		-- a capped signal (0 points) does not make a session count
		local r4, c4 = fresh()
		for _ = 1, 5 do
			SuspicionLogic.add(r4, c4, "net.args", T0, 1)
		end
		SuspicionLogic.add(r4, c4, "net.args", T0, 2)
		t.expect(SuspicionLogic.sessions(r4, T0)).toBe(1)
	end)

	t.test("SAFE-03-AC1 a hard signal alone reaches review and opens a case, never restrict", function()
		for _, id in HARD do
			local rec, cfg = fresh()
			local res = SuspicionLogic.add(rec, cfg, id, T0, 1, { ref = "trade-7f3a" })
			t.expect(`{id} {res.pts} {res.to} {res.crossed} {res.hard}`).toBe(`{id} 50 review true true`)
			t.expect(`{id} case {res.case and res.case.id} {res.case and res.case.s} {res.case and res.case.r}`)
				.toBe(`{id} case c1 {id} trade-7f3a`)
			t.expect(#rec.cases).toBe(1)
			-- the same hard signal again in later sessions and windows: more cases, never restrict
			for n = 2, 4 do
				res = SuspicionLogic.add(rec, cfg, id, T0 + n * 700, n)
				t.expect(`{id} s{n} {res.to}`).toBe(`{id} s{n} review`)
			end
			t.expect(rec.sc > 100).toBe(true)
			t.expect(`{#rec.cases} {rec.cn} {rec.cand}`).toBe("4 4 nil")
			-- a capped hard signal still opens a case (another asset), with 0 points
			res = SuspicionLogic.add(rec, cfg, id, T0 + 4 * 700, 4)
			t.expect(`{res.pts} {res.case and res.case.id}`).toBe("0 c5")
		end
		-- at most 20 cases per record; later hard signals are only counted
		local rec, cfg = fresh()
		for i = 1, 22 do
			SuspicionLogic.add(rec, cfg, "pet.dupe", T0 + i, 1)
		end
		t.expect(`{#rec.cases} {rec.cn} {rec.cases[20].id}`).toBe("20 22 c20")
	end)

	t.test("SAFE-03-AC1 a valid security_tuning overrides; an invalid one is ignored as a whole", function()
		local cfg, errs = SuspicionLogic.tune({ signals = { ["net.forge"] = { w = 5 } } })
		t.expect(cfg ~= nil and #errs == 0).toBe(true)
		t.expect(`{cfg.signals["net.forge"].w} {cfg.signals["net.forge"].cap} {cfg.signals["net.args"].w}`)
			.toBe("5 12 1")
		local rec = SuspicionLogic.empty()
		t.expect(SuspicionLogic.add(rec, cfg, "net.forge", T0, 1).pts).toBe(5)
		local c2 = SuspicionLogic.tune({
			tiers = { watch = 10, review = 30 },
			halfLifeDays = 14,
			restrictCategories = 3,
			restrictSessions = 1,
			pingMax = 0.5,
			spawnGrace = 20,
			autoRestrict = true,
		})
		t.expect(
			`{c2.tiers.watch} {c2.tiers.review} {c2.tiers.restrict} {c2.halfLifeDays} {c2.restrictCategories} {c2.restrictSessions} {c2.pingMax} {c2.spawnGrace} {c2.autoRestrict}`
		).toBe("10 30 100 14 3 1 0.5 20 true")
		t.expect(SuspicionLogic.tune(nil) ~= nil).toBe(true)
		local nan = 0 / 0
		local invalid: { [string]: any } = {
			["string"] = "net.forge=5",
			["NaN weight"] = { signals = { ["net.forge"] = { w = nan } } },
			["negative weight"] = { signals = { ["net.forge"] = { w = -1 } } },
			["text weight"] = { signals = { ["net.forge"] = { w = "5" } } },
			["inf cap"] = { signals = { ["net.forge"] = { cap = math.huge } } },
			["negative cap"] = { signals = { ["net.args"] = { cap = -1 } } },
			["unknown signal"] = { signals = { ["net.nope"] = { w = 1 } } },
			["unknown field"] = { signals = { ["net.forge"] = { weight = 5 } } },
			["cap below weight"] = { signals = { ["net.forge"] = { w = 20 } } },
			["hard under review"] = { signals = { ["trade.anomaly"] = { w = 40 } } },
			["tiers out of order"] = { tiers = { watch = 60 } },
			["zero tier"] = { tiers = { review = 0 } },
			["unknown tier"] = { tiers = { ban = 500 } },
			["half-life 0"] = { halfLifeDays = 0 },
			["fraction sessions"] = { restrictSessions = 1.5 },
			["NaN ping"] = { pingMax = nan },
			["text flag"] = { autoRestrict = "yes" },
			["unknown key"] = { autoBan = true },
			["mixed valid and invalid"] = { signals = { ["net.forge"] = { w = 6 } }, tiers = { review = -5 } },
		}
		for name, value in invalid do
			local c, e = SuspicionLogic.tune(value)
			t.expect(`{name}: {c == nil} {#e > 0}`).toBe(`{name}: true true`)
		end
		-- the system keeps the last valid config and logs the ignored one
		with({}, true, function(h)
			t.expect((Suspicion.setTuning({ signals = { ["net.forge"] = { w = 5 } } }))).toBe(true)
			t.expect(Suspicion.config().signals["net.forge"].w).toBe(5)
			local ok, errors = Suspicion.setTuning({ signals = { ["net.forge"] = { w = -3 } } })
			t.expect(`{ok} {#errors > 0}`).toBe("false true")
			t.expect(Suspicion.config().signals["net.forge"].w).toBe(5)
			t.expect(#h.warns).toBe(1)
			t.expect(string.find(h.warns[1], "security_tuning ignored", 1, true) ~= nil).toBe(true)
			Suspicion.env.decode = function(_v: any): (boolean, any)
				return false, "bad JSON"
			end
			t.expect((Suspicion.setTuning("{not json"))).toBe(false)
			t.expect(#h.warns).toBe(2)
			t.expect(Suspicion.config().signals["net.forge"].w).toBe(5)
			Suspicion.env.decode = function(v: any): (boolean, any)
				return true, v
			end
			t.expect((Suspicion.setTuning(nil))).toBe(true) -- the key removed: the defaults again
			t.expect(Suspicion.config().signals["net.forge"].w).toBe(4)
		end)
	end)

	t.test("SAFE-03-AC1 NaN, negative and unknown signals are refused and change nothing", function()
		local rec, cfg = fresh()
		SuspicionLogic.add(rec, cfg, "net.forge", T0, 1)
		local before = StorePort.deepCopy(rec)
		local nan = 0 / 0
		local cases: { { any } } = {
			{ "unknown id", "net.nope", T0, 1, nil, "unknown" },
			{ "number id", 5, T0, 1, nil, "unknown" },
			{ "nil id", nil, T0, 1, nil, "unknown" },
			{ "NaN count", "net.forge", T0, 1, { count = nan }, "count" },
			{ "negative count", "net.forge", T0, 1, { count = -2 }, "count" },
			{ "zero count", "net.forge", T0, 1, { count = 0 }, "count" },
			{ "fractional count", "net.forge", T0, 1, { count = 1.5 }, "count" },
			{ "huge count", "net.forge", T0, 1, { count = 1e9 }, "count" },
			{ "inf count", "net.forge", T0, 1, { count = math.huge }, "count" },
			{ "NaN time", "net.forge", nan, 1, nil, "time" },
			{ "negative time", "net.forge", -5, 1, nil, "time" },
			{ "inf time", "net.forge", math.huge, 1, nil, "time" },
			{ "zero session", "net.forge", T0, 0, nil, "session" },
			{ "NaN session", "net.forge", T0, nan, nil, "session" },
			{ "fractional session", "net.forge", T0, 1.5, nil, "session" },
		}
		for _, c in cases do
			local res = SuspicionLogic.add(rec, cfg, c[2], c[3], c[4], c[5])
			t.expect(`{c[1]}: {res.ok} {res.why} {res.pts}`).toBe(`{c[1]}: false {c[6]} 0`)
		end
		t.expect(rec).toEqual(before)
		-- the system refuses them too (and an unknown player)
		with({}, true, function(_h)
			local p = stand()
			Suspicion.join(p)
			local res = Suspicion.signal(p, "net.nope")
			t.expect(`{res.ok} {res.why}`).toBe("false unknown")
			res = Suspicion.signal(p, "net.forge", { count = -1 })
			t.expect(`{res.ok} {res.why}`).toBe("false count")
			t.expect(Suspicion.snapshot(p).score).toBe(0)
			local none, why = Suspicion.signal(stand(), "net.forge")
			t.expect(`{none} {why}`).toBe("nil no player")
		end)
	end)

	t.test(
		"SAFE-03-AC1/AC2 lag rules: move and thaw are not counted under high ping, spawn grace or a hitch",
		function()
			local cfg = SuspicionLogic.defaults()
			local ctxs: { { any } } = {
				{ "ping 0.36", { ping = 0.36 }, "ping" },
				{ "ping NaN", { ping = 0 / 0 }, "ping" },
				{ "lagged", { ping = 0.05, lagged = true }, "ping" },
				{ "spawn 9.99 s", { ping = 0.05, sincePlaced = 9.99 }, "spawn" },
				{ "hitch", { ping = 0.05, hitch = true }, "hitch" },
			}
			local ok: { { any } } = {
				{ "ping 0.35", { ping = 0.35 } },
				{ "spawn 10 s", { ping = 0.05, sincePlaced = 10 } },
				{ "trust None", { ping = 0.05, trust = "None" } },
				{ "no context", nil },
			}
			for _, id in LAGGED do
				for _, c in ctxs do
					local rec = SuspicionLogic.empty()
					local res = SuspicionLogic.add(rec, cfg, id, T0, 1, { ctx = c[2] })
					t.expect(`{id} {c[1]}: {res.ok} {res.why} {rec.sc}`).toBe(`{id} {c[1]}: false {c[3]} 0`)
				end
				for _, c in ok do
					local rec = SuspicionLogic.empty()
					local res = SuspicionLogic.add(rec, cfg, id, T0, 1, { ctx = c[2] })
					t.expect(`{id} {c[1]}: {res.ok} {res.pts}`).toBe(`{id} {c[1]}: true {SIGNALS[id][2]}`)
				end
			end
			-- the lag rules are for move and thaw only
			for _, id in UNLAGGED do
				for _, c in ctxs do
					local rec = SuspicionLogic.empty()
					local res = SuspicionLogic.add(rec, cfg, id, T0, 1, { ctx = c[2] })
					t.expect(`{id} {c[1]}: {res.ok} {res.pts}`).toBe(`{id} {c[1]}: true {SIGNALS[id][2]}`)
				end
			end
			-- a tuned ping limit and grace are used
			local tuned = SuspicionLogic.tune({ pingMax = 0.5, spawnGrace = 3 })
			t.expect((SuspicionLogic.counts(tuned, "move.teleport", { ping = 0.45, sincePlaced = 3 }))).toBe(true)
			-- the system: a reading over the limit holds 5 s (reports from a stall arrive after it)
			with({}, true, function(h)
				local p = stand()
				Suspicion.join(p)
				h.ping = 0.5
				h.clk = 100
				Suspicion.step() -- the ping is read between signals too
				h.ping = 0.05
				h.clk = 104.9
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(0)
				h.clk = 105.1
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(2)
				-- a hitch: a frame over 0.25 s, held 3 s
				Suspicion.noteFrame(0.25)
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(4)
				Suspicion.noteFrame(0.26)
				h.clk = 108.1
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(4)
				h.clk = 108.2
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(6)
				-- the spawn grace (Movement.sincePlaced)
				h.since = 9.9
				Suspicion.fromReturn(p, "movement")
				t.expect(Suspicion.snapshot(p).score).toBe(6)
				-- R13 returns (zone, outside) are not move.return
				h.since = nil
				Suspicion.fromReturn(p, "zone")
				Suspicion.fromReturn(p, "outside")
				t.expect(Suspicion.snapshot(p).score).toBe(6)
			end)
		end
	)

	t.test("SAFE-03-AC1 detectors fire at their thresholds", function()
		local classes =
			{ stale = "nil", forge = "net.forge", args = "net.args", rate = "nil", paused = "nil", error = "nil" }
		for class, id in classes do
			t.expect(`{class} {tostring(SuspicionLogic.fromRefusal(class))}`).toBe(`{class} {id}`)
		end
		-- net.flood: 3 aggregated rate windows of one remote within 60 s
		local tally = {}
		t.expect(SuspicionLogic.burst(tally, "A", 0, 60, 3)).toBe(false)
		t.expect(SuspicionLogic.burst(tally, "B", 1, 60, 3)).toBe(false)
		t.expect(SuspicionLogic.burst(tally, "A", 30, 60, 3)).toBe(false)
		t.expect(SuspicionLogic.burst(tally, "A", 59.9, 60, 3)).toBe(true)
		t.expect(SuspicionLogic.burst(tally, "A", 60, 60, 3)).toBe(false) -- starts over after firing
		local spaced = {}
		SuspicionLogic.burst(spaced, "A", 0, 60, 3)
		SuspicionLogic.burst(spaced, "A", 30, 60, 3)
		t.expect(SuspicionLogic.burst(spaced, "A", 60, 60, 3)).toBe(false) -- the first left the 60 s span
		-- thaw.replay: more than 30 corrections within 60 s
		local rp = {}
		for i = 1, 30 do
			t.expect(`#{i} {SuspicionLogic.burst(rp, "r", i, 60, 31)}`).toBe(`#{i} false`)
		end
		t.expect(SuspicionLogic.burst(rp, "r", 31, 60, 31)).toBe(true)
		-- thaw.rate: more than 6 s of excess beam time within 60 s
		local sums = {}
		t.expect(SuspicionLogic.excess(sums, "b", 0, 3, 60, 6)).toBe(false)
		t.expect(SuspicionLogic.excess(sums, "b", 10, 3, 60, 6)).toBe(false)
		t.expect(SuspicionLogic.excess(sums, "b", 20, 0.01, 60, 6)).toBe(true)
		local s2 = {}
		SuspicionLogic.excess(s2, "b", 0, 5, 60, 6)
		t.expect(SuspicionLogic.excess(s2, "b", 60, 5, 60, 6)).toBe(false) -- outside the span
		t.expect(SuspicionLogic.excess(s2, "b", 61, 0 / 0, 60, 6)).toBe(false)
		-- move.teleport: over 4 x (the budget's cap + the sample's refill); walk 16, 0.2 s:
		-- cap 16 x 1.3 x 1.5 + 4 = 35.2, refill 16 x 1.3 x 0.2 = 4.16, x 4 = 157.44 studs
		t.expect(SuspicionLogic.teleport(157.43, 16, 0.2, 4)).toBe(false)
		t.expect(SuspicionLogic.teleport(157.45, 16, 0.2, 4)).toBe(true)
		t.expect(SuspicionLogic.teleport(0 / 0, 16, 0.2, 4)).toBe(true)
		t.expect(SuspicionLogic.teleport(math.huge, 16, 0.2, 4)).toBe(true)
		t.expect(SuspicionLogic.teleport(140, 16, -1, 4)).toBe(false) -- a negative dt refills nothing: 140.8
		t.expect(SuspicionLogic.teleport(141, 16, -1, 4)).toBe(true)
		-- catch.reach: 3 s in a row in range with no ground within reach (10 Hz ticks)
		local track = { t = 0 }
		for i = 1, 29 do
			t.expect(`tick {i} {SuspicionLogic.reach(track, true, 0.1, 3)}`).toBe(`tick {i} false`)
		end
		t.expect(SuspicionLogic.reach(track, true, 0.1, 3)).toBe(true)
		for _ = 1, 25 do
			SuspicionLogic.reach(track, true, 0.1, 3)
		end
		t.expect(SuspicionLogic.reach(track, false, 0.1, 3)).toBe(false) -- ground: starts over
		for i = 1, 29 do
			t.expect(`again {i} {SuspicionLogic.reach(track, true, 0.1, 3)}`).toBe(`again {i} false`)
		end
	end)

	t.test("SAFE-03-AC1 the system feeds each source to its signal", function()
		with({}, true, function(h)
			local p = stand()
			Suspicion.join(p)
			local function score(): number
				return Suspicion.snapshot(p).score
			end
			Suspicion.fromRefusal(p, "TradeSetOffer", "not owned", 1, "forge")
			t.expect(score()).toBe(4)
			Suspicion.fromRefusal(p, "PetLoadout", "args", 1, "args")
			t.expect(score()).toBe(5)
			for _, class in { "stale", "error", "paused", "rate" } do
				Suspicion.fromRefusal(p, "TradeSetOffer", "x", 50, class)
			end
			t.expect(score()).toBe(5)
			Suspicion.fromRateWindow(p, "SettingSet")
			h.clk = 20
			Suspicion.fromRateWindow(p, "SettingSet")
			t.expect(score()).toBe(5)
			h.clk = 40
			Suspicion.fromRateWindow(p, "SettingSet")
			t.expect(score()).toBe(8)
			Suspicion.fromSample(p, 150, 16, 0.2)
			t.expect(score()).toBe(8)
			Suspicion.fromSample(p, 160, 16, 0.2)
			t.expect(score()).toBe(14)
			for _ = 1, 30 do
				Suspicion.fromCorrection(p, "drift", 0)
			end
			Suspicion.fromCorrection(p, "held", 0) -- not a replay correction
			Suspicion.fromCorrection(p, "face", 0) -- a Guard refusal heard by Ice: never counted here
			t.expect(score()).toBe(14)
			Suspicion.fromCorrection(p, "scaled", 0.5) -- the 31st correction; 0.5 s of excess so far
			t.expect(score()).toBe(15)
			Suspicion.fromCorrection(p, "scaled", 5.6)
			t.expect(score()).toBe(21) -- 6.1 s of excess within 60 s
			for _ = 1, 29 do
				Suspicion.fromReach(p, true, 0.1)
			end
			t.expect(score()).toBe(21)
			Suspicion.fromReach(p, true, 0.1)
			t.expect(score()).toBe(24)
			Suspicion.fromTradeAnomaly(p, "tr-1", { "uid-1" })
			local snap = Suspicion.snapshot(p)
			t.expect(`{snap.score} {snap.tier} {#snap.cases} {snap.cases[1].r}`).toBe("74 review 1 tr-1")
			local counts = snap.counts
			t.expect(
				`{counts["net.forge"]} {counts["net.args"]} {counts["net.flood"]} {counts["move.teleport"]} {counts["thaw.replay"]} {counts["thaw.rate"]} {counts["catch.reach"]} {counts["trade.anomaly"]}`
			).toBe("1 1 1 1 1 1 1 1")
		end)
	end)

	t.test("SAFE-03-AC1 the record reads safely, keeps other features' fields and stays under 8 KB", function()
		local raws: { any } =
			{ false, "x", 5, { sc = "x", at = -1, tier = "ban", log = { 1, "a" } :: { any }, cases = { {} } } }
		t.expect(SuspicionLogic.read(nil).tier).toBe("none")
		for i = 1, #raws do
			local rec = SuspicionLogic.read(raws[i])
			t.expect(`{rec.sc} {rec.at} {rec.tier} {#rec.log} {#rec.cases} {rec.sn}`).toBe("0 0 none 0 0 0")
		end
		local rec = SuspicionLogic.read({ sc = 30, at = T0, tier = "watch", sanc = { { k = "warn", at = T0 } } })
		t.expect(`{rec.sc} {rec.tier} {rec.sanc[1].k}`).toBe("30 watch warn")
		-- The scoring payload here omits the persisted retry markers. Exercise those in the store test below.
		local full, cfg = fresh()
		for n = 1, 8 do
			for id in SIGNALS do
				SuspicionLogic.add(full, cfg, id, T0 + n * 1000, n, { ref = string.rep("x", 40) })
			end
		end
		for i = 1, 20 do
			SuspicionLogic.add(full, cfg, "pet.dupe", T0 + 9000 + i, 8, { ref = string.rep("y", 40) })
		end
		t.expect(`{#full.log} {#full.cases} {#full.ss}`).toBe("50 20 8")
		local before = StorePort.deepCopy(full)
		local stored = SuspicionLogic.forStore(full)
		t.expect(full).toEqual(before)
		t.expect(stored.cases).toEqual(before.cases)
		t.expect(SuspicionLogic.read(StorePort.deepCopy(stored))).toEqual(before)
		local http = game:GetService("HttpService")
		local json = http:JSONEncode(stored)
		local decoded = http:JSONDecode(json)
		t.expect(decoded.cases).toEqual(before.cases)
		local loaded = SuspicionLogic.read(decoded)
		t.expect(loaded.log).toEqual(before.log)
		t.expect(loaded.cases).toEqual(before.cases)
		t.expect(loaded.logRefs).toBe(nil)
		t.expect(`{#json} bytes <= 8192: {#json <= 8192}`).toBe(`{#json} bytes <= 8192: true`)
		-- references keep at most 40 safe characters (a GUID with braces is 38)
		t.expect(SuspicionLogic.ref(string.rep("a", 100) .. "\n")).toBe(string.rep("a", 40))
		t.expect(SuspicionLogic.ref("TradeSetOffer:not owned\0<b>")).toBe("TradeSetOffer:not owned??b?")
	end)

	t.test("SAFE-03 compact log references survive JSON and malformed dictionaries leave cases untouched", function()
		local http = game:GetService("HttpService")
		local rec, cfg = fresh()
		-- Exercise the 9 to 10 index boundary and a mixed legacy entry without a reference.
		for i = 1, 12 do
			local ref = string.rep("a", 38) .. string.format("%02d", i)
			for part = 1, 2 do
				local at = T0 + ((i - 1) * 2 + part) * 600
				SuspicionLogic.add(rec, cfg, "trade.anomaly", at, 1, { ref = ref })
			end
		end
		SuspicionLogic.add(rec, cfg, "net.args", T0 + 24 * 600, 1)
		local before = StorePort.deepCopy(rec)
		local stored = SuspicionLogic.forStore(rec)
		t.expect(rec).toEqual(before)
		t.expect(stored.cases).toEqual(before.cases)
		t.expect(#stored.logRefs).toBe(12)
		t.expect(stored.log[19].r).toBe("~10")
		local raw = http:JSONDecode(http:JSONEncode(stored))
		local packed = StorePort.deepCopy(raw)
		t.expect(SuspicionLogic.read(raw)).toEqual(http:JSONDecode(http:JSONEncode(before)))
		t.expect(raw.cases).toEqual(before.cases)
		t.expect(raw.log[19].r).toBe("~10")
		t.expect(SuspicionLogic.forStore(raw)).toEqual(packed)
		local malformed: { any } = { false, "bad", {}, { 7 }, { "~2" }, { string.rep("z", 41) }, { "bad\nref" } }
		for _, dictionary in malformed do
			local invalid = StorePort.deepCopy(raw)
			invalid.logRefs = dictionary
			local readBack = SuspicionLogic.read(invalid)
			t.expect(readBack.log[1].r).toBe("~1")
			t.expect(#readBack.log).toBe(#before.log)
			t.expect(readBack.cases).toEqual(before.cases)
			t.expect(readBack.logRefs).toBe(nil)
			t.expect(SuspicionLogic.forStore(readBack).logRefs).toBe(nil)
		end
	end)

	t.test("SAFE-03 persisted repeated references fit 8 KiB with all eight retry slots", function()
		local port = StorePort.memory("security-budget")
		with({ port = port, effects = false }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			-- Match the existing reference and log stress case, but go through the writer
			-- so session keys and actual retry evidence are part of the size measurement.
			for n = 1, 8 do
				h.t = T0 + n * 1000
				Suspicion.env.sessionKey = function()
					return string.rep("x", 36) .. ":" .. tostring(h.t) .. ":" .. tostring(n)
				end
				Suspicion.join(p)
				for id in SIGNALS do
					Suspicion.signal(p, id, { ref = string.rep("x", 40) })
				end
				if n == 8 then
					for i = 1, 20 do
						h.t = T0 + 9000 + i
						Suspicion.signal(p, "pet.dupe", { ref = string.rep("y", 40) })
					end
				end
				Suspicion.leave(p)
				t.expect(Suspicion.step()).toBe(1)
			end
			local raw = port.dump()[key]
			local rec = SuspicionLogic.read(StorePort.deepCopy(raw))
			t.expect(`{#rec.log} {#rec.cases} {#rec.ss} {#rec.sk}`).toBe("50 20 8 8")
			t.expect(rec.cnt["pet.dupe"]).toBe(28)
			local bytes = #game:GetService("HttpService"):JSONEncode(raw)
			local varied = StorePort.deepCopy(rec)
			for i, entry in varied.log do
				entry.r = string.rep("z", 38) .. string.format("%02d", i)
			end
			local original = StorePort.deepCopy(varied)
			local encoded = SuspicionLogic.forStore(varied)
			t.expect(varied).toEqual(original)
			t.expect(SuspicionLogic.read(StorePort.deepCopy(encoded))).toEqual(original)
			-- Unique references must remain intact even when no space can be saved.
			t.expect(encoded.logRefs).toBe(nil)
			t.expect(`{bytes} bytes <= 8192: {bytes <= 8192}`).toBe(`{bytes} bytes <= 8192: true`)
		end)
	end)

	t.test("SAFE-03-AC1 the review list keeps one entry per player, 500 newest, 30 days", function()
		local v = SuspicionLogic.reviewAdd(nil, 1, "review", T0)
		v = SuspicionLogic.reviewAdd(v, 2, "review", T0 + 1)
		v = SuspicionLogic.reviewAdd(v, 1, "restrict", T0 + 2)
		t.expect(#v.list).toBe(2)
		t.expect(`{v.list[1].u} {v.list[2].u} {v.list[2].t}`).toBe("2 1 restrict")
		v = SuspicionLogic.reviewAdd(v, 3, "review", T0 + 30 * DAY + 2)
		t.expect(#v.list).toBe(2) -- 2 (T0 + 1) is older than 30 days; 1 (T0 + 2) is exactly 30 days
		for i = 1, 600 do
			v = SuspicionLogic.reviewAdd(v, 100 + i, "review", T0 + 31 * DAY + i)
		end
		t.expect(`{#v.list} {v.list[1].u} {v.list[500].u}`).toBe("500 201 700")
	end)

	t.test("SAFE-03-AC1 a write merges what another server wrote (rebase), never overwrites it", function()
		local cfg = SuspicionLogic.defaults()
		local mine = SuspicionLogic.empty()
		local session = SuspicionLogic.begin(mine)
		SuspicionLogic.add(mine, cfg, "net.forge", T0 + 10, session)
		SuspicionLogic.add(mine, cfg, "net.forge", T0 + 11, session)
		local events = {
			{ s = "net.forge", t = T0 + 10, q = 1, k = 1 },
			{ s = "net.forge", t = T0 + 11, q = 2, k = 1 },
		}
		-- meanwhile another server stored a hard signal for the same player
		local other = SuspicionLogic.empty()
		SuspicionLogic.begin(other)
		SuspicionLogic.begin(other)
		SuspicionLogic.add(other, cfg, "trade.anomaly", T0 + 5, 2, { ref = "tr-9" })
		local merged =
			SuspicionLogic.rebase(SuspicionLogic.read(StorePort.deepCopy(other)), cfg, events, "server-a", T0 + 11)
		t.expect(
			`{math.floor(merged.sc + 0.5)} {merged.cnt["net.forge"]} {merged.cnt["trade.anomaly"]} {#merged.cases} {merged.sn}`
		).toBe("58 2 1 1 3")
	end)

	t.test("SAFE-03-AC1 rebase reports only fresh event-time review crossings after a merge", function()
		local other, cfg = fresh()
		local session = SuspicionLogic.begin(other)
		addAll(other, cfg, { { "econ.rate", 2 }, { "econ.pets", 2 }, { "move.teleport" } }, T0, session)
		t.expect(other.sc).toBe(46)
		local events = { { s = "net.forge", t = T0, q = 1, k = 1 } }
		local _, _, _, alone = SuspicionLogic.rebase(SuspicionLogic.empty(), cfg, events, "late", T0 + 1)
		t.expect(alone).toBe(nil)
		local merged, n, before, peak, previous = SuspicionLogic.rebase(other, cfg, events, "late", T0 + 1)
		t.expect(previous).toBe(nil)
		t.expect(before).toBe("watch")
		t.expect(merged.sc).toBe(50)
		t.expect(SuspicionLogic.tierOf(merged, cfg, T0 + 1)).toBe("watch")
		t.expect(peak).toBe("review")
		local retried, again, _, repeated, saved =
			SuspicionLogic.rebase(SuspicionLogic.read(StorePort.deepCopy(merged)), cfg, events, "late", T0 + 61)
		t.expect(repeated).toBe(nil)
		t.expect(saved).toBe("review")
		t.expect(again).toBe(n)
		t.expect(retried.cnt["net.forge"]).toBe(1)
		t.expect(SuspicionLogic.reviewPeak(nil, "watch")).toBe(nil)
		t.expect(SuspicionLogic.reviewPeak("review", "restrict")).toBe("restrict")
		t.expect(SuspicionLogic.reviewPeak("restrict", peak)).toBe("restrict")

		-- A lost response may be retried with fresh events. A count-only event
		-- cannot cause a second crossing but must carry the existing one to q=2.
		local counted = { s = "net.forge", t = T0 + 2, q = 2, k = 1, z = true }
		local combined, _, _, freshPeak, priorPeak =
			SuspicionLogic.rebase(retried, cfg, { events[1], counted }, "late", T0 + 121)
		t.expect(freshPeak).toBe(nil)
		t.expect(priorPeak).toBe("review")
		local _, _, _, _, stale = SuspicionLogic.rebase(combined, cfg, events, "late", T0 + 181)
		t.expect(stale).toBe(nil)
		local _, _, _, _, exact = SuspicionLogic.rebase(combined, cfg, { counted }, "late", T0 + 181)
		t.expect(exact).toBe("review")
		local later = { s = "net.forge", t = T0 + 3, q = 3, k = 1, z = true }
		local _, _, _, _, unrelated = SuspicionLogic.rebase(combined, cfg, { later }, "late", T0 + 241)
		t.expect(unrelated).toBe(nil)
		local _, _, _, _, unrelatedRetry = SuspicionLogic.rebase(combined, cfg, { later }, "late", T0 + 301)
		t.expect(unrelatedRetry).toBe(nil)
		t.expect(combined.cnt["net.forge"]).toBe(3)
	end)

	-- AC2 ------------------------------------------------------------------------------------------------------

	t.test("SAFE-03-AC2 rate windows never pool across players or remotes", function()
		with({}, true, function(h)
			local a, b = stand(), stand()
			Suspicion.join(a)
			Suspicion.join(b)
			for i = 1, 2 do
				h.clk = i
				Suspicion.fromRateWindow(a, "SettingSet")
				Suspicion.fromRateWindow(a, "TradeInvite")
				Suspicion.fromRateWindow(b, "SettingSet")
			end
			t.expect(Suspicion.snapshot(a).score).toBe(0)
			t.expect(Suspicion.snapshot(b).score).toBe(0)
			h.clk = 3
			Suspicion.fromRateWindow(a, "SettingSet")
			t.expect(Suspicion.snapshot(a).score).toBe(3)
			t.expect(Suspicion.snapshot(b).score).toBe(0)
			Suspicion.fromRateWindow(b, "SettingSet")
			Suspicion.fromRateWindow(a, "TradeInvite")
			t.expect(Suspicion.snapshot(b).score).toBe(3)
			t.expect(Suspicion.snapshot(a).score).toBe(6)
		end)
	end)

	local HONEST = {
		seconds = 1800,
		respawnEvery = 400,
		hitchEvery = 300,
		hitch = 0.5,
		argsEvery = 500, -- an old client after an update (at 500, 1000 and 1500 s)
		ledgeAt = { 120, 1300 },
		staleEvery = 7,
		errorEvery = 240,
		refuseEvery = 25,
	}
	local function honest(profile: any, extra: { [string]: any }?): any
		local c = table.clone(HONEST) :: any
		c.profile = profile
		local more: { [string]: any } = extra or {}
		for k, v in more do
			c[k] = v
		end
		return c
	end

	t.test("SAFE-03-AC2 honest 30-minute sessions on every LagModel profile stay under watch", function()
		local names = {}
		for name in LagModel.PROFILES do
			table.insert(names, name)
		end
		table.sort(names)
		t.expect(#names).toBe(6)
		local runs: { { any } } = {}
		for _, name in names do
			table.insert(runs, { name, honest(LagModel.PROFILES[name]) })
		end
		-- the Studio profile with 2 s stalls of both directions every 3 minutes (Beam.spec "lag spike")
		table.insert(runs, { "STUDIO+stalls", honest(LagModel.PROFILES.STUDIO, { stallEvery = 180, stall = 2 }) })
		for i, run in runs do
			with({}, true, function(h)
				h.trust = "None"
				local p = stand(run[1])
				Suspicion.join(p)
				local case = table.clone(run[2]) :: any
				case.seed = i
				local stats = replay(h, p, case)
				local rec = Suspicion.recordOf(p)
				local pts = pointsOf(rec)
				local snap = Suspicion.snapshot(p)
				local name = run[1]
				-- the replay really ran its sources
				t.expect(`{name} sampled {stats.samples > 8000} reported {stats.reports > 10000}`)
					.toBe(`{name} sampled true reported true`)
				t.expect(`{name}: score {snap.score} under 20 {snap.score < 20}`)
					.toBe(`{name}: score {snap.score} under 20 true`)
				t.expect(`{name}: max tier {snap.tier}`).toBe(`{name}: max tier none`)
				-- only the old client's net.args scored; no move, thaw, flood or catch points
				t.expect(
					`{name}: {pts["move.return"]} {pts["move.teleport"]} {pts["thaw.replay"]} {pts["thaw.rate"]} {pts["net.flood"]} {pts["catch.reach"]} {pts["net.forge"]}`
				).toBe(`{name}: nil nil nil nil nil nil nil`)
				t.expect(`{name}: args {pts["net.args"]}`).toBe(`{name}: args 3`)
				t.expect(`{name}: returns {stats.returns} windows {stats.windows}`).toBe(`{name}: returns 0 windows 0`)
				t.expect(`{name}: tier never crossed {#h.tiers}`).toBe(`{name}: tier never crossed 0`)
			end)
		end
	end)

	t.test("SAFE-03-AC2 stale, error and paused refusals and DeviceTrustLevel None never add points", function()
		local function run(trust: string?, staleEvery: number, errorEvery: number): (number, string)
			local out, key = 0, ""
			with({}, true, function(h)
				h.trust = trust
				local p = stand()
				Suspicion.join(p)
				replay(
					h,
					p,
					honest(LagModel.PROFILES.STUDIO, {
						seconds = 600,
						staleEvery = staleEvery,
						errorEvery = errorEvery,
						argsEvery = 250,
						seed = 3,
					})
				)
				local snap = Suspicion.snapshot(p)
				out = snap.score
				local ids = {}
				for id, n in snap.counts do
					table.insert(ids, `{id}={n}`)
				end
				table.sort(ids)
				key = table.concat(ids, ",")
			end)
			return out, key
		end
		local quietScore, quietKey = run(nil, 1e9, 1e9)
		local loudScore, loudKey = run("None", 0.5, 2) -- 1,200 stale, 300 error and 300 paused refusals
		t.expect(`{loudScore} {loudKey}`).toBe(`{quietScore} {quietKey}`)
		t.expect(math.floor(quietScore + 0.5)).toBe(2) -- the old client's args refusals at 250 and 500 s
	end)

	t.test("SAFE-03-AC2 jumps under high ping, in the spawn grace and in a hitch are not counted", function()
		local function run(jumps: { any }, extra: { [string]: any }?): any
			local rec = nil
			with({}, true, function(h)
				local p = stand()
				Suspicion.join(p)
				local c = honest(LagModel.PROFILES.FIBER, {
					seconds = 700,
					respawnEvery = 195, -- a respawn at 195 s: the jump at 200 s is 5 s into the grace
					hitchEvery = 300, -- a 0.5 s hitch at 300 s; the jump at 301 s is inside its 3 s hold
					argsEvery = 1e9,
					jumps = jumps,
					pingOver = { { from = 95, to = 105, ping = 0.6 } },
				})
				local more: { [string]: any } = extra or {}
				for k, v in more do
					c[k] = v
				end
				replay(h, p, c)
				rec = StorePort.deepCopy(Suspicion.recordOf(p))
			end)
			return rec
		end
		local excused = run({ { t = 100, studs = 220 }, { t = 200, studs = 220 }, { t = 301, studs = 220 } })
		t.expect(`{excused.cnt["move.teleport"]} {excused.cnt["move.return"]} {excused.sc}`).toBe("nil nil 0")
		-- the same jump outside the lag rules scores (positive control): one teleport and the R21 returns
		local counted = run({
			{ t = 100, studs = 220 },
			{ t = 200, studs = 220 },
			{ t = 301, studs = 220 },
			{ t = 500, studs = 220 },
		})
		local alone = run({ { t = 500, studs = 220 } })
		t.expect(`{counted.cnt["move.teleport"]}`).toBe("1")
		t.expect(counted.cnt["move.return"] ~= nil).toBe(true)
		t.expect(`{counted.sc} {counted.cnt["move.return"]}`).toBe(`{alone.sc} {alone.cnt["move.return"]}`)
		-- a doubled beam under a ping over 0.35 s the whole time: no thaw signal; with a normal ping it scores
		local laggy = run({}, { beamX = 2, pingOver = { { from = 0, to = 1e9, ping = 0.4 } } })
		t.expect(`{laggy.cnt["thaw.rate"]} {laggy.cnt["thaw.replay"]}`).toBe("nil nil")
	end)

	t.test("SAFE-03-AC2 positive controls: each detector fires on its cheat", function()
		local function run(extra: { [string]: any }): any
			local rec = nil
			with({}, true, function(h)
				local p = stand()
				Suspicion.join(p)
				local c = honest(
					LagModel.PROFILES.FIBER,
					{ seconds = 600, argsEvery = 1e9, respawnEvery = 1e9, hitchEvery = 1e9 }
				)
				for k, v in extra do
					c[k] = v
				end
				replay(h, p, c)
				rec = StorePort.deepCopy(Suspicion.recordOf(p))
			end)
			return rec
		end
		local speed = pointsOf(run({ speedX = 2 }))
		t.expect(`speed x2: move.return {speed["move.return"]}`).toBe("speed x2: move.return 10")
		local beam = pointsOf(run({ beamX = 2 }))
		t.expect(`beam x2: thaw.rate {beam["thaw.rate"]} thaw.replay {beam["thaw.replay"]}`)
			.toBe("beam x2: thaw.rate 18 thaw.replay 5")
		local flood = pointsOf(run({ floodAt = { 100, 120, 140 } }))
		t.expect(`flood: net.flood {flood["net.flood"]}`).toBe("flood: net.flood 3")
		local fly = pointsOf(run({ flyAt = 200, flyFor = 3.5 }))
		t.expect(`fly: catch.reach {fly["catch.reach"]}`).toBe("fly: catch.reach 3")
	end)

	-- AC3 (offline half) ----------------------------------------------------------------------------------------

	t.test("SAFE-03-AC3 Studio mode keeps the score in memory: nothing written, no effects", function()
		with(nil, true, function(h)
			t.expect(Suspicion.mode()).toBe("memory")
			local p = stand()
			Suspicion.join(p)
			for _ = 1, 5 do
				Suspicion.fromRefusal(p, "TradeSetOffer", "not owned", 1, "forge")
			end
			for _ = 1, 6 do
				Suspicion.fromReturn(p, "movement")
			end
			Suspicion.fromTradeAnomaly(p, "tr-1")
			local snap = Suspicion.snapshot(p)
			t.expect(`{snap.score} {snap.tier} {snap.mode} {snap.writes}`).toBe("72 review memory 0")
			t.expect(`{#h.cases} {#h.tiers}`).toBe("0 0") -- no freeze, no restriction
			Suspicion.leave(p)
			h.t += 30
			Suspicion.join(p) -- the same server keeps it; a new session
			snap = Suspicion.snapshot(p)
			t.expect(`{math.floor(snap.score)} {snap.session}`).toBe("71 2")
		end)
	end)

	local function fiveMinutes(h: H, p: any)
		-- Same observations in both runs. Prior history is the only difference.
		for step = 0, 10 do
			h.t = T0 + step * 30
			h.clk = step * 30
			Suspicion.fromRefusal(p, "TradeSetOffer", "not owned", 1, "forge")
			for _ = 1, 6 do
				Suspicion.fromReturn(p, "movement")
			end
			Suspicion.step()
		end
	end

	t.test("SAFE-03-AC3 forge and 2x movement for 5 minutes rise to their caps (22 points: watch)", function()
		local port = StorePort.memory("ThawPet_test_Security_v1")
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			Suspicion.join(p)
			fiveMinutes(h, p)
			t.expect(port.dump().review).toBe(nil)
			local snap = Suspicion.snapshot(p)
			local function round(x: number): number
				return math.floor(x + 0.5)
			end
			t.expect(`{round(snap.score)} {snap.tier}`).toBe("22 watch")
			t.expect(`{snap.counts["net.forge"]} {snap.counts["move.return"]}`).toBe("11 66")
			t.expect(`{round(snap.cats.net)} {round(snap.cats.move)}`).toBe("12 10")
			-- the cap held: only the first 3 forge and 5 returns scored
			local pts = pointsOf(Suspicion.recordOf(p))
			t.expect(`{pts["net.forge"]} {pts["move.return"]}`).toBe("12 10")
		end)
	end)

	t.test("SAFE-03-AC3 the same five minutes with prior 30-point watch history reach default review", function()
		local port = StorePort.memory("security-history")
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			local rec, cfg = fresh()
			local session = SuspicionLogic.begin(rec)
			addAll(rec, cfg, { { "econ.rate", 2 }, { "econ.pets" } }, T0 - 601, session)
			t.expect(rec.sc).toBe(30)
			t.expect(rec.tier).toBe("watch")
			t.expect(port.update(key, function()
				return rec
			end, p.UserId)).toBe(true)
			Suspicion.join(p)
			t.expect(Suspicion.snapshot(p).tier).toBe("watch")
			fiveMinutes(h, p)
			local snap = Suspicion.snapshot(p)
			t.expect(math.floor(snap.score + 0.5)).toBe(52)
			t.expect(snap.tier).toBe("review")
			t.expect(snap.counts["net.forge"]).toBe(11)
			t.expect(snap.counts["move.return"]).toBe(66)
			t.expect(#h.cases).toBe(0)
			local data = port.dump()
			t.expect(data[key].tier).toBe("review")
			t.expect(data[key].writtenAt).toBe(T0 + 60)
			t.expect(#data.review.list).toBe(1)
			t.expect(data.review.list[1].u).toBe(p.UserId)
			t.expect(data.review.list[1].t).toBe("review")
		end)
	end)

	t.test("SAFE-03-AC3 with a store port: written on the crossing and the hard signal, never twice in 60 s", function()
		local port = StorePort.memory("ThawPet_test_Security_v1")
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			Suspicion.join(p)
			local key = `S_{p.UserId}`
			for _ = 1, 3 do
				Suspicion.fromRefusal(p, "TradeSetOffer", "not owned", 1, "forge")
			end
			for _ = 1, 3 do
				Suspicion.fromReturn(p, "movement")
			end
			t.expect(Suspicion.step()).toBe(0) -- 18: nothing crossed yet
			t.expect(port.dump()[key]).toBe(nil)
			Suspicion.fromReturn(p, "movement") -- 20: watch
			t.expect(Suspicion.step()).toBe(1)
			local stored = port.dump()[key]
			t.expect(`{stored.sc} {stored.tier} {stored.rev} {stored.sn}`).toBe("20 watch 1 1")
			-- a hard signal 10 s later: due at the 60 s mark, not before
			h.t = T0 + 10
			Suspicion.fromTradeAnomaly(p, "tr-1")
			for s = 11, 59 do
				h.t = T0 + s
				t.expect(`t+{s} {Suspicion.step()}`).toBe(`t+{s} 0`)
			end
			h.t = T0 + 60
			t.expect(Suspicion.step()).toBe(1)
			stored = port.dump()[key]
			t.expect(`{math.floor(stored.sc + 0.5)} {stored.tier} {stored.rev} {#stored.cases} {stored.cases[1].r}`)
				.toBe("70 review 2 1 tr-1")
			-- the review list holds the player
			local review = port.dump().review
			t.expect(`{#review.list} {review.list[1].u} {review.list[1].t}`).toBe(`1 {p.UserId} review`)
			-- effects heard on a test port (live behaviour); nothing banned or kicked: only these two kinds
			t.expect(`{#h.cases} {h.cases[1].c.id} {#h.tiers} {h.tiers[1].tier} {h.tiers[2].tier}`)
				.toBe("1 c1 2 watch review")
			-- leave 5 s later with 7 more points (a forge is capped: 0): written at the next 60 s mark (t + 120)
			h.t = T0 + 65
			Suspicion.fromRefusal(p, "TradeCancel", "x", 1, "args")
			Suspicion.fromRefusal(p, "TradeCancel", "x", 1, "forge")
			Suspicion.fromSample(p, 500, 16, 0.2)
			Suspicion.leave(p)
			h.t = T0 + 119
			t.expect(Suspicion.step()).toBe(0)
			h.t = T0 + 120
			t.expect(Suspicion.step()).toBe(1)
			stored = port.dump()[key]
			t.expect(
				`{math.floor(stored.sc + 0.5)} {stored.rev} {stored.cnt["net.args"]} {stored.cnt["net.forge"]} {stored.cnt["move.teleport"]}`
			).toBe("77 3 1 4 1")
			h.t = T0 + 500
			t.expect(Suspicion.step()).toBe(0) -- the player's state is gone after its last write
			t.expect(Suspicion.snapshot(p)).toBe(nil)
		end)
	end)

	t.test("SAFE-03-AC3 at leave: written when the points moved by 5 or more, not by 4", function()
		local port = StorePort.memory("ThawPet_test_Security_v1")
		with({ port = port, effects = false }, true, function(_h)
			local four, five = stand(), stand()
			Suspicion.join(four)
			Suspicion.join(five)
			Suspicion.fromRefusal(four, "TradeSetOffer", "not owned", 1, "forge")
			Suspicion.fromRefusal(five, "TradeSetOffer", "not owned", 1, "forge")
			Suspicion.fromRefusal(five, "PetLoadout", "args", 1, "args")
			Suspicion.leave(four)
			Suspicion.leave(five)
			Suspicion.step()
			local dump = port.dump()
			t.expect(`{dump[`S_{four.UserId}`]} {dump[`S_{five.UserId}`] ~= nil}`).toBe("nil true")
			t.expect(dump[`S_{five.UserId}`].sc).toBe(5)
			t.expect(dump.review).toBe(nil)
		end)
	end)

	t.test("SAFE-03-AC3 a failed read or write never loses or overwrites the stored record", function()
		local port = StorePort.memory("ThawPet_test_Security_v1")
		with({ port = port, effects = false }, true, function(h)
			local p = stand()
			-- the stored record (an earlier session) holds a hard signal
			port.update(`S_{p.UserId}`, function(_old: any): any
				local rec = SuspicionLogic.empty()
				SuspicionLogic.begin(rec)
				SuspicionLogic.add(rec, SuspicionLogic.defaults(), "pet.dupe", T0 - 100, 1, { ref = "uid-1" })
				return rec
			end)
			port.failNext(1)
			Suspicion.join(p) -- the read fails: this session starts from nothing in memory
			t.expect(#h.warns).toBe(1)
			for _ = 1, 3 do
				Suspicion.fromRefusal(p, "TradeSetOffer", "not owned", 1, "forge")
			end
			Suspicion.fromSample(p, 500, 16, 0.2) -- 18
			Suspicion.fromRefusal(p, "PetLoadout", "args", 2, "args") -- 20: watch, a write is due
			port.failNext(1)
			t.expect(Suspicion.step()).toBe(1) -- fails: retried 60 s later
			t.expect(#h.warns).toBe(2)
			h.t = T0 + 59
			t.expect(Suspicion.step()).toBe(0)
			h.t = T0 + 60
			t.expect(Suspicion.step()).toBe(1)
			local stored = port.dump()[`S_{p.UserId}`]
			-- merged: the earlier hard signal and this session's 20 points, nothing lost
			t.expect(`{stored.cnt["pet.dupe"]} {stored.cnt["net.forge"]} {stored.cnt["net.args"]} {#stored.cases}`)
				.toBe("1 3 2 1")
			t.expect(stored.sc > 69.99 and stored.sc < 70).toBe(true)
			t.expect(stored.tier).toBe("review")
			-- the session goes on from the merged record
			t.expect(Suspicion.snapshot(p).tier).toBe("review")
			local entry = port.dump().review.list[1]
			t.expect(entry.u).toBe(p.UserId)
			t.expect(entry.t).toBe("review")
		end)
	end)

	t.test("SAFE-07 deferred duplicate detection resolves with exactly the loaded case", function()
		local port = StorePort.memory("delayed-dupe")
		with({ port = port, effects = false }, true, function(h)
			h.deferred = {}
			local p = stand()
			Suspicion.join(p)
			local seen = {}
			local _, why = Suspicion.signal(p, "pet.dupe", { ref = "animal" }, function(result: any)
				table.insert(seen, result.case.id)
			end)
			t.expect(why).toBe("queued")
			t.expect(#seen).toBe(0)
			local pending = h.deferred :: { () -> () }
			h.deferred = nil
			for _, fn in pending do
				fn()
			end
			t.expect(#seen).toBe(1)
			t.expect(seen[1]).toBe(Suspicion.recordOf(p).cases[1].id)
		end)
	end)
	t.test("SAFE-03-AC3 signals before the record is read wait for it, with their own times", function()
		local port = StorePort.memory("ThawPet_test_Security_v1")
		with({ port = port, effects = false }, true, function(h)
			h.deferred = {}
			local p = stand()
			Suspicion.join(p)
			local res, why = Suspicion.signal(p, "net.forge")
			t.expect(`{res} {why}`).toBe("nil queued")
			h.t = T0 + 5
			Suspicion.signal(p, "net.args")
			local pending = h.deferred :: { () -> () }
			h.deferred = nil
			for _, fn in pending do
				fn()
			end
			local rec = Suspicion.recordOf(p)
			t.expect(`{math.floor(rec.sc + 0.5)} {rec.log[1].t - T0} {rec.log[2].t - T0} {rec.log[1].n}`)
				.toBe("5 0 5 1")
		end)
	end)

	t.test("SAFE-03-AC3 concurrent stale joins share the write gap and caps, but earn distinct sessions", function()
		local port = StorePort.memory("security-concurrent")
		with({ port = port, effects = false }, true, function(h)
			local first = stand()
			local second = table.clone(first) -- a separate local session for the same store key
			local key = Suspicion.keyOf(first.UserId)
			Suspicion.join(first)
			Suspicion.join(second)
			t.expect(Suspicion.snapshot(first).session).toBe(1)
			t.expect(Suspicion.snapshot(second).session).toBe(1)
			Suspicion.signal(first, "net.forge", { count = 3 })
			Suspicion.signal(first, "net.args", { count = 5 })
			Suspicion.signal(first, "move.return", { count = 2 })
			t.expect(Suspicion.step()).toBe(1)
			Suspicion.signal(second, "net.forge", { count = 3 })
			Suspicion.signal(second, "move.teleport", { count = 2 })
			t.expect(Suspicion.step()).toBe(1) -- transform sees the first write and defers
			t.expect(port.dump()[key].rev).toBe(1)
			h.t = T0 + 59
			t.expect(Suspicion.step()).toBe(0)
			h.t = T0 + 60
			t.expect(Suspicion.step()).toBe(1)
			local saved = port.dump()[key]
			t.expect(saved.rev).toBe(2)
			t.expect(saved.cnt["net.forge"]).toBe(6)
			t.expect(saved.win["net.forge"][1].p).toBe(12)
			t.expect(#saved.win["net.forge"]).toBe(1)
			t.expect(#saved.sk).toBe(2)
			t.expect(SuspicionLogic.sessions(saved, h.t)).toBe(2)
			t.expect(Suspicion.snapshot(second).session).toBe(2)
		end)
	end)

	t.test("SAFE-03-AC3 a hard crossing survives the next scheduler tick and disconnect", function()
		local port = StorePort.memory("security-delayed-review")
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			Suspicion.join(p)
			Suspicion.signal(p, "trade.anomaly")
			t.expect(Suspicion.snapshot(p).tier).toBe("review")
			Suspicion.leave(p)
			h.t = T0 + 1
			t.expect(Suspicion.step()).toBe(1)
			local data = port.dump()
			t.expect(data[key].cnt["trade.anomaly"]).toBe(1)
			t.expect(#data[key].cases).toBe(1)
			t.expect(data.review ~= nil).toBe(true)
			t.expect(#data.review.list).toBe(1)
			t.expect(data.review.list[1].u).toBe(p.UserId)
			t.expect(data.review.list[1].t).toBe("review")
		end)
	end)

	t.test("SAFE-03-AC3 a delayed merge-only crossing survives an unacknowledged commit", function()
		local inner = StorePort.memory("security-merge-only")
		local port = table.clone(inner)
		local loseReply = false
		port.update = function(key: string, fn: (any) -> any, userId: number?): boolean
			local ok = inner.update(key, fn, userId)
			if userId and loseReply then
				loseReply = false
				return false
			end
			return ok
		end
		with({ port = port, effects = true }, true, function(h)
			local first = stand()
			local second = table.clone(first)
			local key = Suspicion.keyOf(first.UserId)
			Suspicion.join(first)
			Suspicion.join(second)
			Suspicion.signal(first, "econ.rate", { count = 2 })
			Suspicion.signal(first, "econ.pets", { count = 2 })
			t.expect(Suspicion.step()).toBe(1)
			t.expect(inner.dump()[key].sc).toBe(40)
			Suspicion.signal(second, "move.teleport")
			Suspicion.signal(second, "net.forge")
			t.expect(Suspicion.snapshot(second).score).toBe(10)
			Suspicion.leave(second)
			h.t = T0 + 60
			loseReply = true
			t.expect(Suspicion.step()).toBe(1)
			t.expect(inner.dump()[key].sc).toBe(50)
			h.t = T0 + 120
			t.expect(Suspicion.step()).toBe(1)
			local data = inner.dump()
			t.expect(data[key].cnt["net.forge"]).toBe(1)
			t.expect(data.review ~= nil).toBe(true)
			t.expect(#data.review.list).toBe(1)
			t.expect(data.review.list[1].u).toBe(second.UserId)
			t.expect(data.review.list[1].t).toBe("review")
		end)
	end)

	t.test("SAFE-03-AC3 a discarded transform cannot manufacture a review crossing on retry", function()
		local inner = StorePort.memory("security-discarded-transform")
		local port = table.clone(inner)
		local attempted = nil :: any
		port.update = function(key: string, fn: (any) -> any, userId: number?): boolean
			if userId and not attempted then
				-- This speculative snapshot lost the race. Retry against the actual store,
				-- where the other session's points were never committed.
				local proposed, cfg = fresh()
				local session = SuspicionLogic.begin(proposed)
				addAll(proposed, cfg, { { "econ.rate", 2 }, { "econ.pets", 2 } }, T0, session)
				attempted = fn(proposed)
				return false
			end
			return inner.update(key, fn, userId)
		end
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			Suspicion.join(p)
			Suspicion.signal(p, "move.teleport")
			Suspicion.signal(p, "net.forge")
			Suspicion.leave(p)
			h.t = T0 + 1
			t.expect(Suspicion.step()).toBe(1)
			t.expect(attempted.sc).toBe(50)
			t.expect(inner.dump()[key]).toBe(nil)
			t.expect(inner.dump().review).toBe(nil)
			h.t = T0 + 61
			t.expect(Suspicion.step()).toBe(1)
			local data = inner.dump()
			t.expect(data[key].sc).toBe(10)
			t.expect(data[key].cnt["net.forge"]).toBe(1)
			t.expect(data.review).toBe(nil)
		end)
	end)

	t.test("SAFE-03-AC3 retry after an unacknowledged commit counts cases and signals once", function()
		local inner = StorePort.memory("security-unacknowledged")
		local port = table.clone(inner)
		local loseReply = true
		port.update = function(key: string, fn: (any) -> any, userId: number?): boolean
			local ok = inner.update(key, fn, userId)
			if userId and loseReply then
				loseReply = false
				return false
			end
			return ok
		end
		with({ port = port, effects = true }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			Suspicion.join(p)
			Suspicion.signal(p, "net.args", { count = 1 })
			Suspicion.signal(p, "trade.anomaly")
			t.expect(Suspicion.step()).toBe(1)
			t.expect(inner.dump()[key].cnt["trade.anomaly"]).toBe(1)
			h.t = T0 + 60
			t.expect(Suspicion.step()).toBe(1)
			local saved = inner.dump()[key]
			t.expect(saved.cnt["trade.anomaly"]).toBe(1)
			t.expect(saved.cnt["net.args"]).toBe(1)
			t.expect(#saved.cases).toBe(1)
			t.expect(#h.cases).toBe(1)
			t.expect(inner.dump().review.list[1].u).toBe(p.UserId)
		end)
	end)

	t.test(
		"SAFE-03-AC3 a review-list failure retries after disconnect without charging the hard signal again",
		function()
			local inner = StorePort.memory("security-review-retry")
			local port = table.clone(inner)
			local failReview = true
			port.update = function(key: string, fn: (any) -> any, userId: number?): boolean
				if key == "review" and failReview then
					failReview = false
					return false
				end
				return inner.update(key, fn, userId)
			end
			with({ port = port, effects = true }, true, function(h)
				local p = stand()
				local key = Suspicion.keyOf(p.UserId)
				Suspicion.join(p)
				Suspicion.signal(p, "trade.anomaly")
				t.expect(Suspicion.step()).toBe(1)
				local first = inner.dump()
				t.expect(first[key].tier).toBe("review")
				t.expect(first.review).toBe(nil)
				Suspicion.leave(p)
				h.t = T0 + 60
				t.expect(Suspicion.step()).toBe(1)
				local saved = inner.dump()
				t.expect(saved.review.list[1].u).toBe(p.UserId)
				t.expect(saved.review.list[1].t).toBe("review")
				t.expect(saved[key].cnt["trade.anomaly"]).toBe(1)
				t.expect(#h.cases).toBe(1)
				t.expect(Suspicion.snapshot(p)).toBe(nil)
			end)
		end
	)

	t.test("SAFE-03-AC3 close drains evidence queued before the read and an in-flight last write", function()
		local port = StorePort.memory("security-close")
		with({ port = port, effects = false }, true, function(h)
			h.deferred = {}
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			Suspicion.join(p)
			local _, why = Suspicion.signal(p, "net.args", { count = 5 })
			t.expect(why).toBe("queued")
			local waits = 0
			Suspicion.env.wait = function(seconds: number)
				waits += 1
				h.clk += seconds
				local pending = h.deferred :: { () -> () }
				h.deferred = {}
				for _, fn in pending do
					fn()
				end
			end
			Suspicion.close(5)
			t.expect(waits).toBe(2)
			t.expect(port.dump()[key].cnt["net.args"]).toBe(5)
			t.expect(Suspicion.snapshot(p)).toBe(nil)
			t.expect(#h.warns).toBe(0)
		end)
	end)

	t.test("SAFE-03-AC3 shutdown reports an ineligible write without breaking the throttle", function()
		local port = StorePort.memory("security-close-throttle")
		with({ port = port, effects = false }, true, function(h)
			local p = stand()
			local key = Suspicion.keyOf(p.UserId)
			Suspicion.join(p)
			Suspicion.signal(p, "trade.anomaly")
			t.expect(Suspicion.step()).toBe(1)
			Suspicion.signal(p, "net.args", { count = 5 })
			h.t = T0 + 1
			Suspicion.close(5)
			t.expect(port.dump()[key].rev).toBe(1)
			t.expect(#h.warns).toBe(1)
			t.expect(string.find(h.warns[1], "at shutdown", 1, true) ~= nil).toBe(true)
		end)
	end)

	t.test(
		"SAFE-03-AC1 live config snapshot refresh keeps the last valid tuning on invalid or failed refresh",
		function()
			with({}, true, function(h)
				local value: any = { tiers = { watch = 19 } }
				local fail = false
				local update: (() -> ())? = nil
				local snapshot = {
					GetValue = function(_self: any, key: string): any
						t.expect(key).toBe("security_tuning")
						return value
					end,
					Refresh = function()
						assert(not fail, "fixture refresh failure")
					end,
					UpdateAvailable = {
						Connect = function(_self: any, callback: () -> ())
							update = callback
						end,
					},
				}
				Suspicion.env.config = function(): any
					return {
						GetConfigAsync = function()
							return snapshot
						end,
					}
				end
				Suspicion.watchConfig()
				t.expect(Suspicion.config().tiers.watch).toBe(19)
				local refresh = update :: any
				value = { tiers = { watch = 18 } }
				refresh()
				t.expect(Suspicion.config().tiers.watch).toBe(18)
				value = { tiers = { watch = -1 } }
				refresh()
				t.expect(Suspicion.config().tiers.watch).toBe(18)
				fail = true
				value = { tiers = { watch = 17 } }
				refresh()
				t.expect(Suspicion.config().tiers.watch).toBe(18)
				t.expect(#h.warns).toBe(2)
			end)
		end
	)

	t.test("SAFE-03-AC3 wiring: every source hook is connected and nothing bans or kicks", function()
		local fsOk, fs = pcall(function(): any
			return (require :: any)("@lune/fs")
		end)
		if not fsOk then
			t.skip("source scan runs offline (Lune)")
		end
		local function source(path: string): string
			return (string.gsub(fs.readFile(path), "%-%-[^\n]*", ""))
		end
		local src = source("src/server/Systems/Suspicion.luau")
		for _, line in
			{
				"Guard.onReject(Suspicion.fromRefusal)",
				"Guard.onRateWindow(Suspicion.fromRateWindow)",
				"Movement.onSampled(Suspicion.fromSample)",
				"Movement.onReturned(Suspicion.fromReturn)",
				"Ice.onCorrection(Suspicion.fromCorrection)",
				"Catch.onReach(Suspicion.fromReach)",
				"Trade.onAnomaly(Suspicion.fromTradeAnomaly)",
				"RunService.Heartbeat:Connect(Suspicion.noteFrame)",
				"Players.PlayerAdded:Connect(Suspicion.join)",
				"Players.PlayerRemoving:Connect(Suspicion.leave)",
			}
		do
			t.expect(`{line} {string.find(src, line, 1, true) ~= nil}`).toBe(`{line} true`)
		end
		for _, banned in { ":Kick(", "BanAsync", "Bans.", "tradeBlock" } do
			t.expect(`{banned} {string.find(src, banned, 1, true) ~= nil}`).toBe(`{banned} false`)
		end
		-- each source fires its listeners
		local fires: { [string]: string } = {
			["src/server/Net/Guard.luau"] = "for _, hook in windowHooks do",
			["src/server/Systems/Movement.luau"] = "for _, fn in sampledListeners do",
			["src/server/Systems/Ice.luau"] = 'countReject(player, "scaled", math.max(0, claimed - used))',
			["src/server/Systems/Catch.luau"] = "for _, fn in reachListeners do",
			["src/server/Systems/Trade.luau"] = "for _, fn in anomalyListeners do",
		}
		for file, needle in fires do
			local text = source(file)
			t.expect(`{file} {string.find(text, needle, 1, true) ~= nil}`).toBe(`{file} true`)
		end
		t.expect(
			string.find(source("src/server/Systems/Ice.luau"), "for _, fn in correctionListeners do", 1, true) ~= nil
		)
			.toBe(true)
		t.expect(
			string.find(source("src/server/init.server.luau"), 'start("Suspicion", Suspicion.start)', 1, true) ~= nil
		)
			.toBe(true)
		-- the weights never replicate: Config/Security and Logic/SuspicionLogic live under the server
		t.expect(fs.isFile("src/server/Config/Security.luau")).toBe(true)
		t.expect(fs.isFile("src/shared/Config/Security.luau")).toBe(false)
		t.expect(fs.isFile("src/shared/Logic/SuspicionLogic.luau")).toBe(false)
	end)
end
