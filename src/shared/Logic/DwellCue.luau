--!strict
-- Where the thaw dwell cue sits on screen (owner 2026-12-04: "holding the beam is not intuitive, add a
-- small concise progress bar"). Pure; BeamController draws it, tests/DwellCue.spec checks it.
--
-- Studio full-matrix QA 2026-12-05 (P1): the bar was an AlwaysOnTop BillboardGui and never appeared in
-- any screen or video capture, although its state toggled and filled 0-100 %; a control AlwaysOnTop
-- billboard was missing from the captures too. It is now a ScreenGui frame placed every frame from the
-- contact point's Camera:WorldToViewportPoint (full-screen px, ScreenInsets None): the same 44 x 7 px
-- rounded bar, no text, GAP px above the ember (below it when the HUD band or the safe area leaves no
-- room above), clamped inside the safe area, hidden while the point is behind the camera.
--
-- Codex audit 2026-12-05b C5: on a phone with a cutout along one side the bar drifted sideways from the
-- ember. Camera:WorldToViewportPoint measures from the device safe area's top-left (Camera.ViewportSize
-- "does not include any device notches or screen cutouts", Creator Docs), while the bar's host fills
-- the full screen (ScreenInsets None). `placeIn` puts the projection, the safe area and the HUD band in
-- the host's own space (full-screen px) before placing the bar.

local DwellCue = {}

DwellCue.SIZE = Vector2.new(44, 7) -- px: wide enough to read at a glance on a phone, thin over the line
-- px between the ember's edge and the bar (the owner's 12 px gap rule, docs/LESSONS.md "UI gap")
DwellCue.GAP = 12
DwellCue.EDGE = 8 -- px kept from the safe area's edges and from the HUD band

-- A screen rectangle in full-screen (viewport) px.
export type Rect = { x0: number, y0: number, x1: number, y1: number }

-- The bar's centre (viewport px) for a contact at `point` (Camera:WorldToViewportPoint: x, y in px, z
-- the depth in studs), an ember `ember` px in radius, inside `safe`, never above `top` (the HUD band's
-- bottom, viewport px; nil: the safe area's top). nil while the point is behind the camera.
function DwellCue.place(point: Vector3, ember: number, safe: Rect, top: number?): Vector2?
	if point.Z <= 0 or point.X ~= point.X or point.Y ~= point.Y then
		return nil
	end
	local w, h = DwellCue.SIZE.X, DwellCue.SIZE.Y
	local r = math.max(ember, 0)
	local lo = math.max(safe.y0, top or safe.y0) + DwellCue.EDGE + h / 2
	local hi = math.max(lo, safe.y1 - DwellCue.EDGE - h / 2)
	local y = point.Y - r - DwellCue.GAP - h / 2
	if y < lo then
		-- no room above the ember: below it, the same gap away
		y = point.Y + r + DwellCue.GAP + h / 2
	end
	local left = safe.x0 + DwellCue.EDGE + w / 2
	local right = math.max(left, safe.x1 - DwellCue.EDGE - w / 2)
	return Vector2.new(math.clamp(point.X, left, right), math.clamp(y, lo, hi))
end

-- The GUI frames the placement reads (AbsolutePosition / AbsoluteSize, GUI px): `full` a frame at the
-- full screen's top-left (the bar's host, ScreenInsets None), `view` one at the device safe area's
-- top-left (ScreenInsets DeviceSafeInsets: where viewport points are measured from), `safePos` /
-- `safeSize` the CoreUISafeInsets area, `band` the HUD band's bottom (GUI px; 0: none).
export type Frames = { full: Vector2, view: Vector2, safePos: Vector2, safeSize: Vector2, band: number }

-- The bar's centre in its full-screen host (offset px) for a contact at viewport point `point`
-- (Camera:WorldToViewportPoint), an ember `ember` px in radius: every input in the host's space first.
function DwellCue.placeIn(point: Vector3, ember: number, fr: Frames): Vector2?
	local o = fr.view - fr.full -- the viewport's origin in full-screen px
	local sp = fr.safePos - fr.full
	return DwellCue.place(
		Vector3.new(point.X + o.X, point.Y + o.Y, point.Z),
		ember,
		{ x0 = sp.X, y0 = sp.Y, x1 = sp.X + fr.safeSize.X, y1 = sp.Y + fr.safeSize.Y },
		if fr.band > 0 then fr.band - fr.full.Y else nil
	)
end

-- The ember's radius on screen (px) for a ball of `radius` studs at `depth` studs, on a view
-- `height` px tall with a vertical field of view `fovY` (degrees).
function DwellCue.radiusPx(radius: number, depth: number, height: number, fovY: number): number
	if depth <= 0 then
		return 0
	end
	return radius * height / (2 * math.tan(math.rad(fovY) / 2) * depth)
end

return DwellCue
