--!strict
-- The Hallow look (spec rev 148, docs/notes/BESTIARY-148.md §3): the creatures the light turned in
-- the Radiant Scar grow pale-gold crystals and thin gold veins. One kit, so every infected pet carries
-- the same crystal: batch C's turned woodland (FxHallow), batch A's Gilded Slime, batch B2's
-- Shardling, Shieldhorn and Radiant Sentinel.
--
-- A crystal tapers from a wide root to its point, pale gold, neon on the ones that glow (`glow`): a
-- blade (two half wedges, an upright triangle with its apex on the axis) or a shard (one wedge, a
-- thorn whose slope faces one way). Grow them in clusters of two or three of different sizes leaning
-- apart. Crystals come in mirrored pairs (build them inside Kit.pair or Kit.sides) or sit on the
-- centre line. Hallow.crystal (a square prism with a narrower wedge tip) is the older piece: thin and
-- two-tone it reads as a sharpened pencil (blind reviews 2026-12-08), so keep it stout or use blades
-- and shards. Never cracked, sick or creepy: crystals grow like gems, veins are thin raised gold
-- lines (no neon, which read as cracks of light).
--
-- API (pet space, as Kit: x right, y up, the pet faces -Z; studs before the recipe scale):
--   Hallow.C                                   palette: crystal, pale, glow, vein, deep, bark
--   Hallow.frame(root, dir, out?)              a crystal frame: Y along `dir`, X toward `out`
--   Hallow.blade(ctx, name, at, len, w, o?)    a tapering triangle blade on the frame `at` -> parts
--   Hallow.shard(ctx, name, at, len, w, o?)    a one-wedge thorn on the frame `at` -> part
--   Hallow.crystal(ctx, name, at, len, w, o?)  a prism with a wedge tip on the frame `at` -> parts
--   Hallow.onFace(host, size, q, bevel?)       the point, outward normal and face frame at `q`
--   Hallow.grow(ctx, name, host, size, q, len, w, o?)   a crystal growing out of a face -> parts
--   Hallow.vein(ctx, name, host, size, pts, w?, o?)     a gold vein along points on one face -> parts
--   Hallow.gem(ctx, name, at, d, o?)           a flat square gem turned 45 degrees on a face -> parts
--   Hallow.leaf(ctx, name, at, d, paint?, finish?)   a crystal cube turned 45 degrees (neon) -> part
-- `q` and vein points are shares of the host's half size, one component +-1 picking the face
-- (Vector3.new(-1, 0.3, 0.2): the left flank, a little above the middle, a fifth of the way back);
-- mirror a point by negating its x. Part names: a blade is two `<name>` halves, a shard `<name>`, a
-- crystal `<name>` and `<name>Tip`, a vein `<name>`, a gem `<name>` and `<name>Glow`. Never end a
-- name in "Core" (Kit.baseName reads that as the core of a stepped mass).

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Paint = Kit.Paint

local Hallow = {}

-- The prism a shade warmer than the brief's #FFE7A0 and the glow that colour (render check
-- 2026-12-08: #FFE7A0 prisms on cream coats and #FFF6D6 neon read white, not gold).
Hallow.C = {
	crystal = Color3.fromHex("#FFDC7A"), -- crystal prism (pale gold)
	pale = Color3.fromHex("#FFF1C8"), -- lighter crystal: coats, small growths
	glow = Color3.fromHex("#FFE7A0"), -- neon tip, glowing leaves and lumen patches (the Scar's spire glow)
	vein = Color3.fromHex("#E8B33A"), -- gold veins, gold leaf, gem rims
	deep = Color3.fromHex("#C99A3A"), -- deeper gold: sapling trunks, sockets
	bark = Color3.fromHex("#A8834E"), -- turned bark: warm honey-brown plates
}

export type CrystalOpts = {
	tip: string?, -- "chisel" (default): one wedge, its slope facing the frame's +X; "gable": two half wedges
	glow: boolean?, -- neon tip
	paint: Paint?, -- the prism (default Hallow.C.crystal)
	tipPaint: Paint?, -- the tip (default Hallow.C.glow when glowing, else Hallow.C.pale)
	finish: string?, -- the prism's finish (default "shiny")
	tipShare: number?, -- share of `len` that is tip (default 0.42)
	sink: number?, -- how far the prism reaches back into its host below the root (default 0.3 w)
	depth: number?, -- the prism's depth along the frame's Z (default w, a square prism; less: a blade)
}

export type ShapeOpts = {
	glow: boolean?, -- neon
	paint: Paint?, -- default Hallow.C.crystal
	finish: string?, -- default "shiny" ("neon" when glowing)
	depth: number?, -- thickness along the frame's Z (default 0.6 w)
	sink: number?, -- how far it reaches back into its host below the root (default 0.25 w)
	-- blade only, off the centre line: the +X half this much thinner on each face (negative:
	-- thicker), so the two halves' front and back faces do not lie level (z-fight; a centre-line
	-- blade keeps 0)
	stagger: number?,
}

export type GrowOpts = {
	form: string?, -- "crystal" (default: Hallow.crystal), "blade" or "shard"
	lean: Vector3?, -- added to the face normal (pet space) before the crystal is laid along it
	face: Vector3?, -- the way a chisel tip's slope faces (default: out from the centre line, or up)
	tip: string?, -- default: "gable" on the centre line, "chisel" off it
	glow: boolean?,
	paint: Paint?,
	tipPaint: Paint?,
	finish: string?,
	tipShare: number?,
	sink: number?,
	depth: number?,
	bevel: number?, -- the host's step share (Kit.BEVEL for a stepped mass; 0 for a plain box)
}

export type VeinOpts = {
	paint: Paint?, -- default Hallow.C.vein
	finish: string?, -- default "shiny"
	thick: number?, -- across the face (default 0.08: 0.04 proud of it)
	lift: number?, -- the bar's centre this far out of the face (default 0: centred on it)
	bevel: number?,
}

export type GemOpts = {
	paint: Paint?, -- the rim (default Hallow.C.vein)
	finish: string?, -- the rim's finish (default "shiny"; "neon" for a glowing patch)
	glowPaint: Paint?, -- the inner gem (default Hallow.C.glow)
	glow: boolean?, -- an inner gem (default true); false: the rim alone
	glowFinish: string?, -- the inner gem's finish (default "neon"; "shiny": a gem that does not glow)
	thick: number?, -- the rim's thickness along the normal (default 0.1)
}

-- the component of `v` square to the unit vector `u`
local function square(v: Vector3, u: Vector3): Vector3
	return v - u * v:Dot(u)
end

-- A crystal frame at `root`: Y along `dir`, X toward `out` made square to `dir` (falling back to up,
-- then forwards, when `out` runs along `dir`), Z = X x Y.
function Hallow.frame(root: Vector3, dir: Vector3, out: Vector3?): CFrame
	local y = if dir.Magnitude > 1e-6 then dir.Unit else Vector3.yAxis
	local x = square(out or Vector3.yAxis, y)
	if x.Magnitude < 1e-3 then
		x = square(Vector3.yAxis, y)
	end
	if x.Magnitude < 1e-3 then
		x = square(Vector3.new(0, 0, -1), y)
	end
	x = x.Unit
	return CFrame.fromMatrix(root, x, y, x:Cross(y))
end

-- One crystal on the frame `at`: the prism from `sink` below the root up to the tip, the tip on top
-- (resting on the prism, a step narrower, so no face lies level with the prism's). Chisel: the
-- slope faces at's +X, the ridge runs along its -X edge (the triangle shows looking along at's Z).
-- Gable: two half wedges sloping to +-X, the apex on the axis (the triangle shows looking along Z),
-- built as a Kit.pair so a centre-line gable is exactly symmetric.
function Hallow.crystal(ctx: Ctx, name: string, at: CFrame, len: number, w: number, o: CrystalOpts?): { BasePart }
	local opts: CrystalOpts = o or {}
	local share = opts.tipShare or 0.42
	local sink = opts.sink or w * 0.3
	local tipLen = len * share
	local top = len - tipLen
	local depth = opts.depth or w
	local out = {}
	table.insert(
		out,
		Kit.box(
			ctx,
			name,
			opts.paint or Hallow.C.crystal,
			at * CFrame.new(0, (top - sink) / 2, 0),
			Vector3.new(w, top + sink, depth),
			opts.finish or "shiny"
		)
	)
	local tipPaint = opts.tipPaint or (if opts.glow then Hallow.C.glow else Hallow.C.pale)
	local tipFinish = if opts.glow then "neon" else "shiny"
	local tw, td = w * 0.84, depth * 0.84
	if opts.tip == "gable" then
		Kit.pair(function(h: number)
			local cf = at
				* CFrame.new(h * tw / 4, top + tipLen / 2, 0)
				* CFrame.fromMatrix(Vector3.zero, Vector3.zAxis * h, Vector3.yAxis, Vector3.xAxis * -h)
			table.insert(out, Kit.wedge(ctx, name .. "Tip", tipPaint, cf, Vector3.new(td, tipLen, tw / 2), tipFinish))
		end)
	else
		local cf = at
			* CFrame.new(0, top + tipLen / 2, 0)
			* CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.yAxis, -Vector3.xAxis)
		table.insert(out, Kit.wedge(ctx, name .. "Tip", tipPaint, cf, Vector3.new(td, tipLen, tw), tipFinish))
	end
	return out
end

local function shapeLook(opts: ShapeOpts): (Paint, string)
	return opts.paint or Hallow.C.crystal, if opts.glow then "neon" else (opts.finish or "shiny")
end

-- A blade on the frame `at`: an upright triangle `w` wide at the root tapering to its apex `len`
-- up the frame's Y, seen along the frame's Z (two half wedges back to back on the axis, built as a
-- Kit.pair so a centre-line blade is exactly symmetric), `depth` thick.
function Hallow.blade(ctx: Ctx, name: string, at: CFrame, len: number, w: number, o: ShapeOpts?): { BasePart }
	local opts: ShapeOpts = o or {}
	local sink = opts.sink or w * 0.25
	local depth = opts.depth or w * 0.6
	local paint, finish = shapeLook(opts)
	local stagger = opts.stagger or 0
	local out = {}
	Kit.pair(function(h: number)
		local d = if h > 0 then depth - 2 * stagger else depth
		local cf = at
			* CFrame.new(h * w / 4, (len - sink) / 2, 0)
			* CFrame.fromMatrix(Vector3.zero, Vector3.zAxis * h, Vector3.yAxis, Vector3.xAxis * -h)
		table.insert(out, Kit.wedge(ctx, name, paint, cf, Vector3.new(d, len + sink, w / 2), finish))
	end)
	return out
end

-- A shard on the frame `at`: one wedge `w` long at the root (along the frame's X, centred on the
-- root) rising `len` up the frame's Y, its slope facing +X and its flat back -X, the point on the back
-- edge; seen along the frame's Z it is a right triangle (a thorn leaning back from its slope).
function Hallow.shard(ctx: Ctx, name: string, at: CFrame, len: number, w: number, o: ShapeOpts?): BasePart
	local opts: ShapeOpts = o or {}
	local sink = opts.sink or w * 0.25
	local depth = opts.depth or w * 0.6
	local paint, finish = shapeLook(opts)
	local cf = at
		* CFrame.new(0, (len - sink) / 2, 0)
		* CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.yAxis, -Vector3.xAxis)
	return Kit.wedge(ctx, name, paint, cf, Vector3.new(depth, len + sink, w), finish)
end

-- The point on the face of the box or stepped mass (host, size) at `q` (shares of the half size;
-- its largest component picks the face), clamped onto the face region that is really there less
-- `margin`, with the outward normal and the face frame (Kit.face: Y = normal).
function Hallow.onFace(
	host: CFrame,
	size: Vector3,
	q: Vector3,
	bevel: number?,
	margin: number?
): (Vector3, Vector3, CFrame)
	local p, n, frame = Kit.face(host, size, q * size / 2, bevel, margin)
	return p, n, frame
end

-- A crystal growing out of the face of the host at `q`, along the face normal plus `lean`. On the
-- centre line (q.X = 0, and lean.X = 0) it takes a gable tip facing forwards; off it a chisel whose
-- slope faces away from the centre line (call it inside Kit.pair / Kit.sides with q.X mirrored).
function Hallow.grow(
	ctx: Ctx,
	name: string,
	host: CFrame,
	size: Vector3,
	q: Vector3,
	len: number,
	w: number,
	o: GrowOpts?
): { BasePart }
	local opts: GrowOpts = o or {}
	local p, n = Hallow.onFace(host, size, q, opts.bevel, w * 0.5)
	local dir = (n + (opts.lean or Vector3.zero)).Unit
	local centre = math.abs(p.X) < 1e-4
	local face = opts.face
	if not face then
		face = if centre then Vector3.xAxis else Vector3.new(if p.X < 0 then -1 else 1, 0, 0)
	end
	local at = Hallow.frame(p, dir, face)
	local shape: ShapeOpts = {
		glow = opts.glow,
		paint = opts.paint,
		finish = opts.finish,
		depth = opts.depth,
		sink = opts.sink,
	}
	if opts.form == "blade" then
		return Hallow.blade(ctx, name, at, len, w, shape)
	elseif opts.form == "shard" then
		return { Hallow.shard(ctx, name, at, len, w, shape) }
	end
	return Hallow.crystal(ctx, name, at, len, w, {
		tip = opts.tip or (if centre then "gable" else "chisel"),
		glow = opts.glow,
		paint = opts.paint,
		tipPaint = opts.tipPaint,
		finish = opts.finish,
		tipShare = opts.tipShare,
		sink = opts.sink,
		depth = opts.depth,
	})
end

-- A thin gold vein lying on one face of the host: a flat bar between each two neighbouring points
-- (shares of the half size, all on the same face), half its thickness proud of the face (`lift`
-- moves it further out: on a thin host such as an inner-ear plate, a centred bar's back face would
-- lie level with the plate's own back). Joints overlap; Kit.add lifts the later bar a step where two
-- would lie level.
function Hallow.vein(
	ctx: Ctx,
	name: string,
	host: CFrame,
	size: Vector3,
	pts: { Vector3 },
	w: number?,
	o: VeinOpts?
): { BasePart }
	local opts: VeinOpts = o or {}
	local width = w or 0.1
	local lift = opts.lift or 0
	local out = {}
	local prev: Vector3?, normal: Vector3? = nil, nil
	for _, q in pts do
		local p, n = Hallow.onFace(host, size, q, opts.bevel, width * 0.5)
		p += n * lift
		if prev and normal then
			table.insert(
				out,
				Kit.plate(
					ctx,
					name,
					opts.paint or Hallow.C.vein,
					prev,
					p,
					normal,
					width,
					opts.thick or 0.08,
					opts.finish or "shiny"
				)
			)
		end
		prev, normal = p, n
	end
	return out
end

-- A flat gem lying on a face frame (Y = the outward normal, as Kit.face and Kit.onSurf give): a gold
-- square `d` across turned 45 degrees about the normal, and a glowing gem half its size standing a
-- step proud of it (`glowFinish` "shiny": a gem that does not glow, which at phone size never reads
-- as a third eye). Centred on the centre line it is symmetric.
function Hallow.gem(ctx: Ctx, name: string, at: CFrame, d: number, o: GemOpts?): { BasePart }
	local opts: GemOpts = o or {}
	local t = opts.thick or 0.1
	local turn = CFrame.Angles(0, math.rad(45), 0)
	local out = {}
	table.insert(
		out,
		Kit.box(
			ctx,
			name,
			opts.paint or Hallow.C.vein,
			at * CFrame.new(0, t * 0.25, 0) * turn,
			Vector3.new(d, t, d),
			opts.finish or "shiny"
		)
	)
	if opts.glow ~= false then
		local g = Vector3.new(d * 0.5, t + 0.1, d * 0.5)
		table.insert(
			out,
			Kit.box(
				ctx,
				name .. "Glow",
				opts.glowPaint or Hallow.C.glow,
				at * CFrame.new(0, t * 0.25, 0) * turn,
				g,
				opts.glowFinish or "neon"
			)
		)
	end
	return out
end

-- A crystal leaf (or a loose glowing chip): a cube `d` across centred on `at`, turned 45 degrees
-- about at's Z, so it shows as a diamond looking along Z; neon unless `finish` says otherwise (a
-- crown of neon leaves washes into one white cloud: glow only the tips). A cube turned either way
-- is the same, so leaves in a Kit.pair mirror exactly.
function Hallow.leaf(ctx: Ctx, name: string, at: CFrame, d: number, paint: Paint?, finish: string?): BasePart
	return Kit.box(
		ctx,
		name,
		paint or Hallow.C.glow,
		at * CFrame.Angles(0, 0, math.rad(45)),
		Vector3.one * d,
		finish or "neon"
	)
end

return Hallow
