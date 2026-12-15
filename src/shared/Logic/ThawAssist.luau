--!strict
-- ThawAssistance (rev 66, rev 69; Config/Trace, docs/notes/TRACE-REWORK.md): the trace stats a player
-- brings to a block and what they do to its layout. Pure; the server (Systems/Ice, at the start of a
-- reservation) and the client (BeamController, from its Sync snapshot) compute the same thing, so both
-- melt the same lines.
--
-- * LineWidth       - the line width multiplier (stat "lineWidth", EconomyLogic.lineWidth: Beam Width,
--                     Wide Beam, pet synergies and skills); it sets the seconds a spot needs, not here
-- * RequiredPaths   - stat "requiredPaths" (base 0): computed and sent, but it removes no seam (below)
-- * PathComplexity  - 1 = the seams as generated; lower straightens them (stat "pathComplexity")
-- * InitialProgress - share of every seam melted when a reservation starts ("initialProgress")
-- * The power ratio P = heater heat / needed heat (rev 69, `forBlock`): from Trace.EASE_FROM the ice
--   gets easier (less dwell per spot, straighter), fully at EASE_FULL; it melts nothing ahead of the beam.
--
-- No assistance removes a layer or a seam (owner rev 69 P0: twice the lines "IN ALL CASES", no rule,
-- assists included, may undo the doubling; Studio QA 2026-12-04: a tier 12 heater turned an Uncommon
-- Small block's 4 seams into 1). The ease's speed-up is dwell time: IceLogic.thaw cuts the seconds per
-- spot by EASE_DWELL and EASE_LENGTH x ease (EASE_LENGTH was a head start on every line until the owner
-- saw lines appear half-thawed, 2026-12-04).
--
-- Every stat goes through Logic/StatLogic and Config/Modifiers, so an ability, talent, huddle or piece of
-- gear adds a Modifiers entry (or a StatLogic `extra` entry) and nothing here changes. The weak-ice
-- branch (Trace.WEAK_ICE) is built and off.

local Trace = require(script.Parent.Parent.Config.Trace)
local Modifiers = require(script.Parent.Parent.Config.Modifiers)
local StatLogic = require(script.Parent.StatLogic)
local SeamGeom = require(script.Parent.SeamGeom)

local SeamShapes = require(script.Parent.SeamShapes)
export type Seam = SeamShapes.Seam -- spec rev 161: `shape` on a closed shape seam

export type Assist = {
	paths: number, -- seams to remove from every layer (>= 0)
	maxPaths: number, -- at most this many seams per layer (math.huge: no limit)
	layers: number, -- at most this many layers (math.huge: no limit)
	complexity: number, -- PathComplexity, COMPLEXITY_MIN..1
	initial: number, -- InitialProgress, 0..INITIAL_CAP
	ease: number, -- the power-ratio ease applied (0..1; `forBlock`)
	instant: boolean, -- weak ice that cracks at once (only with Trace.WEAK_ICE on, mode "instant")
}

local ThawAssist = {}

-- The player's assistance from their stat flags (Perks; `extra` for entries that do not live in
-- Config/Modifiers, such as pet bonuses).
function ThawAssist.player(flags: StatLogic.Flags?, extra: { Modifiers.Modifier }?): Assist
	local removed = -StatLogic.compute("requiredPaths", 0, flags, extra)
	return {
		paths = math.max(0, math.floor(removed + 1e-9)),
		maxPaths = math.huge,
		layers = math.huge,
		complexity = StatLogic.compute("pathComplexity", 1, flags, extra),
		initial = StatLogic.compute("initialProgress", 0, flags, extra),
		ease = 0,
		instant = false,
	}
end

-- The power-ratio ease (rev 69): 0 below EASE_FROM (a fair fight), 1 at EASE_FULL and above, log-scaled.
-- It shortens the dwell (IceLogic.thaw), straightens and pre-melts; it never removes lines.
function ThawAssist.ease(need: number, heat: number): number
	if need <= 0 or heat <= 0 then
		return 0
	end
	local p = heat / need
	if p <= Trace.EASE_FROM then
		return 0
	end
	return math.clamp(math.log(p / Trace.EASE_FROM) / math.log(Trace.EASE_FULL / Trace.EASE_FROM), 0, 1)
end

-- The assistance on one block: the player's, eased by the power ratio (less dwell, straighter, part
-- melted; the stronger of the player's own stat and the ease wins), and weak ice (off:
-- Trace.WEAK_ICE.enabled is false).
function ThawAssist.forBlock(assist: Assist, need: number, heat: number): Assist
	local out = table.clone(assist)
	local e = ThawAssist.ease(need, heat)
	if e > 0 then
		out.ease = e -- IceLogic.thaw cuts the dwell by it
		out.complexity = math.min(out.complexity, 1 - (1 - Trace.EASE_COMPLEXITY) * e)
		-- no head start: every line starts whole, the ease is dwell only (owner 2026-12-04: "some lines
		-- appear already half-thawed"; Config/Trace EASE_LENGTH)
	end
	local weak = Trace.WEAK_ICE
	if weak.enabled and need > 0 and heat >= need * weak.heatRatio then
		if weak.mode == "instant" then
			out.instant = true
		else
			out.complexity = math.min(out.complexity, weak.complexity)
			out.maxPaths = math.min(out.maxPaths, weak.paths)
		end
	end
	return out
end

-- The player's stats for the Sync snapshot (`trace`), and back on the client (finite numbers only).
function ThawAssist.snapshot(assist: Assist): { paths: number, complexity: number, initial: number }
	return { paths = assist.paths, complexity = assist.complexity, initial = assist.initial }
end

function ThawAssist.fromSnapshot(snap: any): Assist
	local function num(v: any, default: number): number
		return if type(v) == "number" and v == v and math.abs(v) ~= math.huge then v else default
	end
	local t = if type(snap) == "table" then snap else {}
	return {
		paths = math.max(0, math.floor(num(t.paths, 0))),
		maxPaths = math.huge,
		layers = math.huge,
		complexity = math.clamp(num(t.complexity, 1), Trace.COMPLEXITY_MIN, 1),
		initial = math.clamp(num(t.initial, 0), 0, Trace.INITIAL_CAP),
		ease = 0,
		instant = false,
	}
end

-- No change to the layout or the start.
function ThawAssist.isDefault(assist: Assist): boolean
	return assist.paths <= 0
		and assist.maxPaths == math.huge
		and assist.layers == math.huge
		and assist.complexity >= 1
		and assist.initial <= 0
		and assist.ease <= 0
		and not assist.instant
end

local function build(points: { Vector2 }): Seam
	local cum = { 0 }
	local total = 0
	for i = 2, #points do
		local dx, dy = points[i].X - points[i - 1].X, points[i].Y - points[i - 1].Y
		total += math.sqrt(dx * dx + dy * dy)
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

-- Douglas-Peucker: the points of `pts[i..j]` that stay within `eps` of the simplified line (ends kept).
local function simplify(pts: { Vector2 }, i: number, j: number, eps: number, keep: { boolean })
	if j <= i + 1 then
		return
	end
	local a, b = pts[i], pts[j]
	local abx, aby = b.X - a.X, b.Y - a.Y
	local len = math.sqrt(abx * abx + aby * aby)
	local worst, at = -1, i
	for k = i + 1, j - 1 do
		local p = pts[k]
		local d = if len > 1e-9
			then math.abs(abx * (p.Y - a.Y) - aby * (p.X - a.X)) / len
			else math.sqrt((p.X - a.X) ^ 2 + (p.Y - a.Y) ^ 2)
		if d > worst then
			worst, at = d, k
		end
	end
	if worst > eps then
		keep[at] = true
		simplify(pts, i, at, eps, keep)
		simplify(pts, at, j, eps, keep)
	end
end

-- The layout rules straightening keeps when the caller passes none (IceLogic.seamRules gives a zone's):
-- the gaps in face units.
ThawAssist.RULES = {
	kx = 1,
	ky = 1,
	gap = Trace.SEAM_GAP,
	selfArc = Trace.SEAM_SELF_ARC,
	nearShare = Trace.SEAM_NEAR,
	turnCos = Trace.SEAM_TURN_COS,
	shapeTurnCos = Trace.SHAPE_TURN_COS, -- spec rev 161: a star's tip
	half = 2,
} :: SeamGeom.Rules

-- A seam with its bends straightened: points within (1 - complexity) x SIMPLIFY face units of the
-- line between their neighbours are dropped. Its ends stay. One seam alone: a layer is straightened
-- with `layer` (rev 115: no straightened line crosses or runs onto another).
function ThawAssist.simplifySeam(seam: Seam, complexity: number): Seam
	local eps = (1 - math.clamp(complexity, Trace.COMPLEXITY_MIN, 1)) * Trace.SIMPLIFY
	local n = #seam.points
	-- spec rev 161: a closed shape is never straightened (SeamGeom.simplifyLayer)
	if eps <= 0 or n <= 2 or SeamGeom.closed(seam.points) then
		return seam
	end
	local keep = table.create(n, false)
	keep[1], keep[n] = true, true
	simplify(seam.points, 1, n, eps, keep)
	local out = {}
	for k = 1, n do
		if keep[k] then
			table.insert(out, seam.points[k])
		end
	end
	return build(out)
end

-- One layer's seams straightened by `complexity` (rev 115, SeamGeom.simplifyLayer): each seam's bends
-- within (1 - complexity) x SIMPLIFY face units go, while no straightened piece breaks the layout rules
-- (`rules`: the zone's, IceLogic.seamRules; else ThawAssist.RULES), so straightening never makes a line
-- cross or run onto another or itself. A seam left unchanged is the same table.
function ThawAssist.layer(seams: { Seam }, complexity: number, rules: SeamGeom.Rules?): { Seam }
	local eps = (1 - math.clamp(complexity, Trace.COMPLEXITY_MIN, 1)) * Trace.SIMPLIFY
	if eps <= 0 then
		return seams
	end
	local pts = table.create(#seams)
	for i, seam in seams do
		pts[i] = seam.points
	end
	local out = table.create(#seams)
	for i, p in SeamGeom.simplifyLayer(pts, eps, rules or ThawAssist.RULES) do
		out[i] = if #p == #seams[i].points then seams[i] else build(p)
	end
	return out
end

-- The layers a block is traced with under `assist`, and the share of every seam melted at the start.
-- Every layer and every seam of the layout stays (owner rev 69 P0: no rule, assists included, undoes
-- the doubling of the lines); PathComplexity straightens them (`layer`, under the zone's `rules`).
-- RequiredPaths, the weak-ice `paths` and `layers` limits and the power-ratio ease remove nothing here.
function ThawAssist.apply(layout: { { Seam } }, assist: Assist, rules: SeamGeom.Rules?): ({ { Seam } }, number)
	local initial = math.clamp(assist.initial, 0, Trace.INITIAL_CAP)
	if assist.complexity >= 1 then
		return layout, initial
	end
	local out = {}
	for li, seams in layout do
		out[li] = ThawAssist.layer(seams, assist.complexity, rules)
	end
	return out, initial
end

-- The layers the server traces (its `traceSync` counts and complexity): the first counts[k] seams of
-- each layer k, straightened by `complexity` under `rules` (as `apply`). The client rebuilds with this
-- when its own assistance (snapshot, heat) differs from the server's at the reservation.
function ThawAssist.select(
	layout: { { Seam } },
	counts: { number },
	complexity: number,
	rules: SeamGeom.Rules?
): { { Seam } }
	local out = {}
	for li, n in counts do
		local seams = layout[li]
		if not seams then
			break
		end
		local layer = {}
		for i = 1, math.min(n, #seams) do
			layer[i] = seams[i]
		end
		out[li] = if complexity < 1 then ThawAssist.layer(layer, complexity, rules) else layer
	end
	return out
end

-- Seams per layer (the counts `select` takes).
function ThawAssist.counts(layers: { { Seam } }): { number }
	local out = table.create(#layers, 0)
	for li, layer in layers do
		out[li] = #layer
	end
	return out
end

return ThawAssist
