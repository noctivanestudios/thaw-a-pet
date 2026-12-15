--!strict
-- UPG-01 follow-up B and the laser-delay / heat-lag fixes (docs/notes/HTR-01.md), unit tests of
-- Logic/BeamLogic: the beam starts at the held heater's Handle.Tip in its BeamColor (the hand and the
-- default colour without a heater, a missing tip or a bad attribute); a frame draws the beam and
-- melts locally from the first frame of heating and sends only after the server's confirmation, and
-- that early melt is taken whole by the server's bank under latency and jitter (rev 69); the press
-- that enters Thaw focus heats while held, a touch does not. Spec rev 149: the look resolution path
-- (BeamLogic.cachedSource, BeamLogic.colors): a worn look shows from a beam's first frame, after a swap,
-- a respawn and a re-equip, and is never tinted by R42 (the heater's own colour still is).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local BeamLogic = require(Shared.Logic.BeamLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local Trace = require(Shared.Config.Trace) :: any
local TraceHand = require(script.Parent.TraceHand) :: any
local HeaterModels = require(Shared.HeaterModels) :: any
local Style = require(Shared.Config.Style) :: any

local function character(): (Model, Part)
	local char = Instance.new("Model")
	char.Name = "Rig"
	local hand = Instance.new("Part")
	hand.Name = "RightHand"
	hand.Parent = char
	return char, hand
end

local function heaterTool(tier: number): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Heater"
	HeaterModels.build(tier, tool)
	return tool
end

return function(t: any)
	t.test("UPG-01 beam: no heater -> the hand and the default colours", function()
		local none = BeamLogic.source(nil)
		t.expect(none.tip).toBe(nil)
		t.expect(none.hand).toBe(nil)
		t.expect(none.color).toBe(BeamLogic.DEFAULT_COLOR)
		local char, hand = character()
		local s = BeamLogic.source(char)
		t.expect(s.tip).toBe(nil)
		t.expect(s.hand).toBe(hand)
		t.expect(s.color).toBe(BeamLogic.DEFAULT_COLOR)
		t.expect(s.core).toBe(BeamLogic.DEFAULT_CORE)
		t.expect(s.width).toBe(1)
		t.expect(s.tier).toBe(nil)
		-- a Tool that is not a heater, or a heater in the backpack, is not a held heater
		local other = Instance.new("Tool")
		other.Parent = char
		t.expect(BeamLogic.source(char).tip).toBe(nil)
		local backpack = Instance.new("Folder")
		heaterTool(3).Parent = backpack
		t.expect(BeamLogic.heldHeater(char)).toBe(nil)
		char:Destroy()
		backpack:Destroy()
	end)

	t.test("UPG-01 beam: a held heater -> its Handle.Tip, BeamColor, BeamCore, wider per tier", function()
		local lastWidth = 0
		for tier = 1, #EconomyData.heaters do
			local char, hand = character()
			local tool = heaterTool(tier)
			tool.Parent = char
			local s = BeamLogic.source(char)
			local tip = (tool:FindFirstChild("Handle") :: Instance):FindFirstChild("Tip")
			t.expect(tip ~= nil and tip:IsA("Attachment")).toBe(true)
			t.expect(s.tip).toBe(tip)
			t.expect(s.hand).toBe(hand)
			t.expect(s.color).toBe(tool:GetAttribute("BeamColor"))
			t.expect(s.color).toBe(HeaterModels.recipe(tier).glow)
			t.expect(s.core).toBe(tool:GetAttribute("BeamCore"))
			t.expect(s.tier).toBe(tier)
			t.expect(s.width > lastWidth).toBe(true)
			lastWidth = s.width
			char:Destroy()
		end
		t.expect(math.abs(lastWidth - (1 + BeamLogic.WIDTH_STEP * 11)) < 1e-9).toBe(true)
		-- the Pocket Heater keeps the pre-HTR-01 beam look
		local char = character()
		heaterTool(1).Parent = char
		local pocket = BeamLogic.source(char)
		t.expect(pocket.color).toBe(BeamLogic.DEFAULT_COLOR)
		t.expect(pocket.core).toBe(BeamLogic.DEFAULT_CORE)
		char:Destroy()
	end)

	t.test("UPG-01 beam: fallbacks for a missing tip or bad colour attributes", function()
		local char, hand = character()
		local tool = heaterTool(5)
		tool.Parent = char
		local handle = tool:FindFirstChild("Handle") :: Instance
		(handle:FindFirstChild("Tip") :: Instance):Destroy()
		local s = BeamLogic.source(char)
		t.expect(s.tip).toBe(nil)
		t.expect(s.hand).toBe(hand) -- the beam starts at the hand, still in the heater's colour
		t.expect(s.color).toBe(HeaterModels.recipe(5).glow)
		tool:SetAttribute("BeamColor", "red")
		tool:SetAttribute("BeamCore", nil)
		local bad = BeamLogic.source(char)
		t.expect(bad.color).toBe(BeamLogic.DEFAULT_COLOR)
		t.expect(bad.core).toBe(BeamLogic.DEFAULT_CORE)
		tool:SetAttribute("BeamColor", Color3.new(0, 0, 1))
		local lifted = BeamLogic.source(char)
		t.expect(lifted.color).toBe(Color3.new(0, 0, 1))
		t.expect(lifted.core).toBe(Color3.new(0, 0, 1):Lerp(Color3.new(1, 1, 1), BeamLogic.CORE_LIFT))
		char:Destroy()
	end)

	-- Spec rev 149 (owner 2026-12-08: "the laser colour I chose is not applied at once, only after a
	-- while, and not always; on overheat it turns default anyway"): the look resolution path of the own
	-- beam (BeamController.beamSource -> BeamLogic.cachedSource -> BeamLogic.colors -> applyLook).
	t.test(
		"rev 149: a worn look is drawn in its own colours at every overheat tint; the heater's own keeps it",
		function()
			for tier = 1, #EconomyData.heaters do
				local char = character()
				heaterTool(tier).Parent = char
				local own = BeamLogic.source(char)
				for _, look in Style.looks do
					local src = BeamLogic.withLook(own, look.id)
					-- no tint, a free slip, a costly miss, an overheat, a malformed tint
					for _, tint in { 0, 0.5, 1, 0 / 0 } do
						local core, edge, applied = BeamLogic.colors(src, tint)
						if core ~= look.core or edge ~= look.edge or applied ~= 0 then
							error(`tier {tier} look {look.id} tint {tint}: {core} {edge} {applied}`)
						end
					end
				end
				-- the heater's own colour: R42's tint (the edge all the way at 1, the core half way)
				local c0, e0, a0 = BeamLogic.colors(own, 0)
				t.expect(c0 == own.core and e0 == own.color and a0 == 0).toBe(true)
				local c1, e1, a1 = BeamLogic.colors(own, 1)
				-- Studio B68-2: the engine's Color3:Lerp(tint, 1) lands within a single-precision step of
				-- the tint (printed equal, "expected 1, 0.290196, 0.109804, got 1, 0.290196, 0.109804"), so
				-- the edge is compared per channel within 1e-6 (a colour one 8-bit step off is 0.004 away)
				local T = BeamLogic.OVERHEAT_TINT
				local de = math.max(math.abs(e1.R - T.R), math.abs(e1.G - T.G), math.abs(e1.B - T.B))
				t.expect(`edge at the tint: {de <= 1e-6}`).toBe("edge at the tint: true")
				t.expect(c1).toBe(own.core:Lerp(BeamLogic.OVERHEAT_TINT, 0.5))
				t.expect(a1).toBe(1)
				local _, eh = BeamLogic.colors(own, 0.5)
				t.expect(eh).toBe(own.color:Lerp(BeamLogic.OVERHEAT_TINT, 0.5))
				char:Destroy()
			end
		end
	)

	t.test(
		"rev 149: the look follows BeamLook at once: first frame, wear, swap, take off, respawn, re-equip",
		function()
			local lagoon, lotus = Style.lookById.lagoon, Style.lookById.lotus
			local cache = {}
			local char = character()
			local tool = heaterTool(6)
			tool.Parent = char
			local heater = HeaterModels.recipe(6)
			-- the first frame of a beam already in the worn look (nothing cached yet)
			local first = BeamLogic.cachedSource(cache, char, "lagoon")
			t.expect(first.color == lagoon.edge and first.core == lagoon.core and first.look == "lagoon").toBe(true)
			-- the same frame again: the cached source (no allocation per frame)
			t.expect(BeamLogic.cachedSource(cache, char, "lagoon")).toBe(first)
			-- a swap, then taking it off: the very next frame shows it
			local swapped = BeamLogic.cachedSource(cache, char, "lotus")
			t.expect(swapped.color == lotus.edge and swapped.core == lotus.core).toBe(true)
			local off = BeamLogic.cachedSource(cache, char, nil)
			t.expect(off.color == heater.glow and off.look == nil).toBe(true)
			t.expect(BeamLogic.cachedSource(cache, char, "").color).toBe(heater.glow)
			t.expect(BeamLogic.cachedSource(cache, char, "madeUp").color).toBe(heater.glow)
			-- a respawn: a new character (its own heater tip) in the worn look on its first frame
			local char2 = character()
			local tool2 = heaterTool(6)
			tool2.Parent = char2
			BeamLogic.cachedSource(cache, char, "lagoon")
			local respawned = BeamLogic.cachedSource(cache, char2, "lagoon")
			t.expect(respawned.color).toBe(lagoon.edge)
			t.expect(respawned.tip).toBe((tool2:FindFirstChild("Handle") :: Instance):FindFirstChild("Tip"))
			-- a re-equip (the controller clears the cached source when the character's parts change): the
			-- new heater's tip, still the worn look
			tool2.Parent = nil
			local tool3 = heaterTool(9)
			tool3.Parent = char2
			cache.src = nil
			local reequipped = BeamLogic.cachedSource(cache, char2, "lagoon")
			t.expect(reequipped.color == lagoon.edge and reequipped.tier == 9).toBe(true)
			t.expect(reequipped.tip).toBe((tool3:FindFirstChild("Handle") :: Instance):FindFirstChild("Tip"))
			-- an overheat's costly miss on that beam: still the look
			local _, edge, applied = BeamLogic.colors(reequipped, 1)
			t.expect(edge == lagoon.edge and applied == 0).toBe(true)
			-- other players' beams take the same look from their attribute (OtherBeamsController: no tint)
			local other = BeamLogic.withLook(BeamLogic.source(char2), "lotus")
			t.expect(other.color == lotus.edge and other.core == lotus.core).toBe(true)
			char:Destroy()
			char2:Destroy()
		end
	)

	t.test("laser delay: beam and local heads from the first heating frame, sends wait for confirmation", function()
		-- heating, on the face, before the server's reservation arrives: drawn and advanced, not sent
		local draw, advance, send = BeamLogic.frame(true, true, false)
		t.expect(draw).toBe(true)
		t.expect(advance).toBe(true)
		t.expect(send).toBe(false)
		draw, advance, send = BeamLogic.frame(true, true, true)
		t.expect(draw).toBe(true)
		t.expect(advance).toBe(true)
		t.expect(send).toBe(true)
		for _, c in { { false, true, true }, { true, false, true }, { false, false, false } } do
			local d, a, s = BeamLogic.frame(c[1], c[2], c[3])
			t.expect(d).toBe(false)
			t.expect(a).toBe(false)
			t.expect(s).toBe(c[3]) -- idle re-sends still go out once confirmed
		end
		-- the advance time never reaches back before TraceBegin + BEGIN_GRACE
		local g = BeamLogic.BEGIN_GRACE
		t.expect(g > 0 and g <= 0.1).toBe(true)
		t.expect(BeamLogic.traceDt(1 / 60, 0)).toBe(0)
		t.expect(BeamLogic.traceDt(1 / 60, g)).toBe(0)
		t.expect(math.abs(BeamLogic.traceDt(1 / 60, g + 0.01) - 0.01) < 1e-9).toBe(true)
		t.expect(BeamLogic.traceDt(1 / 60, g + 1)).toBe(1 / 60)
		t.expect(BeamLogic.traceDt(0.5, 0.2)).toBe(0.2 - g) -- a long first frame counts only time since then
		-- rev 125: the press that enters focus never heats (mouse, F, R2, a touch): released first
		t.expect(BeamLogic.heatOnEnter(false, true)).toBe(false)
		t.expect(BeamLogic.heatOnEnter(false, false)).toBe(false)
		t.expect(BeamLogic.heatOnEnter(true, true)).toBe(false)
		t.expect(BeamLogic.heatOnEnter(true, false)).toBe(false)
	end)

	t.test("First thaw | touching the guide hits the drawn core through the bottom taper", function()
		for _, height in { 320, 374, 375, 667, 1080 } do
			for y = 0, height do
				local aim = Vector2.new(131, y)
				local dot = BeamLogic.touchForAim(aim, height)
				t.expect(dot.Y >= y and dot.Y <= height).toBe(true)
				t.expect((BeamLogic.fingerAim(dot, height) - aim).Magnitude < 0.001).toBe(true)
			end
		end
	end)

	t.test("First thaw | a new focus ignores old progress and retires the hand on the first local melt", function()
		local started = BeamLogic.traceStarted(false, 0)
		t.expect(started).toBe(false)
		started = BeamLogic.traceStarted(started, 0.0001)
		t.expect(started).toBe(true)
		t.expect(BeamLogic.traceStarted(started, 0)).toBe(true)
		t.expect(BeamLogic.traceStarted(false, 0)).toBe(false)
	end)

	t.test("First thaw | early strokes count only where they touch the restored layer", function()
		local function seam(y: number)
			return { points = { Vector2.new(-1, y), Vector2.new(1, y) }, length = 2, cum = { 0, 2 } }
		end
		local function fresh()
			return TraceLogic.state({ { seam(0) }, { seam(0.4) } }, Vector2.one, 0.3, 0.06)
		end
		local old = fresh()
		for i in old.layers[1][1].melt do
			old.layers[1][1].melt[i] = 1
		end
		old.layer = 2
		local payload = TraceLogic.syncPayload(old, { seq = 0 })
		for _, y in { 0, 0.4 } do
			local predicted, confirmed = fresh(), fresh()
			TraceLogic.restore(confirmed, payload)
			local restored = confirmed.melted
			t.expect(TraceLogic.progress(confirmed) > 0).toBe(true)
			for _ = 1, 8 do
				TraceLogic.sample(predicted, 0, y, 0.04)
				TraceLogic.sample(confirmed, 0, y, 0.04)
			end
			t.expect(predicted.melted > 0).toBe(y == 0)
			t.expect(BeamLogic.traceStarted(false, confirmed.melted - restored)).toBe(y == 0.4)
		end
	end)

	t.test("First thaw | use the live layer, skip unavailable lines and cleared tips", function()
		local seam = { points = { Vector2.new(-1, 0), Vector2.new(1, 0) }, length = 2, cum = { 0, 2 } }
		local m = TraceLogic.state({ { seam }, { seam, seam } }, Vector2.one, 0.3, 0.06)
		m.layer = 2
		local a, b = m.layers[2][1], m.layers[2][2]
		TraceLogic.setHeld(m, { 1 })
		TraceLogic.setLit(m, 1)
		t.expect(BeamLogic.guideStart(m) == nil).toBe(true)
		TraceLogic.setLit(m, 0)
		b.melt[1] = 1
		b.open -= 1
		local line, arc = BeamLogic.guideStart(m)
		t.expect(line == b and math.abs(arc - 1.5 * b.h) < 1e-6).toBe(true)
		t.expect(BeamLogic.guideAhead(b, arc)).toBe(arc + 0.6)
		b.closed = true
		t.expect(BeamLogic.guideAhead(b, arc)).toBe(arc + b.length / 4)
		b.melt[4] = 1
		t.expect(BeamLogic.guideAhead(b, arc)).toBe(2.5 * b.h)
		b.melt[3] = 1
		t.expect(BeamLogic.guideAhead(b, arc) == nil).toBe(true)
		t.expect(BeamLogic.guideAhead(b, b.length - b.h / 2) == nil).toBe(true)
		a.open, b.open = 0, 0
		t.expect(BeamLogic.guideStart(m) == nil).toBe(true)
	end)

	t.test("First thaw retry waits for a real lift and points only at a gap in a touched line", function()
		t.expect(BeamLogic.retryHint(nil, 20, false)).toBe(false)
		t.expect(BeamLogic.retryHint(8, 9.24, false)).toBe(false)
		t.expect(BeamLogic.retryHint(8, 9.25, true)).toBe(false)
		t.expect(BeamLogic.retryHint(8, 9.25, false)).toBe(true)
		local seam = { points = { Vector2.new(-1, 0), Vector2.new(1, 0) }, length = 2, cum = { 0, 2 } }
		local m = TraceLogic.state({ { seam, seam }, { seam } }, Vector2.one, 0.3, 0.06)
		local a, b = m.layers[1][1], m.layers[1][2]
		t.expect(BeamLogic.guideStart(m, true) == nil).toBe(true)
		b.melt[4] = 0.1
		local line, arc = BeamLogic.guideStart(m, true)
		t.expect(line == b and arc == b.h / 2).toBe(true)
		t.expect(BeamLogic.guideStart(m) == a).toBe(true)
		for i in b.melt do
			b.melt[i] = if i == 4 then 0.2 else 1
		end
		b.open = 1
		line, arc = BeamLogic.guideStart(m, true)
		t.expect(line == b and arc == b.h * 3.5).toBe(true)
		t.expect(BeamLogic.guideAhead(b, arc) == nil).toBe(true)
		TraceLogic.setHeld(m, { 2 })
		t.expect(BeamLogic.guideStart(m, true) == nil).toBe(true)
		TraceLogic.setHeld(m, {})
		b.open = 0
		t.expect(BeamLogic.guideStart(m, true) == nil).toBe(true)
		m.layer = 2
		t.expect(BeamLogic.guideStart(m, true) == nil).toBe(true)
	end)

	t.test("round 4 phone: a finger reaches every row of a 667 x 375 view, the bottom edge included", function()
		-- Studio gate (phone MEDIUM): the beam sat a fixed 70 px above the finger, so the bottom 70 px of
		-- the screen could not be aimed at and a line drawn there could not be traced on a phone
		local W, H = 667, 375
		local off, fade = BeamLogic.FINGER_OFFSET, BeamLogic.FINGER_FADE
		t.expect(off).toBe(70)
		-- above the band: 70 px above the finger, as before
		for _, y in { 0, 100, H - fade } do
			t.expect(BeamLogic.fingerAim(Vector2.new(W / 2, y), H)).toBe(Vector2.new(W / 2, y - off))
		end
		-- at the bottom edge the beam is under the finger
		t.expect(BeamLogic.fingerAim(Vector2.new(10, H), H)).toBe(Vector2.new(10, H))
		-- the finger moving down moves the beam down, without a jump, at most 1 + off / fade as fast
		local step, prev = 0.25, BeamLogic.fingerAim(Vector2.new(0, 0), H).Y
		local most = 0
		for y = step, H, step do
			local a = BeamLogic.fingerAim(Vector2.new(0, y), H).Y
			t.expect(a > prev).toBe(true)
			most = math.max(most, (a - prev) / step)
			prev = a
		end
		t.expect(most <= 1 + off / fade + 1e-6).toBe(true)
		-- every row of the view is reached by a finger on the screen; the fixed offset left the bottom 70 out
		local reached, fixedReached = 0, 0
		for row = 0, H do
			local hit, fixedHit = false, false
			for y = 0, H, step do
				hit = hit or math.abs(BeamLogic.fingerAim(Vector2.new(0, y), H).Y - row) <= 0.5
				fixedHit = fixedHit or math.abs(y - off - row) <= 0.5
			end
			reached += if hit then 1 else 0
			fixedReached += if fixedHit then 1 else 0
		end
		t.expect(reached).toBe(H + 1)
		t.expect(fixedReached).toBe(H + 1 - off)
	end)

	-- Codex audit 2026-12-04 (3.1): any finger moved the beam point and any finger lifting cleared it.
	t.test(
		"audit 3.1 touch: only the first finger steers the beam; another finger neither moves nor clears it",
		function()
			-- stand-ins for the touches' InputObjects (one object per finger for the touch's whole life)
			local a, b, c = newproxy(false), newproxy(false), newproxy(false)
			local s: { input: any?, pos: Vector2? } = { input = nil, pos = nil } -- BeamLogic.Touch
			BeamLogic.touchStep(s, "began", a, Vector2.new(100, 200))
			t.expect(s.input).toBe(a)
			t.expect(s.pos).toBe(Vector2.new(100, 200))
			-- a second finger goes down, moves and lifts: the beam stays with the first
			BeamLogic.touchStep(s, "began", b, Vector2.new(600, 50))
			BeamLogic.touchStep(s, "moved", b, Vector2.new(650, 60))
			t.expect(s.input).toBe(a)
			t.expect(s.pos).toBe(Vector2.new(100, 200))
			BeamLogic.touchStep(s, "ended", b, nil)
			t.expect(s.pos).toBe(Vector2.new(100, 200))
			-- the first finger moves the beam
			BeamLogic.touchStep(s, "moved", a, Vector2.new(120, 210))
			t.expect(s.pos).toBe(Vector2.new(120, 210))
			-- a finger that never went down in focus (no capture) changes nothing
			BeamLogic.touchStep(s, "moved", c, Vector2.new(1, 1))
			BeamLogic.touchStep(s, "ended", c, nil)
			t.expect(s.pos).toBe(Vector2.new(120, 210))
			-- the first finger lifts: the beam stops, the other finger still down does not take it over
			BeamLogic.touchStep(s, "began", b, Vector2.new(600, 50))
			BeamLogic.touchStep(s, "ended", a, nil)
			t.expect(s.input).toBe(nil)
			t.expect(s.pos).toBe(nil)
			BeamLogic.touchStep(s, "moved", b, Vector2.new(610, 55))
			t.expect(s.pos).toBe(nil)
			-- a new finger down captures it again
			BeamLogic.touchStep(s, "began", c, Vector2.new(300, 300))
			t.expect(s.input).toBe(c)
			t.expect(s.pos).toBe(Vector2.new(300, 300))
		end
	)

	t.test("heat lag: samples melted before the confirmation are taken whole by the server's bank", function()
		-- Event model of BeamController.step / flush against Systems/Ice (rev 69): the press lands
		-- mid-frame; TraceBegin reaches the server `lat + jitter` later and is handled on the next server
		-- frame, which starts the bank (0 s) and its clock; the reservation arrives `lat` after that
		-- frame. The client melts from the first heating frame (BeamLogic.traceDt; an honest hand,
		-- tests/TraceHand), samples at most every MIN_SAMPLE s, holds at most EARLY_MAX samples before
		-- the confirmation, then sends SEND_HZ reports of at most MAX_REPORT samples (a backlog at once);
		-- each arrives on the server frame `lat` later and is replayed within the bank (real time since
		-- the last report, at most BANK_MAX). No report may be cut, and the server ends with the
		-- client's melt.
		local SEND_HZ, MIN_SAMPLE, EARLY_MAX = 10, 1 / 120, 96 -- BeamController (rev 125)
		local layouts = { IceLogic.layout("common", 11, "small"), IceLogic.layout("divine", 23, "core") }
		local sdt = 1 / 60
		local runs, cut, slowestStart = 0, 0, 0
		for _, layers in layouts do
			for _, need in { 0.02, 0.08 } do
				for _, fps in { 30, 60, 144 } do
					for _, lat in { 0, 0.1, 0.2 } do
						for _, jitter in { 0, 0.02 } do
							for _, phase in { 0, 0.5 * sdt } do
								runs += 1
								local cdt = 1 / fps
								local function serverFrame(x: number): number
									return math.ceil((x - phase) / sdt - 1e-9) * sdt + phase
								end
								local enter = 0.4 * cdt
								local beginAt = serverFrame(enter + lat + jitter)
								local confirmAt = beginAt + sdt + lat
								local client = TraceLogic.state(layers, Vector2.one, need, 0.06)
								local server = TraceLogic.state(layers, Vector2.one, need, 0.06)
								local hand = TraceHand.new()
								local outbox: { number } = {}
								local inflight: { { at: number, flat: { number } } } = {}
								local bank, reportAt = 0, beginAt
								local lastSend, pending, landed = -1, 0, false
								local now = 0
								local started = false
								while now < 40 and not (TraceLogic.complete(server) and #inflight == 0) do
									now += cdt
									local confirmed = now >= confirmAt
									local room = confirmed or #outbox < 3 * EARLY_MAX
									if room and not TraceLogic.complete(client) then
										local d: number? = nil
										if not landed then
											d = Trace.START
											landed = true
										else
											pending += BeamLogic.traceDt(cdt, now - enter)
											if pending >= MIN_SAMPLE then
												d = math.min(pending, Trace.MAX_DT)
												pending = 0
											end
										end
										if d then
											local u, v, dd =
												TraceHand.next(client, hand, if d == Trace.START then 0 else d)
											if d == Trace.START then
												dd = Trace.START
											end
											local before = TraceLogic.progress(client)
											TraceLogic.sample(client, u, v, dd)
											if not started and TraceLogic.progress(client) > before then
												started = true
												slowestStart = math.max(slowestStart, now - enter)
											end
											table.insert(outbox, u)
											table.insert(outbox, v)
											table.insert(outbox, dd)
										end
									end
									if confirmed and #outbox > 0 then
										if now - lastSend >= 1 / SEND_HZ - 1e-9 or #outbox >= 3 * Trace.MAX_REPORT then
											repeat
												local take = math.min(#outbox, 3 * Trace.MAX_REPORT)
												table.insert(inflight, {
													at = serverFrame(now + lat),
													flat = table.move(outbox, 1, take, 1, {}),
												})
												outbox = table.move(outbox, take + 1, #outbox, 1, {})
											until #outbox < 3 * Trace.MAX_REPORT
											lastSend = now
										end
									end
									local i = 1
									while i <= #inflight do
										local r = inflight[i]
										if r.at <= now then
											t.expect(TraceLogic.samplesOk(r.flat)).toBe(true)
											bank = math.min(Trace.BANK_MAX, bank + math.max(0, r.at - reportAt))
											reportAt = r.at
											local used, scaled = TraceLogic.replay(server, r.flat, bank)
											bank = math.max(0, bank - used)
											if scaled then
												cut += 1
											end
											table.remove(inflight, i)
										else
											i += 1
										end
									end
								end
								t.expect(TraceLogic.complete(client)).toBe(true)
								t.expect(TraceLogic.complete(server)).toBe(true)
							end
						end
					end
				end
			end
		end
		t.expect(runs).toBe(2 * 2 * 3 * 3 * 2 * 2)
		t.expect(cut).toBe(0)
		-- the beam melts within the grace, the contact warm-up and a frame or two of the press, before
		-- any round trip
		t.expect(slowestStart > 0 and slowestStart <= BeamLogic.BEGIN_GRACE + Trace.WARMUP + 2 / 30 + 1e-9).toBe(true)
	end)

	t.test(
		"rev 105 lag spike: a reliable-ordered stall of up to BANK_MAX s cuts nothing; the server keeps the melt",
		function()
			-- Owner 2026-12-05 "the game sometimes does not register hits" (gamepad log: progress flat for
			-- 3-4 s). TraceUpdate is reliable and ordered: a stall on the way holds every later report back,
			-- and they arrive together when it clears. The server's bank (real time since the last report, at
			-- most BANK_MAX) covered only 1 s of that burst before rev 105; the rest was cut, and the next
			-- re-sync rolled the client's melt back to the server's; and the rate limit (a token bucket,
			-- Config/Trace REPORT_RATE a second, REPORT_BURST at once, Net/RateLimit) dropped the reports of a
			-- stall over 2 s past its burst of 20. Model: an honest hand at 60 fps, reports every 0.1 s, 0.1 s
			-- latency; every report sent during the stall arrives when it ends.
			local layers = IceLogic.layout("divine", 23, "core")
			local function run(stall: number): (number, boolean)
				local cdt, lat, every, stallAt = 1 / 60, 0.1, 0.1, 2
				local client = TraceLogic.state(layers, Vector2.one, 0.08, 0.06)
				local server = TraceLogic.state(layers, Vector2.one, 0.08, 0.06)
				local hand = TraceHand.new()
				local outbox: { number } = {}
				local inflight: { { at: number, flat: { number } } } = {}
				local bank, reportAt, lastSend, now, cut = 0, 0, 0, 0, 0
				local tokens, tokenAt, dropped = Trace.REPORT_BURST, 0, 0
				local landed = false
				while now < 8 do
					now += cdt
					-- the hand traces for 6 s; the last 2 s deliver what is still on the way
					if now < 6 and not TraceLogic.complete(client) then
						local u, v, d = TraceHand.next(client, hand, if landed then cdt else 0)
						if not landed then
							d, landed = Trace.START, true
						end
						TraceLogic.sample(client, u, v, d)
						table.insert(outbox, u)
						table.insert(outbox, v)
						table.insert(outbox, d)
					end
					if now - lastSend >= every - 1e-9 and #outbox > 0 then
						repeat
							local take = math.min(#outbox, 3 * Trace.MAX_REPORT)
							local at = now + lat
							if now >= stallAt and now < stallAt + stall then
								at = stallAt + stall + lat -- held back by the stall (ordered: none overtakes)
							end
							table.insert(inflight, { at = at, flat = table.move(outbox, 1, take, 1, {}) })
							outbox = table.move(outbox, take + 1, #outbox, 1, {})
						until #outbox == 0
						lastSend = now
					end
					while #inflight > 0 and inflight[1].at <= now do
						local r = table.remove(inflight, 1) :: any
						-- the rate limit first (Net/Guard), as RateLimit.allow
						tokens = math.min(Trace.REPORT_BURST, tokens + (now - tokenAt) * Trace.REPORT_RATE)
						tokenAt = now
						if tokens < 1 then
							dropped += 1
							continue
						end
						tokens -= 1
						bank = math.min(Trace.BANK_MAX, bank + math.max(0, now - reportAt))
						reportAt = now
						local used, scaled = TraceLogic.replay(server, r.flat, bank)
						bank = math.max(0, bank - used)
						if scaled then
							cut += 1
						end
					end
				end
				local same = #inflight == 0
					and TraceLogic.progress(client) > 0
					and math.abs(TraceLogic.progress(client) - TraceLogic.progress(server)) < 1e-9
				return cut + dropped, same
			end
			for _, stall in { 0, 0.5, 1.5, 2.5 } do
				local cut, same = run(stall)
				t.expect(cut).toBe(0)
				t.expect(same).toBe(true)
			end
			-- before rev 105 (BANK_MAX 1, a burst of 20) a 1.5 s stall was cut and a 2.5 s one dropped reports
			local was, wasBurst = Trace.BANK_MAX, Trace.REPORT_BURST
			local cut, dropped = -1, -1
			local ok = pcall(function()
				Trace.BANK_MAX = 1
				cut = (run(1.5))
				Trace.BANK_MAX, Trace.REPORT_BURST = 100, 20
				dropped = (run(2.5))
			end)
			Trace.BANK_MAX, Trace.REPORT_BURST = was, wasBurst
			t.expect(ok).toBe(true)
			t.expect(cut > 0).toBe(true)
			t.expect(dropped > 0).toBe(true)
		end
	)

	t.test("rev 105 gamepad cursor: starts on the open line, a held stick is latched, a curved response", function()
		-- the home point: the middle of the first open line of the drawn layer, else the face centre
		local seam = {
			points = { Vector2.new(-1, 0.5), Vector2.new(1, 0.5), Vector2.new(1, -1.5) },
			length = 4,
			cum = { 0, 2, 4 },
		}
		local m = TraceLogic.state({ { seam } }, Vector2.one, 0.3, 0.06)
		local home = BeamLogic.homePoint(m)
		t.expect((home - Vector2.new(1, 0.5)).Magnitude < 1e-6).toBe(true)
		-- the beam aimed there is on the line
		TraceLogic.sample(m, home.X, home.Y, Trace.START)
		TraceLogic.sample(m, home.X, home.Y, 1 / 60)
		t.expect(m.hit).toBe(1)
		for j in m.layers[1][1].melt do
			m.layers[1][1].melt[j] = 1
		end
		m.layers[1][1].open = 0
		t.expect(BeamLogic.homePoint(m)).toBe(Vector2.zero)
		t.expect(BeamLogic.homePoint(nil)).toBe(Vector2.zero)
		-- projected points to viewport px (y down), kept on the view
		local vp = Vector2.new(1920, 1080)
		t.expect(BeamLogic.toViewport(Vector2.zero, vp)).toBe(Vector2.new(960, 540))
		t.expect(BeamLogic.toViewport(Vector2.new(-1, 1), vp)).toBe(Vector2.new(0, 0))
		t.expect(BeamLogic.toViewport(Vector2.new(3, -3), vp)).toBe(vp)
		-- a stick held forward from the walk to the block moves nothing until it is released
		local pad = BeamLogic.padEnter(Vector2.new(0, 1))
		t.expect(pad.homing and pad.latched).toBe(true)
		t.expect(BeamLogic.padMove(pad, Vector2.new(0, 1), 1 / 60, 700)).toBe(Vector2.zero)
		t.expect(pad.homing).toBe(true)
		t.expect(BeamLogic.padMove(pad, Vector2.new(0, 0.1), 1 / 60, 700)).toBe(Vector2.zero)
		t.expect(pad.latched).toBe(false)
		-- then a push moves it (up on the stick is up on the screen) and ends homing
		local up = BeamLogic.padMove(pad, Vector2.new(0, 1), 1, 700)
		t.expect((up - Vector2.new(0, -700)).Magnitude < 1e-6).toBe(true)
		t.expect(pad.homing).toBe(false)
		-- the curve: a small tilt is slow, a half tilt about a fifth of full speed
		local idle = BeamLogic.padEnter(Vector2.zero)
		t.expect(idle.latched).toBe(false)
		t.expect(BeamLogic.padMove(idle, Vector2.new(0.1, 0), 1, 700)).toBe(Vector2.zero)
		t.expect(idle.homing).toBe(true)
		local slow = BeamLogic.padMove(idle, Vector2.new(0.25, 0), 1, 700).Magnitude
		local half = BeamLogic.padMove(idle, Vector2.new(0.5, 0), 1, 700).Magnitude
		t.expect(slow < 15).toBe(true)
		t.expect(half > 100 and half < 160).toBe(true)
		t.expect(BeamLogic.padMove(idle, Vector2.new(0.9, 0.9), 1, 700).Magnitude).toBe(700)
	end)

	-- Round 5 (Codex audit 2026-12-05b C1, C2): a stroke that ends a line, through BeamLogic.strokeFrame
	-- as BeamController.step feeds it. A straight line traced once at the honest pace and let go 0.04
	-- face units short of its end: a lift must not fill in that last gap.
	local FRAME = 1 / 60
	local NEED = 0.6
	local function seamOf(points: { Vector2 }): any
		local cum, total = { 0 }, 0
		for i = 2, #points do
			total += (points[i] - points[i - 1]).Magnitude
			cum[i] = total
		end
		return { points = points, length = total, cum = cum }
	end
	local LINE = seamOf({ Vector2.new(-1.5, 0), Vector2.new(1.5, 0) })
	-- the stroke along LINE up to 0.04 short of its end, one strokeFrame per frame: the stroke state,
	-- the client's melt and every sample emitted (u, v, dt triples, the outbox in order)
	local function passToEnd(full: boolean?): (any, any, { number })
		local s = BeamLogic.stroke()
		local melt = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
		local flat: { number } = {}
		local v = 2 * Trace.SPOT / NEED -- the honest pace: the dwell bar just filling
		local at, stop = 0, if full then LINE.length else LINE.length - 0.014
		while true do
			local out = BeamLogic.strokeFrame(s, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true)
			for i = 1, #out - 2, 3 do
				TraceLogic.sample(melt, out[i], out[i + 1], out[i + 2])
			end
			table.move(out, 1, #out, #flat + 1, flat)
			if at >= stop then
				break
			end
			at = math.min(stop, at + v * FRAME)
		end
		return s, melt, flat
	end
	local function feed(melt: any, flat: { number }, out: { number })
		for i = 1, #out - 2, 3 do
			TraceLogic.sample(melt, out[i], out[i + 1], out[i + 2])
		end
		table.move(out, 1, #out, #flat + 1, flat)
	end

	t.test("round 5 C1: a release and a new press between two frames still lifts the old stroke", function()
		-- a phone drops a frame: the finger lifts at the line's end and a new finger lands on the line's
		-- start before the next render step (BeamController: releaseAt set, then the beam held again)
		local s, melt, flat = passToEnd()
		t.expect(TraceLogic.complete(melt)).toBe(false) -- open before the lift
		local rp = TraceLogic.pointAt(LINE, LINE.length - 0.014)
		local again = TraceLogic.pointAt(LINE, 0.2)
		local out = BeamLogic.strokeFrame(s, again, true, rp, FRAME, true)
		-- in order: the stroke to the release point with the frame's time, the lift, the new landing
		t.expect(#out).toBe(9)
		t.expect(out[1] == rp.X and out[2] == rp.Y and out[3] > 0 and out[3] <= Trace.MAX_DT).toBe(true)
		t.expect(out[6]).toBe(Trace.LIFT)
		t.expect(out[7] == again.X and out[8] == again.Y and out[9] == Trace.START).toBe(true)
		t.expect(s.landing).toBe(false) -- the new stroke is under way, from a fresh landing
		feed(melt, flat, out)
		t.expect(TraceLogic.complete(melt)).toBe(false) -- the lift cannot fill missing samples
		-- the server replays the same samples (the lift too) to the same end; the frame's report passes its check
		t.expect(TraceLogic.samplesOk(out)).toBe(true)
		local server = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
		TraceLogic.replay(server, flat, math.huge)
		t.expect(TraceLogic.complete(server)).toBe(false)
		-- Before the fix the frame saw only the held beam (as `released` false here): no lift, and the old
		-- stroke ran on to the new touch, melting the line between the two fingers. Let go mid-line at 1.0
		-- and press again further along: nothing between them may melt.
		local function midLine(released: boolean, to: number): number
			local sm = BeamLogic.stroke()
			local mm = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
			local v = 2 * Trace.SPOT / NEED
			local at = 0
			while true do
				feed(mm, {}, BeamLogic.strokeFrame(sm, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true))
				if at >= 1.0 then
					break
				end
				at = math.min(1.0, at + v * FRAME)
			end
			local l = mm.layers[1][1]
			local before = table.clone(l.melt)
			local frame = BeamLogic.strokeFrame(
				sm,
				TraceLogic.pointAt(LINE, to),
				released,
				if released then TraceLogic.pointAt(LINE, 1.0) else nil,
				FRAME,
				true
			)
			local lifts = 0
			for i = 3, #frame, 3 do
				if frame[i] == Trace.LIFT then
					lifts += 1
				end
			end
			t.expect(lifts).toBe(if released then 1 else 0)
			feed(mm, {}, frame)
			local changed = 0
			for j, m in l.melt do
				local c = (j - 0.5) * l.h
				if c > 1.0 + Trace.SPOT and c < to - Trace.SPOT and m ~= before[j] then
					changed += 1
				end
			end
			return changed
		end
		for _, to in { 1.8, 2.4, 2.9 } do
			t.expect(midLine(true, to)).toBe(0)
			t.expect(midLine(false, to) > 0).toBe(true) -- the old order: melted across the gap
		end
		-- a plain release (no new press) ends the stroke the same way; a frame off the face lifts alone
		local s3 = passToEnd()
		local rel = BeamLogic.strokeFrame(s3, nil, true, rp, FRAME, true)
		t.expect(#rel).toBe(6)
		t.expect(rel[6]).toBe(Trace.LIFT)
		local s4 = passToEnd()
		local off = BeamLogic.strokeFrame(s4, nil, false, nil, FRAME, true)
		t.expect(#off == 3 and off[3] == Trace.LIFT).toBe(true)
		-- no stroke under way: a release adds nothing, a press lands
		local idle = BeamLogic.stroke()
		t.expect(#BeamLogic.strokeFrame(idle, nil, true, rp, FRAME, true)).toBe(0)
		local land = BeamLogic.strokeFrame(idle, again, true, rp, FRAME, true)
		t.expect(#land == 3 and land[3] == Trace.START).toBe(true)
	end)

	t.test("round 5 C2: Exit right after a closing stroke sends it before TraceEnd; the server applies it", function()
		-- BeamController: reports go out at SEND_HZ, so at Exit up to 0.1 s of samples wait in the outbox,
		-- and the finger has just let go at the line's end. The server replays only what it receives.
		local s, melt, flat = passToEnd(true)
		local queued = 6 -- the last 0.1 s at 60 fps, not sent yet
		local sent = table.move(flat, 1, #flat - 3 * queued, 1, {})
		local outbox = table.move(flat, #flat - 3 * queued + 1, #flat, 1, {})
		local function serverAfter(reports: { { number } }): any
			local server = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
			TraceLogic.replay(server, sent, math.huge)
			for _, r in reports do
				t.expect(TraceLogic.samplesOk(r)).toBe(true)
				TraceLogic.replay(server, r, math.huge)
			end
			return server
		end
		-- before the fix: Exit dropped the outbox and the release; TraceEnd changes nothing on the server,
		-- so the line the client showed closing stayed open there
		t.expect(TraceLogic.complete(serverAfter({}))).toBe(false)
		-- the fix (BeamController finalFlush): the stroke ends at the release point, the lift follows, and
		-- the queue goes out in at most EXIT_REPORTS reports of at most MAX_REPORT samples
		local rp = TraceLogic.pointAt(LINE, LINE.length)
		local tail = BeamLogic.endStroke(s, rp, FRAME * 0.5, true)
		feed(melt, outbox, tail)
		t.expect(TraceLogic.complete(melt)).toBe(true)
		local reports: { { number } } = {}
		local i = 1
		while i <= #outbox and #reports < BeamLogic.EXIT_REPORTS do
			local take = math.min(#outbox - i + 1, 3 * Trace.MAX_REPORT)
			table.insert(reports, table.move(outbox, i, i + take - 1, 1, {}))
			i += take
		end
		t.expect(i > #outbox).toBe(true) -- everything queued fits the bound
		t.expect(#reports <= BeamLogic.EXIT_REPORTS).toBe(true)
		t.expect(BeamLogic.EXIT_REPORTS + 1 <= 20).toBe(true) -- with the last regular report: within the burst
		t.expect(TraceLogic.complete(serverAfter(reports))).toBe(true)
		-- the server still decides: the final report melts no more than its bank holds (scaled), and a
		-- forged one is refused whole
		local short = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
		TraceLogic.replay(short, sent, math.huge)
		local used, scaled = TraceLogic.replay(short, reports[1], 0.001)
		t.expect(scaled).toBe(true)
		t.expect(used <= 0.001 + 1e-9).toBe(true)
		local forged = table.clone(reports[1])
		forged[3] = 5 -- a sample claiming 5 s of beam time
		t.expect(TraceLogic.samplesOk(forged)).toBe(false)
		forged[3] = 0 / 0
		t.expect(TraceLogic.samplesOk(forged)).toBe(false)
		-- no stroke under way (the beam already let go): Exit adds nothing but sends the queue
		local idle = BeamLogic.stroke()
		t.expect(#BeamLogic.endStroke(idle, rp, FRAME, true)).toBe(0)
	end)

	t.test(
		"round 6 S5: an honest re-entry reports only after the server's melt: no drift; forged drift re-syncs",
		function()
			-- Studio round 5: every re-entry within the 8 s reservation logged one `drift` in traceRejects.
			-- ReservedBy was already this player, so BeamController counted the reservation confirmed in its
			-- first frame and sent an empty report with its fresh melt's share, before the server's traceSync
			-- (sent on the TraceBegin, after its melt) arrived. Systems/Ice compares with TraceLogic.drifted.
			local function newState(): any
				return TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
			end
			local v = 2 * Trace.SPOT / NEED
			-- one stroke along LINE from a to b at the honest pace, let go at b (the lift): its samples
			local function pass(melt: any, a: number, b: number): { number }
				local s = BeamLogic.stroke()
				local flat: { number } = {}
				local at = a
				while true do
					feed(melt, flat, BeamLogic.strokeFrame(s, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true))
					if at >= b then
						break
					end
					at = math.min(b, at + v * FRAME)
				end
				feed(melt, flat, BeamLogic.endStroke(s, TraceLogic.pointAt(LINE, b), FRAME, true))
				return flat
			end
			-- the first visit: half the line, then Exit; the server took every report
			local client, server = newState(), newState()
			TraceLogic.replay(server, pass(client, 0, LINE.length / 2), math.huge)
			local share = TraceLogic.progress(server)
			t.expect(share > 0.2 and share < 0.8).toBe(true)
			t.expect(TraceLogic.drifted(server, TraceLogic.progress(client))).toBe(false)
			-- re-entry within the reservation: ReservedBy is still this player, the focus starts a fresh melt
			local fresh = newState()
			-- before the fix: confirmed at once, the first report carried the fresh share -> one drift
			t.expect(TraceLogic.drifted(server, TraceLogic.progress(fresh))).toBe(true)
			-- now: held only once the server's melt for this entry arrived; until then nothing is sent
			t.expect(BeamLogic.reservation(true, false, false, 0.02, 5)).toBe("wait")
			local _, _, sends = BeamLogic.frame(false, false, false)
			t.expect(sends).toBe(false)
			-- the player presses during the round trip: those samples melt locally and wait in the queue
			local early = pass(fresh, LINE.length / 2, LINE.length / 2 + 0.3)
			t.expect(#early > 0).toBe(true)
			-- the traceSync arrives: BeamController.adopt restores the server's melt and melts the queue on top
			local adopted = newState()
			TraceLogic.restore(adopted, TraceLogic.syncPayload(server, { seq = 3 }))
			t.expect(TraceLogic.drifted(server, TraceLogic.progress(adopted))).toBe(false)
			for i = 1, #early - 2, 3 do
				TraceLogic.sample(adopted, early[i], early[i + 1], early[i + 2])
			end
			t.expect(BeamLogic.reservation(true, true, false, 0.12, 5)).toBe("held")
			-- the first report: the queued samples and the share after them; the server agrees
			TraceLogic.replay(server, early, math.huge)
			t.expect(TraceLogic.progress(server) > share).toBe(true)
			t.expect(TraceLogic.drifted(server, TraceLogic.progress(adopted))).toBe(false)
			-- the rest of the line: no drift, and both finish together
			TraceLogic.replay(server, pass(adopted, LINE.length / 2 + 0.3, LINE.length), math.huge)
			t.expect(TraceLogic.complete(adopted)).toBe(true)
			t.expect(TraceLogic.complete(server)).toBe(true)
			t.expect(TraceLogic.drifted(server, TraceLogic.progress(adopted))).toBe(false)
			-- forged or stale shares still re-sync: off by more than SYNC_GAP either way, or finished early
			local half = newState()
			TraceLogic.replay(half, pass(newState(), 0, LINE.length / 2), math.huge)
			local p = TraceLogic.progress(half)
			t.expect(TraceLogic.drifted(half, p + Trace.SYNC_GAP / 2)).toBe(false)
			t.expect(TraceLogic.drifted(half, p + 0.05)).toBe(true)
			t.expect(TraceLogic.drifted(half, p - 0.02)).toBe(true)
			t.expect(TraceLogic.drifted(half, 1)).toBe(true)
			-- the reservation's other states
			t.expect(BeamLogic.reservation(false, true, false, 0.1, 5)).toBe("wait") -- ReservedBy not here yet
			t.expect(BeamLogic.reservation(true, true, true, 30, 5)).toBe("held")
			t.expect(BeamLogic.reservation(false, true, true, 1, 5)).toBe("drop") -- lost (timed out, taken)
			-- The overheat notice finishes flashing even if ReservedBy is
			-- already cleared, still ours, or reassigned on the next frame.
			t.expect(BeamLogic.reservation(false, true, true, 6, 5, true)).toBe("wait")
			t.expect(BeamLogic.reservation(true, true, true, 6, 5, true)).toBe("wait")
			t.expect(BeamLogic.reservation(false, true, false, 6, 5, true)).toBe("wait")
			t.expect(BeamLogic.reservation(false, true, false, 6, 5, false)).toBe("drop")
			t.expect(BeamLogic.reservation(true, false, false, 5.1, 5)).toBe("drop") -- no server melt in time
			t.expect(BeamLogic.reservation(false, false, false, 5.1, 5)).toBe("drop") -- refused, no reason seen
		end
	)

	t.test("round 6 S6: the frame that bursts a layer is not an off-line melt; the new layer melts nothing", function()
		-- Studio round 5: the BeamQA probe counted one `offLineMelt` frame at a layer burst while the new
		-- layer stayed at 0. The frame that closes a layer's last line moves the melt on to the next layer
		-- in that frame; the probe tested the beam point against the new layer's lines only.
		local ABOVE = seamOf({ Vector2.new(-1.5, 1.2), Vector2.new(1.5, 1.2) }) -- layer 2, clear of LINE's end
		local v = 2 * Trace.SPOT / NEED -- the honest pace (every frame moves less than Trace.STEP)
		t.expect(v * FRAME < Trace.STEP).toBe(true)
		-- frames along LINE to its end, then held there until `hold` frames after the burst; per frame
		-- BeamController's order: the layer when the frame began, the samples, then the probe on the point
		local function run(hold: number): (number, number, number, any)
			local melt = TraceLogic.state({ { LINE }, { ABOVE } }, Vector2.one, NEED, 0.06)
			local s = BeamLogic.stroke()
			local flat: { number } = {}
			local at, last = 0, nil :: Vector2?
			local oldCount, newCount, burstAt, frame = 0, 0, 0, 0
			local after = 0 -- frames held after the burst
			while after < hold do
				frame += 1
				local p = TraceLogic.pointAt(LINE, at)
				local layer0 = melt.layer
				melt.melting, melt.melted = false, 0
				feed(melt, flat, BeamLogic.strokeFrame(s, p, false, nil, FRAME, true))
				local still = last ~= nil
					and math.sqrt(
							((p.X - (last :: Vector2).X) * melt.sx) ^ 2 + ((p.Y - (last :: Vector2).Y) * melt.sy) ^ 2
						)
						< Trace.STEP
				-- round 5 probe: the current layer's lines only
				if melt.melting and still and not TraceLogic.onLine(melt, p.X, p.Y) then
					oldCount += 1
				end
				if BeamLogic.offLineMelt(melt, layer0, last, p, melt.melting) then
					newCount += 1
				end
				if melt.layer ~= layer0 then
					burstAt = frame
				end
				if burstAt > 0 then
					after += 1
					-- the new layer: nothing melted there, in the burst frame or while held after it
					for _, l in melt.layers[2] do
						for _, x in l.melt do
							t.expect(x).toBe(0)
						end
					end
				end
				last = p
				at = math.min(LINE.length, at + v * FRAME)
				t.expect(frame < 4000).toBe(true)
				if frame >= 4000 then
					break
				end
			end
			return oldCount, newCount, burstAt, melt
		end
		-- held still at the line's end: the line finishes under the beam and the layer bursts
		local oldA, newA, burstA, meltA = run(90)
		print(`[S6] end held: burst at frame {burstA}, old probe {oldA}, new probe {newA}`)
		t.expect(burstA > 0).toBe(true)
		t.expect(meltA.layer).toBe(2)
		t.expect(oldA).toBe(1) -- the Studio count: the burst frame
		t.expect(newA).toBe(0)
		-- the probe still flags a real off-line melt: held still beside every line while melting
		local melt = TraceLogic.state({ { LINE }, { ABOVE } }, Vector2.one, NEED, 0.06)
		local beside = Vector2.new(0, 0.6)
		-- a beam on the line the frame before is leaving it (a warm line it leaves may close there, round 4)
		local edge = Vector2.new(1.5, 0.05)
		t.expect(TraceLogic.onLine(melt, edge.X, edge.Y)).toBe(true)
		t.expect(TraceLogic.onLine(melt, edge.X, edge.Y + 0.02)).toBe(false)
		t.expect(BeamLogic.offLineMelt(melt, 1, edge, edge + Vector2.new(0, 0.02), true)).toBe(false)
		-- the layer when the frame began counts, as does the current one
		t.expect(TraceLogic.onLine(melt, 0, 1.2)).toBe(false)
		t.expect(TraceLogic.onLine(melt, 0, 1.2, 2)).toBe(true)
		t.expect(BeamLogic.offLineMelt(melt, 2, Vector2.new(0, 1.2), Vector2.new(0.01, 1.2), true)).toBe(false)
		t.expect(BeamLogic.offLineMelt(melt, 1, beside, beside + Vector2.new(0.01, 0), true)).toBe(true)
		t.expect(BeamLogic.offLineMelt(melt, 1, beside, beside, false)).toBe(false) -- nothing melted
		t.expect(BeamLogic.offLineMelt(melt, 1, nil, beside, true)).toBe(false) -- no frame before
		t.expect(BeamLogic.offLineMelt(melt, 1, beside, beside + Vector2.new(0.1, 0), true)).toBe(false) -- moving
	end)
	t.test(
		"rev 121: one beam look on and off the lines (only the mode changes it); no white piece; the ember only while melting",
		function()
			-- round 7 S8 (TRC-02 final Studio gate) drew a full beam over an open spot and a faint hairline
			-- guide anywhere else; the owner (2026-12-05 night): "why is the beam so small when it is not on
			-- a crack? It must always be the same except when I change the mode". One style per power mode.
			local normal = BeamLogic.style("normal")
			t.expect(BeamLogic.style(nil)).toBe(normal)
			t.expect(BeamLogic.style("bogus")).toBe(normal)
			t.expect(normal.width0).toBe(0.25) -- HTR-01: the nozzle 0.25 x the tier's width
			local low, over = BeamLogic.style("low"), BeamLogic.style("overdrive")
			t.expect(low.width0 < normal.width0 and normal.width0 < over.width0).toBe(true)
			t.expect(low.width1 < normal.width1 and normal.width1 < over.width1).toBe(true)
			local widest = BeamLogic.source(nil).width + BeamLogic.WIDTH_STEP * 11 -- Divine Sun x1.66
			for _, mode in { "low", "normal", "overdrive" } do
				local s = BeamLogic.style(mode)
				t.expect(math.abs(s.width0 - BeamLogic.BEAM.width0 * BeamLogic.MODE_WIDTH[mode]) < 1e-9).toBe(true)
				t.expect(s.t0 == normal.t0 and s.t1 == normal.t1 and s.emission == normal.emission).toBe(true)
				-- no white piece at the aim point (S8: the rejected end was 0.45 studs at heater width 1,
				-- 0.15 clear, additive): the end is narrower than the nozzle, even at the widest heater in
				-- Overdrive narrower than that, partly clear and not fully additive
				t.expect(s.width1 <= s.width0).toBe(true)
				t.expect(s.width1 * widest < 0.45).toBe(true)
				t.expect(s.t1 >= 0.35 and s.emission < 1).toBe(true)
				-- and not the old guide (a 0.015 hairline end, 0.95 clear): the beam keeps its width to the end
				t.expect(s.width1 >= 0.1 and s.t1 <= 0.5).toBe(true)
			end
			-- one layer: LINE and ABOVE (y 1.2); LINE traced at the honest pace and let go at its end: closed
			local ABOVE = seamOf({ Vector2.new(-1.5, 1.2), Vector2.new(1.5, 1.2) })
			local melt = TraceLogic.state({ { LINE, ABOVE } }, Vector2.one, NEED, 0.06)
			local s = BeamLogic.stroke()
			local flat: { number } = {}
			local v = 2 * Trace.SPOT / NEED
			local at = 0
			while at < LINE.length do
				feed(melt, flat, BeamLogic.strokeFrame(s, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true))
				at = math.min(LINE.length, at + v * FRAME)
			end
			feed(melt, flat, BeamLogic.strokeFrame(s, nil, true, TraceLogic.pointAt(LINE, LINE.length), FRAME, true))
			t.expect(melt.layers[1][1].open).toBe(0)
			t.expect(melt.layers[1][2].open > 0).toBe(true)
			-- per frame as BeamController.step: the samples, then the ember (held, BeamLogic.holdEmber) and
			-- the dwell bar; the beam's style is the mode's whatever the hit
			local hold = BeamLogic.emberHold()
			local clock = 0
			local seen = { hot = 0, warm = 0, aim = 0 }
			local function frames(p: Vector2, n: number): (string, string)
				local ember, look = "off", "off"
				for _ = 1, n do
					clock += FRAME
					melt.melting, melt.melted, melt.warming = false, 0, false
					feed(melt, flat, BeamLogic.strokeFrame(s, p, false, nil, FRAME, true))
					local share = if melt.melting or melt.warming then TraceLogic.spotShare(melt) else nil
					local live, liveBar = BeamLogic.ember(melt.melting, melt.warming, melt.hit, share)
					local bar
					ember, bar = BeamLogic.holdEmber(hold, live, liveBar, clock)
					look = BeamLogic.look(melt, p, melt.melting, melt.warming)
					if live ~= "off" then
						t.expect(melt.melting or melt.warming).toBe(true)
						t.expect(look).toBe("hot")
						seen[live] += 1
					end
					if ember == "off" then
						t.expect(bar).toBe(-1)
					end
					if look == "aim" then
						seen.aim += 1
					end
					t.expect(melt.melting and melt.hit == 1).toBe(false) -- the closed line never melts
				end
				return ember, look
			end
			-- held on the closed line (the gate's D5) and on bare ice: no ember, no dwell bar
			local onClosed = TraceLogic.pointAt(LINE, 1.0)
			t.expect(TraceLogic.onClosed(melt, onClosed.X, onClosed.Y)).toBe(true)
			t.expect((frames(onClosed, 90))).toBe("off")
			local bare = Vector2.new(0, 0.6)
			t.expect(TraceLogic.onLine(melt, bare.X, bare.Y)).toBe(false)
			t.expect((frames(bare, 30))).toBe("off")
			t.expect(BeamLogic.look(melt, nil, false, false)).toBe("off") -- not drawn
			-- held still on the open line: the ember faint while it warms up, then hot while the spot melts;
			-- once the spot under the beam is open nothing melts there and the ember goes out after the hold
			local spot = TraceLogic.pointAt(ABOVE, 1.4)
			local ember, look = frames(spot, 240)
			print(
				string.format(
					"[rev 121] closed line 90 + bare ice 30 frames, open spot 240 frames: ember warm %d, hot %d; frames off the open spot %d (same beam)",
					seen.warm,
					seen.hot,
					seen.aim
				)
			)
			t.expect(seen.warm > 0 and seen.hot > 0).toBe(true)
			t.expect(ember).toBe("off")
			t.expect(look).toBe("aim")
			t.expect(TraceLogic.onClosed(melt, spot.X, spot.Y)).toBe(true)
			t.expect(melt.layers[1][2].open > 0).toBe(true) -- the line itself is still open elsewhere
			-- BeamLogic.ember on its own: never without a melt or warm-up, never without a line under the beam
			t.expect((BeamLogic.ember(false, false, 1, 0.5))).toBe("off")
			t.expect((BeamLogic.ember(true, false, 0, nil))).toBe("off")
			t.expect(select(2, BeamLogic.ember(true, false, 1, 1))).toBe(-1) -- the spot open: no bar
			t.expect(select(2, BeamLogic.ember(false, true, 1, 0.33))).toBe(0.34)
			t.expect(select(2, BeamLogic.ember(true, false, 1, 0.995))).toBe(0.98)
			t.expect(select(2, BeamLogic.ember(false, true, 1, TraceLogic.OPEN_MAX))).toBe(0.98)
		end
	)

	t.test("rev 121: a held beam that melts on some frames and not on the next does not blink", function()
		-- the owner (2026-12-05 night): "the laser blinks while I hold the mouse". An instant layer (its
		-- dwell under Trace.INSTANT_SECONDS: every touched spot closes at once) traced at 3 units/s by a
		-- mouse that reports a move on two frames of three (a 40 Hz mouse under a 60 fps screen): on the
		-- frames without a move the spot under the beam is already open, so nothing melts there.
		local melt = TraceLogic.state({ { LINE } }, Vector2.one, 0.03, 0.06)
		-- review 2026-12-08 low 5: a state without a tool has no instant layer; weak ice gives it one
		local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
		TraceLogic.setTool(melt, OverheatLogic.tool({ ratio = OverheatLogic.INSTANT_FROM }), 1)
		t.expect(TraceLogic.instant(melt)).toBe(true)
		local s = BeamLogic.stroke()
		local flat: { number } = {}
		local hold, tint = BeamLogic.emberHold(), BeamLogic.tintHold()
		local clock, at, frame = 0, 0.2, 0
		local rawFlips, heldFlips, lookFlips = 0, 0, 0
		local lastRaw: string?, lastHeld: string?, lastLook: string? = nil, nil, nil
		local styles: { [any]: boolean } = {}
		local nStyles = 0
		local lit = false -- the held ember came on
		while at < LINE.length - 0.2 do
			frame += 1
			clock += FRAME
			if frame % 3 ~= 0 then
				at += 3 * FRAME * 1.5 -- the mouse's move covers the frame it skipped
			end
			local p = TraceLogic.pointAt(LINE, at)
			melt.melting, melt.melted, melt.warming = false, 0, false
			feed(melt, flat, BeamLogic.strokeFrame(s, p, false, nil, FRAME, true))
			local live = BeamLogic.ember(melt.melting, melt.warming, melt.hit, nil)
			local held = BeamLogic.holdEmber(hold, live, -1, clock)
			local look = BeamLogic.look(melt, p, melt.melting, melt.warming)
			local style = BeamLogic.style("normal") -- BeamController.showBeam: the mode's style, not the hit's
			if not styles[style] then
				styles[style] = true
				nStyles += 1
			end
			if lastRaw and live ~= lastRaw then
				rawFlips += 1
			end
			if lastLook and look ~= lastLook then
				lookFlips += 1
			end
			if lit and held ~= lastHeld and (held == "off" or lastHeld == "off") then
				heldFlips += 1
			end
			lit = lit or held ~= "off"
			lastRaw, lastHeld, lastLook = live, held, look
			-- a sweep's cost flag on every other frame (the meter counts only frames that move): one tint
			-- from the first costly frame on
			local shown = BeamLogic.holdTint(tint, if frame % 2 == 0 then 1 else 0, clock)
			t.expect(shown).toBe(if frame >= 2 then 1 else 0)
		end
		print(
			string.format(
				"[rev 121 blink] %d frames: raw ember flips %d, hit flips %d; held ember on/off flips %d, beam styles %d",
				frame,
				rawFlips,
				lookFlips,
				heldFlips,
				nStyles
			)
		)
		t.expect(rawFlips > 10).toBe(true) -- the hazard is real: the melt flips frame by frame
		t.expect(lit).toBe(true)
		t.expect(heldFlips).toBe(0) -- the ember, its light and sparks stay on through the trace
		t.expect(nStyles).toBe(1) -- and the beam keeps one look
		-- the hold ends: off EMBER_HOLD after the last live frame, the tint TINT_HOLD after the last cost
		t.expect((BeamLogic.holdEmber(hold, "off", -1, clock + BeamLogic.EMBER_HOLD + FRAME))).toBe("off")
		t.expect(BeamLogic.holdTint(tint, 0, clock + BeamLogic.TINT_HOLD * 0.5)).toBe(1)
		t.expect(BeamLogic.holdTint(tint, 0, clock + BeamLogic.TINT_HOLD + FRAME)).toBe(0)
		-- a slip's 0.5 gives way to a cost's 1 at once; the 1 holds over a later 0.5
		local h = BeamLogic.tintHold()
		t.expect(BeamLogic.holdTint(h, 0.5, 0)).toBe(0.5)
		t.expect(BeamLogic.holdTint(h, 1, 0.02)).toBe(1)
		t.expect(BeamLogic.holdTint(h, 0.5, 0.05)).toBe(1)
		t.expect(BeamLogic.holdTint(h, 0.5, 0.02 + BeamLogic.TINT_HOLD + 0.01)).toBe(0.5)
		-- the ember: a live frame takes over at once and moves (fresh); a held frame keeps its spot
		local e = BeamLogic.emberHold()
		t.expect(select(3, BeamLogic.holdEmber(e, "warm", 0.5, 0))).toBe(true)
		local st, bar, fresh = BeamLogic.holdEmber(e, "off", -1, 0.1)
		t.expect(st == "warm" and bar == 0.5 and fresh == false).toBe(true)
		t.expect((BeamLogic.holdEmber(e, "off", -1, 0.1 + BeamLogic.EMBER_HOLD))).toBe("off")
	end)

	-- Codex audit 2026-12-05c #1 (P2): BeamController sends one contact per report (BeamLogic.take), and
	-- the contact follows the camera (updateContact: px per unit). While the focus camera blends
	-- (CAM_BLEND 0.4 s) every frame had its own contact, so the queue held one group per sample; the
	-- due flush sent one group, and Exit at most EXIT_REPORTS (2): the rest of a closing stroke was lost
	-- on the server. The client below is BeamController's step, flush and finalFlush on BeamLogic's queue
	-- (view contact rounded as updateContact does); the server replays each report as Ice.onUpdate does
	-- (contact clamped to its bound, a 15/s burst-20 rate limit: an over-limit report is dropped).
	t.test("audit 05c #1: Exit while the camera settles sends every queued sample; the server melt matches", function()
		local THICK = 0.08
		local bound = TraceLogic.serverContact(THICK)
		local v = 2 * Trace.SPOT / NEED
		local BLEND = 24 -- frames of the camera blend (0.4 s at 60 fps): px per unit 40 -> 64
		local function viewContact(frame: number): number
			local a = math.clamp(frame / BLEND, 0, 1)
			local ppu = 40 + 24 * a * a * (3 - 2 * a)
			local c = math.min(TraceLogic.contact(THICK, ppu), bound)
			return math.floor(c * 1e4 + 0.5) / 1e4
		end
		-- one focus traced along LINE from frame 1, Exit after `exitAt` frames (the beam still held there)
		local function run(exitAt: number): (number, number, number, any, any)
			local q: any = { outbox = {}, outContact = {}, outLayer = {} }
			local client = TraceLogic.state({ { LINE } }, Vector2.one, NEED, viewContact(0))
			local server = TraceLogic.state({ { LINE } }, Vector2.one, NEED, bound)
			local s = BeamLogic.stroke()
			local tokens, bucketAt, dropped, reports = 20, 0, 0, 0
			local now, lastSend, view = 0, -1, viewContact(0)
			local function send()
				local flat, c = BeamLogic.take(q, view, client.layer)
				reports += 1
				tokens = math.min(20, tokens + (now - bucketAt) * 15)
				bucketAt = now
				if tokens < 1 then
					dropped += 1 -- Guard: rate-dropped, its samples never reach the melt
				else
					tokens -= 1
					server.contact = math.min(c, bound)
					TraceLogic.replay(server, flat, math.huge)
				end
				lastSend = now
			end
			local function emit(flat: { number })
				for i = 1, #flat - 2, 3 do
					local c = BeamLogic.queueContact(q, view, bound)
					BeamLogic.queue(q, flat[i], flat[i + 1], flat[i + 2], c, client.layer)
					client.contact = c
					TraceLogic.sample(client, flat[i], flat[i + 1], flat[i + 2])
				end
			end
			local at = 0
			for frame = 1, exitAt do
				now = frame * FRAME
				view = viewContact(frame)
				at = math.min(LINE.length - 0.04, at + v * FRAME)
				emit(BeamLogic.strokeFrame(s, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true))
				if #q.outbox > 0 then
					BeamLogic.drain(q, now - lastSend >= 0.1 - 1e-9, send)
				end
			end
			-- Exit between two frames, half a frame later: the stroke ends where the beam points, then the queue
			now += FRAME / 2
			emit(BeamLogic.endStroke(s, TraceLogic.pointAt(LINE, at), FRAME / 2, true))
			BeamLogic.exitDrain(q, send)
			return #q.outbox // 3, dropped, reports, client, server
		end
		local worst, worstAt, drops, last = 0, 0, 0, 0
		for exitAt = 2, 60 do
			local left, dropped, reports, client, server = run(exitAt)
			if left > worst then
				worst, worstAt = left, exitAt
			end
			drops += dropped
			last = reports
			if left == 0 and dropped == 0 then
				-- everything the client melted reached the server, with the same contacts: the same melt
				local a, b = client.layers[1][1].melt, server.layers[1][1].melt
				local same = #a == #b
				for j = 1, #a do
					same = same and math.abs(a[j] - b[j]) < 1e-9
				end
				t.expect(`exit at {exitAt}: {same}`).toBe(`exit at {exitAt}: true`)
				t.expect(TraceLogic.drifted(server, TraceLogic.progress(client))).toBe(false)
			end
		end
		print(
			string.format(
				"[05c #1] exits at frames 2-60 of a stroke over a 24-frame camera blend: most samples left %d (exit at %d), rate drops %d, reports in the 1 s run %d",
				worst,
				worstAt,
				drops,
				last
			)
		)
		t.expect(worst).toBe(0)
		t.expect(drops).toBe(0)
		-- a report never mixes contacts, never exceeds MAX_REPORT, and an empty queue takes the view's
		local q: any = { outbox = {}, outContact = {}, outLayer = {} }
		BeamLogic.queue(q, 0.1, 0, Trace.START, 0.2, 1)
		BeamLogic.queue(q, 0.2, 0, 0.02, 0.2, 1)
		BeamLogic.queue(q, 0.3, 0, 0.02, 0.25, 1)
		local flat, c = BeamLogic.take(q, 0.3, 1)
		t.expect(#flat == 6 and c == 0.2).toBe(true)
		local flat2, c2 = BeamLogic.take(q, 0.3, 1)
		t.expect(#flat2 == 3 and c2 == 0.25 and #q.outbox == 0).toBe(true)
		local none, c3, l3 = BeamLogic.take(q, 0.3, 2)
		t.expect(#none == 0 and c3 == 0.3 and l3 == 2).toBe(true)
	end)

	-- Codex audit 2026-12-05c #2 (P2): the release handlers kept the point and not the time, so the
	-- closing sample took the whole next frame (and on Exit the whole time since the last frame), also the
	-- part after the lift. A 200 ms hitch with the finger lifted 10 ms into it charged 200 ms of beam time
	-- at the release point. The server's bank caps a report by elapsed time, which cannot tell when the
	-- contact ended, so the client must not claim it.
	t.test(
		"audit 05c #2: the closing stroke counts beam time only up to the lift; a cancelled touch adds none",
		function()
			local stepAt, liftAt, nextFrame = 10.0, 10.01, 10.2
			local since = 0 -- TraceBegin long ago
			local rp = TraceLogic.pointAt(LINE, LINE.length - 0.04)
			-- the frame path (BeamController.step): the frame's melt time, the release's own time
			local tdt = BeamLogic.traceDt(nextFrame - stepAt, nextFrame - since)
			t.expect(math.abs(tdt - 0.2) < 1e-9).toBe(true)
			local s = passToEnd()
			local rdt = BeamLogic.releaseDt(liftAt, stepAt, since, tdt)
			local out = BeamLogic.strokeFrame(s, nil, true, rp, tdt, true, rdt)
			t.expect(#out).toBe(6)
			t.expect(out[6]).toBe(Trace.LIFT)
			print(
				string.format("[05c #2] frame path: closing sample %.3f s (lift 0.010 s into a 0.200 s frame)", out[3])
			)
			t.expect(math.abs(out[3] - 0.01) < 1e-6).toBe(true)
			-- the Exit path (BeamController.finalFlush): let go 10 ms after the last frame, Exit 190 ms later
			local s2 = passToEnd()
			local exitDt = BeamLogic.traceDt(nextFrame - stepAt, nextFrame - since)
			local tail = BeamLogic.endStroke(s2, rp, BeamLogic.releaseDt(liftAt, stepAt, since, exitDt), true)
			t.expect(math.abs(tail[3] - 0.01) < 1e-6).toBe(true)
			-- still held at Exit: the beam was on the whole time, so all of it counts
			local held = BeamLogic.release(Vector2.new(100, 100), nextFrame)
			t.expect(held ~= nil).toBe(true)
			t.expect(math.abs(BeamLogic.releaseDt((held :: any).at, stepAt, since, exitDt) - 0.2) < 1e-9).toBe(true)
			-- never time from before TraceBegin's grace, never more than the frame, never negative
			t.expect(BeamLogic.releaseDt(0.03, 0, 0, 0.05)).toBe(0)
			t.expect(BeamLogic.releaseDt(10.5, 10, 0, 0.2)).toBe(0.2)
			t.expect(BeamLogic.releaseDt(9.9, 10, 0, 0.2)).toBe(0)
			-- a cancelled touch keeps no release point: the next frame lifts the stroke with no time
			t.expect(BeamLogic.release(Vector2.new(100, 100), liftAt, true)).toBe(nil)
			local s3 = passToEnd()
			local lifted = BeamLogic.strokeFrame(s3, nil, false, nil, tdt, true)
			t.expect(#lifted == 3 and lifted[3] == Trace.LIFT).toBe(true)
			t.expect(s3.landing and s3.pendingDt == 0).toBe(true)
			-- the server still decides: a forged closing sample over the bank is scaled down to it
			local server = TraceLogic.state({ { LINE } }, Vector2.one, NEED, 0.06)
			local used, scaled = TraceLogic.replay(server, { rp.X, rp.Y, Trace.START, rp.X, rp.Y, 0.2 }, 0.01)
			t.expect(scaled and used <= 0.01 + 1e-9).toBe(true)
		end
	)

	-- Codex audit 2026-12-05c #4 (P3): BeamController took any traceSync for its block id and counted the
	-- reservation synced (round 6 S5). With latency, a re-sync the server sent during the previous visit
	-- can arrive after the player re-entered the same block: the client restored that old melt (an earlier
	-- layer) and reported on it; the server refused the samples ("layer") and the client rolled back.
	-- Every TraceBegin now carries an entry number; the server echoes it on each traceSync of that
	-- reservation (Ice.sendSync), and a focus takes only its own entry's.
	t.test("audit 05c #4: a re-entry ignores the previous visit's traceSync and waits for its own", function()
		local ABOVE = seamOf({ Vector2.new(-1.5, 1.2), Vector2.new(1.5, 1.2) })
		local function newState(): any
			return TraceLogic.state({ { LINE }, { ABOVE } }, Vector2.one, NEED, 0.06)
		end
		local v = 2 * Trace.SPOT / NEED
		local function pass(melt: any, a: number, b: number): { number }
			local s = BeamLogic.stroke()
			local flat: { number } = {}
			local at = a
			while true do
				feed(melt, flat, BeamLogic.strokeFrame(s, TraceLogic.pointAt(LINE, at), false, nil, FRAME, true))
				if at >= b then
					break
				end
				at = math.min(b, at + v * FRAME)
			end
			feed(melt, flat, BeamLogic.endStroke(s, TraceLogic.pointAt(LINE, b), FRAME, true))
			return flat
		end
		-- visit 1 (entry 1): half of layer 1; the server re-syncs then (a drift), the sync still in flight
		local server = newState()
		local client1 = newState()
		TraceLogic.replay(server, pass(client1, 0, LINE.length / 2), math.huge)
		local stale = TraceLogic.syncPayload(server, { blockId = "b1", seq = 4, entry = 1 })
		-- the rest of the line: layer 1 closes on the server, which moves on to layer 2; then Exit
		TraceLogic.replay(server, pass(client1, LINE.length / 2, LINE.length), math.huge)
		t.expect(server.layer).toBe(2)
		-- re-entry within the reservation (entry 2): the server's begin sync carries entry 2
		local fresh = TraceLogic.syncPayload(server, { blockId = "b1", seq = 9, entry = 2 })
		-- the old sync arrives first
		local took = BeamLogic.syncFor(stale, "b1", 2)
		local before = newState()
		TraceLogic.restore(before, stale)
		-- before the fix it was taken: the client went back to layer 1, and its first report there is refused
		print(
			string.format(
				"[05c #4] stale sync layer %d, server layer %d, taken %s",
				before.layer,
				server.layer,
				tostring(took)
			)
		)
		t.expect(before.layer ~= server.layer).toBe(true) -- what taking it would do (Ice.onUpdate: "layer")
		t.expect(took).toBe(false)
		-- nothing goes out until this entry's own sync arrives
		t.expect(BeamLogic.reservation(true, false, false, 0.2, 5)).toBe("wait")
		t.expect(BeamLogic.syncFor(fresh, "b1", 2)).toBe(true)
		local adopted = newState()
		TraceLogic.restore(adopted, fresh)
		t.expect(adopted.layer).toBe(server.layer)
		t.expect(TraceLogic.drifted(server, TraceLogic.progress(adopted))).toBe(false)
		-- other blocks, malformed payloads and a later entry's sync are never taken; a server without entry
		-- numbers (none in the payload) is taken as before
		t.expect(BeamLogic.syncFor(fresh, "b2", 2)).toBe(false)
		t.expect(BeamLogic.syncFor(nil, "b1", 2)).toBe(false)
		t.expect(BeamLogic.syncFor({ blockId = "b1", entry = 3 }, "b1", 2)).toBe(false)
		t.expect(BeamLogic.syncFor({ blockId = "b1", entry = "2" }, "b1", 2)).toBe(false)
		t.expect(BeamLogic.syncFor({ blockId = "b1" }, "b1", 2)).toBe(true)
	end)

	-- Spec rev 160 (fix/thaw-face-desync, owner 2026-12-09: "all cracks were melted, but the ice did not
	-- thaw", "it threw me out after 2 seconds"): a TraceBegin refused for a quiet reason (`face`) told the
	-- client nothing, so its focus melted locally until CONFIRM_WAIT (5 s) and dropped. The server now
	-- sends quiet refusals of TraceBegin too (Guard.tellQuiet, `quiet = true`: no toast, no sound), naming
	-- the block and the entry it refused; the focus they match ends at once.
	t.test("rev 160: a refused TraceBegin ends its own unconfirmed focus at once, never another", function()
		local face = { remote = "TraceBegin", reason = "face", quiet = true, blockId = "b1", entry = 4 }
		t.expect(BeamLogic.refusalFor(face, "b1", 4)).toBe(true)
		-- an earlier visit's refusal, another block's, or another remote's never ends this focus
		t.expect(BeamLogic.refusalFor(face, "b1", 5)).toBe(false)
		t.expect(BeamLogic.refusalFor(face, "b2", 4)).toBe(false)
		t.expect(BeamLogic.refusalFor({ remote = "TraceUpdate", reason = "face", blockId = "b1" }, "b1", 4)).toBe(false)
		-- a loud refusal naming no entry (a handler error) still ends it, as before; a quiet one naming no
		-- entry (a rate window's sum of drops) is no one call's refusal and ends nothing, while the drop
		-- of this very call (the window's first, with the call's echo) does
		t.expect(BeamLogic.refusalFor({ remote = "TraceBegin", reason = "error", blockId = "b1" }, "b1", 4)).toBe(true)
		t.expect(BeamLogic.refusalFor({ remote = "TraceBegin", reason = "error" }, "b1", 4)).toBe(true)
		t.expect(BeamLogic.refusalFor({ remote = "TraceBegin", reason = "rate", quiet = true }, "b1", 4)).toBe(false)
		local drop = { remote = "TraceBegin", reason = "rate", quiet = true, blockId = "b1", entry = 4 }
		t.expect(BeamLogic.refusalFor(drop, "b1", 4)).toBe(true)
		t.expect(BeamLogic.refusalFor(nil, "b1", 4)).toBe(false)
		t.expect(BeamLogic.refusalFor("face", "b1", 4)).toBe(false)
		-- what the player saw before: the unconfirmed focus held until the confirmation timeout
		t.expect(BeamLogic.reservation(false, false, false, 4.9, 5)).toBe("wait")
		t.expect(BeamLogic.reservation(false, false, false, 5.1, 5)).toBe("drop")
	end)
end
