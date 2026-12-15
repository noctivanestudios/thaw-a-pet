--!strict
-- Crack layouts (rev 19 thaw rework; spec rev 69, docs/notes/TRACE-REWORK.md; rev 115 fewer, longer
-- lines, tests/SeamLayout.spec for the layout rules). Unit: every block gets its own seeded layout of
-- layers inside the face; twice the rarity's line length (x Trace.LINES), in the class range + rarity
-- extras + the zone's extras seams (rev 115: no longer doubled; at least the line / SEAM_MAX), a short
-- seam grows to MIN_SEAM; rarer ice has more lines and layers, later zones more and
-- bendier seams; a layer holds at most FACE_SEAMS seams and FACE_LENGTH of line (else another layer);
-- different blocks get different cracks; an honest hand melts out sampled layouts of every class and
-- rarity at the needed heat, and the server's replay of its samples (bank included) agrees. Engine
-- (Play with a player, t.skip otherwise): a live block's attributes give the client the server's
-- layout, and samples alternating between two lines melt no more than the time that passed.
-- Spec rev 161 (crack shapes, Logic/SeamShapes): a layer's crack set is lines, big shapes or a cluster of
-- small ones (the zone's Trace.SHAPE_MIX). The line rules above are checked on all-line layouts
-- (SeamShapes.force: the layouts rev 115 made, the same draws); shape layers have their own test.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local Trace = require(Shared.Config.Trace) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local SeamShapes = require(Shared.Logic.SeamShapes) :: any
local SeamGeom = require(Shared.Logic.SeamGeom) :: any

-- `fn` with every layer's crack set forced (SeamShapes.force; restored even when `fn` fails).
local function forced(regime: string, fn: () -> ())
	SeamShapes.force.regime = regime
	local ok, err = pcall(fn :: any)
	SeamShapes.force.regime = nil
	if not ok then
		error(err, 0)
	end
end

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

local function sameLayout(a: { any }, b: { any }): boolean
	if #a ~= #b then
		return false
	end
	for i, s in a do
		if #s.points ~= #b[i].points or s.length ~= b[i].length then
			return false
		end
		for k, p in s.points do
			if p ~= b[i].points[k] then
				return false
			end
		end
	end
	return true
end

local function sameLayers(a: { any }, b: { any }): boolean
	if #a ~= #b then
		return false
	end
	for i, layer in a do
		if not sameLayout(layer, b[i]) then
			return false
		end
	end
	return true
end

-- The seam count IceLogic.shape draws for a seed before the doubling (the class range draws, rarer
-- prizes leaning to its upper end): re-drawn here from the same stream.
local function drawnCount(seed: number, rarity: any, cls: any): number
	local rng = Random.new(seed)
	local lo, hi = cls.seams[1], math.max(cls.seams[1], cls.seams[2])
	local count = lo
	for _ = 1, hi - lo do
		if rng:NextNumber() < 0.25 + 0.08 * (rarity.tier - 1) then
			count += 1
		end
	end
	return count
end

return function(t: any)
	t.test("THAW rev 115 layout: seeded layers inside the face, twice the line in fewer, longer seams", function()
		forced("lines", function()
			local h = IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN + 1e-4
			local checked, grown = 0, 0
			local all = pairs_()
			for _, biome in Biomes.list do
				local zt = IceLogic.traceRules(biome.id)
				for _, pr in all do
					for seed = 1, 6 do
						local sd = seed * 104729 + pr.cls.order * 31 + pr.rarity.tier
						local layers = IceLogic.layout(pr.rarity.id, sd, pr.cls.id, biome.id)
						t.expect(sameLayers(layers, IceLogic.layout(pr.rarity.id, sd, pr.cls.id, biome.id))).toBe(true)
						local seams = IceLogic.flat(layers)
						-- rev 115: (drawn + rarity extras + zone extras), at least the line / SEAM_MAX
						local line = pr.rarity.seam * Trace.LINES
						local want = math.max(
							drawnCount(sd, pr.rarity, pr.cls) + (Trace.RARITY_SEAMS[pr.rarity.tier] or 0) + zt.seams,
							math.ceil(line / Trace.SEAM_MAX - 1e-9)
						)
						t.expect(#seams).toBe(want)
						t.expect(#seams >= pr.cls.seams[1]).toBe(true)
						-- twice the rarity's line length planned, more when a short seam grew to MIN_SEAM; placed
						-- within SEAM_FILL of it (a crowded face may end a line a little early: SeamLayout.spec)
						local _, lengths = IceLogic.shape(Random.new(sd), pr.rarity.id, pr.cls.id, biome.id)
						local planned, total = 0, 0
						for _, len in lengths do
							planned += len
							t.expect(len >= IceLogic.MIN_SEAM - 1e-5).toBe(true)
						end
						for _, seam in seams do
							total += seam.length
							for _, p in seam.points do
								t.expect(math.abs(p.X) <= h and math.abs(p.Y) <= h).toBe(true)
							end
						end
						t.expect(planned >= line - 1e-4).toBe(true)
						t.expect(total >= Trace.SEAM_FILL * planned - 1e-4).toBe(true)
						if planned > line + 1e-4 then
							grown += 1
						end
						-- layers: at least the rarity's, at most MAX_LAYERS; each within one face's share
						t.expect(#layers >= math.min(#seams, Trace.RARITY_LAYERS[pr.rarity.tier])).toBe(true)
						t.expect(#layers <= Trace.MAX_LAYERS).toBe(true)
						if #layers < Trace.MAX_LAYERS then
							for _, layer in layers do
								t.expect(#layer >= 1 and #layer <= Trace.FACE_SEAMS).toBe(true)
								t.expect(IceLogic.work(layer) <= Trace.FACE_LENGTH + 1e-4).toBe(true)
							end
						end
						-- the layer counts come from IceLogic.shape (the same draws)
						local counts = IceLogic.shape(Random.new(sd), pr.rarity.id, pr.cls.id, biome.id)
						t.expect(table.concat(counts, ",")).toBe(table.concat(ThawAssist.counts(layers), ","))
						checked += 1
					end
				end
			end
			t.expect(checked).toBe(6 * #all * #Biomes.list)
			-- Short seams grow rather than the count giving way (the rev 33 rule that would undo the
			-- doubling). Studio B68-2: this asserted `grown > 0` over the sample above, which holds only
			-- when the engine's Random happens to draw a short seam for one of these seeds: since rev 115's
			-- fewer, longer seams a seam falls under MIN_SEAM only on a rare draw (offline's xorshift
			-- stream draws one, Studio's never does, and LUNE_RANDOM_SALT=6 does not either). The rule is
			-- now checked on forced draws below, whatever the stream; the sample's count is printed.
			print(`[Seams] rev 115 sample: {grown} of {checked} layouts grew a short seam`)
			-- a Medium Common in the Polar Expanse: 2-3 seams + 2 zone extras over 2 x 3 units. The draws: the
			-- class's extra seam taken (0 < 0.25), then the first seam's weight the lowest (0.75) and the
			-- others the highest (1.25): it is planned at 6 x 0.75 / 5.75 = 0.78 units, under MIN_SEAM
			local draws = { 0, 0, 0.999999, 0.999999, 0.999999, 0.999999 }
			local at = 0
			local stub = {
				NextNumber = function(_self: any): number
					at += 1
					return draws[at] or 0.5
				end,
			}
			local common = Rarities.list[1]
			local medium = IceClasses.get("medium")
			local counts, lengths = IceLogic.shape(stub :: any, common.id, medium.id, "polar")
			local line = common.seam * Trace.LINES
			local want = medium.seams[2] + (Trace.RARITY_SEAMS[common.tier] or 0) + IceLogic.traceRules("polar").seams
			local planned, short = 0, 0
			for _, len in lengths do
				planned += len
				if math.abs(len - IceLogic.MIN_SEAM) < 1e-9 then
					short += 1
				end
				t.expect(len >= IceLogic.MIN_SEAM - 1e-9).toBe(true)
			end
			t.expect(#lengths).toBe(want) -- the count holds
			t.expect(`grown {short >= 1 and planned > line + 1e-6}`).toBe("grown true")
			local n = 0
			for _, c in counts do
				n += c
			end
			t.expect(n).toBe(want)
		end)
	end)

	t.test("TRC-05 rev 161 crack shapes: seeded per layer, lines stay the most common, shapes closed", function()
		local h = IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN + 1e-4
		local all = pairs_()
		local first = ""
		local regimes: { [string]: { [string]: number } } = {}
		local kinds: { [string]: number } = {}
		local layersN = 0
		local mixedCluster = false
		for _, biome in Biomes.list do
			local mix = { lines = 0, big = 0, cluster = 0 }
			regimes[biome.id] = mix
			for _, pr in all do
				for seed = 1, 6 do
					local sd = seed * 104729 + pr.cls.order * 31 + pr.rarity.tier
					local tag = `{biome.id} {pr.cls.id} {pr.rarity.id} seed {sd}`
					local layers = IceLogic.layout(pr.rarity.id, sd, pr.cls.id, biome.id)
					-- the same layout from the same seed (server and every client)
					if not sameLayers(layers, IceLogic.layout(pr.rarity.id, sd, pr.cls.id, biome.id)) then
						first = if first == "" then `{tag}: not seeded` else first
					end
					-- the layers and line counts IceLogic.shape plans; a shape layer replaces its lines
					local counts = IceLogic.shape(Random.new(sd), pr.rarity.id, pr.cls.id, biome.id)
					if #layers ~= #counts then
						first = if first == "" then `{tag}: {#layers} layers, planned {#counts}` else first
					end
					-- a block that may be a shell keeps two seams (ZON-05 splits them in two stages)
					local shellable = pr.cls.order >= IceLogic.SHELL_FROM and IceLogic.hasMechanic(biome.id, "shell")
					if #IceLogic.flat(layers) < (if shellable then 2 else 1) then
						first = if first == "" then `{tag}: {#IceLogic.flat(layers)} seams` else first
					end
					for li, layer in layers do
						local regime = IceLogic.regimeOf(layer)
						mix[regime] += 1
						layersN += 1
						for _, seam in layer do
							local closed = SeamGeom.closed(seam.points)
							local st = IceLogic.styleOf(seam)
							if
								closed ~= (seam.shape ~= nil)
								or closed ~= (table.find(IceLogic.SHAPE_KINDS, st) ~= nil)
							then
								first = if first == "" then `{tag} layer {li}: {st} closed {closed}` else first
							end
							if closed then
								kinds[st] = (kinds[st] or 0) + 1
							end
							for _, p in seam.points do
								if math.abs(p.X) > h or math.abs(p.Y) > h then
									first = if first == "" then `{tag} layer {li}: outside the face` else first
								end
							end
						end
						if regime == "lines" then
							if #layer ~= counts[li] then
								first = if first == ""
									then `{tag} layer {li}: {#layer} lines, planned {counts[li]}`
									else first
							end
						else
							-- a shape layer: only shapes, multiple kinds allowed, at most SHAPE_CLUSTER[2]
							local kind = IceLogic.styleOf(layer[1])
							for _, seam in layer do
								if regime == "cluster" and IceLogic.styleOf(seam) ~= kind then
									mixedCluster = true
								end
								if not seam.shape then
									first = if first == ""
										then `{tag} layer {li}: a {regime} layer with {IceLogic.styleOf(seam)}`
										else first
								end
							end
							if #layer < 1 or #layer > Trace.SHAPE_CLUSTER[2] then
								first = if first == "" then `{tag} layer {li}: {#layer} shapes` else first
							end
						end
					end
				end
			end
		end
		t.expect(first).toBe("")
		t.expect(mixedCluster).toBe(true)
		-- the owner's mix: lines the most common set in every zone, both shape sets in every zone, all four
		-- kinds drawn
		for id, mix in regimes do
			local n = mix.lines + mix.big + mix.cluster
			t.expect(`{id}: {mix.lines > mix.big and mix.lines > mix.cluster}`).toBe(`{id}: true`)
			t.expect(`{id}: {mix.big > 0 and mix.cluster > 0}`).toBe(`{id}: true`)
			t.expect(`{id}: {mix.lines >= 0.35 * n and mix.lines <= 0.75 * n}`).toBe(`{id}: true`)
		end
		for _, kind in IceLogic.SHAPE_KINDS do
			-- The rare parasol is tested by forcing it, never required in a small sample.
			if kind == "parasol" then
				continue
			end
			t.expect(`{kind}: {(kinds[kind] or 0) > 0}`).toBe(`{kind}: true`)
		end
		t.expect(layersN > 1000).toBe(true)
	end)

	t.test("THAW rev 69 rarer ice has more lines and layers; later zones more and bendier seams", function()
		-- Paired per seed on a Core block in Birch: the same seed draws the class count against a higher
		-- bar for a rarer prize, so a rarer prize never has fewer lines; and every layout has at least
		-- its rarity's layers (RARITY_LAYERS, non-decreasing). Means over a few seeds were too noisy for
		-- the small steps between Epic, Legendary and Mythic (Studio's Random failed one, 2026-12-04).
		local cls = IceClasses.get("core")
		local prevLayers = 0
		for _, r in Rarities.list do
			local want = Trace.RARITY_LAYERS[r.tier]
			t.expect(want >= prevLayers).toBe(true)
			prevLayers = want
		end
		forced("lines", function() -- rev 161: the planned lines (a shape layer replaces them)
			for seed = 1, 60 do
				local prevCount = 0
				for _, r in Rarities.list do
					if (cls.weights[r.tier] or 0) > 0 then
						local l = IceLogic.layout(r.id, seed * 7919, "core", Biomes.starter.id)
						local n = #IceLogic.flat(l)
						t.expect(n >= prevCount).toBe(true)
						t.expect(#l >= math.min(n, Trace.RARITY_LAYERS[r.tier])).toBe(true)
						prevCount = n
					end
				end
			end
		end)
		t.expect(prevLayers >= 2).toBe(true) -- the top rarities trace two or more faces
		-- zone toughness: extra seams and bend never fall from zone to zone
		local prevSeams, prevBend = -1, 0
		for _, b in Biomes.list do
			local zt = IceLogic.traceRules(b.id)
			t.expect(zt.seams >= prevSeams and zt.bend >= prevBend).toBe(true)
			prevSeams, prevBend = zt.seams, zt.bend
			for _, style in zt.styles do
				t.expect(table.find(IceLogic.SEAM_STYLES, style) ~= nil).toBe(true)
			end
		end
		t.expect(prevSeams > 0 and prevBend > 1).toBe(true)
	end)

	-- ZON-02-AC1 (R27). The AC's 2000 layouts per zone and class run in `trace_sim --styles` (about 3
	-- min offline); this spec samples PER of them per cell. Its "at least 1.5 units, the rarity's total"
	-- is rev 69's MIN_SEAM and doubled total (checked above).
	t.test("ZON-02-AC1 seam styles: only the zone's; a ring is an open loop of 240-300 degrees, else an arc", function()
		local PER = 60
		local base = { "arc", "zigzag" }
		local want = {
			birch = base,
			amber = { "arc", "zigzag", "jagged" },
			coral = { "arc", "zigzag", "jagged" },
			pine = { "arc", "zigzag", "jagged" },
			forge = { "arc", "zigzag", "jagged", "bolt" },
			grotto = { "arc", "zigzag", "jagged", "bolt" },
			polar = { "arc", "zigzag", "jagged", "bolt", "ring" },
			sanctum = { "arc", "zigzag", "jagged", "bolt", "ring" },
		}
		local function sameSet(a: { string }, b: { string }): boolean
			if #a ~= #b then
				return false
			end
			for _, x in a do
				if not table.find(b, x) then
					return false
				end
			end
			return true
		end
		local h = IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN + 1e-4
		-- a ring: the requested length, its ends RING_GAP apart, a sweep in RING_SWEEP, inside the face
		local function ringOk(pts: { Vector2 }, length: number): (boolean, string)
			local total = 0
			for k = 2, #pts do
				total += (pts[k] - pts[k - 1]).Magnitude
			end
			if math.abs(total - length) > 1e-4 * length then
				return false, `length {total} of {length}`
			end
			local gap = (pts[#pts] - pts[1]).Magnitude
			if gap < IceLogic.RING_GAP - 1e-6 then
				return false, `ends {gap} apart`
			end
			local turned = 0
			for k = 2, #pts - 1 do
				local a, b = pts[k] - pts[k - 1], pts[k + 1] - pts[k]
				turned += math.atan2(a.X * b.Y - a.Y * b.X, a:Dot(b))
			end
			-- n chords of a regular polygon turn n - 1 times between them; the loop sweeps n turns
			local sweep = math.deg(math.abs(turned) * (#pts - 1) / (#pts - 2))
			if sweep < IceLogic.RING_SWEEP[1] - 0.5 or sweep > IceLogic.RING_SWEEP[2] + 0.5 then
				return false, `sweep {sweep}`
			end
			for _, p in pts do
				if math.abs(p.X) > h or math.abs(p.Y) > h then
					return false, "outside the face"
				end
			end
			return true, ""
		end
		local rings, seams = 0, 0
		for _, b in Biomes.list do
			local styles = IceLogic.traceRules(b.id).styles
			t.expect(`{b.id}:{sameSet(styles, want[b.id])}`).toBe(`{b.id}:true`)
			for _, cls in IceClasses.list do
				local rng = Random.new(b.index * 1009 + cls.order * 17)
				for _ = 1, PER do
					local ok, roll = pcall(IceLogic.rollClass, b.id, cls.id, rng)
					if not ok then
						break -- the class holds no tier of this zone
					end
					local seed = rng:NextInteger(1, 2 ^ 30)
					local layers = IceLogic.layout(roll.rarity, seed, cls.id, b.id)
					t.expect(sameLayers(layers, IceLogic.layout(roll.rarity, seed, cls.id, b.id))).toBe(true)
					for _, seam in IceLogic.flat(layers) do
						seams += 1
						local st = IceLogic.styleOf(seam)
						-- rev 161: a closed shape's style is its kind (every zone draws them)
						local allowed = if seam.shape then IceLogic.SHAPE_KINDS else styles
						t.expect(`{b.id}:{st}:{st ~= nil and table.find(allowed, st) ~= nil}`).toBe(`{b.id}:{st}:true`)
						if st == "ring" then
							rings += 1
							local good, why = ringOk(seam.points, seam.length)
							t.expect(`{b.id} ring: {why}`).toBe(`{b.id} ring: `)
							t.expect(good).toBe(true)
						end
					end
				end
			end
		end
		t.expect(seams > 400).toBe(true)
		-- a ring needs 3.14 units (240 degrees, ends 1.3 apart) and a loop that keeps the layout rules:
		-- rev 115's longer lines (mean about 2.3 units) can loop, rarely (offline bench: 2 of 10,961
		-- seams); every ring drawn is checked above
		print(string.format("  ZON-02 rings: %d of %d seams", rings, seams))
		-- the ring itself: long seams loop, from any start and heading; short ones are arcs (nil)
		local rng = Random.new(2402)
		local made = 0
		for _, length in { 3.2, 4, 5, 6, 7 } do
			for _ = 1, 40 do
				local x0, y0 = rng:NextNumber(-1.7, 1.7), rng:NextNumber(-1.7, 1.7)
				local hx, hy = rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)
				local pts = IceLogic.ring(rng, x0, y0, hx, hy, length)
				t.expect(`ring of {length}: {pts ~= nil}`).toBe(`ring of {length}: true`)
				if pts then
					local good, why = ringOk(pts, length)
					t.expect(`ring of {length}: {why}`).toBe(`ring of {length}: `)
					t.expect(good).toBe(true)
					made += 1
				end
			end
		end
		t.expect(made).toBe(200)
		for _, length in { 1.0, 1.5, 2.1, 3.0 } do
			for _ = 1, 20 do
				t.expect(IceLogic.ring(rng, 0, 0, 1, 0, length) == nil).toBe(true)
			end
		end
	end)

	t.test("THAW rev 19 layout: different blocks get different cracks (not one zigzag)", function()
		-- 40 Small Common blocks: where the first crack starts, where it ends and how many corners it
		-- has differ from block to block; cracks run in from every side
		local signatures: { [string]: boolean } = {}
		local edges: { [string]: boolean } = {}
		local distinct = 0
		for seed = 1, 40 do
			local seams = IceLogic.flat(IceLogic.layout("common", seed * 7919, "small", Biomes.starter.id))
			local first = seams[1].points
			local a, b = first[1], first[#first]
			local sig = string.format(
				"%d:%d,%d>%d,%d#%d",
				#seams,
				math.round(a.X * 2),
				math.round(a.Y * 2),
				math.round(b.X * 2),
				math.round(b.Y * 2),
				#first
			)
			if not signatures[sig] then
				signatures[sig] = true
				distinct += 1
			end
			local edge = if a.X <= -1.6
				then "left"
				elseif a.X >= 1.6 then "right"
				elseif a.Y <= -1.6 then "bottom"
				elseif a.Y >= 1.6 then "top"
				else "inside"
			edges[edge] = true
		end
		t.expect(distinct >= 36).toBe(true)
		local edgeCount = 0
		for _ in edges do
			edgeCount += 1
		end
		t.expect(edgeCount >= 4).toBe(true)
	end)

	t.test("THAW rev 69 an honest hand melts out every class and rarity; the server's replay agrees", function()
		local blocks, cut = 0, 0
		local size = Vector3.new(6, 4, 4)
		local base = ThawAssist.player({})
		for _, biome in { Biomes.starter.id, Biomes.list[#Biomes.list].id } do
			for _, pr in pairs_() do
				local seed = pr.cls.order * 15485863 + pr.rarity.tier
				local need = IceLogic.requiredHeat(biome, pr.cls.id)
				local tier = IceLogic.heaterFor(need) or 1
				local attrs = {
					Rarity = pr.rarity.id,
					Seed = seed,
					Class = pr.cls.id,
					Heat = need,
					ThawFactor = 1,
					Biome = biome,
				}
				local th = IceLogic.thawFromAttributes(attrs, IceLogic.heaterHeat(tier), 1, 1, base, size, 1)
				t.expect(th ~= nil and th.melt > 0).toBe(true)
				local contact = TraceLogic.contact(th.thick, 80, th.zone)
				local client = TraceLogic.state(th.layers, th.scale, th.need, contact)
				local used, flat = TraceHand.trace(client, { seconds = 600 })
				t.expect(TraceLogic.complete(client)).toBe(true)
				-- the server replays with the contact the report carries, clamped to its bound (Systems/Ice)
				local server = TraceLogic.state(
					th.layers,
					th.scale,
					th.need,
					math.min(contact, TraceLogic.serverContact(th.thick, th.zone))
				)
				local bank = 0
				for _, report in TraceHand.reports(flat) do
					for k = 3, #report, 3 do
						if report[k] > 0 then
							bank += report[k]
						end
					end
					bank = math.min(Trace.BANK_MAX, bank)
					local spent, scaled = TraceLogic.replay(server, report, bank)
					bank -= spent
					if scaled then
						cut += 1
					end
				end
				t.expect(TraceLogic.complete(server)).toBe(true)
				-- at least the dwell its lines need: their length over the spot's width x seconds per spot
				local dwell = TraceLogic.screenLength(IceLogic.flat(th.layers), th.scale) / (2 * Trace.SPOT) * th.need
				t.expect(used >= dwell * 0.95).toBe(true)
				blocks += 1
			end
		end
		t.expect(cut).toBe(0)
		t.expect(blocks).toBe(2 * #pairs_())
	end)

	t.test("THAW rev 69 engine: the client builds the server's layout; two lines at once melt no faster", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local FocusFrame = require(Shared.Logic.FocusFrame) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local made = {}
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			local rng = Random.new(1904)
			for k, cls in IceClasses.list do
				local block = Ice.spawnBlock(
					starter,
					"qa",
					IceLogic.rollClass(starter, cls.id, rng, 0),
					-- the Medium (k = 2) within thaw reach of its surface (IceLogic.REACH), the rest further off
					hrp.CFrame * CFrame.new(-12 + 6 * k, -3, if k == 2 then -7 else -14),
					`qa{p.UserId}#seams{k}`,
					p
				)
				table.insert(made, block)
				-- what BeamController reads: Rarity, Seed, Class and Biome attributes
				local a = block.part:GetAttributes()
				t.expect(sameLayers(IceLogic.layout(a.Rarity, a.Seed, a.Class, a.Biome), block.layout)).toBe(true)
			end
			-- a Medium block at the Heat Gun: samples that alternate between two lines every sample melt
			-- each only while the beam stays on it (the contact warm-up), and never more than the bank
			profile.heater = 2
			local medium = made[2]
			t.expect(medium.cls).toBe("medium")
			-- The Random above seeds the prize only. spawnBlock picks its own layout:
			-- one outline is legal, and overlapping corridors share warm-up. After
			-- checking real spawns, use a known separated pair for the switching test.
			medium.seed = 906610388
			medium.layout = IceLogic.layout(medium.roll.rarity, medium.seed, medium.cls, starter)
			medium.part:SetAttribute("Seed", medium.seed)
			local face = FocusFrame.pickFace(medium.part.CFrame, medium.part.Size, hrp.Position)
			t.expect((Ice.handlers.begin(p, medium.id, face))).toBe(true)
			local m = medium.melt
			t.expect(#m.layers[1] >= 2).toBe(true)
			task.wait(0.6)
			local u1, v1 = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			local u2, v2 = TraceHand.at(m, 1, 2, m.layers[1][2].length / 2)
			local dx, dy = (u2 - u1) * m.sx, (v2 - v1) * m.sy
			t.expect(dx * dx + dy * dy > (2 * m.contact) ^ 2).toBe(true)
			local flat = { u1, v1, Trace.START }
			for i = 1, 20 do
				local u, v = if i % 2 == 0 then u1 else u2, if i % 2 == 0 then v1 else v2
				table.insert(flat, u)
				table.insert(flat, v)
				table.insert(flat, 0.025)
			end
			t.expect((Ice.handlers.update(p, medium.id, 1, 1, m.contact, flat, nil))).toBe(true)
			t.expect(TraceLogic.progress(m)).toBe(0)
			-- Positive control. The same midpoint must melt under a steady hand.
			task.wait(0.4)
			local still = { u1, v1, Trace.START }
			for _ = 1, 12 do
				table.insert(still, u1)
				table.insert(still, v1)
				table.insert(still, 0.025)
			end
			t.expect((Ice.handlers.update(p, medium.id, 2, 1, m.contact, still, nil))).toBe(true)
			t.expect(TraceLogic.progress(m) > 0).toBe(true)
		end)
		profile.heater = heater0
		for _, b in made do
			Ice.releaseFor(p)
			Ice.remove(b)
		end
		if not ok then
			error(err, 0)
		end
	end)
end
