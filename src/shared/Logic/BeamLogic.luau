--!strict
-- Heat beam rules for the client (GAME_SPEC §4 Thaw visuals; UPG-01 follow-up B; HTR-01): where the
-- beam starts and how it looks (the held heater's Handle.Tip and its BeamColor / BeamCore / tier, or
-- the hand and the default colours without a heater), and when a frame draws the beam or advances
-- the trace. Reads Instances, changes nothing: Controllers/BeamController applies the result, and
-- tests/Beam.spec.luau checks it in Edit.

local Style = require(script.Parent.Parent.Config.Style)
local Trace = require(script.Parent.Parent.Config.Trace)
local TraceLogic = require(script.Parent.TraceLogic)

local BeamLogic = {}

BeamLogic.DEFAULT_COLOR = Color3.fromHex("#FF9A3C") -- the beam before HTR-01 (and the Pocket Heater's)
BeamLogic.DEFAULT_CORE = Color3.fromHex("#FFD27A")
BeamLogic.CORE_LIFT = 0.55 -- a heater without BeamCore: its colour this far towards white at the tool
BeamLogic.WIDTH_STEP = 0.06 -- beam width x (1 + 0.06 x (tier - 1)): Divine Sun x1.66

export type Source = {
	tip: Attachment?, -- the held heater's Handle.Tip: the beam starts here
	hand: BasePart?, -- without a tip: the right hand (the pre-HTR-01 behaviour)
	color: Color3, -- beam end, glow and light
	core: Color3, -- beam start (the hot core at the tool)
	width: number, -- multiplier for the beam widths
	tier: number?, -- the held heater's tier, if any
	look: string?, -- STY-01: the worn beam look (Config/Style id) that coloured it, if any
}

local function color3(v: any): Color3?
	return if typeof(v) == "Color3" then v else nil
end

-- The heater Tool the character holds: a Tool child carrying HeaterTier (Systems/HeaterTool).
function BeamLogic.heldHeater(character: Instance?): Tool?
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and type(child:GetAttribute("HeaterTier")) == "number" then
			return child
		end
	end
	return nil
end

local function hand(character: Instance?): BasePart?
	if not character then
		return nil
	end
	local h = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if h and h:IsA("BasePart") then h else nil
end

-- Where the beam starts and its colours for a character. With a held heater: its Handle.Tip (the
-- hand if the tip is missing), BeamColor (default colour if missing), BeamCore (else the colour
-- lifted towards white) and a width that grows with the tier. Without one: the hand, the default
-- colours, width 1.
function BeamLogic.source(character: Instance?): Source
	local tool = BeamLogic.heldHeater(character)
	if not tool then
		return {
			tip = nil,
			hand = hand(character),
			color = BeamLogic.DEFAULT_COLOR,
			core = BeamLogic.DEFAULT_CORE,
			width = 1,
			tier = nil,
		}
	end
	local handle = tool:FindFirstChild("Handle")
	local tip = handle and handle:FindFirstChild("Tip")
	local color = color3(tool:GetAttribute("BeamColor"))
	local core = color3(tool:GetAttribute("BeamCore"))
	local tier = tool:GetAttribute("HeaterTier") :: number
	local level = if tier == tier then math.clamp(math.floor(tier), 1, 12) else 1
	local c = color or BeamLogic.DEFAULT_COLOR
	return {
		tip = if tip and tip:IsA("Attachment") then tip else nil,
		hand = hand(character),
		color = c,
		core = core or (if color then c:Lerp(Color3.new(1, 1, 1), BeamLogic.CORE_LIFT) else BeamLogic.DEFAULT_CORE),
		width = 1 + BeamLogic.WIDTH_STEP * (level - 1),
		tier = level,
	}
end

-- STY-01 (R28): `src` in a worn beam look (the player's BeamLook attribute; Config/Style): a copy with
-- the look's core and edge colours. Only the colours change (no width, tip or tier: a look never
-- changes power); nil, "", an unknown id or a non-string returns `src` itself.
function BeamLogic.withLook(src: Source, lookId: any): Source
	local look = if type(lookId) == "string" then Style.lookById[lookId] else nil
	if not look then
		return src
	end
	local out = table.clone(src)
	out.color = look.edge
	out.core = look.core
	out.look = look.id
	return out
end

-- The look resolution of the own beam (STY-01; spec rev 149): `cache` keeps the last source with the
-- look key and the character it was made for. The caller reads the BeamLook attribute on every frame and
-- clears `cache.src` when the character's parts change (a heater equipped or swapped); a new look, a new
-- character (a respawn) or a cleared cache makes a new source, so the drawn look never lags the
-- attribute: it shows from a beam's first frame, right after it is worn or taken off, and after a
-- respawn or a re-equip.
export type LookCache = { src: Source?, srcLook: string?, srcChar: Instance? }

function BeamLogic.cachedSource(cache: LookCache, character: Instance?, lookId: any): Source
	local key = if type(lookId) == "string" then lookId else ""
	local cached = cache.src
	if cached and cache.srcLook == key and cache.srcChar == character then
		return cached
	end
	local src = BeamLogic.withLook(BeamLogic.source(character), lookId)
	cache.src, cache.srcLook, cache.srcChar = src, key, character
	return src
end

-- The R42 overheat tint's colour (OVH-01: the beam turns towards it on a free slip and a costly miss).
BeamLogic.OVERHEAT_TINT = Color3.fromHex("#FF4A1C")

-- The drawn beam's colours for `src` (BeamLogic.source, BeamLogic.withLook) under the overheat tint
-- `tint` (0 none, 0.5 a free slip, 1 a costly miss; BeamLogic.holdTint): (core at the tool, edge at the
-- end, the tint applied). Spec rev 149 (owner 2026-12-08: "the laser colour I chose is not applied at
-- once, only after a while, and not always; on overheat it turns default anyway"): rev 106-148 lerped
-- every beam's colour to OVERHEAT_TINT (the edge all the way at 1), so a worn look read as the default
-- orange beam on every slip and miss, at an overheat above all. A worn look (`src.look`) is now drawn
-- in its own colours on every frame, never tinted; the overheat warning is the miss disc, its light,
-- the strain hum and the bar (rev 125). The heater's own colour keeps the tint.
function BeamLogic.colors(src: Source, tint: number): (Color3, Color3, number)
	local t = if src.look ~= nil or type(tint) ~= "number" or tint ~= tint then 0 else math.clamp(tint, 0, 1)
	if t <= 0 then
		return src.core, src.color, 0
	end
	return src.core:Lerp(BeamLogic.OVERHEAT_TINT, t * 0.5), src.color:Lerp(BeamLogic.OVERHEAT_TINT, t), t
end

-- One frame of Thaw focus. `heating`: a held press or a finger on the screen; `onFace`: the beam
-- point hits the trace face's plane; `confirmed`: the server's reservation has arrived. Returns
-- (draw, advance, send). The beam is drawn and melts locally from the first frame of heating, without
-- waiting a round trip for the reservation (heat-lag fix; the melt time is bounded by
-- BeamLogic.traceDt). Samples are sent only once the server confirmed the reservation (R4, R5): the
-- server decides, a refused begin drops focus and its local melt.
function BeamLogic.frame(heating: boolean, onFace: boolean, confirmed: boolean): (boolean, boolean, boolean)
	local draw = heating and onFace
	return draw, draw, confirmed
end

-- The focus's reservation this frame (BeamController.step): "held" once the block's ReservedBy is this
-- player (`mine`) and the server's melt for this entry has arrived (`synced`: a traceSync, sent on
-- every TraceBegin it takes); "drop" when a held reservation is lost or none came within `limit`
-- seconds of TraceBegin (`waited`); else "wait". Reports go out only while held (BeamLogic.frame).
-- Round 6 (Studio QA S5): on a re-entry within the reservation, ReservedBy is already this player, so
-- the focus counted itself confirmed in its first frame and sent an empty report carrying its fresh
-- melt's share before the server's melt arrived: one `drift` re-sync per re-entry.
function BeamLogic.reservation(
	mine: boolean,
	synced: boolean,
	confirmed: boolean,
	waited: number,
	limit: number,
	showingOverheat: boolean?
): "held" | "wait" | "drop"
	-- The server releases the block immediately. The client can finish
	-- its short full-meter flash without retaining reporting rights.
	if showingOverheat then
		return "wait"
	end
	if mine and synced then
		return "held"
	elseif (confirmed and not mine) or waited > limit then
		return "drop"
	end
	return "wait"
end

-- Whether this focus (block `id`, entry `entry`: the number its TraceBegin carried) takes a traceSync
-- payload: adopts it and, the first time, counts its reservation synced (`reservation`). Codex audit
-- 2026-12-05c #4: matched by block id alone, a re-sync from the previous visit that arrived after a
-- re-entry (latency) was adopted (an earlier layer) and unlocked reports the server then refused. The
-- server echoes the entry of the TraceBegin it took on every traceSync of the reservation
-- (Systems/Ice sendSync); a sync of another entry is ignored. A payload without one (a server from
-- before) is taken as before.
function BeamLogic.syncFor(payload: any, id: string, entry: number): boolean
	if type(payload) ~= "table" or payload.blockId ~= id then
		return false
	end
	return payload.entry == nil or payload.entry == entry
end

-- Whether a `reject` Notify ends this unconfirmed focus (block `id`, entry `entry`): a TraceBegin refusal
-- of this block and entry. Review 2026-12-08 low 7: a refusal naming another block never ends it; a loud
-- one naming no block still does. Spec rev 160: the server also names the entry it refused (a refusal of
-- an earlier visit's TraceBegin never ends a new one) and sends quiet refusals (`face`, `cooldown`,
-- `rate`; Guard.tellQuiet) as well, so a refused focus ends at once instead of melting locally for
-- CONFIRM_WAIT seconds that never count. A quiet one that names no entry (a window's sum of rate drops,
-- Guard.rateDrop) is no one call's refusal and ends nothing.
function BeamLogic.refusalFor(payload: any, id: string, entry: number): boolean
	if type(payload) ~= "table" or payload.remote ~= "TraceBegin" then
		return false
	end
	if payload.blockId ~= nil and payload.blockId ~= id then
		return false
	end
	if payload.quiet == true and payload.entry == nil then
		return false
	end
	return payload.entry == nil or payload.entry == entry
end

-- The local melt starts this long after TraceBegin was sent. The server's bank (rev 69: the seconds of
-- beam time it replays, Config/Trace BANK_MAX) fills from when it processed TraceBegin, at least one
-- up-trip later; the first report travels the same way, so the two trips cancel and only their
-- difference (network jitter, server frame phase) is uncovered. This grace covers that difference
-- (tests/Beam.spec.luau simulates it: no report is cut).
BeamLogic.BEGIN_GRACE = 0.05

-- Seconds of a frame that may melt: `dt`, minus any part of it within BEGIN_GRACE of
-- sending TraceBegin (`sinceBegin` seconds ago). The first focus frame's dt also covers time before
-- the press, which must never count as tracing.
function BeamLogic.traceDt(dt: number, sinceBegin: number): number
	return math.max(0, math.min(dt, sinceBegin - BeamLogic.BEGIN_GRACE))
end

-- Whether the press that entered Thaw focus starts heating at once. Spec rev 125 (owner 2026-12-06:
-- "at the start of the thaw some cracks still have thawed segments"): never, on any device; the beam
-- starts with the next press, so the entering press must be released first. Before, a held mouse
-- button, F, R2 or A heated at once and the click's pixel landed on the face through the new focus
-- camera (rev 121's gaps), and since Codex audit B2 the finger that tapped the block steered the beam.
function BeamLogic.heatOnEnter(_touch: boolean, _held: boolean): boolean
	return false
end

-- Where a finger aims the beam (BeamController in Thaw focus): FINGER_OFFSET px above the finger, so
-- the finger does not hide the beam point. Round 4 (Studio gate, phone MEDIUM): a fixed 70 px left the
-- bottom 70 px of the screen out of reach, and a line drawn there could not be traced on a phone (a
-- "can't finish" trap). The offset now fades to 0 over the bottom FINGER_FADE px of the view: the beam
-- stays 70 px above the finger above that band and meets the finger at the bottom edge. In the band the
-- beam moves 1 + FINGER_OFFSET / FINGER_FADE (1.5) times as fast as the finger up and down; no jump,
-- and every row of the view, the bottom one included, is reached by some finger row.
BeamLogic.FINGER_OFFSET = 70
BeamLogic.FINGER_FADE = 140

-- The beam's screen point (viewport px) for a finger at `pos` on a view `viewH` px tall.
function BeamLogic.fingerAim(pos: Vector2, viewH: number): Vector2
	local fade = math.clamp((viewH - pos.Y) / BeamLogic.FINGER_FADE, 0, 1)
	return Vector2.new(pos.X, pos.Y - BeamLogic.FINGER_OFFSET * fade)
end

-- Invert fingerAim, including the linear taper along the bottom of the view.
-- The ring stays on the ice. The touch dot marks where the hand must actually land.
function BeamLogic.touchForAim(aim: Vector2, viewH: number): Vector2
	local offset = BeamLogic.FINGER_OFFSET
	local taper = offset / (BeamLogic.FINGER_FADE + offset)
	return Vector2.new(aim.X, aim.Y + math.clamp((viewH - aim.Y) * taper, 0, offset))
end

-- The gamepad cursor in Thaw focus (spec rev 105, owner 2026-12-05: "with a gamepad the cursor starts
-- at the top of the screen and its progress stays flat for 3-4 s"). It starts on the trace face, at the
-- middle of the first open line of the drawn layer (`homePoint`), and stays there while the camera
-- settles until the stick first moves it. A stick already held when focus opens (the walk up to the
-- block) is latched: it moves nothing until it has come back inside the dead zone. The stick's
-- response is a curve (STICK_CURVE), so a small tilt moves the cursor slowly enough to stay on a line
-- and a full tilt still moves it at the full speed.
BeamLogic.STICK_DEAD = 0.15 -- Thumbstick1 magnitude under which the stick is at rest
BeamLogic.STICK_CURVE = 2 -- speed = full x ((tilt - dead) / (1 - dead)) ^ STICK_CURVE

export type Pad = {
	homing: boolean, -- the cursor follows `homePoint` (no stick move yet this focus)
	latched: boolean, -- the stick was held when focus opened and has not been released yet
}

-- A new focus: `stick` is Thumbstick1's position now (x right, y up).
function BeamLogic.padEnter(stick: Vector2): Pad
	return { homing = true, latched = stick.Magnitude > BeamLogic.STICK_DEAD }
end

-- The cursor's move this frame (viewport px, y down) for Thumbstick1 at `stick` (x right, y up) over
-- `dt` seconds at `speed` px/s full tilt. Releases the latch at rest; the first move ends homing.
function BeamLogic.padMove(pad: Pad, stick: Vector2, dt: number, speed: number): Vector2
	local tilt = stick.Magnitude
	if tilt <= BeamLogic.STICK_DEAD then
		pad.latched = false
		return Vector2.zero
	end
	if pad.latched then
		return Vector2.zero
	end
	pad.homing = false
	local r = math.min((tilt - BeamLogic.STICK_DEAD) / (1 - BeamLogic.STICK_DEAD), 1)
	return Vector2.new(stick.X, -stick.Y) / tilt * (r ^ BeamLogic.STICK_CURVE) * speed * math.max(dt, 0)
end

-- Where the gamepad cursor starts on the face (face units): the middle, by arc length, of the first
-- open line of the drawn layer; the face centre when none is open.
function BeamLogic.homePoint(m: TraceLogic.State?): Vector2
	local lines: { TraceLogic.Line } = if m then m.layers[m.layer] or {} else {}
	for _, l in lines do
		if l.open > 0 and #l.xs > 0 then
			local half = l.length / 2
			local x, y = l.xs[#l.xs], l.ys[#l.ys]
			for i = 2, #l.xs do
				if l.cum[i] >= half then
					local seg = l.cum[i] - l.cum[i - 1]
					local a = if seg > 0 then (half - l.cum[i - 1]) / seg else 0
					x = l.xs[i - 1] + (l.xs[i] - l.xs[i - 1]) * a
					y = l.ys[i - 1] + (l.ys[i] - l.ys[i - 1]) * a
					break
				end
			end
			local mm = m :: TraceLogic.State
			return Vector2.new(x / mm.sx, y / mm.sy)
		end
	end
	return Vector2.zero
end

-- Viewport px (y down) of a point FocusFrame.project put on the screen (-1..1, y up), on a view `vp`
-- px, kept inside it.
function BeamLogic.toViewport(ndc: Vector2, vp: Vector2): Vector2
	return Vector2.new(math.clamp((ndc.X + 1) / 2 * vp.X, 0, vp.X), math.clamp((1 - ndc.Y) / 2 * vp.Y, 0, vp.Y))
end

-- The finger that steers the beam in Thaw focus (Codex audit 2026-12-04, 3.1). `input` is the touch's
-- InputObject, the same object for the whole life of a touch (UserInputService.TouchStarted), so it
-- tells fingers apart. The first finger down captures the beam; other fingers neither move nor clear
-- it; when the captured finger lifts, the beam stops until a new finger goes down.
export type Touch = { input: any?, pos: Vector2? }

function BeamLogic.touchStep(t: Touch, kind: "began" | "moved" | "ended", input: any, pos: Vector2?)
	if kind == "began" then
		if t.input == nil then
			t.input, t.pos = input, pos
		end
	elseif input ~= nil and input == t.input then
		if kind == "moved" then
			t.pos = pos
		else
			t.input, t.pos = nil, nil
		end
	end
end

-- The beam's stroke (BeamController.step, rev 69 samples): at most one sample per frame and at least
-- MIN_SAMPLE seconds apart (a faster frame's time goes to the next sample), so a report at 10 Hz holds
-- at most 12 (Trace.MAX_REPORT 24).
BeamLogic.MIN_SAMPLE = 1 / 120

-- `landing`: the next sample is a landing (Trace.START); `pendingDt`: frame time not given to a sample.
export type Stroke = { landing: boolean, pendingDt: number }

function BeamLogic.stroke(): Stroke
	return { landing = true, pendingDt = 0 }
end

local function push(out: { number }, u: number, v: number, dt: number)
	table.insert(out, u)
	table.insert(out, v)
	table.insert(out, dt)
end

-- Ends the stroke under way (round 4): the stroke up to where the beam was let go (`rp`, face units; nil
-- when unknown or off the face) with `dt` seconds of beam time, then the lift (Trace.LIFT), which the
-- server replays too (a warm line the beam leaves may finish there). Nothing without a stroke. Appends
-- to `out` (u, v, dt triples) and returns it.
function BeamLogic.endStroke(s: Stroke, rp: Vector2?, dt: number, room: boolean, out: { number }?): { number }
	local o = out or {}
	if not s.landing then
		if rp and room then
			local d = math.min(s.pendingDt + math.max(dt, 0), Trace.MAX_DT)
			if d > 0 then
				push(o, rp.X, rp.Y, d)
			end
		end
		push(o, 0, 0, Trace.LIFT)
	end
	s.landing, s.pendingDt = true, 0
	return o
end

-- A release of the beam (BeamController: the Thaw action let go, the steering finger lifted): where it
-- was let go (viewport px) and os.clock() then. Codex audit 2026-12-05c #2: the handlers kept only the
-- point, so the closing sample took the whole next frame (on Exit the whole time since the last frame),
-- also the part after the lift. A cancelled input (`cancelled`: UserInputState.Cancel, the system or
-- another binding took the touch) keeps no release: the stroke ends on the lift alone, with no time.
export type Release = { pos: Vector2, at: number }

function BeamLogic.release(pos: Vector2?, at: number, cancelled: boolean?): Release?
	if pos == nil or cancelled == true then
		return nil
	end
	return { pos = pos, at = at }
end

-- The beam time of a stroke's last stretch, up to a release at `at` (os.clock()): from the last frame
-- (`stepAt`) to the release, never time within BEGIN_GRACE of TraceBegin (`since`, BeamLogic.traceDt),
-- never more than `frameDt` (the frame's melt time, or the time to Exit) and never negative.
function BeamLogic.releaseDt(at: number, stepAt: number, since: number, frameDt: number): number
	return math.max(0, math.min(frameDt, BeamLogic.traceDt(at - stepAt, at - since)))
end

-- One frame of the stroke: the samples to melt and queue, in order (u, v, dt triples). `p`: the beam
-- point on the face while the beam advances (nil: let go, lifted or off the face); `released`: the
-- beam was let go since the last frame, at `rp` (face units, nil when off the face); `tdt` the frame's
-- melt time (BeamLogic.traceDt); `room` whether the queue may take samples.
-- Codex audit 2026-12-05b C1: a release and a new press between two frames (a dropped frame on a
-- phone) lost the lift: the press had set the beam held again before the frame, so the old stroke ran
-- on to the new touch and its lift was never sent. The release now ends its stroke first (its point
-- with the frame's time, then the lift); the new press lands fresh (Trace.START, no time).
-- `rdt`: the release's own beam time (BeamLogic.releaseDt, Codex audit 2026-12-05c #2), else `tdt`.
function BeamLogic.strokeFrame(
	s: Stroke,
	p: Vector2?,
	released: boolean,
	rp: Vector2?,
	tdt: number,
	room: boolean,
	rdt: number?
): { number }
	local out: { number } = {}
	if released and not s.landing then
		BeamLogic.endStroke(s, rp, rdt or tdt, room, out)
	end
	if p and room then
		if s.landing then
			push(out, p.X, p.Y, Trace.START) -- the beam (re)landed: nothing melts until it moves on
			s.landing, s.pendingDt = false, 0
		else
			s.pendingDt += tdt
			if s.pendingDt >= BeamLogic.MIN_SAMPLE then
				push(out, p.X, p.Y, math.min(s.pendingDt, Trace.MAX_DT))
				s.pendingDt = 0
			end
		end
	else
		-- lifted or off the face with no release point: the lift alone
		BeamLogic.endStroke(s, nil, 0, room, out)
	end
	return out
end

-- The Studio QA probe's `offLineMelt` (BeamController.sampleProbe): whether a frame melted (`melting`)
-- with the beam held still (moved less than Trace.STEP from `last`, the point the frame before) off
-- every line. Must never happen (owner rev 69: holding beside a line melts nothing).
-- Round 6 (Studio QA S6): one such frame showed at a layer burst while the new layer stayed at 0. The
-- frame that closes a layer's last line moves the melt on to the next layer in the same frame (which
-- melts nothing for Trace.BURST_GRACE), and the probe tested the point against the new layer's lines
-- only. It now tests the lines of `layer` (the layer when the frame began) and of the current one, and
-- a beam on a line the frame before is leaving it: a warm line it leaves may close there by design
-- (TraceLogic `leave`, round 4), the only melt with the point off every line.
function BeamLogic.offLineMelt(
	m: TraceLogic.State,
	layer: number,
	last: Vector2?,
	p: Vector2,
	melting: boolean
): boolean
	if not melting or not last then
		return false
	end
	if math.sqrt(((p.X - last.X) * m.sx) ^ 2 + ((p.Y - last.Y) * m.sy) ^ 2) >= Trace.STEP then
		return false
	end
	return not (
		TraceLogic.onLine(m, p.X, p.Y, layer)
		or TraceLogic.onLine(m, p.X, p.Y)
		or TraceLogic.onLine(m, last.X, last.Y, layer)
	)
end

-- At most this many reports go out on an explicit Exit (Codex audit 2026-12-05b C2), before TraceEnd:
-- the queue holds under one report at 10 Hz, plus the release and the lift, in one contact group (two
-- after a re-sync narrowed the line; `queueContact`); the spare keeps the bound clear of that. The
-- server's rate limit (15 a second, a burst of 20) takes them with the regular 10 a second.
BeamLogic.EXIT_REPORTS = 4

-- The beam's report queue (BeamController's Focus): the samples not sent yet (u, v, dt triples) and,
-- per sample, the contact it melted with and the layer before it; OVH-01 (rev 106): and the power mode
-- it melted in (PowerLogic wire number; nil list: Normal).
export type Queue = { outbox: { number }, outContact: { number }, outLayer: { number }, outMode: { number }? }

local NORMAL_WIRE = 2 -- PowerLogic.toWire("normal")

-- The contact the next queued sample melts with. Codex audit 2026-12-05c #1: a report carries one
-- contact, and the view's (`view`, BeamController.updateContact) follows the camera, so while the focus
-- camera blended every frame had its own and the queue held one group per sample; the due flush sent
-- one group and Exit two, and the rest of a closing stroke never reached the server. Now the contact
-- is the view's only when the queue is empty (one contact per report interval: a due flush empties it);
-- while samples wait, the queue's own, unless that is wider than `bound` (the server's for the line's
-- thickness, which a re-sync may have narrowed). The server clamps to the same bound, so both melt
-- with the contact the report carries.
-- OVH-01: a sample in another power mode than the last queued one (`mode`, wire number) takes the view's
-- contact in its own mode (a new report: one mode and one contact per report).
function BeamLogic.queueContact(q: Queue, view: number, bound: number, mode: number?): number
	local last = q.outContact[#q.outContact]
	local modes = q.outMode
	local lastMode = if modes then modes[#modes] else nil
	if mode ~= nil and lastMode ~= nil and lastMode ~= mode then
		return view
	end
	if last ~= nil and last <= bound then
		return last
	end
	return view
end

-- Queues one sample that melted with `contact` on layer `layer` (the layer before it), in power mode
-- `mode` (wire number; default Normal).
function BeamLogic.queue(q: Queue, u: number, v: number, dt: number, contact: number, layer: number, mode: number?)
	table.insert(q.outLayer, layer)
	table.insert(q.outContact, contact)
	local modes: { number } = q.outMode or table.create(#q.outContact - 1, NORMAL_WIRE)
	q.outMode = modes
	table.insert(modes, mode or NORMAL_WIRE)
	local o = q.outbox
	table.insert(o, u)
	table.insert(o, v)
	table.insert(o, dt)
end

-- Takes one report off the queue (rev 69 TraceUpdate): the oldest samples that melted with one
-- contact and (OVH-01) one power mode, at most Trace.MAX_REPORT. Returns them, their contact, the layer
-- they start on and their mode (wire number); an empty queue gives no samples with `contact`, `layer`
-- and `mode` (the view's now; default Normal).
function BeamLogic.take(q: Queue, contact: number, layer: number, mode: number?): ({ number }, number, number, number)
	local o = q.outbox
	local n = #o // 3
	local take = math.min(n, Trace.MAX_REPORT)
	local modes = q.outMode
	local c = if n > 0 then q.outContact[1] else contact
	local md = if n > 0 and modes and modes[1] then modes[1] else (mode or NORMAL_WIRE)
	for i = 2, take do
		if q.outContact[i] ~= c or (modes ~= nil and (modes[i] or NORMAL_WIRE) ~= md) then
			take = i - 1
			break
		end
	end
	local l = if n > 0 then q.outLayer[1] else layer
	local flat = table.move(o, 1, take * 3, 1, {})
	q.outbox = table.move(o, take * 3 + 1, #o, 1, {})
	q.outContact = table.move(q.outContact, take + 1, #q.outContact, 1, {})
	q.outLayer = table.move(q.outLayer, take + 1, #q.outLayer, 1, {})
	if modes then
		q.outMode = table.move(modes, take + 1, #modes, 1, {})
	end
	return flat, c, l, md
end

-- Sends what is queued (BeamController.flush, queue not empty): once a report is due (`due`, SEND_HZ)
-- the whole queue, one report per contact group (audit 05c #1: one group a flush left the rest waiting
-- behind newer samples); before that only a backlog of a full report or more. `send` takes one report
-- off the queue.
function BeamLogic.drain(q: Queue, due: boolean, send: () -> ())
	if not due and #q.outbox < 3 * Trace.MAX_REPORT then
		return
	end
	repeat
		send()
	until #q.outbox == 0 or (not due and #q.outbox < 3 * Trace.MAX_REPORT)
end

-- An explicit Exit (BeamController.finalFlush): the whole queue, in at most EXIT_REPORTS reports.
function BeamLogic.exitDrain(q: Queue, send: () -> ())
	for _ = 1, BeamLogic.EXIT_REPORTS do
		if #q.outbox == 0 then
			break
		end
		send()
	end
end

-- How the drawn beam looks. Round 7 S8 (TRC-02 final Studio gate) switched the beam every frame between
-- its full look over an open spot ("hot") and a faint hairline guide with no hit glow anywhere else
-- ("aim"): holding the full beam on a closed line drew its end as a pale white quad at the aim point
-- (Width1 0.45 studs, additive, seen nearly end-on). Spec rev 121 (owner 2026-12-05 night: "why is the
-- beam so small when it is not on a crack? It must always be the same except when I change the mode";
-- "the laser blinks while I hold the mouse"): on instant layers (every touched spot closes at once) and
-- at the front of a traced stretch the frames alternated between melting and not, so the held beam
-- blinked between the two looks and its glow ball and light blinked with it. The beam now has one look
-- from the nozzle to the aim point, set by the power mode alone (`style`); the hit shows on the ember
-- (`ember`, held through frames that melt nothing by `holdEmber`). `look` stays the hit's
-- classification (BeamQA "state" `beamLook`): "hot" over an open spot of an open line or a frame that
-- melted or warmed one, "aim" anywhere else on the face, "off" not drawn.
export type Look = "off" | "aim" | "hot"

-- The hit under the beam this frame: `p` the drawn beam point (face units; nil: not drawn), after the
-- frame's samples (`melting`, `warming`: TraceLogic's feedback for this frame).
function BeamLogic.look(m: TraceLogic.State, p: Vector2?, melting: boolean, warming: boolean): Look
	if not p then
		return "off"
	end
	if melting or warming then
		return "hot"
	end
	return if TraceLogic.onLine(m, p.X, p.Y) and not TraceLogic.onClosed(m, p.X, p.Y) then "hot" else "aim"
end

-- The beam's widths (studs at heater width 1: the nozzle, the aim point), its transparency there and its
-- blend (Beam.LightEmission: 1 additive, 0 normal). BEAM is Normal mode: the nozzle keeps HTR-01's 0.25
-- (x the tier's width); the end stays narrower than the nozzle, partly clear and not fully additive, so
-- the beam keeps its width all the way yet shows no white piece over the bright ice (round 7 S8: the
-- rejected end was 0.45 studs, 0.15 clear, additive). MODE_WIDTH scales both widths per power mode
-- (Low thinner, Overdrive thicker): the only thing that changes the beam's look.
export type Style = { width0: number, width1: number, t0: number, t1: number, emission: number }
BeamLogic.BEAM = { width0 = 0.25, width1 = 0.2, t0 = 0.15, t1 = 0.4, emission = 0.8 } :: Style
BeamLogic.MODE_WIDTH = { low = 0.75, normal = 1, overdrive = 1.3 } :: { [string]: number }

local STYLES: { [string]: Style } = {}
for mode, k in BeamLogic.MODE_WIDTH do
	local b = BeamLogic.BEAM
	STYLES[mode] = table.freeze({
		width0 = b.width0 * k,
		width1 = b.width1 * k,
		t0 = b.t0,
		t1 = b.t1,
		emission = b.emission,
	})
end

-- The beam's style in power mode `mode` (PowerLogic modes; nil or unknown: Normal). One frozen table per
-- mode, so a frame neither allocates nor sees a change unless the mode changed.
function BeamLogic.style(mode: string?): Style
	return STYLES[mode or "normal"] or STYLES.normal
end

-- The ember and the dwell bar this frame (BeamController.placeEmber; rev 69, Codex audit 2026-12-04
-- #1): "hot" (pulsing, with its light and heat sparks) while the beam melts the line it touches (`hit`,
-- 0: none), "warm" (faint and still, no sparks) while it gathers warm-up contact on an open spot, else
-- "off" (a closed line, bare ice, not drawn). The dwell bar shows the spot's fill (`share`,
-- TraceLogic.spotShare) in steps of 2 % while it melts or warms a spot that is not open yet, else -1.
export type EmberState = "hot" | "warm" | "off"

function BeamLogic.ember(melting: boolean, warming: boolean, hit: number, share: number?): (EmberState, number)
	if not (melting or warming) or hit <= 0 then
		return "off", -1
	end
	-- Keep the final tick empty until every sample under the beam closes.
	local shown = if share and share < 1 then math.min(49, math.floor(share * 50 + 0.5)) / 50 else -1
	return if melting then "hot" else "warm", shown
end

-- Spec rev 121 (the blinking beam): a held beam melts on some frames and not on the next (a spot that
-- closes at once on an instant layer, the front of a traced stretch, a mouse that reports fewer moves
-- than the screen draws), so the ember, its light and heat sparks and the dwell bar went on and off
-- frame by frame. `holdEmber` keeps the last live state and bar for EMBER_HOLD seconds after the last
-- frame that melted or warmed, where the ember last was (`fresh` false: do not move it); after that it
-- is "off". A frame with a live state takes it at once (`fresh` true: the ember moves to this frame's
-- contact).
BeamLogic.EMBER_HOLD = 0.15

export type EmberHold = { state: EmberState, shown: number, at: number }

function BeamLogic.emberHold(): EmberHold
	return { state = "off", shown = -1, at = -math.huge }
end

function BeamLogic.holdEmber(h: EmberHold, state: EmberState, shown: number, now: number): (EmberState, number, boolean)
	if state ~= "off" then
		h.state, h.shown, h.at = state, shown, now
		return state, shown, true
	end
	if h.state ~= "off" and now - h.at < BeamLogic.EMBER_HOLD then
		return h.state, h.shown, false
	end
	h.state, h.shown = "off", -1
	return "off", -1, false
end

-- The overheat tint on the beam's colour (OVH-01: 0.5 a free slip, 1 a costly sweep; never its width or
-- transparency). The meter's flags come only from frames in which the beam moved off the lines, so they
-- flicker like the melt: `holdTint` keeps a tint for TINT_HOLD seconds after the frame that last asked
-- for it; a stronger tint takes over at once, a weaker one (or none) only once the hold ran out.
BeamLogic.TINT_HOLD = 0.3

export type TintHold = { tint: number, at: number }

function BeamLogic.tintHold(): TintHold
	return { tint = 0, at = -math.huge }
end

function BeamLogic.holdTint(h: TintHold, want: number, now: number): number
	if (want > 0 and want >= h.tint) or now - h.at >= BeamLogic.TINT_HOLD then
		h.tint, h.at = want, now
	end
	return h.tint
end

-- Show the seeded ice even when the whole face accepts a single press.
-- Preserve line indices for paintLine, including closed lines in a partial layer.
function BeamLogic.layerLines(m: TraceLogic.State): { TraceLogic.Line }
	return if TraceLogic.complete(m) then {} else m.layers[m.layer]
end

-- A partially cleared block can be a new target. Only count heat from this entry's stroke.
-- The replicated percentage is rounded and can lag the first successful touch.
function BeamLogic.traceStarted(previous: boolean, frameMelt: number): boolean
	return previous or frameMelt > 0
end

-- Use the fitted layer the player sees, including the current set of shared holds.
-- Let the player lift and reposition without a flash of the hand between strokes.
function BeamLogic.retryHint(lastHeld: number?, now: number, held: boolean): boolean
	return not held and lastHeld ~= nil and now - lastHeld >= 1.25
end

-- Returning to partially cleared ice should never point to a completed sample.
function BeamLogic.guideStart(m: TraceLogic.State, unfinishedOnly: boolean?): (TraceLogic.Line?, number)
	if not TraceLogic.shatterReady(m) then
		for k, line in BeamLogic.layerLines(m) do
			if line.open > 0 and not TraceLogic.held(m, k) and not TraceLogic.dim(m, k) then
				local first: number? = nil
				local touched = not unfinishedOnly or line.open < #line.melt
				for j, melt in line.melt do
					if not first and melt < Trace.CLOSED then
						first = j
					end
					if melt > 0 then
						touched = true
					end
					if first and touched then
						return line, (first - 0.5) * line.h
					end
				end
			end
		end
	end
	return nil, 0
end

-- Look along a short continuous run of cold samples. Never aim across a
-- cleared gap or back through the join of a tiny closed shape.
function BeamLogic.guideAhead(line: TraceLogic.Line, arc: number): number?
	local first = math.floor(arc / line.h) + 1
	local reach = if line.closed then math.min(0.6, line.length / 4) else 0.6
	local last = math.min(#line.melt, first + math.ceil(reach / line.h))
	for i = first + 1, last do
		if line.melt[i] >= Trace.CLOSED then
			last = i - 1
			break
		end
	end
	return if last > first then math.min(arc + reach, (last - 0.5) * line.h) else nil
end

-- A key that changes whenever the set of open lines of the drawn layer does (a line closes, a re-sync
-- opens one again, the layer changes); no allocation, so it can be checked every frame.
function BeamLogic.openKey(m: TraceLogic.State): number
	local key = m.layer * 2 ^ 40
	local lines: { TraceLogic.Line } = m.layers[m.layer] or {}
	for k, l in lines do
		if l.open > 0 then
			key += 2 ^ ((k - 1) % 40)
		end
	end
	return key
end

-- The open lines of the drawn layer as polylines in face units (round 7 S7: the held heater fades while
-- it covers any of them, FocusFrame.alongLines / covers), and their `openKey`.
function BeamLogic.openLines(m: TraceLogic.State): ({ { Vector2 } }, number)
	local out: { { Vector2 } } = {}
	local lines: { TraceLogic.Line } = m.layers[m.layer] or {}
	for _, l in lines do
		if l.open > 0 then
			local pts = table.create(#l.xs)
			for i = 1, #l.xs do
				pts[i] = Vector2.new(l.xs[i] / m.sx, l.ys[i] / m.sy)
			end
			table.insert(out, pts)
		end
	end
	return out, BeamLogic.openKey(m)
end

return BeamLogic
