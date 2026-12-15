--!nocheck
-- Offline geometry oracle. Run from the repo root with Lune. No client entry point is run.
-- Extract the actual BeamController projection and part construction so a change to
-- either code path is observable. Parts are property bags, never engine instances.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local env = require("../../../tools/sim/lune_env")
local Shared = env.services.ReplicatedStorage.Shared
local Beam = env.require(Shared.Logic.BeamLogic)
local Trace = env.require(Shared.Logic.TraceLogic)
local Ice = env.require(Shared.Logic.IceLogic)
local Frame = env.require(Shared.Logic.FocusFrame)
local Guide = env.require(Shared.Logic.GuideLogic)
local biomes = env.require(Shared.Config.Biomes).list
local classes = env.require(Shared.Config.IceClasses).list
local rarities = env.require(Shared.Config.Rarities).list
local V, C = roblox.Vector3, roblox.CFrame
local controller = fs.readFile("src/client/Controllers/BeamController.luau"):gsub("\r", "")
local glaze = fs.readFile("src/client/Effects/ThawGlaze.luau")
local function section(head, tail)
	local a = assert(controller:find(head, 1, true), head)
	local b = assert(controller:find(tail, a + #head, true), tail)
	return controller:sub(a, b - 1)
end
local function fn(head)
	return section(head, "\nend") .. "\nend\n"
end
local Stroke = env.require(Shared.Logic.ThawStroke)
local glazeStart = assert(glaze:find("local ThawGlaze = {}", 1, true), "missing ThawGlaze")
local Glaze = luau.load(glaze:sub(glazeStart), {
	debugName = "ThawGlaze",
	environment = { Stroke = Stroke, Enum = roblox.Enum, Color3 = roblox.Color3, Vector3 = V },
})()
local source = table.concat({
	"local focus, BeamController = nil, {}\n",
	fn("local function toWorld("),
	fn("local function linePoint("),
	fn("local function segFrame("),
	fn("local function paintLine("),
	fn("function BeamController.seamStart("),
	[[
 local function draw(f)
  local m, fx = f.melt, f.fx
  local function fxPart() return {} end
  local model=nil
 ]],
	section("local n, u = f.face.n, f.face.u\n\t-- every piece", "fx.cam, fx.viewH"),
	"local lines = BeamLogic.layerLines(m)\n local previousLines = nil\n",
	section("for k, l in lines do\n\t\tlocal lfx: LineFx", "\n\t\t-- A single press breaks"),
	[[
  end
 end
 return function(f) focus=f; draw(f) end, BeamController.seamStart, paintLine
 ]],
})
local input = { now = 10, touch = {} }
local draw, seamStart, paintLine = luau.load(source, {
	debugName = "BeamController geometry",
	environment = {
		os = {
			clock = function()
				return input.now
			end,
		},
		touch = input.touch,
		heating = false,
		BeamLogic = Beam,
		FocusFrame = Frame,
		SeamGeom = env.require(Shared.Logic.SeamGeom),
		ThawGlaze = Glaze,
		ThawStroke = Stroke,
		ThawFeel = env.require(Shared.Logic.ThawFeel),
		TraceLogic = Trace,
		Trace = env.require(Shared.Config.Trace),
		SettingsController = {
			shown = function()
				return false
			end,
		},
		GuiService = { ReducedMotionEnabled = false },
		SideCracks = env.require(Shared.Logic.SideCracks),
		Enum = roblox.Enum,
		Vector2 = roblox.Vector2,
		Vector3 = V,
		CFrame = C,
	},
})()
local counts = { layers = 0, lines = 0, closed = 0, points = 0, isolated = 0, held = 0, branches = 0 }
-- Exercise the client UI transforms with an orthographic test camera and
-- a non-zero safe-area delta. This checks coordinates, not font rendering.
local ui = fs.readFile("src/client/Controllers/FtueController.luau"):gsub("\r", "")
local function uiPart(head, tail)
	local a = assert(ui:find(head, 1, true), head)
	local b = assert(ui:find(tail, a + #head, true), tail)
	return ui:sub(a, b - 1)
end
local Vec = roblox.Vector2
local viewOrigin, guiOrigin = Vec.new(23, 4), Vec.new(33, 43)
local projectHand = luau.load(
	table.concat({
		[[return function(target,cam,touch,started,n)
 local pad,tapPoint,panelOpen,shatter,guiding,reached,d,focused=false,nil,false,false,true,true,0,1
 local FtueController={NEAR=10,GUIDE_KEY="ftue"}
 local GuideController={activeKey=function() return nil end,hasArrows=function() return false end}
 local chip,TEXT,SECOND={},{trace="trace"},{trace="trace"}
 local timer,praiseText=nil,nil
 local hand,ring,dot,link,finger={},{},{},{},{}
 ]],
		uiPart("local retry = started", "-- a catch chip"),
		uiPart("local mark = if not panelOpen", "-- Keep the target on both guided walks"),
		uiPart("hand.Visible = aim ~= nil", "\nend\n\n-- For checks (Studio)"),
		"\nreturn hand,dot,finger,chip end",
	}),
	{
		debugName = "FtueController hand",
		environment = {
			BeamController = {
				seamStart = seamStart,
				viewportOrigin = function()
					return viewOrigin
				end,
			},
			BeamLogic = Beam,
			GuideLogic = Guide,
			GuideTarget = env.require(Shared.Logic.GuideTarget),
			GuiService = { ReducedMotionEnabled = true },
			HudController = {
				coversGuideTap = function()
					return false
				end,
			},
			gui = { AbsolutePosition = guiOrigin },
			Vector2 = Vec,
			-- Lune rejects fractional UDim offsets. Model nearest-pixel
			-- rounding explicitly rather than treating it as engine output.
			UDim2 = {
				fromOffset = function(x, y)
					return roblox.UDim2.fromOffset(math.round(x), math.round(y))
				end,
				new = function(sx, x, sy, y)
					return roblox.UDim2.new(sx, math.round(x), sy, math.round(y))
				end,
				fromScale = roblox.UDim2.fromScale,
			},
		},
	}
)()
local screens = {
	{ size = Vec.new(667, 375), touch = true, hidden = 0, maxError = 0 },
	{ size = Vec.new(1920, 1080), touch = false, hidden = 0, maxError = 0 },
}
local function checkHand(f, p)
	local face = f.face
	for _, screen in screens do
		local size = screen.size
		local scale = 0.45 * math.min(size.X / face.hw, size.Y / face.hh)
		local cam = { ViewportSize = size }
		function cam:WorldToViewportPoint(point)
			local d = point - face.centre
			return V.new(0.5 * size.X + scale * d:Dot(face.u), 0.5 * size.Y - scale * d:Dot(face.v), 1), true
		end
		local target = cam:WorldToViewportPoint(p)
		local hand, dot, glyph, chip = projectHand(f.part, cam, screen.touch, f.traced, 0)
		assert(hand.Visible and dot.Visible == screen.touch, "missing guide ring or incorrect touch dot")
		assert(chip.Visible, "guide without a prompt")
		if f.traced then
			assert(
				chip.Text == (if screen.touch then "Drag from the dot over the gap" else "Hold and trace the gap"),
				"wrong retry prompt"
			)
			local second, _, _, secondChip = projectHand(f.part, cam, screen.touch, true, 1)
			assert(not second.Visible and not secondChip.Visible, "retry visible after first pet")
		end
		local press = Vec.new(hand.Position.X.Offset, hand.Position.Y.Offset + dot.Position.Y.Offset)
			+ guiOrigin
			- viewOrigin
		local hit = if screen.touch then Beam.fingerAim(press, size.Y) else press
		local errorPx = (hit - Vec.new(target.X, target.Y)).Magnitude
		screen.maxError = math.max(screen.maxError, errorPx)
		-- The parent and its child each round independently by at most
		-- half a pixel. The touch inverse scales a Y error near the edge.
		local scaleY = if screen.touch then 1 + Beam.FINGER_OFFSET / Beam.FINGER_FADE else 0.5
		assert(errorPx <= math.sqrt(0.25 + scaleY ^ 2) + 1e-3, "offset exceeds the rounding bound")
		if screen.touch then
			-- Diagnostic only, round the absolute press once, before
			-- taking the difference from the rounded parent.
			local aim = Vec.new(target.X, target.Y)
			local ideal = Beam.touchForAim(aim, size.Y)
			local alt = Vec.new(math.round(ideal.X), math.round(ideal.Y))
			screen.once = math.max(screen.once or 0, (Beam.fingerAim(alt, size.Y) - aim).Magnitude)
		end
		if not glyph.Visible then
			screen.hidden += 1
		else
			local glyphTip = Vec.new(glyph.Position.X.Offset, glyph.Position.Y.Offset)
			local dir = -glyph.Rotation / 90
			assert(
				(glyphTip - Vec.new(24 * dir, dot.Position.Y.Offset + (if dir == 0 then 24 else 0))).Magnitude <= 1,
				"palm moved independently of touch dot"
			)
		end
	end
end
local worst = 0
local function verify(f)
	local m = f.melt
	local target = f.part
	target.GetAttribute = function()
		return 1
	end
	f.fx.cut, f.fx.trail, f.fx.easing = Stroke.new(), {}, {}
	f.revealAt = -math.huge
	draw(f)
	assert(seamStart({}) == nil, "wrong target")
	f.synced = false
	assert(seamStart(target) == nil, "unconfirmed geometry")
	f.synced = true
	f.fx.layer = m.layer + 1
	assert(seamStart(target) == nil, "wrong render layer")
	f.fx.layer = m.layer
	f.traced = Beam.traceStarted(false, 0.001)
	assert(seamStart(target) == nil, "guide stayed visible after positive entry melt")
	f.lastHeld = 8.75
	assert(seamStart(target, true) == nil, "retry on untouched layer")
	f.traced = false
	local lines = m.layers[m.layer]
	if #lines >= 2 then
		Trace.setHeld(m, { 1 })
		Trace.setLit(m, 1)
		assert(seamStart(target) == nil, "a held or dim line was selected")
		Trace.setLit(m, 0)
		assert(Beam.guideStart(m) == lines[2], "failed to skip held line")
		Trace.setHeld(m, {})
		counts.held += 1
	end
	counts.layers += 1
	for k, line in lines do
		counts.lines += 1
		if line.closed then
			counts.closed += 1
		end
		for j = 1, #line.melt do
			-- Previous samples and lines are already closed. An isolated sample
			-- must never produce a path across a gap to the next cold sample.
			if j + 2 <= #line.melt and j % 5 == 1 then
				line.melt[j + 1] = 1
				line.open -= 1
				local _, skip = seamStart(target)
				assert(skip == nil, "crossed closed sample")
				counts.isolated += 1
				line.melt[j + 1] = 0
				line.open += 1
			end
			-- An almost-finished sample is still a visible target.
			line.melt[j] = 0.97
			paintLine(f, k)
			local p, ahead = seamStart(target)
			assert(p, "remaining point hidden")
			checkHand(f, p)
			f.traced = true
			input.now = 9.999
			assert(not seamStart(target, true), "retry shown before 1.25s")
			input.now = 10
			input.touch.pos = Vec.new(5, 5)
			assert(not seamStart(target, true), "retry shown while touching")
			input.touch.pos = nil
			f.overheatAt = 9.8
			assert(not seamStart(target, true), "retry while overheated")
			f.overheatAt = nil
			local retryAt, retryAhead = seamStart(target, true)
			assert(retryAt == p and retryAhead == ahead, "retry missed the rendered tip")
			checkHand(f, retryAt)
			f.traced = false
			local errorDistance = math.huge
			for _, st in f.fx.lines[k].strokes[j] do
				if st.round then
					continue
				end
				local core = st.core
				assert(core.Transparency < 1 and core.Size.X > 0, "guide targeted hidden core")
				local q = core.CFrame:PointToObjectSpace(p)
				errorDistance =
					math.min(errorDistance, V.new(q.X, q.Y, math.max(0, math.abs(q.Z) - core.Size.Z / 2)).Magnitude)
			end
			assert(errorDistance < 0.0001, `core mismatch {k}/{j} delta {errorDistance}`)
			worst = math.max(worst, errorDistance)
			assert((ahead ~= nil) == (j < #line.melt), "lookahead crossed endpoint")
			counts.points += 1
			line.melt[j] = 1
			line.open -= 1
		end
	end
	assert(seamStart(target) == nil, "completed layer targeted")
	f.traced = true
	assert(seamStart(target, true) == nil, "retry on complete layer")
	f.traced = false
end
assert(Guide.hand(true, 0, 10, "this", false) == "seam", "entry must show a seam target")
assert(Guide.hand(true, 0, 10, "this", true) == nil, "the entry target should retire after heat")
for bi, biome in biomes do
	for ci, cls in classes do
		local ri = 1
		while not cls.weights[ri] or cls.weights[ri] <= 0 do
			ri += 1
			assert(ri <= #rarities, "no available rarity")
		end
		for seed = 1, 2 do
			local layout = Ice.layout(rarities[ri].id, bi * 10000 + ci * 100 + seed, cls.id, biome.id)
			local size = Ice.blockSize(biome.id, cls.size[seed] or cls.size[1])
			for side = 1, 4 do
				local cf = C.new(20, size.Y / 2, -30) * C.Angles(0, 0.45 * side, 0)
				local face = Frame.face(cf, size, side)
				local scale = Trace.faceScale(face.hw, face.hh)
				local m = Trace.state(Ice.fit(layout, scale), scale, 0.3, 0.06)
				for i in m.layers do
					m.layer = i
					verify({
						melt = m,
						part = {},
						face = face,
						synced = true,
						traced = false,
						fx = {
							layer = i,
							lines = {},
							thick = 0.05,
						},
					})
				end
				counts.branches += 1
			end
		end
	end
end
for _, screen in screens do
	if screen.touch then
		print(string.format("one rounding pass on absolute touch coordinate %.5f px", screen.once))
	end
	print(
		string.format(
			"%d x %d | ring-only %d | maximum aim error %.5f px",
			screen.size.X,
			screen.size.Y,
			screen.hidden,
			screen.maxError
		)
	)
end
print(
	string.format(
		"faces %d, layers %d, lines %d (%d closed shapes), remaining tips %d, isolated %d, held + dim %d, max core centreline distance %.9f studs",
		counts.branches,
		counts.layers,
		counts.lines,
		counts.closed,
		counts.points,
		counts.isolated,
		counts.held,
		worst
	)
)
