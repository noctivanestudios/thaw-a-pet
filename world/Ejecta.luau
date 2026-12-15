--!strict
-- The Radiant Scar's crater ejecta (owner 2026-12-09: "Near the crater make it yellow (yellow like across
-- the zone in general) — it's really the start of the infection ... And the tail — first, asteroids don't
-- really have one. Imagine it was an impact at a very sharp angle — the crater would look elongated, the
-- ejecta should resemble butterfly wings"; reference: a lunar crater from a very oblique impact). The
-- furrow is gone. Round the crater lies the ejecta of an oblique impact, as toned ground cells in the
-- zone's yellow infection colours.
--
-- Round 2 (Studio check 2026-12-09, build 48: from a high three-quarter view the ejecta wrapped the near
-- and far sides and read as a square apron; the darkest cells read as brown dirt; up close a five-tone
-- checker; at eye level only a thin yellow band):
--   * two dominant wings across the core's travel, unequal (no mirror), each a broad fan whose reach
--     peaks past its middle towards uprange (swept back: the tips lean uprange, as in the reference);
--   * bare snow between them: a wide V uprange (the forbidden zone, where the core came from) and a
--     notch on each side of one narrow tongue downrange; no collar round the rest of the rim (the berm's
--     gold outer slopes are the only rim band there);
--   * tones in clumps (a long-wave noise moves the bands, then every cell takes its neighbourhood's
--     tone): deep gold at the rim, the zone's dark, own and light gold outward, a few brighter streaks
--     (the rays) inside the wings, every tone in the zone's gold family (none darker than a deep gold);
--   * broad rays out of the wings and the tongue (owner: "don't make thin little worms out of those
--     streaks"): several cells wide at the root, narrowing in steps, breaking into separate patches
--     towards the tips;
--   * a low relief: the wings' inner blanket rises in 0.2-stud steps to 0.6 next to the rim (walkable:
--     never more than one step between two neighbours or a cell and the snow), so the wings read at eye
--     level; blocks thrown out lie in uneven clumps in the wings, larger near the rim;
--   * a few small secondary craters (a deep gold centre in a pale halo).
-- The cells lie flush or in low steps (TOP over the snow, no shadow, Biome.PATCH_TOP) in Snow with the
-- zone's snow variant and in one crater-square grid; every cell belongs to a full 2 x 2 square of cells, so
-- nothing is narrower than two cells. Pure maths (math.noise and fixed tables, no Random): the ejecta is the
-- same in Studio and offline; only what it gives way to (the zone's patches, decor, clearings) is laid out
-- by the engine's Random.
--
-- Built by world/Biome for the zones in ZONES, after every decor pass and before the secrets: the cells
-- go into the zone's Ground (`Ground/Ejecta`: walkable ground for runners, ignored by the ice spawns'
-- overlap query as all ground is), the thrown blocks into the landmark's crater (`Crater/Thrown`).

local Bounds = require(script.Parent.Bounds)
local Hallow = require(script.Parent.Hallow)
local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)

local Ejecta = {}

local M = Enum.Material
local hex = Color3.fromHex

-- zones whose crater throws ejecta (world/Biome)
Ejecta.ZONES = { sanctum = true } :: { [string]: boolean }
Ejecta.FOLDER = "Ejecta" -- Ground/Ejecta: the cells
Ejecta.THROWN = "Thrown" -- Landmark/Crater/Thrown: the blocks thrown out
Ejecta.SPREAD_FOLDER = "Spread" -- Ground/Spread: the infection's spread over the rest of the zone (round 3)
Ejecta.CELL = 3 -- studs: a cell's side (two cells, 6 studs, is the narrowest anything gets)
Ejecta.TOP = 0.03 -- a flush cell's top over the snow (Biome.PATCH_TOP: clear of CoplanarLint's 0.025)
Ejecta.THICK = 0.2 -- a flush cell's thickness (its foot under the snow); a raised cell is taller
-- round 2 relief: a raised cell's top is TOP + level x STEP (levels 1..LEVELS: 0.2-0.6 studs over a flush
-- cell, under LogicLint.STEP: stepped over, never climbed)
Ejecta.STEP = 0.2
Ejecta.LEVELS = 3
Ejecta.EYE = 6 -- studs: a player's eye over the ground (the eye-level views)
Ejecta.INNER = 2 -- studs outside the rim line where the cells start (under the berm's outer slope)
-- budget (GAME_SPEC §13, owner 2026-12-09): the cells are ground, the thrown blocks count in the landmark
-- (SCAR-02-AC3: 313 parts, of which the rest of the crater takes 281)
Ejecta.MAX_CELL_PARTS = 360
Ejecta.MAX_THROWN_PARTS = 32
Ejecta.PATH_GAP = 4 -- studs between a cell and the path's edge (Hallow.GOLD_PATH_GAP)
Ejecta.WALL_GAP = 7 -- studs between a cell and the zone's side and end lines
Ejecta.POCKET_GAP = 5 -- studs between a cell and a surviving wild pocket's edge

-- The tones, deepest first (1 lies at the rim), bound to the snow variant as the zone's own patches are
-- (Hallow.GROUND_TONES: 2-4 are the bloom's hallowed tones exactly, so the ejecta carries on into them).
-- Round 2 (Studio: the old deep amber and scorched tones read as brown dirt): every tone in the zone's gold
-- family; the deepest is a more saturated gold about as light as the zone's dark gold, not a darker one.
-- 1 deep gold at the rim and the secondary craters' centres, 2-4 the zone's dark, own and light gold, 5 a
-- pale halo and the brightest streaks.
-- Round 4 (Studio build 54, owner 2026-12-09: the spread reads khaki and the wings merge into it from
-- above): the wings take their own saturated amber golds (value 0.91-0.97, saturation 0.78-0.96), each one
-- darker than every tone of the spread (Ejecta.SPREAD.COLOURS: clear yellow golds at full value), so the
-- butterfly stands out of the spread as a value and hue step. Still no darker than a deep gold (round 2:
-- deep amber read as brown dirt), hue 36-52 degrees, value 0.9 or more.
Ejecta.TONES = {
	hex("#E8960A"),
	hex("#EDA014"),
	hex("#F2AA1C"),
	hex("#F5B428"),
	hex("#F7BC36"),
}

-- The wings (round 2): fans of the directions phi (degrees from downrange, +v positive) from a0 (the
-- downrange edge) to a1 (the uprange edge); reach: studs past the rim line where the whole blanket ends at
-- the fan's peak; peak: where across the fan (0 at a0 .. 1 at a1) the reach peaks (well past the middle:
-- swept back, the tips lean uprange and the V's sides are long and straight); down, up: the reach at the
-- downrange and the uprange edge as a share of the peak's. Unequal (no mirror).
local WINGS: { { a0: number, a1: number, reach: number, peak: number, down: number, up: number } } = {
	{ a0 = 48, a1 = 123, reach = 56, peak = 0.76, down = 0.46, up = 0.8 },
	{ a0 = -51, a1 = -125, reach = 51, peak = 0.8, down = 0.4, up = 0.76 },
}
-- the downrange tongue: a narrow lobe between these phi (degrees) and its reach; a ray runs on along it
local TONGUE = { a0 = -12, a1 = 7, reach = 14 }
-- the forbidden zone uprange: no ejecta beyond FORBID[2] (degrees |phi|); the wings' uprange edges lie
-- between the two (world/Landmarks keeps the berm's outer slopes snow past FORBID[1])
Ejecta.FORBID = { 118, 128 }
-- the rays: phi, len (studs past the rim line), w (full width at the root), brk (share of the length where
-- it starts to break into separate patches). Inside the wings they are the brighter streaks; past the
-- blanket broad bands. Uneven angles, lengths and widths on the two sides; one runs on along the tongue.
local RAYS: { { phi: number, len: number, w: number, brk: number } } = {
	{ phi = 64, len = 66, w = 14, brk = 0.55 },
	{ phi = 87, len = 64, w = 18, brk = 0.6 },
	{ phi = 112, len = 74, w = 15, brk = 0.55 },
	{ phi = -67, len = 62, w = 13, brk = 0.5 },
	{ phi = -86, len = 72, w = 17, brk = 0.6 },
	{ phi = -111, len = 72, w = 15, brk = 0.55 },
	{ phi = -3, len = 52, w = 12, brk = 0.5 },
}
Ejecta.RAYS = #RAYS
-- secondary craters in the wings (crater frame u, v; n: the deep gold centre is 2n - 1 cells across, the
-- halo one cell round it, its corners cut)
local CRATERS: { { u: number, v: number, n: number } } = {
	{ u = 8, v = -68, n = 2 },
	{ u = -21, v = 76, n = 2 },
	{ u = 22, v = 64, n = 2 },
}
Ejecta.CRATERS = #CRATERS

-- Round 3, the infection's spread (owner 2026-12-09, the Scar from above: "Good, but more yellow in this
-- zone — like a cluster that stretches toward the centre, into the crater"): past the wings the whole zone's
-- gold ground is one cluster whose source is the crater, laid by the bloom's own level (Hallow.rawLevel, the
-- field the decor's stages follow): whole where the level is high, breaking into large patches and island
-- clumps where it falls, nothing in the untouched pockets. It replaces the zone's thaw and bloom patches
-- (only the pockets' moss stays). Laid in 2 x 2 blocks of cells (6 studs), so nothing is thinner than the
-- ejecta's narrowest band.
-- Round 4 (Studio build 54 and owner 2026-12-09): the spread reaches every wall and corner (FAR, WALL_REACH,
-- the stains), in its own clear yellow golds (COLOURS), a step lighter than the wings' amber.
Ejecta.SPREAD = {
	SOLID = 0.85, -- a block where the bloom's level (Hallow.rawLevel) is this or more is gold...
	PATCH = 0.4, -- ...below it the blocks break up, fewer as the level falls; none under this
	-- the level from which a block takes tone 2, 3, then 4 (paler below: 5): the spread carries on the
	-- ejecta's gradient (deep gold by the rim, paler outwards), so the ground is most saturated at the crater
	TONES = { 0.92, 0.72, 0.55 },
	-- round 4 (owner 2026-12-09 on `32-scar-edges.png`: "no yellow patches near the zone edges at all"): the
	-- spread covers the whole floor up to the walls. The old thinning within 50 studs of a wall is gone; past
	-- the bloom's patches a far field of irregular patches carries on to every wall and corner, smaller and
	-- rarer with distance from the crater but never none: a block stays where a two-wave noise (WAVE, FINE
	-- studs; weights 0.65 / 0.35) is over a threshold rising from T0 at FROM studs from the crater's centre
	-- to T1 at TO and beyond (about 50 % of the blocks at T0, 32 % at T1 before the world's clip). A block
	-- over its threshold by CORE takes tone 4 (the patch's deeper heart), the rest tone 5. Within WALL_BAND
	-- studs of a wall's face the threshold eases by up to WALL_EASE (twice that in a corner, by two walls), so
	-- no stretch of wall and no corner is left bare where the noise runs low.
	FAR = {
		FROM = 100,
		TO = 240,
		T0 = 0.56,
		T1 = 0.68,
		WAVE = 15,
		FINE = 7,
		CORE = 0.09,
		WALL_BAND = 50,
		WALL_EASE = 0.07,
	},
	-- the spread's cells run in under the walls' feet: a cell's centre may lie up to this many studs short
	-- of a wall's face (0: on it, the cell's outer half under the wall), so the gold meets the face along its
	-- length (the ejecta keeps Ejecta.WALL_GAP off the zone's lines)
	WALL_REACH = 0,
	BARE = 14, -- studs past the rim: the V and the downrange notches stay bare snow this far...
	BARE_FADE = 18, -- ...and fill in over this many studs more
	MIN_BLOCKS = 4, -- an island smaller than this many blocks goes (no confetti)
	-- its own part budget (GAME_SPEC §13; offline 217 in round 3, 401 in round 4 with the far patches: Studio's
	-- decor and patches clip differently and can split more rectangles; over it the smallest far fragments are
	-- trimmed)
	MAX_PARTS = 600,
	-- owner 2026-12-10 (Studio G1: the two entry corners had no gold): the walls and corners keep their
	-- patches. Every zone corner's core (CORNER_KEEP studs on a side inside the walls' faces) is clear of the
	-- wild pockets (world/Biome keeps them off it), and over the budget the fragments within EDGE studs of a
	-- wall or CORNER studs of two are trimmed last (the smallest far fragments elsewhere go first)
	CORNER_KEEP = 36,
	CORNER = 60,
	EDGE = 40,
	-- round 4: the spread's own colours by tone (2-5; the first only keeps the table indexed by tone), clear
	-- saturated yellow golds at full value (round 3's pale tones read khaki over the snow texture), every one
	-- lighter than the wings'
	COLOURS = {
		hex("#FFC233"),
		hex("#FFCB3C"),
		hex("#FFD350"),
		hex("#FFD964"),
		hex("#FFDE78"),
	},
}
-- Round 4 (owner 2026-12-09): where the spread reaches a side wall's foot a few patches climb its lower face
-- as stains, part of the wall (its own material, in the spread's gold): blocks set into the face climbing
-- lopsided (a band at the foot standing in the ground, two narrower rows leaning on one way, a finger), each
-- a little less proud than the one under it.
-- No collision, no shadow, no Neon. Only on the zone's own side walls, clear of their ledges and of every
-- other part.
Ejecta.STAINS = {
	FOLDER = "SpreadStains", -- under the zone's Ground
	PER_SIDE = 2, -- stains on each side wall at most...
	SPACING = 60, -- ...this many studs apart at least along the wall
	MIN_RUN = 5, -- studs of gold floor along the wall's foot a stain needs
	PROUD = { 0.14, 0.11, 0.08, 0.05 }, -- studs a layer's front stands off the face (the band first)
	SET_IN = 0.12, -- studs the band's back is set into the wall (each layer over it 0.04 deeper)
}
-- blocks thrown out over the rim (crater frame u, v; s: studs across; kind as the rim's masses), in uneven
-- clumps in the two wings (round 2: larger and more of them, the largest near the rim, so they read from
-- the path); none in the forbidden zone or the downrange notches
local THROWN: { { u: number, v: number, s: number, kind: string } } = {
	-- the +v wing (the path's side): a clump by the rim, one in the swept-back half, one out towards the path
	{ u = 3, v = 47, s = 4.0, kind = "rock" },
	{ u = -7, v = 51, s = 2.2, kind = "gold" },
	{ u = 10, v = 55, s = 1.6, kind = "earth" },
	{ u = -24, v = 60, s = 3.1, kind = "rock" },
	{ u = -17, v = 67, s = 1.5, kind = "gold" },
	{ u = 21, v = 73, s = 2.6, kind = "earth" },
	{ u = 29, v = 79, s = 1.4, kind = "rock" },
	{ u = -3, v = 81, s = 2.0, kind = "gold" },
	-- the -v wing
	{ u = -9, v = -46, s = 3.6, kind = "rock" },
	{ u = 4, v = -50, s = 1.9, kind = "gold" },
	{ u = -16, v = -55, s = 1.4, kind = "earth" },
	{ u = 15, v = -66, s = 2.8, kind = "rock" },
	{ u = 22, v = -61, s = 1.5, kind = "pearl" },
	{ u = -28, v = -71, s = 2.3, kind = "gold" },
	{ u = 4, v = -83, s = 1.6, kind = "rock" },
}

-- ------------------------------------------------------------------------------------------------
-- The layout (pure): cells of the crater frame's grid, their tones and their relief

export type Cells = { [number]: number } -- key -> tone (or any value per cell)

local function key(i: number, j: number): number
	return (j + 512) * 1024 + (i + 512)
end
Ejecta.key = key
function Ejecta.unkey(k: number): (number, number)
	return k % 1024 - 512, k // 1024 - 512
end
local unkey = Ejecta.unkey

-- a cell's centre (crater frame u, v)
function Ejecta.cellAt(i: number, j: number): (number, number)
	return (i + 0.5) * Ejecta.CELL, (j + 0.5) * Ejecta.CELL
end

-- studs from (u, v) to the rim line (the bowl's stepped outline: rows { v0, v1, u0, u1 }), 0 inside it
function Ejecta.rimGap(bowl: { { number } }, u: number, v: number): number
	local best = math.huge
	for _, r in bowl do
		local du = math.max(r[3] - u, 0, u - r[4])
		local dv = math.max(r[1] - v, 0, v - r[2])
		best = math.min(best, math.sqrt(du * du + dv * dv))
	end
	return best
end
local rimGap = Ejecta.rimGap

-- studs from the bowl's centre to the rim line along `phi` (degrees from downrange)
local function rimAlong(bowl: { { number } }, phi: number): number
	local c, s = math.cos(math.rad(phi)), math.sin(math.rad(phi))
	local r = 0
	while r < 200 and rimGap(bowl, c * r, s * r) <= 0 do
		r += 0.5
	end
	return r
end

-- noise in 0..1 (math.noise is about -0.5..0.5 at these scales)
local function n01(x: number, y: number, z: number): number
	return math.clamp(math.noise(x, y, z) + 0.5, 0, 1)
end

-- The sector a direction `phi` lies in at `r` studs from the bowl's centre: 1 or 2 (a wing), 3 (the tongue)
-- or nil (bare snow: the forbidden zone uprange, the notches downrange), and where across it (0 at its
-- downrange edge .. 1 at its uprange edge). The edges wobble with r in long waves: ragged, straight on the
-- whole (the reference's V).
function Ejecta.sector(phi: number, r: number): (number?, number)
	if math.abs(phi) >= Ejecta.FORBID[2] then
		return nil, 0
	end
	for w, g in WINGS do
		local a = if g.a0 > 0 then phi else -phi
		local a0, a1 = math.abs(g.a0), math.abs(g.a1)
		local e0 = a0 + 7 * (n01(r / 13, w * 2.3, 0.7) - 0.5)
		local e1 = a1 + 7 * (n01(r / 13, w * 2.3 + 1.1, 0.7) - 0.5)
		if a >= e0 and a <= e1 then
			return w, math.clamp((a - a0) / (a1 - a0), 0, 1)
		end
	end
	local jt = 3 * (n01(r / 10, 5.5, 0.7) - 0.5)
	if phi >= TONGUE.a0 + jt and phi <= TONGUE.a1 + jt then
		return 3, math.clamp((phi - TONGUE.a0) / (TONGUE.a1 - TONGUE.a0), 0, 1)
	end
	return nil, 0
end

-- studs past the rim line where the whole blanket ends along `phi` at `r` studs out (0 in the bare
-- sectors): a broad fan per wing, its reach peaking past the middle, its edge lobed in long waves
function Ejecta.reach(phi: number, r: number): number
	local w, s = Ejecta.sector(phi, r)
	if w == nil then
		return 0
	elseif w == 3 then
		return TONGUE.reach * (0.85 + 0.3 * n01(phi / 6, 3.7, 1.91))
	end
	local g = WINGS[w]
	local share
	if s < g.peak then
		local p = 1 - s / g.peak
		share = 1 - (1 - g.down) * p * p
	else
		local p = (s - g.peak) / (1 - g.peak)
		share = 1 - (1 - g.up) * p * p
	end
	return g.reach * share * (0.86 + 0.28 * n01(phi / 12, w * 4.37, 1.91))
end

-- The cells round a bowl and their tones (1 deepest .. 5 palest), before the world clips them. The blanket
-- is whole out to four fifths of its reach and breaks into clumps at its ragged edge; the tones step from the
-- rim's deep gold out to the light gold at the edge, their lines moved by a long-wave noise, then clumped
-- (Ejecta.clump). The rays are brighter streaks inside the blanket and run on past it as broad bands,
-- breaking into separate patches towards their tips.
function Ejecta.layout(bowl: { { number } }): Cells
	local cs = Ejecta.CELL
	local cells: Cells = {}
	local span = math.ceil(170 / cs)
	local rays = {}
	for _, ray in RAYS do
		local c, s = math.cos(math.rad(ray.phi)), math.sin(math.rad(ray.phi))
		table.insert(rays, { spec = ray, d = Vector2.new(c, s), rim = rimAlong(bowl, ray.phi) })
	end
	for j = -span, span do
		for i = -span, span do
			local u, v = Ejecta.cellAt(i, j)
			local gap = rimGap(bowl, u, v)
			local phi = math.deg(math.atan2(v, u))
			local r = math.sqrt(u * u + v * v)
			local w = Ejecta.sector(phi, r)
			if gap >= Ejecta.INNER and w ~= nil then
				local rch = Ejecta.reach(phi, r)
				local tone: number? = nil
				-- the blanket
				local t = gap / math.max(rch, 1e-3)
				local blanket = t <= 0.82 or (t <= 1.15 and n01(u / 11, v / 11, 2.71) > (t - 0.82) / 0.33)
				if blanket then
					-- round 3 (the spread carries the gradient on past the blanket, tones 3-5): the blanket
					-- keeps the three deepest golds
					local tt = t + 0.18 * (n01(u / 17, v / 17, 6.1) - 0.5)
					tone = if tt < 0.3 then 1 elseif tt < 0.66 then 2 else 3
				end
				-- the rays
				local p = Vector2.new(u, v)
				for k, ray in rays do
					local along = p:Dot(ray.d)
					local len = ray.spec.len
					local s = (along - ray.rim) / len
					if along > 0 and s <= 1 then
						local side = ray.d.X * v - ray.d.Y * u -- signed across the ray
						-- the half width narrows in whole cells along the ray; each edge wobbles on its own,
						-- in long waves
						local half = ray.spec.w / 2 * (1 - 0.6 * math.max(s, 0))
						half = math.max(1.25 * cs, math.floor(half / cs + 0.5) * cs)
						local wob = n01(along / 15, k * 1.7 + (if side > 0 then 0.5 else 0), 7.3)
						if math.abs(side) <= half * (0.8 + 0.4 * wob) then
							if blanket then
								-- a brighter streak through the blanket, clear of the rim's deep band
								if along - ray.rim > 8 then
									tone = math.min(5, (tone :: number) + 2)
								end
							elseif s > 0 then
								-- past the blanket: whole, then breaking into separate patches, the gaps
								-- longer towards the tip
								local whole = true
								if s > ray.spec.brk then
									local f = (s - ray.spec.brk) / (1 - ray.spec.brk)
									whole = n01(along / 9, k * 3.1, 5.9) > 0.3 + 0.45 * f
								end
								if whole then
									local rt = if s < 0.45 then 3 else 4
									tone = if tone then math.max(tone, rt) else rt
								end
							end
						end
					end
				end
				if tone then
					-- deepest and densest at the rim
					if gap < 6 then
						tone = math.min(tone, 2)
					end
					cells[key(i, j)] = tone
				end
			end
		end
	end
	cells = Ejecta.clump(cells, 2)
	-- the secondary craters: a deep gold centre in a pale halo (the corners of the halo cut back)
	for _, c in CRATERS do
		local ci, cj = math.floor(c.u / cs), math.floor(c.v / cs)
		local n = c.n
		for dj = -n, n do
			for di = -n, n do
				local corner = n > 1 and math.abs(di) == n and math.abs(dj) == n
				if not corner then
					local inner = math.abs(di) < n and math.abs(dj) < n
					cells[key(ci + di, cj + dj)] = if inner then 1 else 5
				end
			end
		end
	end
	return cells
end

-- Clumps (round 2, Studio: "a dull five-tone checker"): `passes` times, every cell takes the value most of
-- its 3 x 3 neighbourhood holds when that beats its own count (the lowest such value on a tie), so no cell
-- stands out alone among its neighbours. Returns a new table.
function Ejecta.clump(cells: Cells, passes: number): Cells
	local cur = cells
	for _ = 1, passes do
		local out: Cells = {}
		for k, own in cur do
			local i, j = unkey(k)
			local count: { [number]: number } = {}
			local lo, hi = own, own
			for dj = -1, 1 do
				for di = -1, 1 do
					local x = cur[key(i + di, j + dj)]
					if x then
						count[x] = (count[x] or 0) + 1
						lo, hi = math.min(lo, x), math.max(hi, x)
					end
				end
			end
			local best, bestN = own, count[own]
			for x = lo, hi do
				local n = count[x]
				if n and n > bestN then
					best, bestN = x, n
				end
			end
			out[k] = best
		end
		cur = out
	end
	return cur
end

-- The spread's cells (pure; round 3, see Ejecta.SPREAD) round the ejecta's `have`, over the crater frame's
-- 2 x 2 blocks with |u| <= uSpan and |v| <= vSpan studs: `density(u, v)` is the bloom's level there (the
-- untouched pockets low). Whole at SOLID and over, breaking into patches down to PATCH (a long-wave noise
-- picks which blocks stay, so they clump), the V and the downrange notches kept bare by the crater, islands
-- under MIN_BLOCKS dropped; tones from the zone's dark gold by the crater to pale at the far patches, then
-- clumped. Round 4: where the level keeps no block, the far field's noise may (SPREAD.FAR), its threshold
-- eased by `ease(u, v)` (the walls' nearness). Cells the ejecta already has stay its own.
function Ejecta.spread(
	bowl: { { number } },
	have: Cells,
	density: (number, number) -> number,
	uSpan: number,
	vSpan: number,
	ease: ((number, number) -> number)?
): Cells
	local cs = Ejecta.CELL
	local S = Ejecta.SPREAD
	local bu, bv = math.ceil(uSpan / (2 * cs)), math.ceil(vSpan / (2 * cs))
	local blocks: Cells = {} -- block key -> tone
	for J = -bv, bv do
		for I = -bu, bu do
			local u, v = (2 * I + 1) * cs, (2 * J + 1) * cs
			local g = density(u, v) + 0.2 * (n01(u / 14, v / 14, 9.1) - 0.5)
			local keep = g >= S.SOLID
				or (g >= S.PATCH and n01(u / 15, v / 15, 4.4) > 0.3 + 0.65 * (S.SOLID - g) / (S.SOLID - S.PATCH))
			-- round 4: the far field's patches, out to the walls (Ejecta.SPREAD.FAR)
			local farTone: number? = nil
			if not keep then
				local F = S.FAR
				local fr = math.clamp((math.sqrt(u * u + v * v) - F.FROM) / (F.TO - F.FROM), 0, 1)
				local thr = F.T0 + (F.T1 - F.T0) * fr - (if ease then ease(u, v) else 0)
				local nf = 0.65 * n01(u / F.WAVE, v / F.WAVE, 12.3) + 0.35 * n01(u / F.FINE, v / F.FINE, 17.9)
				if nf > thr then
					keep = true
					farTone = if nf > thr + F.CORE then 4 else 5
				end
			end
			if keep then
				local gap = rimGap(bowl, u, v)
				local phi = math.deg(math.atan2(v, u))
				if Ejecta.sector(phi, math.sqrt(u * u + v * v)) == nil and gap < S.BARE + S.BARE_FADE then
					-- the butterfly's bare snow by the crater, filling in farther out
					keep = gap >= S.BARE and n01(u / 11, v / 11, 6.6) > 1 - (gap - S.BARE) / S.BARE_FADE
				end
				if keep then
					blocks[key(I, J)] = if farTone
						then farTone
						elseif g >= S.TONES[1] then 2
						elseif g >= S.TONES[2] then 3
						elseif g >= S.TONES[3] then 4
						else 5
				end
			end
		end
	end
	-- islands: a clump smaller than MIN_BLOCKS goes
	local seen: { [number]: boolean } = {}
	for k in blocks do
		if not seen[k] then
			local comp, stack = {}, { k }
			seen[k] = true
			while #stack > 0 do
				local c = table.remove(stack) :: number
				table.insert(comp, c)
				local I, J = unkey(c)
				for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local nk = key(I + o[1], J + o[2])
					if blocks[nk] and not seen[nk] then
						seen[nk] = true
						table.insert(stack, nk)
					end
				end
			end
			if #comp < S.MIN_BLOCKS then
				for _, c in comp do
					blocks[c] = nil
				end
			end
		end
	end
	blocks = Ejecta.clump(blocks, 2)
	local out: Cells = {}
	for k, tone in blocks do
		local I, J = unkey(k)
		for dj = 0, 1 do
			for di = 0, 1 do
				local ck = key(2 * I + di, 2 * J + dj)
				if not have[ck] then
					out[ck] = tone
				end
			end
		end
	end
	return out
end

export type Levels = { [number]: number } -- key -> relief level (0 flush .. Ejecta.LEVELS)

-- The relief (pure; round 2, Studio: "at eye level the wings are only a thin yellow band"): the wings'
-- inner blanket rises in low steps towards the rim, highest in the middle of each fan, its step lines moved
-- by a long-wave noise; `allow(key)` false keeps a cell flush (something stands on it, or the ice field
-- may set a block there). Then clumped and held to the step rule: a cell is at most one level over any of
-- its eight neighbours, a missing neighbour counting as bare snow (level 0) unless it lies under the berm.
function Ejecta.relief(bowl: { { number } }, cells: Cells, allow: ((number) -> boolean)?): Levels
	local levels: Levels = {}
	for k in cells do
		local i, j = unkey(k)
		local u, v = Ejecta.cellAt(i, j)
		local phi = math.deg(math.atan2(v, u))
		local r = math.sqrt(u * u + v * v)
		local w, s = Ejecta.sector(phi, r)
		local lv = 0
		if w == 1 or w == 2 then
			local t = rimGap(bowl, u, v) / math.max(Ejecta.reach(phi, r), 1e-3)
			t += 0.2 * (n01(u / 15, v / 15, 3.3) - 0.5)
			local h = math.clamp(1 - (t - 0.12) / 0.55, 0, 1)
			h *= math.clamp((1 - math.abs(2 * s - 1)) * 3, 0, 1)
			lv = math.clamp(math.floor(h * 3.5), 0, Ejecta.LEVELS)
		end
		if lv > 0 and allow and not allow(k) then
			lv = 0
		end
		levels[k] = lv
	end
	levels = Ejecta.clump(levels, 1)
	if allow then
		for k, lv in levels do
			if lv > 0 and not allow(k) then
				levels[k] = 0
			end
		end
	end
	-- the step rule (the greatest levels under these that keep it, whatever the order)
	local under: { [number]: boolean } = {}
	local changed = true
	while changed do
		changed = false
		for k, lv in levels do
			if lv > 0 then
				local i, j = unkey(k)
				local cap = lv
				for dj = -1, 1 do
					for di = -1, 1 do
						if di ~= 0 or dj ~= 0 then
							local nk = key(i + di, j + dj)
							local x = levels[nk]
							if x == nil then
								local b = under[nk]
								if b == nil then
									local nu, nv = Ejecta.cellAt(i + di, j + dj)
									b = rimGap(bowl, nu, nv) < Ejecta.INNER
									under[nk] = b
								end
								x = if b then Ejecta.LEVELS else 0
							end
							cap = math.min(cap, (x :: number) + 1)
						end
					end
				end
				if cap < lv then
					levels[k] = cap
					changed = true
				end
			end
		end
	end
	return levels
end

-- Every cell kept belongs to a full 2 x 2 square of kept cells (nothing narrower than two cells). Returns
-- the opened set (a new table).
function Ejecta.open(cells: Cells): Cells
	local out: Cells = {}
	for k, tone in cells do
		local i, j = unkey(k)
		local ok = false
		for di = -1, 0 do
			for dj = -1, 0 do
				if
					not ok
					and cells[key(i + di, j + dj)]
					and cells[key(i + di + 1, j + dj)]
					and cells[key(i + di, j + dj + 1)]
					and cells[key(i + di + 1, j + dj + 1)]
				then
					ok = true
				end
			end
		end
		if ok then
			out[k] = tone
		end
	end
	return out
end

export type Rect = { i0: number, i1: number, j0: number, j1: number, value: number }

-- Rectangles of one value (a tone and a level) that cover the cells without overlapping: runs along one axis grown over the
-- next rows while they hold the same run; both axes are tried and the fewer rectangles kept.
function Ejecta.merge(cells: Cells): { Rect }
	local function pass(swap: boolean): { Rect }
		local function get(a: number, b: number): number?
			if swap then
				return cells[key(b, a)]
			end
			return cells[key(a, b)]
		end
		local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
		for k in cells do
			local i, j = unkey(k)
			local a, b = if swap then j else i, if swap then i else j
			a0, a1, b0, b1 = math.min(a0, a), math.max(a1, a), math.min(b0, b), math.max(b1, b)
		end
		local done: { [number]: boolean } = {}
		local function dkey(a: number, b: number): number
			return key(a, b)
		end
		local out: { Rect } = {}
		for b = b0, b1 do
			local a = a0
			while a <= a1 do
				local tone = get(a, b)
				if tone and not done[dkey(a, b)] then
					local e = a
					while e + 1 <= a1 and get(e + 1, b) == tone and not done[dkey(e + 1, b)] do
						e += 1
					end
					local f = b
					local grows = true
					while grows and f + 1 <= b1 do
						for x = a, e do
							if get(x, f + 1) ~= tone or done[dkey(x, f + 1)] then
								grows = false
								break
							end
						end
						if grows then
							f += 1
						end
					end
					for x = a, e do
						for y = b, f do
							done[dkey(x, y)] = true
						end
					end
					if swap then
						table.insert(out, { i0 = b, i1 = f, j0 = a, j1 = e, value = tone })
					else
						table.insert(out, { i0 = a, i1 = e, j0 = b, j1 = f, value = tone })
					end
					a = e + 1
				else
					a += 1
				end
			end
		end
		return out
	end
	local x, z = pass(false), pass(true)
	return if #z < #x then z else x
end

-- ------------------------------------------------------------------------------------------------
-- In the world

export type Context = {
	zone: Instance, -- the zone's root model
	ground: Instance, -- its Ground folder
	patches: Instance, -- Ground/Patches (the zone's own ground patches)
	landmark: Instance, -- its Landmark model (the crater in it)
	frame: Hallow.CraterFrame,
	bowl: { { number } }, -- Landmarks.SANCTUM_BOWL: the rim line in the crater frame
	origin: Vector3,
	hx: number,
	hz: number,
	-- round 4: the walls' inner faces, studs from the origin across x (the side walls) and along z (the end
	-- walls); the spread reaches them (Ejecta.SPREAD.WALL_GAP). Unset: hx and hz.
	faceX: number?,
	faceZ: number?,
	nearPath: (Vector3, number) -> boolean,
	pathHalf: number,
	nearClearing: (Vector3, number) -> boolean,
	gateZone: (Vector3) -> boolean,
	pockets: { { c: Vector3, r: number } },
	cuts: { { x0: number, x1: number, z0: number, z1: number } },
	-- the ring round the landmark the ice field keeps every block out of (IceSpawnLogic: the landmark's
	-- radius and LANDMARK_CLEAR): a raised cell lies wholly inside it, so no block stands sunk in a step
	fieldClear: { c: Vector3, r: number }?,
	-- round 3: the bloom's level at a point (Hallow.rawLevel). Set, the build lays the spread (Ejecta.SPREAD)
	-- and it replaces every zone patch but the pockets' moss.
	density: ((Vector3) -> number)?,
}

local function point(f: Hallow.CraterFrame, u: number, v: number): Vector3
	return Hallow.craterPoint(f, u, v)
end

-- (u, v) of a world point in the crater frame
local function toFrame(f: Hallow.CraterFrame, q: Vector3): (number, number)
	local d = Vector3.new(q.X - f.centre.X, 0, q.Z - f.centre.Z)
	return d:Dot(f.travel), d:Dot(f.across)
end

-- true when the box `d` (any turn about y) and the cell (crater frame square at u, v, half side h) overlap
-- in plan (separating axes of the two rectangles)
local function overlapsCell(f: Hallow.CraterFrame, d: BasePart, u: number, v: number, h: number): boolean
	local cf, size = d.CFrame, d.Size
	-- the part's footprint: centre and two half axes in the crater frame (its axes that lie flattest)
	local axes: { Vector3 } = { cf.RightVector * size.X / 2, cf.UpVector * size.Y / 2, cf.LookVector * size.Z / 2 }
	table.sort(axes, function(a: Vector3, b: Vector3): boolean
		return math.abs(a.Unit.Y) < math.abs(b.Unit.Y)
	end)
	local cu, cv = toFrame(f, cf.Position)
	local a1 = Vector2.new(axes[1]:Dot(f.travel), axes[1]:Dot(f.across))
	local a2 = Vector2.new(axes[2]:Dot(f.travel), axes[2]:Dot(f.across))
	local rel = Vector2.new(cu - u, cv - v)
	local tests = { Vector2.new(1, 0), Vector2.new(0, 1) }
	if a1.Magnitude > 1e-6 then
		table.insert(tests, a1.Unit)
	end
	if a2.Magnitude > 1e-6 then
		table.insert(tests, a2.Unit)
	end
	for _, ax in tests do
		local rp = math.abs(a1:Dot(ax)) + math.abs(a2:Dot(ax))
		local rc = h * (math.abs(ax.X) + math.abs(ax.Y))
		if math.abs(rel:Dot(ax)) >= rp + rc then
			return false
		end
	end
	return true
end

-- The colour of a kind of thrown block and its material (the rim masses' look, world/Landmarks)
local function kindLook(kind: string, i: number): (Color3, Enum.Material)
	if kind == "gold" then
		return Props.shade(hex("#E8AE3A"), 0.96 + (i % 3) * 0.03), M.SmoothPlastic
	elseif kind == "pearl" then
		return Props.shade(hex("#F6E7C4"), 0.97 + (i % 2) * 0.03), M.SmoothPlastic
	elseif kind == "earth" then
		return Props.shade(hex("#9C7148"), 0.94 + (i % 4) * 0.05), M.SmoothPlastic
	end
	return Props.shade(hex("#8F8070"), 0.9 + (i % 4) * 0.045), M.Rock
end

export type Built = {
	cells: number, -- cells kept
	parts: number, -- cell parts (rectangles)
	thrown: number, -- thrown blocks placed
	thrownParts: number,
	removedPatches: number, -- the zone's patch parts the ejecta took the place of
	clipped: number, -- cells the world clipped (path, walls, pockets, the pit, flush props, patches)
	raised: number, -- cells raised (level 1 or more)
	trimmed: number, -- cells dropped to hold the part cap (small outer fragments)
	spreadCells: number, -- the spread's cells (round 3; 0 without ctx.density)
	spreadParts: number,
	spreadTrimmed: number, -- its cells dropped to hold its budget
	stains: number, -- round 4: the stains on the side walls' feet
}

-- Round 4: the stains (Ejecta.STAINS) where the spread's `cells` reach the foot of a side wall: runs of gold
-- floor along each side wall's face, the longest first, each clear of every other part near the face (the
-- ledges), PER_SIDE a side at most and SPACING apart. Returns the stains built.
local function buildStains(ctx: Context, cells: Cells, folder: Instance): number
	local T = Ejecta.STAINS
	local f = ctx.frame
	local cs = Ejecta.CELL
	local o = ctx.origin
	local faceX, faceZ = ctx.faceX or ctx.hx, ctx.faceZ or ctx.hz
	local walls = ctx.zone:FindFirstChild("Walls")
	local built = 0
	for _, side in { -1, 1 } do
		local body = walls and walls:FindFirstChild(if side < 0 then "W" else "E")
		if not (body and body:IsA("BasePart")) then
			continue
		end
		-- what stands within 2.5 studs of the face, low down (the wall's body itself aside): z spans
		local busy: { { number } } = {}
		for _, d in ctx.zone:GetDescendants() do
			if d:IsA("BasePart") and d ~= body and not d:IsDescendantOf(ctx.ground) and d.Transparency < 0.95 then
				local lo, hi = Bounds.aabb(d)
				local x0, x1 = side * (lo.X - o.X), side * (hi.X - o.X)
				local near = math.max(x0, x1) > faceX - 2.5 and math.min(x0, x1) < faceX + 1
				if near and lo.Y < 7 and hi.Y > -0.5 and d.Name ~= "Base" and d.Name ~= "Outer" then
					table.insert(busy, { lo.Z - o.Z, hi.Z - o.Z })
				end
			end
		end
		-- runs of gold floor along the foot (sampled every half stud, 0.6 in from the face; the turned cells'
		-- corners leave notches of snow under a stud and a half long, which a run spans)
		local runs: { { z0: number, z1: number, tone: number } } = {}
		local cur: { z0: number, z1: number, tone: number }? = nil
		for z = -faceZ + 1, faceZ - 1, 0.5 do
			local u, v = toFrame(f, Vector3.new(o.X + side * (faceX - 0.6), 0, o.Z + z))
			local tone = cells[key(math.floor(u / cs), math.floor(v / cs))]
			if cur and (tone or z - cur.z1 <= 1.5) then
				if tone then
					cur.z1 = z
				end
			elseif tone then
				if cur then
					table.insert(runs, cur)
				end
				cur = { z0 = z, z1 = z, tone = tone }
			elseif cur then
				table.insert(runs, cur)
				cur = nil
			end
		end
		if cur then
			table.insert(runs, cur)
		end
		table.sort(runs, function(a, b): boolean
			if math.abs((a.z1 - a.z0) - (b.z1 - b.z0)) > 1e-6 then
				return a.z1 - a.z0 > b.z1 - b.z0
			end
			return a.z0 < b.z0
		end)
		local placed: { number } = {}
		for _, run in runs do
			local len = run.z1 - run.z0
			if #placed >= T.PER_SIDE or len < T.MIN_RUN then
				continue
			end
			local zc = (run.z0 + run.z1) / 2
			local a = n01(zc / 7, side * 3.1, 21.7)
			local b = n01(zc / 5, side * 1.3, 8.4)
			local w0 = math.clamp(len - 1.5, 3, 4 + 3 * a)
			-- not next to another stain, nor where anything stands at the foot
			local clear = true
			for _, z in placed do
				if math.abs(z - zc) < T.SPACING then
					clear = false
				end
			end
			for _, s in busy do
				if s[1] < zc + w0 / 2 + 1 and s[2] > zc - w0 / 2 - 1 then
					clear = false
				end
			end
			if not clear then
				continue
			end
			table.insert(placed, zc)
			built += 1
			-- a lopsided climb: a band along the foot (standing 0.3 in the ground), then two rows, each narrower
			-- and pushed on towards the side the stain leans to, and a finger from the top row reaching back up;
			-- each layer a little less proud than the one it rises from, paler upwards
			local function slab(name: string, k: number, z: number, w: number, y0: number, y1: number, tone: number)
				local proud, back = T.PROUD[k], T.SET_IN + 0.04 * (k - 1)
				local part = Kit.part(
					folder,
					name,
					Vector3.new(proud + back, y1 - y0, w),
					CFrame.new(o.X + side * (faceX + (back - proud) / 2), (y0 + y1) / 2, o.Z + z),
					Ejecta.SPREAD.COLOURS[tone],
					{ material = body.Material, collide = false, query = false, castShadow = false }
				)
				part:SetAttribute("Ground", "stain")
			end
			local c = n01(zc / 9, side * 4.1, 31.3)
			local lean = if b < 0.5 then -1 else 1
			local deep = math.clamp(run.tone - 1, 2, 3)
			local y1 = 0.8 + 0.5 * a
			slab(`Stain{built}Band`, 1, zc, w0, -0.3, y1, deep)
			local w2 = w0 * (0.5 + 0.2 * a)
			local z2 = zc + lean * (w0 - w2) / 2 * (0.55 + 0.3 * c)
			local y2 = y1 + 0.8 + 0.6 * c
			slab(`Stain{built}Row`, 2, z2, w2, y1 - 0.06, y2, deep + 1)
			local w3 = math.max(w2 * (0.45 + 0.2 * b), 0.7)
			local z3 = z2 + lean * (w2 - w3) / 2 * (0.5 + 0.3 * a)
			local y3 = y2 + 0.6 + 0.5 * b
			slab(`Stain{built}Top`, 3, z3, w3, y2 - 0.06, y3, deep + 1)
			local w4 = math.max(w3 * 0.55, 0.45)
			slab(`Stain{built}Finger`, 4, z3 - lean * (w3 - w4) / 2 * 0.6, w4, y3 - 0.06, y3 + 0.8 + 0.8 * c, 4)
		end
	end
	return built
end

-- Builds the ejecta into the zone (see the header). Returns what it built.
function Ejecta.build(ctx: Context): Built
	local f = ctx.frame
	local cs = Ejecta.CELL
	local h = cs / 2
	local o = ctx.origin
	local cells = Ejecta.layout(ctx.bowl)
	-- round 3: the infection's spread over the rest of the zone (Ejecta.SPREAD), round the layout, over the
	-- zone's box in the crater frame
	local spread: Cells = {}
	local density = ctx.density
	if density then
		-- (round 4: over the floor up to the walls' faces, the bloom's level as it is; the far field carries
		-- on past it)
		local faceX, faceZ = ctx.faceX or ctx.hx, ctx.faceZ or ctx.hz
		local uSpan, vSpan = 0, 0
		for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			local u, v = toFrame(f, o + Vector3.new(c[1] * faceX, 0, c[2] * faceZ))
			uSpan, vSpan = math.max(uSpan, math.abs(u)), math.max(vSpan, math.abs(v))
		end
		local F = Ejecta.SPREAD.FAR
		spread = Ejecta.spread(
			ctx.bowl,
			cells,
			function(u: number, v: number): number
				return density(point(f, u, v))
			end,
			uSpan,
			vSpan,
			function(u: number, v: number): number
				local q = point(f, u, v)
				local ex = math.clamp(1 - (faceX - math.abs(q.X - o.X)) / F.WALL_BAND, 0, 1)
				local ez = math.clamp(1 - (faceZ - math.abs(q.Z - o.Z)) / F.WALL_BAND, 0, 1)
				return F.WALL_EASE * math.max(ex, ez)
			end
		)
	end
	-- the world clips the layout and the spread: the path (and its gold gap), the walls, the surviving wild
	-- pockets, the pit's ground cut and the gates. The ejecta keeps WALL_GAP off the zone's lines (its
	-- whole cell inside); the spread's cells run in under the walls' feet (round 4, SPREAD.WALL_REACH)
	local diag = h * math.sqrt(2)
	local function clip(set: Cells, isSpread: boolean): number
		local n = 0
		local limX = if isSpread
			then (ctx.faceX or ctx.hx) - Ejecta.SPREAD.WALL_REACH
			else ctx.hx - Ejecta.WALL_GAP - diag
		local limZ = if isSpread
			then (ctx.faceZ or ctx.hz) - Ejecta.SPREAD.WALL_REACH
			else ctx.hz - Ejecta.WALL_GAP - diag
		for k in table.clone(set) do
			local i, j = unkey(k)
			local u, v = Ejecta.cellAt(i, j)
			local q = point(f, u, v)
			local drop = math.abs(q.X - o.X) > limX
				or math.abs(q.Z - o.Z) > limZ
				or ctx.nearPath(q, ctx.pathHalf + Ejecta.PATH_GAP + diag)
				or ctx.gateZone(q)
			if not drop then
				for _, pk in ctx.pockets do
					if Vector3.new(q.X - pk.c.X, 0, q.Z - pk.c.Z).Magnitude < pk.r + Ejecta.POCKET_GAP + diag then
						drop = true
						break
					end
				end
			end
			if not drop then
				for _, c in ctx.cuts do
					if q.X + diag > c.x0 and q.X - diag < c.x1 and q.Z + diag > c.z0 and q.Z - diag < c.z1 then
						drop = true
						break
					end
				end
			end
			if drop then
				set[k] = nil
				n += 1
			end
		end
		return n
	end
	local clipped = clip(cells, false)
	clip(spread, true)
	-- flat things lying on the ground (a pond's ice, its deep layer): the cells give way to them
	local flats: { BasePart } = {}
	for _, d in ctx.zone:GetDescendants() do
		if
			d:IsA("BasePart")
			and not d:IsDescendantOf(ctx.ground)
			and d.Transparency < 0.95
			and d.Name ~= "Base"
			and d.Name ~= "Outer"
		then
			local lo, hi = Bounds.aabb(d)
			if hi.Y <= 0.4 and hi.Y > -0.2 and lo.Y > -1.5 then
				table.insert(flats, d)
			end
		end
	end
	local function clearOf(set: Cells, list: { BasePart }, margin: number)
		for _, d in list do
			local cu, cv = toFrame(f, d.Position)
			local r = math.max(d.Size.X, d.Size.Y, d.Size.Z) / 2 + h + margin + 1
			local ci0, ci1 = math.floor((cu - r) / cs), math.floor((cu + r) / cs)
			local cj0, cj1 = math.floor((cv - r) / cs), math.floor((cv + r) / cs)
			for i = ci0, ci1 do
				for j = cj0, cj1 do
					local k = key(i, j)
					if set[k] then
						local u, v = Ejecta.cellAt(i, j)
						if overlapsCell(f, d, u, v, h + margin) then
							set[k] = nil
							clipped += 1
						end
					end
				end
			end
		end
	end
	clearOf(cells, flats, 0.1)
	clearOf(spread, flats, 0.1)
	-- the zone's own ground patches: a patch in the dense blanket goes (the ejecta takes its place), and so
	-- does one in the bare sectors near the crater (round 2: the uprange V and the downrange notches stay
	-- clean snow, so the wings stand apart); one farther out stays and the cells round it give way, so the
	-- ejecta's fragments carry on among the zone's own patches. Round 3: with the spread, every patch goes
	-- but the pockets' moss (the spread is the zone's ground now, owner 2026-12-09: not stickers over it)
	local groups: { [string]: { BasePart } } = {}
	for _, d in ctx.patches:GetChildren() do
		if d:IsA("BasePart") then
			local at = d:GetAttribute("BlobAt")
			local name = if typeof(at) == "Vector3"
				then string.format("%.2f,%.2f", at.X, at.Z)
				else string.format("%.2f,%.2f", d.Position.X, d.Position.Z)
			groups[name] = groups[name] or {}
			table.insert(groups[name], d)
		end
	end
	local removed = 0
	local keep: { BasePart } = {}
	for _, list in groups do
		local at = list[1]:GetAttribute("BlobAt")
		local c = if typeof(at) == "Vector3" then at else list[1].Position
		local u, v = toFrame(f, c)
		local gap = rimGap(ctx.bowl, u, v)
		local phi = math.deg(math.atan2(v, u))
		local rr = math.sqrt(u * u + v * v)
		local t = gap / math.max(Ejecta.reach(phi, rr), 1e-3)
		local touches = false
		for _, d in list do
			local cu, cv = toFrame(f, d.Position)
			local i, j = math.floor(cu / cs), math.floor(cv / cs)
			local r = math.ceil((math.max(d.Size.X, d.Size.Z) / 2 + h) / cs) + 1
			for di = -r, r do
				for dj = -r, r do
					if not touches and cells[key(i + di, j + dj)] then
						local cu2, cv2 = Ejecta.cellAt(i + di, j + dj)
						if overlapsCell(f, d, cu2, cv2, h + 0.1) then
							touches = true
						end
					end
				end
			end
		end
		local bare = Ejecta.sector(phi, rr) == nil and gap < 50
		local swept = density ~= nil and string.find(list[1].Name, "^Moss") == nil
		if swept or bare or (touches and t <= 0.8) then
			for _, d in list do
				d:Destroy()
				removed += 1
			end
		else
			for _, d in list do
				table.insert(keep, d)
			end
		end
	end
	clearOf(cells, keep, 0.1)
	clearOf(spread, keep, 0.1)
	-- nothing narrower than two cells
	cells = Ejecta.open(cells)
	spread = Ejecta.open(spread)

	-- the relief: a cell stays flush where something stands on it (decor, a secret's host: nothing sinks
	-- into a step; the crater's own berm and rim masses meet the steps by design) or outside the ice field's
	-- clear ring round the landmark
	local standing: { [number]: boolean } = {}
	local crater = ctx.landmark:FindFirstChild("Crater")
	for _, d in ctx.zone:GetDescendants() do
		if
			d:IsA("BasePart")
			and not d:IsDescendantOf(ctx.ground)
			and not (crater and d:IsDescendantOf(crater))
			and d.Transparency < 0.95
			and d.Name ~= "Base"
			and d.Name ~= "Outer"
		then
			local lo, hi = Bounds.aabb(d)
			if lo.Y < 0.8 and hi.Y > -0.2 and math.max(hi.X - lo.X, hi.Z - lo.Z) < 60 then
				local cu, cv = toFrame(f, d.Position)
				local r = math.max(d.Size.X, d.Size.Y, d.Size.Z) / 2 + h + 2
				for i = math.floor((cu - r) / cs), math.floor((cu + r) / cs) do
					for j = math.floor((cv - r) / cs), math.floor((cv + r) / cs) do
						local k = key(i, j)
						if cells[k] and not standing[k] then
							local u, v = Ejecta.cellAt(i, j)
							if overlapsCell(f, d, u, v, h + 1) then
								standing[k] = true
							end
						end
					end
				end
			end
		end
	end
	local ring = ctx.fieldClear
	local function allow(k: number): boolean
		if standing[k] then
			return false
		end
		if ring then
			local i, j = unkey(k)
			for _, c in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
				local q = point(f, (i + c[1]) * cs, (j + c[2]) * cs)
				if Vector3.new(q.X - ring.c.X, 0, q.Z - ring.c.Z).Magnitude > ring.r - 1 then
					return false
				end
			end
		end
		return true
	end

	-- the rectangles, one tone and one level each; over the cap (the world's clip can split rectangles, and
	-- Studio's decor is not offline's) the smallest flush fragments farthest from the rim go first, and the
	-- opening and the relief are made again
	local levels: Levels = {}
	local rects: { Rect } = {}
	local trimmed = 0
	while true do
		levels = Ejecta.relief(ctx.bowl, cells, allow)
		local classes: Cells = {}
		for k, tone in cells do
			classes[k] = tone * 8 + levels[k]
		end
		rects = Ejecta.merge(classes)
		local over = #rects - Ejecta.MAX_CELL_PARTS
		if over <= 0 then
			break
		end
		local cand: { { r: Rect, n: number, g: number, k: number } } = {}
		for _, r in rects do
			local n = (r.i1 - r.i0 + 1) * (r.j1 - r.j0 + 1)
			if r.value % 8 == 0 and n <= 6 then
				local u, v = Ejecta.cellAt((r.i0 + r.i1) / 2, (r.j0 + r.j1) / 2)
				table.insert(cand, { r = r, n = n, g = rimGap(ctx.bowl, u, v), k = key(r.i0, r.j0) })
			end
		end
		if #cand == 0 then
			break
		end
		table.sort(cand, function(a, b): boolean
			if a.n ~= b.n then
				return a.n < b.n
			elseif a.g ~= b.g then
				return a.g > b.g
			end
			return a.k < b.k
		end)
		for x = 1, math.min(#cand, over) do
			local r = cand[x].r
			for i = r.i0, r.i1 do
				for j = r.j0, r.j1 do
					cells[key(i, j)] = nil
					trimmed += 1
				end
			end
		end
		cells = Ejecta.open(cells)
	end
	local count, raised = 0, 0
	for k in cells do
		count += 1
		if levels[k] > 0 then
			raised += 1
		end
	end
	assert(
		#rects <= Ejecta.MAX_CELL_PARTS,
		`the ejecta has {#rects} cell parts (cap {Ejecta.MAX_CELL_PARTS}, GAME_SPEC §13)`
	)
	local folder = Kit.folder(ctx.ground, Ejecta.FOLDER)
	folder:SetAttribute("Centre", f.centre)
	folder:SetAttribute("Travel", f.travel)
	folder:SetAttribute("Across", f.across)
	folder:SetAttribute("Cell", cs)
	folder:SetAttribute("Cells", count)
	folder:SetAttribute("Raised", raised)
	folder:SetAttribute("Trimmed", trimmed)
	local up = Vector3.yAxis
	for n, r in rects do
		local tone, level = r.value // 8, r.value % 8
		local u0, u1 = r.i0 * cs, (r.i1 + 1) * cs
		local v0, v1 = r.j0 * cs, (r.j1 + 1) * cs
		local q = point(f, (u0 + u1) / 2, (v0 + v1) / 2)
		-- every cell's foot at the same depth under the snow; a raised one taller by its steps
		local tall = Ejecta.THICK + level * Ejecta.STEP
		local part = Kit.part(
			folder,
			`Cell{n}`,
			Vector3.new(u1 - u0, tall, v1 - v0),
			CFrame.fromMatrix(Vector3.new(q.X, Ejecta.TOP + level * Ejecta.STEP - tall / 2, q.Z), f.travel, up),
			Ejecta.TONES[tone],
			{ material = M.Snow, castShadow = false }
		)
		-- bound to the snow variant here (world/Materials does not lift it again), as the zone's patches are
		part.MaterialVariant = Hallow.GROUND_VARIANT
		part:SetAttribute("Ground", "ejecta")
		part:SetAttribute("Tone", tone)
		part:SetAttribute("Level", level)
	end
	-- the spread (round 3): flush, one part per rectangle of one tone; over its budget the smallest fragments
	-- farthest from the crater go first and the opening is made again
	local S = Ejecta.SPREAD
	local spreadRects: { Rect } = {}
	local spreadTrimmed = 0
	while true do
		local classes: Cells = {}
		for k, tone in spread do
			classes[k] = tone * 8
		end
		spreadRects = Ejecta.merge(classes)
		local over = #spreadRects - S.MAX_PARTS
		if over <= 0 then
			break
		end
		-- owner 2026-12-10 (Studio G1: the two entry corners, the farthest from the crater, had no gold):
		-- fragments by the walls (within EDGE studs of one, or CORNER of two) go last
		local cand: { { r: Rect, n: number, d: number, k: number, edge: number } } = {}
		local faceX, faceZ = ctx.faceX or ctx.hx, ctx.faceZ or ctx.hz
		for _, r in spreadRects do
			local n = (r.i1 - r.i0 + 1) * (r.j1 - r.j0 + 1)
			if n <= 8 then
				local u, v = Ejecta.cellAt((r.i0 + r.i1) / 2, (r.j0 + r.j1) / 2)
				local q = point(f, u, v)
				local ex, ez = faceX - math.abs(q.X - o.X), faceZ - math.abs(q.Z - o.Z)
				local edge = if (ex < S.CORNER and ez < S.CORNER) or math.min(ex, ez) < S.EDGE then 1 else 0
				table.insert(cand, { r = r, n = n, d = math.sqrt(u * u + v * v), k = key(r.i0, r.j0), edge = edge })
			end
		end
		if #cand == 0 then
			break
		end
		table.sort(cand, function(a, b): boolean
			if a.edge ~= b.edge then
				return a.edge < b.edge
			elseif a.n ~= b.n then
				return a.n < b.n
			elseif a.d ~= b.d then
				return a.d > b.d
			end
			return a.k < b.k
		end)
		for x = 1, math.min(#cand, over) do
			local r = cand[x].r
			for i = r.i0, r.i1 do
				for j = r.j0, r.j1 do
					spread[key(i, j)] = nil
					spreadTrimmed += 1
				end
			end
		end
		spread = Ejecta.open(spread)
	end
	assert(#spreadRects <= S.MAX_PARTS, `the spread has {#spreadRects} parts (cap {S.MAX_PARTS}, GAME_SPEC §13)`)
	local spreadCount, stains = 0, 0
	for _ in spread do
		spreadCount += 1
	end
	if density then
		local sf = Kit.folder(ctx.ground, Ejecta.SPREAD_FOLDER)
		sf:SetAttribute("Cells", spreadCount)
		sf:SetAttribute("Trimmed", spreadTrimmed)
		for n, r in spreadRects do
			local tone = r.value // 8
			local u0, u1 = r.i0 * cs, (r.i1 + 1) * cs
			local v0, v1 = r.j0 * cs, (r.j1 + 1) * cs
			local q = point(f, (u0 + u1) / 2, (v0 + v1) / 2)
			local part = Kit.part(
				sf,
				`Spread{n}`,
				Vector3.new(u1 - u0, Ejecta.THICK, v1 - v0),
				CFrame.fromMatrix(Vector3.new(q.X, Ejecta.TOP - Ejecta.THICK / 2, q.Z), f.travel, up),
				S.COLOURS[tone],
				{ material = M.Snow, castShadow = false }
			)
			part.MaterialVariant = Hallow.GROUND_VARIANT
			part:SetAttribute("Ground", "spread")
			part:SetAttribute("Tone", tone)
		end
		-- round 4: a few patches climb the side walls' feet
		stains = buildStains(ctx, spread, Kit.folder(ctx.ground, Ejecta.STAINS.FOLDER))
		sf:SetAttribute("Stains", stains)
	end
	-- the ground's top under a crater frame point (a cell's top, or the snow's)
	local function groundTop(u: number, v: number): number
		local k = key(math.floor(u / cs), math.floor(v / cs))
		return if cells[k] then Ejecta.TOP + levels[k] * Ejecta.STEP elseif spread[k] then Ejecta.TOP else 0
	end

	-- the thrown blocks: half sunk in the ground, tilted, a chip beside the bigger ones; each keeps off the
	-- path, the block clearings, the gates, the pockets and every part already standing there; each sits on
	-- the cell under it (a raised one too)
	local thrownModel = Kit.model(crater or ctx.landmark, Ejecta.THROWN)
	thrownModel:SetAttribute("Architectural", "blocks thrown out of the crater")
	-- (each part's world box first, then its turned footprint in the crater frame: round 2, the long berm
	-- slopes' boxes covered the wings' inner parts)
	local boxes: { { lo: Vector3, hi: Vector3, part: BasePart } } = {}
	for _, d in ctx.zone:GetDescendants() do
		if d:IsA("BasePart") and not d:IsDescendantOf(ctx.ground) and d.Transparency < 0.95 then
			local lo, hi = Bounds.aabb(d)
			if lo.Y < 4 and hi.Y > -0.5 and (hi - lo).Magnitude < 160 then
				table.insert(boxes, { lo = lo, hi = hi, part = d })
			end
		end
	end
	local placed, thrownParts = 0, 0
	-- where a block may move when its spot is taken (round 2: the wings carry the zone's decor clumps, and
	-- Studio's decor is not offline's): out along its throw and across it, up to 12 studs, nearest first; it
	-- stays in its own wing
	local NUDGES: { { number } } = { { 0, 0 } }
	for _, d in { 3, 6, 9, 12 } do
		for _, nd in { { d, 0 }, { 0, d }, { 0, -d }, { -d, 0 }, { d, d }, { d, -d }, { -d, d }, { -d, -d } } do
			table.insert(NUDGES, nd)
		end
	end
	for i, spec in THROWN do
		local rr = spec.s * 0.9 + 0.6
		local dir = Vector2.new(spec.u, spec.v).Unit
		local home = Ejecta.sector(math.deg(math.atan2(spec.v, spec.u)), math.sqrt(spec.u ^ 2 + spec.v ^ 2))
		for _, nd in NUDGES do
			local u = spec.u + dir.X * nd[1] - dir.Y * nd[2]
			local v = spec.v + dir.Y * nd[1] + dir.X * nd[2]
			local q = point(f, u, v) + Vector3.new(0, groundTop(u, v), 0)
			local ok = rimGap(ctx.bowl, u, v) > 9 + rr
				and Ejecta.sector(math.deg(math.atan2(v, u)), math.sqrt(u * u + v * v)) == home
				and math.abs(q.X - o.X) < ctx.hx - 12
				and math.abs(q.Z - o.Z) < ctx.hz - 12
				and not ctx.nearPath(q, ctx.pathHalf + 3 + rr)
				and not ctx.nearClearing(q, rr + 3)
				and not ctx.gateZone(q)
			if ok then
				for _, pk in ctx.pockets do
					if Vector3.new(q.X - pk.c.X, 0, q.Z - pk.c.Z).Magnitude < pk.r + rr then
						ok = false
					end
				end
			end
			if ok then
				for _, b in boxes do
					if
						q.X + rr + 0.5 > b.lo.X
						and q.X - rr - 0.5 < b.hi.X
						and q.Z + rr + 0.5 > b.lo.Z
						and q.Z - rr - 0.5 < b.hi.Z
						and overlapsCell(f, b.part, u, v, rr + 0.5)
					then
						ok = false
						break
					end
				end
			end
			if ok then
				placed += 1
				local s = spec.s
				local color, mat = kindLook(spec.kind, i)
				-- turned about y by a fixed spread, tilted out of the crater (thrown, landed on its edge)
				local out = (f.travel * dir.X + f.across * dir.Y).Unit
				local yaw = math.rad((i * 47) % 90 - 45)
				local turn = CFrame.fromMatrix(Vector3.zero, out, Vector3.yAxis)
					* CFrame.Angles(0, yaw, 0)
					* CFrame.Angles(math.rad(9 + (i * 5) % 11), 0, math.rad((i * 7) % 15 - 7))
				local main = Kit.part(
					thrownModel,
					`Block{i}`,
					Vector3.new(s * 1.3, s * 0.8, s),
					CFrame.new(q + Vector3.new(0, s * 0.12, 0)) * turn,
					color,
					{ material = mat }
				)
				thrownParts += 1
				local add = { main }
				if s >= 1.8 then
					-- a chip broken off it, lying a little farther out
					local chip = Kit.part(
						thrownModel,
						`Block{i}Chip`,
						Vector3.new(s * 0.5, s * 0.4, s * 0.45),
						CFrame.new(q + out * (s * 1.05) + Vector3.new(0, s * 0.05, 0))
							* CFrame.Angles(0, yaw + 0.6, math.rad(12)),
						Props.shade(color, 0.92),
						{ material = mat }
					)
					thrownParts += 1
					table.insert(add, chip)
				end
				for _, d in add do
					local lo, hi = Bounds.aabb(d)
					table.insert(boxes, { lo = lo, hi = hi, part = d :: BasePart })
				end
				break
			end
		end
	end
	assert(
		thrownParts <= Ejecta.MAX_THROWN_PARTS,
		`the ejecta threw {thrownParts} parts (cap {Ejecta.MAX_THROWN_PARTS})`
	)
	folder:SetAttribute("Thrown", placed)
	return {
		cells = count,
		parts = #rects,
		thrown = placed,
		thrownParts = thrownParts,
		removedPatches = removed,
		clipped = clipped,
		raised = raised,
		trimmed = trimmed,
		spreadCells = spreadCount,
		spreadParts = if density then #spreadRects else 0,
		spreadTrimmed = spreadTrimmed,
		stains = stains,
	}
end

-- ------------------------------------------------------------------------------------------------
-- Cameras (from the built crater, so they frame it in Studio's layout and offline alike)

-- `accept`: what the view looks at (the crater): a sight line may pass through it (tools/studio/ClearEye)
export type View = { name: string, eye: Vector3, target: Vector3, accept: Instance? }

-- The zone root whose ground holds the ejecta, and the folder.
local function findEjecta(world: Instance): (Instance?, Folder?)
	for _, d in world:GetDescendants() do
		if d:IsA("Folder") and d.Name == Ejecta.FOLDER and d.Parent and d.Parent.Name == "Ground" then
			return d.Parent.Parent, d
		end
	end
	return nil, nil
end

type Box = { lo: Vector3, hi: Vector3 }

-- The boxes of the zone's visible parts but its ground, anything hanging high over the crater and (`skip`)
-- the parts of one model.
local function boxesOf(zone: Instance, skip: Instance?): { Box }
	local ground = zone:FindFirstChild("Ground")
	local out: { Box } = {}
	for _, d in zone:GetDescendants() do
		if
			d:IsA("BasePart")
			and d.Transparency < 0.6
			and not (ground and d:IsDescendantOf(ground))
			and not (skip and d:IsDescendantOf(skip))
		then
			local lo, hi = Bounds.aabb(d)
			if lo.Y < 60 and (hi - lo).Magnitude < 400 then
				table.insert(out, { lo = lo, hi = hi })
			end
		end
	end
	return out
end

-- true when no box comes within `r` studs of `p`
local function inClear(boxes: { Box }, p: Vector3, r: number): boolean
	for _, b in boxes do
		if
			p.X > b.lo.X - r
			and p.X < b.hi.X + r
			and p.Y > b.lo.Y - r
			and p.Y < b.hi.Y + r
			and p.Z > b.lo.Z - r
			and p.Z < b.hi.Z + r
		then
			return false
		end
	end
	return true
end

-- the share of the sight line from `eye` to `target` (the last `spare` studs left out) that runs through a
-- box: the lengths of its stretches inside each box (exact, so a thin post counts), over its length, at most
-- 1. Round 4 (Studio build 54: path_wing's eye looked through a gold tree, entry_eye's at the crater over
-- the berm): sampled every 2 studs it missed thin parts; a view now wants 0.
local function blocked(boxes: { Box }, eye: Vector3, target: Vector3, spare: number): number
	local d = target - eye
	local len = d.Magnitude - spare
	if len <= 0 then
		return 0
	end
	local u = d.Unit
	local inside = 0
	for _, b in boxes do
		local t0, t1 = 0, len
		for _, a in { { eye.X, u.X, b.lo.X, b.hi.X }, { eye.Y, u.Y, b.lo.Y, b.hi.Y }, { eye.Z, u.Z, b.lo.Z, b.hi.Z } } do
			if math.abs(a[2]) < 1e-9 then
				if a[1] < a[3] or a[1] > a[4] then
					t0, t1 = 1, 0
				end
			else
				local ta, tb = (a[3] - a[1]) / a[2], (a[4] - a[1]) / a[2]
				t0, t1 = math.max(t0, math.min(ta, tb)), math.min(t1, math.max(ta, tb))
			end
		end
		if t1 > t0 then
			inside += t1 - t0
		end
	end
	return math.min(inside / len, 1)
end

-- The fixed views of the ejecta: `crater_top` (high over the crater, the wings across the screen, as the
-- owner's top view), `crater_34` (high three-quarter from uprange over the forbidden zone), `entry_eye` (a
-- player's eye on the zone path from the entry: of the path's points 70-140 studs from the crater, the one
-- with the clearest sight of it), `zone_polar` (round 3: the owner's view, high over the zone from the Polar
-- side looking down at the crater), `path_wing` (a player's eye on the path beside the wing on its side) and
-- `wing_low` (a low three-quarter view from uprange of the longer wing,
-- over it towards the crater). Every eye but the high ones stands in clear air (1.5 studs off every part).
-- Round 4 (Studio build 54: ClearEye found entry_eye blocked and moved path_wing 37 studs up, off eye
-- level): the eye-level views look at a point at the eye's own height over their subject (entry_eye over the
-- crater's middle, over the berm; path_wing a stud over the wing's steps), accept the crater (the berm and
-- the thrown blocks are the subject: ClearEye lets a sight line through them), and take an eye whose sight
-- line runs through no other part's box at all, the best of the rest only when none does. Empty when the
-- world has no ejecta.
function Ejecta.views(world: Instance): { View }
	local zone, folder = findEjecta(world)
	if not zone or not folder then
		return {}
	end
	local centre = folder:GetAttribute("Centre") :: Vector3
	local travel = folder:GetAttribute("Travel") :: Vector3
	local across = folder:GetAttribute("Across") :: Vector3
	local landmark = zone:FindFirstChild("Landmark")
	local crater = if landmark then landmark:FindFirstChild("Crater") else nil
	local boxes = boxesOf(zone, nil) -- an eye keeps clear of every part
	local sight = boxesOf(zone, crater) -- a sight line may pass through the crater
	local out: { View } = {}
	local up = Vector3.yAxis
	-- the cells' reach along each side of the wing axis
	local reachPlus, reachMinus = 0, 0
	for _, d in folder:GetChildren() do
		if d:IsA("BasePart") then
			local rel = Vector3.new(d.Position.X - centre.X, 0, d.Position.Z - centre.Z)
			local v = rel:Dot(across)
			reachPlus, reachMinus = math.max(reachPlus, v), math.max(reachMinus, -v)
		end
	end
	local half = math.max(reachPlus, reachMinus, 60)
	-- the top view: the wing axis across a 16:9 screen (70 degrees tall), seen from a little uprange
	local height = half * 1.15 + 40
	table.insert(out, {
		name = "crater_top",
		eye = centre - travel * (height * 0.3) + up * height,
		target = centre + travel * 4,
	})
	-- round 2: the high three-quarter view from uprange over the forbidden zone (the Studio check's and the
	-- owner's angle, where the old ejecta read as a square apron round the pit)
	table.insert(out, {
		name = "crater_34",
		eye = centre - travel * 62 + up * 62,
		target = centre + travel * 6,
	})
	-- the entry view: along the zone path from the entry
	local field = zone:FindFirstChild("IceField")
	if field then
		local pts: { Vector3 } = {}
		local n = field:GetAttribute("PathCount")
		for k = 1, if type(n) == "number" then n else 0 do
			local pt = field:GetAttribute(`Path{k}`)
			if typeof(pt) == "Vector3" then
				table.insert(pts, pt)
			end
		end
		-- round 3, the owner's view of the zone (2026-12-09, "more yellow in this zone"): high over the zone
		-- from the Polar side (the path's entry), looking down at the crater, so the spread reads as one cluster
		if #pts > 0 then
			local entry = Vector3.new(pts[1].X - centre.X, 0, pts[1].Z - centre.Z)
			table.insert(out, { name = "zone_polar", eye = centre + entry * 0.9 + up * 120, target = centre })
		end
		local target = centre + up * Ejecta.EYE
		local best: Vector3? = nil
		local bestScore = math.huge
		for k = 1, #pts - 1 do
			local a, b = pts[k], pts[k + 1]
			local steps = math.ceil((b - a).Magnitude / 4)
			for s = 0, steps do
				local p = a:Lerp(b, s / steps)
				local eye = Vector3.new(p.X, Ejecta.EYE, p.Z)
				local dist = Vector3.new(p.X - centre.X, 0, p.Z - centre.Z).Magnitude
				if dist >= 70 and dist <= 140 and inClear(boxes, eye, 1.5) then
					-- a clear sight (no box on the line: under 100), then the nearest to 100 studs off
					local score = 1e4 * blocked(sight, eye, target, 0) + math.abs(dist - 100)
					if score < bestScore then
						best, bestScore = eye, score
					end
				end
			end
			if best and bestScore < 100 then
				break -- the first clear stretch from the entry
			end
		end
		if best then
			table.insert(out, { name = "entry_eye", eye = best, target = target, accept = crater })
		end
		-- round 2, the path beside a wing: a player's eye on the path point nearest the wing on the path's
		-- side (its middle, 60 studs out), looking across the wing's inner steps at the crater
		local pathSide = 0
		for _, p in pts do
			pathSide += (p - centre):Dot(across)
		end
		local wingAt = centre + across * (if pathSide >= 0 then 60 else -60)
		local look = centre + across * (if pathSide >= 0 then 30 else -30) + up
		local near: Vector3? = nil
		local nearScore = math.huge
		for k = 1, #pts - 1 do
			local a, b = pts[k], pts[k + 1]
			local steps = math.ceil((b - a).Magnitude / 3)
			for s = 0, steps do
				local p = a:Lerp(b, s / steps)
				local eye = Vector3.new(p.X, Ejecta.EYE, p.Z)
				if inClear(boxes, eye, 1.5) then
					-- a clear sight first (any box on the line costs more than the zone is long), then the
					-- nearest to the wing's middle
					local score = Vector3.new(p.X - wingAt.X, 0, p.Z - wingAt.Z).Magnitude
						+ 1e4 * blocked(sight, eye, look, 0)
					if score < nearScore then
						near, nearScore = eye, score
					end
				end
			end
		end
		if near then
			table.insert(out, { name = "path_wing", eye = near, target = look, accept = crater })
		end
	end
	-- the wing view: from uprange of the longer wing, low, across it towards the crater; the eye moves round
	-- and in until it is in clear air and in sight of the wing
	local side = if reachPlus >= reachMinus then 1 else -1
	local wing = across * side
	local R = math.max(reachPlus, reachMinus)
	local target = centre + wing * (R * 0.4) + up
	local pick: Vector3? = nil
	local pickScore = math.huge
	for _, k in { 0.8, 0.7, 0.9, 0.6, 1, 0.5 } do
		for _, sweep in { 0.55, 0.4, 0.7, 0.25, 0.85 } do
			local eye = centre + wing * (R * k) - travel * (R * sweep) + up * 12
			if inClear(boxes, eye, 1.5) then
				local score = blocked(sight, eye, target, 0)
				if score < pickScore then
					pick, pickScore = eye, score
				end
			end
		end
		if pick and pickScore == 0 then
			break
		end
	end
	if pick then
		table.insert(out, { name = "wing_low", eye = pick, target = target, accept = crater })
	end
	return out
end

-- The views as camera frames.
function Ejecta.cameras(world: Instance): { { name: string, cframe: CFrame } }
	local out = {}
	for _, v in Ejecta.views(world) do
		table.insert(out, { name = v.name, cframe = CFrame.lookAt(v.eye, v.target) })
	end
	return out
end

return Ejecta
