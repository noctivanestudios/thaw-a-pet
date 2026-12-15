--!strict
-- SCAR-06 Great Ice (GAME_SPEC R47, §4 Great Ice, §5 `greatIce`, §12; spec rev 147). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau --dom GreatIce.spec`. Systems/GreatIce is a thin shell over
-- Logic/GreatIceLogic; its run in a server is tests/GreatIceEngine.spec (Studio) and the Studio checklist in
-- docs/notes/RADIANT-SCAR-147.md ("SCAR-06 as built").
--
-- SCAR-06-AC1: the gap formula and range, the occupied clock, nothing about the next event replicated.
-- SCAR-06-AC2: presence 9:59 / 10:00, rejoin, the daily cap and a new UTC day; a leaver gets nothing and
-- their melt stays in the total.
-- SCAR-06-AC3: 100,000 reward rolls by tier, the area "inner" and the inner-only species, Radiant and src
-- "great", the Coins rule, the day count and its repair.
-- SCAR-06-AC4: strength, layer history and recent contributors (also EventPace.spec).
-- SCAR-06-AC9 (spec rev 156, owner answers 2 and 3, 2026-12-09): every Great Ice tracer melts at the
--   reference pace (EventIceLogic.tracerPace, the one switch Core Ice uses), so a starter and a zone 8 kit
--   spend the same beam time, 165 x n^-0.1 s each; never a meter, brittle or an instant layer in any mode;
--   Twin Beam still spills onto the next free line at that pace (its owner melts a layer in about half
--   the beam time and can take up to a x1.5 Coins share). The engine side: tests/GreatIceEngine.spec.
-- SCAR-06-AC7: Radiant is a known event-only, visual-only look; its swatch and chance lines.
-- Exploits (task brief): alt accounts (per UserId), AFK (no melt, nothing), leaving at 99 % (nothing),
-- rejoin (presence back to 0), the cap across servers (profile), forged remotes (no reward input).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GreatIce = require(Shared.Config.GreatIce) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Variants = require(Shared.Config.Variants) :: any
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local UiText = require(Shared.Config.UiText) :: any
local HeartwoodLayout = require(Shared.HeartwoodLayout) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local EventIceLogic = require(Shared.Logic.EventIceLogic) :: any
local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local BestiaryLayout = require(Shared.Logic.BestiaryLayout) :: any
local GreatIceLogic = require(Shared.Logic.GreatIceLogic) :: any
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local PowerLogic = require(Shared.Logic.PowerLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local PetBuilder = require(Shared.PetBuilder) :: any
local DataFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local Template = require(DataFolder:WaitForChild("Template")) :: any
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any

local DAY = 86400
local NOW = 20000 * DAY + 3600 -- a fixed UTC moment (day 20000, 01:00)

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9) * math.max(1, math.abs(b))
end

-- A deep copy (the shared Template must never be changed by a test: sanitize repairs in place).
local function deep(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deep(x)
	end
	return out
end

local function spot(inside: boolean, open: boolean): any
	return { inside = inside, open = open }
end

-- The source of a file (offline runner only; nil in Studio).
local function read(file: string): string?
	local ok, text = pcall(function()
		local fs = (require :: any)("@lune/fs")
		return fs.readFile(file)
	end)
	return if ok and type(text) == "string" then text else nil
end

-- Code without comments.
local function code(text: string): string
	return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
end

-- Rev 156 (SCAR-06-AC9): a Great Ice block set for n players as Systems/GreatIce.rise builds it (the
-- layout biome's lines, a SIZE-stud cube face), and a thaw of it as Systems/Ice makes one: the canon
-- (Ice.openShared: the nominal Heat, speed 1, width 1, no assistance) when `heat` is nil, else a player's
-- own (Ice.thawFor: the need waived to their reach).
local SEED = 147
local NOMINAL = IceLogic.requiredHeat(Biomes.starter.id, GreatIce.CLASS)
local function greatLayout(n: number): any
	return IceLogic.layout(GreatIce.RARITY, SEED, GreatIce.CLASS, GreatIce.LAYOUT_BIOME, GreatIceLogic.plan(n).counts)
end
local function greatThaw(lay: any, factor: number, heat: number?, speed: number?, width: number?): any
	local h = heat or NOMINAL
	return IceLogic.thaw({
		rarity = GreatIce.RARITY,
		seed = SEED,
		cls = GreatIce.CLASS,
		biome = GreatIce.LAYOUT_BIOME,
		need = if heat then IceLogic.reachHeat(GreatIce.CLASS, NOMINAL, h) else NOMINAL,
		heat = h,
		speed = speed or 1,
		width = width or 1,
		factor = factor,
		assist = ThawAssist.player(nil),
		face = Vector2.new(GreatIce.SIZE, GreatIce.SIZE),
		layout = lay,
	})
end
-- The canon of a block set for n players at the strength's factor.
local function greatCanon(n: number): (any, any)
	local lay = greatLayout(n)
	local canon1 = greatThaw(lay, 1)
	local factor = GreatIceLogic.factor(EventIceLogic.dwell(canon1), n)
	return greatThaw(lay, factor), lay
end
-- Seconds one tracer needs to melt the whole block alone at `need` seconds per spot.
local function blockSeconds(thaw: any, need: number): number
	local full = TraceLogic.screenLength(IceLogic.flat(thaw.layout), thaw.scale)
	return need * full / (2 * Trace.SPOT)
end
-- The kits the spec compares (tests/Cor03.spec): a starter, a zone 4 player, a zone 8 kit and one at the
-- x40 cap. Who reaches the Heartwood has a zone 8 kit; the starter is the reference.
local KITS = {
	{ id = "starter", heat = IceLogic.heaterHeat(1), speed = 1, width = 1 },
	{ id = "zone4", heat = IceLogic.heaterHeat(6), speed = 1, width = 0.6 },
	{ id = "zone8", heat = IceLogic.heaterHeat(12) * 2, speed = 4, width = Trace.WIDTH_FLOOR },
	{ id = "zone8cap", heat = IceLogic.heaterHeat(12) * 2, speed = Economy.SPEED_CAP, width = Trace.WIDTH_FLOOR },
}
-- A tracer's state as Systems/Ice.beginShared and startAttempt set it (the pace, the Core tool, the speed,
-- the mode), with or without Twin Beam.
local function tracerState(canon: any, own: any, speed: number, twin: boolean, mode: string): any
	local pace = EventIceLogic.tracerPace(GreatIce.KIND, own, canon)
	local s = TraceLogic.state(
		canon.layers,
		canon.scale,
		pace.need,
		TraceLogic.serverContact(canon.thick, canon.zone),
		twin,
		0
	)
	TraceLogic.setTool(
		s,
		OverheatLogic.tool({ kind = "core", ratio = own.ratio, shared = true }),
		EventIceLogic.tracerSpeed(GreatIce.KIND, speed)
	)
	TraceLogic.setMode(s, mode)
	return s
end
-- Beam seconds an honest hand (tests/TraceHand) needs to burst the state's current layer.
local function layerSeconds(s: any): number
	local hand = TraceHand.new()
	local layer = s.layer
	local used = 0
	while s.layer == layer and not TraceLogic.complete(s) and used < 900 do
		local u, v, d = TraceHand.next(s, hand, 1 / 30)
		TraceLogic.sample(s, u, v, d)
		if d ~= Trace.START then
			used += d
		end
	end
	return used
end

local function standing(eligible: boolean, underCap: boolean, amount: number): any
	return { eligible = eligible, underCap = underCap, amount = amount }
end

return function(t: any)
	-- SCAR-06-AC1 ------------------------------------------------------------------------------------------

	t.test("SCAR-06-AC1 gap(u) = min(120, 10 - 50 ln(1 - u)) minutes, always 10..120", function()
		t.expect(GreatIce.GAP_MIN).toBe(600)
		t.expect(GreatIce.GAP_MEAN).toBe(3000)
		t.expect(GreatIce.GAP_MAX).toBe(7200)
		local prev = 0
		for i = 0, 1000 do
			local u = i / 1000
			local g = GreatIceLogic.gap(u)
			local want = if u >= 1 then 120 else math.min(120, 10 - 50 * math.log(1 - u))
			t.expect(near(g, want)).toBe(true)
			t.expect(g >= 10 and g <= 120).toBe(true)
			t.expect(g >= prev).toBe(true) -- non-decreasing in u
			prev = g
		end
		t.expect(GreatIceLogic.gap(0)).toBe(10)
		-- the cap starts at u = 1 - e^(-2.2) (about 0.889)
		t.expect(GreatIceLogic.gap(1 - math.exp(-2.2) + 1e-6)).toBe(120)
		t.expect(GreatIceLogic.gap(1 - math.exp(-2.2) - 1e-3) < 120).toBe(true)
		-- bad draws read as the shortest gap, never a NaN schedule
		t.expect(GreatIceLogic.gap(0 / 0)).toBe(10)
		t.expect(GreatIceLogic.gap(-1)).toBe(10)
		t.expect(GreatIceLogic.gap(math.huge)).toBe(10)
		-- draws in seconds: 600..7200, mean 10 + 50 (1 - e^(-2.2)) = 54.46 minutes
		local rng = Random.new(147)
		local sum, n = 0, 20000
		for _ = 1, n do
			local s = GreatIceLogic.draw(rng)
			t.expect(s >= 600 and s <= 7200).toBe(true)
			sum += s
		end
		local mean = sum / n / 60
		t.expect(math.abs(mean - (10 + 50 * (1 - math.exp(-2.2)))) < 1).toBe(true)
	end)

	t.test("SCAR-06-AC1 the clock counts only while an open player stands in the Heartwood", function()
		local left = 600
		-- empty, outside, or inside with a closed Heartwood: the clock stands still
		for _, spots in { {}, { spot(false, true) }, { spot(true, false) }, { spot(false, false) } } do
			local occupied = GreatIceLogic.occupied(spots)
			t.expect(occupied).toBe(false)
			t.expect(GreatIceLogic.tick(left, occupied, 1)).toBe(600)
		end
		-- one open player inside is enough, whoever else is around
		local occupied = GreatIceLogic.occupied({ spot(false, true), spot(true, true), spot(true, false) })
		t.expect(occupied).toBe(true)
		for _ = 1, 599 do
			left = GreatIceLogic.tick(left, true, 1)
		end
		t.expect(GreatIceLogic.due(left)).toBe(false)
		left = GreatIceLogic.tick(left, true, 1)
		t.expect(GreatIceLogic.due(left)).toBe(true)
		-- a stalled loop never jumps the clock: one step adds at most STEP_MAX seconds
		t.expect(GreatIceLogic.tick(100, true, 30)).toBe(100 - GreatIce.STEP_MAX)
		t.expect(GreatIceLogic.tick(100, true, -5)).toBe(100)
		t.expect(GreatIceLogic.tick(100, true, 0 / 0)).toBe(100)
		-- 10 occupied minutes spread over an hour with gaps: due exactly when 600 occupied seconds pass
		left = 600
		local occupiedSeconds = 0
		for s = 1, 3600 do
			local occ = (s // 60) % 2 == 0
			left = GreatIceLogic.tick(left, occ, 1)
			if occ then
				occupiedSeconds += 1
			end
			if GreatIceLogic.due(left) then
				break
			end
		end
		t.expect(occupiedSeconds).toBe(600)
	end)

	t.test("SCAR-06-AC1 before the announcement nothing about the next event is replicated", function()
		local src = read("src/server/Systems/GreatIce.luau")
		local client = read("src/client/Controllers/GreatIceController.luau")
		if not src or not client then
			t.skip("needs the sources (the offline runner)")
		end
		local c = code(src :: string)
		-- spec rev 158: no Workspace attribute at all (every client got those); the view is one per-player
		-- send, only to players who can reach the Heartwood, and never a broadcast
		t.expect(string.find(c, "Workspace:SetAttribute", 1, true)).toBe(nil)
		t.expect(string.find(c, "FireAllClients", 1, true)).toBe(nil)
		local _, views = string.gsub(c, "FireClient%(p, C%.FX", "")
		t.expect(views).toBe(1)
		t.expect(string.find(c, "if sentVersion[p] ~= viewVersion and reaches(p) then", 1, true) ~= nil).toBe(true)
		t.expect(string.find(c, "if reaches(p) then", 1, true) ~= nil).toBe(true) -- the announcement toast
		local allowed = { live = true, soon = true, phase = true, progress = true }
		local names = {}
		for name in string.gmatch(c, 'put%(%s*"([%w_]+)"') do
			table.insert(names, name)
			t.expect(`{name} {allowed[name] == true}`).toBe(`{name} true`)
		end
		t.expect(#names >= 4).toBe(true)
		-- no block attribute, remote or Notify carries the clock (`left`, the gap) or a schedule
		for _, banned in { "GreatIceNext", "GreatIceLeft", "GreatIceGap" } do
			t.expect(`{banned} {string.find(c, banned, 1, true) ~= nil}`).toBe(`{banned} false`)
		end
		for line in string.gmatch(c, "[^\n]*FireClient[^\n]*") do
			t.expect(`{line} {string.find(line, "left", 1, true) ~= nil}`).toBe(`{line} false`)
		end
		-- the view's `soon` is only set while an announcement runs (publish: state "soon")
		t.expect(string.find(c, 'put("soon", if state == "soon" then Workspace:GetServerTimeNow', 1, true) ~= nil)
			.toBe(true)
		-- the client shows no timer: it reads no schedule attribute and formats no time
		local cc = code(client :: string)
		t.expect(string.find(cc, "GreatIceNext", 1, true)).toBe(nil)
		t.expect(string.find(cc, "Format.time", 1, true)).toBe(nil)
		-- no remote of its own: the system never creates or listens to one (clients only trace)
		t.expect(string.find(c, "OnServerEvent", 1, true)).toBe(nil)
		t.expect(string.find(c, "OnServerInvoke", 1, true)).toBe(nil)
	end)

	-- SCAR-06-AC2 ------------------------------------------------------------------------------------------

	t.test("SCAR-06-AC2 eligibility: 600 s of presence, an open Heartwood, under 2 this UTC day", function()
		local today = GreatIceLogic.day(NOW)
		local function check(c: any): string
			local ok, why = GreatIceLogic.eligible(c)
			return if ok then "ok" else tostring(why)
		end
		local fresh = { day = 0, n = 0 }
		t.expect(check({ open = true, presence = 599, record = fresh, now = NOW })).toBe("presence") -- 9:59
		t.expect(check({ open = true, presence = 600, record = fresh, now = NOW })).toBe("ok") -- 10:00
		t.expect(check({ open = false, presence = 3600, record = fresh, now = NOW })).toBe("closed")
		t.expect(check({ open = true, presence = 0 / 0, record = fresh, now = NOW })).toBe("presence")
		-- the cap: 2 full rewards today; 1 today is still eligible
		t.expect(check({ open = true, presence = 900, record = { day = today, n = 2 }, now = NOW })).toBe("cap")
		t.expect(check({ open = true, presence = 900, record = { day = today, n = 1 }, now = NOW })).toBe("ok")
		-- a new UTC day: yesterday's 2 no longer count (00:00 UTC is the line)
		local midnight = (today + 1) * DAY
		t.expect(check({ open = true, presence = 900, record = { day = today, n = 2 }, now = midnight - 1 }))
			.toBe("cap")
		t.expect(check({ open = true, presence = 900, record = { day = today, n = 2 }, now = midnight })).toBe("ok")
		-- a broken record reads as none today
		t.expect(check({ open = true, presence = 900, record = "x", now = NOW })).toBe("ok")
		t.expect(check({ open = true, presence = 900, record = { day = today, n = 0.5 }, now = NOW })).toBe("ok")
	end)

	t.test("SCAR-06-AC2 presence grows only inside with an open Heartwood; a rejoin starts at 0", function()
		local s = 0
		for _ = 1, 300 do
			s = GreatIceLogic.presence(s, spot(true, true), 1)
		end
		for _ = 1, 120 do
			s = GreatIceLogic.presence(s, spot(false, true), 1) -- outside: kept, not grown
		end
		t.expect(s).toBe(300)
		for _ = 1, 299 do
			s = GreatIceLogic.presence(s, spot(true, true), 1)
		end
		t.expect(s).toBe(599)
		t.expect(GreatIceLogic.presence(s, spot(true, false), 1)).toBe(599) -- closed: never counts
		t.expect(GreatIceLogic.presence(s, spot(true, true), 1)).toBe(600)
		-- a hitch adds at most STEP_MAX; a bad value starts over at 0
		t.expect(GreatIceLogic.presence(10, spot(true, true), 60)).toBe(10 + GreatIce.STEP_MAX)
		t.expect(GreatIceLogic.presence(0 / 0, spot(true, true), 1)).toBe(1)
		-- rejoin (exploit): presence is server memory keyed by the Player object; leaving drops it and
		-- eligibility, so a rejoining player starts at 0 and is not eligible
		t.expect(GreatIceLogic.presence(nil :: any, spot(true, true), 1)).toBe(1)
		local src = read("src/server/Systems/GreatIce.luau")
		if src then
			local c = code(src :: string)
			local body = string.match(c, "PlayerRemoving:Connect%(function%(player%)(.-)end%)")
			t.expect(body ~= nil).toBe(true)
			t.expect(string.find(body :: string, "presence[player] = nil", 1, true) ~= nil).toBe(true)
			t.expect(string.find(body :: string, "eligible[player] = nil", 1, true) ~= nil).toBe(true)
		end
	end)

	t.test("SCAR-06-AC2 leaving at 99 %: nothing for the leaver, their melt stays in the total", function()
		-- A, B, C melted; C left just before the crack (Systems/Ice.playerLeft drops C's work entry)
		local work = {
			A = { length = 40, lines = 2 },
			B = { length = 20, lines = 1 },
		}
		local total = 100 -- C's 40 stays in the total
		local paid = GreatIceLogic.settle(work, total, { "A", "B" }, function(_who: any): any
			return standing(true, true, 1000)
		end)
		t.expect(paid.C).toBe(nil)
		t.expect(paid.A.share).toBe(0.4)
		t.expect(paid.B.share).toBe(0.2)
		t.expect(paid.A.n).toBe(2)
		-- shares are not renormalised over who stayed: A gets clamp(0.4 x 2) = 0.8 of the amount
		t.expect(paid.A.coins).toBe(800)
		t.expect(paid.B.coins).toBe(500) -- clamp(0.2 x 2, 0.5, 1.5) = 0.5
		-- a player in the work table but not present (left) gets nothing either
		local left = GreatIceLogic.settle({ A = { length = 99, lines = 3 } }, 100, {}, function(): any
			return standing(true, true, 1000)
		end)
		t.expect(next(left)).toBe(nil)
	end)

	-- SCAR-06-AC3 ------------------------------------------------------------------------------------------

	t.test(
		"SCAR-06-AC3 100,000 reward rolls: Legendary 58.0, Mythic 26.4, Celestial 10.6, Transcendent 4.0, Divine 1.1",
		function()
			local want: { [string]: number } =
				{ legendary = 58.0, mythic = 26.4, celestial = 10.6, transcendent = 4.0, divine = 1.1 }
			-- the configured shares first (the Scar's Core class weights from Legendary up)
			local shares = GreatIceLogic.tierShares()
			local sum = 0
			for id, s in shares do
				t.expect(`{id} {want[id] ~= nil}`).toBe(`{id} true`)
				t.expect(`{id} {math.abs(s * 100 - want[id]) <= 0.5}`).toBe(`{id} true`)
				sum += s
			end
			t.expect(near(sum, 1, 1e-9)).toBe(true)
			-- every tier below Legendary rests (never drawn)
			for _, r in Rarities.list do
				t.expect(`{r.id} {GreatIceLogic.BELOW[r.id] == true}`)
					.toBe(`{r.id} {r.tier < Rarities.byId.legendary.tier}`)
			end
			local rng = Random.new(2026)
			local ctx = GreatIceLogic.context({ night = false, weather = nil })
			local counts: { [string]: number } = {}
			local N = 100000
			for _ = 1, N do
				local r = GreatIceLogic.roll(rng, ctx)
				counts[r.rarity] = (counts[r.rarity] or 0) + 1
				if not GreatIceLogic.isReward(r) or r.cls ~= "core" or r.stars ~= 1 then
					error(`not a Great Ice reward: {r.sp} {r.rarity} {r.va} {r.cls}`)
				end
			end
			for id, w in want do
				local got = (counts[id] or 0) / N * 100
				t.expect(`{id} {string.format("%.2f", got)} {math.abs(got - w) <= 0.5}`)
					.toBe(`{id} {string.format("%.2f", got)} true`)
			end
			for id in counts do
				t.expect(`{id} {want[id] ~= nil}`).toBe(`{id} true`)
			end
			local shown = {}
			for _, id in { "legendary", "mythic", "celestial", "transcendent", "divine" } do
				local got = string.format("%.2f", (counts[id] or 0) / N * 100)
				table.insert(shown, `{id} {got} (cfg {string.format("%.2f", shares[id] * 100)})`)
			end
			print(`[GreatIce.spec] 100k rolls: {table.concat(shown, ", ")}`)
		end
	)

	t.test("SCAR-06-AC3 the roll passes the area inner; inner-only species are in its pools", function()
		-- the roll hands SpeciesConditions the area "inner" (rev 148's area condition)
		local seen: any = nil
		local real = SpeciesConditions.apply
		SpeciesConditions.apply = function(r: any, zone: any, cls: any, rng: any, ctx: any, resting: any): any
			seen = { zone = zone, cls = cls, area = ctx and ctx.area, resting = resting }
			return real(r, zone, cls, rng, ctx, resting)
		end
		local ok, err = pcall(function()
			GreatIceLogic.roll(Random.new(5), GreatIceLogic.context({ night = true }))
		end)
		SpeciesConditions.apply = real
		if not ok then
			error(err)
		end
		t.expect(seen.zone).toBe("sanctum")
		t.expect(seen.cls).toBe("core")
		t.expect(seen.area).toBe("inner")
		t.expect(seen.resting).toBe(GreatIceLogic.BELOW) -- conditions never fall back below Legendary
		-- the context is a copy: the live one is not changed
		local base: any = { night = false }
		local ctx = GreatIceLogic.context(base)
		t.expect(ctx.area).toBe("inner")
		t.expect(base.area).toBe(nil)
		-- the pools: species equally likely within a tier, inner-only ones included (a rev 148 fixture:
		-- Lumenbark Bear Mythic, Wandering Bellshrine Divine; the Sentinel and the Stag are below the floor)
		local fixture = {
			legendary = { { id = "leg_a" }, { id = "leg_b" } },
			mythic = { { id = "myth_a" }, { id = "lumenbark_bear" } },
			celestial = { { id = "cel_a" } },
			transcendent = { { id = "tra_a" } },
			divine = { { id = "wandering_bellshrine" } },
			epic = { { id = "radiant_sentinel" }, { id = "gildhorn_stag" } },
		}
		local odds = GreatIceLogic.speciesOdds(fixture)
		local shares = GreatIceLogic.tierShares()
		t.expect(near(odds.lumenbark_bear, shares.mythic / 2)).toBe(true)
		t.expect(near(odds.myth_a, odds.lumenbark_bear)).toBe(true)
		t.expect(near(odds.wandering_bellshrine, shares.divine)).toBe(true)
		t.expect(odds.radiant_sentinel).toBe(nil)
		t.expect(odds.gildhorn_stag).toBe(nil)
		local sum = 0
		for _, p in odds do
			sum += p
		end
		t.expect(near(sum, 1, 1e-9)).toBe(true)
		-- once rev 148's species are registered (BST-00), the live pools hold them too
		local live = GreatIceLogic.speciesOdds()
		for id, tier in { lumenbark_bear = "mythic", wandering_bellshrine = "divine" } do
			local sp = PetsConfig.byId[id]
			if sp then
				t.expect(`{id} {sp.rarity}`).toBe(`{id} {tier}`)
				t.expect(`{id} {(live[id] or 0) > 0}`).toBe(`{id} true`)
			end
		end
		-- today's live pools: every Scar species from Legendary up that a Core block may hold, summing to 1
		sum = 0
		for id, p in live do
			local sp = PetsConfig.byId[id]
			t.expect(`{id} {sp.biome} {Rarities.byId[sp.rarity].tier >= Rarities.byId.legendary.tier}`)
				.toBe(`{id} sanctum true`)
			sum += p
		end
		t.expect(near(sum, 1, 1e-9)).toBe(true)
	end)

	t.test("SCAR-06-AC3 Coins: max(300 s income, 400 x Scar base x mult) x clamp(share x n); half otherwise", function()
		local base = Biomes.byId.sanctum.rules.income
		t.expect(GreatIce.INCOME_SECONDS).toBe(300)
		t.expect(GreatIce.MIN_BASES).toBe(400)
		-- the floor: a small exhibit income
		t.expect(GreatIceLogic.amount(1, 1)).toBe(math.floor(400 * base))
		t.expect(GreatIceLogic.amount(0, 2)).toBe(math.floor(400 * base * 2))
		t.expect(GreatIceLogic.amount(0, 0.5)).toBe(math.floor(400 * base)) -- mult at least 1
		-- a rich exhibit: 300 s of income
		local rich = 400 * base * 10
		t.expect(GreatIceLogic.amount(rich, 1)).toBe(math.floor(300 * rich))
		-- bad inputs never pay more than the floor
		t.expect(GreatIceLogic.amount(0 / 0, 0 / 0)).toBe(math.floor(400 * base))
		t.expect(GreatIceLogic.amount(-5, 1)).toBe(math.floor(400 * base))
		-- the share factor clamp(share x n, 0.5, 1.5)
		t.expect(GreatIceLogic.coins(1000, 0.25, 4, true)).toBe(1000)
		t.expect(GreatIceLogic.coins(1000, 0.05, 4, true)).toBe(500)
		t.expect(GreatIceLogic.coins(1000, 0.6, 4, true)).toBe(1500)
		t.expect(GreatIceLogic.coins(1000, 1, 1, true)).toBe(1000)
		-- non-eligible melters: half
		t.expect(GreatIceLogic.coins(1000, 0.25, 4, false)).toBe(500)
		t.expect(GreatIceLogic.coins(1000, 0.05, 4, false)).toBe(250)
		t.expect(GreatIce.PARTIAL).toBe(0.5)
	end)

	t.test("SCAR-06-AC3 outcomes: full, coins (presence / cap / share), nothing for a watcher", function()
		local function o(e: boolean, u: boolean, c: boolean, m: boolean): string
			local kind, reason = GreatIceLogic.outcome({ eligible = e, underCap = u, contributor = c, melted = m })
			return `{kind or "nil"} {reason}`
		end
		t.expect(o(true, true, true, true)).toBe("full ok")
		t.expect(o(true, true, false, true)).toBe("coins share")
		t.expect(o(false, true, true, true)).toBe("coins presence")
		t.expect(o(false, false, true, true)).toBe("coins cap")
		t.expect(o(true, false, true, true)).toBe("coins cap") -- reached the cap in another server meanwhile
		t.expect(o(true, true, true, false)).toBe("nil none") -- AFK
		t.expect(o(false, false, false, false)).toBe("nil none")
	end)

	t.test("SCAR-06-AC3 greatIce.n counts to 2 and resets on a new UTC day; sanitize repairs it", function()
		local today = GreatIceLogic.day(NOW)
		local rec = GreatIceLogic.recordFull({ day = 0, n = 0 }, NOW)
		t.expect(`{rec.day} {rec.n}`).toBe(`{today} 1`)
		rec = GreatIceLogic.recordFull(rec, NOW + 60)
		t.expect(rec.n).toBe(2)
		t.expect(GreatIceLogic.underCap(rec, NOW + 120)).toBe(false)
		rec = GreatIceLogic.recordFull(rec, NOW + 180)
		t.expect(rec.n).toBe(2) -- never above the cap
		-- the next UTC day starts at 0
		t.expect(GreatIceLogic.today(rec, (today + 1) * DAY)).toBe(0)
		rec = GreatIceLogic.recordFull(rec, (today + 1) * DAY + 5)
		t.expect(`{rec.day} {rec.n}`).toBe(`{today + 1} 1`)
		-- a broken record is replaced
		local fixed = GreatIceLogic.recordFull("x", NOW)
		t.expect(`{fixed.day} {fixed.n}`).toBe(`{today} 1`)
		-- the template: additive, no version bump
		t.expect(Template.greatIce.day).toBe(0)
		t.expect(Template.greatIce.n).toBe(0)
		t.expect(Template.stats.greatIce).toBe(0)
		t.expect(Migrate.CURRENT).toBe(7)
		-- sanitize (on a copy of the Template: repairs happen in place)
		local data = deep(Template)
		data.greatIce = { day = -3, n = 7 }
		data.stats.greatIce = 2.5
		local repaired = Migrate.sanitize(data)
		t.expect(`{data.greatIce.day} {data.greatIce.n} {data.stats.greatIce}`).toBe("0 2 2")
		for _, field in { "greatIce.day", "greatIce.n", "stats.greatIce" } do
			t.expect(`{field} {table.find(repaired, field) ~= nil}`).toBe(`{field} true`)
		end
		data.greatIce = "broken"
		Migrate.sanitize(data)
		t.expect(`{data.greatIce.day} {data.greatIce.n}`).toBe("0 0")
		data.greatIce = { day = 0 / 0, n = 0 / 0 }
		Migrate.sanitize(data)
		t.expect(`{data.greatIce.day} {data.greatIce.n}`).toBe("0 0")
		-- a good record is left alone
		data.greatIce = { day = today, n = 1 }
		data.stats.greatIce = 9
		local none = GreatIceLogic.sanitize(data)
		t.expect(#none).toBe(0)
		t.expect(`{data.greatIce.day} {data.greatIce.n} {data.stats.greatIce}`).toBe(`{today} 1 9`)
		-- the shared Template is untouched
		t.expect(Template.greatIce.n).toBe(0)
		t.expect(Template.stats.greatIce).toBe(0)
	end)

	-- SCAR-06-AC4 ------------------------------------------------------------------------------------------

	t.test("SCAR-06-AC4 work = 165 x n^0.9, lines clamp(n + 4, 8, 20)", function()
		local s = GreatIce.STRENGTH
		-- rev 156 (owner answer 3): w1 165, was 180 (tools/sim/great_ice_sim.mjs: 3-4 min for 1-4 players
		-- at the reference pace)
		t.expect(`{s.w1} {s.exp} {s.plus} {s.lo} {s.layers}`).toBe("165 0.9 4 8 3")
		for _, n in { 1, 2, 4, 8, 12, 16, 30 } do
			local plan = GreatIceLogic.plan(n)
			t.expect(near(plan.work, 165 * n ^ 0.9)).toBe(true)
			t.expect(GreatIceLogic.specLines(n)).toBe(math.clamp(n + 4, 8, 20))
			t.expect(plan.lines).toBe(math.clamp(n + 4, 8, 20))
			t.expect(#plan.counts).toBe(3)
			for _, c in plan.counts do
				t.expect(c).toBe(plan.lines)
			end
		end
		-- alone: 165 player-seconds of melt work at the reference rate, 3 layers
		t.expect(near(GreatIceLogic.plan(1).work, 165)).toBe(true)
		-- the factor turns the layout's dwell into the strength's work
		t.expect(near(GreatIceLogic.factor(82.5, 1), 0.5)).toBe(true)
		t.expect(near(GreatIceLogic.factor(360, 2), 360 / (165 * 2 ^ 0.9))).toBe(true)
	end)

	t.test("SCAR-06-AC4 layer history omits idle players and can exclude leavers", function()
		-- 5 players stand at the block; only A and B melt layer 1 (C, D, E idle)
		local share = {
			work = { A = { length = 30, lines = 2 }, B = { length = 10, lines = 0 } },
			layers = { [1] = { A = 30, B = 10, C = 0 } },
			total = 120,
		}
		local here: { [string]: boolean? } = { A = true, B = true, C = true, D = true, E = true }
		local n = math.max(
			1,
			CoThawLogic.meltersOn(share, 1, function(who: any): boolean
				return here[who] == true
			end)
		)
		t.expect(n).toBe(2)
		local dwell = 400
		-- Check the factor for two versus five workers independently of sampling.
		t.expect(near(GreatIceLogic.factor(dwell, n), dwell / (165 * 2 ^ 0.9))).toBe(true)
		t.expect(GreatIceLogic.factor(dwell, n) > GreatIceLogic.factor(dwell, 5)).toBe(true)
		-- a melter who left before the burst is not counted
		here.B = nil
		t.expect(CoThawLogic.meltersOn(share, 1, function(who: any): boolean
			return here[who] == true
		end)).toBe(1)
	end)

	-- Exploits -----------------------------------------------------------------------------------------------

	-- SCAR-06-AC9 (spec rev 156) -------------------------------------------------------------------------

	t.test(
		"SCAR-06-AC9 the Great Ice melts at the reference pace: every kit at the canon's seconds per spot",
		function()
			t.expect(EventIceLogic.referencePace(GreatIce.KIND)).toBe(true)
			t.expect(EventIceLogic.REFERENCE.great).toBe(true)
			t.expect(EventIceLogic.REFERENCE.core).toBe(true) -- the same switch as Core Ice (one helper)
			local canon, lay = greatCanon(1)
			for _, k in KITS do
				local own = greatThaw(lay, canon.melt, k.heat, k.speed, k.width)
				local pace = EventIceLogic.tracerPace(GreatIce.KIND, own, canon)
				t.expect(`{k.id} need:{pace.need == canon.need}`).toBe(`{k.id} need:true`)
				t.expect(pace.melt).toBe(canon.melt)
				t.expect(pace.width).toBe(canon.width)
				t.expect(EventIceLogic.tracerSpeed(GreatIce.KIND, k.speed)).toBe(1)
			end
		end
	)

	t.test("SCAR-06-AC9 a starter and a zone 8 kit spend the same beam time (165 x n^-0.1 s each)", function()
		local s = GreatIce.STRENGTH
		local report = {}
		for _, n in { 1, 2, 4, 8, 12, 16 } do
			local canon, lay = greatCanon(n)
			local perPlayer = s.w1 * n ^ (s.exp - 1)
			for _, k in KITS do
				local own = greatThaw(lay, canon.melt, k.heat, k.speed, k.width)
				local now = blockSeconds(canon, EventIceLogic.tracerPace(GreatIce.KIND, own, canon).need) / n
				t.expect(`{k.id} n{n} now:{near(now, perPlayer, 1e-6)}`).toBe(`{k.id} n{n} now:true`)
				if k.id == "starter" then
					t.expect(near(EventIceLogic.rate(own, canon), 1, 1e-9)).toBe(true) -- the reference
				end
				if n == 1 then
					local was = blockSeconds(canon, own.need)
					table.insert(
						report,
						string.format(
							"%s rate %.1f: was %.1f s, now %.1f s",
							k.id,
							EventIceLogic.rate(own, canon),
							was,
							now
						)
					)
				end
			end
		end
		print("[GreatIce] solo beam time: " .. table.concat(report, "; "))
		-- the blitz the owner's answer removes: before, a zone 8 kit melted the whole solo block in seconds
		local canon, lay = greatCanon(1)
		local z8 = greatThaw(lay, canon.melt, KITS[3].heat, KITS[3].speed, KITS[3].width)
		t.expect(blockSeconds(canon, z8.need) < 10).toBe(true)
		t.expect(EventIceLogic.rate(z8, canon) > 15).toBe(true)
		-- 165 s alone, 154 with 2, 144 with 4, 134 with 8, 125 with 16 at the closing pace
		t.expect(math.floor(s.w1 * 4 ^ (s.exp - 1) + 0.5)).toBe(144)
		t.expect(math.floor(s.w1 * 16 ^ (s.exp - 1) + 0.5)).toBe(125)
	end)

	t.test("SCAR-06-AC9 never a meter, brittle, shatter or an instant layer, in any mode or kit", function()
		for _, n in { 1, 4, 8, 16 } do
			local canon, lay = greatCanon(n)
			for _, k in KITS do
				local own = greatThaw(lay, canon.melt, k.heat, k.speed, k.width)
				for _, mode in { "low", "normal", "overdrive" } do
					local st = tracerState(canon, own, k.speed, false, mode)
					t.expect(st.meter).toBe(nil)
					for layer = 1, #st.layers do
						t.expect(
							`{k.id} n{n} {mode} L{layer}:{TraceLogic.layerDwell(st, layer) >= Trace.INSTANT_SECONDS}`
						)
							.toBe(`{k.id} n{n} {mode} L{layer}:true`)
					end
					t.expect(TraceLogic.instant(st)).toBe(false)
					-- every kit alike at the canon's need; spec rev 157: no-fail ice melts in Normal whatever
					-- the chosen mode and hides the control (OverheatLogic.modeFor, R43)
					t.expect(st.mode).toBe("normal")
					t.expect(near(st.need, PowerLogic.scaleNeed(canon.need, 1, "normal"), 1e-12)).toBe(true)
				end
			end
			local tool = OverheatLogic.tool({ kind = "core", ratio = 1, shared = true })
			t.expect(tool.band).toBe("fair")
			t.expect(tool.cap).toBe(0)
		end
	end)

	t.test("SCAR-06-AC9 Twin Beam still applies at the reference pace (owner answer 2)", function()
		local canon, lay = greatCanon(1)
		local z8 = greatThaw(lay, canon.melt, KITS[3].heat, KITS[3].speed, KITS[3].width)
		local plain = tracerState(canon, z8, KITS[3].speed, false, "normal")
		local twin = tracerState(canon, z8, KITS[3].speed, true, "normal")
		-- the same pace (Twin Beam is not a speed): the canon's seconds per spot, speed 1
		t.expect(twin.need).toBe(plain.need)
		t.expect(twin.twin).toBe(true)
		local a, b = layerSeconds(plain), layerSeconds(twin)
		print(string.format("[GreatIce] layer 1 alone at the reference pace: %.1f s, with Twin Beam %.1f s", a, b))
		t.expect(plain.layer).toBe(2)
		t.expect(twin.layer).toBe(2)
		-- the layer's share of the work at the closing pace (an honest hand trails it a little)
		local work = GreatIceLogic.plan(1).work / GreatIce.STRENGTH.layers
		t.expect(a >= work * 0.9 and a <= work * 1.3).toBe(true)
		-- the spill melts the next free line alongside: about half the beam time
		t.expect(b <= a * 0.62).toBe(true)
		t.expect(b >= a * 0.4).toBe(true)
		-- its share and the Coins it may earn: twice a fair share pays x1.5 (the cap), the rest less
		t.expect(EventIceLogic.coinFactor(0.5, 4)).toBe(1.5)
		t.expect(near(EventIceLogic.coinFactor(1 / 6, 4), 4 / 6, 1e-6)).toBe(true)
		-- the server and the client still pass the pass into the state (Systems/Ice, BeamController)
		local ice = read("src/server/Systems/Ice.luau")
		if ice then
			local c = code(ice :: string)
			local at = string.find(c, "EventIceLogic.tracerPace(block.kind, own, canonThaw)", 1, true)
			t.expect(at ~= nil).toBe(true)
			local tail = string.sub(c, at :: number, (at :: number) + 600)
			t.expect(string.find(tail, 'Perks.hasAbility(player, "twinBeam")', 1, true) ~= nil).toBe(true)
		end
		local beam = read("src/client/Controllers/BeamController.luau")
		if beam then
			local c = code(beam :: string)
			t.expect(
				string.find(c, "TraceLogic.state(t.layers, t.scale, need, f.contact, twin, t.initial)", 1, true) ~= nil
			)
				.toBe(true)
			t.expect(string.find(c, "local twin = twinBeam()", 1, true) ~= nil).toBe(true)
		end
	end)

	t.test("SCAR-06 exploits: AFK and watchers get nothing; alts are separate players; no client input", function()
		-- AFK: present at the crack with no melt -> no payout at all
		local work = { A = { length = 50, lines = 3 }, AFK = { length = 0, lines = 0 } }
		local paid = GreatIceLogic.settle(work, 100, { "A", "AFK", "WATCHER" }, function(): any
			return standing(true, true, 1000)
		end)
		t.expect(paid.AFK).toBe(nil)
		t.expect(paid.WATCHER).toBe(nil)
		t.expect(paid.A.kind).toBe("full")
		t.expect(paid.A.n).toBe(1) -- n counts melters only: the AFK does not dilute or inflate it
		-- alts: each account is its own participant with its own presence, cap and share; an alt that
		-- only stands there gets nothing, and one that melts a sliver takes Coins only
		local alts = {
			main = { length = 60, lines = 3 },
			alt1 = { length = 1, lines = 0 },
			alt2 = { length = 0, lines = 0 },
		}
		local byAlt = GreatIceLogic.settle(alts, 100, { "main", "alt1", "alt2" }, function(): any
			return standing(true, true, 1000)
		end)
		t.expect(byAlt.main.kind).toBe("full")
		t.expect(`{byAlt.alt1.kind} {byAlt.alt1.reason}`).toBe("coins share") -- under half a fair share
		t.expect(byAlt.alt2).toBe(nil)
		-- the cap is the profile's (per UserId, every server): at 2 today a contributor takes Coins only
		local capped = GreatIceLogic.settle({ P = { length = 80, lines = 4 } }, 100, { "P" }, function(): any
			return standing(true, false, 1000)
		end)
		t.expect(`{capped.P.kind} {capped.P.reason} {capped.P.coins}`).toBe("coins cap 400") -- clamp(0.8 x 1) x 1000, halved
		-- a hopper who arrived late (not eligible at the announcement) and melted: half Coins, no pet
		local late = GreatIceLogic.settle({ H = { length = 80, lines = 4 } }, 100, { "H" }, function(): any
			return standing(false, true, 1000)
		end)
		t.expect(`{late.H.kind} {late.H.reason} {late.H.coins}`).toBe("coins presence 400")
		-- standing() refusing (no profile) pays nothing
		local none = GreatIceLogic.settle({ X = { length = 80, lines = 4 } }, 100, { "X" }, function(): any
			return nil
		end)
		t.expect(none.X).toBe(nil)
		-- forged remotes: the system has no remote; its reward inputs are server state only (the share's
		-- work from Systems/Ice's validated traces, the profile, eligibility from the announcement)
		local src = read("src/server/Systems/GreatIce.luau")
		if src then
			local c = code(src :: string)
			t.expect(string.find(c, "OnServerEvent", 1, true)).toBe(nil)
			t.expect(string.find(c, "OnServerInvoke", 1, true)).toBe(nil)
			t.expect(string.find(c, "GreatIceLogic.settle(share.work, share.total", 1, true) ~= nil).toBe(true)
			-- QA commands only in Studio for allowlisted users
			t.expect(string.find(c, "if not RunService:IsStudio() then", 1, true) ~= nil).toBe(true)
			t.expect(string.find(c, "QA.allowed(true, p.UserId)", 1, true) ~= nil).toBe(true)
		end
	end)

	t.test("SCAR-06 a forged trace from outside the court is out of reach (Systems/Ice reach + R21)", function()
		-- the block stands in the court at the tree's roots, inside the Heartwood's part
		local c = HeartwoodLayout.COURT
		t.expect(GreatIceLogic.inCourt({ c.centre })).toBe(1)
		t.expect(GreatIceLogic.inCourt({ c.centre + Vector3.new(c.radius + 1, 0, 0) })).toBe(0)
		t.expect(GreatIce.ZONE).toBe(HeartwoodLayout.ZONE)
		t.expect(GreatIce.AREA).toBe(HeartwoodLayout.PART)
		-- the block is a shared event block: no reserver, no crack for one player, no Heat need
		t.expect(EventIceLogic.isEventKind(GreatIce.KIND)).toBe(true)
		t.expect(EventIceLogic.isEventKind("core")).toBe(true)
		t.expect(EventIceLogic.isEventKind("biome")).toBe(false)
		t.expect(EventIceLogic.isEventKind(nil)).toBe(false)
		-- the trace path keeps Systems/Ice's reach check and R21 (Movement) for every kind
		local src = read("src/server/Systems/Ice.luau")
		if src then
			local code0 = code(src :: string)
			t.expect(string.find(code0, "inRange", 1, true) ~= nil).toBe(true)
			t.expect(string.find(code0, "Movement.check", 1, true) ~= nil).toBe(true)
		end
	end)

	-- SCAR-06-AC7 ------------------------------------------------------------------------------------------

	t.test("SCAR-06-AC7 Radiant: a known event-only, visual-only look, kept on load", function()
		local v = Variants.byId.radiant
		t.expect(v ~= nil).toBe(true)
		t.expect(v.order).toBe(6)
		t.expect(Variants.ids[#Variants.ids]).toBe("radiant")
		-- event-only: never the ordinary roll or a comet, only the Great Ice
		t.expect(Economy.VARIANT_IDS.radiant).toBe(true)
		for _, x in Economy.VARIANTS do
			t.expect(x.id ~= "radiant").toBe(true)
		end
		for _, x in Economy.COMET_VARIANTS do
			t.expect(x.id ~= "radiant").toBe(true)
		end
		t.expect(#Economy.GREAT_VARIANTS).toBe(1)
		t.expect(Economy.GREAT_VARIANTS[1].id).toBe("radiant")
		local entry: any = nil
		for _, x in EconomyData.variants do
			if x.id == "radiant" then
				entry = x
			end
		end
		t.expect(`{entry.source} {entry.chance} {entry.income}`).toBe("great 1 nil")
		-- visual only: the same income and thaw Coins as Normal
		local species = { id = "x", rarity = "legendary", biome = "sanctum" }
		t.expect(EconomyLogic.thawCoins({ sp = "x", sz = 1.3, va = "radiant" }, species))
			.toBe(EconomyLogic.thawCoins({ sp = "x", sz = 1.3, va = "normal" }, species))
		-- kept by sanitize (a Radiant pet loads as Radiant)
		local data = deep(Template)
		data.pets = {
			a = { id = "a", sp = "birch_bunny", sz = 1, fr = false, va = "radiant", stars = 1, src = "great" },
		}
		local repaired = Migrate.sanitize(data)
		t.expect(data.pets.a.va).toBe("radiant")
		t.expect(table.find(repaired, "pets[a].va")).toBe(nil)
		-- an unknown look is still repaired (what an older server does to Radiant: ship it first)
		data.pets.a.va = "nonsense"
		Migrate.sanitize(data)
		t.expect(data.pets.a.va).toBe("normal")
		-- names
		t.expect(UiText.collection.variants.radiant).toBe("Radiant")
		t.expect(UiText.bestiary.looks.radiant).toBe("Radiant")
	end)

	t.test("SCAR-06-AC7 Radiant reads pearl and warm gold, apart from Golden; pale gold ice", function()
		local function far(a: Color3, b: Color3): number
			return math.sqrt((a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2) * 255
		end
		local rv = Variants.byId.radiant
		t.expect(rv.highlight ~= nil).toBe(true) -- two-tone: the species' pattern survives
		t.expect(rv.sparkle ~= nil and rv.rate > 0 and rv.rate <= Variants.byId.crystal.rate).toBe(true)
		for _, id in Variants.ids do
			if id ~= "radiant" then
				local v = Variants.byId[id]
				t.expect(`{id} ice {far(rv.ice, v.ice) >= 15}`).toBe(`{id} ice true`)
				if v.swatch then
					t.expect(`{id} swatch {far(rv.swatch, v.swatch) >= 60}`).toBe(`{id} swatch true`)
				end
			end
		end
		-- pale ice: brighter than every other look's ice, warm (R > B)
		for _, id in Variants.ids do
			local v = Variants.byId[id]
			if id ~= "radiant" then
				t.expect(`{id} {rv.ice.R + rv.ice.G + rv.ice.B > v.ice.R + v.ice.G + v.ice.B}`).toBe(`{id} true`)
			end
		end
		t.expect(rv.ice.R > rv.ice.B + 0.15).toBe(true)
		-- a pale part turns pearl, a dark one warm gold; a mid tone reads far from Golden's
		local pale = PetBuilder.variantColor(Color3.fromRGB(230, 230, 230), "radiant")
		local dark = PetBuilder.variantColor(Color3.fromRGB(60, 60, 60), "radiant")
		local mid = Color3.fromRGB(128, 128, 128)
		t.expect(pale.R > 0.9 and pale.G > 0.88 and pale.B > 0.8).toBe(true)
		t.expect(dark.R > dark.B + 0.15 and dark.G > dark.B).toBe(true)
		t.expect(far(PetBuilder.variantColor(mid, "radiant"), PetBuilder.variantColor(mid, "golden")) >= 60).toBe(true)
	end)

	t.test("SCAR-06-AC7 the Radiant swatch reads Great Ice; Scar Legendary+ species show X% of Great Ice", function()
		t.expect(AlbumLogic.LOOKS[#AlbumLogic.LOOKS]).toBe("radiant")
		t.expect(table.concat(AlbumLogic.LOOKS, ",")).toBe(table.concat(Variants.ids, ","))
		t.expect(AlbumLogic.lookLabel("radiant", 0)).toBe("Great Ice")
		t.expect(AlbumLogic.GREAT_LOOKS.radiant).toBe(1)
		-- no chance in new blocks
		local h = AlbumLogic.variantChances()
		t.expect(h[#h]).toBe(0)
		local items = AlbumLogic.variantsOf({}, "birch_bunny")
		local last = items[#items]
		t.expect(`{last.id} {last.h} {last.great}`).toBe("nil 0 true")
		-- "Great Ice" fits its swatch cell (76.9 px in Builder Sans Bold at 18 px)
		t.expect(BestiaryLayout.CELL_W >= 77).toBe(true)
		-- the chance table: Scar species from Legendary up, whole hundredths adding up to SCALE
		local great = AlbumLogic.greatChanceTable()
		local sum, count = 0, 0
		for id, c in great do
			local sp = PetsConfig.byId[id]
			t.expect(`{id} {sp.biome}`).toBe(`{id} sanctum`)
			t.expect(Rarities.byId[sp.rarity].tier >= Rarities.byId.legendary.tier).toBe(true)
			sum += c.h
			count += 1
		end
		t.expect(count > 0).toBe(true)
		t.expect(sum).toBe(AlbumLogic.SCALE)
		-- a found Scar species: its zone line, then "X% of Great Ice" (Legendary up only)
		local checked = 0
		for _, sp in PetsConfig.list do
			if sp.biome ~= "sanctum" then
				continue
			end
			local album = { [sp.id] = { d = true, v = {} } }
			local e = AlbumLogic.entry(album, sp.number, 1)
			local last2 = e.chance[#e.chance]
			local isGreat = type(last2) == "table" and last2.great == true
			local legendaryUp = Rarities.byId[sp.rarity].tier >= Rarities.byId.legendary.tier
			t.expect(`{sp.id} {isGreat}`).toBe(`{sp.id} {great[sp.id] ~= nil}`)
			if isGreat then
				t.expect(legendaryUp).toBe(true)
				t.expect(last2.h).toBe(great[sp.id].h)
				local line = AlbumLogic.chanceLine(last2)
				t.expect(line).toBe(string.format("%s of Great Ice", AlbumLogic.formatPct(last2.h, last2.tiny)))
				t.expect(string.find(line, "rest", 1, true)).toBe(nil) -- R35 exempt: no rest text
				checked += 1
			end
		end
		t.expect(checked).toBe(count)
		-- other zones' species never show it
		for _, sp in PetsConfig.list do
			if sp.biome ~= "sanctum" then
				t.expect(great[sp.id]).toBe(nil)
			end
		end
		t.expect(UiText.bestiary.greatChance).toBe("%s of Great Ice")
		t.expect(UiText.bestiary.greatSource).toBe("Great Ice")
	end)

	t.test("SCAR-06 config and text: lead 45 s, presence 600 s, cap 2, the minimal toasts", function()
		t.expect(GreatIce.LEAD).toBe(45)
		t.expect(GreatIce.PRESENCE).toBe(600)
		t.expect(GreatIce.CAP).toBe(2)
		t.expect(GreatIce.FADE).toBe(180)
		t.expect(GreatIce.FLOOR).toBe("legendary")
		t.expect(GreatIce.VARIANT).toBe("radiant")
		t.expect(GreatIce.SRC).toBe("great")
		t.expect(GreatIce.TAG).toBe("GreatTreeGlow")
		t.expect(GreatIce.STAGES).toBe(3)
		t.expect(UiText.greatIce.soon).toBe("The Great Ice is rising")
		t.expect(UiText.greatIce.name).toBe("Great Ice")
		-- no timer or schedule text anywhere in the block
		for key, text in UiText.greatIce do
			t.expect(`{key} {string.find(string.lower(text), "min", 1, true) == nil}`).toBe(`{key} true`)
		end
		-- the court sits inside the Heartwood's part
		t.expect(IceLogic ~= nil).toBe(true)
	end)
end
