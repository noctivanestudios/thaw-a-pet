--!strict
-- Side cracks (spec rev 161, TRC-05; owner 2026-12-09: "When you melt a crack, visually little cracks
-- spread out sideways from it."). Pure (Logic/SideCracks): runs offline (lune run
-- tools/sim/run_specs.luau SideCracks.spec) and in Studio. On real layouts of every zone (lines and
-- closed shapes, as a trace face draws them):
-- * the same cracks every time for a block, layer and line; Low effects keep every second one;
-- * each starts on its line, runs SIDE_ANGLE off it with one kink, SIDE_LENGTH long (or 0.6 of it),
--   keeps SIDE_CLEAR from every line of the layer (its own far parts too) and stays on the face;
-- * about one every SIDE_EVERY of a line; rev 161e: on both sides of an open line about equally,
--   rarely three in a row; a closed shape's run outward, some wholly inside where the shape allows it
--   (never a star's); rev 161d: on small stars (forced star clusters) too, never crossing an arm;
-- * the look (rev 161e, rev 161h): the cleared seam's colour, material, depth and transparency at every
--   stage of its sample (mid-melt and closed, lit or unlit line, every zone's layouts);
-- * the timing (rev 161h, owner 2026-12-09: "If I clear a big crack instantly, the small side cracks
--   appear with a delay of half a second to one second"): shown on the very paint its sample melts past
--   SHOW (START of its length, full within GROW <= 0.08 s; Reduced Motion and Low effects at once), on
--   instant and dwell layers of every zone; a seam cleared at once shows every crack at once; a
--   traceSync that rolls the melt back hides them again;
-- * the width (rev 161e): the scar's, SCAR_WIDTH of the line, always thinner and shorter than a line.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Trace = require(Shared.Config.Trace) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local SeamGeom = require(Shared.Logic.SeamGeom) :: any
local SideCracks = require(Shared.Logic.SideCracks) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local SeamShapes = require(Shared.Logic.SeamShapes) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any

local FRAME = 1 / 60
local CONTACT = 0.06

-- Whether (x, y) lies inside the closed line l (even-odd rule).
local function inside(l: any, x: number, y: number): boolean
	local n = #l.xs
	local yes = false
	for i = 2, n do
		local ax, ay, bx, by = l.xs[i - 1], l.ys[i - 1], l.xs[i], l.ys[i]
		if (ay > y) ~= (by > y) and x < ax + (bx - ax) * (y - ay) / (by - ay) then
			yes = not yes
		end
	end
	return yes
end

-- The drawn layers of a few blocks of every zone (rarer ones: more layers and shapes), and (rev 161d)
-- a few with every layer a cluster of small stars.
local function layersOf(): { { lines: { any }, seams: { any }, scale: Vector2, hx: number, hy: number, tag: string } }
	local out = {}
	for _, b in Biomes.list do
		for seed = 1, 9 do
			-- seeds 7 to 9: forced star clusters (rev 161d: their cracks stay outside the small stars)
			if seed > 6 then
				SeamShapes.force.regime, SeamShapes.force.kind = "cluster", "star"
			end
			local ok, th = pcall(IceLogic.thaw, {
				rarity = if seed % 2 == 0 then "legendary" else "rare",
				seed = seed * 7919 + b.index,
				cls = "medium",
				biome = b.id,
				need = 1,
				heat = 1,
				speed = 1,
				width = 1,
				assist = ThawAssist.player({}),
				face = Vector2.new(6, 4.5),
			})
			SeamShapes.force.regime, SeamShapes.force.kind = nil, nil
			if not ok then
				error(th, 0)
			end
			local s = TraceLogic.state(th.layers, th.scale, th.need, 0.06)
			for li, lines in s.layers do
				table.insert(out, {
					lines = lines,
					seams = th.layers[li],
					scale = th.scale,
					hx = (IceLogic.FACE_HALF - 0.05) * s.sx,
					hy = (IceLogic.FACE_HALF - 0.05) * s.sy,
					tag = `{b.id} seed {seed} layer {li}`,
				})
			end
		end
	end
	return out
end

-- Spec rev 161h: a melt state of one layer's seams with the weak-ice tool (OverheatLogic.INSTANT_FROM),
-- as tests/TracePath: `need` seconds per spot decides whether the layer is instant (rev 105).
local function weakState(seams: { any }, scale: Vector2, need: number): any
	local s = TraceLogic.state({ seams }, scale, need, CONTACT)
	TraceLogic.setTool(s, OverheatLogic.tool({ ratio = OverheatLogic.INSTANT_FROM }), 1)
	return s
end

-- The seconds per spot that give a layer of total line length `len` this dwell (TraceLogic.layerDwell).
local function needFor(len: number, dwell: number): number
	return dwell * 2 * Trace.SPOT / len
end

-- The point at arc `at` of line l (screen-consistent units).
local function pointOn(l: any, at: number): (number, number)
	local xs, ys, cum = l.xs, l.ys, l.cum
	for i = 2, #xs do
		if cum[i] >= at or i == #xs then
			local seg = cum[i] - cum[i - 1]
			local f = if seg > 0 then math.clamp((at - cum[i - 1]) / seg, 0, 1) else 0
			return xs[i - 1] + (xs[i] - xs[i - 1]) * f, ys[i - 1] + (ys[i] - ys[i - 1]) * f
		end
	end
	return xs[1], ys[1]
end

-- A side crack under watch: its clock (BeamController SideFx `from`, SideCracks.Clock) and what the
-- paints showed of it: the first paint its sample reached SHOW, the first it showed (some length, not
-- see-through), the first at full length, and the first wrong paint (a melted crack hidden, a hidden
-- one shown).
type Watch = { c: any, clock: { from: number? }, meltAt: number?, showAt: number?, fullAt: number?, bad: string? }

local function watchOf(d: any, s: any, k: number): { Watch }
	local shape = d.seams[k] and d.seams[k].shape
	local inward = shape ~= nil and shape.kind ~= "star"
	local out: { Watch } = {}
	for _, c in SideCracks.build(s.layers[s.layer], k, 1000 + k, false, d.hx, d.hy, inward) do
		table.insert(out, { c = c, clock = {} })
	end
	return out
end

-- One paint of every watched crack of line l at clock `now`, as BeamController paints them: the line
-- under the beam shows its own (predicted) melt at once (ThawFeel.ease is only for other lines), and
-- paintLine -> stepSide -> SideCracks.frame runs in the paint that draws the sample's melt. `atOnce`:
-- the layer's first paint (a new layer, a framing, a traceSync).
local function paintWatch(l: any, watch: { Watch }, now: number, atOnce: boolean)
	for _, w in watch do
		local m = l.melt[w.c.j]
		local t, a = SideCracks.frame(w.clock, m, now, atOnce, false)
		local shown = t > 0 and a < 1
		if m >= SideCracks.SHOW then
			w.meltAt = w.meltAt or now
			if shown then
				w.showAt = w.showAt or now
			else
				w.bad = w.bad or `hidden at melt {m}`
			end
			if t >= 1 then
				w.fullAt = w.fullAt or now
			end
		elseif shown then
			w.bad = w.bad or `shown at melt {m}`
		end
	end
end

-- Traces line k of state `s` from its start to its end at `pace` units a second, one sample a frame
-- (a landing first), and holds `after` seconds at the end, painting the cracks after every frame from
-- clock `t0` (BeamController.step: the frame's samples, then paintMelt). Returns the clock after the
-- last frame, the samples sent (flat triples) and the clock of the first paint any sample of the line
-- was melted and of the paint the line closed (nil: it did not).
local function tracePass(
	s: any,
	k: number,
	watch: { Watch },
	pace: number,
	after: number,
	t0: number
): (number, { number }, number?, number?)
	local l = s.layers[s.layer][k]
	local now = t0
	local flat: { number } = {}
	local meltAt: number?, clearAt: number? = nil, nil
	local function frame(x: number, y: number, dt: number)
		-- (the beam's point in face units, as BeamController.toFace gives it; lines are screen-consistent)
		local u, v = x / s.sx, y / s.sy
		TraceLogic.sample(s, u, v, dt)
		table.insert(flat, u)
		table.insert(flat, v)
		table.insert(flat, dt)
		if dt > 0 then
			now += dt
		end
		for _, m in l.melt do
			if m > 0 then
				meltAt = meltAt or now
				break
			end
		end
		if l.open <= 0 then
			clearAt = clearAt or now
		end
		paintWatch(l, watch, now, false)
	end
	local x, y = pointOn(l, 0)
	frame(x, y, Trace.START)
	local at = 0
	while at < l.length do
		at = math.min(l.length, at + pace * FRAME)
		x, y = pointOn(l, at)
		frame(x, y, FRAME)
	end
	local held = 0
	while held < after - 1e-9 do
		frame(x, y, FRAME)
		held += FRAME
	end
	return now, flat, meltAt, clearAt
end

-- The layers whose first line can be cleared without bursting the layer (two lines or more).
local function twoLineLayers(): { any }
	local out = {}
	for _, d in layersOf() do
		if #d.seams >= 2 then
			local len = 0
			for _, l in d.lines do
				len += l.length
			end
			local e: any = d
			e.len = len
			table.insert(out, e)
		end
	end
	return out
end

return function(t: any)
	t.test("TRC-05 side cracks: seeded, off the line with a kink, clear of every line, both sides", function()
		local first = ""
		local cracks, closedCracks, lowCount, arc = 0, 0, 0, 0
		-- rev 161e: per side of open lines, runs of three or more on one side, and a closed shape's cracks
		-- inside it (never a star's)
		local left, right, runs3, inner, shapeCracks = 0, 0, 0, 0, 0
		local minA, maxA = math.rad(Trace.SIDE_ANGLE[1]) - 1e-6, math.rad(Trace.SIDE_ANGLE[2]) + 1e-6
		for _, d in layersOf() do
			for k, l in d.lines do
				local seed = 1000 + k
				local shape = d.seams[k] and d.seams[k].shape
				local inward = shape ~= nil and shape.kind ~= "star"
				local list = SideCracks.build(d.lines, k, seed, false, d.hx, d.hy, inward)
				local again = SideCracks.build(d.lines, k, seed, false, d.hx, d.hy, inward)
				local low = SideCracks.build(d.lines, k, seed, true, d.hx, d.hy, inward)
				local tag = `{d.tag} line {k}`
				if #again ~= #list then
					first = if first == "" then `{tag}: not seeded` else first
				end
				-- Low effects: a subset, about half
				lowCount += #low
				for _, c in low do
					local found = false
					for _, o in list do
						if o.rx == c.rx and o.ry == c.ry and o.tx == c.tx and o.ty == c.ty then
							found = true
						end
					end
					if not found then
						first = if first == "" then `{tag}: a Low crack not in the full set` else first
					end
				end
				arc += l.length
				for i, c in list do
					cracks += 1
					if again[i].tx ~= c.tx or again[i].ty ~= c.ty then
						first = if first == "" then `{tag}: crack {i} differs` else first
					end
					-- its root on the line, its sample the one under the root
					local d2, at = math.huge, 0
					for p = 2, #l.xs do
						local q = SeamGeom.pointSeg(c.rx, c.ry, l.xs[p - 1], l.ys[p - 1], l.xs[p], l.ys[p])
						if q < d2 then
							d2 = q
							at = l.cum[p - 1]
						end
					end
					if d2 > 1e-5 or c.j < 1 or c.j > #l.melt then
						first = if first == "" then `{tag}: crack {i} off its line` else first
					end
					-- length and the angle off the line at its root
					local la = math.sqrt((c.kx - c.rx) ^ 2 + (c.ky - c.ry) ^ 2)
					local lb = math.sqrt((c.tx - c.kx) ^ 2 + (c.ty - c.ky) ^ 2)
					local len = la + lb
					if len < 0.6 * Trace.SIDE_LENGTH[1] - 1e-6 or len > Trace.SIDE_LENGTH[2] + 1e-6 then
						first = if first == "" then `{tag}: crack {i} {len} long` else first
					end
					local p = math.max(
						2,
						math.min(
							#l.xs,
							(function()
								for q = 2, #l.xs do
									if l.cum[q] >= at + 1e-9 then
										return q
									end
								end
								return #l.xs
							end)()
						)
					)
					local dx, dy = l.xs[p] - l.xs[p - 1], l.ys[p] - l.ys[p - 1]
					local dl = math.sqrt(dx * dx + dy * dy)
					if dl > 1e-6 and la > 1e-6 then
						local cos = math.abs((dx * (c.kx - c.rx) + dy * (c.ky - c.ry)) / (dl * la))
						local ang = math.acos(math.clamp(cos, -1, 1))
						-- at a corner the root's piece may be either neighbour: allow the turn between
						if (ang < minA - 0.35 or ang > maxA + 0.35) and first == "" then
							first = `{tag}: crack {i} {math.deg(ang)} degrees off its line`
						end
					end
					-- on the face, and SIDE_CLEAR from every other line
					for _, q in { { c.kx, c.ky }, { c.tx, c.ty } } do
						if math.abs(q[1]) > d.hx + 1e-6 or math.abs(q[2]) > d.hy + 1e-6 then
							first = if first == "" then `{tag}: crack {i} leaves the face` else first
						end
					end
					for ok, o in d.lines do
						if ok ~= k then
							for p2 = 2, #o.xs do
								local a = SeamGeom.segSeg(
									c.rx,
									c.ry,
									c.kx,
									c.ky,
									o.xs[p2 - 1],
									o.ys[p2 - 1],
									o.xs[p2],
									o.ys[p2]
								)
								local b = SeamGeom.segSeg(
									c.kx,
									c.ky,
									c.tx,
									c.ty,
									o.xs[p2 - 1],
									o.ys[p2 - 1],
									o.xs[p2],
									o.ys[p2]
								)
								if math.min(a, b) < Trace.SIDE_CLEAR - 1e-6 then
									first = if first == ""
										then `{tag}: crack {i} {math.min(a, b)} from line {ok}`
										else first
								end
							end
						end
					end
					-- never across its own line (rev 161d: a small star's other arms included); from a hair off its
					-- root (rev 161e: the root lies on the line only to float precision)
					local sx = c.rx + (c.kx - c.rx) * SideCracks.ROOT_SKIP
					local sy = c.ry + (c.ky - c.ry) * SideCracks.ROOT_SKIP
					for p2 = 2, #l.xs do
						local ax, ay, bx, by = l.xs[p2 - 1], l.ys[p2 - 1], l.xs[p2], l.ys[p2]
						if
							SeamGeom.crosses(sx, sy, c.kx, c.ky, ax, ay, bx, by)
							or SeamGeom.crosses(c.kx, c.ky, c.tx, c.ty, ax, ay, bx, by)
						then
							first = if first == "" then `{tag}: crack {i} crosses its own line` else first
						end
					end
					-- a closed shape's cracks run outward, or (rev 161e, not a star's) wholly inside it
					if l.closed then
						closedCracks += 1
						local inK, inT = inside(l, c.kx, c.ky), inside(l, c.tx, c.ty)
						if inK and inT and inward then
							inner += 1
						elseif inK or inT then
							first = if first == "" then `{tag}: crack {i} runs into the shape` else first
						end
						if inward then
							shapeCracks += 1
						end
					else
						-- rev 161e: both sides of an open line; the side it reports is the side it lies on
						local lx, ly = l.xs[p] - l.xs[p - 1], l.ys[p] - l.ys[p - 1]
						local cross = lx * (c.ky - c.ry) - ly * (c.kx - c.rx)
						if (cross > 0) ~= (c.side > 0) then
							first = if first == "" then `{tag}: crack {i} reports side {c.side}` else first
						end
						if c.side > 0 then
							left += 1
						else
							right += 1
						end
						if i >= 3 and list[i - 1].side == c.side and list[i - 2].side == c.side then
							runs3 += 1
						end
					end
				end
			end
		end
		print(
			string.format(
				"  rev 161e: open lines %d left, %d right, %d in a third-in-a-row; shapes (not stars) %d of %d cracks inside",
				left,
				right,
				runs3,
				inner,
				shapeCracks
			)
		)
		t.expect(first).toBe("")
		t.expect(cracks > 300 and closedCracks > 30).toBe(true)
		-- both sides about equally, rarely three in a row (only where the other side has no room)
		t.expect(math.abs(left - right) <= 0.1 * (left + right)).toBe(true)
		t.expect(runs3 <= 0.05 * (left + right)).toBe(true)
		-- some cracks inside the shapes that allow it (INWARD where there is room)
		t.expect(inner >= 0.05 * shapeCracks and inner <= SideCracks.INWARD * shapeCracks + 1).toBe(true)
		-- about one every SIDE_EVERY (some left out where lines run close), Low about half
		t.expect(cracks >= 0.55 * arc / Trace.SIDE_EVERY and cracks <= 1.3 * arc / Trace.SIDE_EVERY).toBe(true)
		t.expect(lowCount >= 0.4 * cracks and lowCount <= 0.6 * cracks).toBe(true)
	end)

	t.test("TRC-05 rev 161h side crack look: hidden until SHOW, START at once, full within GROW", function()
		local t0, a0 = SideCracks.look(SideCracks.SHOW - 0.01, 1, false)
		t.expect(t0 == 0 and a0 == 1).toBe(true)
		local tn, an = SideCracks.look(0.9, nil, false)
		t.expect(tn == 0 and an == 1).toBe(true)
		local scar = SideCracks.CHANNEL_ALPHA
		t.expect(scar).toBe(0.12)
		t.expect(SideCracks.RIME_ALPHA).toBe(0.19)
		-- the paint its sample melts: START of it, the branch already has full contrast
		local ts, as = SideCracks.look(SideCracks.SHOW, 0, false)
		t.expect(ts == SideCracks.START and ts > 0 and as == scar).toBe(true)
		local th = SideCracks.look(0.5, SideCracks.GROW / 2, false)
		t.expect(math.abs(th - (SideCracks.START + (1 - SideCracks.START) / 2)) < 1e-9).toBe(true)
		local tf, af = SideCracks.look(0.5, SideCracks.GROW, false)
		t.expect(tf == 1 and af == scar).toBe(true)
		-- owner 2026-12-09: no visible wait; a very short grow at most
		t.expect(SideCracks.GROW > 0 and SideCracks.GROW <= 0.08).toBe(true)
		t.expect(SideCracks.START >= 0.4 and SideCracks.START < 1).toBe(true)
		-- Reduced Motion: all of it at once, no fade
		local tr, ar = SideCracks.look(0.5, 0, true)
		t.expect(tr == 1 and ar == scar).toBe(true)
		-- frame: shown on its first paint at SHOW, settled once grown; Reduced Motion and Low effects
		-- (`atOnce`) at full length and settled at once; hidden and its clock cleared under SHOW
		local c: { from: number? } = {}
		local t1, a1, s1 = SideCracks.frame(c, SideCracks.SHOW, 10, false, false)
		t.expect(t1 == SideCracks.START and a1 == scar and s1 == false and c.from == 10).toBe(true)
		local t2, _, s2 = SideCracks.frame(c, 1, 10 + SideCracks.GROW, false, false)
		t.expect(t2 == 1 and s2 == true).toBe(true)
		local t3, a3, s3 = SideCracks.frame(c, 0.2, 11, false, false)
		t.expect(t3 == 0 and a3 == 1 and s3 == true and c.from == nil).toBe(true)
		local r: { from: number? } = {}
		local t4, a4, s4 = SideCracks.frame(r, 0.6, 12, false, true)
		t.expect(t4 == 1 and a4 == scar and s4 == true).toBe(true)
		local lo: { from: number? } = {}
		local t5, _, s5 = SideCracks.frame(lo, 1, 12, true, false)
		t.expect(t5 == 1 and s5 == true).toBe(true)
	end)

	t.test("Separate cold tips keep their rims but a long gap across a closed join stays thin", function()
		local melt = table.create(48, 1)
		local line: any = { melt = melt, closed = false, h = 0.08, open = 4 }
		melt[1], melt[2], melt[47], melt[48] = 0, 0.97, 0.96, 0
		t.expect(SideCracks.shortGaps(line)).toBe(true)
		line.closed = true
		t.expect(SideCracks.shortGaps(line)).toBe(false)
		melt[2], melt[22] = 1, 0
		t.expect(SideCracks.shortGaps(line)).toBe(true)
		melt[1], melt[47], melt[48], melt[23], melt[24], melt[25] = 1, 1, 1, 0, 0, 0
		t.expect(SideCracks.shortGaps(line)).toBe(false)
	end)

	t.test("Only the last spot of cold samples gets a steady full-width rim", function()
		t.expect(SideCracks.lastSpots(1, 30, 0.08)).toBe(true)
		t.expect(SideCracks.lastSpots(3, 24, 0.08)).toBe(true)
		t.expect(SideCracks.lastSpots(4, 50, 0.08)).toBe(false)
		t.expect(SideCracks.lastSpots(2, 10, 0.08)).toBe(false)
		t.expect(SideCracks.lastSpots(0, 30, 0.08)).toBe(false)
		for _, melt in { 0, 0.5, 0.979 } do
			local rim, rt, core, ct = SideCracks.sampleLook(melt, 7, false, true)
			t.expect(rim == 7 and rt == 0 and core >= 3.5 and core < rim and ct == 0).toBe(true)
			local _, _, _, held = SideCracks.sampleLook(melt, 7, true, true)
			t.expect(held).toBe(SideCracks.DIM_CORE)
		end
		local _, _, _, closed = SideCracks.sampleLook(1, 7, false, true)
		t.expect(closed).toBe(1)
	end)

	t.test("Open tips stay legible up to the final cut without widening the target", function()
		for _, w in { 0.06, 0.12, 0.23 } do
			local rim, _, core, alpha = SideCracks.sampleLook(0.979, w, false)
			t.expect(rim <= w and core < rim and core >= w * 0.25 and alpha <= 0.4).toBe(true)
			local _, _, _, closed = SideCracks.sampleLook(1, w, false)
			t.expect(closed).toBe(1)
		end
	end)

	t.test("TRC-05 rev 161h side crack colour: the cleared seam's at every stage, every zone", function()
		-- owner 2026-12-09: "they should look like the big cleared crack in colour". BeamController draws
		-- every seam rim piece and joint and every crack piece from SideCracks.RIM_PART (one colour,
		-- material and depth; never Neon), a sample's melt with SideCracks.sampleLook, a crack with
		-- SideCracks.width and SideCracks.look. No zone, seam kind or power mode recolours a seam.
		local part = SideCracks.RIM_PART
		-- (#17324F, compared per channel: Studio keeps Color3 in single precision)
		local col = part.color
		t.expect(
			math.abs(col.R - 0x17 / 255) < 1e-3
				and math.abs(col.G - 0x32 / 255) < 1e-3
				and math.abs(col.B - 0x4F / 255) < 1e-3
		).toBe(true)
		t.expect(part.material == Enum.Material.SmoothPlastic and part.material ~= Enum.Material.Neon).toBe(true)
		t.expect(part.depth == 0.04).toBe(true)
		t.expect(table.isfrozen(part)).toBe(true)
		local first = ""
		local compared = 0
		local melts = { SideCracks.SHOW, 0.5, 0.75, 0.97, Trace.CLOSED, 1 }
		local ages = { 0, SideCracks.GROW / 2, SideCracks.GROW, 1 }
		for _, d in layersOf() do
			for k in d.lines do
				for _, c in SideCracks.build(d.lines, k, 1000 + k, false, d.hx, d.hy, false) do
					for _, w in { 0.05, 0.12, 0.225 } do
						-- the cleared seam: a closed sample's rim on a lit and on an unlit line (its core hidden)
						local cw, ca = SideCracks.cleared(w)
						for _, dim in { false, true } do
							local rw, ra, _, coreA = SideCracks.sampleLook(1, w, dim)
							if rw ~= cw or ra ~= ca or coreA ~= 1 then
								first = if first == ""
									then `{d.tag} line {k}: the cleared seam differs (dim {dim})`
									else first
							end
						end
						if SideCracks.width(w) ~= cw then
							first = if first == ""
								then `{d.tag} line {k}: a crack {SideCracks.width(w)} wide, the seam {cw}`
								else first
						end
						for _, m in melts do
							for _, age in ages do
								for _, reduced in { false, true } do
									local tc, ac = SideCracks.look(m, age, reduced)
									compared += 1
									if tc <= 0 or ac ~= SideCracks.CHANNEL_ALPHA then
										first = if first == ""
											then `{d.tag} line {k} crack j {c.j}: melt {m} age {age} shows {tc} at {ac}, expected {SideCracks.CHANNEL_ALPHA}`
											else first
									end
								end
							end
						end
					end
				end
			end
		end
		print(string.format("  rev 161h: %d crack looks compared with the cleared seam", compared))
		t.expect(first).toBe("")
		t.expect(compared > 10000).toBe(true)
		-- (rev 161e drew a crack as the melting rim until its sample closed: 0.18-0.5 see-through, darker
		-- than the cleared seam's SCAR_ALPHA; the cleared seam is lighter than any melting rim)
		t.expect(Trace.SCAR_ALPHA > Trace.RIM_MELT).toBe(true)
	end)

	t.test(
		"TRC-05 rev 161h side crack timing: shown on the paint its sample melts (instant and dwell, every zone)",
		function()
			-- owner 2026-12-09: "If I clear a big crack instantly, the small side cracks appear with a delay of
			-- half a second to one second". Line 1 of every two-line layer traced end to end, one sample a
			-- frame: on an instant layer (rev 105: its dwell half of INSTANT_SECONDS) at 3 units a second, on a
			-- dwell layer (4 x INSTANT_SECONDS) at 0.8 of its closing pace
			local first = ""
			local checked = { instant = 0, dwell = 0 }
			for _, d in twoLineLayers() do
				for _, mode in { "instant", "dwell" } do
					local dwell = if mode == "instant" then 0.5 * Trace.INSTANT_SECONDS else 4 * Trace.INSTANT_SECONDS
					local need = needFor(d.len, dwell)
					local s = weakState(d.seams, d.scale, need)
					if TraceLogic.instant(s) ~= (mode == "instant") then
						first = if first == "" then `{d.tag}: the {mode} layer is not {mode}` else first
						continue
					end
					local watch = watchOf(d, s, 1)
					local pace = if mode == "instant" then 3 else 0.8 * 2 * Trace.SPOT / need
					tracePass(s, 1, watch, pace, 0.3, 0)
					for i, w in watch do
						local tag = `{d.tag} {mode} crack {i}`
						if w.bad then
							first = if first == "" then `{tag}: {w.bad}` else first
						end
						local meltAt = w.meltAt
						if meltAt then
							checked[mode] += 1
							if w.showAt ~= meltAt then
								first = if first == ""
									then `{tag}: shown {(w.showAt or math.huge) - meltAt} s after its sample melted`
									else first
							end
							-- full length within GROW (on the first frame at or past it)
							if not w.fullAt or (w.fullAt :: number) - meltAt > SideCracks.GROW + FRAME + 1e-9 then
								first = if first == "" then `{tag}: not full within GROW` else first
							end
						end
					end
				end
			end
			print(
				string.format(
					"  rev 161h: %d cracks on instant layers, %d on dwell layers, each shown on its melt's paint",
					checked.instant,
					checked.dwell
				)
			)
			t.expect(first).toBe("")
			t.expect(checked.instant > 150 and checked.dwell > 150).toBe(true)
		end
	)

	t.test("TRC-05 rev 161h side crack timing: a seam cleared at once shows every crack at once", function()
		-- the owner's case: a flick along a whole line on weak ice at 0.9 of INSTANT_SPEED. Rev 121: the
		-- contact gathered within the instant warm-up opens at once when the line warms, so a line the
		-- flick covers within it (up to about 3.6 units: small shapes, short lines) clears on one paint
		-- and the rest of a longer one opens as the flick goes on. Every line of every two-line layer:
		-- each crack shows on the paint its own sample opens, so all of them by the paint the seam has
		-- cleared, and is full within GROW of it; on a seam cleared on one paint, all on that paint
		local first = ""
		local tried, seams, once, cracks, slowest = 0, 0, 0, 0, 0
		local pace = 0.9 * Trace.INSTANT_SPEED
		for _, d in twoLineLayers() do
			for k in d.seams do
				local s = weakState(d.seams, d.scale, needFor(d.len, 0.5 * Trace.INSTANT_SECONDS))
				local watch = watchOf(d, s, k)
				local _, _, meltAt, clearAt = tracePass(s, k, watch, pace, 0.25, 0)
				tried += 1
				-- (a flick whose frames cut a bend's corner leaves the line there and clears only part of it:
				-- the melt rule, not the cracks; its cracks are checked by the test above)
				if not meltAt or not clearAt or #watch == 0 then
					continue
				end
				seams += 1
				local whole = meltAt == clearAt
				if whole then
					once += 1
				end
				for i, w in watch do
					cracks += 1
					local tag = `{d.tag} line {k} crack {i}`
					local showAt = w.showAt or math.huge
					if w.bad then
						first = if first == "" then `{tag}: {w.bad}` else first
					end
					if showAt ~= w.meltAt or showAt > clearAt or (whole and showAt ~= clearAt) then
						first = if first == ""
							then `{tag}: shown at {showAt}, its sample at {w.meltAt}, the seam cleared at {clearAt}`
							else first
					end
					local full = w.fullAt
					if not full or full - clearAt > SideCracks.GROW + FRAME + 1e-9 then
						first = if first == "" then `{tag}: not full within GROW of the clear` else first
					end
					slowest = math.max(slowest, (full or math.huge) - clearAt)
				end
			end
		end
		print(
			string.format(
				"  rev 161h: %d of %d seams cleared by a flick (%d on one paint), %d cracks, the last at full length %.3f s after its seam cleared",
				seams,
				tried,
				once,
				cracks,
				slowest
			)
		)
		t.expect(first).toBe("")
		t.expect(seams >= 60 and once >= 50 and cracks >= 300).toBe(true)
		t.expect(slowest <= SideCracks.GROW + FRAME + 1e-9).toBe(true)
	end)

	t.test(
		"TRC-05 rev 161h side cracks: a traceSync that rolls the melt back hides them; a new melt shows them",
		function()
			-- the client melts line 1 at once (its own prediction); the server took only the first half of the
			-- samples. BeamController.adopt rebuilds the layer from the server's melt (fresh cracks, first
			-- paint at once); a correction painted in place (TraceLogic.restore on the same state) hides the
			-- cracks it rolled back and clears their clocks, so a later melt shows them on its paint again
			local first = ""
			local hidden, kept, again = 0, 0, 0
			local cases = twoLineLayers()
			for n = 1, math.min(#cases, 60) do
				local d = cases[n]
				local need = needFor(d.len, 0.5 * Trace.INSTANT_SECONDS)
				local client = weakState(d.seams, d.scale, need)
				local watch = watchOf(d, client, 1)
				local now, flat = tracePass(client, 1, watch, 3, 0, 0)
				local server = weakState(d.seams, d.scale, need)
				local half = 3 * math.floor(#flat / 6)
				TraceLogic.replay(server, table.move(flat, 1, half, 1, {}), math.huge)
				local snap = TraceLogic.snapshot(server)
				-- adopt: a fresh melt restored to the server's, the layer's cracks built again
				local m2 = weakState(d.seams, d.scale, need)
				TraceLogic.restore(m2, snap)
				local rebuilt = watchOf(d, m2, 1)
				now += FRAME
				for i, w in rebuilt do
					local m = m2.layers[1][1].melt[w.c.j]
					local tc, ac = SideCracks.frame(w.clock, m, now, true, false)
					if m < SideCracks.SHOW then
						hidden += 1
						if tc > 0 or ac < 1 then
							first = if first == "" then `{d.tag} crack {i}: shown after the rollback` else first
						end
					else
						kept += 1
						if tc ~= 1 or ac >= 1 then
							first = if first == ""
								then `{d.tag} crack {i}: a kept crack not shown whole on the rebuild`
								else first
						end
					end
				end
				-- in place: the same cracks, the corrected melt
				TraceLogic.restore(client, snap)
				now += FRAME
				local cl = client.layers[1][1]
				local rolled: { Watch } = {}
				for i, w in watch do
					local m = cl.melt[w.c.j]
					local tc, ac = SideCracks.frame(w.clock, m, now, false, false)
					if m < SideCracks.SHOW then
						if tc > 0 or ac < 1 or w.clock.from ~= nil then
							first = if first == ""
								then `{d.tag} crack {i}: shown in place after the rollback`
								else first
						end
						table.insert(rolled, w)
					end
					w.meltAt, w.showAt, w.fullAt, w.bad = nil, nil, nil, nil
				end
				-- the beam melts the rolled-back part again: those cracks show on the paint their sample melts
				tracePass(client, 1, watch, 3, 0.2, now)
				for _, w in rolled do
					if w.meltAt then
						again += 1
						if w.showAt ~= w.meltAt or w.bad then
							first = if first == ""
								then `{d.tag}: a rolled-back crack did not show on its new melt`
								else first
						end
					end
				end
			end
			print(
				string.format(
					"  rev 161h: rollback hid %d cracks, kept %d, %d shown again on their new melt",
					hidden,
					kept,
					again
				)
			)
			t.expect(first).toBe("")
			t.expect(hidden > 50 and kept > 50 and again > 50).toBe(true)
		end
	)

	t.test("TRC-05 rev 161e side crack width: the cleared seam's, always thinner and shorter than a line", function()
		for _, line in { 0.12, 0.05, 0.225 } do
			local w = SideCracks.width(line)
			t.expect(math.abs(w - Trace.SCAR_WIDTH * line) < 1e-12).toBe(true)
			-- thinner than the line at every melt (a melting rim is at least 1 - 0.6 of it)
			t.expect(w < (1 - 0.6) * line).toBe(true)
			t.expect(w * Trace.SIDE_TAPER < w).toBe(true)
		end
		-- clearly shorter than a line: the longest crack is under half a face unit
		t.expect(Trace.SIDE_LENGTH[2] < 0.5 and Trace.SIDE_LENGTH[1] < Trace.SIDE_LENGTH[2]).toBe(true)
	end)
end
