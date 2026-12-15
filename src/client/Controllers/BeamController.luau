--!strict
-- Heat beam and Thaw focus (GAME_SPEC §4 Thaw, R3, R4, ICE-03; spec rev 69). Pressing on a block
-- (mouse click, tap) or Thaw (F / R2) near one enters Thaw focus on the block's side face nearest to
-- the player (FocusFrame.pickFace; the server keeps that face for the reservation): a fixed camera
-- frames it, character controls are off and every pointer drives the beam. The beam point (mouse
-- cursor; touch: 70 px above the finger; gamepad: a virtual cursor moved by the left stick) is
-- intersected with the trace face; each frame gives at most one beam sample (u, v, seconds) to the melt
-- (Logic/TraceLogic: the samples under the beam's spot melt while it sits on a drawn line, nothing
-- else) and to the outbox, sent at <= 10 Hz once the server confirmed the reservation. The server
-- replays the same samples (R4) and sends its melt back (traceSync) when it differs; the client then
-- melts again what the server has not seen yet.
-- Exit (Q / B / EXIT button), walking keys, a crack or a lost reservation end focus.
-- The beam starts at the held heater's Handle.Tip in its BeamColor (Logic/BeamLogic.source; the hand
-- and the default colour without a heater). Drawn from parts built once per layer: every melt sample
-- of a line has a dark rim as wide as the line is drawn (its width) and a pale core; a sample narrows
-- and cools to blue as it melts. The whole contour disappears on closure (nothing on a
-- closed line glows, sparks or heats). Only while the beam melts: an ember with heat sparks at the
-- contact, a soft sizzle and small crackles. A line that closes throws a few sparks; a closed layer
-- bursts and the next one appears. Sound: Effects/Sfx (fails inert).

local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local IceLogic = require(Shared.Logic.IceLogic)
local HeatLogic = require(Shared.Logic.HeatLogic)
local GuideTarget = require(Shared.Logic.GuideTarget)
local TraceLogic = require(Shared.Logic.TraceLogic)
local ThawAssist = require(Shared.Logic.ThawAssist)
local Trace = require(Shared.Config.Trace)
local Breakout = require(Shared.Config.Breakout) -- spec rev 162b: the crack's camera hold
local BeamLogic = require(Shared.Logic.BeamLogic)
local OverheatLogic = require(Shared.Logic.OverheatLogic) -- OVH-01: the meter's tool (prediction)
local EventIceLogic = require(Shared.Logic.EventIceLogic) -- SCAR-06: Core Ice and the Great Ice
local CoThawLogic = require(Shared.Logic.CoThawLogic) -- spec rev 161b: the line holds of a shared block
local PowerLogic = require(Shared.Logic.PowerLogic) -- OVH-02: the mode each sample melts in
local ThawFeel = require(Shared.Logic.ThawFeel)
local ThawStroke = require(Shared.Logic.ThawStroke)
local ThawGlaze = require(script.Parent.Parent.Effects.ThawGlaze)
local ThawShell = require(script.Parent.Parent.Effects.ThawShell)
local IceBreak = require(script.Parent.Parent.Effects.IceBreak)
local IceFlake = require(script.Parent.Parent.Effects.IceFlake)
local ShakeLogic = require(Shared.Logic.ShakeLogic) -- spec rev 161e: the rev 24-124 shake, back
local FocusFrame = require(Shared.Logic.FocusFrame)
local SeamGeom = require(Shared.Logic.SeamGeom)
local DwellCue = require(Shared.Logic.DwellCue)
local SideCracks = require(Shared.Logic.SideCracks) -- spec rev 161: hairlines beside a melting line
local Theme = require(Shared.Theme)
local UiText = require(Shared.Config.UiText)
local ProfileController = require(script.Parent.ProfileController)
local InputController = require(script.Parent.InputController)
local HudController = require(script.Parent.HudController)
local IceController = require(script.Parent.IceController) -- ICE-06: the name ring's refusal pulse
local FollowerController = require(script.Parent.FollowerController) -- R41: followers step out of the view
local FollowFormation = require(Shared.Logic.FollowFormation)
local SettingsController = require(script.Parent.SettingsController) -- spec rev 161: Low effects
local BandClear = require(script.Parent.Parent.UI.BandClear)
local FocusClear = require(script.Parent.Parent.UI.FocusClear)
local FocusKeep = require(script.Parent.Parent.UI.FocusKeep) -- OVH-02: the tool cluster's corner
local Sfx = require(script.Parent.Parent.Effects.Sfx)

local BeamController = {}
BeamController.order = 40

BeamController.SEND_HZ = 10 -- rev 69: reports per second (the server allows 15)
BeamController.FINGER_OFFSET = BeamLogic.FINGER_OFFSET -- px above the finger (fading at the bottom edge)
BeamController.CURSOR_SPEED = 700 -- px/s at full stick
-- Thaw focus ends only on purpose (2026-12-04 owner): Exit / Q / B, walking away (a walk key held
-- WALK_HOLD seconds), the block cracked or taken, or the server refusing or dropping the reservation.
BeamController.WALK_HOLD = 0.4
BeamController.CONFIRM_WAIT = 5 -- seconds to wait for the server's reservation before giving up
BeamController.HOLD_EVERY = 2 -- seconds: an idle focus keeps its reservation alive (Ice.HOLD_MAX)
-- The walk to the thaw spot beside the face (FocusFrame): each leg ends within ARRIVE studs or after
-- WALK_LEG seconds (blocked: the character stays where it got to and the camera frames it there);
-- then the character turns to the face in TURN_TIME and the camera settles in CAM_BLEND.
BeamController.ARRIVE = 1.2
BeamController.WALK_LEG = 2
BeamController.TURN_TIME = 0.25
BeamController.CAM_BLEND = 0.35 -- rev 125: also the blend into focus from the player's camera
-- Feedback while melting: a crackle every CRACKLE_EVERY screen-consistent units melted (at most one per
-- CRACKLE_GAP s); the sizzle eases in and out at SIZZLE_EASE volume per second.
BeamController.CRACKLE_EVERY = 0.55
BeamController.CRACKLE_GAP = 0.22
BeamController.SIZZLE_EASE = 5
-- Spec rev 125 sound layers (docs/notes/THAW-FEEL.md): a soft tick as a segment opens under the beam (at
-- most one per TICK_GAP s), a crisp click when a seam closes (CLICK_GAP), the crack of a layer split, the
-- strain hum while the beam misses (Logic/ThawFeel). A seam closing pulses the ember's light PULSE s.
BeamController.TICK_GAP = 0.07
BeamController.CLICK_GAP = 0.12
BeamController.PULSE = 0.12
BeamController.FADE_PARTS = 600 -- a burst layer of more parts goes at once instead of dissolving
-- On a crack the focus view holds this long on the shards before the camera is handed back (2026-12-04
-- visual review: the cut hid the break). Controls resume with the camera, independent of the runner.
BeamController.CRACK_HOLD = Breakout.CAMERA_HOLD
BeamController.CRACK_TURN = 25 -- degrees: the handed-back view looks this far beside the block
-- seconds after the turn to the face before the live nozzle is measured (the held heater follows the
-- root a frame or two later)
BeamController.STANCE_SETTLE = 0.15
-- Rev 69 beam samples: at most one per frame and at least MIN_SAMPLE seconds apart (a faster frame's
-- time goes to the next sample), so a report at SEND_HZ holds at most 12 (Trace.MAX_REPORT 24).
BeamController.MIN_SAMPLE = BeamLogic.MIN_SAMPLE
-- Before the server confirmed the reservation at most this many samples melt locally (they are sent
-- once it confirms); a slower confirmation pauses the melt, never the beam. Rev 125 (owner: "the thaw
-- stutters a little"): 2 -> 4 reports' worth (at least 0.8 s of beam at 120 Hz, 1.6 s at 60 fps), so a
-- slow mobile confirmation does not freeze the first stroke; the server's bank still bounds the replay.
BeamController.EARLY_MAX = 4 * Trace.MAX_REPORT
-- A block melted out whose crack has not come re-sends its state this often (the server retries a
-- refused crack, R6 audit A6, and re-syncs a drift).
BeamController.DONE_EVERY = 0.5
BeamController.LOG_KEEP = 40 -- sent reports kept for a re-sync (4 s at SEND_HZ)
-- OVH-01 (R42): seconds focus stays after an overheat (the bar's flash and the steam show first)
BeamController.OVERHEAT_EXIT = 0.4

local player = Players.LocalPlayer
-- dark rim: the crack reads on clear ice and on the pet (rev 161h: SideCracks.RIM_PART, the side cracks'
-- part too; ZON-09's unlit look, SideCracks.DIM_RIM and DIM_CORE, moved there with SideCracks.sampleLook)
local WARM = Color3.fromHex("#FFA53A") -- heated crack, ember
local SPARK = Color3.fromHex("#FFD36B") -- a heat spark as it leaves the ember
local BEAM = BeamLogic.DEFAULT_COLOR -- the gamepad cursor and the default beam colour

-- Depths in front of the trace face (studs): rim, core, then the ember on top.
local OUT_MARK = 0.13
-- Spec rev 161: side cracks lie just under the line's rim (the line covers their roots). Rev 161e (owner
-- 2026-12-09): drawn like the cleared part of their seam, the line's own rim (SideCracks.RIM_PART.color, SmoothPlastic,
-- never Neon), Trace.SCAR_WIDTH of the line wide; rev 161c's pale core over a dark edge is gone. Rev
-- 161h: the rim's part (SideCracks.RIM_PART, its depth too) at the cleared seam's transparency at every
-- stage (SideCracks.look); 0.04 out, so as deep as the rim and still behind its front face (0.07).
local OUT_SIDE = 0.04

-- One drawn piece of a line (rev 115): a straight piece's dark rim and pale core, or (`round`) a round
-- joint's rim and core discs.
type Stroke = ThawGlaze.Piece

-- Spec rev 161 (owner 2026-12-09: "little cracks spread out sideways"; Logic/SideCracks): one side
-- crack, two pieces (root to kink `a`, kink to tip `b`, the tip piece narrower) built hidden with the
-- layer and only resized and faded afterwards (rev 161e: one part per piece, the seam rim's look).
-- `from`: os.clock() it showed (nil: hidden, its sample has not melted enough; SideCracks.Clock).
type SideFx = {
	j: number,
	a: Part,
	b: Part,
	glint: Part?,
	root: Vector3,
	kink: Vector3,
	tip: Vector3,
	from: number?,
	shownT: number, -- the share of its length shown last (-1: none yet)
	shownA: number, -- the transparency set last
}

-- One line of the drawn layer (rev 69, rev 115): per melt sample its pieces and round joints, built
-- when the layer appears and afterwards only resized or hidden as the sample melts.
type LineFx = {
	strokes: { { Stroke } }, -- per melt sample
	w: { number }, -- each sample's drawn width (studs, `buildLayer`)
	sealed: ThawStroke.Seals, -- true progress before entry reveal or correction easing
	shown: { number }, -- the melt each sample shows (-1: not painted yet)
	at: number, -- os.clock() of the last paint (rev 125: corrections ease from there)
	closed: boolean,
	lastSpots: boolean?, -- repaint an untouched gap when its neighbours close
	dim: boolean, -- ZON-09: drawn as a rite block's unlit line (TraceLogic.dim)
	side: { [number]: { SideFx } }, -- spec rev 161: its side cracks by melt sample
}

type HeatFx = {
	model: Model, -- the drawn layer's parts
	layer: number, -- the layer drawn (0: none yet)
	lines: { LineFx },
	thick: number, -- drawn line thickness (studs): the widest a sample of the layer may be drawn
	cam: CFrame?, -- the camera and view height the layer was drawn for (`paintMelt` draws it again
	viewH: number, -- once a new framing has settled)
	ember: BasePart, -- the contact while the beam melts
	light: PointLight,
	heat: ParticleEmitter, -- small heat sparks at the ember while it melts
	sparkAt: BasePart, -- where a closed line's or layer's sparks start
	sparks: ParticleEmitter,
	-- the dwell cue (owner 2026-12-04): a short bar over the contact that fills as the spot under the
	-- beam melts (TraceLogic.spotShare); drawn on screen by `placeDwell` (Logic/DwellCue)
	dwellShown: number, -- the share the fill shows (-1: hidden)
	dwellAt: Vector3?, -- the contact it sits over (world)
	emberHold: BeamLogic.EmberHold, -- spec rev 121: the ember held through frames that melt nothing
	-- spec rev 125 (owner: "bring back the red-orange circle that shows the overheat"): a disc at the beam
	-- point while it misses every seam, growing redder and bigger with the meter (ThawFeel.missGlow)
	miss: BasePart,
	missLight: PointLight,
	-- rev 125: lines still easing toward their melt (a re-sync's small correction, the entry's reveal)
	easing: { [number]: boolean? },
	-- spec rev 161: side cracks still growing or fading (painted every frame until they settle)
	sideActive: { [SideFx]: number },
	low: boolean,
	trail: ThawGlaze.Trail,
	cut: ThawStroke.Contact,
}

-- A report sent and kept for a re-sync: its number, samples and the contact they melted with.
type Sent = { seq: number, flat: { number }, contact: number, mode: number } -- mode: PowerLogic wire

type Focus = {
	part: BasePart,
	id: string,
	faceK: number, -- the trace face (FocusFrame.face k; the server keeps it for the reservation)
	layout: { { IceLogic.Seam } }, -- the block's layers as generated
	thaw: IceLogic.Thaw, -- as traced here: layers, seconds per spot, thickness (IceLogic.thaw)
	melt: TraceLogic.State, -- the melt the server replays from the same samples
	thick: number, -- the line thickness the contact uses (the server's after a traceSync)
	contact: number, -- contact half-width at this view (TraceLogic.contact)
	ppu: number, -- px per screen-consistent unit at the focus camera, across the thinnest drawn line
	-- `thinPpu`'s cache: the camera, layer and view height it was measured for
	thin: { cam: CFrame, layer: number, h: number, ppu: number }?,
	-- beam samples not sent yet (u, v, dt triples) and, per sample, the contact it melted with and
	-- the layer before it
	outbox: { number },
	outContact: { number },
	outLayer: { number },
	outMode: { number }?, -- OVH-01: per queued sample, the power mode it melted in (PowerLogic wire)
	sent: { Sent }, -- reports sent, oldest first (at most LOG_KEEP)
	-- the beam's stroke (BeamLogic.strokeFrame): the next sample a landing, frame time not given to a
	-- sample yet (MIN_SAMPLE); and os.clock() of the last frame (an explicit Exit ends the stroke there)
	stroke: BeamLogic.Stroke,
	stepAt: number,
	lastSend: number,
	sizzle: Sound?, -- the melting loop (Sfx), its volume eased towards the heat
	sizzleVol: number,
	crackleArc: number, -- screen-consistent units melted since the last crackle
	crackleAt: number, -- os.clock() of the last crackle
	model: Model,
	fx: HeatFx,
	shellFx: ThawShell.State?,
	since: number, -- os.clock() when TraceBegin was sent
	-- the server's melt for this entry has arrived (traceSync; round 6 S5: no report goes out before it)
	synced: boolean,
	lastHeld: number?,
	traced: boolean, -- first local melt in this focus, independent of replicated block progress
	entry: number, -- this entry's number (TraceBegin; only traceSyncs echoing it are taken, audit 05c #4)
	confirmed: boolean, -- the reservation is held and synced (BeamLogic.reservation): reports go out
	camBase: CFrame, -- the focus camera; the shake is applied on top of it (rev 161e)
	camDist: number, -- studs from the camera to the face
	-- spec rev 161e (owner 2026-12-09: "No, bring it back"): the rev 24-124 shake intensity 0..1 and its
	-- velocity (ShakeLogic.step), and the offset the camera was drawn with last (identity at rest): the
	-- pointer aims through camBase * shakeOff, the view the player sees (`aimView`)
	shake: number,
	shakeV: number,
	shakeOff: CFrame,
	face: FocusFrame.Face, -- the trace face (FocusFrame) and the side the character stands on
	side: number,
	-- the heater nozzle's offset from the root (FocusFrame.reach) at the approach; nil: no heater held
	reach: Vector2?,
	-- the character's way to its thaw spot beside the face (FocusFrame.path), one MoveTo per leg
	-- rev 125: a leg ends on arrival or a stall (ThawFeel.walkStep), not after WALK_LEG standing still
	walk: { points: { Vector3 }, leg: number, since: number, walker: ThawFeel.Walker? }?,
	turn: { from: CFrame, to: CFrame, since: number, started: boolean }?, -- then a smooth turn to the face
	-- the live nozzle check once the walk and turn are over (Codex audit #5, `settle`): 0 not yet, 1 turned
	-- out with the measured nozzle, 2 stepped back from the face, 3 done
	stance: number,
	stanceAt: number, -- os.clock() from which the live nozzle is measured
	-- once the stance is done the nozzle is kept clear through the whole trace (FocusFrame.keep; Studio
	-- full-matrix QA 2026-12-05 P2: 0.76 studs from the face mid-trace); the nearest it came (BeamQA)
	keeper: FocusFrame.Keeper,
	nozzleMin: number,
	-- spec rev 161g: whether the entry stepped the character aside out of the view (ThawFeel.stance), the
	-- steps aside asked while tracing (ThawFeel.drifted, at most ASIDE_MAX), the next check's os.clock(),
	-- and the character's box clearance of the face on the focus camera at the last check (BeamQA)
	aside: boolean,
	asides: number,
	viewAt: number,
	viewClear: number?,
	heldFade: number, -- the held heater's and arm's fade now (`fadeHeld`)
	-- the points along the drawn layer's open lines they are checked against (round 7 S7), rebuilt when
	-- the set of open lines changes (BeamLogic.openLines' key)
	heldPts: { key: number, pts: { Vector3 } }?,
	-- the rest of the character: each part's fade now while it lies over the face (`fadeBody`, S2), and
	-- the face points it is checked against (the grid and the drawn layer's lines, per layer)
	bodyFade: { [BasePart]: number },
	bodyPts: { layer: number, pts: { Vector3 } }?,
	camFrom: CFrame?, -- the framing blends from here to camTo (rev 125: at entry, from the player's camera)
	camTo: CFrame?,
	camSince: number,
	-- rev 125: where the camera framed the character (its root), and whether it framed again already
	-- (ThawFeel.reframe: once at most, after a walk that ended far from there)
	framedAt: Vector3?,
	reframed: boolean,
	hum: Humanoid?, -- the humanoid walked, and its AutoRotate before focus (restored on exit)
	autoRotate: boolean,
	walkSince: number?, -- os.clock() when a walk key went down in focus
	-- OVH-01 (R42): the server ended this attempt (Notify "overheat"); focus leaves at this os.clock()
	overheatAt: number?,
	-- spec rev 125 feel (Logic/ThawFeel): the hiss level, the strain hum and its level, the miss glow, the
	-- one-shot limiters and the light pulse of a seam closing
	hiss: ThawFeel.Level,
	strainSound: Sound?,
	strain: ThawFeel.Strain,
	glow: ThawFeel.Glow,
	tick: ThawFeel.Limiter,
	click: ThawFeel.Limiter,
	pulseAt: number,
	chipAt: number,
	revealAt: number, -- rev 125: os.clock() from which the melt the block already had grows in
	-- rev 125: the crack refusal (Ice.crack: a line still open on the server) shown once per attempt
	blocker: boolean,
	-- spec rev 161b (F-g, co-thaw and Core Ice): the lines of layer `heldLayer` another player holds, each
	-- with the os.clock() its hold ends (the last traceSync's `held`, CoThawLogic.readHeld)
	held: { [number]: number },
	heldLayer: number,
}

local focus: Focus? = nil

-- OVH-01 / OVH-02: PowerController (which requires this module) gives the mode the samples melt in and
-- takes the meter for its bar (`setPowerHooks`); until then Normal and no bar.
local powerMode: () -> string = function()
	return PowerLogic.DEFAULT
end
local showMeter: ((number?, number?) -> ())? = nil
-- Spec rev 157: the mode the focused block melts in and the beam is drawn in: the chosen one on ice that
-- can overheat, Normal on no-fail ice (OverheatLogic.modeFor), where the mode control is hidden.
local function meltMode(): string
	local f = focus
	local m = if f then f.melt else nil
	return OverheatLogic.modeFor(if m then m.tool else nil, powerMode())
end
local meterShown = false -- the last call gave the bar a meter
-- R42: block id -> server time until which this player waits on it after an overheat (Notify)
local cooldownUntil: { [string]: number } = {}
-- OverheatController's press feedback on a cooling block (the ring pulses; no toast, §8)
local cooldownPressed: ((BasePart, number) -> ())? = nil
local heating = false
local thawHeld = false -- the Thaw action (LMB / F / R2 / A) is down
-- the finger steering the beam in focus and where it is (BeamLogic.touchStep, Codex audit 3.1)
local touch: BeamLogic.Touch = { input = nil, pos = nil }
-- Where the beam was let go this frame (screen px: the mouse at the release, the steering finger's aim
-- as it lifted), or nil. Round 4 (Studio gate D6): a release that came with the last move dropped that
-- move, so a pass that ended at the line's end left its tail half-melted; the frame now melts the
-- stroke up to this point before the lift. Codex audit 2026-12-05c #2: kept with its os.clock(), so the
-- stroke counts beam time only up to the lift (BeamLogic.releaseDt), not the rest of a long frame or
-- the wait until Exit; a cancelled touch keeps none (BeamLogic.release).
local releaseAt: BeamLogic.Release? = nil
local cursor = Vector2.zero
-- the gamepad cursor's stick state (BeamLogic.padEnter / padMove, spec rev 105)
local pad: BeamLogic.Pad = BeamLogic.padEnter(Vector2.zero)
-- Studio QA: a scripted beam (face units per frame; false lifts it) instead of the pointer
local qaDrive: { points: { any }, i: number }? = nil
local testAim: Vector2? = nil -- Studio checks (BeamQA "aim"): a face point the beam aims at, not the pointer
local cursorGui: Frame? = nil
-- The dwell cue on screen (Studio full-matrix QA 2026-12-05 P1: the AlwaysOnTop BillboardGui bar never
-- showed in a capture): a frame in a full-screen ScreenGui placed every frame from the contact's
-- viewport point (Logic/DwellCue). `origin`: a frame at the full screen's top-left (the bar's host),
-- `view`: one at the device safe area's top-left (where viewport points are measured from; Codex audit
-- 2026-12-05b C5), `safe`: one filling the CoreUISafeInsets area (their AbsolutePositions differ by the
-- insets). DwellCue.placeIn puts them all in the host's full-screen px.
local dwellUi: { host: ScreenGui, bar: Frame, fill: Frame, origin: Frame, view: Frame, safe: Frame }? = nil
-- the block traced last and its face (FocusFrame.pickFace keeps that face at a corner)
local lastFaceBlock: string? = nil
local lastFaceK = 1
-- the last focus entry's number (TraceBegin's third argument; the server echoes it on every traceSync of
-- that reservation, Codex audit 2026-12-05c #4)
local entrySeq = 0
local camSaved: { cf: CFrame, kind: Enum.CameraType }? = nil
-- The camera not handed back yet (the crack's hold): what to restore and where to face.
type PendingCam = {
	token: {},
	saved: { cf: CFrame, kind: Enum.CameraType },
	lookAt: Vector3?,
	release: { from: CFrame, started: number, distance: number }?,
}
local pendingCam: PendingCam? = nil
type BeamParts = {
	anchor: BasePart,
	beam: Beam,
	a0: Attachment, -- on the hand when there is no heater tip
	a1: Attachment,
	color: Color3?, -- the edge colour drawn last (re-applied only when the look, the heater, the mode or the tint changes)
	core: Color3?,
	width: number?,
	mode: string?, -- the power mode whose style is applied (BeamLogic.style)
	tint: number?, -- OVH-01: the overheat tint applied last (0 none, 0.5 a free slip, 1 a costly sweep)
}
local beamParts: BeamParts? = nil
-- OVH-01 (R42, §8): the beam's colour turns orange on a free slip and red-orange while a sweep off the
-- lines heats the tool, from the meter's feedback, held TINT_HOLD against blinking (spec rev 121); spec
-- rev 149: only the heater's own colour, never a worn look (BeamLogic.colors, BeamLogic.OVERHEAT_TINT)
local beamTint = 0
local tintHold = BeamLogic.tintHold()
local beamLook: BeamLogic.Look = "off" -- the hit under the beam last drawn (BeamQA "state"; rev 121: not its look)
local beamTier = 1 -- the held heater's tier (rev 161e, as rev 24: the shake is a little stronger on higher tiers)

-- The character's parts, decals and beam source, cached while in focus and refreshed only when its
-- descendants change (a heater equipped or swapped), so focus frames neither walk GetDescendants
-- nor allocate a new BeamLogic.Source.
type CharCache = {
	char: Model,
	conns: { RBXScriptConnection },
	dirty: boolean,
	parts: { BasePart },
	guideVisible: { Instance },
	guideCover: RaycastParams,
	decals: { Decal },
	held: { BasePart }, -- the held heater's parts, the arm holding it and what is worn on it (`fadeHeld`)
	body: { BasePart }, -- every other drawn part (`fadeBody`)
	-- per body part: the index of the part it fades with (an accessory: the part it is worn on; rev 115)
	groupOf: { number },
	-- BeamLogic.cachedSource: the source, the BeamLook it was coloured with ("" none) and its character
	src: BeamLogic.Source?,
	srcLook: string?,
	srcChar: Instance?,
}
local charCache: CharCache? = nil
local BEAM_LOOK = "BeamLook" -- STY-01: the worn look's id, a Player attribute set by Systems/Style
-- the arm that holds the heater (R15, R6)
local HELD_ARM = { RightUpperArm = true, RightLowerArm = true, RightHand = true, ["Right Arm"] = true }

local function dropCharCache()
	local c = charCache
	if c then
		for _, conn in c.conns do
			conn:Disconnect()
		end
		charCache = nil
	end
end

-- The body part an accessory's Handle is worn on: the other part of its AccessoryWeld, else the part
-- (of `rig`) that has an attachment named like one of the Handle's; nil when neither is found.
local function wornOn(handle: BasePart, rig: { BasePart }): BasePart?
	local weld = handle:FindFirstChild("AccessoryWeld")
	local other: Instance? = nil
	if weld and (weld:IsA("JointInstance") or weld:IsA("WeldConstraint")) then
		local w = weld :: any -- both have Part0 and Part1
		other = if w.Part0 == handle then w.Part1 else w.Part0
	elseif weld and weld:IsA("RigidConstraint") then
		local a0, a1 = weld.Attachment0, weld.Attachment1
		local att = if a0 and a0.Parent == handle then a1 else a0
		other = if att then att.Parent else nil
	end
	if other and other:IsA("BasePart") and other ~= handle then
		return other
	end
	for _, att in handle:GetChildren() do
		if att:IsA("Attachment") then
			for _, part in rig do
				local match = part:FindFirstChild(att.Name)
				if match and match:IsA("Attachment") then
					return part
				end
			end
		end
	end
	return nil
end

local function characterCache(): CharCache?
	local char = player.Character
	local c = charCache
	if c and c.char == char then
		if c.dirty then
			c.dirty = false
			table.clear(c.parts)
			table.clear(c.decals)
			table.clear(c.held)
			table.clear(c.body)
			table.clear(c.groupOf)
			local tool = BeamLogic.heldHeater(c.char)
			local handles: { BasePart } = {}
			local rig: { BasePart } = {} -- the body's own parts (an accessory's Handle is worn on one)
			for _, d in c.char:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(c.parts, d)
					local worn = d.Parent ~= nil and d.Parent:IsA("Accoutrement")
					if tool ~= nil and d:IsDescendantOf(tool) then
						table.insert(c.held, d)
					elseif worn then
						table.insert(handles, d)
					elseif HELD_ARM[d.Name] then
						table.insert(c.held, d)
						table.insert(rig, d)
					else
						table.insert(rig, d)
						if d.Transparency < 1 then
							table.insert(c.body, d)
							c.groupOf[#c.body] = #c.body
						end
					end
				elseif d:IsA("Decal") then
					table.insert(c.decals, d)
				end
			end
			-- rev 115: an accessory fades with the part it is worn on (FocusFrame.groupCover); one worn on
			-- the heater's arm fades with the arm
			for _, h in handles do
				local on = wornOn(h, rig)
				if on and HELD_ARM[on.Name] then
					table.insert(c.held, h)
				elseif h.Transparency < 1 then
					table.insert(c.body, h)
					local at = if on then table.find(c.body, on) else nil
					c.groupOf[#c.body] = if at then c.groupOf[at] else #c.body
				end
			end
			c.src = nil
		end
		return c
	end
	dropCharCache()
	if not char then
		return nil
	end
	local made: CharCache = {
		char = char,
		guideVisible = {},
		guideCover = RaycastParams.new(),
		conns = {},
		dirty = true,
		parts = {},
		decals = {},
		held = {},
		body = {},
		groupOf = {},
		src = nil,
	}
	made.guideCover.FilterType = Enum.RaycastFilterType.Include
	local function mark()
		made.dirty = true
	end
	table.insert(made.conns, char.DescendantAdded:Connect(mark))
	table.insert(made.conns, char.DescendantRemoving:Connect(mark))
	charCache = made
	return characterCache()
end

-- The player's own character stays visible in Thaw focus (owner 2026-12-04: "while thawing my own
-- character model is not visible"): it stands beside the face, the camera frames it over its
-- shoulder. Clear a first-person fade left from before focus (the camera now stands well away).
local function showCharacter()
	local c = characterCache()
	if not c then
		return
	end
	for _, p in c.parts do
		p.LocalTransparencyModifier = 0
	end
	for _, d in c.decals do
		d.LocalTransparencyModifier = 0
	end
end

-- Where the beam starts and how it looks (BeamLogic.source in the worn look, STY-01: the server's
-- BeamLook attribute, read on every call), recomputed only when the character, its parts or the look
-- changed (BeamLogic.cachedSource; spec rev 149).
local function beamSource(): BeamLogic.Source
	local look = player:GetAttribute(BEAM_LOOK)
	local c = characterCache()
	if not c then
		return BeamLogic.withLook(BeamLogic.source(nil), look)
	end
	return BeamLogic.cachedSource(c, c.char, look)
end

-- Where the beam starts now (the held heater's Tip, else the hand), or nil.
local function nozzleAt(): Vector3?
	local src = beamSource()
	return if src.tip then src.tip.WorldPosition elseif src.hand then src.hand.Position else nil
end

-- Character controls on or off. The current engine layout keeps the PlayerModule in StarterPlayer and
-- takes `ControlModule.Enabled` through `require("@rbx/PlayerModule")` (its ControlModule:Enable and
-- Disable are deprecated and only warn). Requiring the StarterPlayer.PlayerModule instance from a game
-- script returns a separate copy the engine never reads (Studio test, docs/LESSONS.md). The legacy
-- layout copies the module into PlayerScripts with GetControls().
local controlsPath = "none" -- which route setControls took last (BeamQA "state")
local function setControls(on: boolean)
	local ok, mod = pcall(function(): any
		return (require :: any)("@rbx/PlayerModule")
	end)
	local api = if ok and type(mod) == "table" then mod.ControlModule else nil
	if type(api) == "table" and type(api.Enabled) == "boolean" then
		api.Enabled = on
		controlsPath = "rbx"
		return
	end
	controlsPath = "no rbx: " .. tostring(mod)
	local ps = player:FindFirstChild("PlayerScripts")
	local legacy = ps and ps:FindFirstChild("PlayerModule")
	if legacy and legacy:IsA("ModuleScript") then
		local okLegacy, legacyMod = pcall(require, legacy)
		if okLegacy and type(legacyMod) == "table" and (legacyMod :: any).GetControls then
			controlsPath = "legacy"
			local c = (legacyMod :: any):GetControls()
			if on then
				c:Enable()
			else
				c:Disable()
			end
		end
	end
end

local function root(): BasePart?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- Thaw reach from the block's surface (owner 2026-12-04: walk up to the block): a thaw starts within
-- IceLogic.REACH and keeps going within REACH_KEEP (`started`); the server allows REACH_SLACK more.
local function inRange(part: BasePart, started: boolean?): boolean
	local r = root()
	return r ~= nil and IceLogic.inReach(part.CFrame, part.Size, r.Position, started == true)
end

-- The trace face's world point for face units `p`, `out` studs in front of it.
local function toWorld(f: Focus, p: Vector2, out: number?): Vector3
	return FocusFrame.toWorld(f.face, p, out or 0.06)
end

-- Screen point -> face units on the trace face, or nil when the ray misses its plane. `view`: the
-- camera the pointer is aimed with (`aimView`: the view as drawn, its shake included, rev 161e). The ray
-- meets the plane the lines' cores are drawn on (ThawGlaze.OUT_CORE in front of the face):
-- on the face itself the pointer sat up to 4 px off the drawn line at a slanted view (Studio
-- 2026-12-04, a third of the contact's half-width).
local function toFace(f: Focus, screen: Vector2, view: CFrame?): Vector2?
	local cam = Workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(screen.X, screen.Y)
	local origin, dir = ray.Origin, ray.Direction
	if view then
		local rel = view * cam.CFrame:Inverse()
		origin, dir = rel * origin, rel:VectorToWorldSpace(dir)
	end
	local face = f.face
	local denom = dir:Dot(face.n)
	if math.abs(denom) < 1e-4 then
		return nil
	end
	local tHit = (face.centre + face.n * ThawGlaze.OUT_CORE - origin):Dot(face.n) / denom
	if tHit <= 0 then
		return nil
	end
	local rel = origin + dir * tHit - face.centre
	local half = IceLogic.FACE_HALF
	return Vector2.new(rel:Dot(face.u) / face.hw * half, rel:Dot(face.v) / face.hh * half)
end

-- Spec rev 161e: the camera the pointer aims with, the focus camera with the shake it was drawn with
-- (the player aims at what they see: rev 24-124 aimed through the unshaken camera, so the seams jiggled
-- under a still pointer by up to about half a Small block's contact half-width). At rest it is camBase.
local function aimView(f: Focus): CFrame
	return f.camBase * f.shakeOff
end

-- An anchored, non-colliding effect part (not parented: the caller places it, then parents it).
local function fxPart(color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material
	p.Color = color
	return p
end

-- Frame looking from a to b with the face normal as up (X across the seam in the face, Y out of it).
local function segFrame(a: Vector3, b: Vector3, n: Vector3): CFrame
	return if (b - a).Magnitude > 1e-3 then CFrame.lookAt(a, b, n) else CFrame.new(a)
end

-- A point of a melt line (screen-consistent units) at arc length `s`, in face units.
local function linePoint(m: TraceLogic.State, l: TraceLogic.Line, s: number): Vector2
	local xs, ys, cum = l.xs, l.ys, l.cum
	local x, y = xs[#xs], ys[#ys]
	if s <= 0 then
		x, y = xs[1], ys[1]
	else
		for i = 2, #xs do
			if s <= cum[i] then
				local len = cum[i] - cum[i - 1]
				local t = if len > 0 then (s - cum[i - 1]) / len else 0
				x, y = xs[i - 1] + (xs[i] - xs[i - 1]) * t, ys[i - 1] + (ys[i] - ys[i - 1]) * t
				break
			end
		end
	end
	return Vector2.new(x / m.sx, y / m.sy)
end

-- Studs per screen-consistent unit on the trace face (its larger side spans 4 units).
local function studsPerUnit(f: Focus): number
	return math.max(f.face.hw, f.face.hh) / 2
end

-- Px per screen-consistent unit at the focus camera: the view's height over the frustum's height at
-- the face's distance, times the studs per unit.
local function pxPerUnit(f: Focus): number
	local cam = Workspace.CurrentCamera
	-- Size the seam for its destination from the first frame. The walking
	-- camera can be tens of studs back when the reservation arrives.
	local dist = math.max(if f.camTo then (f.camTo.Position - f.face.centre).Magnitude else f.camDist, 1)
	local px = cam.ViewportSize.Y / (2 * math.tan(math.rad(cam.FieldOfView) / 2) * dist)
	return px * studsPerUnit(f)
end

-- Px per screen-consistent unit across the thinnest drawn line of the current layer on the focus
-- camera (FocusFrame.thinPx: the face seen from the side and above, its far part deeper). TRC-02
-- Studio gate 2026-12-05: with the face centre's px per unit (`pxPerUnit`) the 8 px floor drew Small
-- lines 6.9 px thick on a 667 x 375 phone. Measured again only when the camera, layer or view changes.
local function thinPpu(f: Focus): number
	local cam = Workspace.CurrentCamera
	local layer = if f.melt then f.melt.layer else 1
	local h = cam.ViewportSize.Y
	local c = f.thin
	local view = f.camTo or f.camBase
	if c and c.cam == view and c.layer == layer and c.h == h then
		return c.ppu
	end
	local lines: { { Vector2 } } = {}
	local seams: { IceLogic.Seam } = f.thaw.layers[layer] or {}
	for _, seam in seams do
		table.insert(lines, seam.points)
	end
	local px = FocusFrame.thinPx(view, cam.FieldOfView, h, f.face, lines)
	local ppu = if px < math.huge then px * studsPerUnit(f) else math.huge
	f.thin = { cam = view, layer = layer, h = h, ppu = ppu }
	return ppu
end

-- The contact half-width at this view (TraceLogic.contact: half the drawn line, at least MIN_PX, plus
-- TOL_PX x the zone's factor), never above the server's bound for the line's thickness. The px per
-- unit is the thinnest drawn line's (`thinPpu`), so the MIN_PX floor holds there too.
local function updateContact(f: Focus)
	f.ppu = math.min(pxPerUnit(f), thinPpu(f))
	local c = math.min(TraceLogic.contact(f.thick, f.ppu, f.thaw.zone), TraceLogic.serverContact(f.thick, f.thaw.zone))
	f.contact = math.floor(c * 1e4 + 0.5) / 1e4
end

-- The focus effects that live as long as the focus: the ember with its light and heat sparks, and the
-- sparks of a closed line or layer; `buildLayer` draws the lines. `base`: a size for them (studs).
local function newFx(model: Model, base: number, range: number): HeatFx
	local ember = fxPart(WARM, Enum.Material.Neon, Enum.PartType.Ball)
	ember.Name = "Ember"
	ember.Size = Vector3.one * math.max(0.2, base * 2.2)
	ember.Transparency = 1
	ember.Parent = model
	local light = Instance.new("PointLight")
	light.Color = WARM
	light.Range = range
	light.Brightness = 2
	light.Enabled = false
	light.Parent = ember
	-- heat sparks at the ember while it melts (rev 66): warm, short-lived embers that drift up. Sized
	-- for phone readability. Leave the wet edge clear of lingering sparks.
	local heat = Instance.new("ParticleEmitter")
	heat.Enabled = false
	heat.Rate = 26
	heat.Lifetime = NumberRange.new(0.19, 0.38)
	heat.Speed = NumberRange.new(1.5, 3.5)
	heat.SpreadAngle = Vector2.new(70, 70)
	heat.Drag = 3
	heat.Acceleration = Vector3.new(0, 4, 0)
	heat.LightEmission = 0.35 -- additive light over white ice washes the colour out
	local sparkSize = math.max(0.22, base * 1.9)
	heat.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sparkSize),
		NumberSequenceKeypoint.new(0.6, sparkSize * 0.75),
		NumberSequenceKeypoint.new(1, 0),
	})
	heat.Color = ColorSequence.new(SPARK, WARM)
	heat.Parent = ember
	-- a closed line or layer: one emitter, moved there and burst
	local sparkAt = fxPart(WARM, Enum.Material.SmoothPlastic)
	sparkAt.Name = "Sparks"
	sparkAt.Transparency = 1
	sparkAt.Size = Vector3.one * 0.2
	local sparks = Instance.new("ParticleEmitter")
	sparks.Enabled = false
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.25, 0.5)
	sparks.Speed = NumberRange.new(3, 7)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 5
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.max(0.12, base)),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Color = ColorSequence.new(ThawGlaze.FLASH, WARM)
	sparks.Parent = sparkAt
	sparkAt.Parent = model
	-- rev 125: the miss glow at the beam point (ThawFeel.missGlow), a flat disc on the face
	local miss = fxPart(ThawFeel.MISS_COLOR, Enum.Material.Neon, Enum.PartType.Cylinder)
	miss.Name = "Miss"
	miss.Size = Vector3.new(0.02, 0.3, 0.3)
	miss.Transparency = 1
	miss.Parent = model
	local missLight = Instance.new("PointLight")
	missLight.Color = ThawFeel.MISS_COLOR
	missLight.Range = math.max(2, range * 0.5)
	missLight.Brightness = 0
	missLight.Enabled = false
	missLight.Parent = miss
	local layer = Instance.new("Model")
	layer.Name = "Layer"
	return {
		model = layer,
		layer = 0,
		lines = {},
		thick = base,
		cam = nil,
		viewH = 0,
		ember = ember,
		light = light,
		heat = heat,
		sparkAt = sparkAt,
		sparks = sparks,
		dwellShown = -1,
		dwellAt = nil,
		emberHold = BeamLogic.emberHold(),
		miss = miss,
		missLight = missLight,
		easing = {},
		sideActive = {},
		low = false,
		trail = {},
		cut = ThawStroke.new(),
	}
end

-- The drawn line width (studs): spec rev 105, one width for the whole layer, the drawn part of the
-- contact (`updateContact`): Config/Trace THICK, at least MIN_PX on screen where the view has the fewest
-- px per unit across a line (f.ppu), never wider than the contact (FocusFrame.lineUnits). So the beam on
-- the drawn line is on it and the corridor reaches past the drawn edge only by TOL_PX. A view under
-- PX_MIN px per unit (the smallest Small face on a 667 x 375 phone: 23.7) still gets MIN_PX: only the
-- contact clamps to the server's bound, and it covers that.
local function drawnThick(f: Focus): number
	return FocusFrame.lineUnits(f.thick, math.max(f.ppu, 1), Trace.MIN_PX, f.contact, Trace.DRAWN_MAX) * studsPerUnit(f)
end

-- Draws the current layer's lines (rev 69; rev 115, owner 2026-12-05: where a crack line turns its
-- pieces must join cleanly, not stack): each line is cut into straight pieces at its melt samples'
-- bounds and at its bends (SeamGeom.pieces), every piece exactly as long as its part of the line, so no
-- two overlap along it, with a round joint as wide as the line at both ends and at every bend: one
-- outline with rounded corners, the shape the hit test measures. Rev 105 drew one rectangle per sample,
-- each a quarter width longer at both ends: at a bend they fanned out like scales, with notches between.
-- Each piece and joint has a dark rim as wide as the line is drawn (Config/Trace THICK of the face, at
-- least MIN_PX on screen, the same for every line) and a pale core half as wide. Built when the layer
-- appears; the previous layer's parts go.
local function buildLayer(f: Focus, fade: boolean?, resize: boolean?)
	local fx = f.fx
	local m = f.melt
	if fade then
		-- rev 125: the burst layer dissolves over ThawFeel.FADE_TIME while the next one forms (its
		-- BURST_GRACE); a layer of many parts just goes
		local old = fx.model
		local parts = old:GetDescendants()
		if #parts <= BeamController.FADE_PARTS then
			local info = TweenInfo.new(ThawFeel.FADE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			for _, d in parts do
				if d:IsA("BasePart") then
					TweenService:Create(d, info, { Transparency = 1 }):Play()
				end
			end
			task.delay(ThawFeel.FADE_TIME + 0.05, function()
				old:Destroy()
			end)
		else
			old:Destroy()
		end
	else
		fx.model:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Layer"
	local previousLines = if resize and fx.layer == m.layer then fx.lines else nil
	fx.model, fx.layer, fx.lines = model, m.layer, {}
	table.clear(fx.sideActive)
	table.clear(fx.trail)
	updateContact(f) -- includes the layer restored by the server or just reached
	fx.thick = drawnThick(f)
	-- the ember a little wider than the line (rev 105: lines are drawn wider, 1.6 x made it a blob)
	fx.ember.Size = Vector3.one * math.max(0.18, fx.thick * 1.2)
	local n, u = f.face.n, f.face.u
	-- every piece as wide as the contact's drawn part: at least MIN_PX on screen at the thinnest drawn
	-- line (f.ppu), so at least that everywhere on the face
	local w = fx.thick
	local lift = n * (ThawGlaze.OUT_CORE - ThawGlaze.OUT_RIM)
	fx.cam, fx.viewH = f.camTo or f.camBase, Workspace.CurrentCamera.ViewportSize.Y
	-- spec rev 161: side cracks (Logic/SideCracks), the same for this block, layer and line every time
	local lines = BeamLogic.layerLines(m)
	local seed = f.part:GetAttribute("Seed")
	local low = SettingsController.shown("lowFx") == true
	fx.low = low
	if #lines == 0 then
		table.clear(fx.easing)
		model.Parent = f.model
		return
	end
	-- Narrow matte channel and a hairline of rime at the root. Low keeps the
	-- contrasting channel only. Both sit beneath the main cut at the join.
	local sideW = SideCracks.width(w)
	local function sidePart(width: number, glint: boolean?): Part
		local p = fxPart(if glint then ThawGlaze.RIME else ThawGlaze.CHANNEL, Enum.Material.SmoothPlastic)
		p.Name = if glint then "SideRime" else "SideCrack"
		p.Size = Vector3.new(width, if glint then 0.01 else 0.02, 0.01)
		p.Transparency = 1
		p.Parent = model
		return p
	end
	for k, l in lines do
		local lfx: LineFx =
			{ strokes = {}, w = {}, sealed = {}, shown = {}, at = os.clock(), closed = false, dim = false, side = {} }
		if previousLines and previousLines[k] then
			lfx.sealed = previousLines[k].sealed
		end
		local samples = #l.melt
		for j = 1, samples do
			lfx.strokes[j], lfx.w[j], lfx.shown[j] = {}, w, -1
		end
		local pieces, joints = SeamGeom.pieces(l.xs, l.ys, l.cum, l.h, samples)
		for _, pc in pieces do
			local a = toWorld(f, Vector2.new(pc.ax / m.sx, pc.ay / m.sy), ThawGlaze.OUT_RIM)
			local b = toWorld(f, Vector2.new(pc.bx / m.sx, pc.by / m.sy), ThawGlaze.OUT_RIM)
			local len = (b - a).Magnitude
			if len > 1e-3 then -- shorter: a sliver nobody sees
				local frame = segFrame((a + b) / 2, b, n)
				local rim = fxPart(SideCracks.RIM_PART.color, SideCracks.RIM_PART.material)
				rim.Size = Vector3.new(w, SideCracks.RIM_PART.depth, len)
				rim.CFrame = frame
				rim.Parent = model
				local core = fxPart(ThawGlaze.CORE, Enum.Material.Neon)
				core.Size = Vector3.new(w * 0.5, 0.02, len)
				core.CFrame = frame + lift
				core.Parent = model
				table.insert(lfx.strokes[pc.j], { rim = rim, core = core, round = false })
			end
		end
		for _, jt in joints do
			-- a Cylinder's axis is its X: along the face normal, so the disc lies on the face
			local disc = CFrame.fromMatrix(toWorld(f, Vector2.new(jt.x / m.sx, jt.y / m.sy), ThawGlaze.OUT_RIM), n, u)
			local rim = fxPart(SideCracks.RIM_PART.color, SideCracks.RIM_PART.material, Enum.PartType.Cylinder)
			rim.Size = Vector3.new(SideCracks.RIM_PART.depth, w, w)
			rim.CFrame = disc
			rim.Parent = model
			local core = fxPart(ThawGlaze.CORE, Enum.Material.Neon, Enum.PartType.Cylinder)
			core.Size = Vector3.new(0.02, w * 0.5, w * 0.5)
			core.CFrame = disc + lift
			core.Parent = model
			table.insert(lfx.strokes[jt.j], { rim = rim, core = core, round = true })
		end
		fx.lines[k] = lfx
		-- A single press breaks this entire face. No gradual melt to sprout side cracks.
		if TraceLogic.shatterReady(m) then
			continue
		end
		for _, c in SideCracks.forLine(m, f.thaw.layers, if type(seed) == "number" then seed else 0, m.layer, k, low) do
			local function at(x: number, y: number): Vector3
				return toWorld(f, Vector2.new(x / m.sx, y / m.sy), OUT_SIDE)
			end
			-- rev 161e: one part per piece, the tip piece SIDE_TAPER as wide
			local sfx: SideFx = {
				j = c.j,
				a = sidePart(sideW),
				b = sidePart(sideW * Trace.SIDE_TAPER),
				glint = if low then nil else sidePart(math.max(0.01, sideW * 0.32), true),
				root = at(c.rx, c.ry),
				kink = at(c.kx, c.ky),
				tip = at(c.tx, c.ty),
				from = nil,
				shownT = -1,
				shownA = 1,
			}
			local list = lfx.side[c.j]
			if list then
				table.insert(list, sfx)
			else
				lfx.side[c.j] = { sfx }
			end
		end
	end
	model.Parent = f.model
end

-- Spec rev 161: draws a side crack `t` of its length out from its root, `alpha` see-through (rev 161e:
-- one part per piece, as its seam's rim).
local function drawSide(f: Focus, c: SideFx, t: number, alpha: number)
	local la = (c.kink - c.root).Magnitude
	local lb = (c.tip - c.kink).Magnitude
	local d = t * (la + lb)
	local n = f.face.n
	local function piece(p: Part, from: Vector3, to: Vector3, len: number, full: number)
		if len <= 1e-3 or alpha >= 1 then
			p.Transparency = 1
			return
		end
		local tip = from + (to - from) * (len / full)
		p.Size = Vector3.new(p.Size.X, p.Size.Y, len)
		p.CFrame = segFrame((from + tip) / 2, tip, n)
		p.Transparency = alpha
	end
	piece(c.a, c.root, c.kink, math.min(d, la), la)
	piece(c.b, c.kink, c.tip, math.max(0, d - la), lb)
	local glint = c.glint
	if glint then
		if c.a.Transparency < 1 then
			glint.Size = Vector3.new(glint.Size.X, 0.01, c.a.Size.Z)
			glint.CFrame = c.a.CFrame + n * 0.017
			glint.Transparency = SideCracks.RIME_ALPHA
		else
			glint.Transparency = 1
		end
	end
	c.shownT, c.shownA = t, alpha
end

-- Spec rev 161h: one paint of side crack `c` of line k for the melt its sample shows (`mv`; SideCracks.frame:
-- shown on this paint once its sample melts, hidden again when a traceSync rolls the melt back; `atOnce`:
-- the layer's first paint or Low effects, full length). Kept in `sideActive` while it still grows.
local function stepSide(f: Focus, c: SideFx, k: number, mv: number, now: number, atOnce: boolean, reduced: boolean)
	local t, alpha, settled = SideCracks.frame(c, mv, now, atOnce, reduced)
	if t ~= c.shownT or alpha ~= c.shownA then
		drawSide(f, c, t, alpha)
	end
	if settled then
		f.fx.sideActive[c] = nil
	else
		f.fx.sideActive[c] = k
	end
end

-- Spec rev 161: every side crack still growing (SideCracks.look; rev 161h: START of it shows on the paint
-- its sample melts, `paintLine`, the rest over GROW; Reduced Motion and Low effects: all at once), once a
-- frame.
local function paintSide(f: Focus)
	local fx = f.fx
	if next(fx.sideActive) == nil then
		return
	end
	local now = os.clock()
	local reduced = GuiService.ReducedMotionEnabled
	for c, k in fx.sideActive do
		local lfx = fx.lines[k]
		stepSide(f, c, k, if lfx then lfx.shown[c.j] else -1, now, false, reduced)
	end
end

-- A cleared sample stays matte until the entire seam releases. Only samples whose melt
-- changed are touched. Returns whether the line has just closed (true once) and how many of its
-- samples closed now (the client pops a few sparks there, owner 2026-12-04: show the melt). `final`
-- (rev 161h): the layer has just burst and dissolves, so every sample shows its melt as it is (no reveal
-- or easing) and the side cracks show at full length at once.
local function paintLine(f: Focus, k: number, final: boolean?): (boolean, number)
	local lfx = f.fx.lines[k]
	local lines = f.melt.layers[f.fx.layer]
	local l = lines and lines[k]
	if not lfx or not l then
		return false, 0
	end
	-- ZON-09: a rite block's unlit line is drawn faint; when it lights, every sample is drawn again.
	-- Spec rev 161b (F-g): so is a line another player holds on a shared block (the beam does nothing
	-- there for this player), until the hold ends
	local dim = TraceLogic.dim(f.melt, k) or TraceLogic.held(f.melt, k)
	local relit = lfx.dim ~= dim
	lfx.dim = dim
	local opened = 0
	-- spec rev 125: what the block already had when focus started grows in (ThawFeel.reveal); a re-sync's
	-- small correction on a line the beam is not on eases (ThawFeel.ease), a large one snaps
	local now = os.clock()
	local dt = now - lfx.at
	lfx.at = now
	local reveal = ThawFeel.reveal(now - f.revealAt)
	local own = f.melt.hit == k
	local easing = false
	local lowFx = SettingsController.shown("lowFx") == true
	local reduced = GuiService.ReducedMotionEnabled
	local touched = f.fx.cut.hand ~= nil and f.melt.dirty[l] == true and (final == true or not dim)
	local detached = TraceLogic.lineClosed(l)
	local smallGap = not dim and SideCracks.shortGaps(l)
	-- Defer the hint until the beam leaves. A clean pass never flares before the cut.
	local lastSpots = smallGap and (not own or lfx.lastSpots == true)
	if smallGap and not lastSpots then
		easing = true
	end
	local spotsChanged = lfx.lastSpots ~= lastSpots
	lfx.lastSpots = lastSpots
	for j, target in l.melt do
		local localCut, pinned = ThawStroke.seal(lfx.sealed, j, target >= Trace.CLOSED, touched)
		local mv = target
		if final or pinned or target >= Trace.CLOSED then
			mv = target
		elseif reveal < 1 and not own then
			-- (the line under the beam shows its melt at once: the player's own strokes never lag)
			mv = target * reveal
		elseif lfx.shown[j] >= 0 and lfx.shown[j] ~= target then
			mv = ThawFeel.ease(lfx.shown[j], target, dt, own)
		end
		if mv ~= target then
			easing = true
		end
		if relit or lfx.closed ~= detached or lfx.shown[j] ~= mv or (spotsChanged and mv < Trace.CLOSED) then
			local w = lfx.w[j]
			local previous = lfx.shown[j]
			local fresh = mv >= Trace.CLOSED and previous >= 0 and previous < Trace.CLOSED
			if fresh then
				opened += 1
			end
			-- spec rev 161: its side cracks. Rev 161h (owner: "If I clear a big crack instantly, the small
			-- side cracks appear with a delay of half a second to one second"): drawn in this paint, the one
			-- that draws the seam's melt under them (the client's own melt, never waiting for the server),
			-- START of their length at once and the rest over GROW (`paintSide`); on the first paint of a
			-- layer (a new framing, the focus start, a traceSync) or on Low effects all of it at once; hidden
			-- again when the melt shown falls back under SHOW (a traceSync rolled it back)
			local cracks = lfx.side[j]
			if cracks then
				local instant = lfx.shown[j] < 0 or lowFx or final == true
				for _, c in cracks do
					stepSide(f, c, k, if detached then 0 else mv, now, instant, reduced)
				end
			end
			lfx.shown[j] = mv
			-- Open strokes use the beam widths. Cleared pieces and their joints share one matte groove.
			local rw, rt, cw, ct = SideCracks.sampleLook(mv, w, dim, lastSpots)
			for _, st in lfx.strokes[j] do
				if mv >= Trace.CLOSED then
					-- A replay, initial reveal or a helper's update shows a settled cut.
					if localCut and not st.round then
						local rim = st.rim
						ThawStroke.consider(
							f.fx.cut,
							rim.Position - f.face.n * ThawGlaze.OUT_RIM,
							rim.CFrame.LookVector,
							rim.Size.Z
						)
					end
					if detached then
						f.fx.trail[st] = nil
						st.rim.Transparency, st.core.Transparency = 1, 1
					else
						ThawGlaze.cut(f.fx.trail, st, w, if localCut and not lowFx and not reduced then now else nil)
					end
					continue
				elseif previous >= Trace.CLOSED then
					ThawGlaze.undo(f.fx.trail, st, SideCracks.RIM_PART.color, ThawGlaze.CORE)
				end
				if mv > 0 or previous > 0 then
					local heat = if dim or mv >= Trace.CLOSED then 0 else mv
					st.rim.Color = SideCracks.RIM_PART.color:Lerp(ThawGlaze.WATER, heat)
					st.core.Color = ThawGlaze.CORE:Lerp(ThawGlaze.FLASH, math.min(1, heat * 1.6))
				end
				-- Keep the rounded tip even during the last 40% of heating a bend.
				-- Only unlit or reserved traces need to suppress the overlapping disc.
				local hide = detached or (st.round and dim)
				ThawGlaze.setWidth(st.rim, st.round, rw)
				st.rim.Transparency = if hide then 1 else rt
				ThawGlaze.setWidth(st.core, st.round, cw)
				st.core.Transparency = if hide then 1 else ct
			end
		end
	end
	if easing then
		f.fx.easing[k] = true
	else
		f.fx.easing[k] = nil
	end
	local justClosed = detached and not lfx.closed
	lfx.closed = detached
	return justClosed, opened
end

-- Every line of the drawn layer, silently (focus start, a re-sync): no sparks for lines already closed.
local function paintAll(f: Focus)
	for k in f.fx.lines do
		paintLine(f, k)
	end
end

-- The ember sits on the contact while the beam melts (rev 69: heat only right where the beam is) and
-- pulses in brightness; hidden, with its light and heat sparks, once nothing melts. While the line
-- warms up (`warming`: contact gathered on an open spot, nothing melting yet; Config/Trace WARMUP) it
-- shows faint and still, with a dim light and no sparks, so a swipe shows the heat is gathering (Codex
-- audit 2026-12-04 #1); never on a closed spot. Spec rev 121: a frame that melts nothing keeps the last
-- state and dwell bar where they were for BeamLogic.EMBER_HOLD (a held beam melts on some frames and not
-- on the next, and the ember, its light and sparks blinked with it).
local function placeEmber(f: Focus, melting: boolean, warming: boolean, now: number): BeamLogic.EmberState
	local fx = f.fx
	local m = f.melt
	-- the ember's state and the dwell cue (BeamLogic.ember): only while the beam warms or melts an open
	-- spot, the bar while that spot is not open yet, in steps of 2 %; never on a closed line
	local lines = m.layers[m.layer]
	local hit = if lines and lines[m.hit] then m.hit else 0
	local live: BeamLogic.EmberState, liveShown: number =
		BeamLogic.ember(melting, warming, hit, if melting or warming then TraceLogic.spotShare(m) else nil)
	local state, shown, fresh = BeamLogic.holdEmber(fx.emberHold, live, liveShown, now)
	if shown ~= fx.dwellShown then
		fx.dwellShown = shown
		local ui = dwellUi
		if ui and shown >= 0 then
			ui.fill.Size = UDim2.fromScale(shown, 1)
		end
	end
	if fresh and lines then
		-- a live state: the ember moves to this frame's contact (BeamLogic.ember: `hit` is a line)
		local at = toWorld(f, linePoint(m, lines[hit], m.hitS), OUT_MARK)
		fx.dwellAt = at
		fx.ember.CFrame = CFrame.new(at)
	elseif state == "off" then
		fx.dwellAt = nil
	end
	if state == "warm" then
		fx.ember.Transparency = 0.7
		fx.light.Brightness = 0.6
		fx.light.Enabled = true
		fx.heat.Enabled = false
	elseif state == "hot" then
		local pulse = 0.5 + 0.5 * math.sin(now * 10)
		fx.ember.Transparency = 0.25 * pulse
		local show = SettingsController.shown("lowFx") ~= true and not GuiService.ReducedMotionEnabled
		local upgraded = beamTier >= 2 and show
		fx.light.Brightness = (if upgraded then 2.1 else 1.5) + pulse
		fx.light.Enabled = true
		if upgraded and not fx.heat.Enabled then
			fx.heat:Emit(5)
		end
		fx.heat.Enabled = show
	elseif fx.ember.Transparency < 1 or fx.heat.Enabled or fx.light.Enabled then
		fx.ember.Transparency = 1
		fx.light.Enabled = false
		fx.heat.Enabled = false
	end
	-- Bounded even when the beam has already left the seam.
	local pulse = 1 - (now - f.pulseAt) / BeamController.PULSE
	if pulse > 0 then
		fx.light.Enabled = true
		fx.light.Brightness = (if state == "off" then 0 else fx.light.Brightness) + 3 * pulse
	end
	return state :: BeamLogic.EmberState
end

-- Spec rev 125 (owner 2026-12-06: "I aimed past the crack and it does not register that I missed",
-- "bring back the red-orange circle"): while the beam is on the ice off every seam of a block with an
-- overheat meter, a red-orange disc sits at the beam point from the first frame, growing bigger and
-- redder with the meter (ThawFeel.missGlow: held through a wobble at a seam's edge, eased out), and a
-- strained hum ("the laser cannot pierce the ice") grows with it, with one sharper warning as the meter
-- crosses ThawFeel.WARN_AT. Not during a new layer's burst grace (nothing costs then) or on a melted-out
-- block. Spec rev 149: cleared ice (a closed line or stretch) is a miss too (TraceLogic.inCorridor).
local function missFeedback(f: Focus, p: Vector2?, dt: number)
	local m = f.melt
	local meter = m.meter
	local miss = p ~= nil
		and meter ~= nil
		and not meter.over
		and m.grace <= 0
		and not TraceLogic.complete(m)
		and not TraceLogic.inCorridor(m, p.X, p.Y)
	local share = if meter then OverheatLogic.fraction(meter) else nil
	local shown, size, color = ThawFeel.missGlow(f.glow, miss, share, dt)
	local fx = f.fx
	if shown > 0.01 then
		if p then
			fx.miss.CFrame = CFrame.fromMatrix(toWorld(f, p, OUT_MARK), f.face.n, f.face.u)
		end
		local d = math.max(fx.thick, 0.05) * size
		fx.miss.Size = Vector3.new(0.02, d, d)
		fx.miss.Color = color
		fx.miss.Transparency = 1 - shown * (0.55 + 0.4 * f.glow.level)
		fx.missLight.Color = color
		fx.missLight.Brightness = shown * (0.5 + 2.5 * f.glow.level)
		fx.missLight.Enabled = true
	elseif fx.miss.Transparency < 1 then
		fx.miss.Transparency = 1
		fx.missLight.Enabled = false
	end
	local vol, pitch, warn = ThawFeel.strain(f.strain, miss, share, dt)
	if vol > 0.01 and not f.strainSound then
		f.strainSound = Sfx.play("beam_strain", nil, 0, 0)
	end
	local st = f.strainSound
	if st then
		pcall(function()
			st.Volume = Sfx.volume("beam_strain") * vol
			st.PlaybackSpeed = pitch
		end)
	end
	if warn then
		Sfx.play("overheat_warn", nil, 0)
	end
end

-- The dwell cue for this frame's camera (after the shake): GAP px over the ember (under it near the HUD
-- band), inside the safe area, hidden while nothing fills or the contact is behind the camera.
local function placeDwell(f: Focus)
	local ui = dwellUi
	if not ui then
		return
	end
	local fx = f.fx
	local at = if fx.dwellShown >= 0 then fx.dwellAt else nil
	local c: Vector2? = nil
	if at then
		local cam = Workspace.CurrentCamera
		local pt = cam:WorldToViewportPoint(at)
		-- the field of view spans the full screen (Creator Docs, Camera.ViewportSize), the host's height
		local h = ui.host.AbsoluteSize.Y
		local r = DwellCue.radiusPx(fx.ember.Size.X / 2, pt.Z, if h > 0 then h else cam.ViewportSize.Y, cam.FieldOfView)
		c = DwellCue.placeIn(pt, r, {
			full = ui.origin.AbsolutePosition,
			view = ui.view.AbsolutePosition,
			safePos = ui.safe.AbsolutePosition,
			safeSize = ui.safe.AbsoluteSize,
			band = HudController.topBandBottom(),
		})
	end
	ui.bar.Visible = c ~= nil
	if c then
		ui.bar.Position = UDim2.fromOffset(c.X, c.Y)
	end
end

-- The points along the drawn layer's open lines (FocusFrame.alongLines), rebuilt only when the set of
-- open lines changes.
local function openPoints(f: Focus): { Vector3 }
	local key = BeamLogic.openKey(f.melt)
	local cache = f.heldPts
	if cache and cache.key == key then
		return cache.pts
	end
	local polys = BeamLogic.openLines(f.melt)
	local pts = FocusFrame.alongLines(f.face, polys, FocusFrame.HELD_STEP, ThawGlaze.OUT_CORE)
	f.heldPts = { key = key, pts = pts }
	return pts
end

-- The held heater and the arm holding it fade while they cover the beam's point or any open line of the
-- drawn layer on this frame's camera (FocusFrame.covers). Studio full-matrix QA 2026-12-05 P3: on a wide
-- face they covered the leftmost line; round 7 S7 (TRC-02 final gate, desktop): with nothing traced the
-- nozzle covered the first ~16 px of a fresh line, because only the beam's point and the traced line
-- counted. Eased both ways; this client only (LocalTransparencyModifier). The beam is not faded, so its
-- origin at the nozzle still reads.
local function fadeHeld(f: Focus, p: Vector2?, dt: number)
	local c = characterCache()
	if not c then
		return
	end
	local want = 0
	local char = c.char
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	local tip = nozzleAt()
	if #c.held > 0 and hand and hand:IsA("BasePart") and tip then
		local upper = char:FindFirstChild("RightUpperArm")
		local shoulder = if upper and upper:IsA("BasePart")
			then upper.Position
			else hand.Position + Vector3.yAxis * hand.Size.Y / 2
		local segs = { { shoulder, hand.Position }, { hand.Position, tip } }
		local cam = Workspace.CurrentCamera
		local fov, radius = cam.FieldOfView, FocusFrame.HELD_RADIUS
		if
			(p and FocusFrame.covers(cam.CFrame, fov, segs, radius, { toWorld(f, p, ThawGlaze.OUT_CORE) }))
			or FocusFrame.covers(cam.CFrame, fov, segs, radius, openPoints(f))
		then
			want = FocusFrame.HELD_FADE
		end
	end

	-- The grip-to-nozzle segment misses wide barrels, raised fins and animated attachments.
	-- Check the visible held parts against the same sight lines as the body, as one group.
	local cache = f.bodyPts
	if want == 0 and cache and #c.held > 0 then
		local cam = Workspace.CurrentCamera
		local vp = cam.ViewportSize
		local boxes: { FocusFrame.Box } = {}
		for _, part in c.held do
			if part.Transparency < 1 then
				table.insert(boxes, { cf = part.CFrame, half = part.Size / 2 })
			end
		end
		local covered = FocusFrame.covering(
			cam.CFrame,
			cam.FieldOfView,
			if vp.Y > 0 then vp.X / vp.Y else 16 / 9,
			f.face,
			boxes,
			cache.pts
		)
		if table.find(covered, true) then
			want = FocusFrame.HELD_FADE
		end
	end
	local cur = f.heldFade
	local step = FocusFrame.HELD_EASE * dt
	local nxt = cur + math.clamp(want - cur, -step, step)
	f.heldFade = nxt
	if nxt > 0 or cur > 0 then
		-- every frame while faded: a heater swapped mid-focus fades too
		for _, part in c.held do
			part.LocalTransparencyModifier = nxt
		end
	end
end

-- A character part's fade, with its decals (the face on the head).
local function setBodyFade(part: BasePart, k: number)
	part.LocalTransparencyModifier = k
	for _, d in part:GetChildren() do
		if d:IsA("Decal") then
			d.LocalTransparencyModifier = k
		end
	end
end

-- The rest of the character fades where it lies over the face (Studio gate S2 after round 4: on a phone
-- it covered the face's lower-left corner, 2 px from a line; FocusFrame.covering): each part over the
-- face's grid or a line of the drawn layer eases to BODY_FADE, the others stay solid; eased both ways
-- at HELD_EASE. Rev 115: an accessory and the part it is worn on fade together (FocusFrame.groupCover;
-- the head faded alone left solid hair and glasses floating on a ghost head). The held heater and its
-- arm keep `fadeHeld`'s rule (the beam's point or an open line).
local function fadeBody(f: Focus, dt: number)
	local c = characterCache()
	if not c then
		return
	end
	local m = f.melt
	local cache = f.bodyPts
	if not cache or cache.layer ~= m.layer then
		local pts = FocusFrame.viewPoints(f.face, 0.95, ThawGlaze.OUT_CORE)
		local lines: { TraceLogic.Line } = m.layers[m.layer] or {}
		for _, l in lines do
			local n = math.max(2, math.ceil(l.length / 0.25))
			for i = 0, n do
				table.insert(pts, toWorld(f, linePoint(m, l, l.length * i / n), ThawGlaze.OUT_CORE))
			end
		end
		cache = { layer = m.layer, pts = pts }
		f.bodyPts = cache
	end
	local cam = Workspace.CurrentCamera
	local vp = cam.ViewportSize
	local boxes: { FocusFrame.Box } = table.create(#c.body)
	for i, part in c.body do
		boxes[i] = { cf = part.CFrame, half = part.Size / 2 }
	end
	local over = FocusFrame.groupCover(
		FocusFrame.covering(
			cam.CFrame,
			cam.FieldOfView,
			if vp.Y > 0 then vp.X / vp.Y else 16 / 9,
			f.face,
			boxes,
			(cache :: { layer: number, pts: { Vector3 } }).pts
		),
		c.groupOf
	)
	local step = FocusFrame.HELD_EASE * dt
	for i, part in c.body do
		local want = if over[i] then FocusFrame.BODY_FADE else 0
		local cur = f.bodyFade[part] or 0
		if cur ~= want then
			local nxt = cur + math.clamp(want - cur, -step, step)
			setBodyFade(part, nxt)
			if nxt > 0 then
				f.bodyFade[part] = nxt
			else
				f.bodyFade[part] = nil
			end
		end
	end
end

-- Sparks burst at a point on the face (a closed line: where it closed; a layer: its centre).
local function burst(f: Focus, at: Vector3, count: number)
	if count <= 0 then
		return
	end
	f.fx.sparkAt.CFrame = CFrame.new(at)
	f.fx.sparks:Emit(count)
end

local function paintMelt(f: Focus)
	local m = f.melt
	local cut = f.fx.cut
	local quiet = SettingsController.shown("lowFx") == true or GuiService.ReducedMotionEnabled
	local seed = f.part:GetAttribute("Seed")
	local prior = f.shellFx
	local removed = if prior and prior.melt == m then prior.removed else math.huge
	f.shellFx = ThawShell.step(
		f.shellFx,
		f.model,
		f.face,
		IceController.visualFor(f.part),
		m,
		cut.hand,
		quiet,
		os.clock(),
		f.thaw.layers,
		if type(seed) == "number" then seed else 0
	)
	-- One stronger beat replaces the seam beat when the same stroke actually sheds ice.
	if prior and f.shellFx == prior and cut.hand and not quiet and prior.removed > removed then
		f.chipAt = os.clock()
	end
	if next(f.fx.trail) then
		ThawGlaze.step(f.fx.trail, f.fx.thick, os.clock(), quiet)
	end
	if m.burst > 0 or f.fx.layer ~= m.layer then
		local split = m.burst > 0 and f.fx.layer > 0
		if split then
			-- spec rev 161h: the lines that closed the layer are drawn cleared, with their side cracks, before
			-- it dissolves (before, the burst frame went straight to the next layer: the last line's last
			-- samples faded out as they were before they closed, and their cracks never showed)
			for k in f.fx.lines do
				paintLine(f, k, true)
			end
			local point = cut.at
			burst(f, (point or f.face.centre) + f.face.n * OUT_MARK, if point then 12 else 30)
			if
				point
				and not quiet
				and not (f.thaw.shell > 0 and f.fx.layer <= f.thaw.shell and m.layer > f.thaw.shell)
			then
				IceFlake.play(f.model, f.face, point, cut.tangent, f.fx.thick)
			end
			-- rev 125: the layer split's crack, the one loud sound of the thaw (the per-melt crackle is quiet)
			Sfx.play("ice_crackle", nil, 0.12, 1)
			f.pulseAt = os.clock()
			if f.thaw.shell > 0 and f.fx.layer <= f.thaw.shell and m.layer > f.thaw.shell then
				Sfx.play("ice_crackle", nil, 0.35, 0.6) -- ThawShell already supplies the flying ice
			end
		end
		m.burst = 0
		buildLayer(f, split)
		paintAll(f)
		table.clear(m.dirty)
		return
	end
	-- the camera settled on another framing (it blends after the walk and the turn) or the view changed:
	-- the layer is drawn again once, at the widths that view needs (MIN_PX)
	if
		not f.camTo
		and (
			f.fx.cam ~= f.camBase
			or f.fx.viewH ~= Workspace.CurrentCamera.ViewportSize.Y
			or f.fx.low ~= (SettingsController.shown("lowFx") == true)
		)
	then
		buildLayer(f, false, true)
		paintAll(f)
		table.clear(m.dirty)
		return
	end
	local lines = m.layers[m.layer]
	-- rev 125: lines still easing toward their melt are painted again (not dirty)
	if lines then
		for k in f.fx.easing do
			local l = lines[k]
			if l and not m.dirty[l] then
				paintLine(f, k)
			end
		end
	end
	if lines and next(m.dirty) ~= nil then
		local anyClosed = false
		for k, l in lines do
			if m.dirty[l] then
				local closed, opened = paintLine(f, k)
				local at = if m.hit == k then linePoint(m, l, m.hitS) else linePoint(m, l, l.length / 2)
				local now = os.clock()
				if closed and TraceLogic.band(m) ~= "shatter" then
					anyClosed = true
					local origin = if cut.at and (m.hit == k or m.hit == 0)
						then cut.at + f.face.n * OUT_MARK
						else toWorld(f, at, OUT_MARK)
					burst(f, origin, if quiet then 4 else 9)
					-- rev 125: a crisp click and a light pulse as the seam closes
					f.pulseAt = now
					if ThawFeel.allow(f.click, now) then
						Sfx.play("seam_click", nil, 0.06)
					end
				elseif opened > 0 and m.hit == k then
					-- a part of the line opened under the beam: a small pop of sparks and a soft tick
					burst(f, toWorld(f, at, OUT_MARK), if quiet then 0 else 1)
					if ThawFeel.allow(f.tick, now) then
						Sfx.play("seam_tick", nil, 0.1)
					end
				end
			end
		end
		if anyClosed and m.lit > 0 then
			paintAll(f) -- ZON-09: a closed lit line lights the next one
		end
	end
	table.clear(m.dirty)
	paintSide(f) -- spec rev 161
end

local function ensureBeam(): BeamParts
	if beamParts then
		return beamParts
	end
	local anchor = Instance.new("Part")
	anchor.Name = "BeamPoint"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Parent = Workspace
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	local a0 = Instance.new("Attachment")
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(BeamLogic.DEFAULT_CORE, BEAM)
	local s = BeamLogic.style(nil) -- applyLook sets the mode's style before the beam first shows
	beam.LightEmission = s.emission
	beam.Width0 = s.width0
	beam.Width1 = s.width1
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new(s.t0, s.t1)
	beam.Parent = anchor
	local made: BeamParts = { anchor = anchor, beam = beam, a0 = a0, a1 = a1 }
	beamParts = made
	return made
end

-- The held heater's look on the beam in the power mode's style (BeamLogic.style, spec rev 121: the same
-- on and off the lines; only the mode changes its widths) with the overheat tint on its colour
-- (BeamLogic.colors; spec rev 149: never on a worn look), applied only when one of them changed (no
-- per-frame allocation). `src` is read on every frame (`beamSource`: the BeamLook attribute now), so a
-- look shows from a beam's first frame and right after it is worn, a respawn or an overheat.
local function applyLook(b: BeamParts, src: BeamLogic.Source, mode: string)
	local core, edge, tint = BeamLogic.colors(src, beamTint)
	if b.color == edge and b.core == core and b.width == src.width and b.mode == mode and b.tint == tint then
		return
	end
	b.color, b.core, b.width, b.mode, b.tint = edge, core, src.width, mode, tint
	local s = BeamLogic.style(mode)
	b.beam.Color = ColorSequence.new(core, edge)
	local visual = src.width * (if (src.tier or 1) >= 2 then 1.12 else 1)
	b.beam.Width0 = s.width0 * visual
	b.beam.Width1 = s.width1 * visual
	b.beam.Transparency = NumberSequence.new(s.t0, s.t1)
	b.beam.LightEmission = s.emission
end

-- Draws the beam to `at` from the held heater's Tip (else the hand); nil hides it. Runs every
-- RenderStepped frame from `step`, so the end follows the pointer with no smoothing. `look`
-- (BeamLogic.look; nil: "hot") is only recorded for BeamQA: the beam looks the same over an open spot,
-- a closed line and bare ice (spec rev 121); "off" hides it.
local function showBeam(at: Vector3?, look: BeamLogic.Look?)
	local b = ensureBeam()
	local src = if at then beamSource() else nil
	local origin: Attachment? = nil
	if src and src.tip then
		origin = src.tip
	elseif src and src.hand then
		if b.a0.Parent ~= src.hand then
			-- a respawn destroys the old character with this attachment on its hand (its Parent is then
			-- locked; Workspace.PlayerCharacterDestroyBehavior): a fresh one on the new hand
			local hand = src.hand
			if not pcall(function()
				b.a0.Parent = hand
			end) then
				local a0 = Instance.new("Attachment")
				a0.Parent = hand
				b.a0 = a0
			end
		end
		origin = b.a0
	end
	if not at or not src or not origin or look == "off" then
		b.beam.Enabled = false
		beamLook = "off"
		return
	end
	if b.beam.Attachment0 ~= origin then
		b.beam.Attachment0 = origin
	end
	applyLook(b, src, meltMode())
	beamTier = src.tier or 1
	beamLook = look or "hot"
	b.anchor.CFrame = CFrame.new(at)
	b.beam.Enabled = true
end

local function setCursorVisible(on: boolean)
	if cursorGui then
		cursorGui.Visible = on
	end
end

-- Thumbstick1's position now (x right, y up), zero without a gamepad.
local function stickNow(): Vector2
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			return Vector2.new(input.Position.X, input.Position.Y)
		end
	end
	return Vector2.zero
end

-- Where the gamepad cursor starts (rev 105, BeamLogic.homePoint): the middle of the first open line of
-- the drawn layer, else the face centre, in viewport px as the pointer aims (`aimView`, as toFace: rev
-- 161e, the view as drawn), or nil when it is behind that camera.
local function cursorHome(f: Focus): Vector2?
	local cam = Workspace.CurrentCamera
	local vp = cam.ViewportSize
	if vp.X <= 0 or vp.Y <= 0 then
		return nil
	end
	local at = toWorld(f, BeamLogic.homePoint(f.melt), ThawGlaze.OUT_CORE)
	local ndc = FocusFrame.project(aimView(f), cam.FieldOfView, vp.X / vp.Y, at)
	return if ndc then BeamLogic.toViewport(ndc, vp) else nil
end

-- Hands the camera back to the player (pendingCam): the view from before focus, or, after a crack,
-- the default camera facing the block (it keeps the look direction it is handed; Studio check
-- 2026-12-04): from behind the character at the saved distance.
local function handBackCamera()
	local p = pendingCam
	pendingCam = nil
	if not p then
		return
	end
	local cam = Workspace.CurrentCamera
	cam.CameraType = p.saved.kind
	cam.CFrame = p.saved.cf
	local r = root()
	local lookAt = p.lookAt
	if lookAt and r then
		local flat = (lookAt - r.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.5 then
			-- turned CRACK_TURN degrees off the block: the default camera centres the character, so a
			-- view straight at the block hid the pet bolting out behind the head (2026-12-04 review)
			local dir = CFrame.Angles(0, math.rad(BeamController.CRACK_TURN), 0):VectorToWorldSpace(flat.Unit)
			local dist = math.clamp((p.saved.cf.Position - r.Position).Magnitude, 8, 20)
			local from = r.Position - dir * dist + Vector3.new(0, dist * 0.35, 0)
			cam.CFrame = CFrame.lookAt(from, r.Position + dir * flat.Magnitude)
		end
	end
end

-- Explicit Exit sends the final queued stroke.
local finalFlush: (f: Focus) -> ()

-- Leaves focus: camera and controls back, beam off, TraceEnd to the server.
-- `lookAt`: where the camera faces once it is the player's again (the cracked block); nil = the
-- view from before focus. `final`: an explicit Exit (the Exit button, Q, B, walking away): the stroke
-- under way ends and the queued samples go to the server before TraceEnd (Codex audit 2026-12-05b
-- C2: a closing stroke let go just before Exit was dropped with the queue).
function BeamController.exit(lookAt: Vector3?, final: boolean?)
	local f = focus
	if not f then
		return
	end
	if final then
		finalFlush(f)
	end
	if not lookAt then
		IceBreak.forget(f.part)
	end
	focus = nil
	heating = false
	touch.input, touch.pos = nil, nil
	releaseAt = nil
	qaDrive = nil
	beamTint = 0
	tintHold = BeamLogic.tintHold()
	if showMeter and meterShown then
		showMeter(nil, nil) -- OVH-01: no bar outside an attempt
		meterShown = false
	end
	Sfx.stop(f.sizzle)
	f.sizzle = nil
	Sfx.stop(f.strainSound) -- rev 125: the strain hum
	f.strainSound = nil
	HudController.holdTouchControls("focus", false)
	BandClear.stop()
	FocusClear.stop()
	if dwellUi then
		dwellUi.bar.Visible = false
	end
	if f.heldFade > 0 then
		f.heldFade = 0
		local c = characterCache()
		for _, part in (if c then c.held else {}) :: { BasePart } do
			part.LocalTransparencyModifier = 0
		end
	end
	for part in f.bodyFade do -- the character solid again (`fadeBody`)
		if part.Parent then
			setBodyFade(part, 0)
		end
	end
	table.clear(f.bodyFade)
	FollowerController.focusOff() -- R41: the followers walk back to their formation
	Net.event("TraceEnd"):FireServer(f.id)
	ThawShell.release(f.shellFx)
	f.model:Destroy()
	showBeam(nil)
	setCursorVisible(false)
	ContextActionService:UnbindAction("NV_ThawSink")
	local hum = f.hum
	if hum and hum.Parent then
		local r = root()
		if f.walk and r then
			hum:MoveTo(r.Position) -- stop the walk to the thaw spot where the character stands
		end
		hum.AutoRotate = f.autoRotate
	end
	dropCharCache()
	local saved = camSaved
	camSaved = nil
	if saved then
		if lookAt then
			-- the crack: the focus view holds CRACK_HOLD s on the shards bursting from the block, then the
			-- camera and controls are handed back together.
			local token = {}
			local hold: PendingCam = { token = token, saved = saved, lookAt = lookAt }
			if
				ShakeLogic.wanted(true, SettingsController.shown("cameraShake"), GuiService.ReducedMotionEnabled)
				and SettingsController.shown("lowFx") ~= true
			then
				hold.release = { from = Workspace.CurrentCamera.CFrame, started = os.clock(), distance = f.camDist }
			end
			pendingCam = hold
			task.delay(BeamController.CRACK_HOLD, function()
				if pendingCam and pendingCam.token == token then
					handBackCamera()
					setControls(true)
				end
			end)
		else
			pendingCam = { token = {}, saved = saved, lookAt = nil }
			handBackCamera()
		end
	end
	if not pendingCam then
		setControls(true)
	end
	HudController.setMode("idle")
end

-- Same fitted samples, face, and depth as buildLayer. Do not roll a second
-- layout from the seed or guess a face during the camera approach.
function BeamController.seamStart(part: BasePart, retry: boolean?): (Vector3?, Vector3?)
	local f = focus
	if not f or f.part ~= part or not f.synced or f.overheatAt or not f.melt or f.fx.layer ~= f.melt.layer then
		return nil, nil
	end
	if f.traced and (not retry or not BeamLogic.retryHint(f.lastHeld, os.clock(), heating or touch.pos ~= nil)) then
		return nil, nil
	end
	local line, arc = BeamLogic.guideStart(f.melt, f.traced)
	if not line then
		return nil, nil
	end
	local ahead = BeamLogic.guideAhead(line, arc)
	return toWorld(f, linePoint(f.melt, line, arc), ThawGlaze.OUT_CORE),
		if ahead then toWorld(f, linePoint(f.melt, line, ahead), ThawGlaze.OUT_CORE) else nil
end

function BeamController.tracedHere(): boolean
	local f = focus
	return f ~= nil and f.traced
end

function BeamController.viewportOrigin(): Vector2
	return if dwellUi then dwellUi.view.AbsolutePosition else Vector2.zero
end

function BeamController.current(): string?
	return if focus then focus.id else nil
end

-- Focus hides the billboard, so share its clock with the HUD prompt.
function BeamController.focusPart(): BasePart?
	return if focus then focus.part else nil
end

function BeamController.shatterReady(): boolean
	local f = focus
	return f ~= nil and f.melt ~= nil and TraceLogic.shatterReady(f.melt)
end

-- The free screen edges for the focus camera: the top down to below the HUD's top band (Coins, boost
-- chips; GUI coordinates start under the top bar inset), wider sides while touch is the input.
local function focusMargin(vp: Vector2): FocusFrame.Margin
	local band = HudController.topBandBottom()
	local frac = if band > 0 and vp.Y > 0 then (band + GuiService:GetGuiInset().Y + 8) / (vp.Y / 2) else 0
	local right, bottom = FocusKeep.shares(vp.X, vp.Y) -- OVH-02: the tool cluster's corner
	return FocusFrame.margin(frac, UserInputService.PreferredInput == Enum.PreferredInput.Touch, right, bottom)
end

-- The world's solids round the focus (FocusFrame.unblocked; Studio gate S1 after round 4): opaque
-- parts with a side of SOLID_MIN studs or more within reach of every place the focus camera may take,
-- less the ground or platform under the block and the block itself (FocusFrame.isProp), characters,
-- followers and the focus's own lines. One spatial query per framing (the walk's start and its end).
local function solids(f: Focus, eye: Vector3): { FocusFrame.Box }
	local out: { FocusFrame.Box } = {}
	local reach = (eye - f.face.centre).Magnitude * 1.6 + math.max(f.face.hw, f.face.hh) + 4
	local skip: { Instance } = { f.model, f.part }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	local followers = Workspace:FindFirstChild("Followers")
	if followers then
		table.insert(skip, followers)
	end
	local params = OverlapParams.new()
	params.ExcludeInstances = skip
	params.MaxParts = 512
	for _, part in Workspace:GetPartBoundsInRadius(f.face.centre, reach, params) do
		local size = part.Size
		if
			part.Transparency < 0.98
			and not part:IsA("Terrain")
			and math.max(size.X, size.Y, size.Z) >= FocusFrame.SOLID_MIN
			and FocusFrame.isProp(f.face, part.CFrame, size / 2, FocusClear.PROP_LIFT)
		then
			table.insert(out, { cf = part.CFrame, half = size / 2 })
		end
	end
	return out
end

-- The character's measured feet and head top round its root (FocusFrame.camera's `low` and `top`; nil:
-- the R15 defaults).
local function bodyExtent(): (number?, number?)
	local r, hum = root(), humanoid()
	local head = player.Character and player.Character:FindFirstChild("Head")
	local low = if r and hum then math.clamp(hum.HipHeight + r.Size.Y / 2, 1, 6) else nil
	local top = if r
			and head
			and head:IsA("BasePart")
		then math.clamp(head.Position.Y + head.Size.Y / 2 - r.Position.Y, 1, 6)
		else nil
	return low, top
end

-- The view's width over its height.
local function viewAspect(): number
	local vp = Workspace.CurrentCamera.ViewportSize
	return if vp.Y > 0 then vp.X / vp.Y else 16 / 9
end

-- The focus camera for the character's root at `at` (FocusFrame.camera, with the character's measured
-- feet and head top round its root), raised over world solids that would hide the face
-- (FocusFrame.unblocked; what still hides it fades in UI/FocusClear). `side`: the side it is framed
-- from (f.side when nil).
local function frameAt(f: Focus, at: Vector3, side: number?): CFrame
	local cam = Workspace.CurrentCamera
	local s = side or f.side
	local aspect = viewAspect()
	local low, top = bodyExtent()
	local margin = focusMargin(cam.ViewportSize)
	local plain = FocusFrame.camera(f.face, s, at, cam.FieldOfView, aspect, low, top, margin)
	local framed =
		FocusFrame.unblocked(f.face, s, at, cam.FieldOfView, aspect, low, top, margin, solids(f, plain.Position))
	return framed
end

-- Same two targets and solid filters as server Ice.canSee. Only the
-- server decides whether an entry or continued contact is permitted.
function BeamController.visibleFrom(part: BasePart, face: FocusFrame.Face, eye: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local exclude: { Instance } = { part.Parent or part }
	for _, other in Players:GetPlayers() do
		local model = other.Character
		if model then
			table.insert(exclude, model)
		end
	end
	params.FilterDescendantsInstances = exclude
	local top = part.Position + part.CFrame.UpVector * math.max(0, part.Size.Y / 2 - 0.25)
	for _, point in { face.centre + face.n * 0.25, top } do
		local delta = point - eye
		if delta.Magnitude < 1e-3 or not Workspace:Raycast(eye, delta, params) then
			return true
		end
	end
	return false
end

function BeamController.stanceVisible(f: Focus, from: Vector3, to: Vector3): boolean
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local eye = if head and head:IsA("BasePart") then head.Position else from
	return BeamController.visibleFrom(f.part, f.face, eye + (to - from))
end

local function setCamBase(f: Focus, cf: CFrame)
	f.camBase = cf
	f.camDist = (cf.Position - f.face.centre).Magnitude
	-- the camera's focus on the face: the default transparency fade (within 2 studs) never hides the
	-- character, and streaming and sound centre on the block
	Workspace.CurrentCamera.Focus = CFrame.new(f.face.centre)
end

-- One frame of settling in: the walk to the thaw spot leg by leg, then the turn to the face; afterwards
-- the nozzle kept clear. Spec rev 125 (owner 2026-12-06: "it thought for about two seconds" and "the
-- camera changes the view"): a leg ends on arrival or as soon as the character stops making progress
-- (ThawFeel.walkStep: STALL_TIME without speed; before, a blocked leg stood still for WALK_LEG = 2 s), and
-- the camera, framed once at entry, frames again only when the walk ended far from where it framed
-- (ThawFeel.reframe, at most once).
local function settle(f: Focus, now: number, dt: number)
	local r, hum = root(), f.hum
	if not r or not hum or not hum.Parent then
		f.walk, f.turn = nil, nil
	end
	local w = f.walk
	if w and r and hum then
		local goal = w.points[w.leg]
		local d = Vector3.new(goal.X - r.Position.X, 0, goal.Z - r.Position.Z).Magnitude
		local v = r.AssemblyLinearVelocity
		local walker = w.walker or ThawFeel.walker()
		w.walker = walker
		if ThawFeel.walkStep(walker, dt, Vector3.new(v.X, 0, v.Z).Magnitude, d) == "next" then
			w.leg += 1
			if w.leg <= #w.points then
				w.since = now
				hum:MoveTo(w.points[w.leg])
			else
				f.walk = nil
				hum:MoveTo(r.Position) -- arrived, or blocked: stand here
				f.turn = { from = r.CFrame.Rotation, to = r.CFrame.Rotation, since = now, started = false }
				local last = w.points[#w.points]
				if Vector3.new(last.X - r.Position.X, 0, last.Z - r.Position.Z).Magnitude > BeamController.ARRIVE then
					-- rev 161g: blocked short (a wall, another block, a crowd): no step aside again in
					-- this focus; the body fade is what is left there
					f.asides = ThawFeel.ASIDE_MAX
				end
			end
		end
	end
	local t = f.turn
	if t and r and hum then
		if not t.started then
			t.started = true
			-- the turn starts once the walk is over: face the block's face centre from here, and frame here
			hum.AutoRotate = false
			-- the face centre, or turned out from the face so the nozzle stays out of the ice (owner
			-- 2026-12-04: "the beam comes out of the middle of the ice"; FocusFrame.aim)
			t.to = CFrame.lookAt(r.Position, FocusFrame.aim(f.face, r.Position, f.reach)).Rotation
			t.from = r.CFrame.Rotation
			t.since = now
			FocusFrame.keeperReset(f.keeper) -- turned to the face again: the keeper's turn starts over
			-- rev 125: one framing (approach); again only after a walk that ended far from it, once
			local framed = f.framedAt
			if framed and ThawFeel.reframe(framed, r.Position, f.reframed) then
				f.reframed = true
				f.framedAt = r.Position
				f.camFrom, f.camTo, f.camSince = f.camBase, frameAt(f, r.Position), now
			end
		end
		local a = math.clamp((now - t.since) / BeamController.TURN_TIME, 0, 1)
		a = a * a * (3 - 2 * a)
		r.CFrame = CFrame.new(r.Position) * t.from:Lerp(t.to, a)
		if a >= 1 then
			f.turn = nil
			f.stanceAt = now + BeamController.STANCE_SETTLE
		end
	end
	-- the stance is over: the live nozzle must sit out of the ice (the spot and the aim only estimate it;
	-- a prop that stopped the walk short can leave it inside, Codex audit 2026-12-04 #5). Not yet: turn out
	-- with the measured nozzle; still not: step straight back from the face by what is missing and turn
	-- again. The beam stays off while the nozzle is in the ice (FocusFrame.TIP_MIN in `step`). Measured
	-- STANCE_SETTLE after the turn, once the held heater has followed the root.
	if f.stance < 3 and not f.walk and not f.turn and r and hum and now >= f.stanceAt then
		local tip = nozzleAt()
		local out = if tip then FocusFrame.tipOut(f.face, tip) else math.huge
		if out >= FocusFrame.LIVE_CLEAR or f.stance == 2 then
			f.stance = 3
		elseif f.stance == 0 and tip then
			f.stance = 1
			f.reach = FocusFrame.reachOf(r.CFrame, tip)
			f.turn = { from = r.CFrame.Rotation, to = r.CFrame.Rotation, since = now, started = false }
		else
			f.stance = 2
			local n = f.face.n * Vector3.new(1, 0, 1)
			local goal = r.Position + n.Unit * (FocusFrame.NOZZLE_CLEAR - out + 0.3)
			f.walk = { points = { goal }, leg = 1, since = now }
			hum:MoveTo(goal)
		end
	end
	-- the stance is done: keep the live nozzle clear through the whole trace (the held heater sways with
	-- the idle pose, the root drifts). FocusFrame.keep turns the character out smoothly, only outwards,
	-- and asks once for a step back where its turn is not enough. Not in the STANCE_SETTLE after a turn
	-- (the held heater has not followed the root yet).
	if f.stance == 3 and not f.walk and not f.turn and r and hum and dt > 0 and now >= f.stanceAt then
		local tip = nozzleAt()
		if tip then
			f.nozzleMin = math.min(f.nozzleMin, FocusFrame.tipOut(f.face, tip))
			local turn, back = FocusFrame.keep(f.keeper, f.face, r.CFrame, tip, dt)
			if turn ~= 0 then
				r.CFrame = CFrame.new(r.Position) * CFrame.Angles(0, turn, 0) * r.CFrame.Rotation
			end
			if back > 0 then
				local n = f.face.n * Vector3.new(1, 0, 1)
				local goal = r.Position + n.Unit * (back + 0.3)
				f.walk = { points = { goal }, leg = 1, since = now }
				hum:MoveTo(goal)
			end
		end
	end
	-- spec rev 161g: the character stays out of the view while tracing. Every VIEW_EVERY s once settled (no
	-- walk, turn or camera blend), its box over the face by VIEW_DRIFT on the focus camera (a push in a
	-- crowd, a drift) steps it aside to the thaw spot on its side again, at most ASIDE_MAX times in a
	-- focus; where a step was stopped short (a wall, another block, a crowd) the body fade (`fadeBody`)
	-- is what is left. The thaw spot is within reach and before the trace face (FocusFrame.spot).
	if f.stance == 3 and not f.walk and not f.turn and not f.camFrom and r and hum and now >= f.viewAt then
		f.viewAt = now + ThawFeel.VIEW_EVERY
		local low, top = bodyExtent()
		local fov = Workspace.CurrentCamera.FieldOfView
		local over, clear = ThawFeel.drifted(f.camBase, fov, viewAspect(), f.face, f.side, r.Position, low, top)
		f.viewClear = clear
		if over and f.asides < ThawFeel.ASIDE_MAX then
			f.asides += 1
			local points = FocusFrame.path(f.face, f.side, r.Position)
			if BeamController.stanceVisible(f, r.Position, points[#points]) then
				f.stance = 0 -- measure the nozzle again after the step and turn
				f.walk = { points = points, leg = 1, since = now, walker = ThawFeel.walker() }
				hum:MoveTo(points[1])
			end
		end
	end
	local from, to = f.camFrom, f.camTo
	if from and to then
		local a = math.clamp((now - f.camSince) / BeamController.CAM_BLEND, 0, 1)
		setCamBase(f, if a >= 1 then to else from:Lerp(to, a * a * (3 - 2 * a)))
		if a >= 1 then
			f.camFrom, f.camTo = nil, nil
		end
	end
end

-- The thaw of `part` on face k for this player from its attributes and the Sync snapshot (rev 69,
-- IceLogic.thawFromAttributes). The server makes the same at the reservation and sends its own numbers
-- with the first traceSync, so a stale snapshot only costs a re-sync.
local function thawFor(part: BasePart, k: number, layout: { { IceLogic.Seam } }?): IceLogic.Thaw?
	local state = ProfileController.state
	-- spec rev 156 (R12, R47): Core Ice and the Great Ice melt at the reference pace for everyone
	-- (Systems/Ice beginShared, EventIceLogic.tracerPace): speed 1, width 1 and no assistance, as the
	-- server's canon; Twin Beam (newMelt) stays the player's own
	local ref = EventIceLogic.referencePace(part:GetAttribute("Kind"))
	local ok, thaw = pcall(
		IceLogic.thawFromAttributes,
		part:GetAttributes(),
		HeatLogic.fromState(state), -- rev 90: the server's Heat (heater x (1 + bonus))
		if ref
			then (if state.serverEffect then state.serverEffect.pace else 1)
			elseif type(state.speed) == "number" then state.speed
			else 1,
		if ref then 1 elseif type(state.width) == "number" then state.width else 1,
		if ref then ThawAssist.player(nil) else ThawAssist.fromSnapshot(state.trace),
		part.Size,
		k,
		layout,
		state.heater
	)
	return if ok then thaw else nil
end

-- Twin Beam (Config/Abilities "seamSpill"): a second spot on the next open line.
local function twinBeam(): boolean
	local perks = ProfileController.state.perks
	return type(perks) == "table" and perks.twinBeam == true
end

-- A fresh melt of the focus's thaw with `need` seconds per spot.
local function newMelt(f: Focus, need: number): TraceLogic.State
	local t = f.thaw
	local twin = twinBeam()
	local m = TraceLogic.state(t.layers, t.scale, need, f.contact, twin, t.initial)
	if t.rite then
		TraceLogic.setLit(m, IceLogic.riteLit(twin)) -- ZON-09: as the server's (its traceSync carries `lit`)
	end
	-- OVH-01 (R42, R45): the predicted tool (neutral stats) until the server's traceSync carries its own
	local biome = f.part:GetAttribute("Biome")
	local kind = f.part:GetAttribute("Kind")
	-- SCAR-06: every shared event block traces with Core Ice's tool (Systems/Ice.openShared's "core")
	local event = EventIceLogic.isEventKind(kind)
	local state = ProfileController.state
	TraceLogic.setTool(
		m,
		OverheatLogic.tool({
			zone = if type(biome) == "string" then biome else nil,
			kind = if event then "core" elseif type(kind) == "string" then kind else nil,
			ratio = t.ratio,
			shared = event or BeamController.helping(f.part),
		}),
		EventIceLogic.tracerSpeed(kind, if type(state.speed) == "number" then state.speed else 1)
	)
	TraceLogic.setMode(m, powerMode())
	return m
end

-- The character's way to its thaw spot beside the trace face, on the side nearest to it whose spot
-- keeps the heater's nozzle out of the ice (round the back corner when it stands behind the face), then
-- the turn to the face (`settle`), and the focus camera framing it there. Humanoid:MoveTo only: the
-- server sees an ordinary walk, never a teleport. Spec rev 125 (owner 2026-12-06: "it did not let me
-- start thawing at once" and "the camera changes the view"): a player who already stands within reach
-- of the face (ThawFeel.standHere) does not walk: the turn starts at once and the camera frames where
-- the character stands. The camera blends to the framing from where it is (CAM_BLEND) instead of
-- cutting to a provisional view and reframing after the walk. Spec rev 161g (owner 2026-12-09: "you did
-- nothing about the character blocking the camera? Before, at least he stepped aside"): it stays only
-- where, framed there, it stands clear of the face on screen (ThawFeel.stance); squarely before the face
-- it steps aside to the thaw spot again, on every entry (a re-press too). The player traces meanwhile.
local function approach(f: Focus)
	local r, hum = root(), f.hum
	local from = if r then r.Position else f.face.centre + f.face.n * FocusFrame.FRONT
	-- the side where the held heater's nozzle stays out of the ice (owner 2026-12-04: "the beam comes out
	-- of the middle of the ice although I stand at the side"; FocusFrame.pickSide)
	local src = beamSource()
	f.reach = if src.tip then FocusFrame.reach(src.tip.Position) elseif src.hand then FocusFrame.reach(nil) else nil
	local cam = Workspace.CurrentCamera
	local here, spot, framed = false, from, nil :: CFrame?
	if r and hum then
		local low, top = bodyExtent()
		here, f.side, spot, framed = ThawFeel.stance(
			f.face,
			from,
			f.reach,
			function(side: number, at: Vector3)
				return frameAt(f, at, side)
			end,
			cam.FieldOfView,
			viewAspect(),
			low,
			top,
			function(at: Vector3)
				return BeamController.stanceVisible(f, from, at)
			end
		)
	else
		f.side = FocusFrame.pickSide(f.face, from, f.reach)
		spot = FocusFrame.spot(f.face, f.side, from.Y)
	end
	-- stepped aside: within reach of the face, but over it on screen from where it stood
	f.aside = not here and ThawFeel.standHere(f.face, from, f.reach)
	local frame = framed or frameAt(f, spot)
	local vp = cam.ViewportSize
	-- R41: every own follower behind the face plane and off the focus camera's view of the block and
	-- the character
	FollowerController.focusOn(f.face, f.side, spot, {
		cam = frame,
		fovY = cam.FieldOfView,
		aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9,
	})
	f.walk, f.turn = nil, nil
	f.stance = 0
	f.keeper = FocusFrame.keeper()
	f.nozzleMin = math.huge
	f.asides, f.viewAt, f.viewClear = 0, 0, nil
	local now = os.clock()
	if hum and r then
		if not here and Vector3.new(spot.X - from.X, 0, spot.Z - from.Z).Magnitude > BeamController.ARRIVE then
			local points = FocusFrame.path(f.face, f.side, from)
			f.walk = { points = points, leg = 1, since = now, walker = ThawFeel.walker() }
			hum:MoveTo(points[1])
		else
			local rot = r.CFrame.Rotation
			f.turn = { from = rot, to = rot, since = now, started = false }
		end
	end
	-- the one framing, blended from the camera as it is now (the player's camera at entry)
	f.framedAt, f.reframed = spot, false
	setCamBase(f, cam.CFrame)
	f.camFrom, f.camTo, f.camSince = cam.CFrame, frame, now
end

-- R41: any follower part on a sight line (the face, its lines, the beam, the character) is hidden,
-- and a world prop there (a pen sign) fades (TRC-02 gate P2, P3); the focus's drawn lines are not props.
-- Another ice block there hides whole (round 8 S9); this block (`f.part`) never does.
local function clearView(f: Focus)
	local seamLines: { { Vector2 } } = {}
	for _, seam in IceLogic.flat(f.thaw.layers) do
		table.insert(seamLines, seam.points)
	end
	FocusClear.start(f.face, FollowFormation.seamPoints(f.face, seamLines), function()
		local c = player.Character
		local head = c and c:FindFirstChild("Head")
		local torso = c and (c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso"))
		local src = beamSource()
		local hand = if src.tip then src.tip.WorldPosition elseif src.hand then src.hand.Position else nil
		return if head and head:IsA("BasePart") then head.Position else nil,
			if torso and torso:IsA("BasePart") then torso.Position else nil,
			hand
	end, { f.model :: Instance }, f.part)
end

-- One beam sample: melted here at once and queued for the server with the contact it used and the
-- layer before it.
local function emit(f: Focus, u: number, v: number, dt: number)
	local m = f.melt
	-- OVH-02 (R43): the mode chosen now melts this sample (its seconds per spot, corridor, overheat);
	-- spec rev 157: Normal on no-fail ice (OverheatLogic.modeFor), as the server's replay
	local mode = OverheatLogic.modeFor(m.tool, powerMode())
	if mode ~= m.mode then
		TraceLogic.setMode(m, mode)
	end
	local wire = PowerLogic.toWire(m.mode)
	local view = TraceLogic.corridor(f.contact, f.thick, f.ppu, m.cmult)
	local c = BeamLogic.queueContact(f, view, TraceLogic.serverCorridor(f.thick, f.thaw.zone, m.cmult), wire)
	BeamLogic.queue(f, u, v, dt, c, m.layer, wire)
	m.contact = c
	local before, x, y = m.melted, m.lastX, m.lastY
	TraceLogic.sample(m, u, v, dt)
	local old = if x and y then toWorld(f, Vector2.new(x / m.sx, y / m.sy), 0) else nil
	local current = if dt ~= Trace.LIFT then toWorld(f, Vector2.new(u, v), 0) else nil
	ThawStroke.move(f.fx.cut, old, current, m.melted > before)
end

-- Every sample of a flat list (u, v, dt triples, BeamLogic.strokeFrame), in order.
local function emitAll(f: Focus, flat: { number })
	for i = 1, #flat - 2, 3 do
		emit(f, flat[i], flat[i + 1], flat[i + 2])
	end
end

-- Where the beam was let go on the face (screen px at the release), or nil when off the face.
local function releasePoint(f: Focus, release: Vector2): Vector2?
	local rp = toFace(f, release, aimView(f))
	return if rp and TraceLogic.onFace(rp.X, rp.Y) then rp else nil
end

-- Sends one report (rev 69 TraceUpdate): the oldest queued samples that melted with one contact, at
-- most MAX_REPORT, with the layer they start on and, when the queue is then empty, the melted share.
-- An empty queue sends an empty report (keeps the reservation; a melted-out block asks again).
local reportSeq = 0
local function send(f: Focus, now: number)
	local m = f.melt
	local flat, c, layer, mode = BeamLogic.take(f, f.contact, m.layer, PowerLogic.toWire(m.mode))
	reportSeq += 1
	local idle = #f.outbox == 0
	local progress = if idle then TraceLogic.progress(m) else nil
	-- OVH-01 (rev 106): the report's mode and the predicted meter share. Rev 124: on every report (the
	-- share the bar shows now; the server holds an overheat its bar did not show, OverheatLogic.hold),
	-- compared with the server's meter only with the progress (an idle report)
	local heat = OverheatLogic.fraction(m.meter)
	Net.event("TraceUpdate"):FireServer(f.id, reportSeq, layer, c, flat, progress, mode, heat)
	if #flat > 0 then
		table.insert(f.sent, { seq = reportSeq, flat = flat, contact = c, mode = mode })
		if #f.sent > BeamController.LOG_KEEP then
			table.remove(f.sent, 1)
		end
	end
	f.lastSend = now
end

-- Sends what is due: the whole queue at most SEND_HZ (BeamLogic.drain: a backlog at once, one report
-- per contact group; one group per interval since Codex audit 2026-12-05c #1), else an empty report
-- every HOLD_EVERY seconds (DONE_EVERY once the block is melted out). Nothing before the server
-- confirmed the reservation.
local function flush(f: Focus, now: number)
	-- R42: after an overheat the attempt is over; nothing more goes out (the block may be someone else's)
	if not f.confirmed or f.overheatAt then
		return
	end
	if #f.outbox == 0 then
		local every = if TraceLogic.complete(f.melt) then BeamController.DONE_EVERY else BeamController.HOLD_EVERY
		if now - f.lastSend >= every then
			send(f, now)
		end
		return
	end
	BeamLogic.drain(f, now - f.lastSend >= 1 / BeamController.SEND_HZ, function()
		send(f, now)
	end)
end

local function sameCounts(a: { number }, b: { number }): boolean
	if #a ~= #b then
		return false
	end
	for i, v in a do
		if b[i] ~= v then
			return false
		end
	end
	return true
end

-- The server's melt (traceSync, rev 69): its face, layers, seconds per spot and thickness where they
-- differ from this client's prediction, then its melt; the reports it has not taken yet (`seq`) and the
-- samples not sent are melted again on top, so nothing the beam did is lost or counted twice.
local function adopt(f: Focus, p: { [string]: any })
	local face = if type(p.face) == "number" and p.face >= 1 and p.face <= 4 then math.floor(p.face) else f.faceK
	if face ~= f.faceK then
		-- the server holds another face of this block (a re-entry raced the attribute): trace that one
		local thaw = thawFor(f.part, face, f.layout)
		if thaw then
			f.faceK, f.thaw = face, thaw
			f.face = FocusFrame.face(f.part.CFrame, f.part.Size, face)
			lastFaceK = face
			approach(f)
			clearView(f)
		end
	end
	local counts = if type(p.counts) == "table" then p.counts else ThawAssist.counts(f.thaw.layers)
	local complexity = if type(p.complexity) == "number" then p.complexity else f.thaw.complexity
	if complexity ~= f.thaw.complexity or not sameCounts(counts, ThawAssist.counts(f.thaw.layers)) then
		-- the staged layout (ZON-05: a shell block's split layer), so the counts match the server's
		f.thaw.layers = ThawAssist.select(f.thaw.staged, counts, complexity, f.thaw.rules)
		f.thaw.complexity = complexity
	end
	if type(p.thick) == "number" and p.thick > 0 then
		f.thick = p.thick
	end
	f.thin = nil -- server may have changed the staged layout on the same layer
	updateContact(f)
	local need = if type(p.need) == "number" and p.need > 0 then p.need else f.melt.need
	-- rev 125: the entry's first sync brings the melt the block already had (a re-entry): it grows in
	-- (ThawFeel.reveal) unless the player has traced already
	local fresh = not f.synced and #f.outbox == 0 and #f.sent == 0 and TraceLogic.progress(f.melt) <= 0
	local m = newMelt(f, need)
	TraceLogic.restore(m, p)
	local restored = m.melted
	-- spec rev 161b (F-g): the lines others hold on a shared block (a sync without any clears them); the
	-- reports melted again below skip them as the server's replay does
	local heldNow = os.clock()
	f.held = CoThawLogic.readHeld(p.held, heldNow)
	f.heldLayer = m.layer
	TraceLogic.setHeld(m, CoThawLogic.heldAt(f.held, heldNow))
	if fresh and TraceLogic.progress(m) > 0 then
		f.revealAt = os.clock()
	end
	local seq = if type(p.seq) == "number" then p.seq else 0
	for _, r in f.sent do
		if r.seq > seq then
			TraceLogic.setMode(m, PowerLogic.fromWire(r.mode) or PowerLogic.DEFAULT) -- OVH-01: its mode
			m.contact = r.contact
			local flat = r.flat
			for i = 1, #flat - 2, 3 do
				TraceLogic.sample(m, flat[i], flat[i + 1], flat[i + 2])
			end
		end
	end
	local o = f.outbox
	local modes = f.outMode
	for i = 1, #o // 3 do
		f.outLayer[i] = m.layer
		local wire = if modes then modes[i] else nil
		TraceLogic.setMode(m, PowerLogic.fromWire(wire) or PowerLogic.DEFAULT)
		m.contact = f.outContact[i]
		TraceLogic.sample(m, o[3 * i - 2], o[3 * i - 1], o[3 * i])
	end
	TraceLogic.setMode(m, powerMode())
	m.contact = f.contact
	-- The first prediction may use a different layer or face. Only the
	-- queued strokes replayed on the confirmed layer can retire its guide.
	if not f.synced then
		f.traced = BeamLogic.traceStarted(false, m.melted - restored)
	end
	m.melting, m.melted, m.burst = false, 0, 0
	table.clear(m.dirty)
	f.melt = m
	f.fx.cut = ThawStroke.new()
	if not TraceLogic.complete(m) then
		IceBreak.forget(f.part)
	end
	buildLayer(f)
	paintAll(f)
end

-- OVH-01 / OVH-02: PowerController's mode (the samples' power mode) and meter bar (`setMeter`); it
-- requires this module, so it hands them in at init.
function BeamController.setPowerHooks(mode: () -> string, meter: (number?, number?) -> ())
	powerMode = mode
	showMeter = meter
end

-- Spec rev 157: whether the focused block's attempt can overheat (OverheatLogic.canFail of its tool:
-- the predicted one, then the server's from traceSync). PowerController shows the tool cluster (the mode
-- control and the overheat bar) only then; false outside focus.
function BeamController.canOverheat(): boolean
	local f = focus
	local m = if f then f.melt else nil
	return m ~= nil and OverheatLogic.canFail(m.tool)
end

-- OVH-01 (R42): OverheatController's feedback when a press meets a cooling block (the ring pulses).
function BeamController.onCooldownPress(fn: (BasePart, number) -> ())
	cooldownPressed = fn
end

-- OVH-01 (R42): seconds this player still waits on `part` after an overheat there, or nil.
function BeamController.cooldownLeft(part: BasePart): number?
	local id = part:GetAttribute("BlockId")
	local untilAt = if type(id) == "string" then cooldownUntil[id] else nil
	if not untilAt then
		return nil
	end
	local left = untilAt - Workspace:GetServerTimeNow()
	if left <= 0 then
		cooldownUntil[id :: string] = nil
		return nil
	end
	return left
end

-- OVH-01: every block this player waits on (block id -> server time the cooldown ends).
function BeamController.cooldowns(): { [string]: number }
	return cooldownUntil
end

-- Whether this player traces `part` as a co-thaw helper or a Core Ice tracer (rev 93: the server lists
-- them in the block's HelperIds attribute, ",id,id,").
function BeamController.helping(part: BasePart): boolean
	local ids = part:GetAttribute("HelperIds")
	return type(ids) == "string" and string.find(ids, `,{player.UserId},`, 1, true) ~= nil
end

-- ICE-06 (R5): the refusal cue on a block someone else holds: its name ring pulses (IceController) and
-- the reject sound plays, at most once per REFUSE_EVERY s (a held press or a mashed tap stays one cue).
-- `quiet`: no sound (the server's `reserved` Notify already plays it, FeedbackController).
BeamController.REFUSE_EVERY = 0.4
local refusedAt = -math.huge
function BeamController.refuseReserved(part: BasePart, quiet: boolean?)
	local now = os.clock()
	if now - refusedAt < BeamController.REFUSE_EVERY then
		return
	end
	refusedAt = now
	IceController.refuse(part)
	if not quiet then
		Sfx.play("ui_reject", nil, 0)
	end
end

-- Shared with the guide so a corner, reservation or re-entry uses the same face.
function BeamController.entryFace(part: BasePart, id: string, reserved: any, helping: boolean): number
	-- rev 69 (owner: "the camera always turns to one side of the ice, even when the character stands
	-- behind the block"): the trace face is the side face the player stands before (FocusFrame.pickFace,
	-- keeping the face last used on this block at a corner), or the server's face when the player
	-- still holds this block's reservation
	local r = root()
	local k = 1
	local held = part:GetAttribute("TraceFace")
	local core = EventIceLogic.isEventKind(part:GetAttribute("Kind")) -- Core Ice or the Great Ice (SCAR-06)
	if (reserved == player.UserId or (helping and not core)) and type(held) == "number" and held >= 1 and held <= 4 then
		-- the player's own reservation, or (rev 93) the reserver's face a co-thaw helper traces. Rev 125: a
		-- Core Ice tracer picks the face it stands before, as on a first entry (the server takes it)
		k = math.floor(held)
	elseif r then
		-- spec rev 160: the face last traced on this block stays while the player stands at its thaw spot
		-- and the server takes it from there (FACE_SLACK within the least latency slack it allows,
		-- IceLogic.REACH_SLACK): from that spot (2.8 studs past the side edge, where the next face scores
		-- higher) a press after a release or an overheat turned the thaw to the neighbouring face
		local keep = if lastFaceBlock == id then lastFaceK else nil
		if
			keep
			and FocusFrame.keptAtSpot(part.CFrame, part.Size, r.Position, keep, Trace.FACE_SLACK, IceLogic.REACH_SLACK)
		then
			k = keep
		else
			k = FocusFrame.pickFace(part.CFrame, part.Size, r.Position, keep, Trace.FACE_KEEP)
		end
	end
	return k
end

-- Advisory only. TraceBegin still checks both sight lines on the server.
-- Called on the slower guide scan, only for in-reach candidates.
function BeamController.guideSight(part: BasePart): boolean
	local character = player.Character
	local eye = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	if not eye or not eye:IsA("BasePart") then
		return false
	end
	local index =
		BeamController.entryFace(part, part:GetAttribute("BlockId") :: string, part:GetAttribute("ReservedBy"), false)
	local face = FocusFrame.face(part.CFrame, part.Size, index)
	return BeamController.visibleFrom(part, face, eye.Position)
end

-- Enters Thaw focus on a block (pressed, tapped or targeted). Returns false when it cannot.
function BeamController.enter(part: BasePart): boolean
	if focus or part:GetAttribute("Cracked") == true then
		return false
	end
	local reserved = part:GetAttribute("ReservedBy")
	-- rev 93 (R31, R12): a co-thaw block someone else holds, or a Core Ice block, takes this player as a
	-- helper; the server decides (it refuses with `helpers` when the block takes no more)
	local shared = part:GetAttribute("CoThaw") == true or EventIceLogic.isEventKind(part:GetAttribute("Kind"))
	local helping = shared and type(reserved) == "number" and reserved ~= 0 and reserved ~= player.UserId
	if type(reserved) == "number" and reserved ~= 0 and reserved ~= player.UserId and not helping then
		-- ICE-06 (R5, spec rev 138): another player holds it. The block's name ring (its chip badge with
		-- their name) pulses with the reject sound; no toast (minimal text, the cue is on the block).
		-- Review 2026-12-08 low 8: checked before the reach, as the server does, so a distant press on
		-- a held block pulses the ring instead of saying "too far"
		BeamController.refuseReserved(part)
		return false
	end
	if not inRange(part) then
		HudController.toast(UiText.reason["too far"] or UiText.reason.default, "bad")
		return false
	end
	local owner = part:GetAttribute("OwnerId")
	if type(owner) == "number" and owner ~= 0 and owner ~= player.UserId then
		HudController.toast(UiText.reason["not yours"] or UiText.reason.default, "bad")
		return false
	end
	-- R42: the player waits on a block their tool overheated on (that block only; the ring drains on it)
	local cooling = BeamController.cooldownLeft(part)
	if cooling then
		if cooldownPressed then
			cooldownPressed(part, cooling)
		end
		return false
	end
	local state = ProfileController.state
	local heat = HeatLogic.fromState(state) -- rev 90: the server's Heat (R18)
	local need = part:GetAttribute("Heat")
	if type(need) == "number" and heat < need then
		HudController.toast(UiText.reason.heat, "bad")
		return false
	end
	local id = part:GetAttribute("BlockId")
	local rarity = part:GetAttribute("Rarity")
	local seed = part:GetAttribute("Seed")
	local cls = part:GetAttribute("Class")
	local biome = part:GetAttribute("Biome")
	if type(id) ~= "string" or type(rarity) ~= "string" or type(seed) ~= "number" or type(cls) ~= "string" then
		return false
	end
	-- COR-02: an event block's line count override (Core Ice: LineCounts, Systems/CoreIce)
	local counts = IceLogic.countsFrom(part:GetAttribute("LineCounts"))
	local okLayout, layout =
		pcall(IceLogic.layout, rarity, seed, cls, if type(biome) == "string" then biome else nil, counts)
	if not okLayout then
		return false
	end
	local k = BeamController.entryFace(part, id, reserved, helping)
	lastFaceBlock, lastFaceK = id, k
	local thaw = thawFor(part, k, layout)
	if not thaw then
		return false
	end
	local face = FocusFrame.face(part.CFrame, part.Size, k)
	local model = Instance.new("Model")
	model.Name = "ThawFocus"
	local f: Focus = {
		part = part,
		id = id,
		faceK = k,
		layout = layout,
		thaw = thaw,
		melt = (nil :: any) :: TraceLogic.State, -- set once the camera frames the face (contact)
		thick = thaw.thick,
		contact = 0,
		ppu = Trace.PX_MIN,
		thin = nil,
		outbox = {},
		outContact = {},
		outLayer = {},
		sent = {},
		stroke = BeamLogic.stroke(),
		stepAt = os.clock(),
		lastSend = 0,
		sizzle = nil,
		sizzleVol = 0,
		crackleArc = 0,
		crackleAt = 0,
		model = model,
		fx = newFx(model, math.clamp(math.max(face.hw, face.hh) * 0.05, 0.08, 0.25), math.clamp(face.hw * 1.2, 3, 8)),
		since = os.clock(),
		synced = false,
		entry = entrySeq + 1,
		confirmed = false,
		traced = false,
		camBase = CFrame.identity,
		camDist = 0,
		shake = 0,
		shakeV = 0,
		shakeOff = CFrame.identity,
		face = face,
		side = 1,
		walk = nil,
		turn = nil,
		stance = 0,
		stanceAt = 0,
		keeper = FocusFrame.keeper(),
		nozzleMin = math.huge,
		aside = false,
		asides = 0,
		viewAt = 0,
		viewClear = nil,
		heldFade = 0,
		heldPts = nil,
		bodyFade = {},
		bodyPts = nil,
		camFrom = nil,
		camTo = nil,
		camSince = 0,
		framedAt = nil,
		reframed = false,
		hum = nil,
		autoRotate = true,
		walkSince = nil,
		hiss = ThawFeel.level(),
		strainSound = nil,
		strain = ThawFeel.strainState(),
		glow = ThawFeel.glow(),
		tick = ThawFeel.limiter(BeamController.TICK_GAP),
		click = ThawFeel.limiter(BeamController.CLICK_GAP),
		pulseAt = -math.huge,
		chipAt = -math.huge,
		revealAt = -math.huge, -- set by the first sync when it brings melt the block already had
		blocker = false,
		held = {},
		heldLayer = 0,
	}
	focus = f
	-- the thumbstick and jump button stay away while tracing, so a finger on the face never moves the
	-- character or lands on a control
	HudController.holdTouchControls("focus", true)
	BandClear.start(nil, f.part) -- keep other ice labels out of this close-up
	clearView(f)
	f.since = os.clock() -- the local melt clock starts with the TraceBegin send (BeamLogic.traceDt)
	entrySeq = f.entry
	Net.event("TraceBegin"):FireServer(id, k, f.entry, PowerLogic.toWire(powerMode())) -- OVH-02: the mode

	setControls(false)
	local hum = humanoid()
	if hum then
		f.hum, f.autoRotate = hum, hum.AutoRotate
	end
	-- camera: over the character's shoulder at its thaw spot, the whole face and the character in view
	-- (FocusFrame.camera), fixed while tracing; it settles on where the character really stands
	handBackCamera() -- a crack's camera hold still running: the player's camera first, then save it
	local cam = Workspace.CurrentCamera
	camSaved = { cf = cam.CFrame, kind = cam.CameraType }
	cam.CameraType = Enum.CameraType.Scriptable
	approach(f)
	showCharacter()

	-- the melt and its lines, at this view's contact and thickness
	updateContact(f)
	f.melt = newMelt(f, thaw.need)
	buildLayer(f)
	paintAll(f)
	model.Parent = Workspace -- built outside the DataModel, inserted once

	-- walking away (a walk key held WALK_HOLD s) leaves focus in `step`; a tap does not
	-- the gamepad cursor starts on the trace face (rev 105; before: the screen centre, and a stick
	-- still held from the walk up to the block drove it to the screen's edge)
	pad = BeamLogic.padEnter(stickNow())
	cursor = cursorHome(f) or cam.ViewportSize / 2
	setCursorVisible(UserInputService.PreferredInput == Enum.PreferredInput.Gamepad)
	HudController.setMode("focus")
	return true
end

-- Share the same picker with the first-thaw hand. Reuse the filter while
-- the streamed folder is unchanged, including across multiple hint probes.
local iceQuery: { folder: Instance, params: RaycastParams }? = nil
function BeamController.guideCovered(ray: Ray, distance: number): boolean
	local c = charCache
	if not c or #c.guideVisible == 0 then
		return false
	end
	return Workspace:Raycast(ray.Origin, ray.Direction * distance, c.guideCover) ~= nil
end

local function blockAt(screen: Vector2, guide: boolean?): BasePart?
	local iceFolder = Workspace:FindFirstChild("World") and (Workspace :: any).World:FindFirstChild("Ice")
	local cam = Workspace.CurrentCamera
	if not iceFolder or not cam then
		iceQuery = nil
		return nil
	end
	local ray = cam:ViewportPointToRay(screen.X, screen.Y)
	local query = iceQuery
	local params: RaycastParams
	if query and query.folder == iceFolder then
		params = query.params
	else
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { iceFolder }
		iceQuery = { folder = iceFolder, params = params }
	end
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if hit and hit.Instance:IsA("BasePart") and CollectionService:HasTag(hit.Instance, "IceBlock") then
		-- Normal input can select through the local character. A tutorial
		-- target must also be visible in front of it or beside it.
		if guide and BeamController.guideCovered(ray, hit.Distance) then
			return nil
		end
		return hit.Instance
	end
	return nil
end

function BeamController.guideTapPoint(part: BasePart, camera: Camera): Vector2?
	local origin = BeamController.viewportOrigin()
	local c = characterCache()
	if c and GuideTarget.updateCover(c.parts, c.guideVisible) then
		c.guideCover.FilterDescendantsInstances = c.guideVisible
	end
	local reach = (part.Position - camera.CFrame.Position).Magnitude + part.Size.Magnitude * 0.5
	local function obscured(point: Vector2): boolean
		return HudController.coversGuideTap(origin + point)
			or BeamController.guideCovered(camera:ViewportPointToRay(point.X, point.Y), reach)
	end
	return GuideTarget.tapPoint(part, camera, function(screen)
		return blockAt(screen, true)
	end, function(screen)
		return HudController.coversGuideTap(origin + screen)
	end, function(screen)
		return GuideTarget.ringFits(screen, camera.ViewportSize, obscured)
	end)
end

local marked: BasePart? = nil

function BeamController.setMarkedBlock(part: BasePart?)
	marked = part
end

-- A pointer hit always takes priority over this F / R2 fallback.
local function nearestBlock(): BasePart?
	local r = root()
	if not r then
		return nil
	end
	return GuideTarget.nearby(
		CollectionService:GetTagged("IceBlock"),
		r.CFrame,
		player.UserId,
		HeatLogic.fromState(ProfileController.state),
		marked,
		BeamController.cooldownLeft
	)
end

-- A touch's position in viewport px. InputObject.Position is in GUI coordinates: "The inset applied
-- to GUI elements (such as from the top bar) is accounted for in the position" (Creator Docs,
-- InputObject.Position), while the beam's rays are viewport rays (ViewportPointToRay, as for
-- GetMouseLocation). Round 4: without the inset back on, the finger aimed the top bar's height higher
-- than meant, and the bottom of the view stayed out of reach even with the offset faded.
-- Rev 105: GetGuiInset is the inset from the full screen's top-left (Creator Docs), while viewport px
-- start at the device safe area's top-left (Camera.ViewportSize), so on a phone with a cutout at its
-- side the beam aimed the cutout's width off the finger. The offset between the two areas is taken
-- from the dwell cue's frames (CoreUISafeInsets and DeviceSafeInsets, the same ones placeDwell uses);
-- without them, GetGuiInset as before (the same where the device has no side inset).
local function touchAt(input: InputObject): Vector2
	local ui = dwellUi
	local inset = if ui then ui.safe.AbsolutePosition - ui.view.AbsolutePosition else GuiService:GetGuiInset()
	return Vector2.new(input.Position.X, input.Position.Y) + inset
end

-- Where the beam points now, in viewport px, or nil (not heating).
local function pointer(): Vector2?
	local aim, f = testAim, focus
	if aim and f then
		local pt = Workspace.CurrentCamera:WorldToViewportPoint(toWorld(f, aim, ThawGlaze.OUT_CORE))
		return Vector2.new(pt.X, pt.Y)
	end
	if touch.pos then
		-- 70 px above the finger, fading to 0 at the bottom edge (round 4: the bottom 70 px were out of reach)
		return BeamLogic.fingerAim(touch.pos, Workspace.CurrentCamera.ViewportSize.Y)
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return cursor
	end
	return UserInputService:GetMouseLocation()
end

-- An explicit Exit (Codex audit 2026-12-05b C2): the stroke ends where the beam was let go (or where it
-- points now while still held) with the time since the last frame, then the lift; the queue goes out in
-- at most BeamLogic.EXIT_REPORTS reports, before TraceEnd. The server takes them like any report (its
-- argument check, rate limit, range, face and bank), and TraceEnd changes nothing there (the
-- reservation stays until its timeout), so the closing stroke is applied first. Nothing before the
-- server confirmed the reservation (its samples were never sent).
finalFlush = function(f: Focus)
	if not f.confirmed or f.melt == nil then
		return
	end
	local now = os.clock()
	local release = releaseAt
	if release == nil and not f.stroke.landing and qaDrive == nil then
		release = BeamLogic.release(pointer(), now) -- still held: the stroke runs up to Exit
	end
	local rp = if release then releasePoint(f, release.pos) else nil
	local dt = BeamLogic.traceDt(now - f.stepAt, now - f.since)
	-- let go before Exit: only the time up to the lift counts (audit 05c #2)
	local rdt = if release then BeamLogic.releaseDt(release.at, f.stepAt, f.since, dt) else dt
	emitAll(f, BeamLogic.endStroke(f.stroke, rp, rdt, true))
	BeamLogic.exitDrain(f, function()
		send(f, now)
	end)
end

-- Studio QA probe (BeamQA "probe" / "probeRead", rev 69): per heating frame, whether anything melted
-- while the beam point was off every line (must never happen), how far the melt sits from the beam,
-- and how far the local melt leads the server's (the block's Progress attribute).
type Probe = {
	untilT: number,
	frames: number, -- frames with the beam on the face
	onLine: number, -- of them, with the beam point on a line
	melting: number, -- frames that melted something
	-- frames that melted with the beam point held still (moved less than Trace.STEP) off every line:
	-- must stay 0 (owner rev 69: holding beside the line melts nothing)
	offLineMelt: number,
	localOverServer: number, -- max(local melted share - server Progress)
	syncs: number, -- server re-syncs (traceSync) while probing
	last: Vector2?, -- the beam point last frame (face units)
}
local probe: Probe? = nil

-- `layer`: the melt's layer when the frame began (a burst in the frame moves it on; round 6 S6).
local function sampleProbe(f: Focus, p: Vector2?, melting: boolean, layer: number, now: number)
	local pr = probe
	if not pr or now > pr.untilT then
		return
	end
	local last = pr.last
	pr.last = p
	if not p then
		return
	end
	pr.frames += 1
	if TraceLogic.onLine(f.melt, p.X, p.Y) then
		pr.onLine += 1
	end
	if melting then
		pr.melting += 1
		if BeamLogic.offLineMelt(f.melt, layer, last, p, true) then
			pr.offLineMelt += 1
		end
	end
	local server = f.part:GetAttribute("Progress")
	if type(server) == "number" then
		pr.localOverServer = math.max(pr.localOverServer, TraceLogic.progress(f.melt) - server)
	end
end

-- Feedback while melting (rev 66 feel, rev 69 melt; spec rev 125 "ASMR"): a quiet continuous contact
-- hiss whose volume and pitch follow the melt rate (ThawFeel.hiss: eased, never switched on and off frame
-- by frame; `contact`: the ember is warm or hot, held through frames that melt nothing), and a quiet
-- crackle now and then as the ice gives (rate-limited; the layer split's crack is the loud one).
local function feedback(f: Focus, contact: boolean, melting: boolean, melted: number, now: number, dt: number)
	local vol, pitch = ThawFeel.hiss(f.hiss, if dt > 0 then melted / dt else 0, contact, dt)
	f.sizzleVol = vol
	if vol > 0.01 and not f.sizzle then
		f.sizzle = Sfx.play("thaw_sizzle", nil, 0, 0)
	end
	local s = f.sizzle
	if s then
		pcall(function()
			s.Volume = Sfx.volume("thaw_sizzle") * vol
			s.PlaybackSpeed = pitch
		end)
	end
	if melting then
		f.crackleArc += melted
		if f.crackleArc >= BeamController.CRACKLE_EVERY and now - f.crackleAt >= BeamController.CRACKLE_GAP then
			f.crackleArc = math.random() * 0.2
			f.crackleAt = now
			Sfx.play("ice_crackle", nil, 0.12, 0.3 + math.random() * 0.2)
		end
	end
end

-- The crack (one exit for every path that sees it: the Cracked attribute, the block gone, the
-- BlockCracked notice; Codex audit B3): the camera comes back facing the block after the crack's hold,
-- so the shards and the pet bolting out are on screen when the chase starts.
local function crackExit(f: Focus)
	if focus == f then
		BeamController.exit(f.part.Position)
	end
end

-- Spec rev 161b (F-g): the line holds the last traceSync brought, as they stand now (each ends on its own
-- clock between syncs), on the layer they were sent for; a line whose hold starts or ends is drawn again.
local function applyHeld(f: Focus, now: number)
	local m = f.melt
	if next(f.held) == nil and m.blocked == nil then
		return
	end
	TraceLogic.setHeld(m, if m.layer == f.heldLayer then CoThawLogic.heldAt(f.held, now) else {})
end

local function step(dt: number)
	local f = focus
	if not f then
		local release = pendingCam and pendingCam.release
		local camera = Workspace.CurrentCamera
		if release and camera and camera.CameraType == Enum.CameraType.Scriptable then
			local t = (os.clock() - release.started) / BeamController.CRACK_HOLD
			camera.CFrame = release.from * CFrame.new(0, 0, release.distance * ShakeLogic.release(t))
		end
		return
	end
	if not f.part.Parent or f.part:GetAttribute("Cracked") == true then
		crackExit(f)
		return
	end
	if not inRange(f.part, true) then
		BeamController.exit() -- the player walked beyond REACH_KEEP
		return
	end
	local now0 = os.clock()
	if f.overheatAt and now0 >= f.overheatAt then
		BeamController.exit() -- R42: the overheat's flash has shown; the attempt is over
		return
	end
	-- OVH-01: the tool cluster's bar follows the predicted meter (the server's after every traceSync).
	-- Rev 124: an overheat (predicted, or the server's notice) shows the bar full until focus ends; before,
	-- the bar hid the moment it filled and the player never saw it full
	local mt = f.melt and f.melt.meter
	if showMeter and mt then
		showMeter(if mt.over or f.overheatAt then mt.cap else mt.heat, mt.cap)
		meterShown = true
	elseif showMeter and meterShown then
		showMeter(nil, nil)
		meterShown = false
	end
	local band = HudController.topBandBottom()
	BandClear.update(if band > 0 then band + GuiService:GetGuiInset().Y else 0, f.camBase, f.face)
	local now = os.clock()
	settle(f, now, dt)
	-- held once ReservedBy is this player and the server's melt for this entry has arrived (round 6 S5:
	-- a re-entry holds ReservedBy from the start; a report before the traceSync carried a fresh melt)
	local hold = BeamLogic.reservation(
		f.part:GetAttribute("ReservedBy") == player.UserId or BeamController.helping(f.part),
		f.synced,
		f.confirmed,
		now - f.since,
		BeamController.CONFIRM_WAIT,
		f.overheatAt ~= nil
	)
	if hold == "drop" then
		BeamController.exit() -- the server refused or dropped the reservation (it sent the reason)
		return
	end
	f.confirmed = hold == "held"
	-- walking away: a walk key held on purpose (not a tap, not while typing) leaves focus
	local walking = UserInputService:GetFocusedTextBox() == nil
		and (
			UserInputService:IsKeyDown(Enum.KeyCode.W)
			or UserInputService:IsKeyDown(Enum.KeyCode.A)
			or UserInputService:IsKeyDown(Enum.KeyCode.S)
			or UserInputService:IsKeyDown(Enum.KeyCode.D)
		)
	if not walking then
		f.walkSince = nil
	elseif not f.walkSince then
		f.walkSince = now
	elseif now - (f.walkSince :: number) >= BeamController.WALK_HOLD then
		BeamController.exit(nil, true)
		return
	end
	-- gamepad cursor (rev 105): on the face until the stick first moves it, the stick latched while
	-- still held from before focus, a curved response; drawn exactly where it aims (a DeviceSafeInsets
	-- GUI: viewport px; before, a top-bar-inset GUI and a fixed 36 px drew it 22 px below the hit point
	-- under the 58 px top bar, so a cursor on the line aimed beside it and nothing melted)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		cursor += BeamLogic.padMove(pad, stickNow(), dt, BeamController.CURSOR_SPEED)
		if pad.homing then
			cursor = cursorHome(f) or cursor
		end
		local vp = Workspace.CurrentCamera.ViewportSize
		cursor = Vector2.new(math.clamp(cursor.X, 0, vp.X), math.clamp(cursor.Y, 0, vp.Y))
		if cursorGui then
			cursorGui.Visible = true
			cursorGui.Position = UDim2.fromOffset(cursor.X, cursor.Y)
		end
	end
	local screen = if heating or touch.pos then pointer() else nil
	local p = if screen then toFace(f, screen, aimView(f)) else nil
	-- R42: after an overheat the beam stays off until focus leaves (OVERHEAT_EXIT)
	local held = (heating or touch.pos ~= nil) and not f.overheatAt
	local release = releaseAt
	releaseAt = nil
	local drive = qaDrive
	if drive then
		-- Studio QA: the scripted beam replaces the pointer, one entry per frame
		local e = drive.points[drive.i]
		drive.i += 1
		p = if type(e) == "table" then Vector2.new(e[1], e[2]) else nil
		held = p ~= nil
		if drive.i > #drive.points then
			qaDrive = nil
		end
	end
	if held then
		f.lastHeld = now0
	end
	-- off the face (past MAX_COORD) the beam lifts: the server refuses a whole report with such a point,
	-- the valid samples in it too (Codex audit 2026-12-04 #2); back on the face it lands again
	if p and not TraceLogic.onFace(p.X, p.Y) then
		p = nil
	end
	-- the beam neither shows nor melts while it would start in the ice (FocusFrame.TIP_MIN, Codex audit
	-- 2026-12-04 #5; `settle` moves the character out)
	local tip = if p then nozzleAt() else nil
	if tip and FocusFrame.tipOut(f.face, tip) < FocusFrame.TIP_MIN then
		p = nil
	end
	-- The beam shows and melts from the first frame of heating (rev 69: one sample per frame, its time
	-- since the last one; BeamLogic.traceDt never counts time from before TraceBegin plus its grace);
	-- the samples go to the server once it confirmed the reservation.
	local draw, advance = BeamLogic.frame(held, p ~= nil, f.confirmed)
	updateContact(f)
	applyHeld(f, now)
	local m = f.melt
	m.melting, m.melted, m.warming = false, 0, false
	OverheatLogic.clearFeedback(m.meter) -- OVH-01: this frame's slip / cost / cooling feedback
	local tdt = BeamLogic.traceDt(dt, now - f.since)
	-- the stroke's last stretch counts only up to the lift (audit 05c #2), measured from the last frame
	local rdt = if release then BeamLogic.releaseDt(release.at, f.stepAt, f.since, tdt) else nil
	f.stepAt = now
	local room = f.confirmed or #f.outbox < 3 * BeamController.EARLY_MAX
	local layer0 = m.layer
	ThawStroke.begin(f.fx.cut)
	-- Let go this frame (round 4): the stroke up to where the beam was let go counts first, then the lift
	-- (Trace.LIFT; the server replays it: a warm line the beam leaves may finish there). Codex audit
	-- 2026-12-05b C1: also when a new press already holds the beam again (both between two frames); the
	-- new press then lands fresh. Off the face or lifted without a release point: the lift alone.
	emitAll(
		f,
		BeamLogic.strokeFrame(
			f.stroke,
			if advance and p then p else nil,
			release ~= nil,
			if release then releasePoint(f, release.pos) else nil,
			tdt,
			room,
			rdt
		)
	)
	local melting, melted = m.melting, m.melted
	if f.synced then
		f.traced = BeamLogic.traceStarted(f.traced, melted)
	end
	paintMelt(f)
	-- Normal final layers finish in place (no layer increment). Only the
	-- replicated Cracked event can actually release shards or reveal the pet.
	local cut = f.fx.cut
	if cut.at and TraceLogic.complete(m) then
		IceBreak.mark(f.part, cut.at, f.face.n, cut.tangent)
	end
	local ember = placeEmber(f, melting, m.warming, now)
	missFeedback(f, if draw then p else nil, dt)
	-- the beam after the frame's samples: one look on and off the lines, set by the power mode (spec rev
	-- 121); the overheat tint on its colour held against blinking (OVH-01, BeamLogic.holdTint)
	local drawn = if draw then p else nil
	local heatNow = m.meter
	local want = if heatNow and heatNow.cost then 1 elseif heatNow and heatNow.slip then 0.5 else 0
	beamTint = BeamLogic.holdTint(tintHold, if drawn then want else 0, now)
	showBeam(if drawn then toWorld(f, drawn, 0.1) else nil, BeamLogic.look(m, drawn, melting, m.warming))
	feedback(f, ember ~= "off", melting, melted, now, dt)
	if probe then
		sampleProbe(f, p, melting, layer0, now)
	end
	-- spec rev 161e (owner 2026-12-09: "No, bring it back"; rev 125 had removed it): the rev 24-124 camera
	-- shake while the beam is on the block, on top of the focus camera (ShakeLogic: two-octave noise, about
	-- 0.0045 x the camera distance and 0.35 degrees of roll, +4 % per heater tier, in over ~0.15 s, out over
	-- ~0.5 s); off by Settings "Camera shake" or Reduced Motion. The pointer aims through the view as drawn
	-- (`aimView`), so what is under the pointer is what melts
	local canShake = ShakeLogic.wanted(true, SettingsController.shown("cameraShake"), GuiService.ReducedMotionEnabled)
	local wantShake = draw and p ~= nil and canShake
	f.shake, f.shakeV = ShakeLogic.step(f.shake, f.shakeV, wantShake, dt)
	local off = CFrame.identity
	if f.shake > 0 then
		local dx, dy, roll = ShakeLogic.offset(now, f.shake, beamTier, f.camDist)
		off = CFrame.new(dx, dy, 0) * CFrame.Angles(0, 0, roll)
	end
	if canShake and SettingsController.shown("lowFx") ~= true then
		local chip = f.chipAt >= f.pulseAt - 0.025
		local kick = f.camDist * ShakeLogic.impact(now - (if chip then f.chipAt else f.pulseAt), chip)
		off *= CFrame.new(0, -0.12 * kick, kick)
	end
	f.shakeOff = off
	local cam = Workspace.CurrentCamera
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable -- focus owns the camera (a Studio capture resets it)
	end
	local view = f.camBase * off
	if cam.CFrame ~= view then
		cam.CFrame = view -- settled: exactly the focus framing (blending in `settle`)
	end
	placeDwell(f)
	fadeBody(f, dt)
	fadeHeld(f, p, dt)
	flush(f, now)
end

function BeamController.init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BeamCursor"
	gui.ResetOnSpawn = false
	-- viewport px: the device safe area's top-left, as pointer() and toFace measure (rev 105)
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 5
	local dot = Instance.new("Frame")
	dot.Name = "Cursor"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(22, 22)
	dot.BackgroundColor3 = BEAM
	dot.BackgroundTransparency = 0.2
	dot.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = dot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.palette.stroke
	stroke.Thickness = 2
	stroke.Parent = dot
	dot.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	cursorGui = dot

	-- the dwell cue (placeDwell): a 44 x 7 px rounded bar, no text, never takes input
	local dwellGui = Instance.new("ScreenGui")
	dwellGui.Name = "BeamDwell"
	dwellGui.ResetOnSpawn = false
	dwellGui.ScreenInsets = Enum.ScreenInsets.None -- offsets are full-screen px (DwellCue.placeIn)
	dwellGui.DisplayOrder = 5
	local origin = Instance.new("Frame")
	origin.Name = "Origin"
	origin.BackgroundTransparency = 1
	origin.Size = UDim2.fromOffset(0, 0)
	origin.Active = false
	origin.Parent = dwellGui
	local bar = Instance.new("Frame")
	bar.Name = "Dwell"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(DwellCue.SIZE.X, DwellCue.SIZE.Y)
	bar.BackgroundColor3 = SideCracks.RIM_PART.color
	bar.BackgroundTransparency = 0.25
	bar.BorderSizePixel = 0
	bar.Active = false
	bar.Visible = false
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0.5, 0)
	barCorner.Parent = bar
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = WARM
	fill.BorderSizePixel = 0
	fill.Active = false
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	fill.Parent = bar
	bar.Parent = dwellGui
	local safeGui = Instance.new("ScreenGui")
	safeGui.Name = "BeamDwellSafe"
	safeGui.ResetOnSpawn = false
	safeGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local safe = Instance.new("Frame")
	safe.Name = "Safe"
	safe.BackgroundTransparency = 1
	safe.Size = UDim2.fromScale(1, 1)
	safe.Active = false
	safe.Parent = safeGui
	-- the device safe area's top-left: Camera.ViewportSize's area, where WorldToViewportPoint measures from
	local viewGui = Instance.new("ScreenGui")
	viewGui.Name = "BeamDwellView"
	viewGui.ResetOnSpawn = false
	viewGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	local view = Instance.new("Frame")
	view.Name = "View"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromOffset(0, 0)
	view.Active = false
	view.Parent = viewGui
	dwellGui.Parent = player:WaitForChild("PlayerGui")
	safeGui.Parent = player:WaitForChild("PlayerGui")
	viewGui.Parent = player:WaitForChild("PlayerGui")
	dwellUi = { host = dwellGui, bar = bar, fill = fill, origin = origin, view = view, safe = safe }
end

function BeamController.start(_snapshot: { [string]: any })
	-- Thaw (LMB / F / R2 / A in focus): enter focus on the block under the mouse or the nearest one;
	-- the same press keeps heating while it is held (no second press needed), a release stops it
	InputController.on("Thaw", function()
		thawHeld = true
		if focus then
			heating = true
			return
		end
		local target: BasePart? = nil
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			target = blockAt(UserInputService:GetMouseLocation())
		end
		target = target or nearestBlock()
		if target and BeamController.enter(target) then
			heating = BeamLogic.heatOnEnter(UserInputService.PreferredInput == Enum.PreferredInput.Touch, thawHeld)
		end
	end)
	InputController.onReleased("Thaw", function()
		if focus and heating and not touch.pos then
			releaseAt = BeamLogic.release(pointer(), os.clock())
		end
		thawHeld = false
		heating = false
	end)
	HudController.onExitFocus(function()
		BeamController.exit(nil, true) -- an explicit Exit: the closing stroke is sent first (C2)
	end)

	-- touch: a tap on a block enters focus; in focus a held finger heats 70 px above it. Only the finger
	-- that went down first steers the beam: a second finger neither moves nor clears it (audit 3.1). The
	-- finger that opened focus is that first finger (Codex audit B2): hold and drag it to trace.
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed then
			return
		end
		local pos = touchAt(input)
		if focus then
			BeamLogic.touchStep(touch, "began", input, pos)
		else
			-- rev 125: the finger that tapped the block into focus heats nothing (BeamLogic.heatOnEnter); the
			-- next finger down traces
			local target = blockAt(pos)
			if target and BeamController.enter(target) and BeamLogic.heatOnEnter(true, true) then
				BeamLogic.touchStep(touch, "began", input, pos)
			end
		end
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if focus then
			BeamLogic.touchStep(touch, "moved", input, touchAt(input))
		end
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if focus and input == touch.input then
			-- a cancelled touch (UserInputState.Cancel) keeps no release: the stroke ends on the lift alone
			releaseAt = BeamLogic.release(
				BeamLogic.fingerAim(touchAt(input), Workspace.CurrentCamera.ViewportSize.Y),
				os.clock(),
				input.UserInputState == Enum.UserInputState.Cancel
			)
		end
		BeamLogic.touchStep(touch, "ended", input, nil)
	end)
	-- the window lost focus (alt-tab, a system gesture, a call): the beam lifts; the melt is kept
	UserInputService.WindowFocusReleased:Connect(function()
		heating = false
		thawHeld = false
		touch.input, touch.pos = nil, nil
	end)

	-- server corrections and the crack
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload, extra)
		local f = focus
		-- only this entry's syncs (audit 05c #4: one from the previous visit may still be in flight)
		if kind == "traceSync" and f and BeamLogic.syncFor(payload, f.id, f.entry) then
			if probe then
				probe.syncs += 1
			end
			adopt(f, payload)
			f.synced = true
		elseif kind == "overheat" and type(payload) == "string" then
			-- OVH-01 (R42): the tool overheated on block `payload`; the player waits until `extra` (server
			-- time) on that block only. The beam stops now; focus leaves after the bar's flash.
			if type(extra) == "number" and extra == extra then
				cooldownUntil[payload] = extra
			end
			if f and f.id == payload and not f.overheatAt then
				Sfx.play("overheat_burst", nil, 0) -- rev 125: the overheat's own sound
				f.overheatAt = os.clock() + BeamController.OVERHEAT_EXIT
				heating = false
				thawHeld = false
				touch.input, touch.pos = nil, nil
			end
		elseif kind == "reject" and f and not f.confirmed and type(payload) == "table" then
			-- review 2026-12-08 low 7: the server names the block it refused (`blockId`); a late refusal of
			-- an earlier block never ends this focus or pulses this block's ring (a payload without one, a
			-- handler error, still ends the unconfirmed focus)
			-- (spec rev 160: and the entry it refused; quiet refusals such as `face` arrive too, so the focus
			-- ends now instead of after CONFIRM_WAIT; BeamLogic.refusalFor)
			if BeamLogic.refusalFor(payload, f.id, f.entry) then
				-- the server refused the reservation: drop focus and its local (unsent) melt now, not
				-- after the confirmation timeout; HudController shows the reason (ICE-06: for `reserved`,
				-- another player took the block first, the name ring pulses instead of a toast)
				if payload.reason == "reserved" then
					BeamController.refuseReserved(f.part, true)
				end
				BeamController.exit()
			end
		end
	end)
	Net.event("BlockCracked").OnClientEvent:Connect(function(blockId)
		local f = focus
		if f and f.id == blockId then
			crackExit(f)
		end
	end)
	player.CharacterRemoving:Connect(function()
		BeamController.exit()
	end)

	RunService.RenderStepped:Connect(step)

	-- Studio QA hook: tests drive focus and the beam point without real input devices
	if RunService:IsStudio() then
		local qa = Instance.new("BindableFunction")
		qa.Name = "BeamQA"
		qa.OnInvoke = function(cmd: string, a: any, b: any): any
			if cmd == "enter" then
				local part = nil
				for _, inst in CollectionService:GetTagged("IceBlock") do
					if inst:GetAttribute("BlockId") == a and inst:IsA("BasePart") then
						part = inst
					end
				end
				return part ~= nil and BeamController.enter(part)
			elseif cmd == "faceToScreen" then
				local f = focus
				if not f then
					return nil
				end
				local pt =
					Workspace.CurrentCamera:WorldToViewportPoint(toWorld(f, Vector2.new(a, b), ThawGlaze.OUT_CORE))
				return { pt.X, pt.Y }
			elseif cmd == "seams" then
				-- the drawn layer's lines: points (face units), length (screen-consistent units), melted
				-- share and whether closed
				local f = focus
				if not f then
					return nil
				end
				local m = f.melt
				local out = {}
				for i, l in (m.layers[m.layer] or {}) :: { TraceLogic.Line } do
					local pts = {}
					for k = 1, #l.xs do
						table.insert(pts, { l.xs[k] / m.sx, l.ys[k] / m.sy })
					end
					local sum = 0
					for _, v in l.melt do
						sum += v
					end
					-- spec rev 161b: `held`, another player holds the line (drawn faint, the beam does nothing there)
					out[i] = {
						points = pts,
						length = l.length,
						melted = sum / #l.melt,
						closed = l.open <= 0,
						held = TraceLogic.held(m, i),
					}
				end
				return out
			elseif cmd == "exit" then
				BeamController.exit()
				return true
			elseif cmd == "controls" then
				-- switch character controls the way focus does, without focus (input checks)
				setControls(a == true)
				return controlsPath
			elseif cmd == "state" then
				local f = focus
				local m = f and f.melt
				return {
					focus = f ~= nil,
					confirmed = f ~= nil and f.confirmed,
					synced = f ~= nil and f.synced,
					heating = heating,
					camType = Workspace.CurrentCamera.CameraType.Name,
					controls = controlsPath,
					camCF = { Workspace.CurrentCamera.CFrame:GetComponents() },
					-- rev 69 melt: the trace face, layer, seconds per spot, contact, melted share
					face = f and f.faceK,
					layer = m and m.layer,
					layers = m and #m.layers,
					need = m and m.need,
					width = f and f.thaw.width,
					thick = f and f.thick,
					contact = f and f.contact,
					ppu = f and f.ppu,
					progress = m and TraceLogic.progress(m),
					complete = m ~= nil and TraceLogic.complete(m),
					outbox = f and #f.outbox // 3,
					-- the walk to the thaw spot (rev 30): still walking or turning, and the side of the face
					walking = f ~= nil and (f.walk ~= nil or f.turn ~= nil),
					-- the focus camera has settled: no walk, no turn and no camera blend left (FOL-03 checks)
					settled = f ~= nil and f.walk == nil and f.turn == nil and f.camFrom == nil,
					side = f and f.side,
					-- studs from the face plane to where the beam starts (negative: inside the ice; owner
					-- 2026-12-04 "the beam comes out of the middle of the ice"), FocusFrame.NOZZLE_CLEAR wanted
					nozzleOut = f and (function(): number?
						local at = nozzleAt()
						return if at then FocusFrame.tipOut(f.face, at) else nil
					end)(),
					-- the live nozzle check after the walk (Codex audit #5): 0 not yet, 1 turned out, 2 stepped
					-- back, 3 done
					stance = f and f.stance,
					-- spec rev 161g: the entry stepped the character aside out of the view, the steps aside
					-- while tracing, and its box's clearance of the face on the focus camera at the last check
					-- (half-view units; negative: over the face)
					aside = f ~= nil and f.aside,
					asides = f and f.asides,
					viewClear = f and f.viewClear,
					-- the nozzle kept clear through the trace (QA 2026-12-05 P2): the nearest it came to
					-- the face since the stance (studs, LIVE_CLEAR wanted) and the keeper's turn (degrees)
					nozzleMin = f and f.nozzleMin < math.huge and f.nozzleMin or nil,
					keepTurn = f and math.deg(f.keeper.turned),
					keepBacked = f ~= nil and f.keeper.backed,
					-- the held heater and arm faded over the beam's point or an open line (QA 2026-12-05 P3,
					-- round 7 S7), 0..HELD_FADE
					heldFade = f and f.heldFade,
					-- the hit under the beam last drawn (BeamLogic.look: "hot" an open spot, "aim" elsewhere, "off");
					-- spec rev 121: the beam looks the same in both
					beamLook = beamLook,
					-- round 5 S2: the character's other parts faded over the face (names, BODY_FADE at most)
					bodyFaded = f and (function(): { string }
						local names = {}
						for part in f.bodyFade do
							table.insert(names, part.Name)
						end
						return names
					end)(),
					-- round 5 S1: the focus camera's pitch (degrees; PITCH unless raised over world solids)
					camPitch = f and math.deg(math.asin(math.clamp(-f.camBase.LookVector.Y, -1, 1))),
					-- world billboards hidden under the HUD band, over the face, or on the own character
					-- (round 8 S10: `own`) (UI/BandClear)
					billboards = BandClear.stats(),
					-- round 8 S9: other ice blocks near the sight lines and the ones hidden (UI/FocusClear)
					blocks = f and FocusClear.blocks(),
					-- round 9 S11: world props in the view; decor Models faded whole, those over the face on
					-- screen, single architecture parts faded (UI/FocusClear)
					props = f and FocusClear.propState(),
					-- the dwell cue (QA 2026-12-05): shown, its fill (0-1, -1 hidden) and its centre
					-- (full-screen px, the host's offsets since round 5 C5)
					dwell = f and dwellUi and {
						visible = dwellUi.bar.Visible,
						fill = f.fx.dwellShown,
						x = dwellUi.bar.Position.X.Offset,
						y = dwellUi.bar.Position.Y.Offset,
						w = dwellUi.bar.AbsoluteSize.X,
						h = dwellUi.bar.AbsoluteSize.Y,
					},
					-- the shake (rev 161e: back, ShakeLogic) and how far the camera sits from the focus framing
					shake = f and f.shake,
					seamAge = f and f.pulseAt > 0 and os.clock() - f.pulseAt or nil,
					chipAge = f and f.chipAt > 0 and os.clock() - f.chipAt or nil,
					releasing = pendingCam ~= nil and pendingCam.release ~= nil,
					focusDistance = f and f.camDist,
					camOffset = f and (Workspace.CurrentCamera.CFrame.Position - f.camBase.Position).Magnitude,
					camTurn = f
						and math.deg(
							math.acos(
								math.clamp(Workspace.CurrentCamera.CFrame.UpVector:Dot(f.camBase.UpVector), -1, 1)
							)
						),
				}
			elseif cmd == "heat" then
				-- hold (true) or release (false) the beam without an input device
				heating = a == true
				return heating
			elseif cmd == "drive" then
				-- a scripted beam, one entry per frame: { u, v } in face units, or false (lifted). Returns
				-- the frames queued.
				if not focus or type(a) ~= "table" then
					return 0
				end
				qaDrive = { points = a, i = 1 }
				return #a
			elseif cmd == "driving" then
				return if qaDrive then #qaDrive.points - qaDrive.i + 1 else 0
			elseif cmd == "aim" then
				-- aim at face point (a, b) in face units instead of the mouse (nil: the pointer again);
				-- review captures have no real mouse over the view
				testAim = if type(a) == "number" and type(b) == "number" then Vector2.new(a, b) else nil
				return testAim ~= nil
			elseif cmd == "paint" then
				-- what is drawn: per line the samples, how many show a core (not closed) and whether
				-- closed; the ember; the parts in the focus model
				local f = focus
				if not f then
					return nil
				end
				local lines = {}
				for k, lfx in f.fx.lines do
					-- samples with a core still drawn
					local cores = 0
					for _, list in lfx.strokes do
						for _, st in list do
							if st.core.Material == Enum.Material.Neon and st.core.Transparency < 1 then
								cores += 1
								break
							end
						end
					end
					-- spec rev 161: side cracks built and showing (and a closed shape's kind)
					local side, shown = 0, 0
					for _, list in lfx.side do
						for _, c in list do
							side += 1
							if c.a.Transparency < 1 then
								shown += 1
							end
						end
					end
					local line = f.melt.layers[f.fx.layer] and f.melt.layers[f.fx.layer][k]
					lines[k] = {
						samples = #lfx.strokes,
						cores = cores,
						lastSpots = lfx.lastSpots == true,
						closed = lfx.closed,
						shape = line ~= nil and line.closed,
						side = side,
						sideShown = shown,
					}
				end
				local ember = f.fx.ember
				return {
					layer = f.fx.layer,
					lines = lines,
					thick = f.fx.thick,
					ember = {
						visible = ember.Transparency < 1,
						heat = f.fx.heat.Enabled,
						pos = { ember.Position.X, ember.Position.Y, ember.Position.Z },
					},
					parts = #f.model:GetDescendants(),
				}
			elseif cmd == "probe" then
				probe = {
					untilT = os.clock() + (if type(a) == "number" then a else 10),
					frames = 0,
					onLine = 0,
					melting = 0,
					offLineMelt = 0,
					localOverServer = -math.huge,
					syncs = 0,
					last = nil,
				}
				return true
			elseif cmd == "probeRead" then
				local pr = probe
				if not pr then
					return nil
				end
				return {
					frames = pr.frames,
					onLine = pr.onLine,
					melting = pr.melting,
					offLineMelt = pr.offLineMelt,
					localOverServer = pr.localOverServer,
					syncs = pr.syncs,
				}
			elseif cmd == "beam" then
				-- the drawn beam: origin attachment (heater Tip or hand), colours and width (HTR-01)
				local bp = beamParts
				local origin = bp and bp.beam.Attachment0
				return {
					enabled = bp ~= nil and bp.beam.Enabled,
					origin = if origin then origin:GetFullName() else nil,
					fromTip = origin ~= nil and origin.Name == "Tip",
					color = bp and bp.color and bp.color:ToHex(),
					core = bp and bp.core and bp.core:ToHex(),
					width0 = bp and bp.beam.Width0,
					-- spec rev 121: the end's width, the power mode whose style is drawn and the overheat tint
					width1 = bp and bp.beam.Width1,
					mode = bp and bp.mode,
					tint = bp and bp.tint,
					-- spec rev 149: the worn look (the BeamLook attribute) the drawn colours must show
					look = player:GetAttribute(BEAM_LOOK),
				}
			end
			return nil
		end
		qa.Parent = player:WaitForChild("PlayerScripts") -- PlayerGui is cleared on respawn
	end
end

return BeamController
