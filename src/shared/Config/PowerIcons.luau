--!strict
-- The three power mode icons (GAME_SPEC §8 Overheat and power, R43; spec rev 157, owner 2026-12-09:
-- Normal and Overdrive looked "stupidly the same", Overdrive's three white speed lines were crap). The
-- modes are told apart by shape, not by size alone:
-- * Low: a low, wide, pale flame bed with three short pointed tongues and an orange core.
-- * Normal: the HUD's Heat flame shape (UI/Kit.icons.Heat) in yellow-orange, tall, with two small licks
--   at its foot.
-- * Overdrive: the widest and tallest: three tall pointed deep-red tongues leaning forward, an orange-red
--   body and a large pale-yellow lightning bolt across it.
-- Review round 3 (independent visual review): every tip is pointed (a sharp outline point, `tipPoint`).
-- No ready-made icon family fits (spec rev 157, docs/ASSET_LOG.md "Power mode icons"), so they are drawn
-- like every other HUD icon: rounded boxes in the icon box. Pure data, no Instances and no requires:
-- Controllers/PowerController draws them through UI/Kit.drawParts, tests/Power.spec checks them and the
-- offline preview renders the same parts.
--
-- A part is a box in Scale units of the square icon box: centre (cx, cy), size (w, h), `rot` degrees
-- clockwise, a corner radius `radius` as a share of the shorter side (0.5: round), painted `color`
-- (hex) at layer `z` (a higher z draws on top). Every shape has a dark outline: each of its boxes grown
-- by OUTLINE on every side, under all its fills, so the icons read on the blue plate, on the orange lit
-- plate of the current mode and over the ice.

export type Part = {
	cx: number,
	cy: number,
	w: number,
	h: number,
	rot: number,
	radius: number,
	color: string,
	z: number,
}

local PowerIcons = {}

PowerIcons.BOX = 1 -- the icon box as a share of the button (the glyphs keep 6 px clear of its edge)
PowerIcons.OUTLINE = 0.045 -- outline width (share of the icon box: 2.5 px at 56 px)
PowerIcons.OUTLINE_COLOR = "#0E121B" -- Theme.palette.stroke

-- Layers: flame outlines (and tip points), side tongues and bed, body, core, then the bolt's outline and
-- fill.
local Z_OUT, Z_SIDE, Z_BODY, Z_CORE, Z_BOLT_OUT, Z_BOLT = 2, 3, 4, 5, 6, 7

-- Review rounds 3 and 4 (spec rev 157): Normal a lighter yellow-orange so it stands off the orange lit
-- plate, Overdrive an orange-red body in deep-red tongues so it reads as fire, Low pale yellow (cream
-- peaks read as snowy mountains on the blue plate) with a deeper orange core.
local COLORS = {
	lowBody = "#FFE68A",
	lowCore = "#FFA53A",
	heat = "#FFBF3A", -- yellow-orange: lighter than the orange lit plate (Theme.palette.buttonWarm)
	heatSide = "#FF8A2B", -- Theme.palette.heat
	heatCore = "#FFF0A8",
	odBody = "#FF5A24",
	odSide = "#D4301C",
	bolt = "#FFE45C",
}
PowerIcons.COLORS = COLORS

-- The sharp tip of a tongue: a small square of the outline colour turned like the tip, its corner
-- OUTLINE * sqrt 2 past the fill's tip (where the outline's edges meet), so the outline keeps the point
-- that its rounded corner would blunt (review round 3: rounded tips read as a cloud).
local function tipPoint(outl: { Part }, tx: number, ty: number, lean: number)
	local a = math.rad(lean)
	local e = 1.6 * PowerIcons.OUTLINE
	local k = PowerIcons.OUTLINE * math.sqrt(2) - e * math.sqrt(2) / 2
	table.insert(outl, {
		cx = tx + k * math.sin(a),
		cy = ty - k * math.cos(a),
		w = e,
		h = e,
		rot = 45 + lean,
		radius = 0.05,
		color = PowerIcons.OUTLINE_COLOR,
		z = Z_OUT,
	})
end

-- A tongue of flame: a circle of radius r centred (cx, cy) and a turned square of side r with one corner
-- on the circle's centre, so its sides meet the circle at tangents (no shoulders; Kit.icons.Heat); the
-- tip leans `lean` degrees clockwise from straight up. With `outl`, the tip gets its sharp outline point.
local function tongue(
	out: { Part },
	cx: number,
	cy: number,
	r: number,
	lean: number,
	color: string,
	z: number,
	outl: { Part }?
)
	local a = math.rad(lean)
	local d = r * math.sqrt(2) / 2
	table.insert(out, { cx = cx, cy = cy, w = 2 * r, h = 2 * r, rot = 0, radius = 0.5, color = color, z = z })
	table.insert(out, {
		cx = cx + d * math.sin(a),
		cy = cy - d * math.cos(a),
		w = r,
		h = r,
		rot = 45 + lean,
		radius = 0.06,
		color = color,
		z = z,
	})
	if outl then
		tipPoint(outl, cx + 2 * d * math.sin(a), cy - 2 * d * math.cos(a), lean)
	end
end

-- A tall tongue: a capsule from a foot circle (bx, by, radius r) up its lean axis by `len`, ending in a
-- tongue's tip.
local function flick(
	out: { Part },
	outl: { Part },
	bx: number,
	by: number,
	r: number,
	len: number,
	lean: number,
	color: string,
	z: number
)
	local sx, sy = math.sin(math.rad(lean)), -math.cos(math.rad(lean))
	table.insert(out, {
		cx = bx + sx * len / 2,
		cy = by + sy * len / 2,
		w = 2 * r,
		h = 2 * r + len,
		rot = lean,
		radius = 0.5,
		color = color,
		z = z,
	})
	tongue(out, bx + sx * len, by + sy * len, r, lean, color, z, outl)
end

-- A round-ended bed under the tongues.
local function bed(out: { Part }, cx: number, cy: number, w: number, h: number, color: string)
	table.insert(out, { cx = cx, cy = cy, w = w, h = h, rot = 0, radius = 0.5, color = color, z = Z_SIDE })
end

-- The outline of `fills`: every box grown by OUTLINE on each side, at layer z.
local function outline(out: { Part }, fills: { Part }, z: number)
	local o = PowerIcons.OUTLINE
	for _, p in fills do
		local w, h = p.w + 2 * o, p.h + 2 * o
		-- keep a box's rounding as wide as the fill's plus the outline
		local short, grown = math.min(p.w, p.h), math.min(w, h)
		local radius = if p.radius >= 0.5 then 0.5 else math.min(0.5, (p.radius * short + o) / grown)
		table.insert(out, {
			cx = p.cx,
			cy = p.cy,
			w = w,
			h = h,
			rot = p.rot,
			radius = radius,
			color = PowerIcons.OUTLINE_COLOR,
			z = z,
		})
	end
end

-- The icon's parts, lowest layer first: the outline of `fills`, the tip points, then the fills (each
-- shape adds its fills in layer order).
local function assemble(fills: { Part }, tips: { Part }): { Part }
	local out: { Part } = {}
	outline(out, fills, Z_OUT)
	for _, p in tips do
		table.insert(out, p)
	end
	for _, p in fills do
		table.insert(out, p)
	end
	return out
end

local function low(): { Part }
	-- a low, wide flame bed with three short pointed tongues of uneven height, all leaning one way (review
	-- round 2: a single pale teardrop read as a melt drop; round 3: three round-topped tongues read as a
	-- cloud; round 4: upright cream peaks read as snowy mountains), and an orange core; the lowest glyph
	local fills: { Part }, tips: { Part } = {}, {}
	bed(fills, 0.5, 0.745, 0.52, 0.16, COLORS.lowBody)
	tongue(fills, 0.31, 0.7, 0.095, 12, COLORS.lowBody, Z_SIDE, tips)
	tongue(fills, 0.68, 0.69, 0.11, 18, COLORS.lowBody, Z_SIDE, tips)
	tongue(fills, 0.49, 0.655, 0.13, 14, COLORS.lowBody, Z_BODY, tips)
	tongue(fills, 0.495, 0.73, 0.095, 12, COLORS.lowCore, Z_CORE)
	return assemble(fills, tips)
end

local function normal(): { Part }
	-- the HUD's Heat flame, tall, with two small licks at its foot, in yellow-orange (review round 3)
	local fills: { Part }, tips: { Part } = {}, {}
	tongue(fills, 0.37, 0.72, 0.09, -26, COLORS.heatSide, Z_SIDE, tips)
	tongue(fills, 0.63, 0.715, 0.095, 26, COLORS.heatSide, Z_SIDE, tips)
	tongue(fills, 0.5, 0.6, 0.22, 8, COLORS.heat, Z_BODY, tips)
	tongue(fills, 0.5, 0.7, 0.105, 6, COLORS.heatCore, Z_CORE)
	return assemble(fills, tips)
end

-- The bolt: a zigzag of three bars, the legs leaning like "/", the middle bar ending at the legs (a
-- longer one read as a "4"), a rounded lower tip; about half the flame's height (review round 2), its
-- corners sharper (round 3), 10 % smaller so more of the fire shows round it (round 4).
local function bolt(out: { Part })
	local fills: { Part } = {
		{ cx = 0.528, cy = 0.492, w = 0.126, h = 0.216, rot = 22, radius = 0.15, color = COLORS.bolt, z = Z_BOLT },
		{ cx = 0.51, cy = 0.596, w = 0.198, h = 0.108, rot = -10, radius = 0.15, color = COLORS.bolt, z = Z_BOLT },
		{ cx = 0.492, cy = 0.708, w = 0.108, h = 0.234, rot = 22, radius = 0.5, color = COLORS.bolt, z = Z_BOLT },
	}
	outline(out, fills, Z_BOLT_OUT)
	for _, p in fills do
		table.insert(out, p)
	end
end

local function overdrive(): { Part }
	-- a wide, tall fire (review round 3: the round teardrop body read as a red leaf or shield): three tall
	-- pointed tongues of uneven height leaning forward, deep red, over a bed, an orange-red body in front
	-- of them, and the large bolt
	local fills: { Part }, tips: { Part } = {}, {}
	bed(fills, 0.5, 0.755, 0.6, 0.18, COLORS.odSide)
	flick(fills, tips, 0.28, 0.7, 0.095, 0.18, 14, COLORS.odSide, Z_SIDE)
	flick(fills, tips, 0.47, 0.64, 0.11, 0.27, 16, COLORS.odSide, Z_SIDE)
	flick(fills, tips, 0.71, 0.7, 0.09, 0.12, 22, COLORS.odSide, Z_SIDE)
	tongue(fills, 0.48, 0.64, 0.2, 10, COLORS.odBody, Z_BODY, tips)
	local out = assemble(fills, tips)
	bolt(out)
	return out
end

local ICONS: { [string]: { Part } } = {
	low = low(),
	normal = normal(),
	overdrive = overdrive(),
}

-- The parts of a mode's icon (Logic/PowerLogic ids "low" | "normal" | "overdrive"), lowest layer first;
-- an unknown id gives Normal's.
function PowerIcons.parts(mode: string): { Part }
	return ICONS[mode] or ICONS.normal
end

return PowerIcons
