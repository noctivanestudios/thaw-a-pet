--!strict
-- COR-02 Core Ice rework (GAME_SPEC R12 rev 147, R14, §4 CoreIce; Logic/EventIceLogic, Logic/CoreIceLogic,
-- IceLogic's line count override, CoThawLogic's share rule, Config/Modifiers `coreWarmth`). Pure, runs
-- offline: `lune run tools/sim/run_specs.luau CoreIce.spec`.
--
-- COR-02-AC1: work = 75 x n^0.85 player-seconds for n = 1, 2, 4, 8, 12, 16; lines per layer
-- clamp(n0 + 3, 7, 19) in 3 layers. EventPace samples recent verified work every four seconds.
-- Only the remaining work is rescaled. IceLogic.layout honours the count override and every
-- seam keeps the layout rules' length.
-- COR-02-AC2: contributors and Coins for 1, 7 and 16 tracers of unequal shares; a watcher gets nothing.
-- (The pet roll, the one-rare rule and the lobby rests: tests/CoThaw.spec and tests/RareRest.spec.)
-- COR-02-AC3: Core Warmth x1.2 for 300 s from the latest reward (refreshed, never stacked), inside the
-- R14 cap with every boost; not in the save template; no product, pass or achievement grants it.
-- The Core Ice titles' counter (owner 2026-12-08: "both").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local Economy = require(Shared.Config.Economy) :: any
local Modifiers = require(Shared.Config.Modifiers) :: any
local Titles = require(Shared.Config.Titles) :: any
local Achievements = require(Shared.Config.Achievements) :: any
local Products = require(Shared.Products) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local SeamGeom = require(Shared.Logic.SeamGeom) :: any
local SeamLayout = require(Shared.Logic.SeamLayout) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
local EventIceLogic = require(Shared.Logic.EventIceLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local DataFolder = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Data")
local Template = require(DataFolder:WaitForChild("Template")) :: any

local NS = { 1, 2, 4, 8, 12, 16 }

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9) * math.max(1, math.abs(b))
end

local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

-- A client-side copy of a server state at its current melt (tests/CoThaw.spec): the hand traces it.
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

local function traceLine(share: any, who: any, s: any, k: number, now: number): number
	local flat = TraceHand.pass(mirror(s), k, { pace = 0.7 })
	CoThawLogic.lock(share, who, s, now)
	TraceLogic.replay(s, flat, 1e6)
	return CoThawLogic.spread(share, who, s, now)
end

-- A Core Ice thaw set for n players (the cube's face, the lobby's lines, the count override).
local function coreThaw(seed: number, n: number, factor: number?): (any, any)
	local plan = CoreIceLogic.plan(n)
	local lay = IceLogic.layout(CoreIceLogic.RARITY, seed, CoreIceLogic.CLASS, CoreIceLogic.LOBBY, plan.counts)
	local thaw = IceLogic.thaw({
		rarity = CoreIceLogic.RARITY,
		seed = seed,
		cls = CoreIceLogic.CLASS,
		biome = CoreIceLogic.LOBBY,
		need = 500,
		heat = 500,
		speed = 1,
		width = 1,
		factor = factor or 1,
		assist = ThawAssist.player(nil),
		face = Vector2.new(CoreIceLogic.SIZE, CoreIceLogic.SIZE),
		layout = lay,
	})
	return thaw, plan
end

-- Every string and key in a config table (nested), lower case.
local function words(v: any, out: { string }, seen: { [any]: boolean }?): { string }
	local done = seen or {}
	if type(v) == "string" then
		table.insert(out, string.lower(v))
	elseif type(v) == "table" and not done[v] then
		done[v] = true
		for k, x in v do
			words(k, out, done)
			words(x, out, done)
		end
	end
	return out
end

return function(t: any)
	t.test("COR-02 terminal fill survives batched attributes, never repeats for a late join or fade", function()
		local state = { seen = false, untilAt = 0 }
		local update = CoreIceLogic.completedChip
		t.expect(update(state, 1, false, false, 1)).toBe(false)
		t.expect(update(state, 2, true, false, 0.99)).toBe(false)
		t.expect(update(state, 3, false, false, 1)).toBe(true)
		t.expect(update(state, 4, false, false, 1)).toBe(true)
		t.expect(update(state, 4.25, false, false, 1)).toBe(false)
		t.expect(update(state, 5, true, false, 0.3)).toBe(false)
		t.expect(update(state, 6, false, false, nil)).toBe(false)
		t.expect(update(state, 7, false, true, nil)).toBe(false)
		t.expect(update(state, 8, false, false, 1)).toBe(false)
		t.expect(update(state, 9, true, false, 1)).toBe(false)
		t.expect(update(state, 10, false, false, nil)).toBe(false)
		t.expect(update(state, 10.1, false, false, 1)).toBe(true)
		t.expect(update(state, 10.2, true, false, 0)).toBe(false)
	end)
	-- COR-02-AC1 -------------------------------------------------------------------------------------------

	t.test("COR-02-AC1 work = 75 x n^0.85, lines clamp(n + 3, 7, hi), 3 layers for n = 1..16", function()
		local s = CoreIceLogic.STRENGTH
		t.expect(s.w1).toBe(75)
		t.expect(s.exp).toBe(0.85)
		t.expect(s.layers).toBe(3)
		t.expect(s.plus).toBe(3)
		t.expect(s.lo).toBe(7)
		-- the event layout supports the full group count
		t.expect(s.hi).toBe(19)
		t.expect(CoreIceLogic.LINES_SPEC_MAX).toBe(19)
		local want = {
			[1] = { 75, 7 },
			[2] = { 75 * 2 ^ 0.85, 7 },
			[4] = { 75 * 4 ^ 0.85, 7 },
			[8] = { 75 * 8 ^ 0.85, 11 },
			[12] = { 75 * 12 ^ 0.85, 15 },
			[16] = { 75 * 16 ^ 0.85, 19 },
		}
		for _, n in NS do
			local plan = CoreIceLogic.plan(n)
			t.expect(`{n}:{near(plan.work, want[n][1])}`).toBe(`{n}:true`)
			t.expect(`{n}:{plan.lines}`).toBe(`{n}:{want[n][2]}`)
			t.expect(#plan.counts).toBe(3)
			for _, c in plan.counts do
				t.expect(c).toBe(plan.lines)
			end
			-- the shared module keeps the spec's formula: clamp(n + 3, 7, 19)
			t.expect(EventIceLogic.lines(n, 3, 7, 19)).toBe(math.clamp(n + 3, 7, 19))
		end
		-- 16 players melt 75 x 16^0.85 = 791 player-seconds: about 49 s each, a solo 75 s
		t.expect(math.floor(CoreIceLogic.plan(16).work)).toBe(791)
		-- bad n reads as 1 player
		for _, bad in { 0, -3, 0 / 0, math.huge, 2.7 } do
			t.expect(EventIceLogic.players(bad)).toBe(if bad == 2.7 then 2 else 1)
		end
	end)

	t.test("COR-02-AC1 a change of worker count rescales only remaining work", function()
		local s = CoreIceLogic.STRENGTH
		local dwell = 37.5 -- any layout's own work at the reference rate
		for _, n in NS do
			local f = CoreIceLogic.factor(dwell, n)
			-- the block's whole melt at factor f holds the strength's work
			t.expect(near(dwell / f, EventIceLogic.work(n, s.w1, s.exp))).toBe(true)
			for _, n2 in NS do
				for _, left in { 0.2, 2 / 3, 1 } do
					-- after a sample at n2 players, the lines left (`left` of the length) hold work(n2) x left
					local f2 = CoreIceLogic.factor(dwell, n2)
					t.expect(near(dwell * left / f2, EventIceLogic.remaining(s, n2, left))).toBe(true)
				end
			end
		end
		-- more players: more work (a slower factor); bad inputs keep factor 1
		t.expect(CoreIceLogic.factor(dwell, 16) < CoreIceLogic.factor(dwell, 1)).toBe(true)
		t.expect(EventIceLogic.factor(0, 75)).toBe(1)
		t.expect(EventIceLogic.factor(10, 0 / 0)).toBe(1)

		-- Layer history is independent of the active count used by EventPace.
		local onLayer: { [number]: { [string]: number } } = { [1] = { A = 0.4, B = 0.1, C = 0 }, [2] = {} }
		local share: any = { layers = onLayer }
		t.expect(CoThawLogic.meltersOn(share, 1)).toBe(2)
		t.expect(CoThawLogic.meltersOn(share, 1, function(who: any): boolean
			return who ~= "B"
		end)).toBe(1)
		t.expect(CoThawLogic.meltersOn(share, 2)).toBe(0)
		t.expect(EventIceLogic.players(CoThawLogic.meltersOn(share, 3))).toBe(1)
	end)

	t.test("COR-02-AC1 offline: two tracers burst layer 1 of a 4-player Core Ice; a watcher is not counted", function()
		local thaw = coreThaw(4242, 4)
		local contact = TraceLogic.contact(thaw.thick, 80, thaw.zone)
		local canon = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, thaw.initial)
		local share = CoThawLogic.newShare(canon, "core")
		local a = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, 0)
		local b = TraceLogic.state(thaw.layers, thaw.scale, thaw.need * 1.4, contact, false, 0)
		local w = TraceLogic.state(thaw.layers, thaw.scale, thaw.need, contact, false, 0)
		CoThawLogic.attach(share, "A", a)
		CoThawLogic.attach(share, "B", b)
		CoThawLogic.attach(share, "W", w)
		t.expect(#canon.layers).toBe(3)
		t.expect(#canon.layers[1]).toBe(7)
		local now = 0
		for k = 1, 7 do
			now += 3
			traceLine(share, if k <= 4 then "A" else "B", if k <= 4 then a else b, k, now)
		end
		t.expect(canon.layer).toBe(2)
		t.expect(CoThawLogic.meltersOn(share, 1)).toBe(2)
		t.expect(CoThawLogic.meltersOn(share, 2)).toBe(0)
		-- the layer's melt split by who melted it
		local sum = (share.layers[1].A or 0) + (share.layers[1].B or 0)
		t.expect(near(sum, CoThawLogic.workOf(share, "A").length + CoThawLogic.workOf(share, "B").length, 1e-6))
			.toBe(true)
		t.expect(share.layers[1].W).toBe(nil)
	end)

	t.test("Dense Core and Great Ice keep every line traceable on the same square face", function()
		local rules = IceLogic.seamRules("lobby")
		for n = 11, 20 do
			for seed = 1, 24 do
				local layout = IceLogic.layout("rare", seed * 977, "core", "lobby", { n, n, n })
				for k, layer in layout do
					local paths = {}
					t.expect(#layer).toBe(n)
					for i, seam in layer do
						assert(seam.length >= Trace.MIN_SEAM, `short {seed}/{n}/{k}/{i}`)
						paths[i] = seam.points
					end
					local a = SeamGeom.audit(paths, rules)
					assert(
						a.crossings == 0
							and a.outside == 0
							and a.gap >= rules.gap - 1e-6
							and a.selfRatio >= 1 - 1e-6
							and a.turnOk,
						`{seed}/{n}/{k} {a.worst}`
					)
				end
			end
		end
	end)

	t.test("COR-02-AC1 the layout honours the count override; every seam keeps its length", function()
		t.expect(IceLogic.countsFrom("7,7,7")).toEqual({ 7, 7, 7 })
		t.expect(IceLogic.countsAttribute({ 10, 10, 10 })).toBe("10,10,10")
		local bads: { any } = { "", "0,7,7", "7,x,7", "7.5,7,7", "21", 7, string.rep("7,", 40) }
		for _, bad in bads do
			t.expect(IceLogic.countsFrom(bad)).toBe(nil)
		end
		t.expect(IceLogic.countsFrom(nil)).toBe(nil)
		t.expect(IceLogic.countsFrom(string.rep("1,", Trace.MAX_LAYERS) .. "1")).toBe(nil)
		local need = SeamLayout.need(Trace.MIN_SEAM)
		local short = 0
		for _, n in NS do
			local plan = CoreIceLogic.plan(n)
			for seed = 1, 6 do
				local lay = IceLogic.layout(
					CoreIceLogic.RARITY,
					seed * 131 + n,
					CoreIceLogic.CLASS,
					CoreIceLogic.LOBBY,
					plan.counts
				)
				t.expect(#lay).toBe(3)
				for _, layer in lay do
					t.expect(`n{n}:{#layer}`).toBe(`n{n}:{plan.lines}`)
					for _, seam in layer do
						if seam.length < need then
							short += 1
						end
					end
				end
				-- the same seed and counts give the same layout (server and every client)
				local again = IceLogic.layout(
					CoreIceLogic.RARITY,
					seed * 131 + n,
					CoreIceLogic.CLASS,
					CoreIceLogic.LOBBY,
					plan.counts
				)
				t.expect(again[2][3].length).toBe(lay[2][3].length)
			end
		end
		t.expect(short).toBe(0)
		-- no override: the block's own shape (COR-01 and every zone block unchanged)
		local own = IceLogic.layout(CoreIceLogic.RARITY, 77, CoreIceLogic.CLASS, CoreIceLogic.LOBBY)
		local same = IceLogic.layout(CoreIceLogic.RARITY, 77, CoreIceLogic.CLASS, CoreIceLogic.LOBBY, nil)
		t.expect(#own).toBe(#same)
		t.expect(own[1][1].length).toBe(same[1][1].length)
	end)

	t.test("COR-02-AC1 the strength's work is the layout's melt / the factor (Systems/Ice thawFactor)", function()
		for _, n in { 1, 8, 16 } do
			local thaw = coreThaw(900 + n, n)
			local dwell = EventIceLogic.dwell(thaw)
			t.expect(dwell > 0).toBe(true)
			local f = CoreIceLogic.factor(dwell, n)
			-- the thaw at factor f: the same contact per spot, seconds per spot / f
			local slowed = coreThaw(900 + n, n, f)
			t.expect(near(EventIceLogic.dwell(slowed), dwell, 1e-6)).toBe(true)
			t.expect(near(slowed.need, thaw.need / f, 1e-6)).toBe(true)
		end
	end)

	-- COR-02-AC2 -------------------------------------------------------------------------------------------

	t.test("COR-02-AC2 contributors and Coins for 1, 7 and 16 tracers of unequal shares", function()
		local total = 120
		local function shareOf(list: { { any } }): any
			local work = {}
			for _, e in list do
				work[e[1]] = { length = e[2] * total, lines = e[3] }
			end
			return { work = work, total = total, layers = {} }
		end
		local amount = 1000
		-- 1 tracer: the whole block, a fair share x1
		local solo = shareOf({ { "S", 1, 21 } })
		t.expect(CoThawLogic.shareContributor(solo, "S", 1)).toBe(true)
		t.expect(CoreIceLogic.shareCoins(amount, CoThawLogic.shareOf(solo, "S"), 1)).toBe(1000)
		-- 7 tracers: half a fair share is 1/14 (0.0714)
		local seven = shareOf({
			{ "a", 0.30, 2 },
			{ "b", 0.22, 1 },
			{ "c", 0.16, 0 },
			{ "d", 0.12, 0 },
			{ "e", 0.08, 0 }, -- above 1/14
			{ "f", 0.07, 0 }, -- under 1/14, no line: out
			{ "g", 0.05, 1 }, -- under, but closed a line
		})
		local want7 = { a = true, b = true, c = true, d = true, e = true, f = false, g = true }
		for who, yes in want7 do
			t.expect(`{who}:{CoThawLogic.shareContributor(seven, who, 7)}`).toBe(`{who}:{yes}`)
		end
		-- Coins: amount x clamp(share x 7, 0.5, 1.5)
		local function coins7(who: string): number
			return CoreIceLogic.shareCoins(amount, CoThawLogic.shareOf(seven, who), 7)
		end
		t.expect(coins7("a")).toBe(1500) -- 2.1 fair shares: the top
		t.expect(coins7("c")).toBe(math.floor(amount * 0.16 * 7)) -- 1.12
		t.expect(coins7("e")).toBe(math.floor(amount * 0.08 * 7)) -- 0.56
		t.expect(coins7("g")).toBe(500) -- a line with little melt: the floor
		-- 16 tracers around a fair share (1/16): every one qualifies, none reaches the old 25 % rule
		local list16: { { any } } = {}
		for i = 1, 16 do
			local share = (1 + (if i % 2 == 0 then 0.4 else -0.4)) / 16
			local entry: { any } = { `p{i}`, share, 0 }
			table.insert(list16, entry)
		end
		local sixteen = shareOf(list16)
		for i = 1, 16 do
			local who = `p{i}`
			t.expect(`{who}:{CoThawLogic.shareContributor(sixteen, who, 16)}`).toBe(`{who}:true`)
			t.expect(CoThawLogic.contributor(sixteen, who)).toBe(false)
			local c = CoreIceLogic.shareCoins(amount, CoThawLogic.shareOf(sixteen, who), 16)
			t.expect(c).toBe(if i % 2 == 0 then 1400 else 600)
		end
		-- exactly half a fair share qualifies; a hair under does not
		t.expect(EventIceLogic.contributor(0, total / 32, total, 16)).toBe(true)
		t.expect(EventIceLogic.contributor(0, total / 32 - 1e-3, total, 16)).toBe(false)
		-- a watcher: no work, no share, no Coins
		for _, sh in { solo, seven, sixteen } do
			t.expect(CoThawLogic.shareContributor(sh, "watcher", 16)).toBe(false)
			t.expect(CoThawLogic.shareOf(sh, "watcher")).toBe(0)
		end
		-- bad amounts and shares pay nothing extra
		t.expect(CoreIceLogic.shareCoins(0 / 0, 0.5, 2)).toBe(0)
		t.expect(CoreIceLogic.shareCoins(-5, 0.5, 2)).toBe(0)
		t.expect(CoreIceLogic.shareCoins(1000, 0 / 0, 2)).toBe(500)
	end)

	-- COR-02-AC3 -------------------------------------------------------------------------------------------

	t.test("COR-02-AC3 Core Warmth x1.2 for 300 s from the latest reward, refreshed, never stacked", function()
		t.expect(CoreIceLogic.WARMTH).toBe(1.2)
		t.expect(CoreIceLogic.WARMTH_SECONDS).toBe(300)
		local entries = {}
		for _, m in Modifiers.list do
			if m.when == "coreWarmth" then
				table.insert(entries, m)
			end
		end
		t.expect(#entries).toBe(1)
		t.expect(entries[1].mult).toBe(CoreIceLogic.WARMTH)
		t.expect(entries[1].stat).toBe("thawSpeed")
		t.expect(entries[1].source).toBe("event")
		t.expect(StatLogic.compute("thawSpeed", 1, { coreWarmth = true })).toBe(1.2)
		t.expect(StatLogic.compute("thawSpeed", 1, { coreWarmth = false })).toBe(1)
		-- rewarded at 1000, again at 1120: one window to 1420, not 1600 and not x1.44
		local untilAt = CoreIceLogic.warmthUntil(1000)
		t.expect(untilAt).toBe(1300)
		untilAt = CoreIceLogic.warmthUntil(1120)
		t.expect(untilAt).toBe(1420)
		t.expect(CoreIceLogic.warmth(untilAt, 1419)).toBe(1.2)
		t.expect(CoreIceLogic.warmth(untilAt, 1420)).toBe(1)
		t.expect(CoreIceLogic.warmth(nil, 0)).toBe(1)
	end)

	t.test("COR-02-AC3 with every boost Core Warmth stays inside the R14 cap", function()
		local all: { [string]: any } = {}
		for _, m in Modifiers.list do
			if m.when ~= "always" then
				all[m.when] = true
			end
		end
		local cap = Economy.SPEED_CAP
		t.expect(Modifiers.caps.thawSpeed).toBe(cap)
		for _, base in { 1, 2.5, 10, 40 } do
			all.coreWarmth = false
			local without = StatLogic.compute("thawSpeed", base, all)
			all.coreWarmth = true
			local with = StatLogic.compute("thawSpeed", base, all)
			t.expect(with <= cap).toBe(true)
			t.expect(near(with, math.min(cap, without * 1.2), 1e-9) or with == cap).toBe(true)
		end
	end)

	t.test("COR-02-AC3 session only, never sold or granted: not in the save, no product or achievement", function()
		for _, w in words(Template, {}) do
			t.expect(string.find(w, "warmth", 1, true)).toBe(nil)
		end
		for _, src in { Products, Achievements, Titles } do
			for _, w in words(src, {}) do
				t.expect(string.find(w, "corewarmth", 1, true)).toBe(nil)
			end
		end
		-- the only flag for it is `coreWarmth`, never a pass or a boost key
		for _, m in Modifiers.list do
			if m.id == "coreWarmth" then
				t.expect(m.source).toBe("event")
			end
		end
	end)

	-- The counter toward a title and the clock --------------------------------------------------------

	t.test("COR-02 the Core Ice titles' counter: 1, 25, then Core Warden at 100", function()
		local warden = Titles.byId.coreWarden
		t.expect(warden ~= nil).toBe(true)
		t.expect(warden.kind).toBe("core")
		t.expect(warden.rule.kind).toBe("cores")
		t.expect(warden.rule.count).toBe(100)
		t.expect(Titles.isLive(warden)).toBe(true)
		local function nextOf(cores: number): string
			local id, goal = CoreIceLogic.nextTitle(cores)
			return `{id}:{goal}`
		end
		t.expect(nextOf(0)).toBe("coreBreaker:1")
		t.expect(nextOf(1)).toBe("coreCrew:25")
		t.expect(nextOf(24)).toBe("coreCrew:25")
		t.expect(nextOf(25)).toBe("coreWarden:100")
		t.expect(nextOf(100)).toBe("nil:nil")
		t.expect(table.find(Achievements.byId["gen.cores"].tiers, nil) == nil).toBe(true)
		t.expect(#Achievements.byId["gen.cores"].tiers).toBe(3)
	end)

	t.test("COR-02 the announcement starts 20 s before each rise; the court counts players flat", function()
		-- spec rev 156: the first rise 300 s after the start, then every 900 s
		t.expect(CoreIceLogic.soonAt(nil)).toBe(280)
		t.expect(CoreIceLogic.soonAt(300)).toBe(1180)
		local c = Vector3.new(0, 5, 0)
		local pts = {
			Vector3.new(10, 40, 10), -- high above, inside flat
			Vector3.new(28, 5, 0), -- on the edge
			Vector3.new(20, 5, 20), -- 28.3: out
			Vector3.new(-5, 5, 3),
		}
		t.expect(CoreIceLogic.inCourt(pts, c)).toBe(3)
		t.expect(CoreIceLogic.inCourt({}, c)).toBe(1)
	end)
end
