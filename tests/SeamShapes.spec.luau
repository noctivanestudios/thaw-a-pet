--!strict
-- Crack shapes (GAME_SPEC R3, spec rev 161, TRC-05; owner 2026-12-09: "Cracks need different shapes:
-- circles, squares, ovals, little stars. Either big ones or a bunch of small ones. And the lines we have
-- now."). Pure (Logic/SeamShapes, IceLogic.layout / fit): runs offline (lune run tools/sim/run_specs.luau
-- SeamShapes.spec) and in Studio.
-- * each kind's outline is closed (its last point its first), turns no sharper than SHAPE_TURN_COS and
--   keeps the layout's self gap from its kind's floor size (SeamShapes.least) up;
-- * rev 161f (owner 2026-12-09: "slightly unusual shapes, so it doesn't feel the same"): every outline is
--   irregular, the same for the same draws, never two alike, round ones never smaller than plain, and
--   every rule above holds over thousands of draws;
-- * a shape drawn for a face (IceLogic.fit) is its outline scaled alike both ways on screen, at least
--   its layout size and inside the box it reserved in the layout metric;
-- * the crack-set roll (SeamShapes.regime) follows the zone's SHAPE_MIX x SHAPE_RARITY with one draw;
--   no zone weight turns lines into the minority;
-- * rev 161d (owner 2026-12-09, "давай"): a cluster may be of small stars, blunter, their arms
--   Trace.STAR_GAP apart (only inside one star), a floor that keeps them traceable: a beam between two
--   arms melts one spot of one of them (the nearest point), never both;
-- * count override layouts (Core Ice, the Great Ice) keep their line count exactly with shapes in them;
-- * the shape stream is apart from the line stream: an all-line layout is the one rev 115 made.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local Trace = require(Shared.Config.Trace) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local SeamGeom = require(Shared.Logic.SeamGeom) :: any
local SeamShapes = require(Shared.Logic.SeamShapes) :: any
local SeamLayout = require(Shared.Logic.SeamLayout) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any

local function specOf(kind: string, rng: Random, r: number, kx: number, ky: number, small: boolean?): any
	-- rev 161f: the outline a layout keeps at that size (itself, or redrawn less irregular)
	local ux, uy, redraw = SeamShapes.unit(kind, rng, small)
	local spec = { kind = kind, cx = 0, cy = 0, r = r, ux = ux, uy = uy, kx = kx, ky = ky }
	-- a lone shape (room all round); under a kind's floor none may keep (checked by the caller)
	SeamShapes.settle(spec, redraw, small, function()
		return true
	end)
	return spec
end

return function(t: any)
	t.test("TRC-05 shape outlines: closed, clean corners, the self gap from each kind's floor", function()
		local rules = IceLogic.seamRules("birch")
		local square = table.clone(rules)
		square.kx, square.ky = 1, 1 -- the metric itself (the outline is placed there)
		local want = {
			circle = SeamShapes.ROUND_N + 1,
			oval = SeamShapes.ROUND_N + 1,
			square = 4 * SeamShapes.SQUARE_ROUND + 1, -- rev 161f: rounded corners
			star = 2 * SeamShapes.STAR_TIPS + 1,
			triangle = 4,
			diamond = 5,
			hexagon = 7,
			shield = 7,
			gem = 6,
			drop = 9,
			peak = 6,
			arrow = 8,
			heart = 11,
			butterfly = 13,
			crown = 8,
			moon = 10,
			pine = 12,
			spark = 9,
			parasol = 15,
		}
		local first = ""
		-- every kind as a big set's shape, and the cluster's small star (rev 161d)
		local variants = {}
		for _, kind in SeamShapes.KINDS do
			table.insert(variants, { kind = kind, small = false })
		end
		table.insert(variants, { kind = "star", small = true })
		for _, var in variants do
			local kind, small = var.kind, var.small
			local floor = SeamShapes.least(kind, small)
			t.expect(floor >= (if small then Trace.STAR_SMALL[1] else Trace.SHAPE_SMALL[1])).toBe(true)
			local rng = Random.new(161 + #kind + (if small then 7 else 0))
			for i = 1, 300 do
				local spec = specOf(kind, rng, floor, 1, 1, small)
				local pts = SeamShapes.points(spec)
				if #pts ~= want[kind] or pts[#pts] ~= pts[1] or not SeamGeom.closed(pts) then
					first = if first == "" then `{kind} {i}: {#pts} points, closed {SeamGeom.closed(pts)}` else first
				end
				-- a big star keeps the layout's SEAM_GAP between its arms; a small one STAR_GAP
				local a = SeamGeom.audit({ pts }, square, nil, nil, { if small then SeamShapes.selfGap(spec) else nil })
				if a.crossings > 0 or a.selfRatio < 1 - 1e-6 or not a.turnOk then
					first = if first == "" then `{kind} {i} at its floor {floor}: {a.worst}` else first
				end
				if small then
					-- the narrowest place between two arms (an arm's base, between its inner corners) is at
					-- least STAR_GAP apart in the metric, not only by the audit's arc-scaled share
					for k = 2, #pts - 1, 2 do
						local q = if k + 2 <= #pts - 1 then pts[k + 2] else pts[2]
						if (pts[k] - q).Magnitude < Trace.STAR_GAP - 1e-6 then
							first = if first == "" then `small star {i}: arm base {(pts[k] - q).Magnitude}` else first
						end
					end
				end
				-- a square or a star only tilts (it reads upright): within 15 / 11.5 degrees, and (rev 161f) its
				-- uneven corners or a turned tip add up to 3.5 / 4.1 more
				if kind == "square" or kind == "star" then
					local m = SeamShapes.SQUARE_ROUND
					local top = if kind == "square" then (pts[m] + pts[m + 1]) / 2 else pts[1]
					local tilt = math.deg(math.abs(math.atan2(top.X, top.Y)))
					if tilt > (if kind == "square" then 18.5 else 15.6) then
						first = if first == "" then `{kind} {i}: tilted {tilt} degrees` else first
					end
				end
			end
		end
		t.expect(first).toBe("")
		-- rev 161d: the small star's floor keeps it traceable. STAR_GAP is over the widest drawn line, so a
		-- beam on one arm's drawn line is nearer that arm than any other part of the star on every view; at
		-- the play view (lines THICK wide) two arms keep a clear gap of more than a line; it is relaxed only
		-- inside one star (shapes and lines keep SEAM_GAP from each other)
		t.expect(Trace.STAR_GAP > Trace.DRAWN_MAX).toBe(true)
		t.expect(Trace.STAR_GAP - Trace.THICK > Trace.THICK).toBe(true)
		t.expect(Trace.STAR_GAP < Trace.SEAM_GAP).toBe(true)
		-- and a small star is blunter than a big one
		t.expect(Trace.STAR_INNER_SMALL[1] >= Trace.STAR_INNER[2]).toBe(true)
		-- under its floor a star's arms close in (why SHAPE_MIN.star exists)
		local rng = Random.new(5)
		local tight = 0
		for _ = 1, 50 do
			local a = SeamGeom.audit({ SeamShapes.points(specOf("star", rng, Trace.SHAPE_SMALL[1], 1, 1)) }, square)
			if a.selfRatio < 1 then
				tight += 1
			end
		end
		t.expect(tight > 0).toBe(true)
	end)

	t.test("TRC-05 cuts unlock cumulatively and only the rare roll can select the parasol", function()
		local expected = { circle = true, oval = true, star = true, square = true }
		local rng = Random.new(196)
		for _, unlock in Trace.SHAPE_UNLOCKS do
			for _, kind in unlock.kinds do
				t.expect(expected[kind] == nil).toBe(true)
				expected[kind] = true
			end
			for _, regime in { "big", "cluster" } do
				local seen = {}
				for _ = 1, 1200 do
					local kind = SeamShapes.kind(rng, regime, unlock.zone)
					t.expect(expected[kind]).toBe(true)
					seen[kind] = true
				end
				for kind in expected do
					local eligible = regime == "big" or kind == "star" or not Trace.SHAPE_MIN[kind]
					t.expect(seen[kind] == true).toBe(eligible)
				end
			end
			local rules = IceLogic.seamRules(unlock.zone)
			for _, kind in SeamShapes.KINDS do
				if not expected[kind] and kind ~= "parasol" then
					continue
				end
				for _ = 1, 32 do
					local specs = SeamShapes.place(rng, "big", 12, rules, nil, 1, unlock.zone, kind)
					t.expect(if specs then #specs else 0).toBe(1)
					local spec = specs[1]
					t.expect(spec.kind).toBe(kind)
					local box = SeamShapes.box(spec)
					t.expect(math.max(-box.x0, box.x1) <= rules.half * rules.kx + 1e-8).toBe(true)
					t.expect(math.max(-box.y0, box.y1) <= rules.half * rules.ky + 1e-8).toBe(true)
					t.expect(SeamShapes.valid(kind, spec.ux, spec.uy, spec.r)).toBe(true)
				end
			end
		end
		t.expect(expected.parasol == nil).toBe(true)
	end)

	t.test("TRC-05 rev 161f irregular outlines: seeded, never two alike, the rules over many draws", function()
		local rules = table.clone(IceLogic.seamRules("birch"))
		rules.kx, rules.ky = 1, 1
		local first = ""
		local N = 1500
		local function scaled(xs: { number }, ys: { number }, size: number): ({ number }, { number }, { Vector2 })
			local px, py, pts = {}, {}, {}
			for k = 1, #xs do
				px[k], py[k] = xs[k] * size, ys[k] * size
				pts[k] = Vector2.new(px[k], py[k])
			end
			return px, py, pts
		end
		local variants = {
			{ kind = "circle", small = false },
			{ kind = "oval", small = false },
			{ kind = "square", small = false },
			{ kind = "star", small = false },
			{ kind = "star", small = true },
		}
		for _, var in variants do
			local kind, small = var.kind, var.small
			local floor = SeamShapes.least(kind, small)
			local gap = if small then Trace.STAR_GAP else nil
			local rngA, rngB = Random.new(4161 + #kind), Random.new(4161 + #kind)
			local seen: { [string]: boolean } = {}
			local spread, fell, agree, broken, inside, boxedOut = 0, 0, 0, 0, 0, 0
			for i = 1, N do
				local xs, ys, redraw = SeamShapes.unit(kind, rngA, small)
				local xs2, ys2, redraw2 = SeamShapes.unit(kind, rngB, small)
				local hx1, hy1 = redraw(0.5)
				local hx2 = redraw2(0.5)
				local _, py1 = redraw(0)
				local _, py2 = redraw2(0)
				-- the same draws give the same outline and its redraws, point for point (server and clients)
				for o, pair in { { xs, xs2 }, { ys, ys2 }, { hx1, hx2 }, { py1, py2 } } do
					for k = 1, #pair[1] do
						if pair[1][k] ~= pair[2][k] then
							first = if first == "" then `{kind} {i}: not deterministic ({o}, point {k})` else first
						end
					end
				end
				-- the fast check agrees with the audit, on the raw outline at its floor and below it
				for _, size in { floor, floor * 0.8 } do
					local px, py, pts = scaled(xs, ys, size)
					local a = SeamGeom.audit({ pts }, rules, nil, nil, { gap })
					local byAudit = a.crossings == 0 and a.selfRatio >= 1 + 1e-6 and a.turnOk
					if SeamGeom.outlineOk(px, py, rules, gap) ~= byAudit then
						first = if first == "" then `{kind} {i} at {size}: outlineOk disagrees ({a.worst})` else first
					end
					agree += 1
					broken += if byAudit then 0 else 1
				end
				-- how often a redraw reaches out of the outline's box (a star's longer plain tips, an oval's undented
				-- long ends): settle then takes it only where there is room, else shrinks it into the box
				local x0, y0, x1, y1 = SeamShapes.bounds(xs, ys)
				local a0, b0, a1, b1 = SeamShapes.bounds(hx1, hy1)
				if a0 < x0 - 1e-9 or b0 < y0 - 1e-9 or a1 > x1 + 1e-9 or b1 > y1 + 1e-9 then
					inside += 1
				end
				-- the outline a layout keeps at its floor size: the rules (so at every size it is drawn). With no
				-- room round it a redraw keeps inside the placed box, never under the floor, or none is kept
				local boxed = { kind = kind, cx = 0, cy = 0, r = floor, ux = xs, uy = ys, kx = 1, ky = 1 }
				if SeamShapes.settle(boxed, redraw, small) then
					local c0, d0, c1, d1 = SeamShapes.bounds(boxed.ux, boxed.uy)
					if
						boxed.r < floor - 1e-12
						or c0 * boxed.r < x0 * floor - 1e-9
						or d0 * boxed.r < y0 * floor - 1e-9
						or c1 * boxed.r > x1 * floor + 1e-9
						or d1 * boxed.r > y1 * floor + 1e-9
					then
						first = if first == "" then `{kind} {i}: kept outside its box or under its floor` else first
					end
				else
					boxedOut += 1
				end
				-- with room (a lone shape) one is always kept, at its size
				local spec = { kind = kind, cx = 0, cy = 0, r = floor, ux = xs, uy = ys, kx = 1, ky = 1 }
				if
					not SeamShapes.settle(spec, redraw, small, function()
						return true
					end) or spec.r ~= floor
				then
					first = if first == "" then `{kind} {i}: no outline kept with room` else first
				end
				fell += if spec.ux == xs then 0 else 1
				local kx, ky = spec.ux, spec.uy
				local _, _, pts = scaled(kx, ky, spec.r)
				local a = SeamGeom.audit({ pts }, rules, nil, nil, { gap })
				if a.crossings > 0 or a.selfRatio < 1 - 1e-6 or not a.turnOk then
					first = if first == "" then `{kind} {i} at its floor {floor}: {a.worst}` else first
				end
				-- never two alike
				local key = string.format("%.6f,%.6f,%.6f", kx[2], ky[3], kx[#kx // 2])
				if seen[key] then
					first = if first == "" then `{kind} {i}: the same outline twice` else first
				end
				seen[key] = true
				-- round ones only grow (never smaller on a phone than plain) and are not round
				if kind == "circle" or kind == "oval" then
					local lo, hi = math.huge, 0
					for k = 1, #xs do
						local d = math.sqrt(xs[k] * xs[k] + ys[k] * ys[k])
						lo, hi = math.min(lo, d), math.max(hi, d)
					end
					if lo < 1 - 1e-9 then
						first = if first == "" then `{kind} {i}: shrank to {lo}` else first
					end
					if kind == "circle" then
						spread += hi / lo - 1
					end
				end
			end
			print(
				string.format(
					"  rev 161f %s%s: %d outlines, %.1f %% redrawn at the floor (%d of them kept with no room), redraws out of the box %d, fast check agreed on %d (%d broken)",
					if small then "small " else "",
					kind,
					N,
					100 * fell / N,
					fell - boxedOut,
					inside,
					agree,
					broken
				)
			)
			-- at most 1 in 20 falls back (an oval's narrow end at its floor, about 1 in 70)
			t.expect(fell <= N * 0.05).toBe(true)
			if kind == "circle" then
				-- on average about the drawn wobble (SHAPE_WOBBLE)
				local mean = spread / N
				t.expect(mean > Trace.SHAPE_WOBBLE[1] * 0.8 and mean < Trace.SHAPE_WOBBLE[2] * 1.05).toBe(true)
			end
		end
		t.expect(first).toBe("")
	end)

	t.test("TRC-05 a shape drawn for a face: round on screen, never smaller, inside its reserved box", function()
		local rng = Random.new(2161)
		local first = ""
		for _, kind in SeamShapes.KINDS do
			for i = 1, 200 do
				local kx, ky = rng:NextNumber(0.5, 1), rng:NextNumber(0.6, 1)
				local spec = specOf(kind, rng, rng:NextNumber(0.43, 0.9), kx, ky)
				spec.cx, spec.cy = rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.3, 0.3)
				local box = SeamShapes.box(spec)
				-- a real face: scaled at least as much as the metric on both axes, the long axis 1
				local sx, sy = if rng:NextNumber() < 0.5 then 1 else rng:NextNumber(kx, 1), 1
				if sx == 1 then
					sy = rng:NextNumber(ky, 1)
				end
				local pts = SeamShapes.points(spec, sx, sy)
				local size = spec.r * math.min(sx / kx, sy / ky)
				if size < spec.r - 1e-9 or pts[#pts] ~= pts[1] then
					first = if first == "" then `{kind} {i}: size {size} under {spec.r}` else first
				end
				for k = 1, #pts do
					-- on screen: the outline scaled by `size` both ways (round stays round)
					local ex, ey = spec.cx * sx + size * spec.ux[k], spec.cy * sy + size * spec.uy[k]
					-- (Vector2 holds 32-bit floats)
					if math.abs(pts[k].X * sx - ex) > 1e-5 or math.abs(pts[k].Y * sy - ey) > 1e-5 then
						first = if first == "" then `{kind} {i}: point {k} not the outline` else first
					end
					-- in the layout metric: inside the box the layout kept SEAM_GAP around
					local mx, my = pts[k].X * kx, pts[k].Y * ky
					if mx < box.x0 - 1e-5 or mx > box.x1 + 1e-5 or my < box.y0 - 1e-5 or my > box.y1 + 1e-5 then
						first = if first == "" then `{kind} {i}: point {k} leaves its box` else first
					end
				end
			end
		end
		t.expect(first).toBe("")
		-- IceLogic.fit leaves a layout without shapes as it is, and lines as the same tables
		SeamShapes.force.regime = "lines"
		local ok, err = pcall(function()
			local lines = IceLogic.layout("rare", 4242, "medium", "birch")
			t.expect(IceLogic.fit(lines, Vector2.new(1, 0.7))).toBe(lines)
		end)
		SeamShapes.force.regime = nil
		t.expect(err).toBe(nil)
		t.expect(ok).toBe(true)
	end)

	t.test("TRC-05 the crack-set roll: one draw, the zone's weights, rarer prizes more shapes", function()
		-- one draw per call, whatever it returns
		for _, zone in { "birch", "polar", "lobby" } do
			local a, b = Random.new(9), Random.new(9)
			SeamShapes.regime(a, zone, 9)
			b:NextNumber()
			t.expect(a:NextNumber()).toBe(b:NextNumber())
		end
		local N = 20000
		for _, b in Biomes.list do
			local mix = Trace.SHAPE_MIX[b.id]
			t.expect(mix ~= nil).toBe(true)
			-- lines stay the most common set at every tier
			for tier = 1, #Rarities.list do
				local tilt = Trace.SHAPE_RARITY[tier]
				t.expect(`{b.id} {tier}: {mix.lines > mix.big * tilt and mix.lines > mix.cluster * tilt}`)
					.toBe(`{b.id} {tier}: true`)
			end
			local rng = Random.new(b.index * 7)
			local got = { lines = 0, big = 0, cluster = 0 }
			for _ = 1, N do
				local reg = SeamShapes.regime(rng, b.id, 1)
				got[reg] += 1
			end
			local sum = mix.lines + mix.big + mix.cluster
			for _, reg in SeamShapes.REGIMES do
				local share = got[reg] / N
				t.expect(`{b.id} {reg}: {math.abs(share - mix[reg] / sum) < 0.02}`).toBe(`{b.id} {reg}: true`)
			end
			-- rarer prizes: more shapes (SHAPE_RARITY grows)
			local common, top = 0, 0
			local r1, r2 = Random.new(3), Random.new(3)
			for _ = 1, N do
				common += if SeamShapes.regime(r1, b.id, 1) ~= "lines" then 1 else 0
				top += if SeamShapes.regime(r2, b.id, #Rarities.list) ~= "lines" then 1 else 0
			end
			t.expect(top >= common).toBe(true)
		end
		for i = 2, #Trace.SHAPE_RARITY do
			t.expect(Trace.SHAPE_RARITY[i] >= Trace.SHAPE_RARITY[i - 1]).toBe(true)
		end
		-- the lobby (Core Ice, the Great Ice) never draws a big set; rev 161d: a cluster draws small stars at
		-- their weight (Config/Trace SHAPE_KINDS.cluster)
		local rng = Random.new(77)
		local stars, N2 = 0, 4000
		for _ = 1, N2 do
			t.expect(SeamShapes.regime(rng, "lobby", 5) ~= "big").toBe(true)
			stars += if SeamShapes.kind(rng, "cluster") == "star" then 1 else 0
		end
		local cw = Trace.SHAPE_KINDS.cluster
		local starShare = cw.star / (cw.circle + cw.oval + cw.square + cw.star)
		t.expect(starShare > 0).toBe(true)
		t.expect(math.abs(stars / N2 - starShare) < 0.03).toBe(true)
		-- the shape stream's seed: an exact integer, never the line stream's
		for _, seed in { 1, 77, 104729, 2 ^ 30, 2 ^ 31 - 1 } do
			local s = IceLogic.shapeSeed(seed)
			t.expect(s == math.floor(s) and s >= 0 and s < 2 ^ 31 and s ~= seed).toBe(true)
		end
	end)

	t.test("clusters draw independent shapes in a single layer", function()
		local mixed = false
		for seed = 1, 100 do
			for _, layer in IceLogic.layout("rare", seed * 7919, "medium", "pine") do
				if IceLogic.regimeOf(layer) == "cluster" then
					for _, seam in layer do
						if seam.shape and layer[1].shape and seam.shape.kind ~= layer[1].shape.kind then
							mixed = true
						end
					end
				end
			end
			if mixed then
				break
			end
		end
		t.expect(mixed).toBe(true)
	end)

	t.test("TRC-05 count override layouts keep their line count with shapes; all-line layouts as rev 115", function()
		local shaped, layers = 0, 0
		for count = 1, 6 do
			local plan = CoreIceLogic.plan(count)
			for seed = 1, 25 do
				local lay = IceLogic.layout(
					CoreIceLogic.RARITY,
					seed * 977,
					CoreIceLogic.CLASS,
					CoreIceLogic.LOBBY,
					plan.counts
				)
				t.expect(#lay).toBe(#plan.counts)
				for k, layer in lay do
					layers += 1
					t.expect(`{count}/{seed}/{k}: {#layer}`).toBe(`{count}/{seed}/{k}: {plan.counts[k]}`)
					local n = 0
					for _, seam in layer do
						if seam.shape then
							n += 1
						end
					end
					t.expect(n <= SeamShapes.OVERRIDE_CLUSTER).toBe(true)
					if n > 0 then
						shaped += 1
						local a = SeamGeom.audit(
							(function()
								local pts = {}
								for i, seam in layer do
									pts[i] = seam.points
								end
								return pts
							end)(),
							IceLogic.seamRules(CoreIceLogic.LOBBY)
						)
						t.expect(`{a.crossings}:{a.gap >= Trace.SEAM_GAP - 1e-6}:{a.turnOk}`).toBe("0:true:true")
					end
				end
			end
		end
		t.expect(shaped > 0 and shaped < layers).toBe(true)
		-- the line stream is untouched by the shape roll: forced to lines, layer k of a layout is the
		-- lines SeamLayout places for IceLogic.shape's plan from Random.new(seed), as before rev 161
		SeamShapes.force.regime = "lines"
		local ok, err = pcall(function()
			for seed = 1, 8 do
				local rng = Random.new(seed * 31)
				local counts, lengths = IceLogic.shape(rng, "rare", "medium", "pine")
				local zt = IceLogic.traceRules("pine")
				local lay = IceLogic.layout("rare", seed * 31, "medium", "pine")
				local at = 0
				for k, c in counts do
					local part = table.move(lengths, at + 1, at + c, 1, {})
					at += c
					local placed = SeamLayout.place(rng, part, zt.styles, zt.bend, IceLogic.seamRules("pine"))
					for i, p in placed do
						t.expect(#p.points).toBe(#lay[k][i].points)
						t.expect(p.points[#p.points]).toBe(lay[k][i].points[#p.points])
					end
				end
			end
		end)
		SeamShapes.force.regime = nil
		t.expect(err).toBe(nil)
		t.expect(ok).toBe(true)
	end)

	t.test(
		"TRC-05 rev 161d star clusters: small stars fit every zone, keep the gaps, melt one spot at a time",
		function()
			local first = ""
			local layers, stars, arcs = 0, 0, 0
			local states: { any } = {}
			SeamShapes.force.regime, SeamShapes.force.kind = "cluster", "star"
			local ok, err = pcall(function()
				for _, b in Biomes.list do
					local rules = IceLogic.seamRules(b.id)
					local fit = 0
					for seed = 1, 12 do
						local lay = IceLogic.layout("rare", seed * 7919 + b.index, "medium", b.id)
						for li, layer in lay do
							layers += 1
							if IceLogic.regimeOf(layer) ~= "cluster" then
								continue
							end
							fit += 1
							local pts = {}
							for i, seam in layer do
								pts[i] = seam.points
								t.expect(seam.shape and seam.shape.kind).toBe("star")
								stars += 1
								-- a small star: its size in STAR_SMALL
								local r = seam.shape.r
								if r < Trace.STAR_SMALL[1] - 1e-9 or r > Trace.STAR_SMALL[2] + 1e-9 then
									first = if first == "" then `{b.id} seed {seed}: star size {r}` else first
								end
							end
							t.expect(#layer >= SeamShapes.CLUSTER_MIN).toBe(true)
							-- every star SEAM_GAP from the others, its own arms STAR_GAP apart
							local a = SeamGeom.audit(pts, rules, nil, nil, SeamShapes.selfGaps(layer))
							if
								a.crossings > 0
								or a.gap < Trace.SEAM_GAP - 1e-6
								or a.selfRatio < 1 - 1e-6
								or not a.turnOk
							then
								first = if first == "" then `{b.id} seed {seed} layer {li}: {a.worst}` else first
							end
							if #states < 16 then
								-- one star of it at this zone's narrowest face (its layout metric)
								local scale = Vector2.new(rules.kx, rules.ky)
								local fitted = IceLogic.fit({ { layer[1] } }, scale)
								table.insert(states, { seams = fitted, scale = scale, zone = b.id })
							end
						end
					end
					-- stars cluster on every zone's faces (a cluster that does not fit falls back to a big set)
					if fit == 0 then
						first = if first == "" then `{b.id}: no star cluster fits` else first
					end
				end
			end)
			SeamShapes.force.regime, SeamShapes.force.kind = nil, nil
			t.expect(err).toBe(nil)
			t.expect(ok).toBe(true)
			t.expect(first).toBe("")
			t.expect(stars > 40).toBe(true)
			-- heat only under the beam (rev 69): the melt takes the nearest point of a seam, so a beam held still
			-- anywhere on or inside a small star, with the widest contact the server allows (its corridor
			-- covers the whole star), melts one spot of one arm and stops there: never two arms at once
			local need = 0.5
			local hits = 0
			for _, st in states do
				local contact = TraceLogic.serverContact(Trace.THICK, 1.15)
				local probe = TraceLogic.state(st.seams, st.scale, need, contact)
				local l = probe.layers[1][1]
				local cx, cy = (l.x0 + l.x1) / 2, (l.y0 + l.y1) / 2
				for gx = -2, 2 do
					for gy = -2, 2 do
						local s = TraceLogic.state(st.seams, st.scale, need, contact)
						local line = s.layers[1][1]
						local x = cx + gx * (line.x1 - line.x0) / 4
						local y = cy + gy * (line.y1 - line.y0) / 4
						local u, v = x / st.scale.X, y / st.scale.Y
						TraceLogic.sample(s, u, v, Trace.START)
						for _ = 1, 60 do
							TraceLogic.sample(s, u, v, 0.05)
						end
						-- the melted samples: one run round the loop, at most one spot (2 SPOT) and a sample long
						local n, runs = #line.melt, 0
						for j = 1, n do
							local prev = line.melt[if j == 1 then n else j - 1]
							if line.melt[j] > 0 and prev <= 0 then
								runs += 1
							end
						end
						local melted = 0
						for j = 1, n do
							melted += if line.melt[j] > 0 then line.h else 0
						end
						arcs += 1
						hits += if melted > 0 then 1 else 0
						if runs > 1 or melted > 2 * Trace.SPOT + 2 * line.h + 1e-6 then
							first = if first == ""
								then `{st.zone} beam at ({u}, {v}): {runs} melted runs, {melted} units melted`
								else first
						end
					end
				end
			end
			t.expect(first).toBe("")
			t.expect(arcs > 100).toBe(true)
			t.expect(hits > arcs / 2).toBe(true) -- most of those beams were on the star (inside its corridor)
			print(
				string.format(
					"  rev 161d: %d small stars in forced clusters, %d still beams, %d melted one spot",
					stars,
					arcs,
					hits
				)
			)
		end
	)
end
