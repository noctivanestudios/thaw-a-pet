--!strict
-- Seam layout rules (spec rev 115, TRC-04; owner 2026-12-05 on Studio,
-- design/owner-input/2026-12-05-studio-look.md, docs/notes/OWNER-LOOK-FIXES.md). Unit, property-style
-- over every zone, class, rarity and many seeds (Logic/SeamLayout, Logic/SeamGeom):
-- * no line of a face crosses itself or another line of that face; lines keep Trace.SEAM_GAP apart and
--   a line's far parts keep it from each other (nearer parts a share of it); no corner turns more than
--   Trace.SEAM_TURN_COS allows; every point stays SEAM_MARGIN inside the face. In the zone's layout
--   metric, and at the real faces of the zone's blocks (both side faces, every species and class size);
-- * straightened layouts (PathComplexity at its floor and half way, the power ease) keep the same rules;
-- * fewer, longer lines: the rev 69 count without the doubling, at least ceil(total / SEAM_MAX);
-- * the drawn line: its pieces run end to end along the line (no overlap, no gap), each inside one melt
--   sample, with a round joint at both ends and at every bend.
-- Spec rev 161 (crack shapes, Logic/SeamShapes): layouts hold closed shapes beside lines. The same rules
-- hold for them (a shape's corners up to Trace.SHAPE_TURN_COS, a star's tip; its near parts by their arc
-- alone, SeamGeom.audit; rev 161d: a star's own far parts keep Trace.STAR_GAP, SeamShapes.selfGaps), on
-- the layout as generated and as drawn for each real face (IceLogic.fit). The
-- line count rules (AC3) are checked on all-line layouts (SeamShapes.force), the layouts rev 115 made.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Pets = require(Shared.Config.Pets) :: any
local Trace = require(Shared.Config.Trace) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local SeamGeom = require(Shared.Logic.SeamGeom) :: any
local SeamLayout = require(Shared.Logic.SeamLayout) :: any
local SeamShapes = require(Shared.Logic.SeamShapes) :: any

local SEEDS = 6

-- Every (class, rarity) pair a class can roll (its weight > 0).
local function pairs_(): { { cls: any, rarity: any } }
	local out = {}
	for _, cls in IceClasses.list do
		for _, r in Rarities.list do
			if (cls.weights[r.tier] or 0) > 0 then
				table.insert(out, { cls = cls, rarity = r })
			end
		end
	end
	return out
end

local function pointsOf(layer: { any }): { { Vector2 } }
	local out = {}
	for i, seam in layer do
		out[i] = seam.points
	end
	return out
end

-- The first rule a face breaks ("" when none), with where.
local function broken(a: any, rules: any, tag: string): string
	if a.crossings > 0 then
		return `{tag}: {a.crossings} crossing(s), {a.worst}`
	elseif a.outside > 0 then
		return `{tag}: {a.worst}`
	elseif a.gap < rules.gap - 1e-6 then
		return `{tag}: lines {a.gap} apart (< {rules.gap}), {a.worst}`
	elseif a.selfRatio < 1 - 1e-6 then
		return `{tag}: a line runs onto itself ({a.selfRatio}), {a.worst}`
	elseif not a.turnOk then
		return `{tag}: a bend turns past the limit (cos {a.turnCos}), {a.worst}`
	end
	return ""
end

-- `fn` with every layer's crack set forced (SeamShapes.force; restored even when `fn` fails).
local function forced(regime: string, fn: () -> ())
	SeamShapes.force.regime = regime
	local ok, err = pcall(fn :: any)
	SeamShapes.force.regime = nil
	if not ok then
		error(err, 0)
	end
end

-- The real trace-face scales of a zone's blocks (IceLogic.blockFor: grown to hold the pet's model box):
-- both side faces of every species of the zone at five sizes across each class's range it holds.
local function faceScales(biomeId: string): { Vector2 }
	local out: { Vector2 } = {}
	local seen: { [string]: boolean } = {}
	for _, sp in Pets.list do
		if sp.biome == biomeId then
			for _, cls in IceClasses.list do
				if IceLogic.holds(cls.id, sp.id) then
					for q = 0, 4 do
						local sz = cls.size[1] + (cls.size[2] - cls.size[1]) * q / 4
						local size = IceLogic.blockFor(biomeId, { sp = sp.id, sz = sz })
						for face = 1, 2 do
							local f = IceLogic.faceSize(size, face)
							local s = TraceLogic.faceScale(f.X, f.Y)
							local key = string.format("%.4f,%.4f", s.X, s.Y)
							if not seen[key] then
								seen[key] = true
								table.insert(out, s)
							end
						end
					end
				end
			end
		end
	end
	return out
end

return function(t: any)
	t.test("TRC-04-AC2 layouts: no line crosses or runs onto another or itself, clean bends, every zone", function()
		local first = ""
		local faces, seams, shapes = 0, 0, 0
		local all = pairs_()
		for _, b in Biomes.list do
			local rules = IceLogic.seamRules(b.id)
			t.expect(rules.gap).toBe(Trace.SEAM_GAP)
			local near = table.clone(rules)
			near.selfArc = math.huge
			local scales = faceScales(b.id)
			-- the layout metric is at most every real face's scale (so its rules hold there too)
			for _, s in scales do
				if s.X < rules.kx - 1e-6 or s.Y < rules.ky - 1e-6 then
					first = if first == "" then `{b.id}: face scale {s} under the metric` else first
				end
			end
			for _, pr in all do
				for seed = 1, SEEDS do
					local sd = seed * 7919 + pr.cls.order * 104729 + pr.rarity.tier * 31 + b.index
					local layout = IceLogic.layout(pr.rarity.id, sd, pr.cls.id, b.id)
					for li, layer in layout do
						local pts = pointsOf(layer)
						local tag = `{b.id} {pr.cls.id} {pr.rarity.id} seed {sd} layer {li}`
						local why = broken(SeamGeom.audit(pts, rules, nil, nil, SeamShapes.selfGaps(layer)), rules, tag)
						if why == "" then
							-- at a real face (scaled at least as much): no crossing, the gap between lines, and a
							-- line's parts at least SEAM_NEAR of it apart (the nearer-part share, `near`); rev
							-- 161: the shapes as drawn for that face (IceLogic.fit)
							for _, s in { scales[1], scales[#scales] } do
								local fitted = IceLogic.fit(layout, s)[li]
								local a = SeamGeom.audit(pointsOf(fitted), near, s.X, s.Y, SeamShapes.selfGaps(fitted))
								if a.crossings > 0 or a.gap < rules.gap - 1e-6 or a.selfRatio < 1 - 1e-6 then
									why = `{tag} at face scale {s}: {a.worst}`
								end
								-- a shape drawn for the face is its outline scaled alike both ways, at least its
								-- layout size: its own parts keep the full rule (a line keeps the `near` one)
								for _, seam in fitted do
									if seam.shape then
										shapes += 1
										local own = SeamGeom.audit(
											{ seam.points },
											rules,
											s.X,
											s.Y,
											{ SeamShapes.selfGap(seam.shape) }
										)
										if own.selfRatio < 1 - 1e-6 or not own.turnOk or own.outside > 0 then
											why = `{tag} at face scale {s}: shape {IceLogic.styleOf(seam)} {own.worst}`
										end
									end
								end
							end
						end
						if why ~= "" and first == "" then
							first = why
						end
						faces += 1
						seams += #layer
					end
				end
			end
		end
		t.expect(first).toBe("")
		t.expect(faces > 1500 and seams > 3000).toBe(true)
		t.expect(shapes > 500).toBe(true) -- rev 161: shapes among them
	end)

	t.test("TRC-04-AC2 straightened layouts keep the rules (PathComplexity floor and half, the power ease)", function()
		local first = ""
		local checked = 0
		local base = ThawAssist.player({})
		for _, b in Biomes.list do
			local rules = IceLogic.seamRules(b.id)
			-- rev 161: a real face of the zone (its narrowest scale; the layout metric is at most it), so
			-- the shapes drawn for it (IceLogic.fit) and the lines keep the rules on its screen units
			local sc = faceScales(b.id)[1]
			for _, q in faceScales(b.id) do
				if q.X * q.Y < sc.X * sc.Y then
					sc = q
				end
			end
			for _, pr in pairs_() do
				for seed = 1, 3 do
					local sd = seed * 15485863 + pr.cls.order * 31 + pr.rarity.tier
					local layout = IceLogic.layout(pr.rarity.id, sd, pr.cls.id, b.id)
					for _, complexity in { Trace.COMPLEXITY_MIN, 0.7 } do
						local a = table.clone(base)
						a.complexity = complexity
						local layers = ThawAssist.apply(layout, a, rules)
						-- the client's re-sync builds the same (ThawAssist.select)
						local again = ThawAssist.select(layout, ThawAssist.counts(layers), complexity, rules)
						for li, layer in layers do
							local tag = `{b.id} {pr.cls.id} {pr.rarity.id} seed {sd} complexity {complexity} layer {li}`
							local why = broken(
								SeamGeom.audit(pointsOf(layer), rules, nil, nil, SeamShapes.selfGaps(layer)),
								rules,
								tag
							)
							for i, seam in layer do
								if #seam.points ~= #again[li][i].points then
									why = if why == "" then `{tag}: select differs from apply` else why
								end
							end
							if why ~= "" and first == "" then
								first = why
							end
							checked += 1
						end
					end
					-- a strong heater's ease straightens through IceLogic.thaw with the zone's rules
					local need = IceLogic.requiredHeat(b.id, pr.cls.id)
					local th = IceLogic.thaw({
						rarity = pr.rarity.id,
						seed = sd,
						cls = pr.cls.id,
						biome = b.id,
						need = need,
						heat = need * 40,
						speed = 1,
						width = 1,
						assist = base,
						face = Vector2.new(4 * sc.X, 4 * sc.Y),
					})
					-- rev 161: th.layers hold the shapes as drawn for this face (IceLogic.fit), so the rules are
					-- checked on the face's screen units (as AC2 at a real face)
					local near = table.clone(rules)
					near.selfArc = math.huge
					for li, layer in th.layers do
						local a =
							SeamGeom.audit(pointsOf(layer), near, th.scale.X, th.scale.Y, SeamShapes.selfGaps(layer))
						-- (a line's turns are the metric's, checked above; a face's scale skews them)
						if a.crossings > 0 or a.gap < rules.gap - 1e-6 or a.selfRatio < 1 - 1e-6 then
							first = if first == "" then `{b.id} eased layer {li} at {th.scale}: {a.worst}` else first
						end
					end
				end
			end
		end
		t.expect(first).toBe("")
		t.expect(checked > 500).toBe(true)
	end)

	t.test("TRC-04-AC3 fewer, longer lines: the rev 69 count undoubled, the same total line", function()
		forced("lines", function()
			local first = ""
			local sumLen, n, short = 0, 0, 0
			local old69, oldN = 0, 0 -- rev 69: the same count x LINES over the same line (each at least MIN_SEAM)
			for _, b in Biomes.list do
				local zt = IceLogic.traceRules(b.id)
				for _, pr in pairs_() do
					for seed = 1, SEEDS do
						local sd = seed * 104729 + pr.cls.order * 31 + pr.rarity.tier
						local counts, lengths = IceLogic.shape(Random.new(sd), pr.rarity.id, pr.cls.id, b.id)
						local count = 0
						for _, c in counts do
							count += c
						end
						local total = pr.rarity.seam * Trace.LINES
						-- the class range draws (as IceLogic.shape: rarer prizes lean to its upper end)
						local rng = Random.new(sd)
						local lo, hi = pr.cls.seams[1], math.max(pr.cls.seams[1], pr.cls.seams[2])
						local drawn = lo
						for _ = 1, hi - lo do
							if rng:NextNumber() < 0.25 + 0.08 * (pr.rarity.tier - 1) then
								drawn += 1
							end
						end
						local want = math.max(
							drawn + (Trace.RARITY_SEAMS[pr.rarity.tier] or 0) + zt.seams,
							math.ceil(total / Trace.SEAM_MAX - 1e-9)
						)
						local planned = 0
						for _, len in lengths do
							planned += len
						end
						local count69 = (drawn + (Trace.RARITY_SEAMS[pr.rarity.tier] or 0) + zt.seams) * Trace.LINES
						old69 += math.max(total, count69 * Trace.MIN_SEAM)
						oldN += count69
						local tag = `{b.id} {pr.cls.id} {pr.rarity.id} seed {sd}`
						if count ~= want then
							first = if first == "" then `{tag}: {count} lines, want {want}` else first
						end
						if planned < total - 1e-4 then
							first = if first == "" then `{tag}: planned {planned} < {total}` else first
						end
						-- placed: every line reaches FILL of its planned length, the face's total too
						local layout = IceLogic.layout(pr.rarity.id, sd, pr.cls.id, b.id)
						local at = 0
						for li, layer in layout do
							if #layer ~= counts[li] then
								first = if first == "" then `{tag}: layer {li} has {#layer} lines` else first
							end
							for i, seam in layer do
								local plan = lengths[at + i]
								-- SEAM_FILL of its plan and MIN_SEAM (SeamLayout.need), but a crowded face may keep a
								-- line a little shorter after every retry: rare, and never under 0.7 of its plan
								if seam.length < SeamLayout.need(plan) - 1e-4 then
									short += 1
								end
								if seam.length < 0.7 * plan then
									first = if first == ""
										then `{tag}: line {at + i} reached {seam.length} of {plan}`
										else first
								end
								sumLen += seam.length
								n += 1
							end
							at += #layer
						end
					end
				end
			end
			t.expect(first).toBe("")
			t.expect(short <= n / 1000).toBe(true)
			-- about half as many lines as rev 69, each about twice as long (offline: mean 2.28 units, rev 69 1.2)
			t.expect(sumLen / n >= 1.8 * old69 / oldN).toBe(true)
			t.expect(n <= 0.6 * oldN).toBe(true)
		end)
	end)

	t.test("TRC-04-AC4 drawn line: pieces end to end in their samples, round joints at ends and bends", function()
		local first = ""
		local lines, closed = 0, 0
		for _, b in Biomes.list do
			for _, pr in pairs_() do
				local layout = IceLogic.layout(pr.rarity.id, pr.cls.order * 7 + pr.rarity.tier, pr.cls.id, b.id)
				for _, seam in IceLogic.flat(layout) do
					for _, sc in { Vector2.new(1, 1), Vector2.new(1, 0.62), Vector2.new(0.55, 1) } do
						local l = TraceLogic.line(seam, sc.X, sc.Y)
						local n = #l.melt
						local pieces, joints = SeamGeom.pieces(l.xs, l.ys, l.cum, l.h, n)
						local tag = `{b.id} {pr.cls.id} {pr.rarity.id} scale {sc}`
						local total, px, py = 0, l.xs[1], l.ys[1]
						local lastJ = 1
						local samples: { [number]: boolean } = {}
						for k, p in pieces do
							-- each starts where the last ended
							if math.abs(p.ax - px) > 1e-6 or math.abs(p.ay - py) > 1e-6 then
								first = if first == "" then `{tag}: piece {k} does not start at the last end` else first
							end
							local len = math.sqrt((p.bx - p.ax) ^ 2 + (p.by - p.ay) ^ 2)
							-- inside one sample: no longer than a sample, samples in order
							if len > l.h + 1e-6 or p.j < lastJ or p.j > n then
								first = if first == "" then `{tag}: piece {k} spans samples` else first
							end
							samples[p.j] = true
							lastJ = p.j
							total += len
							px, py = p.bx, p.by
						end
						if math.abs(total - l.length) > 1e-4 * math.max(1, l.length) then
							first = if first == "" then `{tag}: pieces {total} long, the line {l.length}` else first
						end
						for j = 1, n do
							if not samples[j] then
								first = if first == "" then `{tag}: sample {j} has no piece` else first
							end
						end
						-- joints: both ends, and every bend that turns more than about 10 degrees (JOINT_COS);
						-- rev 161: a closed shape has no ends, and its join is a bend like any corner
						local m = #l.xs
						local corners = 0
						for i = 2, if l.closed then m else m - 1 do
							local nx, ny =
								if i < m then l.xs[i + 1] else l.xs[2], if i < m then l.ys[i + 1] else l.ys[2]
							local ux, uy = l.xs[i] - l.xs[i - 1], l.ys[i] - l.ys[i - 1]
							local vx, vy = nx - l.xs[i], ny - l.ys[i]
							local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
							if lu > 1e-9 and lv > 1e-9 and ux * vx + uy * vy < SeamGeom.JOINT_COS * lu * lv then
								corners += 1
							end
						end
						if #joints ~= corners + (if l.closed then 0 else 2) then
							first = if first == "" then `{tag}: {#joints} joints for {corners} bends` else first
						end
						local a, z = joints[1], joints[#joints]
						if l.closed then
							closed += 1
							if l.xs[1] ~= l.xs[m] or l.ys[1] ~= l.ys[m] or not SeamGeom.closed(seam.points) then
								first = if first == "" then `{tag}: a closed shape whose ends differ` else first
							end
						elseif a.x ~= l.xs[1] or a.y ~= l.ys[1] or z.x ~= l.xs[m] or z.y ~= l.ys[m] then
							first = if first == "" then `{tag}: no round end` else first
						end
						lines += 1
					end
				end
			end
		end
		t.expect(first).toBe("")
		t.expect(lines > 500).toBe(true)
		t.expect(closed > 50).toBe(true) -- rev 161: shapes among them
	end)

	t.test("TRC-04-AC2 the gap reads at the drawn width: two lines' clear space is at least a line", function()
		-- the widest a line is drawn in screen-consistent units (THICK, or MIN_PX at the fewest px per unit a
		-- view counts with, PX_MIN: the smallest Small face on a 667 x 375 phone; rev 125: at most
		-- DRAWN_MAX) leaves at least its own width clear between two lines, at every view
		local p = Trace.PX_MIN
		local drawn = TraceLogic.drawn(Trace.THICK, p)
		t.expect(Trace.SEAM_GAP - drawn >= drawn).toBe(true)
		for _, ppu in { 5, Trace.PX_MIN, 28, 31, 40, 80, 200, 400 } do
			local d = TraceLogic.drawn(Trace.THICK, ppu)
			t.expect(Trace.SEAM_GAP - d >= d - 1e-9).toBe(true)
			t.expect(d >= Trace.THICK - 1e-9).toBe(true)
		end
		-- rev 125 (owner: "make the lines a little bigger visually"): thicker than rev 115's 0.09 / 5 px
		t.expect(Trace.THICK >= 0.12 - 1e-9 and Trace.MIN_PX >= 7).toBe(true)
		t.expect(drawn * p > 5).toBe(true)
		-- and one line's hit corridor (TraceLogic.contact at that view, the widest zone) never reaches the
		-- next line's drawn edge
		local zone = 0
		for _, b in Biomes.list do
			zone = math.max(zone, IceLogic.traceRules(b.id).contact)
		end
		t.expect(Trace.SEAM_GAP >= TraceLogic.contact(Trace.THICK, p, zone) + drawn / 2).toBe(true)
	end)
end
