--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Offline chase simulation for the Catch runner (GAME_SPEC R19, rev 21). Runs the game's own
-- Logic/CatchLogic steering against a scripted owner in a zone-sized field of round obstacles
-- (ice blocks and prop clumps) and reports catch times, re-freezes and how fluidly the runner
-- moves. Not the engine: obstacles are circles, the floor is flat, the owner is a bot.
--
--   lune run tools/sim/catch_sim.luau                 all zones, all archetypes, Common
--   lune run tools/sim/catch_sim.luau --runs 40 --rarity rare --zones 1,8 --bot lead
--   lune run tools/sim/catch_sim.luau --gear 20 --speed 24 --zones 5   actual Net and Speed levels independently
--   lune run tools/sim/catch_sim.luau --gear 0        an owner without Boots and Net in every zone
--   lune run tools/sim/catch_sim.luau --behind 3      an owner 3 levels (one zone) under the zone's gear
--   lune run tools/sim/catch_sim.luau --felt --marks  the lead and cut bots run to a blink's mark once they
--                                                     see it (rev 167: the blink is predictable)
--   lune run tools/sim/catch_sim.luau --trace out.json   also write every chase's paths (for plots)
--   lune run tools/sim/catch_sim.luau --perf          steering cost and probe calls per tick
--   lune run tools/sim/catch_sim.luau --flightTurns  ground steering on obstacle fields, 16 flyers (no air rays)
--   lune run tools/sim/catch_sim.luau --perf16        CAT-04-AC3 mirror: the engine spec's 16-runner mix,
--                                                     median and p95 per tick, per-style cost and queries,
--                                                     and a Studio estimate scaled from the 10-runner run
--   lune run tools/sim/catch_sim.luau --runs 30 --check   exit 1 unless the rev 51 catch time holds
--     (owner: "double all of them, and add a per-zone multiplier"): the gear-matched Common median
--     (all archetypes pooled) is at least 1.3 x rev 50's in Birch, rises in every later zone and stays
--     within 15 % of Birch x (1 + catch.zoneTimeStep)^(zone - 1); every chase is caught, also 3
--     levels behind (the bot never gives up, so the R19 re-freeze never fires); the Rare / Common
--     chase stays within 20 % of the Birch ratio (rarer pets proportionally harder)
--   --step X / --runup S                              tuning only: override catch.zoneTimeStep / zoneRunUp
--   --walkx W                                         probe only: the owner bot walks W studs/s (Net and Speed
--                                                     for the ring stay as set), e.g. a walk cap during a chase
--   --ping                                            the phone profile: a 50-350 ms jittery round trip
--   --twist dig|slide                                 every runner gets the twist (R27)
--   --twist stun                                      CAT-06 on/off report for its eight species
--   --cover                                           CAT-05-AC2 (rev 173): the flight report and gates on the
--                                                     cover field (6 ridges, 2 hazard pools within the leash):
--                                                     every flight species in its zone at its rarity, lead /
--                                                     direct / 3 behind / phone ping, flight on and off (same
--                                                     seeds); with --felt the felt numbers (--runs per cell,
--                                                     the AC: 200); also part of --check (30 per bot)
--   --stance --cover --focus kilncoil  start beside the species' reference ice (diagnostic only)
--   --windows --cover --focus kilncoil  count missed retries and where a first loop completed
--   --windows --focus beluga --twist stun   attribute first loops to warning, first second after warning, or later
--   --focus beluga --twist stun   isolate failed seeds, or --focus kilncoil --cover (diagnostic only)
--   --encounters star_mammoth,inky_octopus,manta_glider   paired straight / sidestep bots at --size 1
--                                                     for CAT-07 with normal flight/stun decisions. The
--                                                     horizontal shove is an estimate, not a physics test.
--   --nobreakout                                      before spec rev 162b: the runner bolts on the first tick
--                                                     (comparison only; default: the breakout hold below)
--   --lock camera|hold|break|free  --react S          probe only: when the owner's controls come back after the
--                                                     crack (default camera: with movement) and how long the bot
--                                                     then takes to move (default REACT 0.5 s)
--   --meet [--runs N --zones 1,8 --rarity rare --arch heavy]   EXP-01 Living Field S4 (Logic/MeetLogic): the
--                                                     calm meeting that replaces the chase behind the
--                                                     experiment flag, on the same obstacle fields: per
--                                                     zone, temperament and owner (still, rush, approach,
--                                                     careless) the share met, median and p90 seconds from
--                                                     the crack, startles; exit 1 unless every still and
--                                                     approach owner meets within its ring time + 45 s
--   --lag                                             CAT-03-AC8 jitter report (tests/LagModel.luau),
--                                                     before and after the drawn-lag cap, then the chase
--                                                     start and owner hops (QA 2026-12-05 eve), then exits
--
-- Rev 73 (escape styles): obstacles have heights (blocks, trees, rocks, logs) and the field has a few
-- short fences, so the Vaulter's hurdle (the same contract Systems/Catch raycasts) sees what it can
-- jump; Polar (zone 7) has its slick sheets (Logic/SlickLogic) for runners and the owner, who drifts
-- on them. `--check` adds per style (archetype) x zone x chaser profile (lead, direct, 3 levels
-- behind, phone ping) and the Dig and Slide twists in their zones: every chase caught, no runner
-- stuck (2 s fleeing without moving), none inside an obstacle except mid-vault or underground, every
-- vault lands with a body's room clear and its arc clears what it jumps by VAULT_CLEAR. It prints
-- the per-style medians next to the rev 72 archetypes (OLD: the same harness and seeds, 30 runs).
--
-- The owner bot walks at the zone's gear-matched speed (Net = zone gear, Speed = zone gear x
-- boots.perGear, rev 100: 16 + 1 x 1.6 x gear; `--gear` and `--behind` count gear steps), sees the runner REWIND (0.25 s) late like a client does, reacts after 0.5 s (leaving
-- Thaw focus) and walks around obstacles. `--bot direct` walks at what it sees, `--bot lead`
-- (default) aims a little ahead of it, as players do.
--
-- Spec rev 162b (breakout, Config/Breakout): every runner stands where its block stood for the longest
-- class's break and a beat (CatchLogic.breakout with no class) before it runs, as Systems/Catch does; the
-- ring fills only in the beat and no re-freeze clock counts. BeamController returns movement with the
-- camera, before the runner bolts. Use --lock hold to reproduce the old later reaction.
-- Catch times count from the crack,
-- the breakout included.

local process = require("@lune/process")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local env = require("./lune_env")

local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local CFrame = roblox.CFrame
local Shared = env.game:GetService("ReplicatedStorage").Shared
local CatchLogic = env.require(Shared.Logic.CatchLogic)
local Encounter = env.require(Shared.Logic.EncounterLogic)
local Heart = env.require(Shared.Logic.HeartLogic)
local StunLogic = env.require(Shared.Logic.StunLogic)
local SlickLogic = env.require(Shared.Logic.SlickLogic)
local Archetypes = env.require(Shared.Config.Archetypes)
local Biomes = env.require(Shared.Config.Biomes)
local Pets = env.require(Shared.Config.Pets)
local EconomyData = env.require(Shared.Config.EconomyData)
local Breakout = env.require(Shared.Config.Breakout)

-- options ----------------------------------------------------------------------------------------
local opts = {
	runs = 40,
	rarity = "common",
	zones = { 1, 2, 3, 4, 5, 6, 7, 8 },
	bot = "lead",
	perf = false,
	archetypes = nil,
	gear = nil,
	behind = 0,
	marks = false, -- rev 167: bots run to a blink mark (--marks)
	trace = nil,
	nocap = false,
	ping = false,
	twist = nil,
}
do
	local a = process.args
	local i = 1
	while i <= #a do
		local k = a[i]
		if k == "--runs" then
			opts.runs = tonumber(a[i + 1])
			opts.explicitRuns = true
			i += 1
		elseif k == "--rarity" then
			opts.rarity = a[i + 1]
			i += 1
		elseif k == "--zones" then
			opts.zones = {}
			for z in string.gmatch(a[i + 1], "%d+") do
				table.insert(opts.zones, tonumber(z))
			end
			i += 1
		elseif k == "--bot" then
			opts.explicitBot = true
			opts.bot = a[i + 1]
			i += 1
		elseif k == "--arch" then
			opts.archetypes = {}
			for id in string.gmatch(a[i + 1], "[%a]+") do
				table.insert(opts.archetypes, id)
			end
			i += 1
		elseif k == "--gear" then
			opts.gear = tonumber(a[i + 1])
			i += 1
		elseif k == "--speed" then
			local speed = assert(tonumber(a[i + 1]), "pass a Speed level")
			assert(speed >= 0 and speed <= EconomyData.boots.maxLevel and speed % 1 == 0, "invalid Speed level")
			opts.speed = speed
			i += 1
		elseif k == "--marks" then
			opts.marks = true
		elseif k == "--behind" then
			opts.behind = tonumber(a[i + 1])
			i += 1
		elseif k == "--trace" then
			opts.trace = a[i + 1]
			i += 1
		elseif k == "--perf" then
			opts.perf = true
		elseif k == "--flightTurns" then
			opts.flightTurns = true
			opts.perf16 = true
		elseif k == "--perf16" then
			opts.perf16 = true
		elseif k == "--nocap" then
			opts.nocap = true
		elseif k == "--step" then
			-- tuning only: overrides EconomyData.catch.zoneTimeStep for this run
			EconomyData.catch.zoneTimeStep = tonumber(a[i + 1])
			i += 1
		elseif k == "--speedstep" then
			-- tuning only: overrides EconomyData.catch.zoneSpeedStep (runner speed per zone) for this run
			EconomyData.catch.zoneSpeedStep = tonumber(a[i + 1])
			i += 1
		elseif k == "--walkx" then
			-- probe only: the owner bot's walk speed (studs/s) in every chase
			opts.walkX = tonumber(a[i + 1])
			i += 1
		elseif k == "--runup" then
			-- tuning only: overrides EconomyData.catch.zoneRunUp for this run
			EconomyData.catch.zoneRunUp = tonumber(a[i + 1])
			i += 1
		elseif k == "--chase" then
			-- tuning only: "speed,space" for Polar and the Sanctuary (EconomyData catch.zoneChase, rev 116)
			local sp, sc = string.match(a[i + 1], "([%d%.]+),([%d%.]+)")
			EconomyData.catch.zoneChase = EconomyData.catch.zoneChase or {}
			for _, id in { "polar", "sanctum" } do
				EconomyData.catch.zoneChase[id] =
					{ speed = tonumber(sp), flightStunSpeed = tonumber(sp), space = tonumber(sc) }
			end
			i += 1
		elseif k == "--check" then
			opts.check = true
		elseif k == "--nobreakout" then
			opts.nobreakout = true
		elseif k == "--lock" then
			local lock = a[i + 1]
			assert(lock == "camera" or lock == "hold" or lock == "break" or lock == "free", "invalid --lock")
			opts.lock = lock
			i += 1
		elseif k == "--react" then
			-- probe only: seconds the owner bot takes to start moving once its controls are back (REACT)
			opts.react = tonumber(a[i + 1])
			i += 1
		elseif k == "--ping" then
			opts.ping = true
		elseif k == "--windows" then
			opts.windows = true
		elseif k == "--stance" then
			opts.stance = true
		elseif k == "--focus" then
			opts.focus = assert(a[i + 1], "pass a single species id")
			i += 1
		elseif k == "--encounters" then
			opts.encounters = assert(a[i + 1], "pass comma-separated species ids")
			i += 1
		elseif k == "--size" then
			opts.size = assert(tonumber(a[i + 1]), "expected a roll scale")
			assert(opts.size > 0 and opts.size <= 2.6, "roll scale must be above 0 and at most 2.6")
			i += 1
		elseif k == "--twist" then
			opts.twist = a[i + 1]
			i += 1
		elseif k == "--lag" then
			opts.lag = true
		elseif k == "--meet" then
			opts.meet = true
		elseif k == "--loops" then
			opts.loops = true
		elseif k == "--debug" then
			opts.debug = true
		elseif k == "--set" then
			-- tuning only (root-cause probes): "NAME=v,..." sets CatchLogic.NAME, "w.key=v" a score
			-- weight in CatchLogic.WEIGHTS and in every archetype's tuning that overrides it
			for name, v in string.gmatch(a[i + 1], "([%w_%.]+)=([%-%d%.]+)") do
				local key = string.match(name, "^w%.(%w+)$")
				if key then
					CatchLogic.WEIGHTS[key] = tonumber(v)
					for _, tu in CatchLogic.TUNING do
						if tu[key] ~= nil then
							tu[key] = tonumber(v)
						end
					end
				else
					CatchLogic[name] = tonumber(v)
				end
			end
			i += 1
		elseif k == "--hold" then
			opts.hold = tonumber(a[i + 1])
			i += 1
		elseif k == "--tune" then
			-- tuning only (spec rev 167 sweeps): "arch.key=v,..." sets an archetype's tuning key (v "nil" clears
			-- it), "twist.key=v" a twist's number in Archetypes.TWISTS
			for name, key, v in string.gmatch(a[i + 1], "([%a_]+)%.([%a_]+)=([%-%w%.]+)") do
				local tbl = CatchLogic.TUNING[name] or Archetypes.TWISTS[name]
				if not tbl then
					error(`--tune: no archetype or twist {name}`)
				end
				tbl[key] = if v == "nil" then nil else tonumber(v)
			end
			i += 1
		elseif k == "--felt" then
			opts.felt = true
		elseif k == "--cover" then
			opts.cover = true
		elseif k == "--twistonly" then
			opts.twistonly = true
		elseif k == "--fences" then
			opts.fences = tonumber(a[i + 1])
			i += 1
		elseif k == "--rarities" then
			opts.rarities = {}
			for id in string.gmatch(a[i + 1], "[%a]+") do
				table.insert(opts.rarities, id)
			end
			i += 1
		elseif k == "--json" then
			opts.json = a[i + 1]
			i += 1
		elseif k == "--see" then
			-- probe only: the owner bot sees the runner this many seconds late (default REWIND 0.25; a
			-- person reacting is about 0.45: the drawn pet plus a quarter second)
			opts.see = tonumber(a[i + 1])
			i += 1
		elseif k == "--profiles" then
			opts.profiles = {}
			for name in string.gmatch(a[i + 1], "[%a]+") do
				opts.profiles[name] = true
			end
			i += 1
		end
		i += 1
	end
end

assert(not (opts.flightTurns and opts.check), "--flightTurns is a diagnostic, not the release gate")
if opts.speed then
	assert(opts.gear and opts.gear % 1 == 0 and opts.gear >= 0 and opts.gear <= EconomyData.net.maxLevel, "pass --gear for the Net level")
	assert(not (opts.check or opts.loops or opts.cover or opts.felt or opts.lag or opts.perf or opts.perf16 or opts.walkX or opts.twist == "stun"), "--speed is for individual chases or --encounters only")
end

assert(not (opts.cover and opts.twist == "stun"), "--cover and --twist stun select different reports")
if opts.stance then
	assert(opts.focus and opts.cover, "--stance requires --cover --focus <flight species>")
	local ice = env.require(Shared.Logic.IceLogic)
	local frame = env.require(Shared.Logic.FocusFrame)
	local sp = assert(Pets.byId[opts.focus], "unknown species")
	local size = ice.blockFor(sp.biome, ice.fixed(sp.id))
	local spot = frame.spot(frame.face(CFrame.new(), size, 1), 1, 0)
	opts.stanceRadius = spot.Magnitude
	print(string.format("Diagnostic | %s | front thaw spot %.3f studs from centre", sp.id, opts.stanceRadius))
end
if opts.windows then
	assert(opts.focus and (opts.cover or opts.twist == "stun"), "--windows requires --cover or --twist stun and a matching --focus")
end
if opts.focus then
	local kind = if opts.cover then "flight" elseif opts.twist == "stun" then "stun" else nil
	assert(kind and Pets.byId[opts.focus] and Archetypes.twistOf(opts.focus) == kind, "use --cover or --twist stun with a matching species")
	assert(not (opts.check or opts.loops or opts.lag or opts.encounters or opts.perf or opts.perf16), "--focus cannot run a release gate")
	print("Diagnostic only, single species " .. opts.focus)
end

local function ownerStats(gear)
	local b = EconomyData.boots
	local boots = opts.speed or gear * (b.perGear or 1)
	local walk = opts.walkX or b.walkSpeed + b.speedStep * boots
	return walk, boots
end

-- `--lag` (CAT-03-AC8, 2026-12-05): the jittery-connection report of tests/LagModel.luau, before
-- (snapshot buffer alone) and after (own runner drawn at most CatchLogic.drawLagMax behind the server
-- clock), for the server's unknown smoothing of the owner's character (hold) 0.05, 0.07 and 0.1 s:
-- share of server ticks where the owner's screen showed the pet within 0.8 x the net radius for more
-- than 0.2 s but it did not count, the longest such run, and the most frames drawn past the newest pose.
if opts.lag then
	local LagModel = env.require(env.game:GetService("ServerStorage").Tests.LagModel)
	local studio = { min = 0.025, jitter = 0.15 }
	local conns = {
		{ "studio 25+150, ping 0.145", studio, 0.145 },
		{ "studio 25+150, mean ping", studio, nil },
		{ "25+150 skewed", { min = 0.025, jitter = 0.15, shape = "skewed" }, nil },
		{ "350 ms jittery", { min = 0.1, jitter = 0.15 }, 0.35 },
		{ "4G preset", { min = 0.05, jitter = 0.025 }, nil },
	}
	local sanctum = Biomes.list[8]
	local jumper =
		math.min(Archetypes.byId.jumper.tuning.speed * CatchLogic.zoneSpeed(8), CatchLogic.speedCap(sanctum.rules.gear))
	local walk8 = CatchLogic.speedCap(sanctum.rules.gear)
	local chases = {
		{ jumper, walk8, CatchLogic.netRadius(3) },
		{ jumper, walk8, CatchLogic.netRadius(sanctum.rules.gear) },
		{ Archetypes.byId.runner.tuning.speed, CatchLogic.speedCap(0), CatchLogic.netRadius(0) },
	}
	for _, hold in { 0.05, 0.07, 0.1 } do
		for _, capped in { false, true } do
			for _, c in conns do
				local misses, ticks, late, ext = 0, 0, 0, 0
				for _, ch in chases do
					for _, path in { "away", "zigzag", "circle" } do
						for seed = 1, 10 do
							local r = LagModel.run({
								speed = ch[1],
								walk = ch[2],
								radius = ch[3],
								down = c[2],
								up = c[2],
								ping = c[3],
								path = path,
								hold = hold,
								seed = seed,
								seconds = 10,
								drawMax = if capped then CatchLogic.drawLagMax else nil,
							})
							misses += r.misses
							ticks += r.ticks
							late = math.max(late, r.late)
							ext = math.max(ext, r.extrapolated)
						end
					end
				end
				print(
					string.format(
						"hold %.2f %-6s %-26s missed %5.2f %% of %d ticks, longest %.1f s, extrapolated <= %.0f %%",
						hold,
						if capped then "after" else "before",
						c[1],
						100 * misses / ticks,
						ticks,
						late,
						100 * ext
					)
				)
			end
		end
	end
	-- QA 2026-12-05 eve: the chase from its release (`start`) and an owner who bunny-hops (the server's
	-- view of them in the air `air` s staler), hold 0.05; "round 2" is the cap QA ran (half the ping as
	-- the owner's trip, UP_MARGIN 0.1), "now" CatchLogic.drawLagMax with the measured pose trip. `off`:
	-- the most the drawn pet strayed off the runner's real path (studs, the visual cost).
	local function round2(p: number): number
		return math.max(CatchLogic.rewind(p) - p / 2 - CatchLogic.DRAW_SMOOTH_LAG - 0.1, p / 2 + CatchLogic.TICK)
	end
	local fiber = { min = 0.008, jitter = 0 }
	local scenarios = {
		{ "start", true, false, 0 },
		{ "hops air 0.1", false, true, 0.1 },
		{ "start + hops air 0.1", true, true, 0.1 },
		{ "hops air 0.15", false, true, 0.15 },
	}
	local links = {
		{ "fiber 8 ms", fiber, nil },
		{ "4G preset", { min = 0.05, jitter = 0.025 }, nil },
		{ "studio 25+150, ping 0.13", studio, 0.13 },
		{ "350 ms jittery", { min = 0.1, jitter = 0.15 }, 0.35 },
	}
	for _, sc in scenarios do
		for _, now in { false, true } do
			for _, c in links do
				local misses, ticks, late, startLate, off = 0, 0, 0, 0, 0
				for _, ch in chases do
					for _, path in { "away", "zigzag" } do
						for seed = 1, 4 do
							local r = LagModel.run({
								speed = ch[1],
								walk = ch[2],
								radius = ch[3],
								down = c[2],
								up = c[2],
								ping = c[3],
								path = path,
								hold = 0.05,
								seed = seed,
								seconds = 6,
								start = sc[2],
								hop = sc[3],
								airHold = sc[4],
								drawMax = if now then CatchLogic.drawLagMax else round2,
							})
							misses += r.misses
							ticks += r.ticks
							late = math.max(late, r.late)
							startLate = math.max(startLate, r.startLate)
							off = math.max(off, r.offPath.max)
						end
					end
				end
				print(
					string.format(
						"%-21s %-8s %-26s missed %5.2f %% of %d ticks, longest %.1f s (start %.1f s), off <= %.2f",
						sc[1],
						if now then "now" else "round 2",
						c[1],
						100 * misses / ticks,
						ticks,
						late,
						startLate,
						off
					)
				)
			end
		end
	end
	process.exit(0)
end

local HX, HZ = 120, 220 -- zone half size (Config/Biomes: 240 x 440)
local CENTRE = Vector3.new(0, 0, 0)
local DT = CatchLogic.TICK
local SEE = CatchLogic.REWIND -- the owner's view lags the server by this much
-- the look-back Systems/Catch uses for that view (rev 41: draw delay + ping, here a 50 ms ping)
local LOOK_BACK = CatchLogic.rewind(SEE - CatchLogic.VIEW_DELAY)
local REACT = 0.5 -- s before the owner starts moving
local MAX_T = 150 -- s per chase at most (rev 51: a Sanctuary Divine holds about 60-100 s)
local OWNER_BODY = 1.2

-- obstacle field ---------------------------------------------------------------------------------
-- Rev 73: every obstacle has a height `h` above the ground, drawn from its own stream (`hrng`) so
-- the positions stay those of the rev 72 field: ice blocks about as tall as wide, trees tall, rocks
-- and logs low; and FENCES short fence runs (thin posts in a line, 3 studs high) between clumps.
local CELL = 24
local FENCES = 5
-- broad phase: circles per grid cell
local function regrid(field)
	local grid = {}
	for i, c in field.circles do
		for gx = math.floor((c.x - c.r) / CELL), math.floor((c.x + c.r) / CELL) do
			for gz = math.floor((c.z - c.r) / CELL), math.floor((c.z + c.r) / CELL) do
				local key = gx * 1000 + gz
				grid[key] = grid[key] or {}
				table.insert(grid[key], i)
			end
		end
	end
	field.grid = grid
	field.stamp = {}
end
local SIM_BLOCK_MAX_RADIUS = 4.2
local function newField(rng, home, hrng, sheets)
	local circles = {}
	local function free(x, z, r, gap)
		if math.abs(x) > HX - 4 or math.abs(z) > HZ - 4 then
			return false
		end
		if (Vector3.new(x, 0, z) - home).Magnitude < r + 7 then
			return false
		end
		for _, c in circles do
			if (Vector3.new(x - c.x, 0, z - c.z)).Magnitude < r + c.r + gap then
				return false
			end
		end
		return true
	end
	-- 29 other ice blocks spread over the zone (classes: 5 to 8 studs wide)
	local n = 0
	while n < 29 do
		local x, z = rng:NextNumber(-HX + 16, HX - 16), rng:NextNumber(-HZ + 10, HZ - 10)
		local r = rng:NextNumber(2.8, SIM_BLOCK_MAX_RADIUS)
		if free(x, z, r, 6) and (not sheets or not SlickLogic.blocks(sheets, Vector3.new(x, 0, z), r)) then
			table.insert(circles, { x = x, z = z, r = r, h = 2 * r * hrng:NextNumber(0.85, 1.2), kind = "block" })
			n += 1
		end
	end
	-- prop clumps: trees, rocks, logs (2 to 6 per clump, uneven)
	for _ = 1, 34 do
		local cx, cz = rng:NextNumber(-HX + 6, HX - 6), rng:NextNumber(-HZ + 6, HZ - 6)
		for _ = 1, rng:NextInteger(2, 6) do
			local a, d = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 9)
			local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
			local r = rng:NextNumber(0.8, 3.5)
			if free(x, z, r, 1) then
				local roll = hrng:NextNumber()
				local kind = if roll < 0.35 then "tree" elseif roll < 0.8 then "rock" else "log"
				local h = if kind == "tree"
					then hrng:NextNumber(12, 18)
					elseif kind == "rock" then 0.5 + r * hrng:NextNumber(0.6, 1.0)
					else hrng:NextNumber(1.2, 2)
				table.insert(circles, { x = x, z = z, r = r, h = h, kind = kind })
			end
		end
	end
	-- short fence runs (architecture: posts in a line), each placed where it touches nothing
	local fences = 0
	local want = opts.fences or FENCES -- `--fences N` (rev 167 probe): a hurdle-rich field for the Vaulter
	for _ = 1, math.max(200, 40 * want) do
		if fences >= want then
			break
		end
		local len = hrng:NextNumber(8, 16)
		local a = hrng:NextNumber(0, math.pi)
		local cx, cz = hrng:NextNumber(-HX + 14, HX - 14), hrng:NextNumber(-HZ + 14, HZ - 14)
		local posts = {}
		local ok = true
		for k = 0, math.floor(len / 0.6) do
			local d = -len / 2 + k * 0.6
			local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
			if not free(x, z, 0.35, 3) then
				ok = false
				break
			end
			table.insert(posts, { x = x, z = z, r = 0.35, h = 3, kind = "fence" })
		end
		if ok then
			for _, post in posts do
				table.insert(circles, post)
			end
			fences += 1
		end
	end
	local field = { circles = circles, grid = {}, stamp = {}, tick = 0, casts = 0, hurdles = 0, boxes = {} }
	regrid(field)
	return field
end

-- CAT-05 (--cover, rev 173): the cover a landmark area gives a flight, from its own stream: RIDGES square
-- ridges (axis-aligned boxes 8-12 studs high, 12-30 long, 3-6 thick) and POOLS square hazard pools (12-20
-- across: no floor and a HazardPool box) within the leash of the block, inside the zone. Each keeps 6
-- studs from the others and from the block (a player's way round and the block's thaw faces); the props
-- it would stand on (within 2 studs) are dropped. `field.boxes`: { lo, hi, kind = "ridge" | "pool", id }
-- (a pool's box runs from 2 below the floor to the floor).
local RIDGES, POOLS = 6, 2
local function addCover(field, crng, home, leash)
	local boxes = field.boxes
	local function fits(lo, hi)
		if lo.X < -HX + 8 or hi.X > HX - 8 or lo.Z < -HZ + 8 or hi.Z > HZ - 8 then
			return false
		end
		if home.X > lo.X - 6 and home.X < hi.X + 6 and home.Z > lo.Z - 6 and home.Z < hi.Z + 6 then
			return false
		end
		for _, b in boxes do
			if lo.X < b.hi.X + 6 and hi.X > b.lo.X - 6 and lo.Z < b.hi.Z + 6 and hi.Z > b.lo.Z - 6 then
				return false
			end
		end
		return true
	end
	local function place(kind)
		for _ = 1, 400 do
			local sx, sz, y0, y1
			if kind == "ridge" then
				local len, thick = crng:NextNumber(12, 30), crng:NextNumber(3, 6)
				sx, sz = len, thick
				if crng:NextNumber() < 0.5 then
					sx, sz = thick, len
				end
				y0, y1 = 0, crng:NextNumber(8, 12)
			else
				local side = crng:NextNumber(12, 20)
				sx, sz, y0, y1 = side, side, -2, 0
			end
			local a, d = crng:NextNumber(0, 2 * math.pi), crng:NextNumber(10, math.max(12, leash - 6))
			local c = home + Vector3.new(math.cos(a), 0, math.sin(a)) * d
			local lo, hi = Vector3.new(c.X - sx / 2, y0, c.Z - sz / 2), Vector3.new(c.X + sx / 2, y1, c.Z + sz / 2)
			if fits(lo, hi) then
				table.insert(boxes, { lo = lo, hi = hi, kind = kind, id = #boxes + 1 })
				return
			end
		end
	end
	for _ = 1, RIDGES do
		place("ridge")
	end
	for _ = 1, POOLS do
		place("pool")
	end
	local kept = {}
	for _, c in field.circles do
		local free = true
		for _, b in boxes do
			local dx = math.max(b.lo.X - c.x, 0, c.x - b.hi.X)
			local dz = math.max(b.lo.Z - c.z, 0, c.z - b.hi.Z)
			if dx * dx + dz * dz < (c.r + 2) ^ 2 then
				free = false
				break
			end
		end
		if free then
			table.insert(kept, c)
		end
	end
	field.circles = kept
	regrid(field)
end

-- The XZ distance from (x, z) to box b's footprint (0 inside).
local function boxGapXZ(b, x, z)
	local dx = math.max(b.lo.X - x, 0, x - b.hi.X)
	local dz = math.max(b.lo.Z - z, 0, z - b.hi.Z)
	return math.sqrt(dx * dx + dz * dz)
end

-- Where the 2D ray o + d t (unit d, 0 <= t <= range) enters box b's footprint (0 when o is in it) and the
-- face's normal, or nil.
local function boxRay(b, o, d, range)
	local tin, tout = 0, range
	local n = nil
	for axis = 1, 2 do
		local p = if axis == 1 then o.X else o.Z
		local v = if axis == 1 then d.X else d.Z
		local lo = if axis == 1 then b.lo.X else b.lo.Z
		local hi = if axis == 1 then b.hi.X else b.hi.Z
		if math.abs(v) < 1e-9 then
			if p < lo or p > hi then
				return nil
			end
		else
			local t1, t2 = (lo - p) / v, (hi - p) / v
			local face = if v > 0 then -1 else 1
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			if t1 > tin then
				tin = t1
				n = if axis == 1 then Vector3.new(face, 0, 0) else Vector3.new(0, 0, face)
			end
			tout = math.min(tout, t2)
			if tin > tout then
				return nil
			end
		end
	end
	return tin, n or Vector3.new(-d.X, 0, -d.Z)
end

local function cast(field, o, d, range)
	field.casts += 1
	field.tick += 1
	local tick = field.tick
	local best, normal = range, nil
	local x0, x1 = math.min(o.X, o.X + d.X * range), math.max(o.X, o.X + d.X * range)
	local z0, z1 = math.min(o.Z, o.Z + d.Z * range), math.max(o.Z, o.Z + d.Z * range)
	for gx = math.floor(x0 / CELL), math.floor(x1 / CELL) do
		for gz = math.floor(z0 / CELL), math.floor(z1 / CELL) do
			local list = field.grid[gx * 1000 + gz]
			if list then
				for _, i in list do
					if field.stamp[i] ~= tick then
						field.stamp[i] = tick
						local c = field.circles[i]
						local mx, mz = o.X - c.x, o.Z - c.z
						local b = mx * d.X + mz * d.Z
						local cc = mx * mx + mz * mz - c.r * c.r
						if not (cc > 0 and b > 0) then
							local disc = b * b - cc
							if disc >= 0 then
								local t = math.max(0, -b - math.sqrt(disc))
								if t < best then
									best = t
									local hx, hz = o.X + d.X * t - c.x, o.Z + d.Z * t - c.z
									local m = math.sqrt(hx * hx + hz * hz)
									normal = if m > 1e-6
										then Vector3.new(hx / m, 0, hz / m)
										else Vector3.new(-d.X, 0, -d.Z)
								end
							end
						end
					end
				end
			end
		end
	end
	-- the cover's ridges and pools (--cover): a pool has no floor, so a runner stops at its edge as at a
	-- wall (CatchLogic's settle refuses a step with no floor)
	for _, b in field.boxes do
		local t, n = boxRay(b, o, d, best)
		if t and t < best then
			best, normal = t, n
		end
	end
	return best, normal
end

-- keeps a point out of the obstacles (the owner walks round them)
local function pushOut(field, p, body)
	for _, c in field.circles do
		local dx, dz = p.X - c.x, p.Z - c.z
		local m = math.sqrt(dx * dx + dz * dz)
		local min = c.r + body
		if m < min then
			if m < 1e-6 then
				dx, dz, m = 1, 0, 1
			end
			p = Vector3.new(c.x + dx / m * min, p.Y, c.z + dz / m * min)
		end
	end
	-- out of the cover through its nearest face
	for _, b in field.boxes do
		local x0, x1, z0, z1 = b.lo.X - body, b.hi.X + body, b.lo.Z - body, b.hi.Z + body
		if p.X > x0 and p.X < x1 and p.Z > z0 and p.Z < z1 then
			local best, nx, nz = p.X - x0, x0, p.Z
			if x1 - p.X < best then
				best, nx, nz = x1 - p.X, x1, p.Z
			end
			if p.Z - z0 < best then
				best, nx, nz = p.Z - z0, p.X, z0
			end
			if z1 - p.Z < best then
				nx, nz = p.X, z1
			end
			p = Vector3.new(nx, p.Y, nz)
		end
	end
	return Vector3.new(math.clamp(p.X, -HX + 2, HX - 2), p.Y, math.clamp(p.Z, -HZ + 2, HZ - 2))
end

-- every obstacle the horizontal ray from `o` along `d` passes within `range`: { tin, tout, c }
local function along(field, o, d, range)
	field.tick += 1
	local tick = field.tick
	local out = {}
	local x0, x1 = math.min(o.X, o.X + d.X * range), math.max(o.X, o.X + d.X * range)
	local z0, z1 = math.min(o.Z, o.Z + d.Z * range), math.max(o.Z, o.Z + d.Z * range)
	for gx = math.floor(x0 / CELL), math.floor(x1 / CELL) do
		for gz = math.floor(z0 / CELL), math.floor(z1 / CELL) do
			local list = field.grid[gx * 1000 + gz]
			if list then
				for _, i in list do
					if field.stamp[i] ~= tick then
						field.stamp[i] = tick
						local c = field.circles[i]
						local mx, mz = o.X - c.x, o.Z - c.z
						local b = mx * d.X + mz * d.Z
						local disc = b * b - (mx * mx + mz * mz - c.r * c.r)
						if disc >= 0 then
							local sq = math.sqrt(disc)
							local tin, tout = -b - sq, -b + sq
							if tout >= 0 and tin <= range then
								table.insert(out, { tin = tin, tout = tout, c = c })
							end
						end
					end
				end
			end
		end
	end
	return out
end

-- whether a body of `body` studs at p touches no obstacle
local function clearAt(field, p, body)
	for gx = math.floor((p.X - body) / CELL), math.floor((p.X + body) / CELL) do
		for gz = math.floor((p.Z - body) / CELL), math.floor((p.Z + body) / CELL) do
			local list = field.grid[gx * 1000 + gz]
			if list then
				for _, i in list do
					local c = field.circles[i]
					local dx, dz = p.X - c.x, p.Z - c.z
					if dx * dx + dz * dz < (c.r + body) ^ 2 then
						return false
					end
				end
			end
		end
	end
	for _, b in field.boxes do
		if boxGapXZ(b, p.X, p.Z) < body then
			return false
		end
	end
	return true
end

-- CatchLogic.Hurdle over the field, as Systems/Catch casts it (rev 73): anything taller than
-- maxTop + 0.5 on the line refuses; the far side is the last obstacle's exit before `span`; the top
-- the tallest obstacle over the hurdle; the landing the first spot past it with a body's room clear.
local function hurdleOf(field)
	return function(from, dir, front, span, maxTop, minLand)
		field.hurdles += 1
		local list = along(field, from, dir, span)
		local back = -1
		for _, e in list do
			if e.c.h > maxTop + 0.5 then
				return nil, nil, nil
			end
			if e.tout <= span and e.tin >= front - 0.05 then
				back = math.max(back, e.tout)
			end
		end
		if back <= front then
			return nil, nil, nil
		end
		local top = 0
		for _, e in list do
			if e.tin < back and e.tout > front then
				top = math.max(top, e.c.h)
			end
		end
		if top > maxTop then
			return nil, nil, nil
		end
		local land = math.max(back + CatchLogic.BODY + CatchLogic.VAULT_LAND_GAP, minLand or 0) -- rev 167
		while land <= span do
			if clearAt(field, from + dir * land, CatchLogic.BODY) then
				return land, back, top
			end
			land += 1.5
		end
		return nil, nil, nil
	end
end

-- CAT-05 (--cover) world queries, as Systems/Catch gives a flight (Catch.flightWorld): `ray` (a 3D segment
-- against the props, upright cylinders from the floor to their height, and the ridges; an obstacle the
-- segment starts in is not hit, as Workspace:Raycast), `room` (a box clear of both), `floor` (walkable
-- floor: none in a pool or on a ridge's top) and the pools' hazard boxes.
local function segRect2(a, b, lo, hi)
	-- the 2D segment a-b meets the open rectangle (lo, hi): slab test
	local tin, tout = 0, 1
	for axis = 1, 2 do
		local p = if axis == 1 then a.X else a.Z
		local v = if axis == 1 then b.X - a.X else b.Z - a.Z
		local l = if axis == 1 then lo.X else lo.Z
		local h = if axis == 1 then hi.X else hi.Z
		if math.abs(v) < 1e-12 then
			if p <= l or p >= h then
				return false
			end
		else
			local t1, t2 = (l - p) / v, (h - p) / v
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tin, tout = math.max(tin, t1), math.min(tout, t2)
			if tin >= tout then
				return false
			end
		end
	end
	return true
end

local function ray3(field, a, b)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-6 then
		return nil
	end
	local best, key = math.huge, nil
	field.tick += 1
	local tick = field.tick
	for gx = math.floor(math.min(a.X, b.X) / CELL), math.floor(math.max(a.X, b.X) / CELL) do
		for gz = math.floor(math.min(a.Z, b.Z) / CELL), math.floor(math.max(a.Z, b.Z) / CELL) do
			local list = field.grid[gx * 1000 + gz]
			if list then
				for _, i in list do
					if field.stamp[i] ~= tick then
						field.stamp[i] = tick
						local c = field.circles[i]
						local ox, oz = a.X - c.x, a.Z - c.z
						local A = d.X * d.X + d.Z * d.Z
						local B = 2 * (ox * d.X + oz * d.Z)
						local C = ox * ox + oz * oz - c.r * c.r
						local startsIn = C <= 0 and a.Y >= 0 and a.Y <= c.h
						if not startsIn then
							local s0, s1 = 0, 1
							local hit = true
							if A < 1e-12 then
								hit = C <= 0
							else
								local disc = B * B - 4 * A * C
								if disc < 0 then
									hit = false
								else
									local sq = math.sqrt(disc)
									s0, s1 = math.max(0, (-B - sq) / (2 * A)), math.min(1, (-B + sq) / (2 * A))
								end
							end
							if hit and s0 <= s1 then
								if math.abs(d.Y) < 1e-9 then
									hit = a.Y >= 0 and a.Y <= c.h
								else
									local u0, u1 = -a.Y / d.Y, (c.h - a.Y) / d.Y
									if u0 > u1 then
										u0, u1 = u1, u0
									end
									s0, s1 = math.max(s0, u0), math.min(s1, u1)
									hit = s0 <= s1
								end
								if hit and s0 < best then
									best, key = s0, c
								end
							end
						end
					end
				end
			end
		end
	end
	for _, bx in field.boxes do
		local inside = a.X > bx.lo.X
			and a.X < bx.hi.X
			and a.Y > bx.lo.Y
			and a.Y < bx.hi.Y
			and a.Z > bx.lo.Z
			and a.Z < bx.hi.Z
		if not inside then
			local tin, tout = 0, 1
			local hit = true
			for _, ax in { { a.X, d.X, bx.lo.X, bx.hi.X }, { a.Y, d.Y, bx.lo.Y, bx.hi.Y }, { a.Z, d.Z, bx.lo.Z, bx.hi.Z } } do
				local p, v, l, h = ax[1], ax[2], ax[3], ax[4]
				if math.abs(v) < 1e-12 then
					if p < l or p > h then
						hit = false
						break
					end
				else
					local t1, t2 = (l - p) / v, (h - p) / v
					if t1 > t2 then
						t1, t2 = t2, t1
					end
					tin, tout = math.max(tin, t1), math.min(tout, t2)
					if tin > tout then
						hit = false
						break
					end
				end
			end
			if hit and tin < best then
				best, key = tin, bx
			end
		end
	end
	return if best < math.huge then best * len else nil, key
end

local function room3(field, centre, size)
	local hx, hz = size.X / 2, size.Z / 2
	local y0, y1 = centre.Y - size.Y / 2, centre.Y + size.Y / 2
	for gx = math.floor((centre.X - hx) / CELL), math.floor((centre.X + hx) / CELL) do
		for gz = math.floor((centre.Z - hz) / CELL), math.floor((centre.Z + hz) / CELL) do
			local list = field.grid[gx * 1000 + gz]
			if list then
				for _, i in list do
					local c = field.circles[i]
					if c.h > y0 and y1 > 0 then
						local dx = math.max(math.abs(c.x - centre.X) - hx, 0)
						local dz = math.max(math.abs(c.z - centre.Z) - hz, 0)
						if dx * dx + dz * dz < c.r * c.r then
							return false
						end
					end
				end
			end
		end
	end
	for _, bx in field.boxes do
		if
			centre.X + hx > bx.lo.X
			and centre.X - hx < bx.hi.X
			and y1 > bx.lo.Y
			and y0 < bx.hi.Y
			and centre.Z + hz > bx.lo.Z
			and centre.Z - hz < bx.hi.Z
		then
			return false
		end
	end
	return true
end

local function coverFloor(field, x, z)
	for _, bx in field.boxes do
		if x >= bx.lo.X and x <= bx.hi.X and z >= bx.lo.Z and z <= bx.hi.Z then
			return nil
		end
	end
	return 0
end

local function hazardBoxesOf(field)
	local out = {}
	for _, bx in field.boxes do
		if bx.kind == "pool" then
			table.insert(out, { cframe = CFrame.new((bx.lo + bx.hi) / 2), size = bx.hi - bx.lo })
		end
	end
	return out
end

-- Pathfinding and the cover graph use feet on the arena plane. Ring
-- checks in Systems/Catch use the validated standing root above it.
local function standingRoot(feet)
	return Vector3.new(feet.X, CatchLogic.STAND, feet.Z)
end

local function ownerAtTransition(before, after, act)
	-- flyCarry stores time already spent in the new stage. Sampling at tick end
	-- credits the chaser with up to a full extra tick at touch-down.
	local elapsed = act.dur - act.left
	assert(elapsed >= -1e-6 and elapsed <= DT + 1e-6, "flight transition outside this tick")
	local lag = math.clamp(elapsed, 0, DT)
	return before:Lerp(after, 1 - lag / DT), lag
end

-- Ridges, pools and props stay fixed for a chase. Keep the expanded rectangles
-- and valid corners on this field alone. Cache directed corner visibility lazily,
-- leaving the moving endpoints and Dijkstra's tie order unchanged.
local function coverGraph(field)
	local boxes = field.boxes
	local grown = {}
	for _, bx in boxes do
		table.insert(grown, {
			lo = Vector3.new(bx.lo.X - OWNER_BODY + 0.05, 0, bx.lo.Z - OWNER_BODY + 0.05),
			hi = Vector3.new(bx.hi.X + OWNER_BODY - 0.05, 0, bx.hi.Z + OWNER_BODY - 0.05),
		})
	end
	local function clear(p, q)
		for _, g in grown do
			if segRect2(p, q, g.lo, g.hi) then
				return false
			end
		end
		return true
	end
	local nodes = { Vector3.zero, Vector3.zero }
	local m = OWNER_BODY + 0.4
	for _, bx in boxes do
		for _, c in
			{
				{ bx.lo.X - m, bx.lo.Z - m },
				{ bx.hi.X + m, bx.lo.Z - m },
				{ bx.lo.X - m, bx.hi.Z + m },
				{ bx.hi.X + m, bx.hi.Z + m },
			}
		do
			local p = Vector3.new(c[1], 0, c[2])
			-- A prop can clear the box but still cover a corner expanded for
			-- the owner's body. Never steer to a waypoint pushOut cannot reach.
			local ok = math.abs(p.X) < HX - 2 and math.abs(p.Z) < HZ - 2 and pushOut(field, p, OWNER_BODY) == p
			for _, g in grown do
				if ok and p.X > g.lo.X and p.X < g.hi.X and p.Z > g.lo.Z and p.Z < g.hi.Z then
					ok = false
				end
			end
			if ok then
				table.insert(nodes, p)
			end
		end
	end
	local visible = {}
	for u = 3, #nodes do
		visible[u] = {}
	end
	return { nodes = nodes, clear = clear, visible = visible }
end

-- The owner's walk round the cover (--cover): the shortest walk from `a` to `b` round the ridges and pools,
-- each grown by the owner's body (the props are small: pushOut slides round them). Its length and the
-- first point to walk to (b when the line is clear); math.huge and b when none is found.
local function coverPath(field, a, b)
	local graph = field.coverGraph
	if not graph then
		graph = coverGraph(field)
		field.coverGraph = graph
	end
	local clear = graph.clear
	local function hd(p, q)
		return math.sqrt((p.X - q.X) ^ 2 + (p.Z - q.Z) ^ 2)
	end
	if clear(a, b) then
		return hd(a, b), b
	end
	local nodes = table.clone(graph.nodes)
	nodes[1], nodes[2] = a, b
	local n = #nodes
	local dist, prev, done = {}, {}, {}
	for i = 1, n do
		dist[i] = math.huge
	end
	dist[1] = 0
	for _ = 1, n do
		local u, best = nil, math.huge
		for i = 1, n do
			if not done[i] and dist[i] < best then
				u, best = i, dist[i]
			end
		end
		if not u or u == 2 then
			break
		end
		done[u] = true
		for v = 2, n do
			if not done[v] and v ~= u then
				local alt = dist[u] + hd(nodes[u], nodes[v])
				if alt < dist[v] then
					local row = if u > 2 and v > 2 then graph.visible[u] else nil
					local open = if row then row[v] else nil
					if open == nil then
						open = clear(nodes[u], nodes[v])
						if row then
							row[v] = open
						end
					end
					if open then
						dist[v], prev[v] = alt, u
					end
				end
			end
		end
	end
	if dist[2] == math.huge then
		return math.huge, b
	end
	local v = 2
	while prev[v] and prev[v] ~= 1 do
		v = prev[v]
	end
	return dist[2], nodes[v]
end

if opts.cover then
	-- Seed 63007, translated to the home origin. The near left corner is
	-- inside the tree's clearance. The other side of the pool is open.
	local field = {
		boxes = { { lo = Vector3.new(-12.83, -2, 10.92), hi = Vector3.new(1.95, 0, 25.71) } },
		circles = { { x = -17.96, z = 29.83, r = 4.08 } },
	}
	local start = Vector3.new(-13.67, 0, 26.91)
	local target = Vector3.new(0, 0, 0)
	local cost, via = coverPath(field, start, target)
	assert(cost < math.huge and via ~= target and pushOut(field, via, OWNER_BODY) == via, "unreachable cover corner")
end

-- A point inside the cover (grown by the owner's body) moved to its nearest edge: where an owner aims
-- for a pet in the air over a ridge or a pool.
local function outOfCover(field, p)
	for _, bx in field.boxes do
		local x0, x1 = bx.lo.X - OWNER_BODY - 0.1, bx.hi.X + OWNER_BODY + 0.1
		local z0, z1 = bx.lo.Z - OWNER_BODY - 0.1, bx.hi.Z + OWNER_BODY + 0.1
		if p.X > x0 and p.X < x1 and p.Z > z0 and p.Z < z1 then
			local best, nx, nz = p.X - x0, x0, p.Z
			if x1 - p.X < best then
				best, nx, nz = x1 - p.X, x1, p.Z
			end
			if p.Z - z0 < best then
				best, nx, nz = p.Z - z0, p.X, z0
			end
			if z1 - p.Z < best then
				nx, nz = p.X, z1
			end
			p = Vector3.new(nx, 0, nz)
		end
	end
	return p
end

-- What a flight crosses (--cover): the nearest ridge, pool or prop taller than FLY_SPAN_MIN that the
-- line from take-off to landing meets (a key per obstacle), or nil.
local function spanOf(field, from, to)
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local L = d.Magnitude
	if L < 1e-6 then
		return nil
	end
	d /= L
	local key, best = nil, math.huge
	for _, bx in field.boxes do
		local t = boxRay(bx, from, d, L)
		if t and t < best then
			key, best = `box {bx.id}`, t
		end
	end
	for _, e in along(field, from, d, L) do
		if e.c.h > CatchLogic.FLY_SPAN_MIN and e.tin < best and e.tout >= 0 then
			key, best = e.c, e.tin
		end
	end
	return key
end

-- CAT-05-AC1's checks on a flight `act` over the cover field (the runner's world `w`, archetype `arch`):
-- the rules it breaks (empty: none). Under the arc everything is cleared by FLY_CLEAR once it is
-- FLY_CLEAR + KNEE_RAY up (it starts and ends on the ground) and nothing is ever inside it.
local function flightFaults(field, w, act, arch)
	local bad = {}
	local from, to = act.from, act.to
	local L = math.sqrt((to.X - from.X) ^ 2 + (to.Z - from.Z) ^ 2)
	if L < CatchLogic.FLY_LAND_MIN - 1e-6 or L > CatchLogic.FLY_LAND_MAX + 1e-6 then
		table.insert(bad, string.format("length %.1f", L))
	end
	if coverFloor(field, to.X, to.Z) == nil then
		table.insert(bad, "no walkable floor")
	end
	if not clearAt(field, to, CatchLogic.BODY - 0.05) then
		table.insert(bad, "no body's room")
	end
	if CatchLogic.room(to, w) < CatchLogic.EDGE_KEEP * (w.space or 1) - 1e-6 then
		table.insert(bad, "edge keep")
	end
	for _, bx in field.boxes do
		if bx.kind == "pool" and boxGapXZ(bx, to.X, to.Z) < CatchLogic.FLY_HAZARD - 1e-6 then
			table.insert(bad, "near a pool")
		end
	end
	if act.top - from.Y > CatchLogic.FLY_PEAK + 1e-6 then
		table.insert(bad, string.format("peak %.1f", act.top - from.Y))
	end
	local walk = CatchLogic.walkOf(w, arch)
	if act.air < CatchLogic.FLY_AIR_MIN - 1e-6 or act.air > CatchLogic.FLY_AIR_MAX + 1e-6 then
		table.insert(bad, string.format("air %.2f", act.air))
	end
	if L / act.air > walk + CatchLogic.TRICK_OVER + 1e-6 then
		table.insert(bad, string.format("speed %.1f", L / act.air))
	end
	if not room3(field, to + Vector3.new(0, (act.top + CatchLogic.FLY_OPEN - to.Y) / 2 + 0.15, 0), Vector3.new(2 * CatchLogic.BODY, act.top + CatchLogic.FLY_OPEN - to.Y - 0.3, 2 * CatchLogic.BODY)) then
		table.insert(bad, "covered above the landing")
	end
	for i = 0, 100 do
		local k = i / 100
		local p = CatchLogic.flyAt(from, to, act.height, k)
		local over = p.Y - from:Lerp(to, k).Y
		local function under(h)
			if p.Y < h then
				return "through"
			elseif k >= 0.1 and k <= 0.9 and over >= CatchLogic.FLY_CLEAR + CatchLogic.KNEE_RAY and p.Y - h < CatchLogic.FLY_CLEAR - 0.05 then
				return "low"
			end
			return nil
		end
		for _, bx in field.boxes do
			if p.X >= bx.lo.X and p.X <= bx.hi.X and p.Z >= bx.lo.Z and p.Z <= bx.hi.Z then
				local why = under(bx.hi.Y)
				if why then
					table.insert(bad, string.format("arc %s a %s at k %.2f", why, bx.kind, k))
				end
			end
		end
		for _, c in field.circles do
			if (p.X - c.x) ^ 2 + (p.Z - c.z) ^ 2 <= c.r * c.r then
				local why = under(c.h)
				if why then
					table.insert(bad, string.format("arc %s a %s at k %.2f", why, c.kind, k))
				end
			end
		end
		if #bad > 0 then
			break
		end
	end
	return bad
end

-- Polar's slick sheets (R32) in the sim's zone (centred on CENTRE, a straight path down the middle,
-- the landmark east of it), laid out from the zone's seed as the world builder does.
local SLICK_ZONE = Biomes.byId.polar.index
local sheets = SlickLogic.layout({
	biome = "polar",
	origin = CENTRE,
	halfX = HX,
	halfZ = HZ,
	path = { Vector3.new(0, 0, HZ + 1), Vector3.new(0, 0, -HZ - 1) },
	pathWidth = 10,
	landmark = Vector3.new(30, 0, 0),
	landmarkRadius = 18,
}, Biomes.byId.polar.seed)
local function onSlick(x, z)
	return SlickLogic.on(sheets, x, z)
end

-- path shape (owner 2026-12-05: "щось дикий пет як тікає то дуже круги намотує", a fleeing wild pet
-- winds circles). A winding counter adds signed turns and counts one loop each time the total has
-- turned a full 360 degrees one way since its last extreme the other way: a zigzag or an S-bend
-- unwinds and never counts, a ring round the leash or round the owner does.
local TAU = 2 * math.pi
local function newWinding()
	return { w = 0, lo = 0, hi = 0, n = 0 }
end
local function wind(s, d)
	s.w += d
	s.lo = math.min(s.lo, s.w)
	s.hi = math.max(s.hi, s.w)
	if s.w - s.lo >= TAU or s.hi - s.w >= TAU then
		s.n += 1
		s.lo, s.hi = s.w, s.w
	end
end
-- signed angle from bearing a to bearing b (radians), in (-pi, pi]
local function turnOf(a, b)
	local d = (b - a) % TAU
	return if d > math.pi then d - TAU else d
end
-- A bearing at the centre is undefined. Crossing the excluded disc in
-- a straight line must not add a half orbit on the way back out.
local function bearing(winding, prior, dx, dz)
	if dx * dx + dz * dz <= 9 then
		return nil
	end
	local nextAngle = math.atan2(dx, dz)
	if prior then
		wind(winding, turnOf(prior, nextAngle))
	end
	return nextAngle
end

-- The fixed clock accumulates decimal ticks. Match the tolerance used at
-- strikeAt so rounding at the end of the tell cannot buy an extra step.
local function inTell(now, deadline)
	return now < deadline - 1e-6
end

do
	local now = 0
	for tick = 1, 180 do
		now += DT
		if tick == 1 or tick == 35 or tick == 87 or tick == 172 then
			local at, steps = now, 0
			while inTell(at, now + StunLogic.TELL) do
				at += DT
				steps += 1
			end
			assert(steps == math.ceil(StunLogic.TELL / DT - 1e-6), "tell duration depends on the start tick")
		end
	end
	local w, last = newWinding(), nil
	for _, z in { -8, 0, 8, 2, -8 } do
		last = bearing(w, last, 0, z)
	end
	assert(w.w == 0 and w.n == 0, "a crossing is not an orbit")
	last = nil
	for _, v in { { 0, 8 }, { 8, 0 }, { 0, -8 }, { -8, 0 }, { 0, 8 } } do
		last = bearing(w, last, v[1], v[2])
	end
	assert(w.n == 1, "a complete orbit must still count")
end
local EDGE = 3 -- studs: "at the edge" when the leash or the zone edge is this close

-- Felt tricks (`--felt`, spec rev 167, owner 2026-12-10: "the dodges are still too weak and the teleports
-- too short; these mechanics are not even felt in the chase"). Every trick a runner starts is a record from
-- its first tick to its last: a burst while its clock runs, a vault, dig, blink (tell, jump and hiding) or
-- slide (slide and rise) while its act lasts, a whole zigzag, and each cut of it (its tell and its run).
-- gap = horizontal owner to runner; gain = gap at the end - gap at the start; disp = how far the runner got
-- from where the trick began; out = the trick ended with the runner outside the owner's net.
local FELT_LATER = 1 -- s after a trick ends its gain is read again (`later`: does it hold or is it eaten)
local function feltNew()
	return { open = {}, done = {}, pending = {}, state = "running" }
end
local function feltOpen(f, key, kind, r, from, owner, t)
	f.open[key] = {
		kind = kind,
		t0 = t,
		gap0 = (Vector3.new(from.X - owner.X, 0, from.Z - owner.Z)).Magnitude,
		p0 = from,
		act = r.act,
	}
end
local function feltClose(f, key, r, owner, t, radius)
	local o = f.open[key]
	if not o then
		return
	end
	f.open[key] = nil
	local gap1 = (Vector3.new(r.pos.X - owner.X, 0, r.pos.Z - owner.Z)).Magnitude
	local rec = {
		kind = o.kind,
		gain = gap1 - o.gap0,
		gap0 = o.gap0,
		disp = (Vector3.new(r.pos.X - o.p0.X, 0, r.pos.Z - o.p0.Z)).Magnitude,
		dur = t - o.t0,
		out = gap1 > radius,
		at = t + FELT_LATER,
	}
	table.insert(f.done, rec)
	table.insert(f.pending, rec)
end
-- one tick after the runner's step: `from` where it stood before it, `owner` where the owner stands now
local function feltTick(f, r, from, owner, t, radius)
	local state = CatchLogic.state(r)
	for i = #f.pending, 1, -1 do
		local rec = f.pending[i]
		if t >= rec.at - 1e-6 then
			rec.later = (Vector3.new(r.pos.X - owner.X, 0, r.pos.Z - owner.Z)).Magnitude - rec.gap0
			table.remove(f.pending, i)
		end
	end
	-- ends first (a trick that ends and one that starts on the same tick are two records)
	if f.open.burst and r.trick <= 1e-9 then
		feltClose(f, "burst", r, owner, t, radius)
	end
	for _, key in { "vault", "dig", "blink", "slide", "zig" } do
		local o = f.open[key]
		if o and r.act ~= o.act then
			feltClose(f, key, r, owner, t, radius)
		end
	end
	-- a cut (its tell and its run) ends when the next cut's tell begins or the zigzag ends
	local inCut = state == "cut" or state == "cutTell"
	if f.open.cut and (not inCut or (f.state == "cut" and state == "cutTell")) then
		feltClose(f, "cut", r, owner, t, radius)
	end
	local s = r.started
	if s == "burst" then
		feltOpen(f, "burst", "burst", r, from, owner, t)
	elseif s == "vault" or s == "dig" or s == "blink" or s == "slide" or s == "zig" then
		feltOpen(f, s, s, r, from, owner, t)
	end
	if state == "cutTell" and f.state ~= "cutTell" then
		feltOpen(f, "cut", "cut", r, from, owner, t)
	end
	f.state = state
end

-- one chase ----------------------------------------------------------------------------------------
local function rushSafe(w, point)
	if w.slick and w.slick(point.X, point.Z) then
		return false
	end
	for _, box in w.hazards or {} do
		if CatchLogic.boxGap(box, point) < 8 then
			return false
		end
	end
	return true
end

-- `prof` (rev 73): { ping = true } sees the runner over a 50-350 ms jittery round trip (the phone
-- profile); { twist = "dig" | "slide" } gives the runner a twist (else opts.twist). Runner paths
-- (2026-12-05): { hold = s } never completes the ring and runs the chase for s seconds (or until it
-- re-freezes), the long chase of a rare pet. Bots: "lead" (aims a little ahead), "direct" (at what it
-- sees), "stand" (never moves: a player who stays at the block), "cut" (aims 1 s ahead along the
-- runner's line, pulled inside the leash: a player cutting across the circle).
local function chase(seed, archetype, zoneIndex, rarity, bot, prof)
	prof = prof or {}
	local rng = env.Random.new(seed)
	local zone = EconomyData.zones[zoneIndex]
	local gear = opts.gear or math.max(0, zone.gear - opts.behind) -- the owner's gear (Net level)
	local walk, boots = ownerStats(gear)
	local radius = CatchLogic.netRadius(gear)
	local rate = CatchLogic.fillRate(rarity, archetype, zone.gear, boots, gear, zoneIndex) -- rev 51: x zone resist
	local activeTwist = if prof.twist == false then nil else prof.twist or opts.twist
	local speciesTwist = prof.speciesTwist or activeTwist
	local mult = CatchLogic.zoneSpeed(zoneIndex, archetype, speciesTwist)
	local slick = zoneIndex == SLICK_ZONE
	local home
	-- Live block placement keeps the entire footprint off a slick sheet.
	repeat
		home = Vector3.new(rng:NextNumber(-HX + 19, HX - 19), 0, rng:NextNumber(-HZ + 30, HZ - 30))
	until not slick or not SlickLogic.blocks(sheets, home, SIM_BLOCK_MAX_RADIUS)
	local field = newField(rng, home, env.Random.new(seed * 31 + 7), if slick then sheets else nil)
	local boundsCentre, boundsHalf = CatchLogic.bounds(home, CENTRE, Vector2.new(2 * HX, 2 * HZ))
	if prof.cover then
		-- CAT-05: the cover field (its own stream: the props and the block stay where they were)
		local space = CatchLogic.chaseSpace(zoneIndex)
		local leash = if space == 1
			then CatchLogic.LEASH
			else math.min(CatchLogic.LEASH * space, math.max(CatchLogic.LEASH, math.min(boundsHalf.X, boundsHalf.Y)))
		addCover(field, env.Random.new(seed * 17 + 3), home, leash)
	end
	-- Keep the historical 10-26 stud stress range for reproducible comparisons.
	-- Actual focus usually ends nearer the block. The stance probe uses the
	-- same bearing and RNG stream but moves in to the reference spot radius.
	local owner
	repeat
		local a = rng:NextNumber(0, 2 * math.pi)
		owner = home + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(10, 26)
	until pushOut(field, owner, OWNER_BODY) == owner
	if opts.stanceRadius then
		local offset = (owner - home).Unit * opts.stanceRadius
		for turn = 0, 15 do
			local candidate = home + CFrame.Angles(0, turn * math.pi / 8, 0) * offset
			if pushOut(field, candidate, OWNER_BODY) == candidate then
				owner = candidate
				break
			end
		end
		assert(math.abs((owner - home).Magnitude - opts.stanceRadius) < 1e-3, "no free thaw stance")
	end
	local r = CatchLogic.newRunner(home, home - owner)
	local probe = function(o, d, range)
		return cast(field, o, d, range)
	end
	local world = {
		owner = owner,
		others = {},
		home = home,
		boundsCentre = boundsCentre,
		boundsHalf = boundsHalf,
		speedMult = mult,
		maxSpeed = if opts.nocap then nil else CatchLogic.speedCap(zone.gear), -- rev 40, as Systems/Catch
		ownerWalk = walk, -- rev 167, as Systems/Catch: the owner's own walk (its gear, --behind)
		probe = probe,
		trickRate = Biomes.list[zoneIndex].rules.trickRate, -- R27, rev 73
		space = CatchLogic.chaseSpace(zoneIndex), -- rev 116, as Systems/Catch
		speciesTwist = speciesTwist,
		twist = activeTwist,
		slick = if slick then onSlick else nil, -- R32
		hurdle = if CatchLogic.TUNING[archetype].vaultEvery then hurdleOf(field) else nil,
	}
	-- CAT-05 (--cover): the flight's queries (Catch.flightWorld) and walkable floor (none in a pool or on a
	-- ridge: a runner on its feet stops at their edge); FLY_PER_TICK decisions a tick
	local decisions = 0
	if prof.cover then
		world.floor = function(x, z, _y)
			return coverFloor(field, x, z)
		end
		world.ground = world.floor
		world.floorSpan = function(a, b)
			for _, box in field.boxes do
				if segRect2(a, b, box.lo, box.hi) then
					return nil
				end
			end
			return (b - a).Magnitude
		end
		world.ray = function(a, b)
			return ray3(field, a, b)
		end
		world.room = function(c, size)
			return room3(field, c, size)
		end
		world.hazards = hazardBoxesOf(field)
		world.noLand = {}
		world.secrets = {}
		world.reach = radius
		world.decide = function()
			decisions += 1
			return decisions <= CatchLogic.FLY_PER_TICK
		end
	end
	local stun = if world.twist == "stun" and zoneIndex >= 3
		then { distances = {}, feet = {}, untilAt = 0, immuneUntil = 0, nextTell = 0, lane = nil, speed = 0 }
		else nil
	local move = prof.species and Encounter.move(prof.species, prof.size, archetype)
	local health = if move then Heart.new() else nil
	local rush, dodgeAt = nil, 0
	local nextRush, immuneUntil, fallenUntil = 0, 0, 0
	local impulse, impulseTime = Vector3.zero, 0
	local steerRng = env.Random.new(seed + 77)
	local pingRng = env.Random.new(seed + 13)
	local trail = {}
	local ring, inFor, t = 0, 0, 0
	local clocks = { outFor = 0, giveUpFor = 0, farFor = 0 } -- re-freeze clocks (rev 36, rev 40)
	local firstIn = nil
	local top = CatchLogic.TUNING[archetype].speed * mult
	local ownerVel = Vector3.zero
	-- rev 167 (owner decision 2026-12-10: a blink is predictable, the chaser runs to its mark ahead): the
	-- mark of the blink under way and when it appeared; with --marks the lead and cut bots run to it once
	-- they see it. Off in the gates: an owner who runs past the pet to its mark swings its bearing round
	-- them by half a turn, which the paths gate counts as half an orbit of the owner (reading marks, the
	-- cut chaser's zone 4 pets "orbited" it 2.1 times a minute, limit 2), and a chaser who never reads
	-- them is the slower catch the fill ratios must hold for
	local blinkMark: Vector3?, blinkMarkAt = nil, 0
	local readsMarks = opts.marks == true and (bot == "lead" or bot == "cut")
	local m = {
		slickTime = 0,
		ticks = 0,
		flee = 0,
		slow = 0,
		stops = 0,
		blocked = 0,
		turn = 0,
		maxLeash = 0,
		outside = 0,
		tricks = 0,
		inside = 0,
		stuck = 0,
		vaults = 0,
		badLand = 0,
		badArc = 0,
		-- runner paths (2026-12-05): loops of its line, of its bearing round the block and round the
		-- owner, studs run, degrees turned, ticks at the edge, seconds run
		loops = 0,
		homeLoops = 0,
		ownerLoops = 0,
		dist = 0,
		absTurn = 0,
		edge = 0,
		pathT = 0,
		-- CAT-05 (--cover): flights, landings or arcs breaking CAT-05-AC1, the most crossings of one span,
		-- air times, gap gains (studs) and times until the owner had it back in range (s)
		flights = 0,
		badFly = 0,
		rushes = 0,
		contacts = 0,
		stunTells = 0,
		stunStrikes = 0,
		stunGap = math.huge,
		stunHits = 0,
		stunTime = 0,
		stunGains = {},
		spanMax = 0,
		airs = {},
		gains = {},
		approach = if opts.focus and prof.cover then {} else nil,
		regains = {},
		decisions = 0, -- flight decisions, and why each line of each gave no flight (or "flight")
		whys = {},
	}
	m.rate = rate
	local fly = if prof.cover then { cross = {}, act = nil, d0 = nil, touchT = nil, up = false } else nil -- ring fill per second in range (the --felt ratio: time in range x rate)
	m.felt = if opts.felt then feltNew() else nil
	local headW, homeW, ownerW = newWinding(), newWinding(), newWinding()
	local lastDir, lastHome, lastOwner = nil, nil, nil
	-- Measure the turn between real steps, including slides. Keep diagnostic
	-- state out of the runner, probes and the release gate's winding count.
	local turns = if opts.windows and world.twist == "flight" then {} else nil
	m.turns = turns
	local priorStage = "run"
	local nearReversal = false
	local stillFor = 0
	local path = if opts.trace
		then { home = { home.X, home.Z }, obstacles = {}, pet = {}, owner = {}, arch = archetype, zone = zoneIndex }
		else nil
	if path then
		for _, c in field.circles do
			table.insert(path.obstacles, { c.x, c.z, c.r })
		end
	end
	CatchLogic.record(trail, 0, home)
	-- Movement unlocks independently of shard lifetime and the runner's glance.
	local lock = opts.lock or "camera"
	local unlock = if opts.nobreakout or lock == "free"
		then 0
		elseif lock == "break" then Breakout.breakSeconds(nil)
		elseif lock == "hold" then Breakout.holdSeconds(nil)
		else Breakout.CAMERA_HOLD
	local react = opts.react or REACT
	-- the chase's end: a flight whose owner never had it back in range counts as caught then (the catch
	-- needs it in range) or never
	local function done(res)
		if opts.focus and not res.caught then
			print(string.format("miss seed %d %s twist %s ping %s dodge %s behind %d: %s %.1fs, %.1fs in range, ring %.2f, %.1fs on ice", seed, bot, tostring(prof.twist), tostring(prof.ping), tostring(prof.dodge), opts.behind, res.why, t, inFor, ring, m.slickTime))
		end
		if fly and fly.touchT then
			table.insert(m.regains, if res.caught then t - fly.touchT else math.huge)
		end
		return res
	end
	while t < MAX_T do
		local previousOwner = owner
		t += DT
		-- what the owner's screen shows: the server's runner a view delay late, plus the round trip on
		-- the phone profile; the server looks back over the same span (rev 41)
		local see, lookBack = opts.see or SEE, LOOK_BACK
		if prof.ping then
			local ping = pingRng:NextNumber(0.05, 0.35)
			see, lookBack = CatchLogic.VIEW_DELAY + ping, CatchLogic.rewind(ping)
		end
		-- the owner walks towards what it sees, a little ahead with the lead bot; on slick ice it
		-- drifts (R32: velocity changes at most SlickLogic.ACCEL, never above the walk)
		if stun and stun.hitDistance and t >= stun.untilAt then
			table.insert(m.stunGains, StunLogic.distance(r.pos, owner) - stun.hitDistance)
			stun.hitDistance = nil
		end
		if impulseTime > 0 then
			owner = pushOut(field, owner + impulse * math.min(impulseTime, DT), OWNER_BODY)
			impulseTime -= DT
		end
		if t >= fallenUntil and t > unlock + react and bot ~= "stand" and (not stun or t >= stun.untilAt) then
			local seen = CatchLogic.posAt(trail, t - see)
			local before = CatchLogic.posAt(trail, t - see - 0.2)
			local aim = seen
			if blinkMark and readsMarks and t - see >= blinkMarkAt then
				aim = blinkMark
			elseif bot == "lead" then
				local v = (seen - before) / 0.2
				local d = (seen - owner).Magnitude
				aim = seen + v * math.clamp(d / walk, 0, 0.6)
			elseif bot == "cut" then
				-- where the pet is going in a second, kept inside the leash: across the circle it runs
				local v = (seen - before) / 0.2
				aim = seen + v * 1.0
				local off = Vector3.new(aim.X - home.X, 0, aim.Z - home.Z)
				local leash = CatchLogic.leash(world)
				if off.Magnitude > leash - 4 then
					aim = home + off.Unit * (leash - 4)
				end
			end
			local lane = stun and stun.lane
			-- Owner positions here are server arrivals. React 450 ms after the local
			-- strip starts, then include the return trip and movement smoothing once.
			if lane and prof.dodge and t >= lane.drawAt + 0.45 + stun.returnTime then
				local side = Vector3.new(-lane.direction.Z, 0, lane.direction.X)
				local offset = (owner - lane.from):Dot(side)
				aim = owner + side * (if offset < 0 then -1 else 1) * (StunLogic.HALF_WIDTH + 1 - math.abs(offset))
			end
			if rush and prof.dodge and rush.phase ~= "rushRest" and t >= dodgeAt then
				local side = Vector3.new(-rush.direction.Z, 0, rush.direction.X)
				local offset = (owner - rush.from):Dot(side)
				aim = owner
					+ side * (if offset < 0 then -1 else 1) * math.max(0, Encounter.RADIUS + 1 - math.abs(offset))
			end
			if field.boxes[1] then
				-- CAT-05 (--cover): round the ridges and pools (a pet over one: its nearest edge)
				local _, via = coverPath(field, owner, outOfCover(field, aim))
				aim = via
			end
			local to = Vector3.new(aim.X - owner.X, 0, aim.Z - owner.Z)
			local want = if to.Magnitude > 1e-3 then to.Unit * math.min(walk, to.Magnitude / DT) else Vector3.zero
			if slick and onSlick(owner.X, owner.Z) then
				m.slickTime += DT
				ownerVel = SlickLogic.drift(ownerVel, want, walk, DT)
			else
				ownerVel = want
			end
			if ownerVel.Magnitude * DT > 1e-3 then
				owner = pushOut(field, owner + ownerVel * DT, OWNER_BODY)
			end
		end
		world.owner = owner
		-- rev 162b: breaking out of its block, it stands; the ring fills in the beat, no clock counts
		local beatDt, runDt = CatchLogic.breakoutTime(t, DT, nil)
		if opts.nobreakout then
			beatDt, runDt = 0, DT
		end
		if runDt <= 0 or beatDt > 0 then
			CatchLogic.record(trail, t - runDt, r.pos)
			if path and runDt <= 0 then
				table.insert(path.pet, { r.pos.X, r.pos.Z, 0, 0 })
				table.insert(path.owner, { owner.X, owner.Z })
			end
			if beatDt > 0 then
				local near = CatchLogic.nearOwner(r.pos, trail, t - runDt, standingRoot(owner), radius, lookBack)
				if near then
					inFor += beatDt
					firstIn = firstIn or t
				end
				ring = if prof.hold then 0 else CatchLogic.stepRing(ring, near, clocks.outFor, beatDt, rate, false)
				if ring >= 1 then
					return done({ caught = true, t = t, inFor = inFor, firstIn = firstIn, m = m, path = path })
				end
			end
			if runDt <= 0 then
				continue
			end
		end
		local prev = r.pos
		local prevHeading = r.heading
		local speedBefore = r.speed
		decisions = 0
		if stun and not rush then
			local gap = StunLogic.distance(r.pos, owner)
			CatchLogic.record(stun.distances, t, Vector3.new(gap, 0, 0))
			CatchLogic.record(stun.feet, t, owner)
			local lane = stun.lane
			if r.age >= CatchLogic.TIRE_AFTER or (world.slick and world.slick(owner.X, owner.Z)) then
				stun.lane = nil
			elseif lane and t >= lane.strikeAt - 1e-6 then
				stun.lane = nil
				CatchLogic.stunRecovery(r, archetype, world, StunLogic.BURST_REST)
				nextRush = math.max(nextRush, t + StunLogic.BURST_REST)
				m.stunStrikes += 1
				local target = CatchLogic.posAt(stun.feet, lane.strikeAt)
				if target and StunLogic.contains(lane, target) then
					if stun.lastHit then
						m.stunGap = math.min(m.stunGap, t - stun.lastHit)
					end
					stun.lastHit = t
					local duration = StunLogic.duration(zone.gear, boots)
					stun.untilAt = t + duration
					stun.immuneUntil = stun.untilAt + StunLogic.IMMUNITY
					stun.hitDistance = gap
					m.stunHits += 1
					m.stunTime += duration
				end
			elseif
				not lane
				and t >= stun.nextTell
				and t >= math.max(stun.immuneUntil, immuneUntil)
				and not r.act
				and r.trick <= 0
				and m.stunTells < StunLogic.TELLS_MAX
				and m.stunHits < StunLogic.HITS_MAX
			then
				local when = t - StunLogic.APPROACH_TIME
				local oldest = stun.distances[1]
				local prior = if oldest and oldest.t <= when then CatchLogic.posAt(stun.distances, when) else nil
				if prior and StunLogic.ready(r.pos, owner, prior.X, radius) then
					local direction = Vector3.new(owner.X - r.pos.X, 0, owner.Z - r.pos.Z).Unit
					local length = probe(r.pos, direction, radius + 4)
					if length >= gap then
						local rtt = math.max(0, see - CatchLogic.VIEW_DELAY)
						stun.lane = StunLogic.lane(r.pos, direction, length, t, lookBack, rtt)
						stun.returnTime = rtt * 0.5 + 0.025
						stun.speed = r.speed * StunLogic.TELL_MULT
						if opts.windows then stun.lastTell = t end
						stun.nextTell = t + StunLogic.INTERVAL / CatchLogic.trickRate(world)
						m.stunTells += 1
					end
				end
			end
		end
		if move then
			if rush and rush.phase == "rushRest" and t >= rush.untilTime then
				rush = nil
				CatchLogic.stunRecovery(r, archetype, world, 0.35)
			elseif
				not rush
				and not (stun and (stun.lane or t < stun.immuneUntil))
				and t >= immuneUntil
				and Encounter.ready(move, m.rushes, nextRush, r, world, t, runDt)
			then
				rush, nextRush = Encounter.plan(move, r, world, archetype, owner, t)
				if rush and not rushSafe(world, owner) then
					rush, nextRush = nil, t + 0.35
				end
				if rush then
					m.rushes += 1
					dodgeAt = t + 0.45 + math.max(0, see - CatchLogic.VIEW_DELAY) + 0.025
				end
			end
			if move.fall > 0 and rush and rush.phase ~= "rushRest" then
				Heart.danger(health, t)
			else
				Heart.recover(health, t)
			end
		end
		if rush then
			if stun then
				table.clear(stun.distances)
				table.clear(stun.feet)
			end
			local start = Encounter.advance(rush, r, world, runDt, t)
			if
				start
				and t >= immuneUntil
				and Encounter.contact(rush, start, owner, r.pos.Y)
				and rushSafe(world, owner)
				and rushSafe(world, owner + rush.direction * (move.impulse * 0.45))
			then
				local delta = owner - r.pos
				if delta.Magnitude < 0.01 or probe(r.pos, delta.Unit, delta.Magnitude) >= delta.Magnitude then
					m.contacts += 1
					immuneUntil = t + move.fall + Encounter.IMMUNITY
					fallenUntil = t + move.fall
					-- Horizontal carry calibrated to the 12.33-stud Studio mammoth hit.
					impulse, impulseTime = rush.direction * move.impulse, 0.385
					if move.fall > 0 and Heart.hit(health, t) and health.count == 0 then
						return done({ caught = false, why = "death", t = t, inFor = inFor, firstIn = firstIn, m = m, path = path })
					end
				end
			end
		elseif stun and stun.lane and inTell(t, stun.lane.tellEnd) then
			CatchLogic.stunTellStep(r, world, runDt, stun.lane.direction, stun.speed)
		else
			if stun and stun.lane then
				r.cooldown = math.max(r.cooldown, runDt + 0.1)
			end
			-- During a retry, ask the same geometric question on a scratch
			-- runner. This never steers, consumes a decision or changes the RNG.
			if
				opts.windows
				and world.twist == "flight"
				and r.flyLook > runDt + 1e-6
				and r.flights == 0
				and not m.missedWindow
				and CatchLogic.flightReady(r, world)
			then
				local delta = Vector3.new(r.pos.X - owner.X, 0, r.pos.Z - owner.Z)
				local tw = Archetypes.TWISTS.flight
				if delta.Magnitude <= radius + tw.near then
					local dir = if delta.Magnitude > 1e-6 then delta.Unit else Vector3.new(0, 0, 1)
					local pick = CatchLogic.tryFlight(table.clone(r), tw, world, dir, archetype)
					if pick then
						m.missedWindow = true
					end
				end
			end
			CatchLogic.steer(r, archetype, world, runDt, steerRng)
		end
		do
			local st, mark = CatchLogic.state(r)
			if (st == "blinkTell" or st == "vanished") and mark then
				if blinkMark == nil then
					blinkMarkAt = t
				end
				blinkMark = mark
			elseif blinkMark and t - see >= blinkMarkAt then
				blinkMark = nil -- it is back in sight: chase it again
			end
		end
		if opts.debug then
			-- one line per tick: where it is (from its block), heading, held line, turn memory, why a new
			-- line was picked, the owner's distance and its state
			local line = r.line or r.heading
			print(
				string.format(
					"%5.1f pos %4.0f %4.0f r %3.0f hdg %5.0f line %5.0f wind %5.0f own %4.1f v %4.1f %-7s %s",
					t,
					r.pos.X - home.X,
					r.pos.Z - home.Z,
					(Vector3.new(r.pos.X - home.X, 0, r.pos.Z - home.Z)).Magnitude,
					math.deg(math.atan2(r.heading.X, r.heading.Z)),
					math.deg(math.atan2(line.X, line.Z)),
					math.deg(r.wind or 0),
					(Vector3.new(r.pos.X - owner.X, 0, r.pos.Z - owner.Z)).Magnitude,
					r.speed,
					r.lineWhy or "",
					(CatchLogic.state(r))
				)
			)
		end
		CatchLogic.record(trail, t, r.pos, r.blinked) -- a blink cuts the trail (rev 73)
		if m.felt then
			feltTick(m.felt, r, prev, owner, t, radius)
		end
		if path then
			table.insert(path.pet, { r.pos.X, r.pos.Z, r.speed, if r.vanished then 1 else 0 })
			table.insert(path.owner, { owner.X, owner.Z })
		end
		-- fluidity while fleeing (owner within 20 studs, not vanished, not a blink tick)
		local moved = (Vector3.new(r.pos.X - prev.X, 0, r.pos.Z - prev.Z)).Magnitude / runDt
		local ownerDist = (Vector3.new(r.pos.X - owner.X, 0, r.pos.Z - owner.Z)).Magnitude
		m.ticks += 1
		if r.started then
			m.tricks += 1 -- a burst, a vault, a zigzag, a blink, a dig or a slide started
		end
		local act = r.act
		local carried = act ~= nil and (act.kind == "vault" or act.kind == "dig" or CatchLogic.airborne(r))
		if ownerDist < 20 and not r.vanished and not r.blinked then
			m.flee += 1
			if moved < 0.5 * top * (if r.age >= CatchLogic.TIRE_AFTER then CatchLogic.TIRE_SLOW else 1) then
				m.slow += 1
			end
			if moved < 1 then
				m.stops += 1
			end
		end
		-- stuck: 2 s in a row fleeing on its feet without getting anywhere
		if not rush and ownerDist < 20 and not r.vanished and not carried and moved < 1 then
			stillFor += runDt
			if stillFor >= 2 - 1e-6 then
				if opts.debug then
					print("STUCK")
				end
				m.stuck += 1
				stillFor = 0
			end
		else
			stillFor = 0
		end
		if not r.blinked and moved < 0.8 * (speedBefore + r.speed) / 2 then
			m.blocked += 1
		end
		-- path shape: the line it runs (a blink's jump is no line), its bearing round the block and
		-- round the owner (not while the owner stands on it)
		do
			local sx, sz = r.pos.X - prev.X, r.pos.Z - prev.Z
			local len = math.sqrt(sx * sx + sz * sz)
			if not r.blinked and len > 0.2 then
				local dir = math.atan2(sx, sz)
				if lastDir then
					local d = turnOf(lastDir, dir)
					wind(headW, d)
					if turns then
						local stage = if act and act.kind == "fly" then act.stage elseif act then act.kind else "run"
						local key = if stage == priorStage then stage else priorStage .. ">" .. stage
						local row = turns[key] or { n = 0, peak = 0, sharp = 0, reverse = 0, loops = 0 }
						local degrees = math.abs(math.deg(d))
						row.peak = math.max(row.peak, degrees)
						row.n += 1
						row.sharp += if degrees > 90 then 1 else 0
						row.reverse += if degrees > 165 then 1 else 0
						nearReversal = nearReversal or degrees > 165
						if headW.n > 0 and not m.firstLoop then
							row.loops += 1
						end
						turns[key] = row
					end
					if opts.windows and headW.n > 0 and not m.firstLoop then
						m.firstLoop = {
							tired = r.age >= CatchLogic.TIRE_AFTER,
							sinceTell = if stun and stun.lastTell then t - stun.lastTell else -1,
							slick = r.onSlick,
							action = if act then act.kind else "run",
							sharp = math.abs(d) > math.pi / 2,
							reversed = nearReversal,
						}
					end
					m.absTurn += math.abs(d)
				end
				if turns then
					priorStage = if act and act.kind == "fly" then act.stage elseif act then act.kind else "run"
				end
				lastDir = dir
				m.dist += len
			end
			lastHome = bearing(homeW, lastHome, r.pos.X - home.X, r.pos.Z - home.Z)
			lastOwner = bearing(ownerW, lastOwner, r.pos.X - owner.X, r.pos.Z - owner.Z)
			if CatchLogic.room(r.pos, world) < EDGE then
				m.edge += 1
			end
			m.loops, m.homeLoops, m.ownerLoops, m.pathT = headW.n, homeW.n, ownerW.n, t
		end
		local dh =
			math.abs(math.atan2(prevHeading.Z * r.heading.X - prevHeading.X * r.heading.Z, prevHeading:Dot(r.heading)))
		m.turn += math.deg(dh) / runDt
		m.maxLeash = math.max(m.maxLeash, (Vector3.new(r.pos.X - home.X, 0, r.pos.Z - home.Z)).Magnitude)
		if
			math.abs(r.pos.X - boundsCentre.X) > boundsHalf.X + 1e-6
			or math.abs(r.pos.Z - boundsCentre.Z) > boundsHalf.Y + 1e-6
		then
			m.outside += 1
		end
		-- inside an obstacle: never on its feet (mid-vault it is in the air, digging under the ground)
		if not carried then
			for _, c in field.circles do
				if (Vector3.new(r.pos.X - c.x, 0, r.pos.Z - c.z)).Magnitude < c.r - 0.05 then
					if opts.debug then
						print(
							string.format(
								"INSIDE %s r=%.1f h=%.1f at %.1f studs from its centre, %.1f from the block",
								c.kind,
								c.r,
								c.h,
								(Vector3.new(r.pos.X - c.x, 0, r.pos.Z - c.z)).Magnitude,
								(Vector3.new(c.x - home.X, 0, c.z - home.Z)).Magnitude
							)
						)
					end
					m.inside += 1
					break
				end
			end
		end
		-- a vault: it lands with a body's room clear, and the arc clears everything under it
		if r.started == "vault" and act then
			m.vaults += 1
			local from, to = act.from, act.to
			local land = (Vector3.new(to.X - from.X, 0, to.Z - from.Z)).Magnitude
			if not clearAt(field, to, CatchLogic.BODY - 0.05) then
				m.badLand += 1
			end
			for _, e in along(field, from, act.dir, land) do
				local d0, d1 = math.max(e.tin, 0), math.min(e.tout, land)
				for i = 0, 8 do
					local k = (d0 + (d1 - d0) * i / 8) / land
					if act.height * 4 * k * (1 - k) < e.c.h + CatchLogic.VAULT_CLEAR - 0.05 then
						m.badArc += 1
						break
					end
				end
			end
		end
		if fly then
			if r.flyLog and r.flyLog ~= fly.log then
				fly.log = r.flyLog
				m.decisions += 1
				local seen = {}
				for _, why in r.flyLog.lines do
					if not seen[why] then
						seen[why] = true
						m.whys[why] = (m.whys[why] or 0) + 1
					end
				end
				if r.flyLog.capped then
					m.whys.capped = (m.whys.capped or 0) + 1
				end
			end
			-- on its feet inside a ridge or a pool (in the air over them is the flight)
			if not CatchLogic.airborne(r) and not (act and act.kind == "fly" and act.stage == "tell") then
				for _, bx in field.boxes do
					if boxGapXZ(bx, r.pos.X, r.pos.Z) <= 0 then
						m.inside += 1
						if opts.debug then
							print(string.format("INSIDE %s %d at %.1f", bx.kind, bx.id, t))
						end
						break
					end
				end
			end
			if r.started == "flight" and act then
				m.flights += 1
				local faults = flightFaults(field, world, act, archetype)
				m.badFly += #faults
				if #faults > 0 and opts.debug then
					print("BAD FLIGHT " .. table.concat(faults, "; "))
				end
				local key = spanOf(field, act.from, act.to)
				if key then
					fly.cross[key] = (fly.cross[key] or 0) + 1
					m.spanMax = math.max(m.spanMax, fly.cross[key])
				end
				table.insert(m.airs, act.air)
				fly.act, fly.d0 = act, nil
			end
			local up = CatchLogic.airborne(r)
			if up and not fly.up and fly.act then
				local launchOwner = ownerAtTransition(previousOwner, owner, fly.act)
				fly.d0 = coverPath(field, launchOwner, fly.act.from)
				if m.approach then
					-- Freeze the pursuer at launch for this measurement only. Do not
					-- feed the extra route or its waypoint back into either bot.
					fly.toLanding = coverPath(field, launchOwner, fly.act.to)
				end
			end
			if fly.up and not up and fly.act and fly.d0 then
				local landingOwner, lag = ownerAtTransition(previousOwner, owner, fly.act)
				local d1 = coverPath(field, landingOwner, fly.act.to)
				if d1 < math.huge and fly.d0 < math.huge then
					table.insert(m.gains, d1 - fly.d0)
					if m.approach and fly.toLanding < math.huge then
						table.insert(m.approach, {
							still = fly.toLanding - fly.d0,
							closed = fly.toLanding - d1,
							gain = d1 - fly.d0,
						})
					end
				end
				if opts.debug then
					local a = fly.act
					print(
						string.format(
							"FLY %.1f L %.1f span %s air %.2f route %.1f straight %.1f walk d0 %.1f d1 %.1f owner->to %.1f radius %.1f",
							t - lag,
							(Vector3.new(a.to.X - a.from.X, 0, a.to.Z - a.from.Z)).Magnitude,
							a.span and a.span.kind or "?",
							a.air,
							a.route,
							a.straight,
							fly.d0,
							d1,
							(Vector3.new(a.to.X - landingOwner.X, 0, a.to.Z - landingOwner.Z)).Magnitude,
							radius
						)
					)
				end
				if CatchLogic.inRange(fly.act.to, standingRoot(landingOwner), radius) then
					table.insert(m.regains, 0)
					fly.touchT = nil
				else
					fly.touchT = t - lag
				end
				fly.act = nil
			end
			fly.up = up
			if fly.touchT and CatchLogic.inRange(r.pos, standingRoot(owner), radius) then
				table.insert(m.regains, t - fly.touchT)
				fly.touchT = nil
			end
		end
		-- Match the live ring's pause for both trick stuns and physical falls.
		if t < fallenUntil or (stun and t < stun.untilAt) then
			continue
		end
		-- ring, as Systems/Catch does it
		local near = CatchLogic.nearOwner(r.pos, trail, t, standingRoot(owner), radius, lookBack)
		if near then
			inFor += runDt
			firstIn = firstIn or t
		end
		ring = CatchLogic.stepRing(ring, near, clocks.outFor, runDt, rate, r.vanished)
		local why = CatchLogic.refreezeStep(clocks, true, near, r.vanished, ownerDist, runDt, world.space)
		if prof.hold then
			ring = 0
			if t >= prof.hold - 1e-6 then
				return done({
					caught = false,
					why = "held",
					t = t,
					inFor = inFor,
					firstIn = firstIn,
					m = m,
					path = path,
				})
			end
		end
		if ring >= 1 then
			return done({ caught = true, t = t, inFor = inFor, firstIn = firstIn, m = m, path = path })
		end
		if why and not CatchLogic.airborne(r) then
			return done({ caught = false, why = why, t = t, inFor = inFor, firstIn = firstIn, m = m, path = path })
		end
	end
	return done({ caught = false, why = "limit", t = t, inFor = inFor, firstIn = firstIn, m = m, path = path })
end

local function pct(values, p)
	if #values == 0 then
		return nil
	end
	table.sort(values)
	return values[math.min(#values, math.floor(p * (#values - 1)) + 1)]
end

local function fmt(x, digits)
	if x == nil then
		return "-"
	end
	return string.format(`%.{digits or 1}f`, x)
end

-- EXP-01 Living Field S4 (--meet): the calm meeting (Logic/MeetLogic, Systems/Catch run.meet) on the chase's
-- obstacle fields. The tick runs in the server's order: breakout (Config/Breakout, the longest class), then the
-- pet steps from the owner read last tick, then the ring tick reads the owner and fills (no Net beyond the
-- zone's gear, no help). Owners (their controls back with the camera, REACT later): still - stands where they
-- thawed it; rush - from there, always walks straight at it; approach - back from 35-45 studs off, walks up and
-- stops 24 studs off (outside every startle range), walks again past 32; careless - back from as far, walks up
-- to 8 studs (startles it), walks again past 30.
if opts.meet then
	local MeetLogic = env.require(Shared.Logic.MeetLogic)
	local LivingField = env.require(Shared.Config.LivingField)
	-- s: every still and approach owner meets within its ring's own fill time plus this (the gate)
	local MEET_SLACK = 45
	local BOTS = { "still", "approach", "careless", "rush" }
	local function meetOnce(seed, archetype, zoneIndex, rarity, bot)
		local rng = env.Random.new(seed)
		local zone = EconomyData.zones[zoneIndex]
		local gear = math.max(0, zone.gear - opts.behind)
		local walk, boots = ownerStats(gear)
		local radius = CatchLogic.netRadius(gear)
		local rate = CatchLogic.fillRate(rarity, archetype, zone.gear, boots, gear, zoneIndex)
		local due = math.min(MAX_T, 1 / math.max(rate * LivingField.Meet.FILL, 1e-6) + MEET_SLACK)
		local slick = zoneIndex == SLICK_ZONE
		local home
		repeat
			home = Vector3.new(rng:NextNumber(-HX + 19, HX - 19), 0, rng:NextNumber(-HZ + 30, HZ - 30))
		until not slick or not SlickLogic.blocks(sheets, home, SIM_BLOCK_MAX_RADIUS)
		local field = newField(rng, home, env.Random.new(seed * 31 + 7), if slick then sheets else nil)
		local boundsCentre, boundsHalf = CatchLogic.bounds(home, CENTRE, Vector2.new(2 * HX, 2 * HZ))
		-- the thaw stance a few studs off the block; approach and careless owners come back from 35-45 studs off
		local owner
		local far = bot == "approach" or bot == "careless"
		repeat
			local a = rng:NextNumber(0, 2 * math.pi)
			owner = home
				+ Vector3.new(math.cos(a), 0, math.sin(a))
					* (if far then rng:NextNumber(35, 45) else rng:NextNumber(4, 8))
		until pushOut(field, owner, OWNER_BODY) == owner
		local world = {
			owner = owner,
			others = {},
			home = home,
			boundsCentre = boundsCentre,
			boundsHalf = boundsHalf,
			speedMult = CatchLogic.zoneSpeed(zoneIndex, archetype),
			maxSpeed = CatchLogic.speedCap(zone.gear),
			ownerWalk = walk,
			probe = function(o, d, range)
				return cast(field, o, d, range)
			end,
			trickRate = Biomes.list[zoneIndex].rules.trickRate,
			space = CatchLogic.chaseSpace(zoneIndex),
			slick = if slick then onSlick else nil,
			reach = radius,
		}
		local r = CatchLogic.newRunner(home, home - owner)
		local m = MeetLogic.new(archetype, 0)
		local steerRng = env.Random.new(seed + 77)
		local trail = {}
		CatchLogic.record(trail, 0, home)
		local ring, t = 0, 0
		local walking = nil
		local unlock = Breakout.CAMERA_HOLD + REACT
		local stopAt, resume = 24, 32
		if bot == "careless" then
			stopAt, resume = 8, 30
		end
		local inside, farFor = 0, 0
		while t < MAX_T do
			t += DT
			-- the owner
			if t >= unlock and bot ~= "still" then
				local d = (r.pos - owner) * Vector3.new(1, 0, 1)
				local dist = d.Magnitude
				local go
				if bot == "rush" then
					go = dist > 1.5
				else
					if walking == nil then
						walking = dist > stopAt
					end
					if walking and dist <= stopAt then
						walking = false
					elseif not walking and dist > resume then
						walking = true
					end
					go = walking
				end
				if go and dist > 1e-3 then
					owner = pushOut(field, owner + d / dist * math.min(dist, walk * DT), OWNER_BODY)
				end
			end
			world.owner = owner
			local _, movingDt = CatchLogic.breakoutTime(t, DT, nil)
			if movingDt > 0 then
				MeetLogic.step(m, r, world, movingDt, steerRng)
				for _, c in field.circles do
					local dx, dz = r.pos.X - c.x, r.pos.Z - c.z
					if dx * dx + dz * dz < c.r * c.r then
						inside += 1
						break
					end
				end
			end
			CatchLogic.record(trail, t, r.pos, r.blinked)
			MeetLogic.sense(m, owner, r.pos, false, t)
			if CatchLogic.breakout(t, nil) ~= "break" then
				local near = CatchLogic.nearOwner(r.pos, trail, t, owner, radius, LOOK_BACK)
				ring = MeetLogic.fill(ring, near and MeetLogic.accepts(m), DT, rate, r.vanished)
			end
			if ring >= 1 then
				return { met = true, t = t, due = due, startles = m.startles, inside = inside }
			end
			-- the far safety (the only re-freeze of a meeting)
			farFor = if (r.pos - owner).Magnitude > CatchLogic.refreezeDist(world.space) then farFor + DT else 0
			if farFor >= CatchLogic.FAR_GRACE then
				return { met = false, why = "far", t = t, due = due, startles = m.startles, inside = inside }
			end
		end
		return { met = false, why = "limit", t = t, due = due, startles = m.startles, inside = inside }
	end
	local archs = opts.archetypes or { "runner", "jumper", "heavy", "trickster", "flyer", "phantom" }
	local runs = opts.runs
	local fails = {}
	local stillAll = {}
	print(
		string.format(
			"EXP-01 S4 calm meeting | %s | %d runs a cell | seconds from the crack (breakout included)",
			opts.rarity,
			runs
		)
	)
	print("| zone | temperament | owner | met | median | p90 | startles/run |")
	print("|---|---|---|---|---|---|---|")
	for _, zoneIndex in opts.zones do
		local zoneStill = {}
		for _, arch in archs do
			for _, bot in BOTS do
				local times, met, startles, inside = {}, 0, 0, 0
				for seed = 1, runs do
					local res = meetOnce(seed, arch, zoneIndex, opts.rarity, bot)
					startles += res.startles
					inside += res.inside
					if res.met then
						met += 1
						table.insert(times, res.t)
						if bot == "still" then
							table.insert(zoneStill, res.t)
							table.insert(stillAll, res.t)
						end
					end
					if (bot == "still" or bot == "approach") and (not res.met or res.t > res.due) then
						table.insert(
							fails,
							string.format(
								"zone %d %s %s seed %d: %s at %.1f s",
								zoneIndex,
								arch,
								bot,
								seed,
								res.why or "late",
								res.t
							)
						)
					end
				end
				if inside > 0 then
					table.insert(
						fails,
						string.format("zone %d %s %s: %d ticks inside an obstacle", zoneIndex, arch, bot, inside)
					)
				end
				print(
					string.format(
						"| %d | %s | %s | %d%% | %s | %s | %.1f |",
						zoneIndex,
						arch,
						bot,
						math.floor(100 * met / runs + 0.5),
						fmt(pct(times, 0.5)),
						fmt(pct(times, 0.9)),
						startles / runs
					)
				)
			end
		end
		print(
			string.format(
				"zone %d: median still-owner meeting (all temperaments) %s s",
				zoneIndex,
				fmt(pct(zoneStill, 0.5))
			)
		)
	end
	print(
		string.format(
			"all zones: median still-owner meeting %s s, p90 %s s",
			fmt(pct(stillAll, 0.5)),
			fmt(pct(stillAll, 0.9))
		)
	)
	if #fails > 0 then
		print(string.format("FAIL %d:", #fails))
		for i = 1, math.min(#fails, 20) do
			print("  " .. fails[i])
		end
		process.exit(1)
	end
	print(`PASS: every still and approach owner met within its ring time + {MEET_SLACK} s; no pet inside an obstacle`)
	process.exit(0)
end

-- perf: 10 runners steered together, probe calls and time per tick ----------------------------------
if opts.perf then
	-- rev 73: the Vaulters ask their hurdle, Polar's sheets and a trick rate are on, and every other
	-- runner has a twist, so the cost includes every trick
	local rng = env.Random.new(9)
	local home = Vector3.new(0, 0, 0)
	local field = newField(rng, home, env.Random.new(19))
	local runners, worlds, archs = {}, {}, {}
	for i = 1, 10 do
		local h = Vector3.new(rng:NextNumber(-80, 80), 0, rng:NextNumber(-150, 150))
		runners[i] = CatchLogic.newRunner(h, Vector3.new(0, 0, 1))
		archs[i] = Archetypes.list[(i % 6) + 1].id
		local c, half = CatchLogic.bounds(h, CENTRE, Vector2.new(2 * HX, 2 * HZ))
		worlds[i] = {
			owner = h + Vector3.new(6, 0, 6),
			home = h,
			boundsCentre = c,
			boundsHalf = half,
			speedMult = 1.3,
			trickRate = 1.2,
			twist = if i % 2 == 0 then (if i % 4 == 0 then "dig" else "slide") else nil,
			slick = onSlick,
			hurdle = if CatchLogic.TUNING[archs[i]].vaultEvery then hurdleOf(field) else nil,
			probe = function(o, d, range)
				return cast(field, o, d, range)
			end,
		}
	end
	local ticks = 300
	field.casts, field.hurdles = 0, 0
	local t0 = os.clock()
	local srng = env.Random.new(4)
	for _ = 1, ticks do
		for i, r in runners do
			CatchLogic.steer(r, archs[i], worlds[i], DT, srng)
		end
	end
	local per = (os.clock() - t0) / ticks
	print(
		string.format(
			"10 runners: %.3f ms per tick (Lune, circle probe included), %.1f probe calls and %.2f hurdles per tick",
			per * 1000,
			field.casts / ticks,
			field.hurdles / ticks
		)
	)
	process.exit(0)
end

-- perf16: CAT-04-AC3 mirror (rev 112: 16 players a server, one runner each) ----------------------------
-- The engine spec's 16-runner loop (tests/CatchEngine.spec, CAT-04-AC3): the same mix, owners walking at
-- their runners at 16 studs/s, the zone-1 world a live runner gets (speed cap, chase space, trick rate,
-- the others near it), 10 warm-up ticks then 60 measured, median and p95. On the same fields it also runs
-- the 10-runner loop Studio measured at STUDIO_10_MS (the former CAT-03 engine test: archetypes in list
-- order, no speed cap, 60 ticks back to back). Lune is not the engine (circle probes, a flat floor that
-- costs nothing, Lune's Vector3), so the Studio estimate scales the measured 10-runner cost by the ratio
-- of the two loops here, once by Lune time and once by world queries (probe, floor and hurdle calls; a
-- hurdle counted as HURDLE_QUERIES engine queries: 2 line rays, 4 top rays and a landing overlap).
if opts.perf16 then
	local STUDIO_10_MS = 0.483 -- docs/qa/STUDIO-G1-ENGINE-2026-12-10.md, CAT-04-AC3 row (integration-10 6bf1925)
	local HURDLE_QUERIES = 7
	-- keep in step with tests/CatchEngine.spec AC3_MIX
	local MIX = {
		"jumper",
		"trickster",
		"phantom",
		"runner",
		"jumper",
		"trickster",
		"phantom",
		"heavy",
		"jumper",
		"trickster",
		"phantom",
		"runner",
		"jumper",
		"trickster",
		"phantom",
		"flyer",
	}
	local reverseDot = math.cos(math.rad(165))
	local travel, ninety, reversals, nearEdge, stuck = 0, 0, 0, 0, 0
	if opts.flightTurns then
		MIX = table.create(16, "flyer")
	end
	local CYCLE = {}
	for i = 1, 10 do
		CYCLE[i] = Archetypes.list[(i % 6) + 1].id
	end
	local SEEDS = 8
	local zone = Biomes.list[1]
	local function loop(seed, archs, live)
		local warm, window = if live then 10 else 0, if live and opts.flightTurns then 240 else 60
		local previous = {}
		local rng = env.Random.new(seed)
		local field = newField(rng, Vector3.new(0, 0, 0), env.Random.new(seed * 31 + 7))
		local hurdle = hurdleOf(field)
		local q = {} -- per archetype: probe, floor and hurdle calls and Lune ms in the window
		local runners, worlds = {}, {}
		local counting = false
		for i, arch in archs do
			q[arch] = q[arch] or { probe = 0, floor = 0, hurdle = 0, ms = 0, n = 0 }
			local qa = q[arch]
			qa.n += 1
			local h
			repeat
				h = Vector3.new(rng:NextNumber(-HX + 24, HX - 24), 0, rng:NextNumber(-HZ + 24, HZ - 24))
			until clearAt(field, h, CatchLogic.BODY + 0.5)
			runners[i] = CatchLogic.newRunner(h, Vector3.new(0, 0, 1))
			local c, half = CatchLogic.bounds(h, CENTRE, Vector2.new(2 * HX, 2 * HZ))
			worlds[i] = {
				owner = h + Vector3.new(6, 0, 6),
				others = {},
				home = h,
				boundsCentre = c,
				boundsHalf = half,
				speedMult = CatchLogic.zoneSpeed(1),
				twist = if live and opts.flightTurns then "flight" else nil,
				maxSpeed = if live then CatchLogic.speedCap(zone.rules.gear) else nil,
				space = if live then CatchLogic.chaseSpace(1) else nil,
				probe = function(o, d, range)
					if counting then
						qa.probe += 1
					end
					return cast(field, o, d, range)
				end,
				floor = function()
					if counting then
						qa.floor += 1
					end
					return 0
				end,
				floorY = 0,
				trickRate = zone.rules.trickRate,
				hurdle = if CatchLogic.TUNING[arch].vaultEvery
					then function(...)
						if counting then
							qa.hurdle += 1
						end
						return hurdle(...)
					end
					else nil,
			}
		end
		local srng = env.Random.new(seed + 4)
		local ticks, starts = {}, {}
		for k = 1, warm + window do
			counting = k > warm
			local t0 = os.clock()
			for i, r in runners do
				local w = worlds[i]
				if live then
					-- Systems/Catch othersNear: the other players within 30 studs
					local others = {}
					for j, o in worlds do
						if j ~= i and (o.owner - r.pos).Magnitude < 30 then
							table.insert(others, o.owner)
						end
					end
					w.others = others
				end
				local before = r.pos
				local s0 = os.clock()
				CatchLogic.steer(r, archs[i], w, DT, srng)
				if opts.flightTurns and live and counting and seed ~= 1 then
					local delta = r.pos - before
					local step = Vector3.new(delta.X, 0, delta.Z)
					if CatchLogic.room(r.pos, w) < EDGE then
						nearEdge += 1
					end
					if step.Magnitude > 0.2 then
						local dir = step.Unit
						local prior = previous[i]
						if prior then
							local dot = prior:Dot(dir)
							ninety += if dot < 0 then 1 else 0
							reversals += if dot < reverseDot then 1 else 0
						end
						previous[i] = dir
					else
						stuck += 1
					end
					travel += 1
				end
				if counting then
					q[archs[i]].ms += (os.clock() - s0) * 1000
					if r.started then
						starts[r.started] = (starts[r.started] or 0) + 1
					end
				end
			end
			if counting then
				table.insert(ticks, (os.clock() - t0) * 1000)
			end
			for i, r in runners do
				local w = worlds[i]
				local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
				if to.Magnitude > 1 then
					w.owner += to.Unit * math.min(1.6, to.Magnitude - 1) -- the owner walks at 16
				end
			end
		end
		local queries = 0
		for _, qa in q do
			queries += qa.probe + qa.floor + qa.hurdle * HURDLE_QUERIES
		end
		local sum = 0
		for _, v in ticks do
			sum += v
		end
		return {
			mean = sum / #ticks,
			median = pct(table.clone(ticks), 0.5),
			p95 = pct(table.clone(ticks), 0.95),
			max = pct(table.clone(ticks), 1),
			queries = queries / window,
			q = q,
			starts = starts,
			window = window,
		}
	end
	-- a first pass warms Lune's code paths (both loops), then the measured fields
	loop(1, CYCLE, false)
	loop(1, MIX, true)
	local rows = { mean10 = {}, med16 = {}, p9516 = {}, max16 = {}, byTime = {}, byQuery = {}, q10 = {}, q16 = {} }
	local style, starts, fewest = {}, {}, {}
	for s = 1, SEEDS do
		local ten = loop(100 + s, CYCLE, false)
		local six = loop(100 + s, MIX, true)
		table.insert(rows.mean10, ten.mean)
		table.insert(rows.med16, six.median)
		table.insert(rows.p9516, six.p95)
		table.insert(rows.max16, six.max)
		table.insert(rows.byTime, STUDIO_10_MS * six.median / ten.mean)
		table.insert(rows.byQuery, STUDIO_10_MS * six.queries / ten.queries)
		table.insert(rows.q10, ten.queries)
		table.insert(rows.q16, six.queries)
		for arch, qa in six.q do
			local st = style[arch] or { ms = 0, probe = 0, floor = 0, hurdle = 0, n = 0 }
			st.ms += qa.ms
			st.probe += qa.probe
			st.floor += qa.floor
			st.hurdle += qa.hurdle
			st.n += qa.n * six.window
			style[arch] = st
		end
		for kind, n in six.starts do
			starts[kind] = (starts[kind] or 0) + n
		end
		for _, kind in { "vault", "zig", "blink" } do
			fewest[kind] = math.min(fewest[kind] or math.huge, six.starts[kind] or 0)
		end
	end
	if opts.flightTurns then
		print(`Diagnostic | 16 grounded flyers on obstacle fields | {travel} measured steps | {ninety} turns >90 | {reversals} >165 | {nearEdge} near edge | {stuck} short steps`)
		print(string.format("Median queries %.2f per tick | median Lune %.3f ms including measurements", pct(rows.q16, 0.5), pct(rows.med16, 0.5)))
		process.exit(0)
	end
	local function med(list)
		return pct(table.clone(list), 0.5)
	end
	local function worst(list)
		return pct(table.clone(list), 1)
	end
	print(
		string.format(
			"CAT-04-AC3 mirror, %d fields (Lune; Studio measured the 10-runner loop at %.3f ms):",
			SEEDS,
			STUDIO_10_MS
		)
	)
	print(
		string.format(
			"  10-runner loop (former CAT-03 test): %.3f ms a tick mean, %.1f world queries a tick",
			med(rows.mean10),
			med(rows.q10)
		)
	)
	print(
		string.format(
			"  16-runner AC3 loop: median %.3f ms, p95 %.3f ms, max %.3f ms a tick, %.1f world queries a tick",
			med(rows.med16),
			med(rows.p9516),
			med(rows.max16),
			med(rows.q16)
		)
	)
	local hi = math.max(worst(rows.byTime), worst(rows.byQuery))
	print(
		string.format(
			"  Studio estimate of the AC3 median: %.3f ms by Lune time, %.3f ms by queries (worst field %.3f ms); budget 1.6 ms",
			med(rows.byTime),
			med(rows.byQuery),
			hi
		)
	)
	print("  per style (window, per runner and tick): Lune ms, probe, floor and hurdle calls")
	for _, a in Archetypes.list do
		local st = style[a.id]
		if st then
			print(
				string.format(
					"    %-9s %-7s %.4f ms  %5.2f probe  %5.2f floor  %5.3f hurdle",
					a.id,
					a.style,
					st.ms / st.n,
					st.probe / st.n,
					st.floor / st.n,
					st.hurdle / st.n
				)
			)
		end
	end
	local kinds = {}
	for kind, n in starts do
		table.insert(kinds, `{kind} {n}`)
	end
	table.sort(kinds)
	print(
		`  tricks started in the windows: {table.concat(kinds, ", ")}; fewest in one field: vault {fewest.vault}, zig {fewest.zig}, blink {fewest.blink}`
	)
	process.exit(if hi < 1.6 then 0 else 1)
end

-- report -------------------------------------------------------------------------------------------
local archetypes = opts.archetypes or {}
if #archetypes == 0 then
	for _, a in Archetypes.list do
		table.insert(archetypes, a.id)
	end
end

-- Runner paths (owner 2026-12-05: a fleeing wild pet "winds circles"). Every style (and each twist in
-- its zones) x zone x chaser: close (lead bot, matched gear), direct, slow (3 levels behind), stand
-- (never moves) and cut (cuts across the leash circle). Per chase: loops of its line, orbits round its
-- block and round the owner (each a full 360 degrees one way, `wind`), share of ticks within EDGE
-- studs of the leash or zone edge, degrees turned per stud.
local PATH_PROFILES = {
	{ name = "close", bot = "lead", behind = 0 },
	{ name = "direct", bot = "direct", behind = 0 },
	{ name = "slow", bot = "lead", behind = 3 },
	{ name = "stand", bot = "stand", behind = 0 },
	{ name = "cut", bot = "cut", behind = 0 },
}
local function twistList()
	local rows, seen = {}, {}
	for _, sp in Pets.list do
		local twist = Archetypes.twistOf(sp.id)
		local arch = if twist then Archetypes.forSpecies(sp) else nil
		if twist and arch then
			local zi = Biomes.byId[sp.biome].index
			local key = `{twist}/{arch}/{zi}`
			if not seen[key] then
				seen[key] = true
				table.insert(rows, { twist = twist, arch = arch, zone = zi })
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.twist .. a.arch < b.twist .. b.arch
	end)
	return rows
end
local function newCell()
	return {
		n = 0,
		t = 0,
		loops = 0,
		homeLoops = 0,
		ownerLoops = 0,
		edge = 0,
		ticks = 0,
		dist = 0,
		turn = 0,
		looped = 0,
		worst = 0,
		stuck = 0,
		inside = 0,
		refrozen = 0, -- rev 116: chases that ended in a re-freeze, and their summed length
		refT = 0,
	}
end
local function addCell(c, m, res)
	if res and not res.caught and res.why ~= "held" then
		c.refrozen += 1
		c.refT += res.t
	end
	c.n += 1
	c.t += m.pathT
	c.loops += m.loops
	c.homeLoops += m.homeLoops
	c.ownerLoops += m.ownerLoops
	c.edge += m.edge
	c.ticks += m.ticks
	c.dist += m.dist
	c.turn += math.deg(m.absTurn)
	c.looped += if m.loops > 0 then 1 else 0
	c.worst = math.max(c.worst, m.loops)
	c.stuck += m.stuck
	c.inside += m.inside + m.outside
end
-- one chaser profile over the zones: cells[row][zone], rows the archetypes and "twist/arch"
local function pathPass(pr, zones, archs, runs, rarity, hold)
	local saved = { gear = opts.gear, behind = opts.behind }
	opts.gear, opts.behind = nil, pr.behind
	local cells = {}
	local function run(row, arch, zi, seedBase, twist)
		cells[row] = cells[row] or {}
		local c = cells[row][zi] or newCell()
		cells[row][zi] = c
		for s = 1, runs do
			local res = chase(seedBase + 1000 * zi + s, arch, zi, rarity, pr.bot, { hold = hold, twist = twist })
			addCell(c, res.m, res)
		end
	end
	for _, zi in zones do
		for _, arch in archs do
			run(arch, arch, zi, 0, nil)
		end
	end
	for _, tw in twistList() do
		if table.find(zones, tw.zone) and table.find(archs, tw.arch) then
			run(`{tw.twist}/{tw.arch}`, tw.arch, tw.zone, 7000, tw.twist)
		end
	end
	opts.gear, opts.behind = saved.gear, saved.behind
	return cells
end
local function perMin(c, k)
	return if c.t > 0 then 60 * c[k] / c.t else 0
end
local function poolCells(cells, rowFilter, zoneFilter)
	local out = newCell()
	for row, byZone in cells do
		if rowFilter == nil or rowFilter == row then
			for zi, c in byZone do
				if zoneFilter == nil or zoneFilter == zi then
					for k, v in c do
						out[k] = if k == "worst" then math.max(out[k], v) else out[k] + v
					end
				end
			end
		end
	end
	return out
end
local function rowsOf(cells)
	local rows = {}
	for _, arch in archetypes do
		if cells[arch] then
			table.insert(rows, arch)
		end
	end
	for row in cells do
		if not table.find(rows, row) then
			table.insert(rows, row)
		end
	end
	return rows
end
local function rowName(row)
	local tw, arch = string.match(row, "^(%a+)/(%a+)$")
	if tw then
		return `{tw} on {Archetypes.byId[arch].name}`
	end
	return Archetypes.byId[row].name
end
local function pathSummary(c)
	return string.format(
		"%d | %.1f s | %.2f | %.0f %% | %d | %.2f | %.2f | %.0f %% | %.1f | %d / %d | %d | %s",
		c.n,
		if c.n > 0 then c.t / c.n else 0,
		perMin(c, "loops"),
		if c.n > 0 then 100 * c.looped / c.n else 0,
		c.worst,
		perMin(c, "homeLoops"),
		perMin(c, "ownerLoops"),
		if c.ticks > 0 then 100 * c.edge / c.ticks else 0,
		if c.dist > 0 then c.turn / c.dist else 0,
		c.stuck,
		c.inside,
		c.refrozen,
		if c.refrozen > 0 then string.format("%.1f s", c.refT / c.refrozen) else "-"
	)
end
local PATH_HEAD =
	"| Chases | Mean chase | Loops / min | Chases with a loop | Most loops | Orbits of the block / min | Orbits of the owner / min | At the edge | Turn deg / stud | Stuck / inside or out | Re-frozen | Mean chase to a re-freeze |"
local PATH_RULE = "|---|---|---|---|---|---|---|---|---|---|---|---|"

-- The runner paths gate (--check, or alone with --loops --check): failures go into `failures`.
local function pathsGate(failures)
	-- Runner paths (2026-12-05, owner: a fleeing wild pet "winds circles"; docs/notes/RUNNER-LOOPS.md).
	-- Every style and twist x zones 1, 2, 4, 7, 8 (the twists live in 2 and 7) x every chaser, the chase a
	-- player makes (until caught or re-frozen). A loop is its line turning a full 360 degrees one way
	-- (zigzags and S-bends never count); an orbit is a full turn round the block or round the owner.
	-- Before the fix, in zones 7 and 8, 94 to 100 % of close, direct and cut chases looped (7 to 10
	-- loops a minute) and the block was orbited 5 to 7 times a minute; a standing owner saw 78 to 96 %.
	-- Limits per chaser and zone: at most 40 % of chases with a loop (70 % for an owner 3 gear levels
	-- behind, whose chase is twice as long, and for one cutting across its circle), at most 2 loops a
	-- minute (4 and 6), at most one orbit of the block every 2 minutes and 2 of the owner a minute, and
	-- no fence hugging (at most 30 % of the time within 3 studs of the leash or zone edge). Each style
	-- and twist, over every zone and every chaser but the cut: at most 3 loops a minute.
	-- Spec rev 155 (owner 2026-12-08, CAT-03-AC9 matches the game as it is): the cutting chaser's zone 7
	-- and 8 cells (rev 116's bigger chase space) are printed but their loop and orbit limits are not
	-- gated; the edge and stuck / inside limits still hold there.
	local LOOP_ZONES = { 1, 2, 4, 7, 8 }
	local LOOP_RUNS = 6
	local LOOP_LIMIT = { close = 2, direct = 2, slow = 4, stand = 2, cut = 6 }
	local LOOPED_MAX = { close = 0.4, direct = 0.4, slow = 0.7, stand = 0.4, cut = 0.7 }
	local LOOPS_UNGATED: { [string]: { [number]: boolean } } = { cut = { [7] = true, [8] = true } }
	local EDGE_MAX = 0.3
	local HOME_MAX, OWNER_MAX, STYLE_MAX = 0.5, 2, 3
	print("")
	print(
		`Runner paths gate: {LOOP_RUNS} chases per style and twist per zone, until caught or re-frozen; loops / min (limit), chases with a loop, orbits of the block / owner per min, at the edge`
	)
	print("")
	print(
		"| Chaser | Zone | Chases | Loops / min | Chases with a loop | Most loops | Block orbits / min | Owner orbits / min | At the edge | Stuck / inside or out |"
	)
	print("|---|---|---|---|---|---|---|---|---|---|")
	local styleCells = {}
	for _, pr in PATH_PROFILES do
		local cells = pathPass(pr, LOOP_ZONES, archetypes, LOOP_RUNS, "common", nil)
		for _, zi in LOOP_ZONES do
			local c = poolCells(cells, nil, zi)
			local lpm, homes, owners = perMin(c, "loops"), perMin(c, "homeLoops"), perMin(c, "ownerLoops")
			local looped = if c.n > 0 then c.looped / c.n else 0
			local edge = if c.ticks > 0 then c.edge / c.ticks else 0
			local ungated = LOOPS_UNGATED[pr.name] ~= nil and LOOPS_UNGATED[pr.name][zi] == true
			print(
				string.format(
					"| %s | %d | %d | %.2f (%.1f) | %.0f %% | %d | %.2f | %.2f | %.0f %% | %d / %d |",
					if ungated then `{pr.name} (loops not gated)` else pr.name,
					zi,
					c.n,
					lpm,
					LOOP_LIMIT[pr.name],
					100 * looped,
					c.worst,
					homes,
					owners,
					100 * edge,
					c.stuck,
					c.inside
				)
			)
			local at = `paths {pr.name} zone {zi}`
			if not ungated and lpm > LOOP_LIMIT[pr.name] then
				table.insert(failures, string.format("%s: %.2f loops / min above %.1f", at, lpm, LOOP_LIMIT[pr.name]))
			end
			if not ungated and looped > LOOPED_MAX[pr.name] then
				table.insert(
					failures,
					string.format(
						"%s: %.0f %% of chases loop, above %.0f %%",
						at,
						100 * looped,
						100 * LOOPED_MAX[pr.name]
					)
				)
			end
			if not ungated and homes > HOME_MAX then
				table.insert(
					failures,
					string.format("%s: %.2f orbits of the block / min above %.1f", at, homes, HOME_MAX)
				)
			end
			if not ungated and owners > OWNER_MAX then
				table.insert(
					failures,
					string.format("%s: %.2f orbits of the owner / min above %d", at, owners, OWNER_MAX)
				)
			end
			if edge > EDGE_MAX then
				table.insert(
					failures,
					string.format("%s: %.0f %% at the edge above %.0f %%", at, 100 * edge, 100 * EDGE_MAX)
				)
			end
			if c.stuck + c.inside > 0 then
				table.insert(failures, `{at}: {c.stuck} stuck, {c.inside} inside a prop or outside`)
			end
		end
		if pr.name ~= "cut" then
			for row, byZone in cells do
				styleCells[row] = styleCells[row] or {}
				for _, c in byZone do
					table.insert(styleCells[row], c)
				end
			end
		end
	end
	-- and no one style loops: each style (and twist) over every zone and every chaser but the cut
	print("")
	print("| Style (all zones, chasers but cut) | Chases | Loops / min | Chases with a loop |")
	print("|---|---|---|---|")
	for _, row in rowsOf(styleCells) do
		local c = newCell()
		for _, cell in styleCells[row] do
			for k, v in cell do
				c[k] = if k == "worst" then math.max(c[k], v) else c[k] + v
			end
		end
		local lpm = perMin(c, "loops")
		print(string.format("| %s | %d | %.2f | %.0f %% |", rowName(row), c.n, lpm, 100 * c.looped / math.max(c.n, 1)))
		if lpm > STYLE_MAX then
			table.insert(failures, string.format("paths %s: %.2f loops / min above %.1f", rowName(row), lpm, STYLE_MAX))
		end
	end
end

if opts.loops then
	if opts.check then
		-- the runner paths gate alone
		local failures = {}
		pathsGate(failures)
		print("")
		if #failures > 0 then
			print("check FAILED:")
			for _, f in failures do
				print(`- {f}`)
			end
			process.exit(1)
		end
		print("check PASSED")
		process.exit(0)
	end
	local hold = opts.hold
	print(
		`Runner paths: rarity {opts.rarity}, {opts.runs} chases per cell, {if hold
			then `held {hold} s (the ring never completes)`
			else "until caught or re-frozen"}`
	)
	local total = {}
	local profiles = {}
	for _, pr in PATH_PROFILES do
		if opts.profiles == nil or opts.profiles[pr.name] then
			table.insert(profiles, pr)
		end
	end
	for _, pr in profiles do
		local cells = pathPass(pr, opts.zones, archetypes, opts.runs, opts.rarity, hold)
		total[pr.name] = cells
		print("")
		print(`Chaser "{pr.name}": loops per minute by style and zone`)
		print("")
		local head, rule = "| Style |", "|---|"
		for _, zi in opts.zones do
			head ..= ` Z{zi} |`
			rule ..= "---|"
		end
		print(head .. " All |")
		print(rule .. "---|")
		for _, row in rowsOf(cells) do
			local line = `| {rowName(row)} |`
			for _, zi in opts.zones do
				local c = cells[row][zi]
				line ..= if c then string.format(" %.2f |", perMin(c, "loops")) else " - |"
			end
			print(line .. string.format(" %.2f |", perMin(poolCells(cells, row, nil), "loops")))
		end
		print("")
		print(`| Style {PATH_HEAD}`)
		print(`|---{PATH_RULE}`)
		for _, row in rowsOf(cells) do
			print(`| {rowName(row)} | {pathSummary(poolCells(cells, row, nil))} |`)
		end
		print(`| All | {pathSummary(poolCells(cells, nil, nil))} |`)
	end
	print("")
	print("Every chaser, by zone:")
	print("")
	print(`| Chaser | Zone {PATH_HEAD}`)
	print(`|---|---{PATH_RULE}`)
	for _, pr in profiles do
		for _, zi in opts.zones do
			print(`| {pr.name} | {zi} | {pathSummary(poolCells(total[pr.name], nil, zi))} |`)
		end
	end
	process.exit(0)
end

-- Felt tricks (spec rev 167): every archetype in --zones and every twist in its own zone (when that zone is
-- in --zones; `--twistonly` leaves the archetypes out) x every rarity in --rarities, --runs chases per cell,
-- gear-matched, bot --bot (`--see S`: the bot's view delay). Per trick kind: tricks per chase, gap gain at
-- the trick's end (median, mean, 25th percentile, share at least FELT_MIN), share that ends outside the net,
-- how far the runner got and how long the trick took. Per rarity: the CAT-03-AC3 ratio (time in range x
-- fill rate: 1 = the expected fill, the band is 0.5..1.5), chase time and chases not caught. `--json path`
-- writes every cell for a before/after diff.
-- CAT-05-AC2 (rev 173): flight on the cover field (6 ridges and 2 hazard pools within the leash). Every
-- flight species in its zone at its rarity, per chaser, `runs` chases each with flight on and the same
-- seeds with it off. Gates: every chase caught; no runner stuck 2 s, inside a prop, a ridge or a pool on
-- its feet or outside the zone; every flight keeps CAT-05-AC1's landing and arc rules; the CAT-03-AC3 ratio
-- (time in range x fill rate) median within 1 +/- 0.5 per rarity; the median catch at most 1.25 x the
-- flight-off chase; CAT-03-AC9's loop and orbit limits (as pathsGate); no span crossed more than twice;
-- air 0.9-1.6 s; felt (per species): at least half the chases fly and the median gap gain (the owner's
-- walk round the cover at touch-down less at take-off) is at least 10 studs; fair: the median time from
-- touch-down until the owner has it in range at most 3.5 s, p90 at most 6 s. `feltOnly`: no flight-off
-- runs, felt and fair gates only (--felt --cover, the AC: 200 a cell).
local FLY_BOTS = {
	{ name = "lead", bot = "lead", behind = 0, limits = "close" },
	{ name = "direct", bot = "direct", behind = 0, limits = "direct" },
	{ name = "behind 3", bot = "lead", behind = 3, limits = "slow" },
	{ name = "phone ping", bot = "lead", behind = 0, ping = true, limits = "close" },
}
local function flightSpecies()
	local out = {}
	for _, sp in Pets.list do
		if Archetypes.twistOf(sp.id) == "flight" then
			table.insert(
				out,
				{ id = sp.id, arch = Archetypes.forSpecies(sp), zone = Biomes.byId[sp.biome].index, rarity = sp.rarity }
			)
		end
	end
	table.sort(out, function(a, b)
		return a.zone < b.zone or (a.zone == b.zone and a.id < b.id)
	end)
	return out
end
local LOOP_LIMIT = { close = 2, direct = 2, slow = 4 } -- pathsGate's, by chaser
local LOOPED_MAX = { close = 0.4, direct = 0.4, slow = 0.7 }
local HOME_MAX, OWNER_MAX, EDGE_MAX = 0.5, 2, 0.3
local function flightGate(failures, runs, bots, feltOnly)
	local CATCH_X, FLEW_MIN, GAIN_MIN, REGAIN_MED, REGAIN_P90 = 1.25, 0.5, 10, 3.5, 6
	local species = flightSpecies()
	local zoneCells = {}
	local tot = {
		chases = 0,
		flights = 0,
		badFly = 0,
		stuck = 0,
		inside = 0,
		outside = 0,
		spanMax = 0,
		airs = {},
		decisions = 0,
		whys = {},
		offCell = {},
	}
	print("")
	local mode = if feltOnly then "flight on only" else "flight on / off (same seeds)"
	print(`Flight on the cover field (CAT-05-AC2): {runs} chases per species and chaser, {mode}`)
	print("")
	print(
		"| Species | Zone | Rarity | Chaser | Caught on / off | Median catch on / off (s) | x off | Ratio median | Flights / chase | Chases with a flight | Gain median | Back in range median / p90 (s) |"
	)
	print("|---|---|---|---|---|---|---|---|---|---|---|---|")
	local speciesLines = {}
	local still, closed, enough, retained = {}, {}, 0, 0
	for si, sp in species do
		if opts.focus and opts.focus ~= sp.id then
			continue
		end
		local row = { n = 0, flew = 0, flights = 0, gains = {}, regains = {}, ratio = {} }
		for _, b in bots do
			local saved = { gear = opts.gear, behind = opts.behind }
			opts.gear, opts.behind = nil, b.behind
			local on = { times = {}, caught = 0, n = 0, why = {}, ratio = {}, flights = 0, flew = 0, gains = {}, regains = {} }
			local missed = 0
			local loops = { total = 0, tired = 0, slick = 0, sharp = 0, zig = 0, flight = 0, reversed = 0 }
			local turns = {}
			local off = { times = {}, caught = 0, n = 0 }
			zoneCells[b.name] = zoneCells[b.name] or {}
			local cell = zoneCells[b.name][sp.zone] or newCell()
			zoneCells[b.name][sp.zone] = cell
			for s = 1, runs do
				local seed = 60000 + 1000 * si + s
				local res = chase(seed, sp.arch, sp.zone, sp.rarity, b.bot, { ping = b.ping, twist = "flight", cover = true })
				local m = res.m
				on.n += 1
				tot.chases += 1
				if res.caught then
					on.caught += 1
					table.insert(on.times, res.t)
					table.insert(on.ratio, res.inFor * m.rate)
				else
					table.insert(on.times, math.huge)
					on.why[res.why] = (on.why[res.why] or 0) + 1
				end
				if m.missedWindow and m.flights == 0 then
					missed += 1
				end
				if m.turns then
					for key, step in m.turns do
						local row = turns[key] or { n = 0, peak = 0, sharp = 0, reverse = 0, loops = 0 }
						for _, field in { "n", "sharp", "reverse", "loops" } do
							row[field] += step[field]
						end
						row.peak = math.max(row.peak, step.peak)
						turns[key] = row
					end
				end
				if m.firstLoop then
					local hit = m.firstLoop
					loops.reversed += if hit.reversed then 1 else 0
					loops.total += 1
					loops.tired += if hit.tired then 1 else 0
					loops.slick += if hit.slick then 1 else 0
					loops.sharp += if hit.sharp then 1 else 0
					loops.zig += if hit.action == "zig" then 1 else 0
					loops.flight += if hit.action == "fly" then 1 else 0
				end
				on.flights += m.flights
				on.flew += if m.flights > 0 then 1 else 0
				if m.approach then
					for _, path in m.approach do
						table.insert(still, path.still)
						table.insert(closed, path.closed)
						if path.still >= GAIN_MIN then
							enough += 1
							if path.gain >= GAIN_MIN then
								retained += 1
							end
						end
					end
				end
				for _, g in m.gains do
					table.insert(on.gains, g)
				end
				for _, g in m.regains do
					table.insert(on.regains, g)
				end
				for _, a in m.airs do
					table.insert(tot.airs, a)
				end
				tot.flights += m.flights
				tot.decisions += m.decisions
				for k, v in m.whys do
					tot.whys[k] = (tot.whys[k] or 0) + v
				end
				tot.badFly += m.badFly
				tot.stuck += m.stuck
				tot.inside += m.inside
				tot.outside += m.outside
				tot.spanMax = math.max(tot.spanMax, m.spanMax)
				addCell(cell, m, res)
				if not feltOnly then
					local base = chase(
						seed,
						sp.arch,
						sp.zone,
						sp.rarity,
						b.bot,
						{ ping = b.ping, twist = false, speciesTwist = "flight", cover = true }
					)
					off.n += 1
					if base.caught then
						off.caught += 1
						table.insert(off.times, base.t)
					else
						table.insert(off.times, math.huge)
					end
					tot.stuck += base.m.stuck
					tot.inside += base.m.inside
					tot.outside += base.m.outside
					tot.offCell[b.name] = tot.offCell[b.name] or {}
					local oc = tot.offCell[b.name][sp.zone] or newCell()
					tot.offCell[b.name][sp.zone] = oc
					addCell(oc, base.m, base)
				end
			end
			opts.gear, opts.behind = saved.gear, saved.behind
			local medOn, medOff = pct(on.times, 0.5), pct(off.times, 0.5)
			local x = if medOff and medOff > 0 and medOff < math.huge then medOn / medOff else nil
			print(
				string.format(
					"| %s | %d | %s | %s | %d/%d / %s | %s / %s | %s | %s | %.2f | %.0f %% | %s | %s / %s |",
					sp.id,
					sp.zone,
					sp.rarity,
					b.name,
					on.caught,
					on.n,
					if feltOnly then "-" else `{off.caught}/{off.n}`,
					fmt(medOn),
					if feltOnly then "-" else fmt(medOff),
					if x then string.format("%.2f", x) else "-",
					fmt(pct(on.ratio, 0.5), 2),
					on.flights / on.n,
					100 * on.flew / on.n,
					fmt(pct(on.gains, 0.5)),
					fmt(pct(on.regains, 0.5)),
					fmt(pct(on.regains, 0.9))
				)
			)
			if opts.windows then
				print(`{b.name} | legal flight during retry in {missed}/{on.n - on.flew} grounded chases`)
				print(`{b.name} | first loops {loops.total}/{on.n} | tired {loops.tired} | slick {loops.slick} | turn >90 {loops.sharp} | zig {loops.zig} | fly {loops.flight} | prior or current reversal {loops.reversed}`)
				local stages = {}
				for key in turns do
					table.insert(stages, key)
				end
				table.sort(stages)
				for _, key in stages do
					local row = turns[key]
					print(string.format("  %s: %d turns, max %.1f deg, %d >90, %d >165, %d first loops", key, row.n, row.peak, row.sharp, row.reverse, row.loops))
				end
			end
			local at = `flight {sp.id} zone {sp.zone}, {b.name}`
			if on.caught < on.n then
				local whys = {}
				for k, v in on.why do
					table.insert(whys, `{k} {v}`)
				end
				table.insert(failures, `{at}: {on.n - on.caught} of {on.n} not caught ({table.concat(whys, ", ")})`)
			end
			if not feltOnly then
				if off.caught < off.n then
					table.insert(failures, `{at}, flight off: {off.n - off.caught} of {off.n} not caught`)
				end
				if not (x and x <= CATCH_X) then
					table.insert(
						failures,
						string.format("%s: median catch %s s, %s x flight off's %s s (limit %.2f)", at, fmt(medOn), if x then string.format("%.2f", x) else "-", fmt(medOff), CATCH_X)
					)
				end
			end
			row.n += on.n
			row.flew += on.flew
			row.flights += on.flights
			for _, k in { "gains", "regains", "ratio" } do
				for _, v in on[k] do
					table.insert(row[k], v)
				end
			end
		end
		local ratioMed = pct(row.ratio, 0.5)
		local flewShare = row.flew / math.max(row.n, 1)
		local gainMed, regMed, regP90 = pct(row.gains, 0.5), pct(row.regains, 0.5), pct(row.regains, 0.9)
		table.insert(
			speciesLines,
			string.format(
				"| %s | %d | %s | %d | %.2f | %.2f %% | %s | %s / %s |",
				sp.id,
				sp.zone,
				sp.rarity,
				row.n,
				row.flights / math.max(row.n, 1),
				100 * flewShare,
				fmt(gainMed, 3),
				fmt(regMed),
				fmt(regP90)
			)
		)
		local at = `flight {sp.id} ({sp.rarity}, zone {sp.zone})`
		if not feltOnly and not (ratioMed and ratioMed >= 0.5 and ratioMed <= 1.5) then
			table.insert(failures, `{at}: CAT-03-AC3 ratio median {fmt(ratioMed, 2)} outside 1 +/- 0.5`)
		end
		if flewShare < FLEW_MIN then
			table.insert(failures, string.format("%s: %d/%d chases fly (at least %.0f %%)", at, row.flew, row.n, 100 * FLEW_MIN))
		end
		if not (gainMed and gainMed >= GAIN_MIN) then
			table.insert(failures, `{at}: median gap gain {gainMed or "-"} studs (at least {GAIN_MIN})`)
		end
		if not (regMed and regMed <= REGAIN_MED and regP90 <= REGAIN_P90) then
			table.insert(failures, `{at}: back in range {fmt(regMed)} s median, {fmt(regP90)} s p90 (at most {REGAIN_MED} / {REGAIN_P90})`)
		end
	end
	print("")
	print("Per species, chasers pooled: felt and fair")
	print("")
	print("| Species | Zone | Rarity | Chases | Flights / chase | Chases with a flight | Gain median (studs) | Back in range median / p90 (s) |")
	print("|---|---|---|---|---|---|---|---|")
	for _, l in speciesLines do
		print(l)
	end
	if not feltOnly then
		-- CAT-03-AC9 with flight on the cover field: per chaser and zone, the species pooled
		print("")
		print("| Chaser | Zone | Chases | Loops / min | Chases with a loop | Block orbits / min | Owner orbits / min | At the edge | Flight off: loops / min, with a loop, block / owner orbits |")
		print("|---|---|---|---|---|---|---|---|---|")
		for _, b in bots do
			for zi = 1, #EconomyData.zones do
				local c = zoneCells[b.name] and zoneCells[b.name][zi]
				if c then
					local lpm, homes, owners = perMin(c, "loops"), perMin(c, "homeLoops"), perMin(c, "ownerLoops")
					local looped = c.looped / math.max(c.n, 1)
					local edge = c.edge / math.max(c.ticks, 1)
					local oc = tot.offCell[b.name] and tot.offCell[b.name][zi] or newCell()
					print(
						string.format(
							"| %s | %d | %d | %.2f | %.0f %% | %.2f | %.2f | %.0f %% | %.2f, %.0f %%, %.2f / %.2f |",
							b.name,
							zi,
							c.n,
							lpm,
							100 * looped,
							homes,
							owners,
							100 * edge,
							perMin(oc, "loops"),
							100 * oc.looped / math.max(oc.n, 1),
							perMin(oc, "homeLoops"),
							perMin(oc, "ownerLoops")
						)
					)
					local at = `flight paths {b.name} zone {zi}`
					if lpm > LOOP_LIMIT[b.limits] then
						table.insert(failures, string.format("%s: %.2f loops / min above %d", at, lpm, LOOP_LIMIT[b.limits]))
					end
					if looped > LOOPED_MAX[b.limits] then
						table.insert(failures, string.format("%s: %.0f %% of chases loop", at, 100 * looped))
					end
					if homes > HOME_MAX then
						table.insert(failures, string.format("%s: %.2f block orbits / min", at, homes))
					end
					if owners > OWNER_MAX then
						table.insert(failures, string.format("%s: %.2f owner orbits / min", at, owners))
					end
					if edge > EDGE_MAX then
						table.insert(failures, string.format("%s: %.0f %% at the edge", at, 100 * edge))
					end
				end
			end
		end
	end
	local airMin, airMax = pct(tot.airs, 0), pct(tot.airs, 1)
	local whys = {}
	for k, v in tot.whys do
		table.insert(whys, { k, v })
	end
	table.sort(whys, function(a, b)
		return a[2] > b[2]
	end)
	local parts = {}
	for _, w in whys do
		table.insert(parts, string.format("%s %.0f %%", w[1], 100 * w[2] / math.max(tot.decisions, 1)))
	end
	print("")
	print(`Flight decisions: {tot.decisions} ({fmt(tot.decisions / math.max(tot.chases, 1), 1)} a chase); decisions with a line giving: {table.concat(parts, ", ")}`)
	print("")
	print(
		string.format(
			"Flight runners over %d chases: %d flights, %d landing or arc faults, most crossings of one span %d, air %s-%s s, %d stuck, %d ticks inside, %d outside",
			tot.chases,
			tot.flights,
			tot.badFly,
			tot.spanMax,
			fmt(airMin, 2),
			fmt(airMax, 2),
			tot.stuck,
			tot.inside,
			tot.outside
		)
	)
	for _, k in { "badFly", "stuck", "inside", "outside" } do
		if tot[k] > 0 then
			table.insert(failures, `flight runners: {k} {tot[k]}`)
		end
	end
	if tot.spanMax > 2 then
		table.insert(failures, `flight: a span crossed {tot.spanMax} times in one chase (at most 2)`)
	end
	if #still > 0 then
		print(string.format(
			"Landing paths | %d/%d measured | median gain with owner still %s | median closed in air %s | %d reach %d studs stationary | %d of those retain it",
			#still, tot.flights, fmt(pct(still, 0.5), 2), fmt(pct(closed, 0.5), 2), enough, GAIN_MIN, retained
		))
	end
	if tot.flights == 0 then
		table.insert(failures, "flight: no flight at all")
	elseif airMin < CatchLogic.FLY_AIR_MIN - 1e-6 or airMax > CatchLogic.FLY_AIR_MAX + 1e-6 then
		table.insert(failures, `flight: air {fmt(airMin, 2)}-{fmt(airMax, 2)} s outside 0.9-1.6`)
	end
end

local function stunGate(failures, runs)
	local paths = {}
	local bots = table.clone(FLY_BOTS)
	table.insert(bots, { name = "dodge", bot = "lead", behind = 0, dodge = true })
	table.insert(bots, { name = "dodge phone", bot = "lead", behind = 0, ping = true, dodge = true })
	print("| Stun species | Chaser | Caught on/off | Hit/strikes | Gain | Median on/off s | Fill |")
	print("|---|---|---|---|---|---|---|")
	local savedBehind = opts.behind
	for _, sp in Pets.list do
		if Archetypes.twistOf(sp.id) ~= "stun" or (opts.focus and opts.focus ~= sp.id) then
			continue
		end
		local zone = Biomes.byId[sp.biome].index
		local arch = Archetypes.forSpecies(sp)
		for _, bot in bots do
			opts.behind = bot.behind
			local times, bases, gains, fills = {}, {}, {}, {}
			local caught, caughtOff, hits, strikes = 0, 0, 0, 0
			local timing = { pre = 0, tell = 0, postTell = 0, later = 0, sharp = 0, tired = 0, off = 0, first = 0 }
			local key = "stun paths " .. bot.name .. " zone " .. zone
			paths[key] = paths[key] or { cell = newCell(), limits = bot.limits or "close" }
			for i = 1, runs do
				local seed = 19000 + 1000 * zone + i
				local on =
					chase(seed, arch, zone, sp.rarity, bot.bot, { twist = "stun", ping = bot.ping, dodge = bot.dodge })
				local off = chase(
					seed,
					arch,
					zone,
					sp.rarity,
					bot.bot,
					{ twist = false, speciesTwist = "stun", ping = bot.ping }
				)
				if on.caught then
					caught += 1
					table.insert(times, on.t)
					table.insert(fills, on.inFor * on.m.rate)
				end
				if off.caught then
					caughtOff += 1
					table.insert(bases, off.t)
				end
				addCell(paths[key].cell, on.m, on)
				if opts.windows then
					timing.off += if off.m.loops > 0 then 1 else 0
					local loop = on.m.firstLoop
					if loop then
						local t = loop.sinceTell
						local stage = if t < 0 then "pre"
							elseif t < StunLogic.TELL - 1e-6 then "tell"
							elseif t < StunLogic.TELL + 1 - 1e-6 then "postTell"
							else "later"
						timing[stage] += 1
						timing.first += 1
						timing.sharp += if loop.sharp then 1 else 0
						timing.tired += if loop.tired then 1 else 0
					end
				end
				if on.m.stunGap < StunLogic.IMMUNITY - 1e-6 then
					table.insert(failures, sp.id .. ": stuns less than six seconds apart")
				end
				hits += on.m.stunHits
				strikes += on.m.stunStrikes
				for _, gain in on.m.stunGains do
					table.insert(gains, gain)
				end
				if on.m.stunHits > StunLogic.HITS_MAX or on.m.stunTime > 3 or on.m.stunTells > StunLogic.TELLS_MAX then
					table.insert(failures, sp.id .. ": exceeded a stun cap")
				end
			end
			local median, base, gain, fill = pct(times, 0.5), pct(bases, 0.5), pct(gains, 0.5), pct(fills, 0.5)
			print(
				string.format(
					"| %s | %s | %d/%d | %d/%d | %s | %s / %s | %s |",
					sp.id,
					bot.name,
					caught,
					caughtOff,
					hits,
					strikes,
					fmt(gain),
					fmt(median),
					fmt(base),
					fmt(fill, 2)
				)
			)
			if opts.windows then
				assert(timing.first == timing.pre + timing.tell + timing.postTell + timing.later, "unclassified first loop")
				print(string.format(
					"First loops | %s | %d/%d vs off %d | pre %d, tell %d, post-tell 1s %d, later %d | sharp %d | tired %d",
					bot.name, timing.first, runs, timing.off, timing.pre, timing.tell, timing.postTell, timing.later, timing.sharp, timing.tired
				))
			end
			local ratio = if strikes > 0 then hits / strikes else nil
			local failure = bot.name .. " " .. sp.id
			if
				caught < runs
				or caughtOff < runs
				or not fill
				or math.abs(fill - 1) > 0.5
				or not median
				or not base
				or median > base * (if bot.dodge then 1.1 else 1.3)
			then
				table.insert(failures, failure .. ": catch fairness")
			end
			if not ratio or (if bot.dodge then ratio > 0.05 else ratio < 0.80 or not gain or gain < 8) then
				table.insert(failures, failure .. ": stun feel")
			end
		end
	end
	assert(next(paths), "no stun species selected")
	for label, row in paths do
		local c = row.cell
		if
			perMin(c, "loops") > LOOP_LIMIT[row.limits]
			or c.looped / math.max(1, c.n) > LOOPED_MAX[row.limits]
			or perMin(c, "homeLoops") > HOME_MAX
			or perMin(c, "ownerLoops") > OWNER_MAX
			or c.edge / math.max(1, c.ticks) > EDGE_MAX
			or c.stuck + c.inside > 0
		then
			table.insert(
				failures,
				string.format(
					"%s: %.2f loops/min, %.1f%% looped, %.2f/%.2f orbits/min, %.1f%% edge, %d stuck/inside",
					label,
					perMin(c, "loops"),
					100 * c.looped / c.n,
					perMin(c, "homeLoops"),
					perMin(c, "ownerLoops"),
					100 * c.edge / c.ticks,
					c.stuck + c.inside
				)
			)
		end
	end
	opts.behind = savedBehind
end

if opts.encounters then
	local runs = if opts.explicitRuns then opts.runs else 10
	assert(runs >= 1 and runs % 1 == 0 and #opts.encounters > 0, "pass species ids and a positive integer run count")
	local rows = 0
	print("species,style,runs,caught,deaths,escape,medianSec,warnings,contacts,flights,stuns,loops,stuck")
	for id in string.gmatch(opts.encounters, "[^,]+") do
		local sp = assert(Pets.byId[id], "unknown species " .. id)
		local style = assert(Archetypes.forSpecies(sp))
		local zi, twist = Biomes.byId[sp.biome].index, Archetypes.twistOf(id)
		for _, dodge in { false, true } do
			local totals = { rushes = 0, contacts = 0, flights = 0, stunHits = 0, loops = 0, stuck = 0 }
			local times, dead = {}, 0
			for n = 1, runs do
				local res = chase(1000 * zi + n, style, zi, sp.rarity, opts.bot, {
					species = id,
					size = opts.size or 1,
					twist = twist or false,
					cover = twist == "flight",
					dodge = dodge,
					ping = opts.ping,
				})
				for key in totals do
					totals[key] += res.m[key]
				end
				if res.caught then
					table.insert(times, res.t)
				elseif res.why == "death" then
					dead += 1
				end
			end
			rows += 1
			print(
				table.concat(
					{
						id,
						if dodge then "dodge" else "pursue",
						runs,
						#times,
						dead,
						runs - #times - dead,
						if #times > 0 then string.format("%.2f", pct(times, 0.5)) else "-",
						totals.rushes,
						totals.contacts,
						totals.flights,
						totals.stunHits,
						totals.loops,
						totals.stuck,
					},
					","
				)
			)
		end
	end
	assert(rows > 0, "no species selected")
	process.exit(0)
end

if opts.twist == "stun" then
	local failures = {}
	stunGate(failures, if opts.explicitRuns then opts.runs elseif opts.felt then 200 else 30)
	for _, failure in failures do
		print("FAIL " .. failure)
	end
	process.exit(if #failures == 0 then 0 else 1)
end

if opts.cover then
	local failures = {}
	local bots = FLY_BOTS
	if opts.felt and opts.explicitBot then
		bots = {}
		for _, b in FLY_BOTS do
			if b.name == opts.bot then
				table.insert(bots, b)
			end
		end
		assert(#bots == 1, "Expected a flight bot named lead, direct, behind 3 or phone ping")
	end
	flightGate(failures, if opts.explicitRuns then opts.runs elseif opts.felt then 200 else 30, bots, opts.felt == true)
	print("")
	if #failures > 0 then
		print("check FAILED:")
		for _, f in failures do
			print(`- {f}`)
		end
		process.exit(1)
	end
	print(if opts.focus then "diagnostic passed" else "check PASSED")
	process.exit(0)
end

if opts.felt then
	local FELT_MIN = 5 -- studs: the felt floor of a trick's gap gain (owner 2026-12-10; target 5-8)
	local rarities = opts.rarities or { opts.rarity }
	local rows = {}
	for _, zi in opts.zones do
		if not opts.twistonly then
			for _, arch in archetypes do
				table.insert(rows, { name = arch, arch = arch, zone = zi })
			end
		end
	end
	for _, tw in twistList() do
		if table.find(opts.zones, tw.zone) then
			table.insert(rows, { name = `{tw.twist}/{tw.arch}`, arch = tw.arch, zone = tw.zone, twist = tw.twist })
		end
	end
	local out = { bot = opts.bot, see = opts.see or SEE, runs = opts.runs, rows = {} }
	print(
		`Felt tricks: bot {opts.bot} (sees {opts.see or SEE} s late), {opts.runs} chases per cell, gear-matched, rarities {table.concat(
			rarities,
			", "
		)}`
	)
	local feltLines, fairLines, timeLines = {}, {}, {}
	for _, row in rows do
		local kinds = {} -- kind -> { gain, disp, dur, out, felt, sum }
		local perRarity = {}
		local chases, notCaught = 0, 0
		for ri, rarity in rarities do
			local cell = { rarity = rarity, n = 0, caught = 0, why = {}, ratio = {}, time = {}, tricks = 0 }
			for s = 1, opts.runs do
				local seed = 100000 * ri + 1000 * row.zone + s + (if row.twist then 7000 else 0)
				local res = chase(seed, row.arch, row.zone, rarity, opts.bot, { twist = row.twist })
				cell.n += 1
				chases += 1
				if res.caught then
					cell.caught += 1
					table.insert(cell.ratio, res.inFor * res.m.rate)
					table.insert(cell.time, res.t)
				else
					notCaught += 1
					cell.why[res.why] = (cell.why[res.why] or 0) + 1
					table.insert(cell.time, math.huge)
				end
				for _, rec in res.m.felt.done do
					local k = kinds[rec.kind]
					if not k then
						k = { gain = {}, disp = {}, dur = {}, later = {}, out = 0, felt = 0, sum = 0 }
						kinds[rec.kind] = k
					end
					table.insert(k.gain, rec.gain)
					table.insert(k.disp, rec.disp)
					table.insert(k.dur, rec.dur)
					if rec.later then
						table.insert(k.later, rec.later)
					end
					k.sum += rec.gain
					k.out += if rec.out then 1 else 0
					k.felt += if rec.gain >= FELT_MIN then 1 else 0
					cell.tricks += 1
				end
			end
			local inBand = 0
			for _, v in cell.ratio do
				inBand += if v >= 0.5 and v <= 1.5 then 1 else 0
			end
			cell.inBand = inBand
			cell.ratioMed, cell.ratioP90, cell.ratioMax = pct(cell.ratio, 0.5), pct(cell.ratio, 0.9), pct(cell.ratio, 1)
			cell.timeMed = pct(cell.time, 0.5)
			local zg = EconomyData.zones[row.zone].gear
			cell.ringS = 1
				/ CatchLogic.fillRate(rarity, row.arch, zg, zg * (EconomyData.boots.perGear or 1), zg, row.zone)
			table.insert(perRarity, cell)
		end
		local jrow =
			{ name = row.name, zone = row.zone, chases = chases, notCaught = notCaught, kinds = {}, rarities = {} }
		local names = {}
		for kind in kinds do
			table.insert(names, kind)
		end
		table.sort(names)
		if #names == 0 then
			table.insert(
				feltLines,
				string.format("| %d | %s | %d | none | 0 | - | - | - | - | - | - | - | - |", row.zone, row.name, chases)
			)
		end
		for _, kind in names do
			local k = kinds[kind]
			local n = #k.gain
			local j = {
				n = n,
				perChase = n / chases,
				gainMed = pct(k.gain, 0.5),
				gainMean = k.sum / n,
				gainP25 = pct(k.gain, 0.25),
				feltShare = k.felt / n,
				outShare = k.out / n,
				dispMed = pct(k.disp, 0.5),
				durMed = pct(k.dur, 0.5),
				laterMed = pct(k.later, 0.5),
			}
			jrow.kinds[kind] = j
			table.insert(
				feltLines,
				string.format(
					"| %d | %s | %d | %s | %.2f | %.1f | %.1f | %.1f | %.0f %% | %.0f %% | %.1f | %.2f | %s |",
					row.zone,
					row.name,
					chases,
					kind,
					j.perChase,
					j.gainMed,
					j.gainMean,
					j.gainP25,
					100 * j.feltShare,
					100 * j.outShare,
					j.dispMed,
					j.durMed,
					fmt(j.laterMed)
				)
			)
		end
		local fair, times = {}, {}
		for _, cell in perRarity do
			table.insert(jrow.rarities, {
				rarity = cell.rarity,
				n = cell.n,
				caught = cell.caught,
				why = cell.why,
				ratioMed = cell.ratioMed,
				ratioP90 = cell.ratioP90,
				ratioMax = cell.ratioMax,
				inBand = cell.inBand,
				timeMed = if cell.timeMed == math.huge then -1 else cell.timeMed,
				ringS = cell.ringS,
				tricksPerChase = cell.tricks / cell.n,
			})
			table.insert(
				fair,
				string.format(
					"%s/%s%s",
					fmt(cell.ratioMed, 2),
					fmt(cell.ratioP90, 2),
					if cell.caught < cell.n then ` ({cell.n - cell.caught} lost)` else ""
				)
			)
			table.insert(
				times,
				string.format(
					"%s (%s)",
					if cell.timeMed == math.huge then "never" else fmt(cell.timeMed),
					fmt(cell.ringS)
				)
			)
		end
		table.insert(fairLines, `| {row.zone} | {row.name} | {table.concat(fair, " | ")} |`)
		table.insert(timeLines, `| {row.zone} | {row.name} | {table.concat(times, " | ")} |`)
		table.insert(out.rows, jrow)
	end
	print("")
	print(
		`Per trick (all rarities pooled): gain = gap at its end - gap at its start (studs); felt = gain >= {FELT_MIN}`
	)
	print("")
	print(
		"| Zone | Row | Chases | Trick | Per chase | Gain median | Gain mean | Gain p25 | Felt | Ends out of the net | Runner moved (median) | Lasts (s) | Gain 1 s after (median) |"
	)
	print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for _, l in feltLines do
		print(l)
	end
	local head, rule = "", ""
	for _, rarity in rarities do
		head ..= ` {rarity} |`
		rule ..= "---|"
	end
	print("")
	print("CAT-03-AC3 ratio (time in range / expected fill), median/p90 of caught chases; lost = not caught:")
	print("")
	print(`| Zone | Row |{head}`)
	print(`|---|---|{rule}`)
	for _, l in fairLines do
		print(l)
	end
	print("")
	print("Chase time median from the crack, s (expected fill at matched gear, s):")
	print("")
	print(`| Zone | Row |{head}`)
	print(`|---|---|{rule}`)
	for _, l in timeLines do
		print(l)
	end
	if opts.json then
		fs.writeFile(opts.json, serde.encode("json", out))
		print(`wrote {opts.json}`)
	end
	process.exit(0)
end

if opts.speed then
	print(`Net {opts.gear}, Speed {opts.speed}, radius {CatchLogic.netRadius(opts.gear)}`)
end
print(
	`Catch sim: rarity {opts.rarity}, bot {opts.bot}, {opts.runs} chases per cell (seeded), owner gear {if opts.gear
		then opts.gear
		elseif opts.behind > 0 then `zone gear - {opts.behind}`
		else "matched to the zone"}`
)
print("")
print(
	"| Zone | Owner walk | Archetype | Top speed | Caught | Refrozen | Catch median | Catch P90 | In range by (median) | In range for (median) | Slow ticks | Stops | Blocked | Turn deg/s | Tricks/chase |"
)
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
local all = { slow = 0, flee = 0, stops = 0, outside = 0, leash = 0, inside = 0 }
local traces = {}
local zoneRows = {} -- per zone: every archetype's chases pooled (the --check curve)
for _, zi in opts.zones do
	local gear = opts.gear or math.max(0, EconomyData.zones[zi].gear - opts.behind)
	local walk = ownerStats(gear)
	local pool = { times = {}, caught = 0, n = 0, why = {} }
	table.insert(zoneRows, { zone = zi, pool = pool })
	for _, arch in archetypes do
		local times, firsts = {}, {}
		local caught, refrozen = 0, 0
		local slow, flee, stops, blocked, ticks, turn, tricks = 0, 0, 0, 0, 0, 0, 0
		local inFors = {}
		for s = 1, opts.runs do
			local res = chase(1000 * zi + s, arch, zi, opts.rarity, opts.bot, { ping = opts.ping, hold = opts.hold })
			if res.path then
				res.path.caught = res.caught
				res.path.t = res.t
				table.insert(traces, res.path)
			end
			pool.n += 1
			if res.caught then
				caught += 1
				table.insert(times, res.t)
				pool.caught += 1
				table.insert(pool.times, res.t)
			else
				refrozen += 1
				table.insert(times, math.huge)
				table.insert(pool.times, math.huge)
				pool.why[res.why] = (pool.why[res.why] or 0) + 1
			end
			if res.firstIn then
				table.insert(firsts, res.firstIn)
			end
			local m = res.m
			slow += m.slow
			flee += m.flee
			stops += m.stops
			blocked += m.blocked
			ticks += m.ticks
			turn += m.turn
			tricks += m.tricks
			if res.caught then
				table.insert(inFors, res.inFor)
			end
			all.slow += m.slow
			all.flee += m.flee
			all.stops += m.stops
			all.outside += m.outside
			all.inside += m.inside
			all.leash = math.max(all.leash, m.maxLeash)
		end
		local med, p90 = pct(times, 0.5), pct(times, 0.9)
		print(
			string.format(
				"| %d | %.1f | %s | %.1f | %d/%d | %d | %s s | %s s | %s s | %s s | %.1f %% | %d | %.1f %% | %.0f | %.1f |",
				zi,
				walk,
				arch,
				CatchLogic.TUNING[arch].speed * CatchLogic.zoneSpeed(zi, arch, opts.twist),
				caught,
				opts.runs,
				refrozen,
				if med == math.huge then "never" else fmt(med),
				if p90 == math.huge then "never" else fmt(p90),
				fmt(pct(firsts, 0.5)),
				fmt(pct(inFors, 0.5)),
				if flee > 0 then 100 * slow / flee else 0,
				stops,
				if ticks > 0 then 100 * blocked / ticks else 0,
				if ticks > 0 then turn / ticks else 0,
				tricks / opts.runs
			)
		)
	end
end
print("")
print(
	string.format(
		"All: fleeing ticks %d, below 50 %% of top speed %.2f %%, stops (< 1 stud/s) %d, ticks outside the zone %d, inside an obstacle %d, max leash %.2f studs",
		all.flee,
		if all.flee > 0 then 100 * all.slow / all.flee else 0,
		all.stops,
		all.outside,
		all.inside,
		all.leash
	)
)
if opts.trace then
	fs.writeFile(opts.trace, serde.encode("json", traces))
	print(`wrote {#traces} chase paths to {opts.trace}`)
end

-- Zone curve (rev 51): every archetype's chases of a zone pooled, next to the rev 50 median (same
-- harness, gear-matched Common, bot lead, 30 chases per archetype; before the rarity catch times
-- were doubled and the zone multiplier added). Owner after Amber: "in the new zone I don't feel
-- catching got harder time-wise, only that the pets are faster"; then "rebalance the net catch
-- time: double all of them, and add a per-zone multiplier".
local REV50 = { 5.2, 4.5, 4.1, 3.5, 3.0, 2.8, 2.5, 2.1 } -- s, Common, gear-matched, rev 50 rules
local BIRCH_MIN = 1.3 -- the Birch median must be at least this x rev 50's (the ring part doubles)
local CURVE_TOL = 0.15 -- every zone within this of Birch x (1 + zoneTimeStep)^(zone - 1)
local RATIO_TOL = 0.2 -- Rare / Common chase in every zone within this of the Birch ratio
local step = EconomyData.catch.zoneTimeStep or 0
print("")
print(
	`Zone curve (all archetypes pooled, {opts.rarity}), zoneTimeStep {step}, zoneRunUp {EconomyData.catch.zoneRunUp or 0} s:`
)
print("")
print("| Zone | Chases | Caught | Median | P90 | Rev 50 (Common) | Median / rev 50 |")
print("|---|---|---|---|---|---|---|")
for _, row in zoneRows do
	local p = row.pool
	local med = pct(p.times, 0.5)
	local before = REV50[row.zone]
	print(
		string.format(
			"| %d | %d | %d | %s s | %s s | %.1f s | %s |",
			row.zone,
			p.n,
			p.caught,
			if med == math.huge then "never" else fmt(med),
			fmt(pct(p.times, 0.9)),
			before,
			if med == math.huge then "-" else string.format("%.2f", med / before)
		)
	)
end

if opts.check then
	-- The gate runs its own passes over all 8 zones, whatever the table above was asked for.
	local failures = {}
	-- rev 73: every pass also keeps each archetype's (style's) times and the runner checks
	local bad = { stuck = 0, inside = 0, outside = 0, badLand = 0, badArc = 0, vaults = 0, chases = 0 }
	local function chaseInto(p, seed, arch, zi, rarity, bot, prof)
		local res = chase(seed, arch, zi, rarity, bot, prof)
		p.n += 1
		p.byArch[arch] = p.byArch[arch] or {}
		if res.caught then
			p.caught += 1
			table.insert(p.times, res.t)
			table.insert(p.holds, res.inFor)
			table.insert(p.byArch[arch], res.t)
		else
			table.insert(p.times, math.huge)
			table.insert(p.byArch[arch], math.huge)
			p.why[res.why] = (p.why[res.why] or 0) + 1
		end
		bad.chases += 1
		for k in bad do
			if k ~= "chases" then
				bad[k] += res.m[k]
			end
		end
	end
	local function pass(rarity: string, behind: number, bot: string?, prof: any?)
		local saved = { gear = opts.gear, behind = opts.behind }
		opts.gear, opts.behind = nil, behind
		local out = {}
		for zi = 1, #EconomyData.zones do
			local p = { times = {}, holds = {}, caught = 0, n = 0, why = {}, byArch = {} }
			for _, arch in archetypes do
				for s = 1, opts.runs do
					chaseInto(p, 1000 * zi + s, arch, zi, rarity, bot or "lead", prof)
				end
			end
			p.median = pct(p.times, 0.5)
			p.hold = pct(p.holds, 0.5)
			out[zi] = p
		end
		opts.gear, opts.behind = saved.gear, saved.behind
		return out
	end
	local common = pass("common", 0)
	local behind = pass("common", 3)
	local rare = pass("rare", 0)
	local direct = pass("common", 0, "direct")
	local phone = pass("common", 0, "lead", { ping = true })
	print("")
	print("Check (bot lead, every archetype, " .. opts.runs .. " chases each):")
	print("")
	print(
		"| Zone | Common, matched | Birch x 1.10^(k-1) | Rev 50 | Common, 3 levels behind (caught) | Rare, matched | Rare / Common | Rare / Common, time in range |"
	)
	print("|---|---|---|---|---|---|---|---|")
	local first = rare[1].median / common[1].median
	for zi = 1, #EconomyData.zones do
		local c, b, r = common[zi], behind[zi], rare[zi]
		local ratio = if c.median < math.huge and r.median < math.huge then r.median / c.median else nil
		local holdRatio = if c.hold and r.hold then r.hold / c.hold else nil
		local curve = common[1].median * (1 + step) ^ (zi - 1)
		print(
			string.format(
				"| %d | %s s | %.1f s | %.1f s | %s s (%d/%d) | %s s | %s | %s |",
				zi,
				fmt(c.median),
				curve,
				REV50[zi],
				fmt(b.median),
				b.caught,
				b.n,
				fmt(r.median),
				if ratio then string.format("%.2f", ratio) else "-",
				if holdRatio then string.format("%.2f", holdRatio) else "-"
			)
		)
		if not (c.median >= curve * (1 - CURVE_TOL) and c.median <= curve * (1 + CURVE_TOL)) then
			table.insert(
				failures,
				string.format("zone %d: matched median %.1f s outside %.1f s +-15 %%", zi, c.median, curve)
			)
		end
		-- longer than rev 50 in Birch, and longer in every zone than in the one before
		if zi == 1 and not (c.median >= BIRCH_MIN * REV50[1]) then
			table.insert(
				failures,
				string.format(
					"zone 1: matched median %.1f s below %.1f x rev 50's %.1f s",
					c.median,
					BIRCH_MIN,
					REV50[1]
				)
			)
		end
		if zi > 1 and not (c.median > common[zi - 1].median) then
			table.insert(
				failures,
				string.format(
					"zone %d: matched median %.1f s not above zone %d's %.1f s",
					zi,
					c.median,
					zi - 1,
					common[zi - 1].median
				)
			)
		end
		if c.caught < c.n then
			table.insert(
				failures,
				string.format("zone %d: %d of %d matched chases not caught", zi, c.n - c.caught, c.n)
			)
		end
		-- the bot never gives up, so a behind owner must catch every pet (a re-freeze would come from
		-- a player giving up, R19, never from the pet being out of reach)
		if b.caught < b.n then
			local whys = {}
			for k, v in b.why do
				table.insert(whys, `{k} {v}`)
			end
			table.insert(
				failures,
				string.format(
					"zone %d: 3 levels behind, %d of %d not caught (%s)",
					zi,
					b.n - b.caught,
					b.n,
					table.concat(whys, ", ")
				)
			)
		end
		-- rarer pets stay proportionally harder: a Rare chase takes longer than a Common one in every
		-- zone, by about the Birch ratio (within RATIO_TOL). The run-up allowance is the same for every
		-- rarity, so the time-in-range ratio (shown) drifts down while the whole chase keeps its ratio.
		if not (ratio and ratio > 1 and math.abs(ratio / first - 1) <= RATIO_TOL) then
			table.insert(
				failures,
				string.format(
					"zone %d: Rare / Common %s, Birch %.2f (+-20 %%)",
					zi,
					if ratio then string.format("%.2f", ratio) else "-",
					first
				)
			)
		end
	end

	-- Rev 73: escape styles. The twists ride on their species' archetypes, in their species' zones.
	local twistRows = {}
	do
		local seen = {}
		for _, sp in Pets.list do
			local twist = Archetypes.twistOf(sp.id)
			if twist then
				local arch = Archetypes.forSpecies(sp)
				local zi = Biomes.byId[sp.biome].index
				local key = `{twist}/{arch}/{zi}`
				if arch and not seen[key] then
					seen[key] = true
					table.insert(twistRows, { twist = twist, arch = arch, zone = zi })
				end
			end
		end
		table.sort(twistRows, function(a, b)
			return a.twist .. a.arch < b.twist .. b.arch
		end)
	end
	local profiles = {
		{ name = "lead", behind = 0, bot = "lead" },
		{ name = "direct", behind = 0, bot = "direct" },
		{ name = "behind 3", behind = 3, bot = "lead" },
		{ name = "phone ping", behind = 0, bot = "lead", ping = true },
	}
	local twistOut = {}
	for _, row in twistRows do
		for _, pr in profiles do
			local saved = { gear = opts.gear, behind = opts.behind }
			opts.gear, opts.behind = nil, pr.behind
			local p = { times = {}, holds = {}, caught = 0, n = 0, why = {}, byArch = {} }
			for s = 1, opts.runs do
				chaseInto(p, 7000 + 1000 * row.zone + s, row.arch, row.zone, "common", pr.bot, {
					ping = pr.ping,
					twist = row.twist,
				})
			end
			opts.gear, opts.behind = saved.gear, saved.behind
			twistOut[`{row.twist}/{row.arch}/{pr.name}`] = p
			if p.caught < p.n then
				table.insert(
					failures,
					string.format(
						"%s on %s in zone %d, %s: %d of %d not caught",
						row.twist,
						row.arch,
						row.zone,
						pr.name,
						p.n - p.caught,
						p.n
					)
				)
			end
		end
	end
	-- every style, zone and chaser profile catches every pet
	for _, pr in { { "direct", direct }, { "phone ping", phone } } do
		for zi = 1, #EconomyData.zones do
			local p = pr[2][zi]
			if p.caught < p.n then
				table.insert(
					failures,
					string.format("zone %d, %s: %d of %d not caught", zi, pr[1], p.n - p.caught, p.n)
				)
			end
		end
	end
	-- the runners: never stuck, never inside an obstacle on their feet, never out of the zone; every
	-- vault lands clear and clears what it jumps
	print("")
	print(
		string.format(
			"Runners over %d chases: %d vaults, %d landing inside a body's room of an obstacle, %d arcs below an obstacle + %.1f studs, %d stuck (2 s), %d ticks inside an obstacle, %d outside the zone",
			bad.chases,
			bad.vaults,
			bad.badLand,
			bad.badArc,
			CatchLogic.VAULT_CLEAR,
			bad.stuck,
			bad.inside,
			bad.outside
		)
	)
	for _, k in { "badLand", "badArc", "stuck", "inside", "outside" } do
		if bad[k] > 0 then
			table.insert(failures, string.format("runners: %s %d", k, bad[k]))
		end
	end
	if bad.vaults == 0 then
		table.insert(failures, "runners: no Vaulter ever vaulted")
	end

	-- Per style: median catch time (s, Common, every zone), rev 73 next to the rev 72 archetypes (OLD:
	-- the same harness and seeds, 30 runs per cell, captured before the change). Jumper is now the
	-- Vaulter, Trickster the Zigzagger, Phantom the Blinker.
	local OLD = {
		lead = {
			runner = { 6.7, 7.0, 7.8, 8.4, 9.0, 9.9, 10.8, 11.5 },
			jumper = { 6.6, 6.8, 7.7, 8.3, 9.1, 9.9, 10.8, 11.5 },
			heavy = { 7.0, 7.8, 9.1, 9.8, 11.0, 12.2, 13.4, 14.6 },
			trickster = { 6.6, 7.3, 8.0, 8.6, 9.4, 10.3, 11.2, 12.0 },
			flyer = { 6.8, 7.5, 8.2, 9.0, 9.6, 10.6, 11.4, 12.3 },
			phantom = { 8.7, 9.7, 10.7, 12.4, 13.2, 14.2, 16.3, 17.3 },
		},
		direct = {
			runner = { 6.5, 7.0, 7.8, 8.2, 8.9, 9.9, 10.8, 11.5 },
			jumper = { 6.6, 6.8, 7.7, 8.2, 9.0, 9.8, 10.6, 11.5 },
			heavy = { 7.0, 7.8, 9.1, 9.8, 11.0, 12.2, 13.4, 14.6 },
			trickster = { 6.5, 7.2, 8.0, 8.5, 9.4, 10.3, 11.2, 12.0 },
			flyer = { 6.7, 7.2, 8.2, 8.8, 9.6, 10.5, 11.4, 12.3 },
			phantom = { 8.7, 9.7, 10.7, 12.4, 13.2, 14.1, 16.3, 17.3 },
		},
		["behind 3"] = {
			runner = { 6.7, 11.6, 13.0, 14.3, 15.7, 17.2, 18.9, 20.6 },
			jumper = { 6.6, 11.5, 12.9, 14.1, 15.8, 17.3, 18.9, 20.7 },
			heavy = { 7.0, 14.5, 16.5, 18.1, 20.0, 22.2, 24.3, 26.7 },
			trickster = { 6.6, 12.2, 13.6, 14.9, 16.4, 18.1, 19.9, 21.5 },
			flyer = { 6.8, 12.5, 14.0, 15.5, 16.9, 18.6, 20.4, 22.2 },
			phantom = { 8.7, 16.8, 18.6, 21.5, 24.5, 26.1, 29.1, 32.1 },
		},
	}
	for _, pr in profiles do
		local out = if pr.name == "lead"
			then common
			elseif pr.name == "direct" then direct
			elseif pr.name == "behind 3" then behind
			else phone
		local old = OLD[pr.name]
		print("")
		print(`Per style, {pr.name}: median catch s, rev 73 (rev 72)`)
		print("")
		print("| Style (archetype) | Z1 | Z2 | Z3 | Z4 | Z5 | Z6 | Z7 | Z8 |")
		print("|---|---|---|---|---|---|---|---|---|")
		for _, arch in archetypes do
			local cells = {}
			for zi = 1, #EconomyData.zones do
				local med = pct(out[zi].byArch[arch] or {}, 0.5)
				local was = old and old[arch] and old[arch][zi]
				local now = if med == nil then "-" elseif med == math.huge then "never" else fmt(med)
				table.insert(cells, if was then `{now} ({fmt(was)})` else now)
			end
			print(`| {Archetypes.byId[arch].name} ({Archetypes.byId[arch].style}) | {table.concat(cells, " | ")} |`)
		end
	end
	print("")
	print("Twists in their zones: median catch s (caught / chases)")
	print("")
	print("| Twist on | Zone | Lead | Direct | Behind 3 | Phone ping |")
	print("|---|---|---|---|---|---|")
	for _, row in twistRows do
		local cells = {}
		for _, pr in profiles do
			local p = twistOut[`{row.twist}/{row.arch}/{pr.name}`]
			table.insert(cells, `{fmt(pct(p.times, 0.5))} ({p.caught}/{p.n})`)
		end
		print(`| {row.twist} on {Archetypes.byId[row.arch].name} | {row.zone} | {table.concat(cells, " | ")} |`)
	end

	flightGate(failures, 30, FLY_BOTS, false) -- CAT-05-AC2: 30 chases per bot
	stunGate(failures, 30) -- CAT-06-AC2
	pathsGate(failures)
	print("")
	if #failures > 0 then
		print("check FAILED:")
		for _, f in failures do
			print(`- {f}`)
		end
		process.exit(1)
	end
	print("check PASSED")
end
