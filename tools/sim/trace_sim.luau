--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Offline thaw simulation (GAME_SPEC R3, R4, R14; spec rev 69, docs/notes/TRACE-REWORK.md). Drives the
-- game's own melt (Logic/TraceLogic) on real block layouts (IceLogic.thaw: the layout with Lune's
-- Random, so layouts differ from Studio's) with scripted beam samples, as BeamController sends them and
-- Systems/Ice replays them.
--
--   lune run tools/sim/trace_sim.luau                  gates and times, 300 blocks per cell
--   lune run tools/sim/trace_sim.luau --check          exit 1 unless every gate below holds
--   lune run tools/sim/trace_sim.luau --blocks 100 --only chaos
--   lune run tools/sim/trace_sim.luau --times          only the time tables
--   lune run tools/sim/trace_sim.luau --layouts        the line doubling per class and rarity (zones 1 and 8)
--   lune run tools/sim/trace_sim.luau --styles         ZON-02-AC1: drawn seam styles, 2000 layouts per zone and class
--   lune run tools/sim/trace_sim.luau --only ice07     ICE-07-AC1: each class's time at full-speed heat (gate)
--   lune run tools/sim/trace_sim.luau --only shapes    rev 161: ICE-07 times per crack set and shape kind (gate)
--                                                      (ice07 and shapes write tools/sim/out/thaw_effort.json: hand / class time)
--   lune run tools/sim/trace_sim.luau --only flow      the end-to-end flow matrix only
--   lune run tools/sim/trace_sim.luau --only pipe      rev 124: client bar vs server meter (gate)
--   lune run tools/sim/trace_sim.luau --only refreeze  rev 139: re-frozen blocks' times vs their window (gate)
--   --warmup S --hold S --drain R                      try other warm-up settings (Config/Trace) for a run
--   --grace S                                          another burst grace (Config/Trace BURST_GRACE)
--   --slip S --instant S --instantspeed U --minpx P --thick T   rev 105 settings (Config/Trace)
--   --only pass --passfactors                          the player pass, and each of its factors alone
--   --only pass --passheat                             separate cold returns from partial heat on release
--
-- Fair fights: blocks from every zone, class and rarity its pool holds, the heater P = 1..3 x the
-- full-speed heat (rev 90: IceLogic.fullHeat, the needed heat before rev 90; P draws uniformly), at
-- three speed levels:
--   plain   Beam 0, no pass, no boost (speed 1, width 1)
--   boosts  Beam 20, Wide Beam, Double Heat and Heat Rush (speed 4, width 1 / (1.8 x 1.4))
--   cap     the R14 speed cap (40) with Beam 20, Wide Beam and the rev 69 synergy kit
-- Honest players (must melt out every block): mouse (60 fps, 80 px per unit, traces at up to 320 px/s
-- and jumps to the next line at 700 px/s, 2 px jitter), touch (60 fps, 30 px per unit, 200 px/s, 3 px
-- jitter, lifts between lines), lowfps (mouse at 12 fps), lift (mouse lifting 0.3 s every 0.8 s). They
-- watch the melt: the spot's trailing edge on the first open part of the line, as fast as it melts;
-- the next line after 0.2 s, the next layer after 0.4 s. wobble: the mouse with 6 px of jitter.
-- slip (rev 105, owner 2026-12-05 "it sometimes does not register hits"): the mouse slipping off the
-- line every 0.35 s for 0.12 s, 12 px outside the drawn edge (past the contact) to either side; it must
-- melt out every block (the slip grace, Config/Trace SLIP_GRACE; `--slip 0` shows it without). A slip
-- onto a neighbouring open line still starts that line's warm-up (the warm-up belongs to one line).
-- Swiping players (Codex thaw audit 2026-12-04 #1; must melt out every block within 300 s): swipe (a
-- mouse sweeping the line back and forth at 400 px/s, overshooting each end by 15 px) and flick (touch,
-- 200 px/s end to end, the finger lifted for 0.15 s between passes).
-- Flow (owner 2026-12-04): rarity x class, the client's melt and the server's replay with its argument
-- checks, re-syncs and reservation timeout; every block cracks, no timeout, no refused report, every
-- line starts whole (see "End-to-end flow" below).
-- Steady single pass (Studio QA 2026-12-05; see "Steady single pass" below): one pass per line at 0.9 x
-- the closing pace (at most a deliberate hand's pace), no wait at the ends: from Legendary to Divine it
-- opens every line, both ends included; at every rarity a pass that lasts the warm-up opens its line.
-- Player pass (TRC-02 Studio gate 2026-12-05; see "Player pass" below): one real hand's pass per line
-- (speed swings, frame jitter, rounded bends, wander across the line, whole px) at 1.0 x the closing
-- pace opens the lines and leaves no slivers; at 1.2 x the gaps stay.
-- Abuse (gates: the melt limits named):
--   chaos     random strokes over the face (2-7 u/s, a new direction every 0.1-0.4 s), up to 120 s, at
--             the server's widest contact (a forged report's contact is clamped to it) and at an honest
--             desktop (105 px per unit) and phone (34) view: the median time to melt a block out is at
--             least CHAOS_RATIO x the honest mouse's (touch's on the phone). Rev 105: the cracks are about
--             twice as wide and weak layers are instant, so rev 69's "< 1 % in 30 s" no longer holds
--             (docs/notes/CRACKS-WIDE.md); rev 106's overheat answers scribbling.
--   beside    the beam held still 5 / 10 px outside a line's hit corridor, 30 s: melts nothing
--   ahead     the beam held still on a line ahead of the melted part, 30 s: melts only its spot
--   offset    an honest trace shifted 5 / 10 / 20 / 40 px outside the hit corridor: < 1 % melted out
--             in 30 s (it still melts where the shifted path happens to run over another line). Rev 105:
--             5 px is gated on blocks without an instant layer (on an instant layer the hand's jitter
--             dips into the corridor and opens the spot it touches). Rev 115 (thin lines, THICK of the
--             face): the corridor is at least HIT_PX wide, so it reaches up to (HIT_PX - drawn) / 2 past
--             the thin drawn edge on purpose (owner: easy to hit); both gates measure from the corridor's
--             edge (rev 105 measured from the drawn edge, then 2 px inside the corridor's).
-- Times (information; the owner's targets, rev 69): a zone 8 player with the top heater and Beam 20,
-- with and without the matching synergies (Config/Modifiers kit), per rarity and class, mouse; the
-- rarest Core with the kit is a gate (Codex full audit row 15; rev 136: 135 s +- 15 %, the owner's times table in
-- docs/notes/ECONOMY-PASS-136.md replaces rev 69's "top ~45 s").
-- Units: face units (the face spans 4) for the layout, screen-consistent units (TraceLogic.faceScale)
-- for speeds and distances.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")

local Vector2 = roblox.Vector2
local Shared = env.game:GetService("ReplicatedStorage").Shared
local IceLogic = env.require(Shared.Logic.IceLogic)
local TraceLogic = env.require(Shared.Logic.TraceLogic)
local SideCracks = env.require(Shared.Logic.SideCracks)
local ThawAssist = env.require(Shared.Logic.ThawAssist)
local EconomyLogic = env.require(Shared.Logic.EconomyLogic)
local IceClasses = env.require(Shared.Config.IceClasses)
local SeamShapes = env.require(Shared.Logic.SeamShapes)
local Rarities = env.require(Shared.Config.Rarities)
local Biomes = env.require(Shared.Config.Biomes)
local Trace = env.require(Shared.Config.Trace)
local EconomyData = env.require(Shared.Config.EconomyData)
local Economy = env.require(Shared.Config.Economy)
local Random = env.Random

local args = process.args
local function opt(name: string, default: any): any
	for i, a in args do
		if a == "--" .. name and args[i + 1] then
			return tonumber(args[i + 1]) or args[i + 1]
		end
	end
	return default
end
local function flag(name: string): boolean
	return table.find(args, "--" .. name) ~= nil
end
local BLOCKS = opt("blocks", 300)
local CHECK = flag("check")
local ONLY = opt("only", nil)
local TIMES_ONLY = flag("times")
local SEED = opt("seed", 69)
-- tuning: the contact warm-up numbers (Config/Trace) for this run only (CHAOS_RATIO below)
Trace.WARMUP = opt("warmup", Trace.WARMUP)
Trace.WARM_HOLD = opt("hold", Trace.WARM_HOLD)
Trace.WARM_DRAIN = opt("drain", Trace.WARM_DRAIN)
Trace.BURST_GRACE = opt("grace", Trace.BURST_GRACE)
-- rev 105: the slip grace, the instant-segment limit and speed, and the drawn line (Config/Trace)
Trace.SLIP_GRACE = opt("slip", Trace.SLIP_GRACE)
Trace.INSTANT_SECONDS = opt("instant", Trace.INSTANT_SECONDS)
Trace.INSTANT_SPEED = opt("instantspeed", Trace.INSTANT_SPEED)
Trace.MIN_PX = opt("minpx", Trace.MIN_PX)
Trace.THICK = opt("thick", Trace.THICK)
-- rev 105: scribbling (chaos) melts a block out no faster than this many times the honest hand's time
local CHAOS_RATIO = 5
-- rev 105: a hand that slips off the line now and then (style slip) takes at most this many times the
-- steady mouse's median
local SLIP_RATIO = 1.5

-- --layouts: the doubling per class and rarity (owner rev 69: "twice as many lines IN ALL CASES"): the
-- rev 68 count (the class range, at most floor(seam length / 1.5), rev 33), the rev 69 count and
-- layers, and how the MIN_SEAM and face limits are met (seams lifted to MIN_SEAM; layers added
-- because a face holds at most FACE_SEAMS seams or FACE_LENGTH of line), over 200 seeds per cell.
if flag("layouts") then
	for _, zone in { Biomes.list[1], Biomes.list[#Biomes.list] } do
		print(string.format("== layouts: %s (zone seams +%d)", zone.id, zone.rules.trace.seams))
		print("  rarity       class   rev68  rev69   layers  lifted  extra layers")
		for _, r in Rarities.list do
			for _, cls in IceClasses.list do
				if (cls.weights[r.tier] or 0) > 0 then
					local cap = math.max(1, math.floor(r.seam / 1.5 + 1e-9))
					local o1, o2 = math.min(cls.seams[1], cap), math.min(cls.seams[2], cap)
					local nLo, nHi, lLo, lHi, lifted, seams, extra = math.huge, 0, math.huge, 0, 0, 0, 0
					-- seeds from one stream (a small seed's first xorshift draws are near 0)
					local seeds = Random.new(SEED * 101 + r.tier * 11 + cls.order)
					for _ = 1, 200 do
						local rng = Random.new(seeds:NextInteger(1, 2 ^ 31 - 1))
						local counts, lengths = IceLogic.shape(rng, r.id, cls.id, zone.id)
						local n = #lengths
						nLo, nHi = math.min(nLo, n), math.max(nHi, n)
						lLo, lHi = math.min(lLo, #counts), math.max(lHi, #counts)
						for _, len in lengths do
							seams += 1
							if len <= Trace.MIN_SEAM + 1e-9 then
								lifted += 1
							end
						end
						if #counts > math.min(n, Trace.RARITY_LAYERS[r.tier]) then
							extra += 1
						end
					end
					print(
						string.format(
							"  %-12s %-7s %d-%d    %2d-%-2d   %d-%d     %3.0f%%    %3.0f%%",
							r.id,
							cls.id,
							o1,
							o2,
							nLo,
							nHi,
							lLo,
							lHi,
							100 * lifted / seams,
							100 * extra / 200
						)
					)
				end
			end
		end
	end
	process.exit(0)
end

-- --styles (ZON-02-AC1, R27): 2000 layouts per zone and class (rarity by the class weights): the styles
-- the seams were drawn in (IceLogic.styleOf) are the zone's only; rings that formed and the ring draws
-- that became arcs. Exit 1 on a style outside the zone's list.
if flag("styles") then
	local per = opt("per", 2000)
	local bad = 0
	local unlocked = { circle = true, oval = true, square = true, star = true, parasol = true }
	local allSets = {}
	for _, zone in Biomes.list do
		local allowed = zone.rules.trace.styles
		for _, row in Trace.SHAPE_UNLOCKS do
			if row.zone == zone.id then
				for _, kind in row.kinds do
					unlocked[kind] = true
				end
			end
		end
		local counts, layouts = {}, 0
		local sets = {}
		for _, cls in IceClasses.list do
			local rng = Random.new(SEED * 977 + zone.index * 31 + cls.order)
			for _ = 1, per do
				local ok, roll = pcall(IceLogic.rollClass, zone.id, cls.id, rng)
				if not ok then
					break
				end
				layouts += 1
				local layout = IceLogic.layout(roll.rarity, rng:NextInteger(1, 2 ^ 30), cls.id, zone.id)
				-- rev 161d: each layer's crack set and, for a shape set, its (first) kind
				for _, layer in layout do
					local reg = IceLogic.regimeOf(layer)
					local key = reg .. (if reg ~= "lines" then ":" .. (IceLogic.styleOf(layer[1]) or "?") else "")
					if key ~= reg then
						sets[key] = (sets[key] or 0) + 1
					end
					sets[reg] = (sets[reg] or 0) + 1
				end
				for _, seam in IceLogic.flat(layout) do
					local st = IceLogic.styleOf(seam) or "?"
					counts[st] = (counts[st] or 0) + 1
					-- Shape unlocks are cumulative in biome order.
					if (seam.shape and not unlocked[st]) or (not seam.shape and not table.find(allowed, st)) then
						bad += 1
					end
				end
			end
		end
		local parts = {}
		for _, st in IceLogic.SEAM_STYLES do
			table.insert(parts, string.format("%s %d", st, counts[st] or 0))
		end
		for _, st in IceLogic.SHAPE_KINDS do
			table.insert(parts, string.format("%s %d", st, counts[st] or 0))
		end
		print(
			string.format(
				"  %-8s %5d layouts  allowed %-32s drawn: %s",
				zone.id,
				layouts,
				table.concat(allowed, ","),
				table.concat(parts, ", ")
			)
		)
		-- rev 161d: the kinds of the cluster and big layers (shares of that set's layers)
		for _, reg in { "cluster", "big" } do
			local shares = {}
			for _, kind in IceLogic.SHAPE_KINDS do
				table.insert(
					shares,
					string.format("%s %.0f %%", kind, 100 * (sets[reg .. ":" .. kind] or 0) / math.max(1, sets[reg] or 0))
				)
			end
			print(string.format("  %-8s %-7s layers %5d: %s", "", reg, sets[reg] or 0, table.concat(shares, ", ")))
		end
		for _, reg in { "cluster", "big" } do
			for _, kind in IceLogic.SHAPE_KINDS do
				allSets[reg .. ":" .. kind] = (allSets[reg .. ":" .. kind] or 0) + (sets[reg .. ":" .. kind] or 0)
			end
			allSets[reg] = (allSets[reg] or 0) + (sets[reg] or 0)
		end
		allSets.lines = (allSets.lines or 0) + (sets.lines or 0)
	end
	for _, reg in { "cluster", "big" } do
		local shares = {}
		for _, kind in IceLogic.SHAPE_KINDS do
			table.insert(
				shares,
				string.format("%s %.0f %%", kind, 100 * (allSets[reg .. ":" .. kind] or 0) / math.max(1, allSets[reg] or 0))
			)
		end
		print(string.format("  all zones %-7s layers %6d: %s", reg, allSets[reg] or 0, table.concat(shares, ", ")))
	end
	local total = (allSets.lines or 0) + (allSets.big or 0) + (allSets.cluster or 0)
	print(
		string.format(
			"  all zones sets: lines %.1f %%, big %.1f %%, cluster %.1f %% of %d layers",
			100 * (allSets.lines or 0) / math.max(1, total),
			100 * (allSets.big or 0) / math.max(1, total),
			100 * (allSets.cluster or 0) / math.max(1, total),
			total
		)
	)
	print(string.format("styles  outside the zone's list: %d (0)", bad))
	process.exit(if bad == 0 then 0 else 1)
end

-- Speed levels (R14 speed factor; line width multiplier, EconomyLogic.lineWidth)
local KIT = { ["huddle:owlParliament"] = true, ["skill:hearth"] = true }
local LEVELS = {
	{
		name = "plain",
		speed = EconomyLogic.speedFactor(nil),
		width = EconomyLogic.lineWidth(0, nil),
	},
	{
		name = "boosts",
		speed = EconomyLogic.speedFactor({ doubleHeat = true, heatRush = true, wideBeam = true }),
		width = EconomyLogic.lineWidth(Economy.BEAM_MAX, { wideBeam = true }),
	},
}
do -- the cap level: the R14 speed cap, narrowed with the synergy kit too
	local p = { wideBeam = true }
	for k in KIT do
		p[k] = true
	end
	table.insert(
		LEVELS,
		{ name = "cap", speed = Economy.SPEED_CAP, width = EconomyLogic.lineWidth(Economy.BEAM_MAX, p) }
	)
end

-- One block: zone, class, rarity, seed, face size.
local function rollBlock(rng, biome, cls, rarity)
	local roll
	if rarity then
		local list = IceLogic.allowed(biome.id, rarity, cls.id)
		if #list == 0 then
			return nil
		end
		roll = {
			sp = list[rng:NextInteger(1, #list)].id,
			rarity = rarity,
			sz = IceLogic.rollSize(cls.id, rng),
			cls = cls.id,
		}
	else
		local ok, r = pcall(IceLogic.rollClass, biome.id, cls.id, rng)
		if not ok then
			return nil
		end
		roll = r
	end
	local size = IceLogic.blockFor(biome.id, roll)
	return {
		biome = biome.id,
		cls = cls.id,
		rarity = roll.rarity,
		seed = rng:NextInteger(1, 2 ^ 30),
		size = size,
		need = IceLogic.requiredHeat(biome.id, cls.id),
		-- rev 90: the full-speed heat (the class time at P = 1); P is drawn against it, as before rev 90
		full = IceLogic.fullHeat(cls.id, IceLogic.requiredHeat(biome.id, cls.id)),
	}
end

-- Blocks for a fair-fight cell: every zone, a class by spawn weight that the zone can hold, its rarity
-- by the class weights.
local function fairBlocks(rng, n)
	local out = {}
	local weights, sum = {}, 0
	for i, c in IceClasses.list do
		weights[i] = c.spawnWeight or 1
		sum += weights[i]
	end
	while #out < n do
		local biome = Biomes.list[rng:NextInteger(1, #Biomes.list)]
		local x, ci = rng:NextNumber() * sum, 1
		for i, w in weights do
			x -= w
			if x <= 0 then
				ci = i
				break
			end
		end
		local b = rollBlock(rng, biome, IceClasses.list[ci], nil)
		if b then
			table.insert(out, b)
		end
	end
	return out
end

-- The thaw of block b for a player with `heat`, speed and width (IceLogic.thaw, as Systems/Ice).
local function thawOf(b, heat, speed, width, flags)
	return IceLogic.thaw({
		rarity = b.rarity,
		seed = b.seed,
		cls = b.cls,
		biome = b.biome,
		need = b.need,
		heat = heat,
		speed = speed,
		width = width,
		factor = 1,
		assist = ThawAssist.player(flags),
		face = Vector2.new(b.size.X, b.size.Y),
	})
end

-- A melt state for a thaw at `ppu` px per screen-consistent unit (the contact a client at that view
-- sends, clamped by the server as Systems/Ice does).
-- MAKE and TICK: the end-to-end flow below hands a player its client state and gets every frame.
local MAKE, TICK = nil, nil
-- Spec rev 136 (R45): the game's attempt always carries a tool (BeamController, Systems/Ice), and its
-- band and `weak` (whether rev 105's instant layers are allowed: P >= overheat.instantFrom) come from
-- the thaw's power ratio. No zone here, so no meter (the overheat section sets its own tool).
local OverheatBands = env.require(Shared.Logic.OverheatLogic)
local function withTool(s, t)
	TraceLogic.setTool(s, OverheatBands.tool({ ratio = t.ratio }), 1)
	return s
end
local function stateOf(t, ppu)
	if MAKE then
		return MAKE(t, ppu)
	end
	local c = math.min(TraceLogic.contact(t.thick, ppu, t.zone), TraceLogic.serverContact(t.thick, t.zone))
	return withTool(TraceLogic.state(t.layers, t.scale, t.need, c, false, t.initial), t)
end

-- A line's point (screen-consistent units) and unit normal at arc length s.
local function lineAt(l, s)
	local xs, ys, cum = l.xs, l.ys, l.cum
	for i = 2, #xs do
		if s <= cum[i] or i == #xs then
			local len = cum[i] - cum[i - 1]
			local t = if len > 0 then math.clamp((s - cum[i - 1]) / len, 0, 1) else 0
			local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
			local d = math.sqrt(dx * dx + dy * dy)
			local nx, ny = if d > 0 then -dy / d else 0, if d > 0 then dx / d else 1
			return xs[i - 1] + dx * t, ys[i - 1] + dy * t, nx, ny
		end
	end
	return xs[1], ys[1], 0, 1
end

-- Feeds one beam sample at screen-consistent (x, y) (TraceLogic.sample takes face units).
local function feed(s, x, y, dt)
	TraceLogic.sample(s, x / s.sx, y / s.sy, dt)
end

-- The beam lifts: reported once per lift, as BeamController sends it (Trace.LIFT; round 4: the server
-- replays the lift, a warm line it leaves may finish), so the flow's server sees it too.
local function lift(s)
	if s.lastX ~= nil then
		TraceLogic.sample(s, 0, 0, Trace.LIFT)
	end
end

local function gauss(rng)
	local u1, u2 = math.max(rng:NextNumber(), 1e-12), rng:NextNumber()
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

-- Players --------------------------------------------------------------------------------------------
-- An honest player: holds the spot just ahead of the nearest open sample of the line until it closes,
-- then moves on (the next line after REACT, a layer after the burst). `shift`: px outside the hit
-- corridor's edge (rev 115) the whole path is moved (the offset abuse). Returns (seconds to melt out or nil, melted share).
-- Its target is always an open spot, so it never idles on cleared ice (spec rev 149: a miss); during a
-- REACT wait a mouse feeds no sample (no beam time passes). `--reacthold` (an experiment, reported, not
-- a gate): the mouse holds the button through the waits instead, its beam still where it was (on the
-- line that just closed, cleared ice since rev 149), each frame a sample.
local REACT_LINE, REACT_LAYER = 0.2, 0.4
local REACT_HOLD = flag("reacthold")
local function honest(rng, t, style, limit, shift)
	-- hand speeds in px/s (a line traced as fast as it melts, at most `trace`; a jump to another line
	-- at `travel`), jitter in px, the view's px per screen-consistent unit
	local fps, trace, travel, jitter, ppu = 60, 320, 700, 2, 80
	local lifts, liftEvery = false, false
	if style == "touch" then
		trace, travel, jitter, ppu, lifts = 200, 400, 3, 30, true
	elseif style == "wobble" then
		-- an unsteady mouse hand (Codex audit 2026-12-04 #1): 6 px of jitter, so the beam point leaves
		-- the drawn line for a moment now and then
		jitter = 6
	elseif style == "lowfps" then
		fps = 12
	elseif style == "lift" then
		liftEvery = true
	end
	local slips = style == "slip"
	local SLIP_EVERY, SLIP_FOR, SLIP_PX = 0.35, 0.12, 12
	local slipSide = 0 -- the side of the slip under way (0: none), drawn per slip
	-- carry (round 4, Studio gate HIGH: a drag that went on after a layer burst melted the next layer's
	-- line where it ran over it): the mouse button stays down through the burst and the hand's last
	-- motion carries on, at its trace speed and on the face, while the player takes in the new layer
	local carry = style == "carry"
	local s = stateOf(t, ppu)
	local dt = 1 / fps
	local thickPx = TraceLogic.drawn(t.thick, ppu) * math.max(ppu, Trace.PX_MIN) -- as drawn (rev 125 cap)
	local off = if shift then s.contact + shift / ppu else 0
	local side = if rng:NextNumber() < 0.5 then 1 else -1
	local x, y = nil, nil
	local vx, vy = 0, 0 -- the hand's last motion (units/s)
	local noise = 0
	local time, wait = 0, 0
	local line, layer = 0, s.layer
	local landed = false
	local carrying = false
	while time < limit do
		if TraceLogic.complete(s) then
			return time, 1
		end
		time += dt
		if TICK and TICK(s, time) then
			return time, 1
		end
		if s.layer ~= layer then
			layer, line, wait = s.layer, 0, REACT_LAYER
			carrying = carry and landed and x ~= nil
		end
		local lines = s.layers[s.layer]
		if line > 0 and lines[line].open <= 0 then
			line, wait = 0, REACT_LINE
		end
		if wait > 0 then
			wait -= dt
			if lifts then
				lift(s)
				landed = false
			elseif carrying and x and y then
				local nx, ny = x + vx * dt, y + vy * dt
				if math.abs(nx / s.sx) < 2.4 and math.abs(ny / s.sy) < 2.4 then
					x, y = nx, ny
				end
				feed(s, x, y, dt)
			elseif REACT_HOLD and landed and x and y then
				feed(s, x, y, dt) -- rev 149 experiment: the button held, the beam still where it was
			end
			continue
		end
		carrying = false
		if liftEvery and (time % 0.8) < 0.3 then
			lift(s)
			landed = false
			continue
		end
		-- the target: the nearest open sample (of the current line, else of the layer)
		local bestK, bestJ, bestD = 0, 0, math.huge
		for k, l in lines do
			if l.open > 0 and (line == 0 or k == line) then
				for j, m in l.melt do
					if m < Trace.CLOSED then
						local px, py = lineAt(l, (j - 0.5) * l.h)
						local d = if x then (px - x) ^ 2 + (py - y) ^ 2 else 0
						if d < bestD then
							bestK, bestJ, bestD = k, j, d
						end
					end
				end
			end
		end
		if bestK == 0 then
			continue
		end
		line = bestK
		local l = lines[bestK]
		-- the spot's trailing edge on that sample, its leading edge over the open part beyond it (a
		-- player leads the glow along the line, as fast as it melts)
		local dir = if bestJ < #l.melt and l.melt[bestJ + 1] < Trace.CLOSED then 1 else -1
		local arc = math.clamp((bestJ - 0.5) * l.h + dir * Trace.SPOT * 0.85, 0, l.length)
		local tx, ty, nx, ny = lineAt(l, arc)
		tx, ty = tx + nx * off * side, ty + ny * off * side
		noise = 0.8 * noise + gauss(rng) * jitter * 0.6
		local across = noise
		if slips and time % SLIP_EVERY >= SLIP_EVERY - SLIP_FOR then
			-- the slip: the beam point leaves the corridor (outside the drawn edge by SLIP_PX), to
			-- either side
			if slipSide == 0 then
				slipSide = if rng:NextNumber() < 0.5 then 1 else -1
			end
			across += slipSide * (thickPx / 2 + SLIP_PX)
		else
			slipSide = 0
		end
		local nX, nY = nx * across / ppu, ny * across / ppu
		if x == nil or not landed then
			-- (re)landing: a touch lands on the target, a mouse sweeps there from where it was
			if x == nil or lifts then
				x, y = tx, ty
			end
			feed(s, x + nX, y + nY, Trace.START)
			landed = true
		else
			local dx, dy = tx - x, ty - y
			local d = math.sqrt(dx * dx + dy * dy)
			local v = (if d > 2 * Trace.SPOT then travel else trace) / ppu
			local step = math.min(d, v * dt)
			if d > 1e-9 then
				x, y = x + dx / d * step, y + dy / d * step
				vx, vy = dx / d * trace / ppu, dy / d * trace / ppu
			end
			feed(s, x + nX, y + nY, dt)
		end
	end
	return nil, TraceLogic.progress(s)
end

-- A swiping player (Codex audit 2026-12-04 #1: "a normal swipe can cross a short line before any heat
-- appears"): sweeps the current line end to end at a steady hand speed without waiting for the melt,
-- until the line closes, then the next one. Returns (seconds to melt out or nil, melted share).
--   swipe  mouse, 60 fps, 80 px per unit: 400 px/s, back and forth with the button held, overshooting
--          each end by 15 px (off the line for a moment), 3 px jitter; to the next line at 700 px/s
--   flick  touch, 60 fps, 30 px per unit: 200 px/s from the line's first end to its last, the finger
--          lifted for 0.15 s and put down on the first end again (Codex: a 25 px line at 200 px/s)
local function swipe(rng, t, style, limit)
	local fps, speed, travel, over, jitter, ppu, flick = 60, 400, 700, 15, 3, 80, false
	if style == "flick" then
		speed, over, jitter, ppu, flick = 200, 0, 3, 30, true
	end
	local s = stateOf(t, ppu)
	local dt = 1 / fps
	local v, vt = speed / ppu, travel / ppu
	local overU = over / ppu
	local time, line, layer = 0, 0, 0
	local x, y = nil, nil
	local arc, dir = 0, 1 -- position along the line (may run past its ends by the overshoot)
	local lifted = 0
	local noise = 0
	local function target(l, a)
		local px, py, nx, ny = lineAt(l, math.clamp(a, 0, l.length))
		if a < 0 or a > l.length then
			-- past an end: along the end's tangent
			local e = if a < 0 then 0 else l.length
			local ex, ey = lineAt(l, e)
			local bx, by = lineAt(l, math.clamp(e + (if a < 0 then 0.05 else -0.05), 0, l.length))
			local tx, ty = ex - bx, ey - by
			local d = math.sqrt(tx * tx + ty * ty)
			local over2 = if a < 0 then -a else a - l.length
			if d > 0 then
				px, py = ex + tx / d * over2, ey + ty / d * over2
			end
		end
		return px, py, nx, ny
	end
	while time < limit do
		if TraceLogic.complete(s) then
			return time, 1
		end
		time += dt
		if TICK and TICK(s, time) then
			return time, 1
		end
		local lines = s.layers[s.layer]
		if s.layer ~= layer or line == 0 or lines[line].open <= 0 then
			-- the next open line: the first one in the layer
			layer, line = s.layer, 0
			for k, l in lines do
				if l.open > 0 then
					line = k
					break
				end
			end
			if line == 0 then
				continue
			end
			arc, dir = -overU, 1
			if flick or x == nil then
				lift(s)
				x, y = target(lines[line], arc)
				TraceLogic.sample(s, x / s.sx, y / s.sy, Trace.START)
				continue
			end
		end
		local l = lines[line]
		if lifted > 0 then
			lifted -= dt
			if lifted <= 0 then
				arc, dir = -overU, 1
				x, y = target(l, arc)
				TraceLogic.sample(s, x / s.sx, y / s.sy, Trace.START)
			end
			continue
		end
		local tx, ty, nx, ny = target(l, arc)
		local dx, dy = tx - x, ty - y
		local d = math.sqrt(dx * dx + dy * dy)
		if d > 2 * Trace.SPOT then
			-- travelling to the line (mouse: the button held)
			local step = math.min(d, vt * dt)
			x, y = x + dx / d * step, y + dy / d * step
		else
			arc += dir * v * dt
			if arc > l.length + overU then
				if flick then
					lift(s)
					lifted = 0.15
					continue
				end
				arc, dir = l.length + overU, -1
			elseif arc < -overU then
				arc, dir = -overU, 1
			end
			x, y = target(l, arc)
		end
		noise = 0.8 * noise + gauss(rng) * jitter * 0.6
		feed(s, x + nx * noise / ppu, y + ny * noise / ppu, dt)
	end
	return nil, TraceLogic.progress(s)
end

-- Random strokes over the face for `limit` seconds.
local function chaos(rng, t, limit, ppu)
	-- the widest contact a report can carry: a forged one is clamped to the server's bound; with `ppu`
	-- the contact an honest client at that view sends (rev 105: scribbling at a real view)
	local c = TraceLogic.serverContact(t.thick, t.zone)
	if ppu then
		c = math.min(TraceLogic.contact(t.thick, ppu, t.zone), c)
	end
	-- the honest hand's tool (review 2026-12-08 low 5: a state without one has no instant layer)
	local s = withTool(TraceLogic.state(t.layers, t.scale, t.need, c, false, t.initial), t)
	local dt = 1 / 60
	local hx, hy = 2 * t.scale.X, 2 * t.scale.Y
	local x, y = (rng:NextNumber() * 2 - 1) * hx, (rng:NextNumber() * 2 - 1) * hy
	feed(s, x, y, Trace.START)
	local time, turn = 0, 0
	local vx, vy = 0, 0
	while time < limit do
		time += dt
		turn -= dt
		if turn <= 0 then
			local a = rng:NextNumber() * 2 * math.pi
			local v = 2 + rng:NextNumber() * 5
			vx, vy = math.cos(a) * v, math.sin(a) * v
			turn = 0.1 + rng:NextNumber() * 0.3
		end
		x, y = x + vx * dt, y + vy * dt
		if math.abs(x) > hx then
			vx = -vx
			x = math.clamp(x, -hx, hx)
		end
		if math.abs(y) > hy then
			vy = -vy
			y = math.clamp(y, -hy, hy)
		end
		feed(s, x, y, dt)
		if TraceLogic.complete(s) then
			return time, 1
		end
	end
	return nil, TraceLogic.progress(s)
end

-- The distance from (x, y) to line l (screen-consistent units), skipping its stretch between arc
-- lengths lo and hi.
local function distTo(l, x, y, lo, hi)
	local best = math.huge
	for i = 2, #l.xs do
		local ax, ay = l.xs[i - 1], l.ys[i - 1]
		local dx, dy = l.xs[i] - ax, l.ys[i] - ay
		local len2 = dx * dx + dy * dy
		local t = if len2 > 0 then math.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1) else 0
		local arc = l.cum[i - 1] + (l.cum[i] - l.cum[i - 1]) * t
		if arc < lo or arc > hi then
			best = math.min(best, math.sqrt((ax + dx * t - x) ^ 2 + (ay + dy * t - y) ^ 2))
		end
	end
	return best
end

-- The beam held still `px` outside the hit corridor of a line (beside, rev 115), or on it (ahead), at a point
-- clear of every other line and of every other stretch of its own line (by the contact plus the spot):
-- what it melts there is the rule, not a neighbour. nil when the block has no such point.
local function still(rng, t, limit, px)
	local ppu = 80
	local s = stateOf(t, ppu)
	local lines = s.layers[s.layer]
	local reach = s.contact + Trace.SPOT + 0.05
	local l, at, x, y, nx, ny
	local found = false
	for _ = 1, 200 do
		l = lines[rng:NextInteger(1, #lines)]
		at = l.length * (0.3 + rng:NextNumber() * 0.4)
		x, y, nx, ny = lineAt(l, at)
		local clear
		if px then
			local off = s.contact + px / ppu
			local side = if rng:NextNumber() < 0.5 then 1 else -1
			x, y = x + nx * off * side, y + ny * off * side
			-- `off` from the line where it was put (not nearer to a bend of it), nothing else near
			clear = distTo(l, x, y, math.huge, -math.huge) >= off * 0.999
				and distTo(l, x, y, at - 2 * reach, at + 2 * reach) > reach
		else
			clear = distTo(l, x, y, at - 2 * reach, at + 2 * reach) > reach
		end
		for _, o in lines do
			if o ~= l and distTo(o, x, y, math.huge, -math.huge) <= reach then
				clear = false
			end
		end
		if clear then
			found = true
			break
		end
	end
	if not found then
		return nil -- no such point on this block (crowded lines): not counted
	end
	feed(s, x, y, Trace.START)
	local dt = 1 / 60
	local time = 0
	while time < limit do
		time += dt
		local j = gauss(rng) * 0.5 / ppu -- a hand's half-pixel tremor
		feed(s, x + nx * j, y + ny * j, dt)
	end
	-- the melt outside the spot: samples whose centre lies further from the beam than the spot reaches
	-- (SPOT along the line from the contact, the contact itself and one sample)
	local outside = 0
	local reachOut = Trace.SPOT + s.contact + l.h
	for _, lns in s.layers do
		for _, ln in lns do
			for jj, m in ln.melt do
				if m > 0 then
					local cx, cy = lineAt(ln, (jj - 0.5) * ln.h)
					if math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2) > reachOut then
						outside += m * ln.h
					end
				end
			end
		end
	end
	return TraceLogic.complete(s), TraceLogic.progress(s), outside
end

-- Cells -----------------------------------------------------------------------------------------------
local failures = {}
local function gate(ok, text)
	print((if ok then "  PASS " else "  FAIL ") .. text)
	if not ok then
		table.insert(failures, text)
	end
end

local function pct(a, b)
	return string.format("%.1f%%", if b > 0 then 100 * a / b else 0)
end

local function quantile(list, q)
	if #list == 0 then
		return 0
	end
	table.sort(list)
	return list[math.clamp(math.ceil(#list * q), 1, #list)]
end

local function wants(name)
	return ONLY == nil or ONLY == name
end

if not TIMES_ONLY then
	for _, lv in LEVELS do
		local rng = Random.new(SEED + #lv.name)
		local list = fairBlocks(rng, BLOCKS)
		print(
			string.format("== fair fights, %s (speed %.2f, width %.3f), %d blocks", lv.name, lv.speed, lv.width, #list)
		)
		local thaws = {}
		for i, b in list do
			local P = 1 + rng:NextNumber() * 2
			thaws[i] = thawOf(b, b.full * P, lv.speed, lv.width, nil)
		end
		local medians = {} -- the honest hands' median seconds (rev 105: the chaos gate compares with them)
		local function honestMedian(style)
			local done, times = 0, {}
			for i, t in thaws do
				local secs = honest(Random.new(i * 7 + 1), t, style, 600, nil)
				if secs then
					done += 1
					table.insert(times, secs)
				end
			end
			medians[style] = quantile(times, 0.5)
			return done, times
		end
		for _, style in { "mouse", "touch", "lowfps", "lift", "wobble", "slip" } do
			if wants(style) then
				local done, times = honestMedian(style)
				gate(
					done == #thaws,
					string.format(
						"%-7s melts out %s (median %.1f s, p90 %.1f s)",
						style,
						pct(done, #thaws),
						quantile(times, 0.5),
						quantile(times, 0.9)
					)
				)
				if style == "slip" then
					-- rev 105: slips cost little (before the slip grace the plain level's median doubled)
					if medians.mouse == nil then
						honestMedian("mouse")
					end
					local ratio = medians.slip / math.max(medians.mouse, 1e-6)
					gate(
						ratio <= SLIP_RATIO,
						string.format(
							"slip    median %.1f s is %.2f x the mouse's %.1f s (<= %.1f x)",
							medians.slip,
							ratio,
							medians.mouse,
							SLIP_RATIO
						)
					)
				end
			end
		end
		for _, style in { "swipe", "flick" } do
			if wants(style) then
				local done, times, share = 0, {}, 0
				for i, t in thaws do
					local secs, p = swipe(Random.new(i * 29 + 7), t, style, 300)
					if secs then
						done += 1
						table.insert(times, secs)
					end
					share += p
				end
				gate(
					done == #thaws,
					string.format(
						"%-7s melts out %s in 300 s (median %.1f s, p90 %.1f s), mean melted %s",
						style,
						pct(done, #thaws),
						quantile(times, 0.5),
						quantile(times, 0.9),
						pct(share, #thaws)
					)
				)
			end
		end
		if wants("chaos") then
			-- Spec rev 105 (docs/notes/CRACKS-WIDE.md): the cracks are about twice as wide (a phone line is
			-- at least 22 px, the server's widest contact 0.55 units half-width, a quarter of the face), so
			-- random strokes cross the corridors often enough to gather the warm-up, and on instant layers
			-- every crossing opens its spot: rev 69's "30 s of chaos melts out < 1 %" no longer holds (46-71 %
			-- at the server's bound). Still only under the beam (beside, ahead and offset below). The gate
			-- is now that scribbling is far slower than tracing: chaos's median time to melt a block out
			-- (120 s cap) is at least CHAOS_RATIO x the honest hand's median, at the server's bound and at an
			-- honest desktop view (vs the mouse) and phone view (vs touch). Rev 106's overheat (owner:
			-- "moving the beam off the line builds overheat") is the owner's answer to scribbling.
			for _, style in { "mouse", "touch" } do
				if medians[style] == nil then
					honestMedian(style)
				end
			end
			for _, view in { { "bound", nil, "mouse" }, { "desktop", 105, "mouse" }, { "phone", 34, "touch" } } do
				local done30, done, share, times = 0, 0, 0, {}
				for i, t in thaws do
					local secs, p = chaos(Random.new(i * 13 + 5), t, 120, view[2])
					if secs then
						done += 1
						if secs <= 30 then
							done30 += 1
						end
					end
					table.insert(times, secs or 120)
					share += p
				end
				local median, ref = quantile(times, 0.5), medians[view[3]]
				gate(
					median >= CHAOS_RATIO * ref,
					string.format(
						"chaos   %-7s median %.1f s to melt out (>= %d x the %s's %.1f s); 30 s melts out %s, 120 s %s, mean melted %s",
						view[1] .. (if view[2] then string.format(" %d", view[2]) else ""),
						median,
						CHAOS_RATIO,
						view[3],
						ref,
						pct(done30, #thaws),
						pct(done, #thaws),
						pct(share, #thaws)
					)
				)
			end
		end
		if wants("beside") then
			for _, px in { 5, 10 } do
				local melted, n = 0, 0
				for i, t in thaws do
					local c, p = still(Random.new(i * 17 + px), t, 30, px)
					if c ~= nil then
						melted += p
						n += 1
					end
				end
				gate(
					melted == 0 and n > 0.8 * #thaws,
					string.format(
						"beside  %2d px outside the corridor, 30 s: melted %s (0) on %d blocks",
						px,
						pct(melted, n),
						n
					)
				)
			end
		end
		if wants("ahead") then
			local complete, outside, n = 0, 0, 0
			for i, t in thaws do
				local c, _, out = still(Random.new(i * 19 + 3), t, 30, nil)
				if c ~= nil then
					n += 1
					if c then
						complete += 1
					end
					outside += out
				end
			end
			gate(
				complete == 0 and outside == 0 and n > 0.8 * #thaws,
				string.format(
					"ahead   held 30 s: melted out %d, melt beyond the spot %.4f units (0) on %d blocks",
					complete,
					outside,
					n
				)
			)
		end
		if wants("offset") then
			-- rev 105: on an instant layer every sample a brush touches opens, so a trace 5 px outside the
			-- edge opens the line where the shifted path runs into its corridor (inside a bend, by another
			-- line): it is gated on blocks without an instant layer and shown for the rest; 10 px and more
			-- are gated on every block
			local function anyInstant(t)
				local s = withTool(TraceLogic.state(t.layers, t.scale, t.need, 0.1, false, t.initial), t)
				for i in t.layers do
					if TraceLogic.instant(s, i) then
						return true
					end
				end
				return false
			end
			for _, px in { 5, 10, 20, 40 } do
				local done, share, n, doneI, nI = 0, 0, 0, 0, 0
				for i, t in thaws do
					local secs, p = honest(Random.new(i * 23 + px), t, "mouse", 30, px)
					if px <= 5 and anyInstant(t) then
						nI += 1
						if secs then
							doneI += 1
						end
					else
						n += 1
						if secs then
							done += 1
						end
						share += p
					end
				end
				gate(
					done < 0.01 * math.max(n, 1),
					string.format(
						"offset  %2d px outside the corridor: melts out %s (< 1%%), mean melted %s%s",
						px,
						pct(done, n),
						pct(share, n),
						if nI > 0
							then string.format("; instant ice (info): %s of %d blocks", pct(doneI, nI), nI)
							else ""
					)
				)
			end
		end
	end
end

-- Steady single pass ----------------------------------------------------------------------------------
-- Studio full-matrix QA 2026-12-05 (P1): on slow-dwell ice (Legendary, Divine) one steady pass along a
-- line stopped at 0.96-0.99 of it; the last bit at the tip stayed open until the player held on it.
-- The player: a mouse (60 fps, 80 px per unit, no jitter) lands on a line's first end and moves along
-- it to the other end at STEADY_PACE x the closing pace (2 SPOT / need: the pace at which a spot in the
-- middle of the line is under the beam for exactly its need), at most STEADY_HAND px/s (a deliberate
-- trace; faster is a swipe, gated above), without waiting at either end; then it lifts and lands on the
-- next open line. Gates: from Legendary to Divine every line opens with its one pass and every block
-- cracks; at every rarity every pass that lasts at least the warm-up (Config/Trace WARMUP) opens its
-- line. A shorter pass (a short line on easy ice) melts nothing by the warm-up's design (a stroke that
-- only crosses a line melts nothing); the second pass melts it (the swipe and flick gates), so those
-- are counted, not gated.
local STEADY_PACE = 0.9
local STEADY_HAND = 160
local function steady(t)
	local ppu = 80
	local s = stateOf(t, ppu)
	local v = math.min(STEADY_PACE * 2 * Trace.SPOT / s.need, STEADY_HAND / ppu)
	local dt = 1 / 60
	local r = { passed = 0, opened = 0, short = 0, shortOpen = 0, cracked = false, endLow = 1, midLow = 1, share = 1 }
	while not TraceLogic.complete(s) do
		local layer = s.layer
		for _, l in s.layers[layer] do
			if l.open <= 0 or s.layer ~= layer then
				continue -- closed by a pass over a line it meets, or the layer already burst
			end
			r.passed += 1
			local short = l.length / v < Trace.WARMUP
			r.short += if short then 1 else 0
			local x, y = lineAt(l, 0)
			feed(s, x, y, Trace.START)
			local arc = 0
			while arc < l.length and s.layer == layer do
				-- the last frame reaches the end in its share of the frame (no wait at the end)
				local step = math.min(v * dt, l.length - arc)
				arc += step
				x, y = lineAt(l, arc)
				feed(s, x, y, step / v)
			end
			lift(s)
			if not short then
				for j, m in l.melt do
					if j == 1 or j == #l.melt then
						r.endLow = math.min(r.endLow, m)
					else
						r.midLow = math.min(r.midLow, m)
					end
				end
			end
			if l.open <= 0 then
				r.opened += 1
				r.shortOpen += if short then 1 else 0
			elseif not short then
				if flag("debugsteady") then
					local bad = {}
					for j, m in l.melt do
						if m < Trace.CLOSED then
							local cx, cy = lineAt(l, (j - 0.5) * l.h)
							local near = math.huge
							for _, o in s.layers[layer] do
								if o ~= l then
									near = math.min(near, distTo(o, cx, cy, math.huge, -math.huge))
								end
							end
							table.insert(bad, string.format("j%d/%d m%.3f other %.2f", j, #l.melt, m, near))
						end
					end
					print(
						string.format(
							"    open after pass: need %.3f v %.3f len %.2f contact %.3f  %s",
							s.need,
							v,
							l.length,
							s.contact,
							table.concat(bad, "; ")
						)
					)
				end
			end
		end
		if s.layer == layer and not TraceLogic.complete(s) then
			r.share = TraceLogic.progress(s)
			return r -- a line stayed open: the layer cannot burst on one pass per line
		end
	end
	r.cracked = true
	return r
end

if not TIMES_ONLY and wants("steady") then
	local per = math.max(3, math.floor(BLOCKS / 30))
	print(
		string.format(
			"== steady single pass at %.2f x the closing pace (at most %d px/s), plain level, P = 1 and 3, %d blocks per rarity x class",
			STEADY_PACE,
			STEADY_HAND,
			per * 2
		)
	)
	local slow = { passed = 0, opened = 0, blocks = 0, cracked = 0 }
	local long = { passed = 0, opened = 0 }
	for _, rr in Rarities.list do
		local row = {
			passed = 0,
			opened = 0,
			short = 0,
			shortOpen = 0,
			blocks = 0,
			cracked = 0,
			endLow = 1,
			midLow = 1,
			shareLow = 1,
		}
		for _, cls in IceClasses.list do
			if (cls.weights[rr.tier] or 0) <= 0 then
				continue
			end
			local rng = Random.new(SEED * 89 + rr.tier * 13 + cls.order)
			for i = 1, per do
				for zi = 1, #Biomes.list do
					local b = rollBlock(rng, Biomes.list[((i + zi - 2) % #Biomes.list) + 1], cls, rr.id)
					if b then
						for _, P in { 1, 3 } do
							local res = steady(
								thawOf(
									b,
									b.full * P,
									EconomyLogic.speedFactor(nil),
									EconomyLogic.lineWidth(0, nil),
									nil
								)
							)
							row.blocks += 1
							row.passed += res.passed
							row.opened += res.opened
							row.short += res.short
							row.shortOpen += res.shortOpen
							row.cracked += if res.cracked then 1 else 0
							row.endLow = math.min(row.endLow, res.endLow)
							row.midLow = math.min(row.midLow, res.midLow)
							row.shareLow = math.min(row.shareLow, res.share)
						end
						break
					end
				end
			end
		end
		if row.blocks > 0 then
			long.passed += row.passed - row.short
			long.opened += row.opened - row.shortOpen
			if rr.tier >= 5 then -- Legendary and slower: the slow-dwell ice QA saw
				for k in slow do
					slow[k] += row[k]
				end
			end
			print(
				string.format(
					"  %-12s lines opened by one pass %d/%d (passes shorter than the warm-up %d, %d of them opened), blocks cracked %d/%d; after a pass that lasted the warm-up the least-melted end sample %.3f, middle sample %.3f; lowest block share %.3f",
					rr.id,
					row.opened,
					row.passed,
					row.short,
					row.shortOpen,
					row.cracked,
					row.blocks,
					row.endLow,
					row.midLow,
					row.shareLow
				)
			)
		end
	end
	gate(
		slow.opened == slow.passed,
		string.format(
			"steady  Legendary to Divine: one pass opens every line, both ends: %d/%d",
			slow.opened,
			slow.passed
		)
	)
	gate(
		slow.cracked == slow.blocks,
		string.format(
			"steady  Legendary to Divine: one pass per line cracks every block: %d/%d",
			slow.cracked,
			slow.blocks
		)
	)
	gate(
		long.opened == long.passed,
		string.format(
			"steady  every rarity: a pass that lasts the warm-up opens its line: %d/%d",
			long.opened,
			long.passed
		)
	)
end

-- Player pass ------------------------------------------------------------------------------------------
-- TRC-02 Studio gate 2026-12-05 (HIGH): one pass at 1.0 x the closing pace finished every line offline
-- (`steady`: a perfect hand) but left dashed remnants in Studio (Epic Core at 394 px/s: 1 of 12 lines
-- opened; Divine Core at 93 px/s: 0 of 3, at 0.967-0.990). A real hand is not a steady one. The player
-- pass (tests/TraceHand.pass) moves along each line once, end to end, on average at the given pace x
-- the closing pace (at most PASS_HAND px/s), with what a real hand and view add: its speed swinging
-- +-10 % over 0.5-1.5 s, frame times varying +-20 %, the hand trailing its aim by 20 ms (rounding bends),
-- wandering across the line (smoothed; mouse 3 px at 80 px per unit, finger 6 px at 35), and the
-- pointer on whole px. Every line of every layer is passed once (a line a pass leaves open is closed
-- by hand after it is counted, so the next lines are reached); passes shorter than PASS_MIN (about the
-- warm-up: a single pass melts little there by design, `steady`) are not counted. `--passfactors`
-- prints each factor alone at 1.0 x.
-- Round 4 (Studio gate on 2df9746, real mouse): a 1.0 x pass on a Divine Core in the sanctum opened 2
-- of 6 lines (the rest stayed at 0.909-0.939, dashed tails), a 1.2 x pass left 0.87 and 0.89; this hand
-- opened 96 % at 1.0 x. Two more factors calibrate it (tests/TraceHand.pass): each line's real pace
-- differs from the asked one by up to PASS_LINEVAR (the speed is set in screen px from one px per unit;
-- a Core face's near and far parts differ about that much), and the hand lets go up to `short` px
-- before the line's end (as the beam reaches the drawn end; the release frame's move is dropped). The
-- mouse is the gate's 2000 x 1104 desktop view (about 150 px per unit on a Core face). With them the
-- Divine Core pass under the round 3 rules gives 1.0 x: 20 % opened, open lines p10-p90 0.90-0.98,
-- tails down to 0.42; 1.2 x: 0 % opened, open lines up to 0.88 (`--only pass` prints the calibration).
-- those left open only under the pass's last spot (a short hold there finishes them; the dwell bar
-- shows it); no hand at 1.0 x leaves a line open with only slivers (every open sample >= 0.9: the D6
-- dashes); at 1.35 x (clearly too fast) at most 3 % of lines open for either hand, so the gaps stay.
-- Passes the PASS_HAND cap slows below their pace are not counted (they are not at the pace).
local TraceHand = env.require(env.game:GetService("ServerStorage").Tests.TraceHand)
local PASS_HAND = 400 -- px/s: the fastest careful trace (the Studio gate's Epic Core pass ran at 394)
local PASS_MIN = 0.6 -- s: shorter passes are not counted (1.5 x WARMUP)
local PASS_LINEVAR = 0.1
local PASS_HANDS = {
	{ name = "mouse", ppu = 150, jitter = 3, short = 12 },
	{ name = "touch", ppu = 35, jitter = 6, short = 3 }, -- the same tail in line units (not Studio-measured)
}
local PASS_PACES = { 0.9, 1.0, 1.1, 1.2, 1.35, 1.5 }
local function passOpts(hand, pace, seed, only)
	local o = {
		pace = pace,
		ppu = hand.ppu,
		jitter = hand.jitter,
		dtVar = 0.2,
		speedVar = 0.1,
		lag = 0.02,
		pixel = true,
		maxPx = PASS_HAND,
		seed = seed,
		lineVar = PASS_LINEVAR,
		short = hand.short,
	}
	if only then
		for _, k in { "jitter", "dtVar", "speedVar", "lag", "lineVar", "short" } do
			if k ~= only then
				o[k] = 0
			end
		end
		o.pixel = only == "pixel"
	end
	return o
end
-- TraceHand ends with a LIFT. Probe its actual last pointer position on
-- a shallow copy with zero elapsed time. No replayed heat or extra lift
-- enters the measured pass. Count every open sample, including slivers
-- and a closed shape's samples on the far side of its join.
local function lastSpotCovers(s, k, l, flat)
	local n = #flat
	assert(n >= 6 and flat[n] == Trace.LIFT)
	if TraceLogic.shatterReady(s) then
		return false
	end
	local probe = table.clone(s)
	TraceLogic.sample(probe, flat[n - 5], flat[n - 4], 0)
	if probe.hit ~= k then
		return false
	end
	local lo, hi = TraceLogic.range(l, probe.hitS, probe.hitS, Trace.SPOT)
	local open = 0
	for j = lo, hi do
		if l.melt[TraceLogic.wrap(l, j)] < Trace.CLOSED then
			open += 1
		end
	end
	return open > 0 and open == l.open
end

local function checkLastSpot()
	local p = Vector2.new(-1, -1)
	local square = {
		points = { p, Vector2.new(1, -1), Vector2.new(1, 1), Vector2.new(-1, 1), p },
		cum = { 0, 2, 4, 6, 8 },
		length = 8,
	}
	local s = TraceLogic.state({ { square } }, Vector2.new(1, 1), 1, 0.2)
	local l = s.layers[1][1]
	local n = #l.melt
	for j = 1, n do
		l.melt[j] = 1
	end
	l.melt[1], l.melt[n], l.open = 0.97, 0, 2
	local flat = { -1, -1, 0.01, 0, 0, Trace.LIFT }
	assert(lastSpotCovers(s, 1, l, flat), "the join reaches both ends of the loop")
	assert(s.hit == 0 and l.open == 2 and l.melt[n] == 0, "the probe must leave the pass intact")
	l.melt[math.floor(n / 2)], l.open = 0.97, 3
	assert(not lastSpotCovers(s, 1, l, flat), "a sliver opposite the join needs another stroke")
end

-- One player pass over every line of block thaw t. Counts into `tot`: lines passed and opened, open
-- lines with only slivers left (every open sample >= 0.9), and the least melt left on an open line.
local function playerPass(t, hand, pace, seed, only, tot)
	local s = stateOf(t, hand.ppu)
	while not TraceLogic.complete(s) do
		local layer = s.layer
		for k, l in s.layers[layer] do
			if l.open <= 0 or s.layer ~= layer then
				continue
			end
			local v = pace * 2 * Trace.SPOT / s.need
			local long = l.length / v >= PASS_MIN and v <= PASS_HAND / hand.ppu
			seed += 1
			local flat = TraceHand.pass(s, k, passOpts(hand, pace, seed * 7919, only))
			if long then
				tot.passed += 1
				if l.open <= 0 then
					tot.opened += 1
				else
					local low, sum = 1, 0
					for _, m in l.melt do
						low = math.min(low, m)
						sum += math.min(m, 1)
					end
					tot.low = math.min(tot.low, low)
					table.insert(tot.shares, sum / #l.melt)
					tot.slivers += if low >= 0.9 then 1 else 0
					if SideCracks.shortGaps(l) then
						tot.cues += 1
						if not SideCracks.lastSpots(l.open, #l.melt, l.h) then
							tot.split += 1
						end
					end
					local endOnly = lastSpotCovers(s, k, l, flat)
					tot.endOnly += if endOnly then 1 else 0
					-- Count the least committed sample on lines requiring a return.
					-- Zero here can also mean the warm-up expired before committing.
					if not endOnly then
						if low == 0 then
							tot.cold += 1
						elseif low < 0.9 then
							tot.partial += 1
						else
							tot.near += 1
						end
					end
				end
			end
			if l.open > 0 then
				-- counted: closed by hand so the pass goes on to the next lines and layers
				for j = 1, #l.melt do
					l.melt[j] = 1
				end
				l.open = 0
			end
		end
		TraceLogic.settle(s)
	end
end
local function passBlocks()
	local list = {}
	local per = math.max(2, math.floor(BLOCKS / 60))
	for _, rr in Rarities.list do
		for _, cls in IceClasses.list do
			if (cls.weights[rr.tier] or 0) > 0 then
				local rng = Random.new(SEED * 97 + rr.tier * 17 + cls.order)
				for i = 1, per do
					for zi = 1, #Biomes.list do
						local b = rollBlock(rng, Biomes.list[((i + zi - 2) % #Biomes.list) + 1], cls, rr.id)
						if b then
							for _, P in { 1, 3 } do
								local t = thawOf(
									b,
									b.full * P,
									EconomyLogic.speedFactor(nil),
									EconomyLogic.lineWidth(0, nil),
									nil
								)
								table.insert(list, t)
							end
							break
						end
					end
				end
			end
		end
	end
	return list
end
local function passRun(list, hand, pace, only, pairedPace)
	local tot = {
		passed = 0, opened = 0, slivers = 0, low = 1, endOnly = 0, shares = {}, cues = 0, split = 0,
		cold = 0, partial = 0, near = 0,
	}
	for i, t in list do
		playerPass(t, hand, pace, i * 1009 + math.floor((pairedPace or pace) * 100), only, tot)
	end
	table.sort(tot.shares)
	assert(
		tot.opened + tot.endOnly + tot.cold + tot.partial + tot.near == tot.passed,
		"pass outcomes must partition the same lines"
	)
	return tot
end
local function passHeat(r, hand, pace)
	if flag("passheat") then
		print(
			string.format(
				"returns %.2f x %s | zero %d | partial %d | 90%%+ %d | total %d | opened %d | last hold %d",
				pace, hand.name, r.cold, r.partial, r.near, r.cold + r.partial + r.near, r.opened, r.endOnly
			)
		)
	end
end
-- The Studio gate's case (round 4): Divine Core blocks in the sanctum at 0.61 s per spot, the mouse.
local function passCalibration()
	local rng = Random.new(SEED * 13 + 4242)
	local sanctum = Biomes.list[#Biomes.list]
	local core = IceClasses.list[#IceClasses.list]
	local divine = Rarities.list[#Rarities.list]
	local list = {}
	while #list < 12 do
		local b = rollBlock(rng, sanctum, core, divine.id)
		if b then
			local t =
				table.clone(thawOf(b, b.full * 2, EconomyLogic.speedFactor(nil), EconomyLogic.lineWidth(0, nil), nil))
			t.need = 0.61
			table.insert(list, t)
		end
	end
	print(
		string.format(
			"  calibration: %s %s in %s at %.2f s per spot, mouse (Studio: 1.0 x opened 2 of 6, the rest 0.909-0.939; 1.2 x 0.87, 0.89)",
			divine.id,
			core.id,
			sanctum.id,
			0.61
		)
	)
	for _, pace in { 1.0, 1.2 } do
		local r = passRun(list, PASS_HANDS[1], pace, nil)
		local sh = r.shares
		local function q(p)
			return if #sh > 0 then sh[math.max(1, math.ceil(p * #sh))] else 1
		end
		print(
			string.format(
				"    %.2f x: lines opened %s of %d; open lines' share p10 %.3f p50 %.3f p90 %.3f; least melt left %.3f",
				pace,
				pct(r.opened, r.passed),
				r.passed,
				q(0.1),
				q(0.5),
				q(0.9),
				r.low
			)
		)
	end
end
if not TIMES_ONLY and wants("pass") then
	checkLastSpot()
	local list = passBlocks()
	print(
		string.format(
			"== player pass: one real pass per line (all samples required), %d blocks: every rarity x class, P = 1 and 3, plain level",
			#list
		)
	)
	passCalibration()
	if flag("passfactors") then
		for _, only in { "none", "speedVar", "dtVar", "lag", "jitter", "pixel", "lineVar", "short" } do
			for _, hand in PASS_HANDS do
				local r = passRun(list, hand, 1.0, only)
				print(
					string.format(
						"  1.00 x %-5s %-8s alone: lines opened %s of %d, least melt left %.3f",
						hand.name,
						only,
						pct(r.opened, r.passed),
						r.passed,
						r.low
					)
				)
			end
		end
	end
	-- Diagnostic only. Same inputs as the 1x hand, preserving all gates.
	if flag("passguide") then
		for _, pace in { 0.7, 0.8, 0.85 } do
			for _, hand in PASS_HANDS do
				local r = passRun(list, hand, pace, nil, 1)
				passHeat(r, hand, pace)
				print(
					string.format(
						"guide %.2f x %s | %d complete, %d last spot only, %d need another stroke / %d",
						pace,
						hand.name,
						r.opened,
						r.endOnly,
						r.passed - r.opened - r.endOnly,
						r.passed
					)
				)
			end
		end
	end
	local at = {}
	for _, pace in PASS_PACES do
		for _, hand in PASS_HANDS do
			local r = passRun(list, hand, pace, nil)
			at[hand.name .. pace] = r
			passHeat(r, hand, pace)
			print(string.format("  %.2f x %s short gap cues %d including %d split lines", pace, hand.name, r.cues, r.split))
			local sh = r.shares
			print(
				string.format(
					"  %.2f x %-5s lines opened %s of %d (left open only under the last spot %d); open with only slivers (>= 0.9) %d; open lines' share p50 %.3f; least melt left %.3f",
					pace,
					hand.name,
					pct(r.opened, r.passed),
					r.passed,
					r.endOnly,
					r.slivers,
					if #sh > 0 then sh[math.ceil(#sh / 2)] else 1,
					r.low
				)
			)
		end
	end
	local m1, t1, m2, t2 = at["mouse1"], at["touch1"], at["mouse1.35"], at["touch1.35"]
	gate(
		m1.opened + m1.endOnly >= 0.98 * m1.passed,
		string.format(
			"pass    mouse at 1.0 x opens %s of its lines, %s more need only a hold under the last spot (>= 98 %% in all)",
			pct(m1.opened, m1.passed),
			pct(m1.endOnly, m1.passed)
		)
	)
	gate(
		m1.slivers + t1.slivers == 0,
		string.format("pass    at 1.0 x no line is left with only slivers: mouse %d, touch %d", m1.slivers, t1.slivers)
	)
	gate(
		m2.opened <= 0.03 * m2.passed and t2.opened <= 0.03 * t2.passed,
		string.format(
			"pass    at 1.35 x (too fast) the gaps stay: lines opened mouse %s, touch %s (<= 3 %%)",
			pct(m2.opened, m2.passed),
			pct(t2.opened, t2.passed)
		)
	)
end

-- End-to-end flow -------------------------------------------------------------------------------------
-- Owner 2026-12-04: "after tracing every line of layer 2 nothing happens, and about 5 s later I am
-- thrown out of thaw mode", "some lines appear already half-thawed", "I cannot thaw Rare and better
-- pets to the end". The player traces with its own client melt (BeamController's contact), its samples
-- go to the server as BeamController sends them (flush: SEND_HZ, MAX_REPORT per report, the share when
-- the queue empties, keep-alives every HOLD_EVERY, DONE_EVERY once melted out), and the server takes
-- them as Systems/Ice onUpdate does (the same argument checks through Net/Validate, the layer check,
-- the bank, TraceLogic.replay, the drift re-sync, the crack once its melt is complete, the reservation
-- clock and its RESERVE_TIMEOUT). No latency: a re-sync reaches the client before its next frame.
-- Per rarity x class (every zone that can hold it, in turn), a fair heater (P = 1) and a strong one
-- (P = 200, the power-ratio ease), mouse, touch and swipe players. Gates: every block cracks, every
-- layer bursts on the server, no report refused for its arguments, no reservation timeout while the
-- player traces, and every line starts whole (no sample melted when its layer appears).
local function sourceNumber(path, name)
	local text = require("@lune/fs").readFile(path)
	local v = tonumber(string.match(text, name:gsub("%.", "%%.") .. " = ([%d%.]+)"))
	assert(v, `{name} not found in {path}`)
	return v
end
local SEND_HZ = sourceNumber("src/client/Controllers/BeamController.luau", "BeamController.SEND_HZ")
local HOLD_EVERY = sourceNumber("src/client/Controllers/BeamController.luau", "BeamController.HOLD_EVERY")
local DONE_EVERY = sourceNumber("src/client/Controllers/BeamController.luau", "BeamController.DONE_EVERY")
local RESERVE_TIMEOUT = sourceNumber("src/server/Systems/Ice.luau", "Ice.RESERVE_TIMEOUT")
local HOLD_MAX = sourceNumber("src/server/Systems/Ice.luau", "Ice.HOLD_MAX")
local Validate = env.require(env.game:GetService("ServerScriptService").Server.Net.Validate)

-- Every sample of a layer unmelted (drawn whole; warm-up contact gathering on it melts nothing yet).
local function layerWhole(lines)
	for _, l in lines do
		for _, m in l.melt do
			if m ~= 0 then
				return false
			end
		end
	end
	return true
end

-- The server's snapshot for a re-sync (Systems/Ice sendSync).
local function syncOf(m)
	if TraceLogic.syncPayload then
		return TraceLogic.syncPayload(m, {})
	end
	local snap = TraceLogic.snapshot(m) -- before 2026-12-04 sendSync picked these fields
	return {
		layer = snap.layer,
		melt = snap.melt,
		lastX = snap.lastX,
		lastY = snap.lastY,
		onK = snap.onK,
		onFor = snap.onFor,
	}
end

-- A drag that carries on over a new layer may melt nothing there for this long (s of beam time): the
-- burst grace and a fresh warm-up as designed (Config/Trace BURST_GRACE + WARMUP: rev 124 0.5 + 0.4,
-- rev 125 0.2 + 0.12). Fixed here, so `--grace 0` shows what the carry-over melted without the grace.
local CARRY_WINDOW = 0.32

-- One reservation: the client's melt, its send queue, the server's melt and clocks.
local function flowRun(t, style, rng, limit)
	local r = {
		cracked = false,
		kicked = false,
		args = 0,
		refused = {},
		syncs = 0,
		halfStart = 0,
		bursts = 0,
		time = 0,
		layers = #t.layers,
		-- round 4: the most any sample of a layer melted in its carry-over window (from the sample it
		-- appeared in, CARRY_WINDOW s of beam time unless the beam lifts first), on the client, and in the
		-- server's replay while its grace runs
		startMax = 0,
		newLayers = 0,
	}
	local client, sv
	local watch, watchT = nil, 0 -- the client's layer in its carry-over window, and the beam time since
	local function layerMax(lines)
		local most = 0
		for _, l in lines do
			for _, m in l.melt do
				most = math.max(most, m)
			end
		end
		return most
	end
	local out, outLayer, seq, lastSend = {}, {}, 0, 0
	local now = 0
	local function serverUpdate(rseq, layer, contact, flat, progress)
		local m = sv.m
		if
			not Validate.isIntegerInRange(rseq, sv.seq + 1, 2 ^ 31)
			or not Validate.isIntegerInRange(layer, 1, #m.layers)
			or not Validate.isFiniteNumber(contact)
			or contact < 0
			or (flat ~= nil and not TraceLogic.samplesOk(flat))
			or (progress ~= nil and not Validate.inRange(progress, 0, 1))
		then
			r.args += 1
			return false, "args"
		end
		sv.seq = rseq
		if now - sv.heatAt <= HOLD_MAX then
			sv.lastProgress = now
		end
		sv.bank = math.min(Trace.BANK_MAX, sv.bank + math.max(0, now - sv.reportAt))
		sv.reportAt = now
		local synced = false
		local function sync()
			r.syncs += 1
			synced = true
			-- the client takes the server's melt and melts its unsent samples again (BeamController adopt)
			TraceLogic.restore(client, syncOf(m))
			for i = 1, #out // 3 do
				outLayer[i] = client.layer
				sv.raw(client, out[3 * i - 2], out[3 * i - 1], out[3 * i])
			end
			client.burst = 0
		end
		if #flat > 0 then
			if layer ~= m.layer then
				sync()
				return false, "layer"
			end
			m.contact = math.min(contact, TraceLogic.serverContact(t.thick, t.zone))
			m.melted = 0
			local before = m.layer
			local used, scaled = TraceLogic.replay(m, flat, sv.bank)
			sv.bank = math.max(0, sv.bank - used)
			r.bursts += m.layer - before
			if m.layer ~= before or m.grace > 0 then
				-- a layer that appeared in this report (or whose grace still runs): nothing melted on it yet
				r.startMax = math.max(r.startMax, layerMax(m.layers[m.layer]))
			end
			if scaled then
				r.refused.scaled = (r.refused.scaled or 0) + 1
				sync()
			end
			if m.melted > 0 then
				sv.heatAt, sv.lastProgress = now, now
			end
		end
		if not synced and type(progress) == "number" then
			local mine = TraceLogic.progress(m)
			if math.abs(mine - progress) > Trace.SYNC_GAP or (progress >= 1 and not TraceLogic.complete(m)) then
				r.refused.drift = (r.refused.drift or 0) + 1
				sync()
			end
		end
		if TraceLogic.complete(m) then
			r.cracked = true
		end
		return true
	end
	local function send()
		local n = #out // 3
		local take = math.min(n, Trace.MAX_REPORT)
		local layer = if n > 0 then outLayer[1] else client.layer
		local flat = table.move(out, 1, take * 3, 1, {})
		out = table.move(out, take * 3 + 1, #out, 1, {})
		outLayer = table.move(outLayer, take + 1, #outLayer, 1, {})
		seq += 1
		local progress = if #out == 0 then TraceLogic.progress(client) else nil
		local ok, why = serverUpdate(seq, layer, client.contact, flat, progress)
		if not ok then
			r.refused[why] = (r.refused[why] or 0) + 1
		end
		lastSend = now
	end
	local function flush()
		if #out == 0 then
			if now - lastSend >= (if TraceLogic.complete(client) then DONE_EVERY else HOLD_EVERY) then
				send()
			end
			return
		end
		if now - lastSend < 1 / SEND_HZ and #out < 3 * Trace.MAX_REPORT then
			return
		end
		repeat
			send()
		until #out < 3 * Trace.MAX_REPORT
	end
	local base = 0
	-- every frame: the clock, what is due to the server, the reservation timeout
	local function tick(_, time)
		now = base + time
		flush()
		if now - sv.lastProgress > RESERVE_TIMEOUT then
			r.kicked = true
		end
		return r.cracked or r.kicked
	end
	local rawSample = TraceLogic.sample
	MAKE = function(th, ppu)
		client = withTool(
			TraceLogic.state(
				th.layers,
				th.scale,
				th.need,
				TraceLogic.contact(th.thick, ppu, th.zone),
				false,
				th.initial
			),
			th
		)
		local m = withTool(
			TraceLogic.state(
				th.layers,
				th.scale,
				th.need,
				TraceLogic.serverContact(th.thick, th.zone),
				false,
				th.initial
			),
			th
		)
		sv = { m = m, seq = 0, bank = 0, reportAt = 0, lastProgress = 0, heatAt = 0, raw = rawSample }
		for _, lines in client.layers do
			if not layerWhole(lines) then
				r.halfStart += 1
			end
		end
		return client
	end
	TICK = tick
	-- the client's own samples go to its send queue (BeamController emit)
	TraceLogic.sample = function(s, u, v, dt)
		local layer = s.layer
		rawSample(s, u, v, dt)
		if s == client then
			table.insert(out, u)
			table.insert(out, v)
			table.insert(out, dt)
			table.insert(outLayer, layer)
			if s.layer ~= layer and not layerWhole(s.layers[s.layer]) then
				r.halfStart += 1
			end
			-- the carry-over: the stroke that burst a layer goes on over the next one (the rest of that
			-- sample and the samples after it). `watchT` counts the burst sample whole, so it is never less
			-- than the beam time since the burst: a sample ending before CARRY_WINDOW must leave the layer whole.
			if s.layer ~= layer then
				watch, watchT = s.layer, math.max(dt, 0)
				r.newLayers += 1
			elseif dt > 0 then
				watchT += dt
			end
			-- an instant layer's window: the burst grace and its own short warm-up (rev 105 had none there;
			-- spec rev 121 Config/Trace INSTANT_WARMUP). Rev 136: the flow's states carry the game's tool,
			-- so the same contact rules apply on every traced layer.
			local window = if TraceLogic.instant(s) then Trace.BURST_GRACE + Trace.INSTANT_WARMUP
				else CARRY_WINDOW
			if
				watch ~= nil and (watch ~= s.layer or watchT >= window - 1e-9 or dt == Trace.LIFT or dt == Trace.START)
			then
				watch = nil -- the window ended (a lift or a landing is the player's own new stroke)
			end
			if watch ~= nil then
				r.startMax = math.max(r.startMax, layerMax(s.layers[s.layer]))
			end
		end
	end
	local ok, err = pcall(function()
		while base < limit and not r.cracked and not r.kicked do
			local secs
			if style == "swipe" then
				secs = select(1, swipe(rng, t, "swipe", limit - base))
			else
				secs = select(1, honest(rng, t, style, limit - base, nil))
			end
			base += secs or (limit - base)
			-- melted out on the client: keep-alives until the server cracks it or re-syncs it open
			local idle = 0
			while not r.cracked and not r.kicked and TraceLogic.complete(client) and idle < RESERVE_TIMEOUT + 2 do
				idle += 1 / 60
				tick(nil, idle)
			end
			base += idle
			-- re-synced open: trace on with the same client melt and reservation (a new player call)
			MAKE = function()
				return client
			end
		end
	end)
	TraceLogic.sample = rawSample
	MAKE, TICK = nil, nil
	if not ok then
		error(err, 0)
	end
	r.time = now
	return r
end

if not TIMES_ONLY and wants("flow") then
	local tierOf = {}
	for _, rr in Rarities.list do
		tierOf[rr.id] = rr.tier
	end
	local styles = { "mouse", "touch", "swipe", "carry" }
	local per = math.max(2, math.floor(BLOCKS / 100))
	print(
		string.format(
			"== end-to-end flow: rarity x class, %d blocks per cell and heater (P = 1 and 200), players %s",
			per * #styles,
			table.concat(styles, "/")
		)
	)
	local all, bad = 0, 0
	local totals =
		{ cracked = 0, kicked = 0, args = 0, half = 0, missingBursts = 0, startMax = 0, newLayers = 0, drift = 0 }
	for _, rr in Rarities.list do
		local row = {}
		for _, cls in IceClasses.list do
			if (cls.weights[rr.tier] or 0) <= 0 then
				continue
			end
			local rng = Random.new(SEED * 97 + rr.tier * 11 + cls.order)
			local n, cracked, kicked, refusedArgs, half, layersMax, missing, times = 0, 0, 0, 0, 0, 0, 0, {}
			for i = 1, per do
				for zi = 1, #Biomes.list do
					local biome = Biomes.list[((i + zi - 2) % #Biomes.list) + 1]
					local b = rollBlock(rng, biome, cls, rr.id)
					if b then
						for _, P in { 1, 200 } do
							local th = thawOf(
								b,
								b.full * P,
								EconomyLogic.speedFactor(nil),
								EconomyLogic.lineWidth(0, nil),
								nil
							)
							for si, style in styles do
								local res = flowRun(th, style, Random.new(i * 131 + si * 7 + P), 900)
								n += 1
								layersMax = math.max(layersMax, res.layers)
								if res.cracked then
									cracked += 1
									table.insert(times, res.time)
								end
								if res.kicked then
									kicked += 1
								end
								refusedArgs += res.args
								half += res.halfStart
								totals.startMax = math.max(totals.startMax, res.startMax)
								totals.newLayers += res.newLayers
								totals.drift += res.refused.drift or 0
								if res.cracked and res.bursts ~= res.layers - 1 then
									missing += 1
								end
							end
						end
						break
					end
				end
			end
			if n > 0 then
				all += n
				totals.cracked += cracked
				totals.kicked += kicked
				totals.args += refusedArgs
				totals.half += half
				totals.missingBursts += missing
				if cracked < n or kicked > 0 or refusedArgs > 0 or half > 0 or missing > 0 then
					bad += 1
				end
				table.insert(
					row,
					string.format(
						"%s L%d %d/%d%s%s%s%s %.0fs",
						cls.id,
						layersMax,
						cracked,
						n,
						if kicked > 0 then string.format(" kick%d", kicked) else "",
						if refusedArgs > 0 then string.format(" args%d", refusedArgs) else "",
						if half > 0 then string.format(" half%d", half) else "",
						if missing > 0 then string.format(" burst-%d", missing) else "",
						quantile(times, 0.5)
					)
				)
			end
		end
		if #row > 0 then
			print(string.format("  %-12s %s", rr.id, table.concat(row, "  ")))
		end
	end
	print("  (class L<most layers> cracked/run [kick: reservation timed out; args: reports refused; half: lines")
	print("   that appeared part-melted; burst-: cracked without every layer bursting on the server] median s)")
	gate(totals.cracked == all, string.format("flow    every block cracks: %d/%d", totals.cracked, all))
	gate(totals.kicked == 0, string.format("flow    no reservation timeout while tracing: %d", totals.kicked))
	gate(totals.args == 0, string.format("flow    no report refused for its arguments: %d", totals.args))
	gate(
		totals.half == 0,
		string.format("flow    every line starts whole: %d layers appeared part-melted", totals.half)
	)
	gate(
		totals.startMax == 0 and totals.newLayers > 0,
		string.format(
			"flow    a new layer melts nothing in its first %.2f s (instant layers %.2f s) under a carried-over drag: most melted %.3f over %d new layers",
			CARRY_WINDOW,
			Trace.BURST_GRACE + Trace.INSTANT_WARMUP,
			totals.startMax,
			totals.newLayers
		)
	)
	print(string.format("  drift re-syncs (client and server melts differed by more than SYNC_GAP): %d", totals.drift))
	gate(
		totals.missingBursts == 0,
		string.format("flow    every layer bursts on the server: %d blocks not", totals.missingBursts)
	)
end

-- ICE-07-AC1 class times (Seams agent 2026-12-05; docs/notes/ICE-07.md) --------------------------------
-- Every class at its full-speed heat (rev 90: the heat its class seconds are set for; the needed heat
-- thaws slower), speed 1, full line width; blocks of every zone that holds the class, rarities by the
-- class weights, each time divided by its rarity's factor (EconomyLogic.rarityTime), against the class
-- seconds (3/5/7/9/12 s) +- 15 %. Two measures:
--   active  the beam's time on the ice (tests/TraceHand: lands at once on the next open line and keeps
--           the spot's trailing edge on its first open sample) plus R14's move allowance (TRANSITION
--           per line after the first of a layer, LAYER_BURST per layer after the first)
--   mouse   the honest mouse above, from the first sample to the crack (its 0.2 s / 0.4 s waits and
--           every warm-up included): information
-- Gate: the active median of every class (rev 92: R14's dwell budget also leaves out the first line's
-- warm-up; before, Small ran +21 %). The mouse runs 30-60 % over (its waits and every line's warm-up;
-- docs/notes/ICE-07.md).
-- Spec rev 161 (ECO close 2026-12-09): the active hand's median over the class seconds per class, the
-- natural crack mix (ice07) and every forced set (shapes), written to tools/sim/out/thaw_effort.json for
-- economy_sim's crack-shape effort variants (report only; the economy gate keeps the class seconds).
local effort = { natural = {}, shapes = {} }
local function ratio4(x: number): number -- 4 decimals: the file stays byte-stable between runs
	return math.round(x * 10000) / 10000
end
if TIMES_ONLY or wants("ice07") then
	local per = math.max(4, math.floor(BLOCKS / 25))
	print(string.format("== ICE-07 class times: full-speed heat, speed 1, width 1, %d blocks per zone and class", per))
	for _, cls in IceClasses.list do
		local rng = Random.new(SEED * 17 + cls.order)
		local active, mouse = {}, {}
		for _, zone in Biomes.list do
			for i = 1, per do
				local b = rollBlock(rng, zone, cls, nil)
				if not b then
					break
				end
				local t = thawOf(b, b.full, 1, 1, nil)
				local f = EconomyLogic.rarityTime(b.rarity)
				local s = withTool(
					TraceLogic.state(
						t.layers,
						t.scale,
						t.need,
						TraceLogic.serverContact(t.thick, t.zone),
						false,
						t.initial
					),
					t
				)
				local used = TraceHand.trace(s, { seconds = 900 })
				local moves = Trace.LAYER_BURST * (#t.layout - 1)
				for _, layer in t.layout do
					moves += Trace.TRANSITION * math.max(0, #layer - 1)
				end
				table.insert(active, (if TraceLogic.complete(s) then used + moves else 900) / f)
				local secs = honest(Random.new(cls.order * 1000 + i), t, "mouse", 900, nil)
				table.insert(mouse, (secs or 900) / f)
			end
		end
		local target = EconomyLogic.baseSeconds(cls.id, nil)
		local function row(name, list)
			local median = quantile(list, 0.5)
			return #list > 0 and math.abs(median - target) <= target * 0.15,
				string.format(
					"ice07   %-6s %-6s median %.2f s (%+.0f %%), p10 %.2f, p90 %.2f over %d blocks (target %d s +- 15 %%)",
					cls.id,
					name,
					median,
					100 * (median - target) / target,
					quantile(list, 0.1),
					quantile(list, 0.9),
					#list,
					target
				)
		end
		local okA, textA = row("active", active)
		local _, textM = row("mouse", mouse)
		if #active > 0 then
			effort.natural[cls.id] = ratio4(quantile(active, 0.5) / target)
		end
		gate(okA, textA)
		print("  info " .. textM)
	end
end

-- Spec rev 161 (crack shapes, Logic/SeamShapes): the ICE-07 class times with every layer forced to one
-- crack set and shape kind (SeamShapes.force), so each shape's effort is measured on its own: a shape's
-- path is seam length like a line's, and the width rule (IceLogic.thaw: dwell budget over the layout's
-- screen length) keeps the time on the class's. Gate: the active hand (TraceHand, with the line and
-- layer moves) within ICE-07's +- 15 % for every set and kind, and (rev 161d) on the small-star cluster
-- the slipping mouse's median at most SLIP_RATIO x the honest mouse's. The slip ratio of the other sets is
-- information (forced to one set, circles, ovals and squares measure 1.47-1.59 at plain; rev 161f's
-- irregular squares about +0.03, a cluster's 1.51 mean; `--check` gates the natural mix); the honest
-- mouse is information. `fit`:
-- the share of layers that drew the forced set (a shape set that does not fit a face falls back).
if wants("shapes") then
	local per = math.max(2, math.floor(BLOCKS / 100))
	local VARIANTS = { { "lines", nil } }
	for _, kind in IceLogic.SHAPE_KINDS do
		table.insert(VARIANTS, { "big", kind })
		if kind ~= "parasol" and (not Trace.SHAPE_MIN[kind] or kind == "star") then
			table.insert(VARIANTS, { "cluster", kind })
		end
	end
	print(string.format("== rev 161 shapes: ICE-07 class times per crack set, %d blocks per zone and class", per))
	for _, v in VARIANTS do
		SeamShapes.force.regime, SeamShapes.force.kind = v[1], v[2]
		local name = v[1] .. (if v[2] then ":" .. v[2] else "")
		for _, cls in IceClasses.list do
			local rng = Random.new(SEED * 23 + cls.order)
			local active, mouse, slip = {}, {}, {}
			local layers, fit, perim = 0, 0, 0
			for _, zone in Biomes.list do
				for i = 1, per do
					local b = rollBlock(rng, zone, cls, nil)
					if not b then
						break
					end
					local t = thawOf(b, b.full, 1, 1, nil)
					local f = EconomyLogic.rarityTime(b.rarity)
					for _, layer in t.layout do
						layers += 1
						if IceLogic.regimeOf(layer) == v[1] then
							fit += 1
						end
						for _, seam in layer do
							if seam.shape then
								perim += seam.length
							end
						end
					end
					local s = withTool(
						TraceLogic.state(
							t.layers,
							t.scale,
							t.need,
							TraceLogic.serverContact(t.thick, t.zone),
							false,
							t.initial
						),
						t
					)
					local used = TraceHand.trace(s, { seconds = 900 })
					local moves = Trace.LAYER_BURST * (#t.layout - 1)
					for _, layer in t.layout do
						moves += Trace.TRANSITION * math.max(0, #layer - 1)
					end
					table.insert(active, (if TraceLogic.complete(s) then used + moves else 900) / f)
					local secs = honest(Random.new(cls.order * 1000 + i), t, "mouse", 900, nil)
					table.insert(mouse, (secs or 900) / f)
					-- rev 161d: the slipping mouse on this set (its median against the mouse's: SLIP_RATIO)
					local slipped = honest(Random.new(cls.order * 1000 + i), t, "slip", 900, nil)
					table.insert(slip, (slipped or 900) / f)
				end
			end
			local target = EconomyLogic.baseSeconds(cls.id, nil)
			local median = quantile(active, 0.5)
			if #active > 0 then
				effort.shapes[name] = effort.shapes[name] or {}
				effort.shapes[name][cls.id] = ratio4(median / target)
			end
			local slipRatio = quantile(slip, 0.5) / math.max(quantile(mouse, 0.5), 1e-6)
			gate(
				#active > 0
					and math.abs(median - target) <= target * 0.15
					and (name ~= "cluster:star" or slipRatio <= SLIP_RATIO),
				string.format(
					"shapes  %-15s %-6s active median %.2f s (%+.0f %%), mouse %.2f s (%+.0f %%), slip %.2f x mouse, fit %3.0f %%, shape path %.1f u/block, %d blocks (target %d s +- 15 %%)",
					name,
					cls.id,
					median,
					100 * (median - target) / target,
					quantile(mouse, 0.5),
					100 * (quantile(mouse, 0.5) - target) / target,
					slipRatio,
					100 * fit / math.max(1, layers),
					perim / math.max(1, #active),
					#active,
					target
				)
			)
		end
	end
	SeamShapes.force.regime, SeamShapes.force.kind = nil, nil
end
-- Write what ran; a section that did not run keeps the file's earlier numbers.
if not flag("no-write") and (next(effort.natural) or next(effort.shapes)) then
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local path = "tools/sim/out/thaw_effort.json"
	local old = if fs.isFile(path) then serde.decode("json", fs.readFile(path)) else {}
	local out = {
		note = "active hand median / class seconds (trace_sim ICE-07 hand, natural mix and forced crack sets; rev 161)",
		blocks = BLOCKS,
		seed = SEED,
		natural = if next(effort.natural) then effort.natural else old.natural,
		shapes = if next(effort.shapes) then effort.shapes else old.shapes,
	}
	if not fs.isDir("tools/sim/out") then
		fs.writeDir("tools/sim/out")
	end
	fs.writeFile(path, serde.encode("json", out, true))
	print("  thaw effort written to " .. path)
end

-- Times ----------------------------------------------------------------------------------------------
if TIMES_ONLY or wants("times") then
	local zone = Biomes.list[#Biomes.list]
	local heat = IceLogic.heaterHeat(#EconomyData.heaters)
	local kitFlags = {}
	for k in KIT do
		kitFlags[k] = true
	end
	local cases = {
		{ name = "with synergies", width = EconomyLogic.lineWidth(Economy.BEAM_MAX, kitFlags) },
		{ name = "without synergies", width = EconomyLogic.lineWidth(Economy.BEAM_MAX, nil) },
	}
	local per = math.max(5, math.floor(BLOCKS / 10))
	-- the fully kitted top player on the rarest block: rev 136's times table (segments twice as long, rarity
	-- factors 1 .. 12; docs/notes/ECONOMY-PASS-136.md), measured 134.8 s; rev 69's owner target was ~45 s
	local TOP = {
		rarity = Rarities.list[#Rarities.list].id,
		cls = IceClasses.list[#IceClasses.list].id,
		target = 135,
		tol = 0.15,
	}
	local topMedian = nil
	for _, case in cases do
		print(
			string.format(
				"== times: %s, top heater (%d), Beam %d, width %.3f, mouse, %d blocks per cell",
				zone.id,
				heat,
				Economy.BEAM_MAX,
				case.width,
				per
			)
		)
		for _, r in Rarities.list do
			local row = {}
			for _, cls in IceClasses.list do
				local rng = Random.new(SEED * 31 + r.tier * 7 + cls.order)
				local times = {}
				for i = 1, if (cls.weights[r.tier] or 0) > 0 then per else 0 do
					local b = rollBlock(rng, zone, cls, r.id)
					if not b then
						break
					end
					local t = thawOf(b, heat, EconomyLogic.speedFactor(nil), case.width, nil)
					local secs = honest(Random.new(i), t, "mouse", 900, nil)
					table.insert(times, secs or 900)
				end
				if #times > 0 then
					local median = quantile(times, 0.5)
					table.insert(row, string.format("%s %.1f/%.1f", cls.id, median, quantile(times, 0.9)))
					if case == cases[1] and r.id == TOP.rarity and cls.id == TOP.cls then
						topMedian = median
					end
				end
			end
			if #row > 0 then
				print(string.format("  %-12s %s", r.id, table.concat(row, "  ")))
			end
		end
	end
	print(
		"  (median/p90 seconds from the first sample to the crack; rev 136 table: Common Small 3-4 s, Epic Large ~14 s, Divine core ~135 s with the kit)"
	)
	-- Codex full audit 2026-12-04 row 15: the table was information only; the top case is a gate now
	gate(
		topMedian ~= nil and math.abs(topMedian - TOP.target) <= TOP.target * TOP.tol,
		string.format(
			"times   %s %s, top heater with the synergy kit: median %.1f s (target %d s +- %d %%)",
			TOP.rarity,
			TOP.cls,
			topMedian or -1,
			TOP.target,
			TOP.tol * 100
		)
	)
end

-- Zone kits and segments (spec rev 136, the economy pass) --------------------------------------------
-- Kits (Normal mode, no paid boosts):
--   none     Thaw Speed 0, no pets
--   typical  the free (g) player half way through the zone: its Thaw Speed level and the pets' thaw
--            factor (tools/sim/out/thaw_kit.json, written by `node tools/sim/thaw_kit.mjs`; without the
--            file the column is skipped)
--   full     Thaw Speed 20 with the Owl Parliament + Hearth kit (the times section's kit)
--   extreme  the R14 speed cap (40) and the line width floor: every paid boost, Overdrive and talent
local function zoneKits(zi)
	local kitFlags = {}
	for k in KIT do
		kitFlags[k] = true
	end
	local kits = {
		{ name = "none", speed = EconomyLogic.speedFactor(nil), width = EconomyLogic.lineWidth(0, nil) },
	}
	local ok, text = pcall(function()
		return require("@lune/fs").readFile("tools/sim/out/thaw_kit.json")
	end)
	if ok then
		local kit = require("@lune/serde").decode("json", text)
		local z = kit.zones[zi]
		if z and z.beam then
			local w = EconomyLogic.lineWidth(z.beam, nil) / math.max(z.thawBonus or 1, 1)
			table.insert(kits, {
				name = string.format("typical (Thaw Speed %d, pets x%.2f)", z.beam, z.thawBonus or 1),
				speed = EconomyLogic.speedFactor(nil),
				width = math.max(Trace.WIDTH_FLOOR, w),
				typical = true,
			})
		end
	end
	table.insert(kits, {
		name = "full",
		speed = EconomyLogic.speedFactor(nil),
		width = EconomyLogic.lineWidth(Economy.BEAM_MAX, kitFlags),
	})
	return kits
end

-- Segments (R45 rev 136; owner 2026-12-06: "with a Magma Cannon I must not thaw Pine Gorge segments at
-- once"). Per zone k, the strongest tool a player holds while working through it on the pacing path
-- (heater k + 2, bought half way through zone k, at the +100 % Heat cap) and, for the owner's case,
-- the Magma Cannon in Pine Gorge: P on each class the zone holds, and the shortest layer dwell (one
-- steady pass over a layer at the closing pace, TraceLogic.layerDwell; the layer closes at once when
-- it is under Trace.INSTANT_SECONDS on weak ice) at each kit and at the extreme. For comparison, one
-- zone back (heater k + 3, no bonus: P 30-33, weak ice). Gate: with the game's tool
-- (OverheatLogic.tool from the ratio) no layer of a zone is instant with its pacing-path tool, at any
-- kit.
if wants("segments") or ONLY == "zonetimes" then
	local OverheatLogic = env.require(Shared.Logic.OverheatLogic)
	local capBonus = EconomyData.heat.cap
	print(
		string.format(
			"== segments: shortest layer dwell (s) by zone, class lowest rarity, 6 seeds; instant only on weak ice (P >= %d) under %.1f s",
			OverheatLogic.INSTANT_FROM,
			Trace.INSTANT_SECONDS
		)
	)
	local extreme = { name = "extreme", speed = Economy.SPEED_CAP, width = Trace.WIDTH_FLOOR }
	local instantCells, cells = 0, 0
	local function row(zi, heater, bonus, label, gated)
		local zone = Biomes.list[zi]
		local heat = math.floor(IceLogic.heaterHeat(heater) * (1 + bonus) + 1e-6)
		local kits = zoneKits(zi)
		table.insert(kits, extreme)
		local parts, shortest = {}, {}
		for _, cls in IceClasses.list do
			local need = IceLogic.requiredHeat(zone.id, cls.id)
			local cap = EconomyData.zones[zi].spawnCaps and EconomyData.zones[zi].spawnCaps[cls.id]
			if heat >= need and cap ~= 0 then
				local rarity = nil
				for ri, r in Rarities.list do
					if (cls.weights[ri] or 0) > 0 and #IceLogic.allowed(zone.id, r.id, cls.id) > 0 then
						rarity = r.id
						break
					end
				end
				local rng = Random.new(zi * 1000 + cls.order)
				local mins = {}
				local ratio = 0
				for ki, kit in kits do
					local best = math.huge
					for _ = 1, 6 do
						local b = rarity and rollBlock(rng, zone, cls, rarity)
						if b then
							local t = thawOf(b, heat, kit.speed, kit.width, nil)
							ratio = t.ratio
							local s = TraceLogic.state(t.layers, t.scale, t.need, 0.1, false, t.initial)
							local tool = OverheatLogic.tool({ zone = zone.id, ratio = t.ratio })
							TraceLogic.setTool(s, tool, 1)
							-- Use the live spot rule on every layer.
							local popped = false
							for li = 1, #t.layers do
								local d = TraceLogic.layerDwell(s, li)
								best = math.min(best, d)
								popped = popped or TraceLogic.instant(s, li)
							end
							if gated then
								cells += 1
								if popped then
									instantCells += 1
								end
							end
						end
					end
					mins[ki] = best
					shortest[ki] = math.min(shortest[ki] or math.huge, best)
				end
				local cell = {}
				for ki in kits do
					table.insert(cell, string.format("%.2f", mins[ki]))
				end
				table.insert(parts, string.format("%s P %.1f: %s", cls.id, ratio, table.concat(cell, "/")))
			end
		end
		local names, best = {}, {}
		for ki, kit in kits do
			table.insert(names, (kit.name:match("^(%w+)")))
			table.insert(best, string.format("%.2f", shortest[ki] or math.huge))
		end
		print(
			string.format(
				"  zone %d %-8s %-22s heat %-9d shortest %s %s",
				zi,
				zone.id,
				label,
				heat,
				table.concat(names, "/"),
				table.concat(best, "/")
			)
		)
		print("      " .. table.concat(parts, "  "))
	end
	local H = #EconomyData.heaters
	for zi = 1, #Biomes.list do
		local h = math.min(zi + 2, H)
		row(zi, h, capBonus, string.format("heater %d +%d %%", h, capBonus * 100), true)
		if zi == 4 then
			row(zi, 5, 0, "Magma Cannon +0 %", true)
			row(zi, 5, capBonus, string.format("Magma Cannon +%d %%", capBonus * 100), true)
		end
		if zi + 3 <= H then
			row(zi, zi + 3, 0, string.format("one zone back: heater %d", zi + 3), false)
		end
	end
	gate(
		instantCells == 0,
		string.format(
			"segments no instant layer with the pacing-path tool (heater k + 2 at +%d %% Heat, Magma in Pine) at any kit: %d of %d blocks",
			capBonus * 100,
			instantCells,
			cells
		)
	)
end

-- Zone times (spec rev 136; `--only zonetimes`, information): the owner's times table. Every zone and
-- rarity on its typical block (the class that most often holds that rarity on a fresh spawn: spawn
-- weight x the class pool share, the zone's caps), at the block's full-speed heat (P = 1: R14's class
-- time; a stronger heater only eases Small and Medium blocks from P 4, see the segments), the honest
-- mouse, median s from the first sample to the crack, at the three kits above.
if ONLY == "zonetimes" then
	local per = math.max(4, math.floor(BLOCKS / 50))
	print(
		string.format("== zone times: P = 1, Normal, mouse, %d blocks per cell (median s): none / typical / full", per)
	)
	for zi, zone in Biomes.list do
		local kits = zoneKits(zi)
		local names = {}
		for _, kit in kits do
			table.insert(names, kit.name)
		end
		print(string.format("  zone %d %s: %s", zi, zone.id, table.concat(names, " / ")))
		for ri, r in Rarities.list do
			local typical, weight = nil, 0
			for _, cls in IceClasses.list do
				local cap = EconomyData.zones[zi].spawnCaps and EconomyData.zones[zi].spawnCaps[cls.id]
				local sum = 0
				for _, w in cls.weights do
					sum += w
				end
				local w = (cls.spawnWeight or 1) * (cls.weights[ri] or 0) / math.max(sum, 1e-9)
				if cap ~= 0 and w > weight and #IceLogic.allowed(zone.id, r.id, cls.id) > 0 then
					typical, weight = cls, w
				end
			end
			if typical then
				local cells = {}
				for ki, kit in kits do
					local rng = Random.new(SEED * 13 + zi * 100 + ri * 7 + ki)
					local times = {}
					for i = 1, per do
						local b = rollBlock(rng, zone, typical, r.id)
						if b then
							local t = thawOf(b, b.full, kit.speed, kit.width, nil)
							table.insert(times, honest(Random.new(i), t, "mouse", 1800, nil) or 1800)
						end
					end
					table.insert(cells, string.format("%.1f", quantile(times, 0.5)))
				end
				print(string.format("    %-12s %-6s %s", r.id, typical.id, table.concat(cells, " / ")))
			end
		end
	end
end

-- Re-freeze window (R19 / R20; review 2026-12-08 medium 2, spec rev 139; `--only refreeze`, a gate). A
-- pet that got away re-freezes into its owner's personal block: the species' minimum class, thaw factor
-- EconomyData refreeze.thawFactor, gone after EconomyLogic.refreezeSeconds (was a literal 90 s). Per
-- zone, rarity and re-frozen class its pool makes (a species of that rarity in any class the zone
-- spawns, re-frozen into its minimum class; the block keeps the size rolled for the class it came
-- from), the honest mouse's seconds from the first sample to the crack: at the block's full-speed Heat
-- (P = 1) with no kit and with the typical kit (tools/sim/out/thaw_kit.json), and at the block's needed
-- Heat with no kit (the weakest owner who may hold it: R14's Heat part slows the melt below P = 1).
-- Gates: in every cell the no-kit P90 at P = 1 x REFREEZE_MARGIN + REFREEZE_WALK (the walk back to the
-- block and the focus entry) fits in the window, and so does the no-kit P90 at the needed Heat +
-- REFREEZE_WALK (no margin: the weakest owner still finishes). The summary is the worst cell of each
-- class x rarity.
local REFREEZE_MARGIN, REFREEZE_WALK = 1.25, 10
if ONLY == "refreeze" then
	local per = math.max(6, math.floor(BLOCKS / 25))
	local factor = EconomyLogic.REFREEZE_FACTOR
	local R = EconomyData.refreeze
	print(
		string.format(
			"== re-freeze window: thaw factor %g, window max(%d s, %g x expected); mouse, %d blocks per cell, P90 s",
			factor,
			R.windowMin,
			R.windowFactor,
			per
		)
	)
	print("  zone rarity       class  window  expected  none P1  typical P1  none at need  margin")
	local summary = {} -- "cls|rarity" -> worst cell
	local cellsN, failed, failedNeed = 0, 0, 0
	for zi, zone in Biomes.list do
		local kits = zoneKits(zi)
		local none, typical = kits[1], nil
		for _, k in kits do
			if k.typical then
				typical = k
			end
		end
		for ri, r in Rarities.list do
			local byCls = {}
			for _, cls in IceClasses.list do
				local cap = EconomyData.zones[zi].spawnCaps and EconomyData.zones[zi].spawnCaps[cls.id]
				if cap ~= 0 and (cls.weights[ri] or 0) > 0 then
					for _, sp in IceLogic.allowed(zone.id, r.id, cls.id) do
						local rc = IceLogic.minClass(sp.id)
						byCls[rc] = byCls[rc] or {}
						table.insert(byCls[rc], { sp = sp.id, from = cls.id })
					end
				end
			end
			for _, rcls in IceClasses.list do
				local list = byCls[rcls.id]
				if list then
					local need = IceLogic.requiredHeat(zone.id, rcls.id)
					local full = IceLogic.fullHeat(rcls.id, need)
					local function p90(kit, heat, salt)
						local rng = Random.new(SEED * 17 + zi * 1000 + ri * 10 + rcls.order + salt)
						local times = {}
						for i = 1, per do
							local pick = list[rng:NextInteger(1, #list)]
							local roll = {
								sp = pick.sp,
								rarity = r.id,
								sz = IceLogic.rollSize(pick.from, rng),
								cls = rcls.id,
							}
							local size = IceLogic.blockFor(zone.id, roll)
							local t = IceLogic.thaw({
								rarity = r.id,
								seed = rng:NextInteger(1, 2 ^ 30),
								cls = rcls.id,
								biome = zone.id,
								need = need,
								heat = heat,
								speed = kit.speed,
								width = kit.width,
								factor = factor,
								assist = ThawAssist.player(nil),
								face = Vector2.new(size.X, size.Y),
							})
							table.insert(times, honest(Random.new(i * 31 + ri), t, "mouse", 1800, nil) or 1800)
						end
						return quantile(times, 0.9)
					end
					local window = EconomyLogic.refreezeSeconds(rcls.id, r.id, factor)
					local expected = EconomyLogic.refreezeExpected(rcls.id, r.id, factor)
					local atFull = p90(none, full, 0)
					local atTypical = if typical then p90(typical, full, 1) else nil
					local atNeed = p90(none, need, 2)
					local margin = window / (atFull + REFREEZE_WALK)
					local okFull = atFull * REFREEZE_MARGIN + REFREEZE_WALK <= window
					local okNeed = atNeed + REFREEZE_WALK <= window
					local ok = okFull and okNeed
					cellsN += 1
					if not okFull then
						failed += 1
					end
					if not okNeed then
						failedNeed += 1
					end
					print(
						string.format(
							"  %d    %-12s %-6s %5d   %7.1f   %7.1f   %10s   %12.1f   %5.2f%s",
							zi,
							r.id,
							rcls.id,
							window,
							expected,
							atFull,
							if atTypical then string.format("%.1f", atTypical) else "-",
							atNeed,
							margin,
							if ok then "" else "  FAIL"
						)
					)
					local key = rcls.id .. "|" .. r.id
					local s = summary[key]
					if not s then
						s = { cls = rcls, rarity = r, ri = ri, window = window, expected = expected, full = 0, typ = 0, need = 0 }
						summary[key] = s
					end
					s.full = math.max(s.full, atFull)
					s.typ = math.max(s.typ, atTypical or 0)
					s.need = math.max(s.need, atNeed)
				end
			end
		end
	end
	local rows = {}
	for _, s in summary do
		table.insert(rows, s)
	end
	table.sort(rows, function(a, b)
		if a.cls.order ~= b.cls.order then
			return a.cls.order < b.cls.order
		end
		return a.ri < b.ri
	end)
	print("  summary (worst zone): class rarity window expected | no kit P1, typical P1, no kit at need (P90 s) | window / (no kit P1 + walk)")
	for _, s in rows do
		print(
			string.format(
				"    %-6s %-12s %4d s  %6.1f s | %6.1f  %6.1f  %6.1f | %4.2f (90 s before: %4.2f)",
				s.cls.id,
				s.rarity.id,
				s.window,
				s.expected,
				s.full,
				s.typ,
				s.need,
				s.window / (s.full + REFREEZE_WALK),
				90 / (s.full + REFREEZE_WALK)
			)
		)
	end
	gate(
		failed == 0,
		string.format(
			"refreeze no-kit P90 at full-speed Heat x %.2f + %d s walk fits in the window: %d of %d cells short",
			REFREEZE_MARGIN,
			REFREEZE_WALK,
			failed,
			cellsN
		)
	)
	gate(
		failedNeed == 0,
		string.format(
			"refreeze no-kit P90 at the needed Heat + %d s walk fits in the window: %d of %d cells short",
			REFREEZE_WALK,
			failedNeed,
			cellsN
		)
	)
end

-- Overheat (OVH-01-AC2, GAME_SPEC R42 / R43, rev 106 / rev 114; `--only overheat`, also in a full run) --
-- Zones 2-8, modes Low / Normal / Overdrive, the plain level, P 1..3 (the fair band). Each attempt's
-- client melt (its zone's tool and meter, the mode's corridor and seconds per spot) records its
-- samples; the server replays them in reports of Trace.MAX_REPORT at the same contact (Systems/Ice:
-- the client's corridor contact clamped to TraceLogic.serverCorridor). Players:
--   steady   the honest mouse (60 fps, 80 px per unit)
--   touch    the honest touch hand (30 px per unit, lifts between lines)
--   hz240    the honest mouse sampled at 240 Hz (each frame's stroke split in four)
--   shaky    the honest mouse with 6 px of jitter (wobble)
--   novice   the honest mouse plus 2 one-second sweeps off the lines per layer (modelled)
--   still    the same, the 2 seconds held still at one point (rev 125: a still miss counts too)
--   chaos    random strokes over the face (the chaos abuse above) at the desktop view (105 px per unit)
--   chaosPh  the same at the phone view (34 px per unit: the MIN_PX floor makes the corridor wider)
--   chaosMax the same at the widest corridor a report can carry (the server bound)
-- Rev 149: paired still holds from the same mid-attempt state, on cleared ice (a closed line or
-- stretch) and on bare ice off every line, until the overheat.
-- Gates: client and server meters within 2 % of capacity at every report and the same overheat
-- report (parity); the steady mouse never overheats in Normal; the careful hands (whose target is
-- always an open spot: they never idle on cleared ice) never overheat in any mode; a still hold on
-- cleared ice always overheats, never later than the paired hold off every line; chaos at the desktop view overheats in
-- at least CHAOS_OVER of attempts in zones 2-8 in every mode and melts out at most CHAOS_DONE; at the
-- phone view at least PHONE_OVER in Normal and Overdrive. Reported (playtest values): every rate per
-- zone, class, mode and player (tools/sim/out/overheat_rates.json), chaosMax and the phone in Low, and
-- the novice's Amber Medium rate in Normal over NOVICE_N blocks (target under 10 %).
if not TIMES_ONLY and (wants("overheat") or flag("overheat")) then
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local OverheatLogic = env.require(Shared.Logic.OverheatLogic)
	local MODES = { "low", "normal", "overdrive" }
	local ZONES = {}
	for _, b in Biomes.list do
		if OverheatLogic.zoneCapacity(b.id) > 0 then
			table.insert(ZONES, b)
		end
	end
	local per = math.max(2, math.floor(BLOCKS / 75))
	local CHAOS_OVER, CHAOS_DONE, PHONE_OVER, NOVICE_N = 0.95, 0.05, 0.7, 40
	print(
		string.format(
			"== overheat: zones 2-8 x classes x modes, %d blocks per cell, players steady/touch/hz240/shaky/novice/chaos",
			per
		)
	)
	-- the attempt being recorded: its client state, samples and the meter after each full report
	local rec = nil
	local baseSample = TraceLogic.sample
	local function recordSample(s, u, v, dt)
		-- A synthetic frame may contain four 240 Hz substeps plus a lift. Stop
		-- recording at the exact substep that overheated, even at a packet edge.
		if rec and s == rec.client and s.meter and s.meter.over then
			return
		end
		baseSample(s, u, v, dt)
		local r = rec
		if r and s == r.client then
			local f = r.flat
			table.insert(f, u)
			table.insert(f, v)
			table.insert(f, dt)
			if (#f // 3) % Trace.MAX_REPORT == 0 then
				table.insert(r.heats, if s.meter then s.meter.heat else 0)
			end
		end
	end
	TraceLogic.sample = recordSample
	local function toolState(t, contact, mode)
		local s = TraceLogic.state(t.layers, t.scale, t.need, contact, false, t.initial)
		TraceLogic.setTool(s, OverheatLogic.tool({ zone = t.biome, ratio = t.ratio }), 1)
		TraceLogic.setMode(s, mode)
		if t.measureDemand and s.meter then
			-- Only the offline probe uncaps the meter. Keep the same path,
			-- corridor and miss costs so the full heat load can be measured.
			s.meter.cap = 1e6
		end
		return s
	end
	-- the client's corridor contact at `ppu` (BeamController: TraceLogic.corridor, within the bound);
	-- nil: the widest a report can carry (a forged one is clamped to it)
	local function contactOf(t, ppu, mode)
		local probe = toolState(t, 0, mode)
		local bound = TraceLogic.serverCorridor(t.thick, t.zone, probe.cmult)
		if not ppu then
			return bound
		end
		local c = math.min(TraceLogic.contact(t.thick, ppu, t.zone), TraceLogic.serverContact(t.thick, t.zone))
		return math.min(TraceLogic.corridor(c, t.thick, ppu, probe.cmult), bound)
	end
	-- One attempt: `play(client)` drives the client; then the server replays its reports.
	local function attempt(t, mode, ppu, play)
		local client = toolState(t, contactOf(t, ppu, mode), mode)
		rec = { client = client, flat = {}, heats = {} }
		play(client)
		local r = rec
		rec = nil
		local server = toolState(t, client.contact, mode)
		local worst, sOverAt = 0, nil
		local flat = r.flat
		local reports = math.ceil((#flat // 3) / Trace.MAX_REPORT)
		for i = 1, reports do
			local a = (i - 1) * Trace.MAX_REPORT * 3 + 1
			local chunk = table.move(flat, a, math.min(#flat, a + Trace.MAX_REPORT * 3 - 1), 1, {})
			TraceLogic.replay(server, chunk, 1e9)
			local ch = r.heats[i]
			if ch and server.meter then
				worst = math.max(worst, math.abs(ch - server.meter.heat) / server.meter.cap)
			end
			if server.meter and server.meter.over and not sOverAt then
				sOverAt = i
			end
		end
		local over = client.meter ~= nil and client.meter.over
		if server.meter then
			worst = math.max(worst, math.abs(client.meter.heat - server.meter.heat) / server.meter.cap)
		end
		return {
			over = over,
			done = TraceLogic.complete(client),
			worst = worst,
			peak = if client.meter then client.meter.peak else 0,
			-- the client stops at its overheat, so the server's last report is the one that overheats
			same = (sOverAt ~= nil) == over and (not over or sOverAt == reports),
		}
	end
	local HONEST_LIMIT = 300
	local function stopOnOver(s)
		return s.meter ~= nil and s.meter.over
	end
	-- an honest player through `honest` (MAKE hands it the recorded state; TICK ends it at an overheat)
	local function honestPlay(t, style, seed, ppu, mode)
		return attempt(t, mode, ppu, function(client)
			MAKE = function()
				return client
			end
			TICK = stopOnOver
			honest(Random.new(seed), t, style, HONEST_LIMIT, nil)
			MAKE, TICK = nil, nil
		end)
	end
	-- a 240 Hz mouse: the steady mouse's path, each frame's stroke fed as four samples
	local function hz240Play(t, seed, mode)
		return attempt(t, mode, 80, function(client)
			local last = nil
			TraceLogic.sample = function(s, u, v, dt)
				if s == client and dt > 0 and last then
					local lu, lv = last[1], last[2]
					for k = 1, 4 do
						recordSample(s, lu + (u - lu) * k / 4, lv + (v - lv) * k / 4, dt / 4)
					end
				else
					recordSample(s, u, v, dt)
				end
				if s == client then
					last = if dt == Trace.LIFT then nil else { u, v }
				end
			end
			MAKE = function()
				return client
			end
			TICK = stopOnOver
			honest(Random.new(seed), t, "mouse", HONEST_LIMIT, nil)
			TraceLogic.sample = recordSample
			MAKE, TICK = nil, nil
		end)
	end
	-- the modelled novice: the honest mouse, and on each layer two one-second sweeps in a random
	-- direction at 1.5 units/s (from 0.5 s into the layer, 1.2 s apart), lifted before and after.
	-- `holdStill` (rev 125, owner 2026-12-06: "it must count the overheat in that case too"): the same two
	-- seconds held still at a random point of the face instead (a hand aiming past the crack)
	local function novicePlay(t, seed, mode, holdStill)
		local rng = Random.new(seed * 3 + 1)
		return attempt(t, mode, 80, function(client)
			local layerSeen, since, swept = 0, 0, 0
			MAKE = function()
				return client
			end
			TICK = function(s, time)
				if stopOnOver(s) then
					return true
				end
				if s.layer ~= layerSeen then
					layerSeen, since, swept = s.layer, time, 0
				end
				if swept < 2 and time - since >= 0.5 + swept * 1.2 then
					swept += 1
					local hx, hy = 1.6 * s.sx, 1.6 * s.sy
					local x, y = (rng:NextNumber() * 2 - 1) * hx, (rng:NextNumber() * 2 - 1) * hy
					local a = rng:NextNumber() * 2 * math.pi
					local speed = if holdStill then 0 else 1.5
					local vx, vy = math.cos(a) * speed, math.sin(a) * speed
					lift(s)
					feed(s, x, y, Trace.START)
					for _ = 1, 60 do
						x, y = x + vx / 60, y + vy / 60
						if math.abs(x) > hx then
							vx = -vx
						end
						if math.abs(y) > hy then
							vy = -vy
						end
						feed(s, x, y, 1 / 60)
						if stopOnOver(s) then
							return true
						end
					end
					lift(s)
				end
				return false
			end
			honest(Random.new(seed), t, "mouse", HONEST_LIMIT, nil)
			MAKE, TICK = nil, nil
		end)
	end
	-- chaos (random strokes, as the abuse above) until the overheat or 120 s, at a view's corridor
	-- (`ppu`: desktop 105, phone 34) or the widest a report can carry (nil)
	local function chaosPlay(t, seed, mode, ppu)
		local rng = Random.new(seed)
		return attempt(t, mode, ppu, function(s)
			local dt = 1 / 60
			local hx, hy = 2 * t.scale.X, 2 * t.scale.Y
			local x, y = (rng:NextNumber() * 2 - 1) * hx, (rng:NextNumber() * 2 - 1) * hy
			feed(s, x, y, Trace.START)
			local time, turn, vx, vy = 0, 0, 0, 0
			while time < 120 and not stopOnOver(s) and not TraceLogic.complete(s) do
				time += dt
				turn -= dt
				if turn <= 0 then
					local a = rng:NextNumber() * 2 * math.pi
					local v = 2 + rng:NextNumber() * 5
					vx, vy = math.cos(a) * v, math.sin(a) * v
					turn = 0.1 + rng:NextNumber() * 0.3
				end
				x, y = x + vx * dt, y + vy * dt
				if math.abs(x) > hx then
					vx = -vx
					x = math.clamp(x, -hx, hx)
				end
				if math.abs(y) > hy then
					vy = -vy
					y = math.clamp(y, -hy, hy)
				end
				feed(s, x, y, dt)
			end
		end)
	end
	local PLAYERS = {
		{
			id = "steady",
			run = function(t, seed, mode)
				return honestPlay(t, "mouse", seed, 80, mode)
			end,
		},
		{
			id = "touch",
			run = function(t, seed, mode)
				return honestPlay(t, "touch", seed, 30, mode)
			end,
		},
		{ id = "hz240", run = hz240Play },
		{
			id = "shaky",
			run = function(t, seed, mode)
				return honestPlay(t, "wobble", seed, 80, mode)
			end,
		},
		{ id = "novice", run = novicePlay },
		{
			id = "still",
			run = function(t, seed, mode)
				return novicePlay(t, seed, mode, true)
			end,
		},
		{
			id = "chaos",
			run = function(t, seed, mode)
				return chaosPlay(t, seed, mode, 105)
			end,
		},
		{
			id = "chaosPh",
			run = function(t, seed, mode)
				return chaosPlay(t, seed, mode, 34)
			end,
		},
		{
			id = "chaosMax",
			run = function(t, seed, mode)
				return chaosPlay(t, seed, mode, nil)
			end,
		},
	}
	local rates = { meta = { blocksPerCell = per, seed = SEED, report = Trace.MAX_REPORT }, cells = {} }
	local parity = { worst = 0, mismatch = 0, attempts = 0 }
	local byPlayerMode = {}
	local amberNovice = { n = 0, over = 0 }
	for zi, biome in ZONES do
		for ci, cls in IceClasses.list do
			local rng = Random.new(SEED * 13 + zi * 101 + ci)
			local blocks = {}
			for _ = 1, per * 4 do
				if #blocks >= per then
					break
				end
				local b = rollBlock(rng, biome, cls, nil)
				if b then
					table.insert(blocks, b)
				end
			end
			for _, mode in MODES do
				for _, pl in PLAYERS do
					local cell =
						{ zone = biome.id, cls = cls.id, mode = mode, player = pl.id, n = 0, over = 0, done = 0 }
					for bi, b in blocks do
						local P = 1 + ((bi * 0.618) % 1) * 2
						local t = thawOf(b, b.full * P, 1, 1, nil)
						t.biome = b.biome
						t.ratio = P
						local handSeed = bi * 7 + zi * 31 + ci
						local res = pl.run(t, handSeed, mode)
						if mode == "overdrive" and (pl.id == "novice" or pl.id == "steady") then
							-- Repeat the same stroke and layout. Beam level changes
							-- the required dwell and therefore the length of exposure.
							cell.demand = cell.demand or {}
							cell.beamDemand = cell.beamDemand or {}
							for _, level in { 0, 5, 10, 15, 20 } do
								local trial = if level == 0
									then t
									else thawOf(b, b.full * P, 1, EconomyLogic.lineWidth(level, nil), nil)
								trial.biome, trial.ratio, trial.measureDemand = b.biome, P, true
								local probe = pl.run(trial, handSeed, mode)
								trial.measureDemand = nil
								assert(probe.done and probe.same and probe.worst <= OverheatLogic.SYNC_GAP)
								if level == 0 then
									table.insert(cell.demand, probe.peak)
									assert(res.over == (probe.peak >= OverheatLogic.zoneCapacity(biome.id) - 1e-9))
								else
									local key = tostring(level)
									cell.beamDemand[key] = cell.beamDemand[key] or {}
									table.insert(cell.beamDemand[key], probe.peak)
								end
							end
						end
						cell.n += 1
						cell.over += if res.over then 1 else 0
						cell.done += if res.done then 1 else 0
						parity.attempts += 1
						parity.worst = math.max(parity.worst, res.worst)
						if res.worst > OverheatLogic.SYNC_GAP + 1e-9 or not res.same then
							parity.mismatch += 1
						end
					end
					if cell.n > 0 then
						table.insert(rates.cells, cell)
						local key = pl.id .. "/" .. mode
						local agg = byPlayerMode[key] or { n = 0, over = 0, done = 0, zones = {} }
						byPlayerMode[key] = agg
						agg.n += cell.n
						agg.over += cell.over
						agg.done += cell.done
						local z = agg.zones[biome.id] or { n = 0, over = 0, done = 0 }
						agg.zones[biome.id] = z
						z.n += cell.n
						z.over += cell.over
						z.done += cell.done
					end
				end
			end
		end
	end
	-- Spec rev 149 (owner 2026-12-08: "if I keep pressing on a section I've already cleared, overheat
	-- for some reason doesn't count"): a beam held still on cleared ice is a miss like one off every
	-- line. Paired holds: the steady mouse traces until the layer shows cleared ice (a closed sample
	-- whose spot is closed, no open spot of any line in the corridor there) at least 0.5 s into the
	-- attempt; from that same state (the same seed and path) it lifts and holds still either there or
	-- on bare ice off every line, until the overheat (at most 10 s). Each attempt's reports also go
	-- through the server replay (parity above).
	local function clearedPoint(s)
		for _, l in s.layers[s.layer] or {} do
			for j, m in l.melt do
				if m >= Trace.CLOSED then
					local px, py = lineAt(l, (j - 0.5) * l.h)
					local u, v = px / s.sx, py / s.sy
					if TraceLogic.onClosed(s, u, v) and not TraceLogic.inCorridor(s, u, v) then
						return u, v
					end
				end
			end
		end
		return nil, nil
	end
	local function barePoint(s, rng)
		for _ = 1, 400 do
			local u, v = rng:NextNumber() * 3.2 - 1.6, rng:NextNumber() * 3.2 - 1.6
			if not TraceLogic.onLine(s, u, v) and not TraceLogic.inCorridor(s, u, v) then
				return u, v
			end
		end
		return nil, nil
	end
	local function heldUntilOver(t, seed, mode, where)
		local rng = Random.new(seed * 5 + 3)
		local out = nil
		local res = attempt(t, mode, 80, function(client)
			MAKE = function()
				return client
			end
			TICK = function(s, time)
				if stopOnOver(s) then
					return true
				end
				if time < 0.5 or out ~= nil then
					return false
				end
				local u, v = clearedPoint(s)
				if not u then
					return false
				end
				if where == "bare" then
					u, v = barePoint(s, rng)
					if not u then
						out = -1 -- no bare point on this face: not counted
						return true
					end
				end
				lift(s)
				-- rev 161: a lift may finish the block's last line (a closed shape has no end samples the
				-- finish leaves out, TraceLogic.finishable), so the block cracks before the hold: not
				-- counted, like a block that melted out first
				if TraceLogic.complete(s) then
					return true
				end
				TraceLogic.sample(s, u, v, Trace.START)
				local held = 0
				while held < 10 and not stopOnOver(s) do
					TraceLogic.sample(s, u, v, 1 / 60)
					held += 1 / 60
				end
				out = if stopOnOver(s) then held else math.huge
				return true
			end
			honest(Random.new(seed), t, "mouse", HONEST_LIMIT, nil)
			MAKE, TICK = nil, nil
		end)
		return out, res
	end
	local clearedHold = { pairs = 0, over = 0, later = 0, skipped = 0, sumCleared = 0, sumBare = 0, worst = 0 }
	for zi, biome in ZONES do
		for ci, cls in IceClasses.list do
			local rng = Random.new(SEED * 19 + zi * 101 + ci)
			local blocks = {}
			for _ = 1, per * 4 do
				if #blocks >= per then
					break
				end
				local b = rollBlock(rng, biome, cls, nil)
				if b then
					table.insert(blocks, b)
				end
			end
			for _, mode in MODES do
				for bi, b in blocks do
					local P = 1 + ((bi * 0.618) % 1) * 2
					local t = thawOf(b, b.full * P, 1, 1, nil)
					t.biome = b.biome
					t.ratio = P
					local seed = bi * 7 + zi * 31 + ci
					local a, ra = heldUntilOver(t, seed, mode, "cleared")
					local bt, rb = heldUntilOver(t, seed, mode, "bare")
					for _, r in { ra, rb } do
						parity.attempts += 1
						parity.worst = math.max(parity.worst, r.worst)
						if r.worst > OverheatLogic.SYNC_GAP + 1e-9 or not r.same then
							parity.mismatch += 1
						end
					end
					if a == nil or bt == nil or a < 0 or bt < 0 then
						clearedHold.skipped += 1 -- melted out first, or no bare point
						continue
					end
					clearedHold.pairs += 1
					if a < math.huge then
						clearedHold.over += 1
						clearedHold.sumCleared += a
						clearedHold.sumBare += math.min(bt, 10)
					end
					if a > bt + 1e-6 then
						clearedHold.later += 1
						clearedHold.worst = math.max(clearedHold.worst, a - bt)
					end
				end
			end
		end
	end
	rates.clearedHold = clearedHold
	TraceLogic.sample = baseSample
	for _, pl in PLAYERS do
		for _, mode in MODES do
			local agg = byPlayerMode[pl.id .. "/" .. mode]
			if agg then
				local parts = {}
				for _, biome in ZONES do
					local z = agg.zones[biome.id]
					if z then
						table.insert(parts, string.format("%s %d%%", biome.id, math.floor(100 * z.over / z.n + 0.5)))
					end
				end
				print(
					string.format(
						"  %-7s %-9s overheat %s (%d/%d), melted out %s  [%s]",
						pl.id,
						mode,
						pct(agg.over, agg.n),
						agg.over,
						agg.n,
						pct(agg.done, agg.n),
						table.concat(parts, ", ")
					)
				)
			end
		end
	end
	-- the novice in Amber Medium, Normal, over NOVICE_N blocks (OVH-01-AC2's playtest value)
	do
		local rng = Random.new(SEED * 17 + 5)
		local amber, medium = nil, nil
		for _, b in Biomes.list do
			if b.id == "amber" then
				amber = b
			end
		end
		for _, c in IceClasses.list do
			if c.id == "medium" then
				medium = c
			end
		end
		TraceLogic.sample = recordSample
		local tries = 0
		while amberNovice.n < NOVICE_N and tries < NOVICE_N * 4 do
			tries += 1
			local b = rollBlock(rng, amber, medium, nil)
			if b then
				local P = 1 + rng:NextNumber() * 2
				local t = thawOf(b, b.full * P, 1, 1, nil)
				t.biome = b.biome
				t.ratio = P
				local res = novicePlay(t, 1000 + tries, "normal")
				amberNovice.n += 1
				amberNovice.over += if res.over then 1 else 0
			end
		end
		TraceLogic.sample = baseSample
	end
	rates.summary = byPlayerMode
	rates.parity = parity
	rates.amberNoviceMediumNormal = amberNovice
	if not fs.isDir("tools/sim/out") then
		fs.writeDir("tools/sim/out")
	end
	fs.writeFile("tools/sim/out/overheat_rates.json", serde.encode("json", rates))
	print("  rates written to tools/sim/out/overheat_rates.json")
	print(
		string.format(
			"  novice (2 one-second sweeps per layer), Amber Medium, Normal: %d/%d overheat (%s; playtest target < 10 %%, reported)",
			amberNovice.over,
			amberNovice.n,
			pct(amberNovice.over, math.max(amberNovice.n, 1))
		)
	)
	gate(
		parity.mismatch == 0,
		string.format(
			"overheat parity: meters within %.0f %% of capacity at every report, the same overheat report (%d attempts, worst %.2f %%, %d off)",
			OverheatLogic.SYNC_GAP * 100,
			parity.attempts,
			parity.worst * 100,
			parity.mismatch
		)
	)
	local steadyN = byPlayerMode["steady/normal"]
	gate(
		steadyN ~= nil and steadyN.over == 0,
		string.format(
			"overheat steady mouse, Normal, zones 2-8: %d/%d overheat (must be 0)",
			if steadyN then steadyN.over else -1,
			if steadyN then steadyN.n else 0
		)
	)
	-- rev 125 (owner: overheat builds faster, a still miss counts): the careful hands (on the lines,
	-- touch, 240 Hz, shaky) never overheat in Low or Normal, and a still miss costs like a sweep (the still
	-- player overheats at least 3/4 as often as the novice, in Normal, and at all)
	local careful, carefulN = 0, 0
	local odDone, odOver, odTotal = 0, 0, 0
	for _, id in { "steady", "touch", "hz240", "shaky" } do
		for _, mode in MODES do
			local agg = byPlayerMode[id .. "/" .. mode]
			if agg and mode == "overdrive" then
				odOver += agg.over
				odDone += agg.done
				odTotal += agg.n
			elseif agg then
				careful += agg.over
				carefulN += agg.n
			end
		end
	end
	gate(
		carefulN > 0 and careful == 0,
		string.format(
			"overheat careful hands (steady, touch, hz240, shaky), Low and Normal, zones 2-8: %d/%d overheat (must be 0)",
			careful,
			carefulN
		)
	)
	-- Overdrive deliberately heats even on target. All careful attempts must
	-- either finish or reach capacity, with both outcomes represented.
	gate(
		odDone > 0 and odOver > 0 and odDone + odOver == odTotal,
		string.format("Overdrive careful hands: %d complete, %d overheat, %d attempts", odDone, odOver, odTotal)
	)
	local stillN, noviceN = byPlayerMode["still/normal"], byPlayerMode["novice/normal"]
	gate(
		stillN ~= nil and noviceN ~= nil and stillN.over > 0 and stillN.over >= 0.75 * noviceN.over,
		string.format(
			"overheat still miss, Normal, zones 2-8: %d/%d overheat, novice (the same time swept) %d/%d (at least 3/4 of it, and some)",
			if stillN then stillN.over else -1,
			if stillN then stillN.n else 0,
			if noviceN then noviceN.over else -1,
			if noviceN then noviceN.n else 0
		)
	)
	-- rev 149: holding still on cleared ice overheats every time, at least as fast as a still miss off
	-- every line from the same state
	gate(
		clearedHold.pairs > 0 and clearedHold.over == clearedHold.pairs and clearedHold.later == 0,
		string.format(
			"overheat cleared ice (rev 149), every mode, zones 2-8: a still hold there overheats in %d/%d pairs, never later than the same hold off every line (%d later, worst %.3f s; mean %.2f s vs %.2f s; %d skipped)",
			clearedHold.over,
			clearedHold.pairs,
			clearedHold.later,
			clearedHold.worst,
			if clearedHold.over > 0 then clearedHold.sumCleared / clearedHold.over else 0,
			if clearedHold.over > 0 then clearedHold.sumBare / clearedHold.over else 0,
			clearedHold.skipped
		)
	)
	local function lowest(agg)
		local zone, rate = "-", 1
		for id, z in agg.zones do
			if z.over / z.n < rate then
				zone, rate = id, z.over / z.n
			end
		end
		return zone, rate
	end
	for _, mode in MODES do
		local agg = byPlayerMode["chaos/" .. mode]
		local zone, rate = "-", 0
		if agg then
			zone, rate = lowest(agg)
		end
		gate(
			agg ~= nil and agg.over >= CHAOS_OVER * agg.n and agg.done <= CHAOS_DONE * agg.n,
			string.format(
				"overheat chaos (desktop view), %s, zones 2-8: %d/%d overheat, %d melted out (lowest zone %s %.0f %%; at least %.0f %% / at most %.0f %%)",
				mode,
				if agg then agg.over else -1,
				if agg then agg.n else 0,
				if agg then agg.done else -1,
				zone,
				rate * 100,
				CHAOS_OVER * 100,
				CHAOS_DONE * 100
			)
		)
	end
	for _, mode in { "normal", "overdrive" } do
		local agg = byPlayerMode["chaosPh/" .. mode]
		local zone, rate = "-", 0
		if agg then
			zone, rate = lowest(agg)
		end
		gate(
			agg ~= nil and agg.over >= PHONE_OVER * agg.n,
			string.format(
				"overheat chaos (phone view), %s, zones 2-8: %d/%d overheat (lowest zone %s %.0f %%; at least %.0f %%)",
				mode,
				if agg then agg.over else -1,
				if agg then agg.n else 0,
				zone,
				rate * 100,
				PHONE_OVER * 100
			)
		)
	end
end

-- Rev 124 (owner 2026-12-06 "there was no overheat, I was just thrown out"): the client/server pipeline
-- (tools/sim/trace_pipe: BeamController's prediction, queue, reports and adopt; Systems/Ice's checks,
-- bank, contact clamp, replay, overheat, hold and re-syncs; Guard's rate limit) under latency, jitter,
-- hitches, refusals, mode switches and a settling camera. Gates: no server overheat unless the client's
-- bar showed at least 90 % first; an honest client never needs the server's hold and its bar trails the
-- server's meter by at most PIPE_GAP; a client whose prediction misses excursions and that reports no
-- meter (the false-overheat class) still sees the bar nearly full before every overheat with the hold,
-- and does not without it (the repro).
if not TIMES_ONLY and wants("pipe") then
	local Pipe = require("./trace_pipe")
	local OverheatLogic = env.require(Shared.Logic.OverheatLogic)
	local PIPE_GAP = 0.15
	local hands = { "mouse", "search", "sweep", "chaos" }
	local function pipeRun(n, extra)
		local rng = Random.new(124)
		local out = { n = 0, over = 0, falseOver = 0, holds = 0, gap = 0, measured = 0, localOnly = 0, dropped = 0, owed = 0 }
		for i = 1, n do
			local biome = Biomes.list[2 + (i - 1) % (#Biomes.list - 1)]
			local cls = IceClasses.list[1 + (i - 1) % 3]
			local ok, roll = pcall(IceLogic.rollClass, biome.id, cls.id, rng)
			if ok and OverheatLogic.zoneCapacity(biome.id) > 0 then
				local size = IceLogic.blockFor(biome.id, roll)
				local need = IceLogic.requiredHeat(biome.id, cls.id)
				local full = IceLogic.fullHeat(cls.id, need)
				local P = ({ 1, 2, 3, 6, 10.5, 30 })[rng:NextInteger(1, 6)]
				local t = IceLogic.thaw({
					rarity = roll.rarity,
					seed = rng:NextInteger(1, 2 ^ 30),
					cls = cls.id,
					biome = biome.id,
					need = need,
					heat = full * P,
					speed = 1,
					width = 1,
					factor = 1,
					assist = ThawAssist.player(nil),
					face = Vector2.new(size.X, size.Y),
				})
				local refuseFrom, refuseFor = rng:NextNumber() * 8, rng:NextNumber() * 2
				local swAt = rng:NextNumber() * 6
				local opts = {
					thaw = t,
					biome = biome.id,
					seed = i,
					ppu = function(now)
						return 50 + 40 * math.abs(math.sin(now * 0.7 + i))
					end,
					fps = ({ 60, 30, 20 })[rng:NextInteger(1, 3)],
					up = rng:NextNumber() * 0.2,
					down = rng:NextNumber() * 0.2,
					jitter = rng:NextNumber() * 0.1,
					hand = hands[1 + (i - 1) % #hands],
					hitch = if rng:NextNumber() < 0.5
						then { every = 1 + rng:NextNumber() * 3, length = rng:NextNumber() * 0.6 }
						else nil,
					refuse = if rng:NextNumber() < 0.5
						then function(now)
							return if now >= refuseFrom and now < refuseFrom + refuseFor then "too far" else nil
						end
						else nil,
					modes = if rng:NextNumber() < 0.5
						then {
							{ at = 0, mode = "low" },
							{ at = swAt, mode = "normal" },
							{ at = swAt + 1, mode = "low" },
						}
						else nil,
					limit = 20,
				}
				for k, v in extra do
					opts[k] = v
				end
				local res = Pipe.run(opts)
				out.n += 1
				out.dropped += res.dropped
				out.owed += res.owedSyncs
				if res.localOnly then
					out.measured += 1
					out.localOnly = math.max(out.localOnly, res.localOnly)
				end
				out.holds += res.holds
				out.gap = math.max(out.gap, res.worstGap)
				if res.overheated then
					out.over += 1
					if res.shownMax < 0.9 then
						out.falseOver += 1
					end
				end
			end
		end
		return out
	end
	print("")
	print("Pipeline (rev 124): client bar vs server meter")
	local plain = pipeRun(120, {})
	gate(
		plain.falseOver == 0 and plain.over > 0,
		string.format(
			"pipe honest: %d/%d overheat, %d without the bar at 90 %% first (none allowed)",
			plain.over,
			plain.n,
			plain.falseOver
		)
	)
	gate(
		plain.holds == 0 and plain.gap <= PIPE_GAP,
		string.format(
			"pipe honest: %d server holds (none), bar at most %.1f %% under the server's meter (at most %.0f %%)",
			plain.holds,
			plain.gap * 100,
			PIPE_GAP * 100
		)
	)
	-- the divergence: the client's prediction melts with its contact x BLIND. Rev 125 (a still miss counts
	-- on both sides, the curve twice as fast): at rev 124's 2.5 the prediction now sees enough of the
	-- server's excursions that no overheat came without the bar at 90 % even without the hold, so the
	-- repro uses 4 (`--blind` to try others)
	local BLIND = opt("blind", 4)
	local blind = pipeRun(60, { blind = BLIND, mute = true })
	local bare = pipeRun(60, { blind = BLIND, mute = true, hold = false })
	gate(
		blind.falseOver == 0 and blind.holds > 0 and bare.falseOver > 0,
		string.format(
			"pipe divergent client (prediction misses excursions, reports no meter): with the hold %d/%d overheat, %d without the bar at 90 %% first (none); without the hold %d (the repro: more than 0)",
			blind.over,
			blind.n,
			blind.falseOver,
			bare.falseOver
		)
	)
	-- Spec rev 160b (Studio batch 2026-12-09 F-a): a report the server never took (Guard's rate limit, a
	-- handler error, bad arguments; Systems/Ice Ice.UNTAKEN) left its melt on the client whenever the drift
	-- stayed under Trace.SYNC_GAP; the next report the server takes now sends its melt back. Every fifth
	-- report dropped before the handler: once every report is answered (the hand lets go for the last 4 s),
	-- no sample of the client's melt stands above the server's; without the re-sync some do (the repro).
	local function dropEvery(seq)
		return seq % 5 == 3
	end
	local owedOn = pipeRun(60, { drop = dropEvery, settle = 4, limit = 10 })
	local owedOff = pipeRun(60, { drop = dropEvery, settle = 4, limit = 10, owed = false })
	gate(
		owedOn.measured >= 20 and owedOn.dropped > 0 and owedOn.localOnly <= 1e-9 and owedOff.localOnly > 1e-9,
		string.format(
			"pipe untaken reports (rev 160b): %d dropped, %d re-syncs, client melt above the server's by at most %.4f on %d settled runs (0 allowed); without the re-sync %.4f (the repro: more than 0)",
			owedOn.dropped,
			owedOn.owed,
			owedOn.localOnly,
			owedOn.measured,
			owedOff.localOnly
		)
	)
end

if CHECK then
	if #failures > 0 then
		print(string.format("FAIL: %d gate(s)", #failures))
		process.exit(1)
	end
	print("PASS: every gate")
end
