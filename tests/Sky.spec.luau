--!strict
-- Blocky sky (owner 2026-12-04 and 2026-12-05, Config/SkyData, Logic/SkyLogic): pure checks of the clouds:
-- two layers at their own heights and speeds under the aurora (rev 108), each scattered at random and evenly
-- in every weather share with clouds never touching; the whole sky at many moments while the layers slide
-- past one another; the size mix; the cloud outlines (3-15 equal square sections in a balanced outline: no
-- mirror or turn symmetry, no two alike); the closed mesh (one block of height, watertight, rounded exactly
-- where a corner sticks out) and its grey-blue underside; the drift and the seamless wrap; the weather
-- shares, the sun and moon and the budget. Runs offline under Lune (`lune run tools/sim/run_specs.luau
-- Sky.spec`) and in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkyData = require(Shared.Config.SkyData)
local SkyLogic = require(Shared.Logic.SkyLogic)
local WeatherData = require(Shared.Config.WeatherData)

local L = SkyData.WRAP

local function check(problems: { string }, ok: boolean, message: string)
	if not ok then
		table.insert(problems, message)
	end
end

local function report(problems: { string })
	if #problems > 0 then
		error(table.concat(problems, "\n"))
	end
end

local function wrap(d: number): number
	return (d + L) % (2 * L) - L
end

type Spread = {
	n: number,
	ratio: number, -- Clark-Evans
	cv: number,
	bins: number,
	most: number,
	bonds: number,
	empty: number,
	crowd: number,
}

-- How a set of cloud centres spreads over the wrap square, measured round its seams (no edges on a torus):
-- the Clark-Evans ratio (mean nearest-neighbour distance over a random scatter's 0.5 / sqrt(density); 1 is
-- random, above 1 even, below 1 clumped); the nearest-neighbour distances' coefficient of variation (a
-- lattice has 0); the neighbour directions (each centre's 3 nearest, every pair once, in 15-degree bins mod
-- 180: a grid or rows line up on 2-3 bins); the empty square windows of a sixth of the field's area
-- (corners every 1/24 of its side, wrapping); and the most centres within 0.3 x the even spacing of one.
local function spread(pts: { Vector3 }): Spread
	local n = #pts
	local nn: { number } = {}
	local bonds: { [string]: number } = {}
	local crowd = 0
	local close = 0.3 * 2 * L / math.sqrt(math.max(n, 1))
	for i, a in pts do
		local near: { { number } } = {}
		local around = 1
		for j, b in pts do
			if i ~= j then
				local dx, dz = wrap(b.X - a.X), wrap(b.Z - a.Z)
				local d = math.sqrt(dx * dx + dz * dz)
				table.insert(near, { d, j, math.deg(math.atan2(dz, dx)) % 180 })
				around += if d <= close then 1 else 0
			end
		end
		crowd = math.max(crowd, around)
		table.sort(near, function(p, q)
			return p[1] < q[1]
		end)
		nn[i] = if #near > 0 then near[1][1] else 0
		for k = 1, math.min(3, #near) do
			bonds[`{math.min(i, near[k][2])},{math.max(i, near[k][2])}`] = near[k][3]
		end
	end
	local mean, var = 0, 0
	for _, d in nn do
		mean += d / n
	end
	for _, d in nn do
		var += (d - mean) ^ 2 / n
	end
	local bins: { number } = table.create(12, 0)
	local total, hit, most = 0, 0, 0
	for _, a in bonds do
		local b = math.min(12, math.floor(a / 15) + 1)
		bins[b] += 1
		total += 1
	end
	for _, k in bins do
		hit += if k > 0 then 1 else 0
		most = math.max(most, k)
	end
	local W = 2 * L / math.sqrt(6)
	local empty = 0
	for gi = 0, 23 do
		for gj = 0, 23 do
			local ox, oz = -L + gi * 2 * L / 24, -L + gj * 2 * L / 24
			local any = false
			for _, p in pts do
				any = any or ((p.X - ox) % (2 * L) < W and (p.Z - oz) % (2 * L) < W)
			end
			empty += if any then 0 else 1
		end
	end
	return {
		n = n,
		ratio = if n > 1 then mean / (0.5 * 2 * L / math.sqrt(n)) else 0,
		cv = if mean > 0 then math.sqrt(var) / mean else 0,
		bins = hit,
		most = most,
		bonds = total,
		empty = empty,
		crowd = crowd,
	}
end

-- the weather shares checked: the full sky, part skies, Low effects in a full sky and in Clear by day
local CASES = {
	{ share = 1, low = false },
	{ share = 0.8, low = false },
	{ share = 0.55, low = false },
	{ share = 0.3, low = false },
	{ share = 1, low = true },
	{ share = WeatherData.byId.clear.look.clouds or 0.6, low = true },
}

local function caseName(case: { share: number, low: boolean }): string
	return string.format("share %.2f%s", case.share, if case.low then " Low" else "")
end

-- sections' area of a cloud, studs²
local function area(c: SkyLogic.Cloud): number
	return #c.cells * c.section * c.section
end

local function classOf(id: string): any
	for _, s in SkyData.SIZES do
		if s.id == id then
			return s
		end
	end
	return nil
end

return function(t: any)
	t.test("owner 2026-12-05: some clouds higher, some lower: two layers, the near one under the far one", function()
		local problems = {}
		local layers = SkyData.LAYERS
		check(problems, #layers >= 2, "one layer only")
		local total = 0
		for i, layer in layers do
			total += layer.count
			check(problems, layer.altitude[1] < layer.altitude[2], `layer {i}: no band of heights`)
			if i > 1 then
				local below = layers[i - 1]
				-- air between a lower cloud's top and a higher cloud's underside: passing clouds never touch
				check(
					problems,
					below.altitude[2] + SkyData.THICK + 10 <= layer.altitude[1],
					`layers {i - 1} and {i}: clouds could touch`
				)
			end
		end
		check(problems, total == SkyData.COUNT and SkyData.COUNT >= 66, `{total} clouds in the layers`)
		local clouds = SkyLogic.clouds()
		check(problems, #clouds == SkyData.COUNT, `only {#clouds} clouds`)
		local lo, hi, mean = math.huge, -math.huge, 0
		local per: { { number } } = {}
		for i, c in clouds do
			local band = layers[c.layer].altitude
			check(problems, c.pos.Y >= band[1] and c.pos.Y <= band[2], `cloud {i} off its layer's band`)
			lo, hi = math.min(lo, c.pos.Y), math.max(hi, c.pos.Y)
			mean += c.pos.Y / #clouds
			per[c.layer] = per[c.layer] or {}
			table.insert(per[c.layer], c.pos.Y)
		end
		for i, layer in layers do
			local ys: { number } = per[i] or {}
			check(problems, #ys == layer.count, `layer {i}: {#ys} clouds, want {layer.count}`)
			-- every cloud its own height within the band (not one flat sheet per layer)
			local a, b = math.huge, -math.huge
			for _, y in ys do
				a, b = math.min(a, y), math.max(b, y)
			end
			check(problems, b - a >= 0.5 * (layer.altitude[2] - layer.altitude[1]), `layer {i}: heights too alike`)
		end
		-- rev 83 "high" (from 340), the 2026-12-04 "a little lower" (under the old 440), and now more variation
		-- (rev 88: one height): at least 60 studs between the lowest and the highest
		check(problems, lo >= 340, string.format("a cloud at %.0f, under 340 (not high)", lo))
		check(problems, hi < 440, string.format("a cloud at %.0f, not under the old 440", hi))
		check(problems, hi - lo >= 60, string.format("heights span only %.0f studs", hi - lo))
		check(problems, mean >= 340 and mean < 440, string.format("mean height %.0f", mean))
		report(problems)
	end)

	t.test(
		"owner 2026-12-05 (rev 88): each layer scattered at random and evenly in every share; never touching",
		function()
			local problems = {}
			local S = SkyData.SECTION
			local clouds = SkyLogic.clouds()
			-- bounding squares of one layer at least GAP sections apart, measured round the wrap seams
			for i, a in clouds do
				for j, b in clouds do
					if i < j and a.layer == b.layer then
						local dx = math.abs(wrap(a.pos.X - b.pos.X))
						local dz = math.abs(wrap(a.pos.Z - b.pos.Z))
						local need = (a.side + b.side) / 2 + SkyData.GAP * S - 1e-6
						check(problems, dx >= need or dz >= need, `clouds {i} and {j} touch`)
					end
				end
			end
			for li, layer in SkyData.LAYERS do
				-- every quarter of the field holds clouds of the layer (the whole sky over the hub: next test)
				local quads = { 0, 0, 0, 0 }
				for _, c in clouds do
					if c.layer == li then
						local q = (if c.pos.X >= 0 then 1 else 0) + (if c.pos.Z >= 0 then 2 else 0) + 1
						quads[q] += 1
					end
				end
				for q = 1, 4 do
					local want = math.max(1, math.floor(0.12 * layer.count))
					check(problems, quads[q] >= want, `layer {li}: quarter {q} holds {quads[q]}`)
				end
				-- whatever share a weather shows, every layer shows its clouds with rank below it (the first
				-- round(share x count), a half rounding down), spread evenly: Clark-Evans at least 1.3 (from 5
				-- clouds); from 10 clouds the nearest-neighbour distances vary (CV at least 0.1: not a lattice) and
				-- the neighbour directions fill at least 6 of 12 bins with none above 30 % (no rows or grid)
				for _, case in CASES do
					local shown: { Vector3 } = {}
					for _, c in clouds do
						if c.layer == li and SkyLogic.shows(c, case.share, case.low) then
							table.insert(shown, c.pos)
						end
					end
					local eff = SkyLogic.coverage(li, case.share, case.low)
					local name = `layer {li} {caseName(case)} ({#shown} clouds)`
					local first = math.ceil(eff * layer.count + 0.5) - 1
					check(problems, #shown == first, `{name}: not the first {eff} of the layer`)
					local s = spread(shown)
					if s.n >= 5 then
						check(
							problems,
							s.ratio >= 1.3,
							string.format("%s: Clark-Evans ratio %.2f (clumped)", name, s.ratio)
						)
					end
					if s.n >= 10 then
						check(
							problems,
							s.cv >= 0.1,
							string.format("%s: nearest-neighbour spread %.3f (a lattice)", name, s.cv)
						)
						check(
							problems,
							s.bins >= 6 and s.most <= 0.3 * s.bonds,
							`{name}: neighbour directions in {s.bins} bins, {s.most} of {s.bonds} in one (rows or a grid)`
						)
					end
				end
			end
			report(problems)
		end
	)

	t.test("rev 108: the whole sky at any moment, layers sliding past one another: no holes, no crowds", function()
		local problems = {}
		local clouds = SkyLogic.clouds()
		-- 96 moments at server times (about 1.8e9 s), 1013.7 s apart: the layers drift 0.9 studs/s apart, so
		-- these are 96 different overlays of the two layers
		local K = 96
		for _, case in CASES do
			local eff = case.share * (if case.low then SkyData.LOW_SHARE else 1)
			local sum, low, holes, worstHoles, crowd, rows = 0, math.huge, 0, 0, 0, 0
			local thinQuarter, thinMiddle = 0, 0
			for k = 0, K - 1 do
				local at = 1.8e9 + k * 1013.7
				local pts: { Vector3 } = {}
				local quads, mid = { 0, 0, 0, 0 }, 0
				for _, c in clouds do
					if SkyLogic.shows(c, case.share, case.low) then
						local p = SkyLogic.place(c.pos, Vector3.zero, at, c.speed)
						table.insert(pts, p)
						local q = (if p.X >= 0 then 1 else 0) + (if p.Z >= 0 then 2 else 0) + 1
						quads[q] += 1
						mid += if math.abs(p.X) < L / 2 and math.abs(p.Z) < L / 2 then 1 else 0
					end
				end
				local s = spread(pts)
				sum += s.ratio / K
				low = math.min(low, s.ratio)
				holes += s.empty / K
				worstHoles = math.max(worstHoles, s.empty)
				crowd = math.max(crowd, s.crowd)
				rows += if s.bins >= 6 and s.most <= 0.3 * s.bonds then 0 else 1
				-- owner (2026-12-04): as many clouds over the hub (the camera, the field's middle) as at the edges
				for q = 1, 4 do
					thinQuarter += if quads[q] >= 0.12 * #pts then 0 else 1
				end
				thinMiddle += if mid >= math.floor(0.5 * 0.25 * #pts) then 0 else 1
			end
			local name = caseName(case)
			-- a cloud of one layer never crowds another of its layer: at most one per layer close together
			check(problems, crowd <= #SkyData.LAYERS, `{name}: {crowd} clouds crowd together`)
			-- on average more even than a random scatter, and never far below one
			check(problems, sum >= 1.1, string.format("%s: mean Clark-Evans %.2f over moments", name, sum))
			check(problems, low >= 0.75, string.format("%s: Clark-Evans %.2f at one moment (a clump)", name, low))
			if eff >= 0.55 - 1e-9 then
				-- from 20 clouds: never rows or a grid
				check(problems, rows == 0, `{name}: rows or a grid at {rows} moments`)
			end
			if eff >= 1 - 1e-9 then
				-- a full sky never has a hole, and every quarter and the middle hold their share
				check(problems, worstHoles == 0, `{name}: {worstHoles} empty windows at one moment`)
				check(problems, thinQuarter == 0, `{name}: a thin quarter at {thinQuarter} moments`)
				check(problems, thinMiddle == 0, `{name}: few clouds over the hub at {thinMiddle} moments`)
			elseif eff >= 0.55 - 1e-9 then
				check(problems, holes <= 2, string.format("%s: %.1f empty windows on average", name, holes))
				check(problems, worstHoles <= 24, `{name}: {worstHoles} empty windows at one moment`)
			end
		end
		report(problems)
	end)

	t.test("owner 2026-12-05: 60 % medium, 25 % small, 15 % massive; each cloud's squares equal", function()
		local problems = {}
		local shares = 0
		for _, s in SkyData.SIZES do
			shares += s.share
		end
		check(problems, math.abs(shares - 1) < 1e-9, "size shares do not add up")
		local function mix(clouds: { SkyLogic.Cloud }, tag: string, tolerance: number)
			local count: { [string]: number } = {}
			for _, c in clouds do
				count[c.size] = (count[c.size] or 0) + 1
			end
			for _, s in SkyData.SIZES do
				local got = (count[s.id] or 0) / #clouds
				check(
					problems,
					math.abs(got - s.share) <= tolerance,
					string.format("%s: %s %.0f %% (want %.0f %%)", tag, s.id, got * 100, s.share * 100)
				)
			end
		end
		local clouds = SkyLogic.clouds()
		mix(clouds, "the sky", 0.04)
		-- every layer, and every prefix of it (what a weather share shows), keeps the mix within 2 clouds
		for li in SkyData.LAYERS do
			local count: { [string]: number } = {}
			local k = 0
			for _, c in clouds do
				if c.layer == li then
					k += 1
					count[c.size] = (count[c.size] or 0) + 1
					for _, s in SkyData.SIZES do
						local off = (count[s.id] or 0) - s.share * k
						check(problems, math.abs(off) < 2, `layer {li}: {s.id} off by {off} after {k} clouds`)
					end
				end
			end
		end
		-- the class sets each cloud's squares (equal in a cloud) and its sections
		local most: { [string]: number } = {}
		local least: { [string]: number } = {}
		local width: { [string]: number } = {}
		local n: { [string]: number } = {}
		for i, c in clouds do
			local s = classOf(c.size)
			check(problems, s ~= nil, `cloud {i}: no size class`)
			if s then
				check(
					problems,
					math.abs(c.section - SkyData.SECTION * s.scale) < 1e-9,
					`cloud {i}: squares off its class`
				)
				check(
					problems,
					#c.cells >= s.sections[1] and #c.cells <= s.sections[2],
					`cloud {i}: {#c.cells} sections in a {c.size} cloud`
				)
			end
			most[c.size] = math.max(most[c.size] or 0, area(c))
			least[c.size] = math.min(least[c.size] or math.huge, area(c))
			width[c.size] = (width[c.size] or 0) + c.width
			n[c.size] = (n[c.size] or 0) + 1
		end
		-- small, medium and massive never overlap in area, and the massive ones are clearly wider
		check(problems, (most.small or 0) < (least.medium or 0), "a small cloud as large as a medium one")
		check(problems, (most.medium or 0) < (least.large or 0), "a medium cloud as large as a massive one")
		local wm = (width.medium or 0) / math.max(n.medium or 0, 1)
		local wl = (width.large or 0) / math.max(n.large or 0, 1)
		local ws = (width.small or 0) / math.max(n.small or 0, 1)
		check(problems, wl >= 1.5 * wm, string.format("massive clouds %.0f wide, medium %.0f", wl, wm))
		check(problems, ws <= 0.8 * wm, string.format("small clouds %.0f wide, medium %.0f", ws, wm))
		-- the mix holds for other seeds too (deterministic per seed)
		for seed = 1, 6 do
			local other = SkyLogic.layout(seed * 1009)
			check(problems, #other == SkyData.COUNT, `seed {seed * 1009}: {#other} clouds`)
			mix(other, `seed {seed * 1009}`, 0.05)
			local again = SkyLogic.layout(seed * 1009)
			local same = #again == #other
			for i, c in other do
				same = same and again[i].footprint == c.footprint and again[i].pos == c.pos and again[i].size == c.size
			end
			check(problems, same, `seed {seed * 1009}: not deterministic`)
		end
		report(problems)
	end)

	t.test("owner: 3-15 equal square sections, connected, never symmetric, no two alike", function()
		local problems = {}
		local seen: { [string]: number } = {}
		local counts: { [number]: boolean } = {}
		local small, large = false, false
		for i, c in SkyLogic.clouds() do
			local n = #c.cells
			counts[n] = true
			small = small or n <= 5
			large = large or n >= 12
			check(problems, n >= SkyData.SECTIONS[1] and n <= SkyData.SECTIONS[2], `cloud {i}: {n} sections`)
			local set: { [string]: boolean } = {}
			local wx, wz = 0, 0
			for _, cc in c.cells do
				local k = `{cc[1]},{cc[2]}`
				check(problems, not set[k], `cloud {i}: two sections on one spot`)
				set[k] = true
				wx, wz = math.max(wx, cc[1] + 1), math.max(wz, cc[2] + 1)
			end
			check(problems, wx <= SkyData.MAX_SPAN and wz <= SkyData.MAX_SPAN, `cloud {i}: {wx} x {wz} sections`)
			check(problems, math.abs(c.side - math.max(wx, wz) * c.section) < 1e-6, `cloud {i}: bounding square off`)
			-- an L of three is the only small shape there is; every other outline has no symmetry
			local smallL = n == 3 and wx == 2 and wz == 2
			check(problems, smallL or not SkyLogic.symmetric(c.cells), `cloud {i}: a symmetric outline`)
			check(problems, seen[c.footprint] == nil, `clouds {seen[c.footprint]} and {i}: the same outline`)
			seen[c.footprint] = i
			-- connected edge to edge
			local reached: { [string]: boolean } = { [`{c.cells[1][1]},{c.cells[1][2]}`] = true }
			local stack: { { number } } = { c.cells[1] }
			local got = 1
			while #stack > 0 do
				local p = table.remove(stack) :: { number }
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local k = `{p[1] + d[1]},{p[2] + d[2]}`
					if set[k] and not reached[k] then
						reached[k] = true
						got += 1
						table.insert(stack, { p[1] + d[1], p[2] + d[2] })
					end
				end
			end
			check(problems, got == n, `cloud {i}: sections not connected`)
			-- owner: "щоб розташування секцій хмар не було незбалансованим": near-square box, well filled,
			-- mass in the middle, no thin arms, no corner-only touches, no holes
			check(problems, math.abs(wx - wz) <= 1, `cloud {i}: a {wx} x {wz} box`)
			check(problems, n < 5 or n / (wx * wz) >= SkyData.FILL, `cloud {i}: fills {n} of {wx * wz}`)
			local mx, mz, leaves = 0, 0, 0
			for _, cc in c.cells do
				mx += cc[1] + 0.5
				mz += cc[2] + 0.5
				local around = 0
				for _, dd in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					around += if set[`{cc[1] + dd[1]},{cc[2] + dd[2]}`] then 1 else 0
				end
				leaves += if around <= 1 then 1 else 0
			end
			check(problems, math.abs(mx / n - wx / 2) <= SkyData.OFF_CENTRE * wx + 1e-9, `cloud {i}: lopsided along X`)
			check(problems, math.abs(mz / n - wz / 2) <= SkyData.OFF_CENTRE * wz + 1e-9, `cloud {i}: lopsided along Z`)
			check(problems, leaves <= (if n >= 6 then 1 else 2), `cloud {i}: {leaves} sections hang by one side`)
			check(problems, SkyLogic.balanced(c.cells), `cloud {i}: not balanced`)
		end
		local kinds = 0
		for _ in counts do
			kinds += 1
		end
		check(problems, kinds >= 8, "cloud sizes too even")
		check(problems, small and large, "no small or no large clouds")
		report(problems)
	end)

	t.test("owner: one block of height, a closed mesh, rounded exactly where a corner sticks out", function()
		local problems = {}
		local M = SkyData.ARC
		local h = SkyData.THICK / 2
		check(problems, math.abs(SkyData.TRANSPARENCY - 0.25) < 1e-9, "clouds not 75 % visible")
		local function pk(v: Vector3): string
			return string.format("%.3f,%.3f,%.3f", v.X, v.Y, v.Z)
		end
		for i, c in SkyLogic.clouds() do
			local S = c.section
			local r = S * SkyData.CORNER
			check(problems, SkyData.THICK >= 8 and SkyData.THICK <= S / 2, `cloud {i}: depth off for its squares`)
			local m = SkyLogic.mesh(c.cells, S)
			local set: { [string]: boolean } = {}
			local wx, wz = 0, 0
			for _, cc in c.cells do
				set[`{cc[1]},{cc[2]}`] = true
				wx, wz = math.max(wx, cc[1] + 1), math.max(wz, cc[2] + 1)
			end
			-- watertight: every directed edge once, its reverse once (by position)
			local edges: { [string]: number } = {}
			local volume = 0
			local top = 0
			local bad = 0
			check(problems, #m.tones == #m.verts, `cloud {i}: {#m.tones} tones for {#m.verts} vertices`)
			for _, tr in m.tris do
				local A, B, C = m.verts[tr[1]], m.verts[tr[2]], m.verts[tr[3]]
				for _, e in { { A, B }, { B, C }, { C, A } } do
					local k = pk(e[1]) .. ">" .. pk(e[2])
					edges[k] = (edges[k] or 0) + 1
				end
				local n = (B - A):Cross(C - A)
				bad += if n.Magnitude < 1e-6 then 1 else 0
				volume += A:Dot(B:Cross(C)) / 6
				if n.Y > 0 and math.abs(A.Y - h) < 1e-6 then
					top += n.Magnitude / 2
				end
			end
			local open = 0
			for k, count in edges do
				local a, b = string.match(k, "^(.-)>(.-)$")
				open += if count ~= 1 or edges[(b :: string) .. ">" .. (a :: string)] ~= 1 then 1 else 0
			end
			check(problems, open == 0, `cloud {i}: {open} open or doubled edges`)
			check(problems, bad == 0, `cloud {i}: {bad} flat triangles`)
			for _, v in m.verts do
				check(problems, math.abs(math.abs(v.Y) - h) < 1e-6, `cloud {i}: a vertex off the two faces`)
				check(
					problems,
					math.abs(v.X) <= wx * S / 2 + 1e-4 and math.abs(v.Z) <= wz * S / 2 + 1e-4, -- float32 vertices
					`cloud {i}: a vertex off its box`
				)
			end
			-- the rounded corners: exactly where a corner sticks out
			local corners = 0
			for _, cc in c.cells do
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						if not set[`{cc[1] + sx},{cc[2]}`] and not set[`{cc[1]},{cc[2] + sz}`] then
							corners += 1
						end
					end
				end
			end
			local fan = M * 0.5 * r * r * math.sin(math.pi / 2 / M)
			local want = #c.cells * S * S - corners * (r * r - fan)
			check(problems, math.abs(top - want) < 1e-6 * want + 1e-3, `cloud {i}: top {top}, want {want}`)
			-- outward: the enclosed volume is the top's area times the depth
			check(
				problems,
				math.abs(volume - want * 2 * h) < 1e-6 * volume + 1e-2,
				`cloud {i}: faces turned inward ({volume})`
			)
		end
		report(problems)
	end)

	t.test("owner 2026-12-05: a very light grey-blue underside, soft, still bright, in every weather", function()
		local problems = {}
		local function luma(c: Color3): number
			return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
		end
		local T = SkyData.TONE
		check(problems, T.top.R == 1 and T.top.G == 1 and T.top.B == 1, "the top is not white")
		-- grey-blue: blue the strongest, red the weakest, a light tint (not a colour)
		for name, c: Color3 in { core = T.core, rim = T.rim } :: { [string]: Color3 } do
			check(problems, c.B >= c.G and c.G > c.R, `the {name} is not grey-blue`)
			check(problems, c.B - c.R <= 0.25, `the {name} is more than a light tint`)
		end
		-- soft: the middle a little deeper than the rim; still bright (rev 88's flat underside was 0.88)
		check(
			problems,
			luma(T.core) < luma(T.rim) and luma(T.rim) < 1,
			"the underside's middle not deeper than its rim"
		)
		check(problems, luma(T.core) >= 0.84, string.format("the core at %.3f is too dark", luma(T.core)))
		for i, c in SkyLogic.clouds() do
			local m = SkyLogic.mesh(c.cells, c.section)
			local under, sum, wallFeet, wallTops = 0, 0, 0, 0
			for _, tr in m.tris do
				local A, B, C = m.verts[tr[1]], m.verts[tr[2]], m.verts[tr[3]]
				local nY = (B - A):Cross(C - A).Y
				if nY < -1e-6 then
					-- the underside, area-weighted mean brightness
					local a = (B - A):Cross(C - A).Magnitude / 2
					local tone = 0
					for _, vi in tr do
						tone += luma(m.tones[vi]) / 3
					end
					under += a
					sum += a * tone
				end
			end
			for vi, v in m.verts do
				local tone = m.tones[vi]
				if v.Y > 0 then
					wallTops += if tone == T.top then 0 else 1
				else
					-- every underside and wall-foot tone lies between the core and the rim
					local ok = tone.R >= T.core.R - 1e-6 and tone.R <= T.rim.R + 1e-6 and tone.B >= tone.R
					wallFeet += if ok then 0 else 1
				end
			end
			check(problems, wallTops == 0, `cloud {i}: {wallTops} top vertices not white`)
			check(problems, wallFeet == 0, `cloud {i}: {wallFeet} underside tones off the core-rim range`)
			local mean = sum / under
			check(problems, mean >= 0.88 and mean <= 0.95, string.format("cloud %d: underside at %.3f", i, mean))
			-- the middle of the underside is the deepest, its outline the lightest
			check(problems, SkyLogic.tone(0) == T.core and SkyLogic.tone(1) == T.rim, "tone ends off")
		end
		-- with every weather's cloud colour by day and night (WeatherController: cloudTint, nightCloudTint)
		local tints: { [string]: Color3 } = { day = SkyData.DAY, night = SkyData.NIGHT }
		for _, w in WeatherData.list do
			tints[`{w.id} day`] = w.look.cloudTint or SkyData.DAY
			tints[`{w.id} night`] = w.look.nightCloudTint or SkyData.NIGHT
		end
		for name, tint in tints do
			local function times(a: Color3): Color3
				return Color3.new(a.R * tint.R, a.G * tint.G, a.B * tint.B)
			end
			local top, core, rim = times(T.top), times(T.core), times(T.rim)
			-- a touch bluer underneath than on top, and only a little darker
			check(problems, core.B / core.R > top.B / top.R + 0.05, `{name}: the underside reads no bluer`)
			local k = luma(core) / luma(top)
			check(problems, k >= 0.82 and k <= 0.95, string.format("%s: the core at %.2f of the top", name, k))
			check(problems, luma(rim) / luma(top) >= 0.9, `{name}: the rim too dark`)
		end
		report(problems)
	end)

	t.test("owner 2026-12-05: near clouds drift a little faster, far ones slower; one wind; a seamless wrap", function()
		local problems = {}
		local layers = SkyData.LAYERS
		for i, layer in layers do
			check(problems, layer.speed > 0 and layer.speed <= 6, `layer {i}: the drift is not slow`)
			if i > 1 then
				local near = layers[i - 1]
				-- in studs per second and as seen from below (speed over height)
				check(problems, near.speed > layer.speed, `layer {i - 1} not faster than layer {i}`)
				local nearSeen = near.speed / ((near.altitude[1] + near.altitude[2]) / 2)
				local farSeen = layer.speed / ((layer.altitude[1] + layer.altitude[2]) / 2)
				check(problems, nearSeen >= 1.3 * farSeen, string.format("parallax only x%.2f", nearSeen / farSeen))
				-- "трохи": a little, not a race
				check(problems, near.speed <= 1.6 * layer.speed, "the near layer races the far one")
			end
		end
		for _, layer in layers do
			local v = layer.speed
			local pos = Vector3.new(100, layer.altitude[1], -150)
			local a = SkyLogic.place(pos, Vector3.zero, 0, v)
			-- a camera walking 200 studs leaves the cloud where it is (real parallax, not carried along)
			local b = SkyLogic.place(pos, Vector3.new(120, 0, 160), 0, v)
			check(problems, (a - b).Magnitude < 1e-3, "the cloud moves with the camera")
			-- one second later it has moved its layer's speed along the wind
			local c = SkyLogic.place(pos, Vector3.zero, 1, v)
			check(problems, math.abs((c - a).Magnitude - v) < 1e-3, "the drift speed is off")
			check(problems, (c - a).Unit:Dot(SkyData.WIND.Unit) > 0.999, "the drift is not along the wind")
			-- gate 7: at real server times (about 1.8e9 s) the drift stays smooth, not 512-stud jumps
			local big = 1.8e9 + 0.37
			local p0 = SkyLogic.place(pos, Vector3.zero, big, v)
			local p1 = SkyLogic.place(pos, Vector3.zero, big + 1, v)
			local step = (p1 - p0).Magnitude
			check(
				problems,
				math.abs(step - v) < 0.05 or step > L,
				string.format("at server time 1.8e9 a second moves a cloud %.2f studs", step)
			)
			-- always within the wrap square round the camera
			for k = 0, 50 do
				local cam = Vector3.new(k * 377 - 9000, 0, k * -211 + 4000)
				local q = SkyLogic.place(pos, cam, k * 913, v)
				check(problems, math.abs(q.X - cam.X) <= L and math.abs(q.Z - cam.Z) <= L, "a cloud left the field")
			end
			-- seamless: over a whole crossing of the field, frame by frame (30 fps), a cloud only jumps (the
			-- wrap) where it is faded out on both sides of the jump
			local seams, popped = 0, 0
			local last = SkyLogic.place(pos, Vector3.zero, big, v)
			local frames = math.ceil(2 * L * 1.5 / v * 30)
			for f = 1, frames do
				local q = SkyLogic.place(pos, Vector3.zero, big + f / 30, v)
				if (q - last).Magnitude > v / 30 + 0.01 then
					seams += 1
					local before = SkyLogic.fade(math.sqrt(last.X ^ 2 + last.Z ^ 2))
					local after = SkyLogic.fade(math.sqrt(q.X ^ 2 + q.Z ^ 2))
					popped += if before > 0 or after > 0 then 1 else 0
				end
				last = q
			end
			check(problems, seams >= 1, "no wrap seen while crossing the field")
			check(problems, popped == 0, `{popped} visible jumps at the wrap`)
		end
		-- every cloud carries its layer's speed
		for i, c in SkyLogic.clouds() do
			check(problems, c.speed == layers[c.layer].speed, `cloud {i}: not its layer's speed`)
		end
		report(problems)
	end)

	t.test("weather shares: more and greyer clouds in snow; Low shows fewer in every layer", function()
		local problems = {}
		local function share(id: string): number
			return WeatherData.byId[id].look.clouds or 0.5
		end
		check(problems, share("blizzard") >= share("snowfall"), "blizzard has fewer clouds than snowfall")
		check(problems, share("snowfall") > share("clear"), "snowfall has no more clouds than clear")
		check(problems, share("aurora") <= 0.7, "Aurora Night clouds would bury the aurora")
		for _, w in WeatherData.list do
			local c = w.look.clouds or 0.5
			check(problems, c >= 0 and c <= 1, `{w.id} share out of range`)
		end
		local snow = WeatherData.byId.snowfall.look.cloudTint :: Color3
		local bliz = WeatherData.byId.blizzard.look.cloudTint :: Color3
		check(problems, bliz.R < snow.R and snow.R < SkyData.DAY.R, "snow clouds not greyer than day clouds")
		for li in SkyData.LAYERS do
			local all, low = 0, 0
			for _, c in SkyLogic.clouds() do
				if c.layer == li then
					all += if SkyLogic.shows(c, 1, false) then 1 else 0
					low += if SkyLogic.shows(c, 1, true) then 1 else 0
				end
			end
			check(problems, low <= 0.7 * all, `layer {li}: Low effects shows nearly as many clouds`)
			check(problems, low >= 1, `layer {li}: Low effects shows none`)
		end
		report(problems)
	end)

	t.test("square sun and moon: the engine's bodies with a rounded square texture, the moon smaller", function()
		local problems = {}
		check(problems, SkyData.REPLACE_BODIES == true, "the engine's round discs are not replaced")
		-- owner: "квадратні, пласкі, з заокругленими краями": the client's rounded white square
		check(
			problems,
			SkyData.BODY_TEXTURE == "rbxasset://textures/ui/RoundedRect8px.png",
			"not the rounded square texture"
		)
		check(problems, SkyData.SUN.size > SkyData.MOON.size, "the moon is not smaller than the sun")
		local across = SkyData.SUN.size * SkyData.BODY_FILL
		check(problems, across >= 4 and across <= 8, "the sun's size is off")
		-- hidden in a blizzard, shown in Clear, snowfall and on an Aurora Night
		local function density(id: string): number
			return WeatherData.byId[id].look.density or 0.46
		end
		check(problems, density("blizzard") >= SkyData.BODY_HIDE_DENSITY, "the sun shows through a blizzard")
		for _, id in { "clear", "snowfall", "aurora" } do
			check(problems, density(id) < SkyData.BODY_HIDE_DENSITY, `the sun is hidden in {id}`)
		end
		report(problems)
	end)

	t.test("storm banks preserve clear skies, blend gently and keep dark colours", function()
		local clouds = SkyLogic.clouds()
		local generated = SkyLogic.layout(SkyData.SEED, true)
		assert(#generated == #clouds, "cache length")
		for i, c in clouds do
			assert(generated[i].pos == c.pos and generated[i].footprint == c.footprint, "shape cache diverged")
		end
		local function count(share: number, low: boolean): number
			local n = 0
			for _, c in clouds do
				n += if SkyLogic.shows(c, share, low) then 1 else 0
			end
			return n
		end
		assert(count(0.6, false) == 22 and count(0.6, true) == 12, "clear-day cloud count")
		assert(count(0.4, false) == 15 and count(0.65, false) == 24, "clear night and aurora")
		assert(count(0.9, false) >= 55 and count(0.9, true) >= 28, "snowfall coverage")
		assert(count(1, false) == #clouds and count(1, true) <= 38, "full and low coverage")
		local dark = Color3.fromHex("#111628")
		assert(
			SkyLogic.storm(0.65, dark) == 0 and SkyLogic.storm(1, SkyData.NIGHT) == 0,
			"storm opacity outside thunder"
		)
		assert(SkyLogic.alpha(SkyData.FADE_STEPS, SkyLogic.storm(1, dark)) < 0.05, "dark sky bleed")
		assert(SkyLogic.alpha(0, 1) == 1 and SkyLogic.alpha(SkyData.FADE_STEPS) == 0.25, "default opacity")
		local mid = SkyLogic.blend(0, true, SkyData.FADE_TIME / 2)
		assert(mid == 0.5 and SkyLogic.blend(mid, false, SkyData.FADE_TIME / 2) == 0, "weather blend continuity")
	end)

	t.test("storm budget and the edge fade", function()
		local problems = {}
		local tris, verts, cover = 0, 0, 0
		for i, c in SkyLogic.clouds() do
			local m = SkyLogic.mesh(c.cells, c.section)
			tris += #m.tris
			verts = math.max(verts, #m.verts)
			cover += area(c) / c.pos.Y ^ 2
			if i == 37 then
				local budget = SkyData.BASE_BUDGET
				assert(tris <= budget.tris and verts <= budget.verts and cover <= budget.cover, "base budget")
			end
		end
		check(problems, tris == SkyLogic.triCount(), "triCount off")
		check(problems, tris <= SkyData.BUDGET.tris and tris <= SkyData.MAX_TRIS, `{tris} triangles`)
		check(problems, verts <= SkyData.BUDGET.verts, `a cloud of {verts} vertices`)
		check(problems, cover <= SkyData.BUDGET.cover, string.format("the clouds cover %.3f of the sky", cover))
		check(problems, #SkyLogic.clouds() <= 80, "too many carrier parts")
		-- full inside, gone before the wrap (no pop), never rising again
		check(problems, SkyLogic.fade(0) == 1 and SkyLogic.fade(0.6 * L) == 1, "near clouds faded")
		check(problems, SkyLogic.fade(0.96 * L) == 0, "a cloud still shows at the wrap")
		local last = 1
		for d = 0, L, 10 do
			local f = SkyLogic.fade(d)
			check(problems, f <= last + 1e-9, "the fade rises again")
			last = f
		end
		report(problems)
	end)

	-- Spec rev 143 (owner 2026-12-08: "remove the clouds from Sanctum")
	t.test(
		"rev 143: no cloud hangs over the Sanctuary; one drifting in fades out before its edge gets there",
		function()
			local problems = {}
			local Biomes = require(Shared.Config.Biomes)
			check(problems, table.find(SkyData.CLEAR_ZONES, "sanctum") ~= nil, "the Sanctuary keeps its clouds")
			local b = Biomes.byId.sanctum
			local hx, hz = b.size.X / 2, b.size.Y / 2
			local widest = 0
			for _, c in SkyLogic.clouds() do
				widest = math.max(widest, c.width)
			end
			local reach = widest * 0.71
			-- over the zone, at its corners and with its edge just outside: hidden
			for _, q in { { 0, 0 }, { hx, hz }, { -hx, -hz }, { hx + reach - 1, 0 }, { 0, -hz - reach + 1 } } do
				local v = SkyLogic.clear(b.origin.X + q[1], b.origin.Z + q[2], reach)
				check(problems, v == 0, `a cloud shows over the Sanctuary at {q[1]}, {q[2]} ({v})`)
			end
			-- far from it (the lobby, zone 1): full
			check(problems, SkyLogic.clear(0, 0, reach) == 1, "a cloud fades over the lobby")
			local first = Biomes.list[1]
			check(problems, SkyLogic.clear(first.origin.X, first.origin.Z, reach) == 1, "a cloud fades over zone 1")
			-- the fade grows with distance and never pops: one CLEAR_MARGIN from no cloud to the whole cloud
			local last = 0
			for d = 0, SkyData.CLEAR_MARGIN + 40, 5 do
				local v = SkyLogic.clear(b.origin.X + hx + reach + d, b.origin.Z, reach)
				check(
					problems,
					v >= last - 1e-9 and v - last <= 5 / SkyData.CLEAR_MARGIN + 1e-6,
					`the fade jumps at {d}`
				)
				last = v
			end
			check(problems, last == 1, "a cloud past the margin is still faded")
			report(problems)
		end
	)
end
