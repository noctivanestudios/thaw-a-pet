--!strict
-- Thaw trace tuning (GAME_SPEC R3, R4, R14, §4 Thaw; spec rev 69 melt model,
-- docs/notes/TRACE-REWORK.md). Every number the trace uses lives here, so the client (Logic/TraceLogic
-- in BeamController), the server replay (Systems/Ice), the layout (Logic/IceLogic) and the assistance
-- (Logic/ThawAssist) read one source.
--
-- Rev 69 (owner 2026-12-04): "it must thaw the line RIGHT WHERE I HOLD, not so that I can just hold the
-- button and it thaws by itself"; "the width of a line is how long you have to lead over one spot along
-- its length to close it; a wider line takes longer". Every seam is cut into melt samples; the beam
-- melts only the samples under its own spot while its point sits on the drawn line, at a rate set by
-- the line's width and the player's heat. Nothing runs ahead, nothing melts beside the line.
--
-- Units: face units (the face spans 4 across and 4 up, whatever its shape) for the layout;
-- screen-consistent units (TraceLogic.faceScale: the face's larger side spans 4) for everything the
-- melt measures, so a line looks and melts the same on every block and every screen.

local Trace = {}

-- Melt samples and the beam's spot ------------------------------------------------------------------
Trace.SAMPLE = 0.08 -- arc spacing of the melt samples along a seam (screen-consistent units)
-- The beam melts the samples within SPOT (arc length) of its nearest point on the line: a spot of
-- 0.24 units, about 9 px on the smallest phone face and 24 px on a desktop one.
Trace.SPOT = 0.12
Trace.STEP = 0.04 -- a stroke between two beam samples is swept in steps of at most this
Trace.MAX_SUBSTEPS = 60 -- one stroke is swept in at most this many steps
Trace.MAX_DT = 0.25 -- seconds one beam sample may carry (a longer frame counts only this much)
Trace.CLOSED = 1 - 1e-9 -- a sample at or above this melt is closed
-- A sample melted to at least SNAP closes outright. Studio QA 2026-12-05: one pass at exactly the closing
-- pace left 3 of 14 Celestial lines at 0.994-0.9999 by frame-step rounding: invisible, yet the line and
-- the layer stayed unfinished (the owner's "can't finish"). A pass 1.1 x too fast still leaves 0.91 open.
Trace.SNAP = 0.98
-- The contact warm-up (a stroke that only crosses a line melts nothing: scribbling over the face is
-- not tracing; rev 69, Codex audit B1). A line melts once the beam has gathered WARMUP seconds of
-- contact on it; then the contact gathered on the way melts too, so a trace melts from where it
-- started (owner 2026-12-04: "not every part of the line catches the beam").
-- Codex audit 2026-12-04 #1: as one unbroken 0.3 s window it made honest hands melt nothing. A swipe
-- crosses a short line in less (a 25 px line at 200 px/s: 0.125 s), a lift or a wobble off the line
-- threw the gathered contact away, and every pass started from zero: 30 s of mouse swipes (400 px/s)
-- melted out 24 % of 300 blocks, touch flicks (200 px/s) 17 %, an unsteady hand (6 px jitter) took
-- 31 s against 5.2 s (trace_sim --only swipe / flick / wobble). Now the warm-up is gathered, not timed:
-- - each pass over the line adds its contact; the contact stays on its spots, to melt once warm;
-- - lifting the beam (a finger lifted, the button released) keeps it all: no time passes then;
-- - with the beam off every line, the warm-up drains at WARM_DRAIN x the time off, and the held
--   contact goes when it is empty; a line that was warm stays warm through WARM_HOLD of that;
-- - landing or moving onto another line starts again (a line that meets the current one keeps it).
-- Chaos crosses a line in about 0.1-0.26 s and drifts away, so it rarely gathers WARMUP on one line
-- (trace_sim --check: chaos 30 s melts out at most 0.7 % of 300 blocks, seeds 1-3, every speed level;
-- swipe, flick and wobble melt out 100 %, wobble in 9.0 s median).
-- Spec rev 125 (owner 2026-12-06: "not ASMR, more annoying"; docs/notes/THAW-FEEL.md): 0.4 -> 0.12.
-- The rev 69 guard against scribbling was 0.4 s of dead time on every correct stroke; since rev 106 the
-- overheat meter punishes sweeping off the lines (rev 125: a still beam off them too, twice as fast), so
-- the warm-up only has to stop a stroke that merely crosses a line (a crossing at 150 px/s spends about
-- 0.1 s in a 16 px corridor). The spot under the beam glows warm from the first frame (BeamController),
-- so the 0.12 s reads as the ice softening, not as a wait. trace_sim --check: the chaos, swipe, flick
-- and wobble gates hold (docs/notes/THAW-FEEL.md).
Trace.WARMUP = 0.12
Trace.WARM_HOLD = 0.1 -- seconds above WARMUP the warm-up keeps (a warm line stays warm this long off it)
Trace.WARM_DRAIN = 1.5 -- seconds of warm-up lost per second with the beam off every line
-- Spec rev 105 (owner 2026-12-05: "the game sometimes does not register hits"; short slips should cost
-- almost nothing): beam time off every line drains nothing for as long as the beam was on the line
-- before the slip (the warm-up gathered), at most SLIP_GRACE, so a hand that slips off the line and
-- back keeps its warm-up and the contact it gathered, and strokes that only cross the line (on it for
-- a moment, off it for long) still gather nothing. Before, the drain started at once: a 0.2 s slip
-- 0.2 s into the warm-up threw it away (trace_sim --only slip; docs/notes/CRACKS-WIDE.md).
Trace.SLIP_GRACE = 0.25
-- Instant segments (spec rev 105, owner 2026-12-05: "even with a strong tool I stop on every segment of
-- low-zone ice for a progress bar that lasts 0.5 s; turn the bar off when a segment would take under
-- 1 s at that depth"). A layer (the ice at one depth) whose dwell (the seconds per spot x its line
-- length / the spot's width: the time one steady pass over its lines at the closing pace takes) is
-- under INSTANT_SECONDS on weak ice uses short warm-up and no dwell bar. Every sample the
-- beam's spot passes over closes at once. Per layer, not per line: the doubled lines (rev 69) are
-- under 1 s each at a fair fight, so a per-line rule turned most fair fights instant and cut the class
-- times by up to half; per layer a fair fight keeps its dwell (crack_probe --needs: 0-31 % of layers
-- instant at P = 1, all from about P = 30). Still only under the beam: a line beside the beam, ahead of
-- it or jumped over stays open. A stroke faster than
-- INSTANT_SPEED (screen-consistent units per second: about 4000 px/s on a desktop face, 1200 px/s on a
-- phone one, past a real flick) melts by its time as before, so a forged report cannot sweep a line in
-- one sample; the server replays the same rule.
-- Spec rev 136 (owner 2026-12-06: "with a Magma Cannon I must not thaw Pine Gorge segments at once"):
-- a layer is instant only on weak ice as well, the attempt's power ratio P at or above EconomyData
-- `overheat.instantFrom` (30; OverheatLogic Tool.weak; Core Ice keeps the dwell rule alone). Speed
-- (Thaw Speed, talents, Overdrive, paid boosts) shortens the dwell but never makes a layer instant in
-- the zone a player works through (heater k+2 with the full Heat bonus reaches P 20 on its Small ice).
-- A brittle layer uses that same short warm-up and spot coverage even above this time.
Trace.INSTANT_SECONDS = 1
Trace.INSTANT_SPEED = 40
-- Spec rev 121 (owner 2026-12-05 night: "some cracks appear with gaps, as if the laser had already gone
-- over them"). Rev 105 gave instant layers no warm-up at all, so every contact opened the spot it
-- touched: a crossing while the pointer moved to another line with the button held, the click that
-- entered focus (the same pixel lands on the face through the new focus camera), a drag carried on
-- after the burst grace. build/beam probe, zones 1-2, P 1-60, 80 px per unit: 8 moves between random
-- points at 300-800 px/s opened part of layer 1 on 98 % of instant blocks (1.85 units of line on
-- average) and on 0-17 % of the others. An instant layer now keeps a short warm-up of its own: the beam
-- gathers INSTANT_WARMUP s of contact on a line before it opens anything; still no dwell bar, and the
-- contact gathered on the way opens at once when the line warms (an instant stroke's contact counts as
-- a full spot), so a trace opens from where it started and never waits.
-- Spec rev 125: 0.15 -> 0.1, under the normal WARMUP (0.12) as before; the click that entered focus no
-- longer reaches the face (BeamController ignores that press until it is released).
Trace.INSTANT_WARMUP = 0.1
-- After a layer bursts, the next layer melts nothing for BURST_GRACE seconds of beam time; then its
-- warm-up starts from zero (round 4, Studio gate HIGH: a drag that went on after the burst melted the
-- next layer's line where it ran over it, Divine layer 2 line 1 appeared at 0.568; the owner's "some
-- lines appear already half-thawed"). A lift ends the grace at once (a new press is the player's own).
-- Chosen over "nothing until the stroke breaks (a lift, or the beam off every line and back)": a drag
-- that carries on crosses the gaps between lines and lands on a new line just like an intended trace,
-- so only a lift would tell them apart, and a mouse held through the burst would then melt nothing
-- until released, with no sign why. With the grace a carried drag needs BURST_GRACE + WARMUP (0.9 s)
-- on a new line before anything melts, about a human's reaction to the burst plus the usual warm-up,
-- and whatever melts after that melts under the ember the player sees. Decided while the owner was
-- away (design/DECISIONS.md, round 4), reversible.
-- Spec rev 125: 0.5 -> 0.2 (a held drag waited BURST_GRACE + WARMUP = 0.9 s for the next layer to melt,
-- while a release ended the grace at once). The burst layer dissolves over the same 0.2 s
-- (BeamController, ThawFeel.FADE_TIME), so the grace is the layer changing, not a dead hold; then the
-- 0.12 s warm-up (trace_sim --check flow: a carried drag melts nothing on the new layer for 0.32 s).
Trace.BURST_GRACE = 0.2

-- Contact: the beam is on a line while its point lies within half the line's drawn thickness plus
-- TOL_PX screen pixels (x the zone's contact factor) of it, and never less than HIT_PX / 2 px (rev 115).
-- No upgrade, pass or pet widens this (owner rev 69: "I can hold the cursor a few large pixels from the
-- beam and it still thaws"): what is drawn is where a hit counts, plus TOL_PX for the edge's
-- anti-aliasing, and a thin line keeps a corridor a finger can hold.
Trace.TOL_PX = 2
-- Spec rev 115 (owner 2026-12-05 on Studio: "the lines are far too wide and not in proportion";
-- design/owner-input/2026-12-05-studio-look.md). Every line is drawn THICK screen-consistent units thick
-- (2.25 % of the face's larger side: in proportion to the face, so a small block's lines are thin) and
-- at least MIN_PX on screen; the hit corridor is at least HIT_PX wide, so a thin line stays as easy to
-- hit (it reaches at most (HIT_PX - MIN_PX) / 2 = 5.5 px past the thinnest drawn edge). Rev 105 drew
-- 0.26 units and at least 22 px (phone lines 22-37 px on a 116-284 px face: fat bars on small blocks).
-- Measured (tools/sim/crack_probe.luau, docs/notes/OWNER-LOOK-FIXES.md): drawn and corridor px below.
-- Spec rev 125 (owner 2026-12-06: "make the lines a little bigger visually"): THICK 0.09 -> 0.12 and
-- MIN_PX 5 -> 7; the hit corridor (HIT_PX) is unchanged. A line is never drawn wider than DRAWN_MAX (half
-- of SEAM_GAP), so two lines keep a clear gap of at least a line's width on every view: below 31 px per
-- unit (only the smallest faces on a 667 x 375 phone) the 7 px floor gives way to DRAWN_MAX (5.6 px at
-- PX_MIN; tests/SeamLayout.spec TRC-04-AC2).
Trace.THICK = 0.12
-- A line is drawn at least MIN_PX thick on screen (rev 69: 8 px; rev 105: 22; rev 115: 5, the hit
-- corridor is HIT_PX; rev 125: 7, up to DRAWN_MAX).
Trace.MIN_PX = 7
Trace.HIT_PX = 16
-- The fewest px per screen-consistent unit a focus view counts with; a smaller view clamps to it, so
-- the server's contact bound (`TraceLogic.serverContact`) covers every honest view.
Trace.PX_MIN = 25
Trace.SERVER_EPS = 0.02 -- the server's contact bound is the widest honest contact plus this

-- Width and time (R14 rev 69). A block's width (seconds of contact one spot needs at melt speed 1) is
-- its dwell budget spread over its lines: the base time (class seconds x the rarity factor, EconomyData
-- `thaw.rarity`) less the time the hand needs to go from line to line (TRANSITION per seam after the
-- first of each layer, LAYER_BURST per layer after the first) and the first line's WARMUP (rev 92,
-- ICE-07: trace_sim --only ice07), never under DWELL_SHARE of the base
-- time, x 2 SPOT / the total line length. So doubling the lines (owner: "twice as many lines in every
-- case") makes them narrower, not the fair thaw longer; the rarity factor makes rare ice longer.
Trace.TRANSITION = 0.25
Trace.LAYER_BURST = 0.4
Trace.DWELL_SHARE = 0.5
-- The fastest a block may melt: its whole dwell in at least MIN_SECONDS (R14's 0.6 s floor).
Trace.MIN_SECONDS = 0.6

-- Server replay (R4 rev 69) ------------------------------------------------------------------------
Trace.MAX_REPORT = 24 -- beam samples in one report (u, v, dt each)
Trace.MAX_COORD = 2.6 -- |u|, |v| of a beam sample (face units; the face spans -2..2)
Trace.START = -1 -- a sample's dt: the beam (re)landed here, no stroke from the last sample
-- A sample's dt: the beam lifted (released, off the face, a lost window), no stroke, no time; u and v
-- are ignored (sent as 0). A lift breaks contact without heating any sample.
Trace.LIFT = -2
-- Seconds of contact the server holds for a player: real time since the last report, at most this
-- much (a report waiting a round trip for the reservation, network jitter). Unused time expires.
-- Rev 105 (owner: "sometimes hits do not register"): 1 -> 3. TraceUpdate is reliable and ordered, so a
-- stall on the way holds every later report back and they arrive together; with 1 s a 1.5 s stall cut
-- the burst to the first second and the client's melt was rolled back by the re-sync (tests/Beam.spec
-- "lag spike"). A player still melts no more than the real time that passed, plus at most this much
-- after an idle start.
Trace.BANK_MAX = 3
-- The server's rate limit on TraceUpdate (Systems/Ice, Net/Guard: a token bucket per player; GAME_SPEC
-- §4: at most 15 a second). The client sends 10 a second; after a stall on the way they arrive together.
-- Rev 105: the burst covers BANK_MAX of them (35, was 20): with 20 a stall over 2 s dropped reports
-- ("rate") and the re-sync rolled the client's melt back (tests/Beam.spec "lag spike").
Trace.REPORT_RATE = 15
Trace.REPORT_BURST = 35
-- The server sends its melt back (traceSync) when the client's melted share differs by more than this.
Trace.SYNC_GAP = 0.01

-- Layout (rev 69) ---------------------------------------------------------------------------------
Trace.LINES = 2 -- owner: "increase the number of thaw lines 2x IN ALL CASES"
-- The shortest seam (face units; was 1.5, rev 33: doubling would undo itself at that length on Small
-- and Medium ice). FocusFrame keeps a broad face (as wide as tall or wider) at 30+ px per face unit
-- on a phone, so a seam spans about 30 px there (29.3 measured after perspective); the narrow side
-- faces of Coral, Polar and Birch blocks squeeze the width, and every seam on any trace face spans at
-- least MIN_SEAM_PX on the 388 px tall phone view (21.0 measured: Polar Small, side face;
-- tests/FocusFrame.spec).
Trace.MIN_SEAM = 1.0
Trace.MIN_SEAM_PX = 20
-- One face (one layer) holds at most this much line and this many seams; more goes onto another layer
-- (TRACE-REWORK lists the cases).
Trace.FACE_LENGTH = 9
Trace.FACE_SEAMS = 8
-- Spec rev 115 (owner 2026-12-05: "prefer longer cracks over shorter ones in greater number"): a block
-- has the rev 69 count without the doubling (the line stays doubled), and at least its total line /
-- SEAM_MAX seams, so its seams are about twice as long (2-4.5 units, mean 2.9; rev 69: 1.0-2.1).
Trace.SEAM_MAX = 4
-- The layout rules (rev 115, owner: "if the crack lines turn, they must never cross or run onto other
-- lines"; Logic/SeamLayout, IceLogic.seamRules), in screen-consistent units of the zone's narrowest face:
-- seams keep SEAM_GAP from each other (a clear gap of at least one line width at PX_MIN px per unit, and
-- one line's hit corridor never reaches the next line's drawn edge: tests/SeamLayout.spec); a seam's
-- parts SEAM_SELF_ARC or more apart along it keep SEAM_GAP from each other, nearer ones at least
-- SEAM_NEAR of it; no bend turns more than 100 degrees (SEAM_TURN_COS = cos 100, a literal: no trig, the
-- layout must be bit-identical everywhere). A layer is placed again (SeamLayout.LAYER_TRIES) while a
-- seam reached under SEAM_FILL of its planned length. SEAM_METRIC: each zone's layout metric (x, y
-- scales), at most the trace-face scale (TraceLogic.faceScale) of both side faces of every block the
-- zone spawns, rounded down (tests/SeamLayout.spec measures them; `default` for an unknown zone: the
-- smallest of all).
Trace.SEAM_METRIC = {
	birch = { 0.58, 0.65 },
	amber = { 0.62, 0.7 },
	coral = { 0.5, 0.67 },
	pine = { 0.62, 1 },
	forge = { 0.89, 0.67 },
	grotto = { 0.84, 0.67 },
	polar = { 0.54, 0.64 },
	sanctum = { 0.79, 0.77 },
	-- COR-02 (R12 rev 147): the lobby spawns only the Core Ice block, a cube (CoreIceLogic.SIZE), so
	-- both side faces have the scale (1, 1) including dense event overrides
	lobby = { 1, 1 },
	default = { 0.5, 0.64 },
}
Trace.SEAM_GAP = 0.45
Trace.DRAWN_MAX = Trace.SEAM_GAP / 2 -- rev 125: the widest a line is drawn (screen-consistent units)
Trace.SEAM_SELF_ARC = 0.6
Trace.SEAM_NEAR = 0.5
Trace.SEAM_TURN_COS = -0.17365
Trace.SEAM_FILL = 0.85
-- Extra seams per rarity tier (Common..Divine) before the doubling: rarer pets have more lines.
Trace.RARITY_SEAMS = { 0, 0, 0, 1, 1, 1, 2, 2, 2 }
-- Layers per rarity tier (owner: "rare ice has layers; finish one face, the layer bursts, a new face
-- with more lines appears"). A layout needs more when its lines do not fit one face.
Trace.RARITY_LAYERS = { 1, 1, 1, 1, 2, 2, 3, 3, 3 }
Trace.LAYER_GROWTH = 0.25 -- layer k takes 1 + LAYER_GROWTH x (k - 1) shares of the seams
Trace.MAX_LAYERS = 6

-- Crack shapes (spec rev 161, owner 2026-12-09: "Cracks need different shapes: circles, squares,
-- ovals, little stars. Either big ones or a bunch of small ones. And the lines we have now. So thawing
-- is not so monotonous."; Logic/SeamShapes). Each layer rolls its crack set from the block's seed (its
-- own stream, IceLogic.shapeSeed): the lines as before, one or two big closed shapes, or a cluster of
-- small ones. A shape is one seam whose path is closed: the player traces around it, and every melt,
-- contact, warm-up, finish, overheat and replay rule treats it as a line (TraceLogic wraps its samples
-- round the loop). Sizes are in the zone's layout metric (SEAM_METRIC, screen-consistent units of the
-- zone's narrowest face); the trace face draws a shape round or square on screen, never smaller
-- (SeamShapes.fit). A layer's crack set weights (lines, big, cluster) per zone; the shape regimes are
-- multiplied by SHAPE_RARITY[tier] (rarer prizes see more shapes). Lines stay the most common set.
Trace.SHAPE_MIX = {
	birch = { lines = 6, big = 2, cluster = 2 },
	amber = { lines = 6, big = 2, cluster = 2 },
	coral = { lines = 6, big = 2, cluster = 2.5 },
	pine = { lines = 5.5, big = 2, cluster = 2.5 },
	forge = { lines = 5.5, big = 2.5, cluster = 2.5 },
	grotto = { lines = 5, big = 2.5, cluster = 2.5 },
	-- On Polar's narrow face many clusters fall back to one large outline.
	polar = { lines = 6.5, big = 2.5, cluster = 2 },
	sanctum = { lines = 5, big = 2.5, cluster = 3 },
	-- Core Ice (COR-02) and the Great Ice keep their line counts: a shape layer there converts lines one
	-- for one (IceLogic.layout with a count override), so only a few of its many short lines can turn
	lobby = { lines = 6, big = 0, cluster = 2 },
	default = { lines = 6, big = 2, cluster = 2 },
}
Trace.SHAPE_RARITY = { 1, 1, 1.1, 1.15, 1.2, 1.25, 1.3, 1.35, 1.4 }
-- Kind weights. Rev 161d (owner 2026-12-09, "давай": clusters of small stars): a cluster may be of small
-- stars (STAR_SMALL, below); they fall back to a big set a little more often than the other kinds on
-- the narrowest faces, so their weight is a little higher and clusters show stars about as often as each
-- other kind (trace_sim --styles: the kinds of cluster layers per zone).
Trace.SHAPE_KINDS = {
	big = { circle = 3, oval = 2.5, square = 3, star = 3.5 },
	cluster = { circle = 3, oval = 2, square = 2.5, star = 3 },
}
-- Additional cuts unlock cumulatively. The new cuts of the current zone carry
-- twice their usual weight. Only the simpler silhouettes fit small clusters.
-- Lobby and unspecified zones keep the original pool. The parasol has no weight.
Trace.SHAPE_UNLOCKS = {
	{ zone = "birch", kinds = { "triangle", "diamond" } },
	{ zone = "amber", kinds = { "hexagon", "gem" } },
	{ zone = "coral", kinds = { "drop", "shield" } },
	{ zone = "pine", kinds = { "peak", "pine" } },
	{ zone = "forge", kinds = { "arrow", "spark" } },
	{ zone = "grotto", kinds = { "heart", "moon" } },
	{ zone = "polar", kinds = { "butterfly" } },
	{ zone = "sanctum", kinds = { "crown" } },
}
Trace.SHAPE_CUT_WEIGHT = 2.5
Trace.SHAPE_DEBUT = 2
-- Size: the outline's unit size in metric units (SeamShapes.unit: a circle's radius, a square's half
-- side, an oval's minor semi-axis, a star's inner corners at 0.9-1.04 of it). Small shapes (a cluster)
-- are drawn in SHAPE_SMALL: at SHAPE_SMALL[1] a path still spans MIN_SEAM_PX or more on a 667 x 375
-- phone (tests/FocusFrame.spec) and keeps SEAM_GAP between its far parts; two or three fit the
-- narrowest zone faces (Birch, Coral, Polar), up to four the broad ones. A big one is drawn in
-- SHAPE_BIG, shrunk to span at most SHAPE_FILL of the zone's face inside its margin (a face-filling square
-- read as a frame round the block; never under its kind's floor, SeamShapes.least).
Trace.SHAPE_SMALL = { 0.32, 0.44 }
-- Floors above SHAPE_SMALL[1] keep neighboring arms, notches and the parasol
-- handle SEAM_GAP apart. These cuts only appear large (except the small star).
Trace.SHAPE_MIN = {
	star = 0.43,
	peak = 0.42,
	arrow = 0.49,
	heart = 0.36,
	butterfly = 0.55,
	crown = 0.38,
	moon = 0.59,
	pine = 0.56,
	spark = 0.45,
	parasol = 0.65,
}
-- Small stars (rev 161d, owner 2026-12-09: "давай", clusters of small stars). The gap between a star's
-- own parts is STAR_GAP, not SEAM_GAP (only inside one star: a star keeps SEAM_GAP from every other
-- seam and shape, its box too). The floor keeps the star traceable: STAR_GAP is over DRAWN_MAX, so a
-- beam on one arm's drawn line is nearer that arm than any other part of the star on every view (the
-- melt takes the nearest point of a seam, one spot at a time: a beam between two arms melts one of them,
-- never both); at the play view (lines THICK wide) the clear gap between two arms is over a line's width
-- (tests/SeamShapes.spec). Small
-- stars are blunter than big ones (STAR_INNER_SMALL: inner corners further out, so the arms' bases
-- are wider) and sized STAR_SMALL (outline units, as SHAPE_SMALL; tips at STAR_TIP of it): their box
-- is about a small circle's, two fit the narrowest faces (Coral) and the smallest spans 20 px or more on
-- a 667 x 375 phone (tests/FocusFrame.spec). On the phone's widest drawn line (DRAWN_MAX) a small
-- star's arms touch: it reads as a star silhouette there (phone pass deferred, owner 2026-12-08).
Trace.STAR_GAP = 0.27
Trace.STAR_SMALL = { 0.23, 0.28 }
Trace.STAR_INNER_SMALL = { 0.6, 0.64 }
Trace.SHAPE_BIG = { 0.74, 0.95 }
Trace.SHAPE_FILL = 0.8
-- A cluster wants SHAPE_CLUSTER[1] to [2] independently chosen small shapes (more on a longer layer,
-- SeamShapes.count), packed near each other; two at least (SeamShapes.CLUSTER_MIN) or the layer falls
-- back to a big shape, then to lines. Big: a second, smaller shape is tried when the layer's planned
-- line is at least SHAPE_SECOND face units (or the block may be a shell and has one layer: ZON-05 splits
-- its seams in two stages, so it keeps two).
Trace.SHAPE_CLUSTER = { 3, 4 }
Trace.SHAPE_SECOND = 7
-- A shape's sharpest corner (a star's tip; a line keeps SEAM_TURN_COS): cos 130 degrees, a literal.
Trace.SHAPE_TURN_COS = -0.64279
-- Star: five tips, the inner corners at this share of the tip radius (0.5 turns a tip 127 degrees).
Trace.STAR_INNER = { 0.5, 0.58 }
-- Oval: the minor axis as a share of the major.
Trace.OVAL_RATIO = { 0.6, 0.72 }
-- Irregular outlines (rev 161f, owner 2026-12-09: "make them not even circles or ovals but slightly
-- unusual shapes, so it doesn't feel the same"; SeamShapes.unit). Circles and ovals: the outline moves
-- by SHAPE_WOBBLE[1]..[2] (drawn per outline) of its minor semi-axis from its least to its most, three
-- low harmonics with random weights and phases (eggs, flattened or bean-like sides, gentle lumps); a
-- circle only grows, an oval dents only towards its long ends (never narrower than plain). Squares: each
-- corner pushed out up to SQUARE_SKEW on both axes (outline units: the half side is 1) and rounded over
-- SQUARE_SOFT. Stars: each tip up to STAR_TIP_VAR shorter and turned by up to STAR_TIP_TURN (a
-- half-angle tangent: about 4 degrees), each inner corner up to STAR_INNER_VAR further out.
Trace.SHAPE_WOBBLE = { 0.1, 0.2 }
Trace.SQUARE_SKEW = 0.12
Trace.SQUARE_SOFT = { 0.06, 0.2 }
Trace.STAR_TIP_VAR = 0.12
Trace.STAR_TIP_TURN = 0.035
Trace.STAR_INNER_VAR = 0.05

-- Side cracks (spec rev 161, owner 2026-12-09: "When you melt a crack, visually little cracks spread
-- out sideways from it. That existed before but for some reason was removed."; rev 66's fractures,
-- dropped with the rev 66 drawing in rev 69; Logic/SideCracks, BeamController). Cosmetic and
-- client-only: short fractures beside a line, every SIDE_EVERY units of arc (x 0.75-1.25), at
-- SIDE_ANGLE degrees off it, SIDE_LENGTH units long with one kink, that show as the sample under them
-- melts (rev 161h: on that very frame, half their length, full within SideCracks.GROW 0.08 s). Each
-- keeps SIDE_CLEAR from every other line of the layer and stays on the face. Rev 161e (owner
-- 2026-12-09, after the rev 161c look): drawn exactly like the cleared part of the seam, the line's own
-- dark rim (SideCracks.RIM_PART: CRACK_RIM, SmoothPlastic, never Neon), SCAR_WIDTH of the line wide (the
-- kink-to-tip piece SIDE_TAPER of that); rev 161h: at the cleared seam's SCAR_ALPHA at every stage of
-- their sample (rev 161e took the melting rim's RIM_MELT x the melt until it closed); on both sides of
-- a line (SideCracks.FLIP; three in a row on one side only where the other has no room) and, on a closed
-- shape, outward with some inward where there is room (SideCracks.INWARD; a star's only outward).
-- Always thinner and shorter than a line.
Trace.SIDE_EVERY = 0.42
Trace.SIDE_ANGLE = { 50, 78 }
Trace.SIDE_LENGTH = { 0.26, 0.4 }
Trace.SIDE_CLEAR = 0.16
Trace.SIDE_TAPER = 0.7
-- The cleared seam's look (rev 69: nothing on a closed line glows; BeamController paintLine): a closed
-- sample's rim SCAR_WIDTH of the line's drawn width at SCAR_ALPHA see-through (its core hidden); a
-- melting sample's rim RIM_MELT x its melt see-through (SideCracks.sampleLook). Side cracks are drawn as
-- the closed sample (rev 161e; rev 161h at every stage, SideCracks.cleared).
Trace.SCAR_WIDTH = 0.3
Trace.SCAR_ALPHA = 0.8
Trace.RIM_MELT = 0.5
-- Thaw assistance ---------------------------------------------------------------------------------
-- RequiredPaths: stat "requiredPaths" (adds to 0). It no longer removes seams (owner rev 69 P0: no rule,
-- assists included, may undo the doubling of the lines; ThawAssist.apply); no Modifiers entry uses it.
Trace.PATHS_MIN = 1
-- PathComplexity: 1 = the seams as generated; lower straightens them (stat "pathComplexity", mult
-- entries, never under COMPLEXITY_MIN). A seam is simplified with a tolerance of
-- (1 - complexity) x SIMPLIFY face units, keeping its ends.
Trace.COMPLEXITY_MIN = 0.4
Trace.SIMPLIFY = 0.5
-- InitialProgress: share of every seam already melted when a reservation starts (stat
-- "initialProgress", add entries), at most INITIAL_CAP, from each seam's first end.
Trace.INITIAL_CAP = 0.5
-- LineWidth: the line width multiplier (stat "lineWidth": the Beam Width upgrade row, Wide Beam, pet
-- synergies and skills), never under WIDTH_FLOOR.
Trace.WIDTH_FLOOR = 0.25

-- Power ratio P = heater heat / the block's needed heat (R18; paid boosts are never heat). From
-- EASE_FROM the ice gets easier for a stronger player, fully at EASE_FULL (a zone 8 heater on zone 1
-- ice is P >= 6000: "almost instantly"): less dwell per spot and straighter seams. It removes no line
-- and melts nothing before the beam does (owner rev 69 P0: thaw only where the beam is held). Until
-- 2026-12-04 it removed up to 85 % of each layer's seams (Studio QA: a tier 12 heater turned an
-- Uncommon Small block's 4 seams into 1) and melted up to half of every line before the first touch
-- (owner: "some lines appear already half-thawed"); both are now dwell, so thaw times stay as they were:
-- seconds per spot x (1 - EASE_DWELL x e) x (1 - EASE_LENGTH x e).
-- Below EASE_FROM is a fair fight and nothing changes (the anti-chaos gates run there).
Trace.EASE_FROM = 4
Trace.EASE_FULL = 1000
Trace.EASE_DWELL = 0.85 -- the full ease cuts the seconds per spot by this share (the share of lines it removed)
Trace.EASE_LENGTH = 0.5 -- and by this share (the share of every line it melted at the start)
Trace.EASE_COMPLEXITY = 0.4 -- PathComplexity at the full ease

-- ThawAssistance for weak ice (owner brief 2026-12-04: allowed by the architecture, not active): a
-- block whose needed heat is at most 1 / heatRatio of the player's heater heat cracks at once or is
-- simplified. Off; the P ease above covers strong players since rev 69.
Trace.WEAK_ICE = {
	enabled = false,
	heatRatio = 30,
	mode = "simplify" :: "simplify" | "instant",
	complexity = 0.4,
	paths = 1,
}

-- Trace face (rev 69, owner: "the ice always has only one side the camera turns to, even if the
-- character stands behind the block"). The trace face is the side face nearest the player at
-- TraceBegin (FocusFrame.pickFace); a face whose score is within FACE_KEEP of the best keeps being
-- used at a corner (hysteresis); the server accepts a face within FACE_SLACK of the best (position lag).
Trace.FACE_KEEP = 0.2
Trace.FACE_SLACK = 0.45
-- While tracing, the player stays in front of the face's plane (studs of slack behind it).
Trace.FACE_BEHIND = 2
-- Spec rev 160b (Studio batch 2026-12-09 F-a): a TraceUpdate may find a moving player up to the walk
-- speed's lag (IceLogic.lagFor: 0.25 s of walk) further behind the face's plane, because the server sees a
-- running character about 0.25 s behind its client (FocusFrame.updateLag). Below FACE_LAG_STILL studs/s
-- the server sees it standing; the allowance falls to 0 over FACE_LAG_HOLD s after it last saw it move
-- (IceLogic.LAG_ALLOW) and is off for the rest of the attempt once it saw it standing before the face.
Trace.FACE_LAG_STILL = 2
Trace.FACE_LAG_HOLD = 0.25

return Trace
