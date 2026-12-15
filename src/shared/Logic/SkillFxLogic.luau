--!strict
-- Follower skill visuals, the pure part (GAME_SPEC §8 "Skill visuals", R38; SKL-01-AC7). The
-- controllers (Controllers/SkillFxController, the net disc in Controllers/CatchController) only draw
-- what this module decides, so tests/SkillFx.spec pins colours, timing, sizes and placement offline.
--
-- Studio QA 2026-12-05 (petmeta-qa, owner: abilities should feel real and noticeable):
-- * Keen nose: the white outline vanished on light ice and snow. Now a pink (KEEN_COLOR, chosen by
--   colour distance from every zone's ice, every rarity colour and the Hearth glow) outline and faint
--   tint pulse slowly (KEEN_PERIOD, never a strobe). Hidden during the player's own Thaw focus (the
--   face stays clean). Low effects: steady.
-- * Hearth: the ring was sized from the pet (5 studs) and hid the real reach. The reach is drawn as a
--   faint ground ring at EconomyData.skills.hearth.radius (20 studs) round the owner; the small warm
--   glow under the follower stays as the source.
-- * Wide net: a thin rim on the net disc's edge while the skill counts (no text).
-- None of them shows text.
--
-- Iteration 3 (2026-12-05, petmeta-final on main b4a90be, 667 x 375 phone; the last of the three
-- refinement rounds, so the approach changed instead of the numbers):
-- * Keen nose: the world-space column (re-check round: widened with distance, cut under the HUD band)
--   drew 0 px at the default camera pitch (-15 deg puts the horizon at the Coins pill), so iteration 3
--   replaced it with a screen-space map pin. Spec rev 87 (owner 2026-12-05, on a phone screenshot of
--   the pin: "What is this thing? Remove it."): the pin is gone. Spec rev 89 (owner, the same day:
--   "let it be above the block, just don't stuff it into the UI"): a small blocky 3D arrow of parts
--   over the block (`keenMarkerFrame`), never a GUI; the pulsing outline and faint tint stay.
-- * Keen nose after Thaw focus: the mark came back 0.6-2 s after leaving focus (the 1 s re-check).
--   `keenFrame` re-resolves on the first frame the focus or the target changes.
-- * Sure-foot: the blue puff was not visible in two walking screenshots on Pine snow (it rose at the
--   feet, under the character, for 0.5 s). Now footprints: a navy-rimmed frost print under each
--   footstep (PRINT_RIM round PRINT_CORE, so one of the two tones stands >= 3:1 off any ground), left
--   behind for PRINT_LIFE s, from a fixed pool of PRINT_CAP prints (`newPrintPool`, `takePrint`), and
--   a small two-ring burst on landing from a jump. Low effects keep the prints (static, no fade) and
--   drop the burst.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EconomyData = require(ReplicatedStorage.Shared.Config.EconomyData) :: any
local FeedbackLogic = require(ReplicatedStorage.Shared.Logic.FeedbackLogic)

local SkillFxLogic = {}

local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function finite(n: number): boolean
	return n == n and math.abs(n) ~= math.huge
end

-- Keen nose: the outline and its pulse ------------------------------------------------------------------

SkillFxLogic.KEEN_COLOR = Color3.fromHex("#FF00A0")
SkillFxLogic.KEEN_PERIOD = 2 -- seconds per pulse (0.5 Hz: calm; photosensitivity guidance is 3 Hz)
-- outline and fill transparency over a pulse: the outline never fades out, the tint stays faint
SkillFxLogic.KEEN_OUTLINE = { 0, 0.35 }
SkillFxLogic.KEEN_FILL = { 0.62, 0.88 }
SkillFxLogic.KEEN_LOW = { outline = 0.05, fill = 0.75 }

export type KeenLook = { outline: number, fill: number }

-- The mark's look at clock `now`: a slow cosine pulse (1 at the peak); Low effects a steady look.
function SkillFxLogic.keenPulse(now: number, low: boolean): KeenLook
	if low then
		local s = SkillFxLogic.KEEN_LOW
		return { outline = s.outline, fill = s.fill }
	end
	local k = 0.5 + 0.5 * math.cos(now * 2 * math.pi / SkillFxLogic.KEEN_PERIOD)
	local o, f = SkillFxLogic.KEEN_OUTLINE, SkillFxLogic.KEEN_FILL
	return { outline = lerp(o[2], o[1], k), fill = lerp(f[2], f[1], k) }
end

-- Whether the mark shows: the server named a block (the KeenNose remote) and the player is not in
-- Thaw focus.
function SkillFxLogic.keenShown(senseId: any, focusId: string?): boolean
	return type(senseId) == "string" and senseId ~= "" and focusId == nil
end

-- What the outline's Highlight adorns (closing fix 2026-12-10, B68-1 D2: "the Highlight exists, Enabled,
-- Adornee = the block, but no pink outline or tint is visible"): the block's drawn ice, `visual` (the
-- client's IceVisual model, Controllers/IceController.visualFor), never the server's block part alone.
-- That part is the hitbox, Transparency 1 (Systems/Ice: every client draws the ice around it), and a
-- Highlight draws only what is rendered, so on the hitbox it showed nothing. Until the visual is built
-- (streaming) there is no adornee: the outline waits (nil), unless the part itself is drawn
-- (`transparency` < 1).
function SkillFxLogic.keenAdornee<T>(hitbox: T?, transparency: number, visual: T?): T?
	if visual ~= nil then
		return visual
	end
	if hitbox ~= nil and transparency < 1 then
		return hitbox
	end
	return nil
end

-- When the controller looks the mark up again (the block part, the focus): on the first frame the
-- target or the focus differs from the last frame's, and every KEEN_RETRY s while a named block is
-- not found yet (streaming). Before iteration 3 only that 1 s re-check ran after Thaw focus, so the
-- mark came back 0.6-2 s late.
SkillFxLogic.KEEN_RETRY = 1

export type KeenTracker = { sense: string, focus: string?, wait: number }

function SkillFxLogic.newKeenTracker(): KeenTracker
	return { sense = "", focus = nil, wait = 0 }
end

-- One frame: `sense` the target id ("" none), `focus` BeamController.current(), `dt` the frame time,
-- `found` whether the mark is drawn now. Returns true when the controller should look it up now.
function SkillFxLogic.keenFrame(tr: KeenTracker, sense: string, focus: string?, dt: number, found: boolean): boolean
	local changed = sense ~= tr.sense or focus ~= tr.focus
	tr.sense, tr.focus = sense, focus
	if changed then
		tr.wait = 0
		return true
	end
	if sense ~= "" and focus == nil and not found then
		tr.wait += if finite(dt) and dt > 0 then dt else 0
		if tr.wait >= SkillFxLogic.KEEN_RETRY then
			tr.wait = 0
			return true
		end
	else
		tr.wait = 0
	end
	return false
end

-- Keen nose: the marker over the block (spec rev 89) -----------------------------------------------
-- Owner 2026-12-05, after rev 87 removed the screen pin: "Над блоком хай буде. Просто не треба це в UI
-- UX пхати" (let it be above the block, just don't stuff it into the UI). A small blocky arrow made of
-- parts, in the world over the target block, on the owner's client only: a pink gem (a cube turned 45
-- degrees, point down) under a pink stem, each in front of a plum rim piece a little larger, so a plum
-- band outlines the pink arrow (the pink reads on dark ground and sky, the plum on white snow). It
-- faces the camera, slowly bobs and sways on the outline's 2 s pulse; Low effects: steady. No GUI of
-- any kind. Sizes grow with distance (bands of KEEN_BAND studs, so Size is written only on a band
-- change), never under KEEN_PX px tall on the 667 x 375 phone and never over KEEN_H[2] studs.

SkillFxLogic.KEEN_RIM = Color3.fromHex("#4A0832") -- deep plum
-- The pieces in BulkMoveTo order (the pool: built once, KEEN_PARTS parts, nothing per frame).
SkillFxLogic.KEEN_PIECES = {
	{ name = "KeenGemRim", rim = true },
	{ name = "KeenStemRim", rim = true },
	{ name = "KeenGem", rim = false },
	{ name = "KeenStem", rim = false },
}
SkillFxLogic.KEEN_PARTS = 4
-- The shape as parts of the marker's height: the pink gem point to point, the pink stem's width, the
-- plum band round both, the thickness towards the camera.
SkillFxLogic.KEEN_SHAPE = { gem = 0.6, stem = 0.28, rim = 0.07, thick = 0.34 }
SkillFxLogic.KEEN_PX = 16 -- px: the marker's height on the reference phone, at least (far)
SkillFxLogic.KEEN_REF = { height = 375, fov = 70 } -- the 667 x 375 phone, Roblox's default field of view
SkillFxLogic.KEEN_H = { 2.2, 14 } -- studs: the marker's height up close (never larger) and at most (far)
SkillFxLogic.KEEN_BAND = 5 -- studs of camera distance per size band
SkillFxLogic.KEEN_HYST = 1 -- studs: a band is kept until the distance leaves it by this much
SkillFxLogic.KEEN_GAP = { studs = 0.4, px = 5 } -- under the marker: the larger of the two
SkillFxLogic.KEEN_SETTLE = 15 -- studs past the chip's range over which the marker settles onto the block
SkillFxLogic.KEEN_BOB = 0.12 -- of the marker's height: how far it rises on a pulse (never below its rest)
SkillFxLogic.KEEN_SWAY = 18 -- degrees either side of facing the camera, on the same pulse

-- The marker and shell change bands together. The edge stays fine at close
-- range and is capped before distant small blocks start to fill in.
function SkillFxLogic.keenEdgeWidth(band: number): number
	return math.clamp(band * SkillFxLogic.KEEN_BAND / 600, 0.035, 0.14)
end

-- The block's rarity chip as IceController draws it (a BillboardGui, `px` px tall, its bottom `lift`
-- studs over the block's top, shown within `range` studs of the camera; BillboardGui.MaxDistance).
export type KeenChip = { lift: number, px: number, range: number }

-- Screen px per stud at `depth` studs on a view `height` px tall with a vertical field of view `fovY`
-- (degrees); 0 behind the camera or on an empty view.
function SkillFxLogic.pxPerStud(depth: number, height: number, fovY: number): number
	if not (depth > 0) or not (height > 0) or not (fovY > 0 and fovY < 180) then
		return 0
	end
	return height / (2 * math.tan(math.rad(fovY) / 2) * depth)
end

-- The size band for a camera distance `dist`: the one in use (`prev`) while the distance stays within
-- KEEN_HYST of it, else the band the distance falls in.
function SkillFxLogic.keenBand(prev: number?, dist: number): number
	local b, hyst = SkillFxLogic.KEEN_BAND, SkillFxLogic.KEEN_HYST
	if not finite(dist) or dist < 0 then
		return prev or 0
	end
	if prev and dist >= prev * b - hyst and dist < (prev + 1) * b + hyst then
		return prev
	end
	return math.floor(dist / b)
end

-- The marker's height in studs for a band: KEEN_PX px on the reference phone at the farthest distance
-- the band is kept at, within KEEN_H.
function SkillFxLogic.keenHeight(band: number): number
	local far = (band + 1) * SkillFxLogic.KEEN_BAND + SkillFxLogic.KEEN_HYST
	local ref = SkillFxLogic.KEEN_REF
	local pps = SkillFxLogic.pxPerStud(far, ref.height, ref.fov)
	local h = if pps > 0 then SkillFxLogic.KEEN_PX / pps else SkillFxLogic.KEEN_H[2]
	return math.clamp(h, SkillFxLogic.KEEN_H[1], SkillFxLogic.KEEN_H[2])
end

-- The pieces' sizes and their CFrames relative to the marker's bottom point (its plum tip), +Z towards
-- the camera, for a marker `h` studs tall. Allocated per band change only.
function SkillFxLogic.keenLayout(h: number): ({ Vector3 }, { CFrame })
	local s = SkillFxLogic.KEEN_SHAPE
	local gem, rim, thick = s.gem * h, s.rim * h, s.thick * h
	local side = gem / math.sqrt(2) -- the pink gem's cube
	local rimSide = side + 2 * rim
	local gemY = rim * math.sqrt(2) + gem / 2 -- the gem's centre: the plum tip sits at 0
	local stemTop = h - rim
	local stemW = s.stem * h
	local back = -0.2 * thick -- the plum pieces sit back: their face 0.2 x thick behind the pink face
	local turn = CFrame.Angles(0, 0, math.pi / 4)
	local sizes = {
		Vector3.new(rimSide, rimSide, thick),
		Vector3.new(stemW + 2 * rim, h - gemY, thick),
		Vector3.new(side, side, thick),
		Vector3.new(stemW, stemTop - gemY, thick),
	}
	local offsets = {
		CFrame.new(0, gemY, back) * turn,
		CFrame.new(0, (gemY + h) / 2, back),
		CFrame.new(0, gemY, 0) * turn,
		CFrame.new(0, (gemY + stemTop) / 2, 0),
	}
	return sizes, offsets
end

-- The highest world Y of a block (`cf`, `size`): its top, also when it is turned.
function SkillFxLogic.keenTop(cf: CFrame, size: Vector3): number
	local x, y, z = cf.XVector, cf.YVector, cf.ZVector
	return cf.Y + 0.5 * (math.abs(x.Y) * size.X + math.abs(y.Y) * size.Y + math.abs(z.Y) * size.Z)
end

-- Studs from the block's top to the marker's bottom point at camera distance `dist` on a view `viewH`
-- px tall (field of view `fovY`): a small gap, and while the block's chip shows (`chip`, within its
-- range) also the chip's height (its px at that distance) so the marker sits over the chip. Past the
-- range it settles down to the gap over KEEN_SETTLE studs (no jump when the chip goes).
-- B68 D3 (the phone audit: at 150 studs the arrow sat on the chip's "Common"): the engine judges the
-- chip's MaxDistance from nearer than the camera (round 6 S4: drawn 76 studs from the camera, 60 from
-- Camera.Focus), so `chipDist` (the distance it may be judged from, the nearer of the camera's and the
-- focus's) decides whether the chip shows, while its height on screen still follows `dist`.
function SkillFxLogic.keenLift(dist: number, viewH: number, fovY: number, chip: KeenChip?, chipDist: number?): number
	local g = SkillFxLogic.KEEN_GAP
	local function gapAt(pps: number): number
		return if pps > 0 then math.max(g.studs, g.px / pps) else g.studs
	end
	local pps = SkillFxLogic.pxPerStud(dist, viewH, fovY)
	if not chip or not (pps > 0) or not finite(dist) then
		return gapAt(pps)
	end
	local cd = if chipDist and finite(chipDist) and chipDist >= 0 then math.min(chipDist, dist) else dist
	if cd <= chip.range then
		return chip.lift + chip.px / pps + gapAt(pps)
	end
	local settle = SkillFxLogic.KEEN_SETTLE
	if cd >= chip.range + settle then
		return gapAt(pps)
	end
	-- the chip's height when it went: at the camera distance it had then (`dist` scaled back to the range)
	local edge = SkillFxLogic.pxPerStud(dist * chip.range / cd, viewH, fovY)
	local high = chip.lift + chip.px / edge + gapAt(edge)
	local k = (cd - chip.range) / settle
	return lerp(high, gapAt(pps), k * k * (3 - 2 * k))
end

-- The marker's per-frame state. `cframes` is the one table BulkMoveTo reads every frame; `sizes` and
-- `offsets` change with the band only; `resizes` counts those changes (Size writes).
export type KeenMarker = {
	band: number?,
	height: number,
	sizes: { Vector3 },
	offsets: { CFrame },
	cframes: { CFrame },
	resizes: number,
}

function SkillFxLogic.newKeenMarker(): KeenMarker
	local n = #SkillFxLogic.KEEN_PIECES
	return {
		band = nil,
		height = 0,
		sizes = {},
		offsets = {},
		cframes = table.create(n, CFrame.identity),
		resizes = 0,
	}
end

-- One frame of the marker over a block (`blockCf`, `blockSize`) seen from camera `cam` (a view `viewH`
-- px tall, field of view `fovY`) at clock `now`; `chip` the block's chip, `low` Low effects. Fills
-- `st.cframes`; returns true when the band changed (the controller then writes `st.sizes`). Computed
-- from the block, the camera and the clock only, never from the marker's own parts (ANM-01 lesson: no
-- engine read-back fed into the next frame).
function SkillFxLogic.keenMarkerFrame(
	st: KeenMarker,
	blockCf: CFrame,
	blockSize: Vector3,
	cam: CFrame,
	viewH: number,
	fovY: number,
	now: number,
	low: boolean,
	chip: KeenChip?,
	focus: Vector3? -- Camera.Focus's position (B68 D3: the chip may show from it)
): boolean
	local top = SkillFxLogic.keenTop(blockCf, blockSize)
	local x, z = blockCf.X, blockCf.Z
	local toCam = cam.Position - Vector3.new(x, top, z)
	local dist = toCam.Magnitude
	local chipDist = if focus then (focus - Vector3.new(x, top, z)).Magnitude else nil
	local band = SkillFxLogic.keenBand(st.band, dist)
	local resized = band ~= st.band
	if resized then
		st.band = band
		st.height = SkillFxLogic.keenHeight(band)
		st.sizes, st.offsets = SkillFxLogic.keenLayout(st.height)
		st.resizes += 1
	end
	local h = st.height
	local phase = (if finite(now) then now else 0) * 2 * math.pi / SkillFxLogic.KEEN_PERIOD
	local bob = if low then 0 else SkillFxLogic.KEEN_BOB * h * (0.5 + 0.5 * math.cos(phase))
	local sway = if low then 0 else math.rad(SkillFxLogic.KEEN_SWAY) * math.sin(phase)
	local flat = toCam.X * toCam.X + toCam.Z * toCam.Z
	local yaw = if flat > 1e-6 then math.atan2(toCam.X, toCam.Z) else 0
	local y = top + SkillFxLogic.keenLift(dist, viewH, fovY, chip, chipDist) + bob
	local base = CFrame.new(x, y, z) * CFrame.Angles(0, yaw + sway, 0)
	for i, off in st.offsets do
		st.cframes[i] = base * off
	end
	return resized
end

-- Hearth ----------------------------------------------------------------------------------------------

SkillFxLogic.HEARTH_COLOR = Color3.fromRGB(255, 150, 60)
-- studs: the reach ring's width on the ground. Closing fix 2026-12-10 (SKL-01-AC7, Hearth on snow on a
-- phone): 0.6 drew a 1.15 px band at the ring's far side on a 667 x 375 phone at the default camera;
-- 1.2 draws at least 2 px there (tests/SkillFx.spec), the same faint breath, the outer edge still the reach
SkillFxLogic.ZONE_WALL = 1.2
SkillFxLogic.ZONE_HEIGHT = 0.08 -- studs: the ring's thickness
SkillFxLogic.ZONE_MAX = 3 -- owners whose reach is drawn at once, the nearest first
SkillFxLogic.ZONE_RANGE = 90 -- studs from the local character: further reaches are not drawn
-- faint, breathing between these (Low effects: the first). Closing fix 2026-12-10 (SKL-01-AC7): the faint
-- end was 0.68, where the ring over Amber's cream snow was only delta E 17 off it; at 0.6 every zone's
-- snow is at least 22 off (tests/SkillFx.spec)
SkillFxLogic.ZONE_ALPHA = { 0.5, 0.6 }
SkillFxLogic.ZONE_PERIOD = 2.4 -- seconds per breath, as the follower glow

export type Zone = { radius: number, inner: number, transparency: number }

-- The Hearth reach in studs: the server's radius (Systems/Bonuses reads the same number).
function SkillFxLogic.hearthRadius(): number
	return EconomyData.skills.hearth.radius
end

-- A reach ring of `r` studs at clock `now`: outer radius = the true reach, a ZONE_WALL wide band inside
-- it (Hearth, and rev 106 Frost aura).
function SkillFxLogic.auraZone(now: number, low: boolean, r: number): Zone
	local a = SkillFxLogic.ZONE_ALPHA
	local k = if low then 0 else 0.5 + 0.5 * math.sin(now * 2 * math.pi / SkillFxLogic.ZONE_PERIOD)
	return { radius = r, inner = math.max(0, r - SkillFxLogic.ZONE_WALL), transparency = lerp(a[1], a[2], k) }
end

-- The Hearth reach ring at clock `now`.
function SkillFxLogic.hearthZone(now: number, low: boolean): Zone
	return SkillFxLogic.auraZone(now, low, SkillFxLogic.hearthRadius())
end

-- Frost aura (rev 106, R38, §8 Skill visuals: "a cold blue ring under the follower that everyone sees
-- (player attribute `Frost`); Low effects show a flat ring"): the same glow and reach ring as Hearth, in
-- a cold blue, at EconomyData.skills.frostAura.radius (the server's reach, Systems/Bonuses.frostNear).
SkillFxLogic.FROST_COLOR = Color3.fromRGB(110, 200, 255)

function SkillFxLogic.frostRadius(): number
	return EconomyData.skills.frostAura.radius
end

function SkillFxLogic.frostZone(now: number, low: boolean): Zone
	return SkillFxLogic.auraZone(now, low, SkillFxLogic.frostRadius())
end

-- Which owners' reach rings to draw: `owners` = { key, dist } (studs from the local character); the
-- nearest ZONE_MAX within ZONE_RANGE, nearest first (a crowd of Hearth owners stays readable).
function SkillFxLogic.zoneOwners<K>(owners: { { key: K, dist: number } }): { K }
	local list = table.clone(owners)
	table.sort(list, function(a, b)
		return a.dist < b.dist
	end)
	local out: { K } = {}
	for _, o in list do
		if #out >= SkillFxLogic.ZONE_MAX or not (o.dist <= SkillFxLogic.ZONE_RANGE) then
			break
		end
		table.insert(out, o.key)
	end
	return out
end

-- The follower glow (Codex P3, 2026-12-05: every frame the controller decoded each Hearth owner's
-- Followers list, scanned Workspace.Followers and measured the model's bounds). Now the follower whose
-- Hearth applies is picked again only when the owner's `Followers` or `Hearth` attribute changes
-- (`hearthRoster`), its model is looked up again only when a follower model comes or goes
-- (`hearthModels`), and measured once per model (its Model:GetScale() scales the measure after). The
-- counters prove a steady frame does none of the three.
SkillFxLogic.GLOW_RANGE = 120 -- studs from the camera: further glows are not updated (hidden)
SkillFxLogic.GLOW_NEAR = 12 -- studs: closer glows are updated whatever the camera faces
SkillFxLogic.GLOW_CONE = 70 -- degrees off the camera's look: wider than a phone's view (its corners ~60)

export type HearthEntry<M> = {
	on: boolean, -- the owner's Hearth attribute is set
	key: number?, -- FollowKey of the follower whose Hearth applies
	model: M?, -- that follower's model on this client (nil: not drawn)
	across: number, -- studs: the glow's width at `scale`
	bottom: Vector3, -- the model's bounding-box bottom centre in its pivot's space, at `scale`
	scale: number, -- the model's Model:GetScale() when it was measured
	pick: boolean, -- re-read the attributes (decode the Followers list) on the next look
	find: boolean, -- look the model up again on the next look
}
export type HearthIo<P, M> = {
	on: (P) -> boolean,
	pick: (P) -> number?, -- decodes the owner's Followers list (counted: `picks`)
	find: (P, number) -> M?, -- scans the follower models (counted: `finds`)
	measure: (M) -> (number, Vector3, number), -- across, bottom, scale (counted: `measures`)
}
export type HearthCache<P, M> = {
	entries: { [P]: HearthEntry<M> },
	picks: number,
	finds: number,
	measures: number,
}

function SkillFxLogic.newHearthCache<P, M>(): HearthCache<P, M>
	return { entries = {}, picks = 0, finds = 0, measures = 0 }
end

-- The owner's Followers or Hearth attribute changed (or the owner joined): pick again on the next look.
function SkillFxLogic.hearthRoster<P, M>(cache: HearthCache<P, M>, owner: P)
	local e = cache.entries[owner]
	if not e then
		cache.entries[owner] = {
			on = false,
			key = nil,
			model = nil,
			across = 0,
			bottom = Vector3.zero,
			scale = 1,
			pick = true,
			find = true,
		}
		return
	end
	e.pick = true
	e.find = true
end

-- A follower model came or went (`owner` nil: anyone's): look the models up again on the next look.
function SkillFxLogic.hearthModels<P, M>(cache: HearthCache<P, M>, owner: P?)
	if owner ~= nil then
		local e = cache.entries[owner]
		if e then
			e.find = true
		end
		return
	end
	for _, e in cache.entries do
		e.find = true
	end
end

function SkillFxLogic.hearthDrop<P, M>(cache: HearthCache<P, M>, owner: P)
	cache.entries[owner] = nil
end

-- The owner's entry, resolving only what changed since the last look (nil: not tracked).
function SkillFxLogic.hearthEntry<P, M>(cache: HearthCache<P, M>, owner: P, io: HearthIo<P, M>): HearthEntry<M>?
	local e = cache.entries[owner]
	if not e then
		return nil
	end
	if e.pick then
		e.pick = false
		e.on = io.on(owner)
		local key: number? = nil
		if e.on then
			cache.picks += 1
			key = io.pick(owner)
		end
		if key ~= e.key then
			e.key = key
			e.find = true
		end
	end
	if e.find then
		e.find = false
		local model: M? = nil
		local key = e.key
		if e.on and key ~= nil then
			cache.finds += 1
			model = io.find(owner, key)
		end
		if model ~= e.model then
			e.model = model
			if model ~= nil then
				cache.measures += 1
				e.across, e.bottom, e.scale = io.measure(model)
			end
		end
	end
	return e
end

-- Whether a glow at `pos` is worth updating this frame from camera `cam`: within GLOW_RANGE and inside
-- GLOW_CONE of the camera's look (or within GLOW_NEAR, whatever it faces).
function SkillFxLogic.glowSeen(cam: CFrame, pos: Vector3): boolean
	local d = pos - cam.Position
	local dist = d.Magnitude
	if not finite(dist) or dist > SkillFxLogic.GLOW_RANGE then
		return false
	end
	if dist <= SkillFxLogic.GLOW_NEAR then
		return true
	end
	return cam.LookVector:Dot(d / dist) >= math.cos(math.rad(SkillFxLogic.GLOW_CONE))
end

-- The follower glow's transparency at clock `now`: a slow breath (ZONE_PERIOD); Low effects steady.
function SkillFxLogic.glowAlpha(now: number, low: boolean): number
	if low or not finite(now) then
		return 0.55
	end
	return 0.45 + 0.25 * (0.5 + 0.5 * math.sin(now * 2 * math.pi / SkillFxLogic.ZONE_PERIOD))
end

-- Wide net and the skill lines ------------------------------------------------------------------------

SkillFxLogic.NET_RIM = 0.4 -- studs: the rim on the net disc's edge while Wide net counts
SkillFxLogic.NET_RIM_ALPHA = 0.35 -- the rim is clearly brighter than the 0.8 disc

-- Whether the local player's skill `skill` counts now: one of the server's bonus lines (PetsSync
-- "bonus", ProfileController.bonus: uid -> { k, v, st }) is that skill and "on" or "max".
function SkillFxLogic.active(lines: { [string]: any }?, skill: string): boolean
	if type(lines) ~= "table" then
		return false
	end
	for _, line in lines do
		if type(line) == "table" and line.k == skill and (line.st == "on" or line.st == "max") then
			return true
		end
	end
	return false
end

-- The rim for a net disc of `radius` studs: (outer, inner) while Wide net counts, else nil.
function SkillFxLogic.netRim(radius: number, wide: boolean): (number?, number?)
	if not wide or not (radius > SkillFxLogic.NET_RIM) then
		return nil, nil
	end
	return radius, radius - SkillFxLogic.NET_RIM
end

-- Sure-foot: footprints -------------------------------------------------------------------------------

SkillFxLogic.STEP_MIN_SPEED = 4 -- studs/s: standing or creeping leaves no prints
-- two tones: a navy rim round a frost core. On light snow the rim reads, on dark basalt the core; with
-- these luminances (0.035 and 0.86) one of them is >= 3.29:1 against ANY ground colour
SkillFxLogic.PRINT_RIM = Color3.fromHex("#142E78")
SkillFxLogic.PRINT_CORE = Color3.fromHex("#E2F1FF")
SkillFxLogic.PRINT_W = 1.0 -- studs across (a Roblox foot is about 1 stud)
SkillFxLogic.PRINT_L = 1.35 -- studs along the walk
SkillFxLogic.CORE_W = 0.56
SkillFxLogic.CORE_L = 0.88
SkillFxLogic.PRINT_SIDE = 0.45 -- studs left or right of the walk line (the feet alternate)
SkillFxLogic.PRINT_THICK = 0.04 -- studs
SkillFxLogic.PRINT_LIFT = 0.05 -- studs over the ground (no z-fighting); the core sits a little higher
SkillFxLogic.PRINT_ALPHA = { rim = 0.05, core = 0.15 } -- transparency at birth
SkillFxLogic.PRINT_LIFE = 2.2 -- seconds a print stays
SkillFxLogic.PRINT_FADE = 0.8 -- its last seconds fade out (Low effects: none, it just goes)
-- the pool: at the fastest walk (about 24 studs/s, FeedbackLogic.stride 4.1 studs) 5.9 steps a second
-- x PRINT_LIFE = 13 prints alive; the oldest is reused past the cap
SkillFxLogic.PRINT_CAP = 14
SkillFxLogic.LAND_AIR = 0.35 -- s in the air before a landing leaves prints of both feet and the burst
SkillFxLogic.BURST_LIFE = 0.4 -- s
SkillFxLogic.BURST_RADIUS = { 0.6, 2.4 } -- studs: the burst's rings grow from, to
SkillFxLogic.BURST_WIDTH = 0.22 -- studs: each of its two rings (navy outside, frost inside)

-- One frame of walking: `acc` studs walked since the last print, `dist` studs walked this frame.
-- Returns (a print now, the new acc). Once per footstep (FeedbackLogic.stride, the footstep sounds'
-- stride); none in the air, in focus (`grounded` false) or below STEP_MIN_SPEED.
function SkillFxLogic.footstep(acc: number, dist: number, speed: number, grounded: boolean): (boolean, number)
	if not grounded or not (speed >= SkillFxLogic.STEP_MIN_SPEED) then
		return false, 0
	end
	local nextAcc, stepped = FeedbackLogic.stepAdvance(acc, dist, FeedbackLogic.stride(speed))
	return stepped, nextAcc
end

-- How far a print `age` s old has faded: 0 at birth, 1 gone; nil once it is over (hide it). Low
-- effects: 0 until it is over (no fade).
function SkillFxLogic.printFade(age: number, low: boolean): number?
	if not finite(age) or age < 0 or age >= SkillFxLogic.PRINT_LIFE then
		return nil
	end
	if low then
		return 0
	end
	local start = SkillFxLogic.PRINT_LIFE - SkillFxLogic.PRINT_FADE
	return if age <= start then 0 else (age - start) / SkillFxLogic.PRINT_FADE
end

-- The print's transparency for a part whose birth transparency is `alpha` at fade `k`.
function SkillFxLogic.printAlpha(alpha: number, k: number): number
	return lerp(alpha, 1, math.clamp(k, 0, 1))
end

-- A fixed ring of PRINT_CAP print slots (the controller makes their instances once): `takePrint` hands
-- out the next slot, which is always the oldest, and the foot side (-1 left, 1 right) alternates.
export type PrintPool = { cap: number, head: number, side: number, born: { number } }

function SkillFxLogic.newPrintPool(cap: number?): PrintPool
	local n = math.max(1, math.floor(cap or SkillFxLogic.PRINT_CAP))
	return { cap = n, head = 0, side = 1, born = table.create(n, -math.huge) }
end

function SkillFxLogic.takePrint(pool: PrintPool, now: number): (number, number)
	pool.head = pool.head % pool.cap + 1
	pool.side = -pool.side
	pool.born[pool.head] = now
	return pool.head, pool.side
end

-- Prints still showing at `now`.
function SkillFxLogic.livePrints(pool: PrintPool, now: number): number
	local n = 0
	for _, t in pool.born do
		if SkillFxLogic.printFade(now - t, false) ~= nil then
			n += 1
		end
	end
	return n
end

-- A landing after `air` s off the ground: (prints of both feet, the burst). Low effects: the prints
-- only.
function SkillFxLogic.landing(air: number, low: boolean): (boolean, boolean)
	if not finite(air) or air < SkillFxLogic.LAND_AIR then
		return false, false
	end
	return true, not low
end

-- The burst `age` s after a landing: its outer radius and transparency, or nil once it is over.
function SkillFxLogic.burst(age: number): (number?, number?)
	if not finite(age) or age < 0 or age >= SkillFxLogic.BURST_LIFE then
		return nil, nil
	end
	local k = age / SkillFxLogic.BURST_LIFE
	local r = SkillFxLogic.BURST_RADIUS
	local ease = 1 - (1 - k) ^ 2 -- fast out, settling
	return lerp(r[1], r[2], ease), lerp(0.1, 1, k)
end

-- WCAG contrast ratio of two colours (relative luminance).
function SkillFxLogic.contrast(a: Color3, b: Color3): number
	local function lum(c: Color3): number
		local function lin(v: number): number
			return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
	end
	local x, y = lum(a), lum(b)
	return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end

-- How well a print reads on `ground`: the better of its two tones' contrast ratios.
function SkillFxLogic.printContrast(ground: Color3): number
	return math.max(
		SkillFxLogic.contrast(SkillFxLogic.PRINT_RIM, ground),
		SkillFxLogic.contrast(SkillFxLogic.PRINT_CORE, ground)
	)
end

-- Colour distance (CIE76 delta E in Lab, D65): the tests keep the Keen nose colour far from every
-- zone's ice, every rarity colour and the Hearth glow.
local function linear(c: number): number
	return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

local function lab(c: Color3): (number, number, number)
	local r, g, b = linear(c.R), linear(c.G), linear(c.B)
	local x = (r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047
	local y = r * 0.2126 + g * 0.7152 + b * 0.0722
	local z = (r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883
	local function f(t: number): number
		return if t > 0.008856 then t ^ (1 / 3) else 7.787 * t + 16 / 116
	end
	local fx, fy, fz = f(x), f(y), f(z)
	return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)
end

function SkillFxLogic.deltaE(a: Color3, b: Color3): number
	local l1, a1, b1 = lab(a)
	local l2, a2, b2 = lab(b)
	return math.sqrt((l1 - l2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
end

return SkillFxLogic
