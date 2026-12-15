--!strict
-- Walking guides (GAME_SPEC R13, §8, §9, ZON-01; spec rev 26, owner playtest 2026-12-04: the old
-- straight strip ran through rocks and climbed a wall). Home (top-bar button) leads to the
-- player's pen; the first-minute guide (FtueController, key "ftue") to the nearest zone 1 block.
--
-- Route: a walkable path from PathfindingService, computed here on the client (so it only knows
-- the parts that have streamed in) from the floor under the player along the walkable chain
-- (Logic/ZoneLogic.route): to the target when it is within GuideLogic.LEG_REACH, else to the
-- farthest gate within it, the rest following the gates ("partial"). A new route when the player
-- strays from it or the window nears the end of its path or probed part (GuideLogic.needsRoute).
-- Without any path ("gates": the gate line lowered to the floor) it retries every few seconds,
-- after a back-off; a walkable route is kept rather than replaced by the gate line.
-- Look: gold chevrons lying flat on the floor along the route (raycast probes every 2 studs, aligned
-- to the slope, never on a prop top, a wall face or across a step), only for the next ~50 studs,
-- drifting forward with a soft brightness wave and fading in front of the player and before the
-- end; a light pillar and a ground ripple mark the target. Per frame nothing is allocated but
-- CFrames: the parts, the move list and the chevron distances are made once per trail.
--
-- A second press of the same button removes the trail; arriving removes it too
-- (ZoneLogic.arrived); it hides while the player's own runner is out. Local and cosmetic only:
-- nothing here moves the character or sends anything to the server.

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local GuideLogic = require(ReplicatedStorage.Shared.Logic.GuideLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local HudController = require(script.Parent.HudController)
local CatchController = require(script.Parent.CatchController)

local GuideController = {}
GuideController.order = 27

GuideController.ARRIVE_EVERY = 0.2 -- arrival check (s)
GuideController.COMPUTE_GAP = 0.6 -- at least this long between two route computations (s)
GuideController.PATH_BACKOFF = 5 -- after a computation found no path, the next tries after this (s)
GuideController.GROUND_RAY = 40 -- the floor under the player is searched this far down
-- A default character (radius 2, height 5) plus a stud of margin: a chevron (3.3 studs wide) on a
-- smoothed corner stays clear of walls and props.
GuideController.AGENT_RADIUS = 3
GuideController.AGENT_HEIGHT = 5
-- Path attempts: walking only (round props, never over them), with the goal pulled back this many
-- studs towards the player when it may stand in a solid part (the target: the FTUE ice block, the
-- pen's spawn pad; a gate is open air, so only `back = 0` there); then jumping allowed, for a route
-- that cannot be walked at all. The next computation starts at the walking attempt that worked
-- last and goes round all of them.
GuideController.ATTEMPTS = {
	{ jump = false, back = 0 },
	{ jump = false, back = 6 },
	{ jump = false, back = 12 },
	{ jump = true, back = 6 },
}
GuideController.ARM_LENGTH = 2
GuideController.ARM_WIDTH = 0.55
GuideController.ARM_THICK = 0.12
GuideController.ARM_ANGLE = math.rad(55) -- each arm's angle from the backward axis
GuideController.LIFT = 0.08 -- chevrons lie this far above the probed floor (no z-fighting)
GuideController.RAY_UP = 3 -- ground probes start this far above the route ...
GuideController.RAY_DOWN = 7 -- ... and reach this far below it
GuideController.PULSE_LENGTH = 16 -- studs between two crests of the brightness wave
GuideController.PULSE_SPEED = 10 -- studs per second the wave runs ahead
GuideController.PILLAR = 36 -- light pillar height over the target
GuideController.RIPPLE_FROM = 2.5 -- the target ripple grows from this diameter ...
GuideController.RIPPLE_TO = 10 -- ... to this
GuideController.RIPPLE_PERIOD = 1.6 -- s
GuideController.LEAD_CHECK = 0.25 -- the lead-in's line of sight (player to the route ahead) is re-checked this often (s)

local T = UiText.zones
local GOLD = Theme.palette.coins
local MAX = GuideLogic.MAX_MARKERS
local UP = Vector3.new(0, 1, 0)

-- Chevron arms in the chevron's frame (forward = -Z): the tip in front, the arms back-left and
-- back-right, centred on the frame.
local ANGLE, LENGTH = GuideController.ARM_ANGLE, GuideController.ARM_LENGTH
local TIP = LENGTH * math.cos(ANGLE) / 2
local RIGHT_ARM = CFrame.new(LENGTH / 2 * math.sin(ANGLE), 0, -TIP + LENGTH / 2 * math.cos(ANGLE))
	* CFrame.Angles(0, ANGLE, 0)
local LEFT_ARM = CFrame.new(-LENGTH / 2 * math.sin(ANGLE), 0, -TIP + LENGTH / 2 * math.cos(ANGLE))
	* CFrame.Angles(0, -ANGLE, 0)
local RAISE = GuideController.LIFT + GuideController.ARM_THICK / 2
local FLAT_DISC = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder part's axis (X) turned up

type Trail = {
	folder: Folder,
	arms: { BasePart }, -- two per chevron
	moves: { CFrame }, -- their CFrames for BulkMoveTo
	seen: { number }, -- last transparency written per chevron
	marks: { number }, -- distances along the route of the chevrons this frame
	ripples: { BasePart },
	pillar: Beam,
	pillarBase: Attachment,
	pillarTop: Attachment,
	route: GuideLogic.Route?,
	source: string?, -- "path" | "partial" | "gates"
	probeS: { number },
	probeP: { Vector3 },
	probeN: { Vector3 },
	probeOk: { boolean },
	probes: number,
	probedTo: number,
	pathedTo: number, -- how far along the route a path leads (math.huge: all of it; 0: gates)
	pathAfter: number, -- no path computation before this time (os.clock) after one found none
	progress: number,
	index: number,
	base: number,
	routedAt: number,
	askedAt: number,
	goal: Vector3, -- the target on the floor
	goalProbed: boolean,
	attempt: number, -- the ATTEMPTS entry the next computation starts at
	visible: number,
	hidden: boolean,
	leadAt: number, -- when the lead-in's line of sight was last checked (os.clock)
	leadOk: boolean, -- nothing solid between the player and the route ahead: the lead-in may show
}
type Active = { key: string, target: ZoneLogic.Target, trail: Trail, since: number }

local player = Players.LocalPlayer
local active: Active? = nil
local heartbeat: RBXScriptConnection? = nil
local sinceArrive = 0
local busy = false -- one path computation at a time (the Path objects are shared)

local function newPath(jump: boolean): Path
	return PathfindingService:CreatePath({
		AgentRadius = GuideController.AGENT_RADIUS,
		AgentHeight = GuideController.AGENT_HEIGHT,
		AgentCanJump = jump,
		AgentCanClimb = false,
		WaypointSpacing = 4,
	})
end
local walkPath, hopPath = newPath(false), newPath(true)

local function rootPart(): BasePart?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

-- Where the character's feet are when it stands (R15: HipHeight under the root part).
local function feet(root: BasePart): Vector3
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local hip = if hum then hum.HipHeight else 2
	return root.Position - Vector3.new(0, root.Size.Y / 2 + hip, 0)
end

local function glowPart(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = GOLD
	p.Transparency = 1
	p.Parent = parent
	return p
end

local function placeGoal(tr: Trail)
	tr.pillarBase.WorldPosition = tr.goal
	tr.pillarTop.WorldPosition = tr.goal + Vector3.new(0, GuideController.PILLAR, 0)
	local disc = CFrame.new(tr.goal + Vector3.new(0, 0.06, 0)) * FLAT_DISC
	for _, r in tr.ripples do
		r.CFrame = disc
	end
end

local function build(target: ZoneLogic.Target): Trail
	local folder = Instance.new("Folder")
	folder.Name = "GuideTrail"
	local arms: { BasePart }, moves: { CFrame }, seen: { number } = {}, {}, {}
	local size = Vector3.new(GuideController.ARM_WIDTH, GuideController.ARM_THICK, GuideController.ARM_LENGTH)
	for k = 1, MAX do
		for _, side in { "R", "L" } do
			local p = glowPart(`Chevron{k}{side}`, folder)
			p.Size = size
			table.insert(arms, p)
			table.insert(moves, p.CFrame)
		end
		seen[k] = 1
	end
	local ripples: { BasePart } = {}
	for i = 1, 2 do
		local p = glowPart(`Ripple{i}`, folder)
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.1, GuideController.RIPPLE_FROM, GuideController.RIPPLE_FROM)
		table.insert(ripples, p)
	end
	local anchor = glowPart("Anchor", folder)
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new()
	local base, top = Instance.new("Attachment"), Instance.new("Attachment")
	base.Name, top.Name = "PillarBase", "PillarTop"
	base.Parent, top.Parent = anchor, anchor
	local pillar = Instance.new("Beam")
	pillar.Attachment0 = base
	pillar.Attachment1 = top
	pillar.FaceCamera = true
	pillar.Segments = 1
	pillar.LightEmission = 1
	pillar.LightInfluence = 0
	pillar.Color = ColorSequence.new(GOLD)
	pillar.Width0 = 2.6
	pillar.Width1 = 0.6
	pillar.Transparency = NumberSequence.new(0.15, 1)
	pillar.Enabled = false
	pillar.Parent = anchor
	folder.Parent = Workspace
	local t = target.pos
	local tr: Trail = {
		folder = folder,
		arms = arms,
		moves = moves,
		seen = seen,
		marks = table.create(MAX, 0),
		ripples = ripples,
		pillar = pillar,
		pillarBase = base,
		pillarTop = top,
		route = nil,
		source = nil,
		probeS = {},
		probeP = {},
		probeN = {},
		probeOk = {},
		probes = 0,
		probedTo = 0,
		pathedTo = 0,
		pathAfter = -math.huge,
		progress = 0,
		index = 1,
		base = 0,
		routedAt = -math.huge,
		askedAt = -math.huge,
		goal = Vector3.new(t.X, t.Y - ZoneLogic.GUIDE_Y, t.Z),
		goalProbed = false,
		attempt = 1,
		visible = 0,
		hidden = true,
		leadAt = -math.huge,
		leadOk = false,
	}
	placeGoal(tr)
	return tr
end

local function setChevron(tr: Trail, k: number, transparency: number)
	local q = math.round(transparency * 50) / 50
	if tr.seen[k] ~= q then
		tr.seen[k] = q
		tr.arms[2 * k - 1].Transparency = q
		tr.arms[2 * k].Transparency = q
	end
end

local function hideAll(tr: Trail)
	if tr.hidden then
		return
	end
	tr.hidden = true
	for k = 1, MAX do
		setChevron(tr, k, 1)
	end
	for _, r in tr.ripples do
		r.Transparency = 1
	end
	tr.pillar.Enabled = false
	tr.visible = 0
end

local function rayParams(folder: Folder): RaycastParams
	local ignore: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- Route ---------------------------------------------------------------------------------------------

-- The floor under the player (the root part may be mid-jump), from a ray straight down; where the
-- feet would be when nothing is under it.
local function ground(root: BasePart, params: RaycastParams): Vector3
	local res = Workspace:Raycast(root.Position, Vector3.new(0, -GuideController.GROUND_RAY, 0), params)
	return if res then res.Position else feet(root)
end

-- Waypoints of a walkable path from `from` to `goal`, or nil; and the ATTEMPTS entry that found
-- it. Goes round the attempts from `first`; pulls the goal back only for the target (`solid`: it
-- may stand in a solid part). PathfindingService reports Success or NoPath (Path docs), so a path
-- either reaches the goal or there is none. Stops when the trail goes meanwhile. Yields.
local function findPath(a: Active, from: Vector3, goal: Vector3, first: number, solid: boolean): ({ Vector3 }?, number)
	local count = #GuideController.ATTEMPTS
	for n = 0, count - 1 do
		local k = (first - 1 + n) % count + 1
		local attempt = GuideController.ATTEMPTS[k]
		if attempt.back == 0 or solid then
			local path = if attempt.jump then hopPath else walkPath
			local to = GuideLogic.pullBack(goal, from, attempt.back)
			local ok = pcall(function()
				path:ComputeAsync(from, to)
			end)
			if not ok or active ~= a then
				return nil, first
			end
			local status = path.Status
			if status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				if #wps >= 2 then
					local pts: { Vector3 } = table.create(#wps)
					for i, w in wps do
						pts[i] = w.Position
					end
					return pts, k
				end
			elseif status ~= Enum.PathStatus.NoPath and status ~= Enum.PathStatus.FailFinishNotEmpty then
				return nil, first -- the start is blocked: another goal or agent does not help
			end
		end
	end
	return nil, first
end

-- Takes a new route: probes its floor, keeps the chevrons where they stand. `pathed`: how far along
-- it a path leads (math.huge: all of it).
local function adopt(a: Active, route: GuideLogic.Route, source: string, pathed: number)
	local tr = a.trail
	local params = rayParams(tr.folder)
	local probeS, probeP, probeN, probeOk = {}, {}, {}, {}
	local count = GuideLogic.probes(route.total, probeS)
	local routeY, hit, offsets = table.create(count, 0), table.create(count, false), {}
	local down = Vector3.new(0, -(GuideController.RAY_UP + GuideController.RAY_DOWN), 0)
	local up = Vector3.new(0, GuideController.RAY_UP, 0)
	for i = 1, count do
		local p = GuideLogic.pointAt(route, probeS[i])
		local res = Workspace:Raycast(p + up, down, params)
		routeY[i] = p.Y
		if res then
			hit[i] = true
			probeP[i], probeN[i] = res.Position, res.Normal
			if res.Normal.Y >= GuideLogic.MIN_NORMAL_Y then
				table.insert(offsets, res.Position.Y - p.Y)
			end
		else
			probeP[i], probeN[i] = p, UP
		end
	end
	local bias = GuideLogic.floorBias(offsets)
	for i = 1, count do
		probeOk[i] = hit[i] and GuideLogic.walkable(probeN[i].Y, probeP[i].Y, routeY[i], bias)
	end
	-- the target on the floor, once its ground has streamed in (from just above the floor, so an
	-- ice block standing on it does not count)
	if not tr.goalProbed then
		local res =
			Workspace:Raycast(tr.goal + Vector3.new(0, 1, 0), Vector3.new(0, -GuideController.RAY_DOWN, 0), params)
		if res then
			tr.goal = res.Position
			tr.goalProbed = true
			placeGoal(tr)
		end
	end
	local root = rootPart()
	local progress, index = 0, 1
	if root then
		local s, _, i = GuideLogic.locate(route, root.Position, 1)
		progress, index = s, i
	end
	if tr.route then
		tr.base = GuideLogic.rebase(tr.base, tr.progress, progress)
	end
	tr.route, tr.source = route, source
	tr.probeS, tr.probeP, tr.probeN, tr.probeOk = probeS, probeP, probeN, probeOk
	tr.probes, tr.probedTo = count, probeS[count]
	tr.pathedTo = math.min(pathed, route.total)
	tr.progress, tr.index = progress, index
	tr.routedAt = os.clock()
end

-- A new route for `why` (GuideLogic.needsRoute, or "first"). Yields.
local function compute(a: Active, why: string)
	local root = rootPart()
	if not root then
		return
	end
	local tr = a.trail
	local floor = ground(root, rayParams(tr.folder))
	-- the walkable chain to the target (its gates, then the target) and the leg a path is sought for
	local chain = ZoneLogic.route(floor, a.target.pos)
	local leg = GuideLogic.legEnd(floor, chain)
	local whole = leg == #chain
	local route = tr.route
	-- a path that reaches the target needs no new search when only its probed part runs out
	local complete = route ~= nil and tr.pathedTo >= route.total
	local pts: { Vector3 }? = nil
	if os.clock() >= tr.pathAfter and not (why == "ahead" and complete) then
		local from = floor + Vector3.new(0, GuideController.AGENT_HEIGHT / 2, 0)
		local found, k = findPath(a, from, chain[leg], tr.attempt, whole)
		if active ~= a then
			return -- the trail was removed or replaced meanwhile
		end
		if found then
			-- the next computation starts here, but never at the jumping attempt
			tr.attempt = if GuideController.ATTEMPTS[k].jump then 1 else k
		else
			tr.pathAfter = os.clock() + GuideController.PATH_BACKOFF
		end
		pts = found
	end
	if pts and whole then
		adopt(a, GuideLogic.build(pts), "path", math.huge)
	elseif pts then
		-- a path to a gate within reach, then the gates beyond it (a path follows once nearer)
		local _, pathed = GuideLogic.lengths(pts)
		local raw = table.clone(pts)
		local lift = Vector3.new(0, ZoneLogic.GUIDE_Y, 0)
		for i = leg + 1, #chain do
			table.insert(raw, chain[i] - lift)
		end
		adopt(a, GuideLogic.build(raw), "partial", pathed)
	elseif route and tr.source and why == "ahead" and tr.progress + GuideLogic.WINDOW > tr.probedTo then
		-- no new path, but the probed part runs out: probe the rest of the same route
		local start = math.max(0, tr.progress - GuideLogic.NEAR_GAP)
		local pathed = if complete then math.huge else math.max(0, tr.pathedTo - start)
		adopt(a, GuideLogic.tail(route, start), tr.source, pathed)
	elseif route and why ~= "strayed" and why ~= "first" then
		tr.routedAt = os.clock() -- no new path: the route the player is on stays where it is
	else
		adopt(a, GuideLogic.build(GuideLogic.fallback(floor, chain, ZoneLogic.GUIDE_Y)), "gates", 0)
	end
end

-- Starts a route computation unless one is running or the last one was too recent. Deferred, so a
-- computation that does not yield never swaps the route in the middle of drawing a frame.
local function ask(a: Active, now: number, why: string)
	local tr = a.trail
	if busy or now - tr.askedAt < GuideController.COMPUTE_GAP then
		return
	end
	busy = true
	tr.askedAt = now
	task.defer(function()
		local ok, err = pcall(function(): any
			compute(a, why)
			return nil
		end)
		busy = false
		if not ok and RunService:IsStudio() then
			warn(`[GuideController] route: {err}`)
		end
	end)
end

-- Drawing ---------------------------------------------------------------------------------------------

local function draw(a: Active, r: BasePart, now: number)
	local tr = a.trail
	local route = tr.route
	local n = 0
	local lead = Vector3.zero -- the player's sideways offset from the route (horizontal)
	if route then
		local s, dist, idx = GuideLogic.locate(route, r.Position, tr.index)
		tr.progress, tr.index = s, idx
		-- the gate line is renewed on a timer (a path may be found now); a route walked by a path
		-- only when the window nears the end of its path or probed part
		local gates = tr.source == "gates"
		local solid = if gates then tr.probedTo else math.min(tr.probedTo, tr.pathedTo)
		local why = GuideLogic.needsRoute(now - tr.routedAt, dist, s, solid, route.total, not gates)
		if why then
			ask(a, now, why)
		end
		n = GuideLogic.markers(s, route.total, GuideLogic.shift(now, tr.base), tr.marks)
		-- lead-in: the trail starts under the player and blends into the route over JOIN studs,
		-- unless something solid stands between the player and the route ahead
		if dist <= GuideLogic.JOIN_MAX then
			local onRoute = GuideLogic.pointAt(route, s)
			if now - tr.leadAt >= GuideController.LEAD_CHECK then
				tr.leadAt = now
				local ahead = GuideLogic.pointAt(route, math.min(s + GuideLogic.JOIN, route.total))
				local from = r.Position
				local to = Vector3.new(ahead.X, from.Y, ahead.Z)
				tr.leadOk = Workspace:Raycast(from, to - from, rayParams(tr.folder)) == nil
			end
			if tr.leadOk then
				lead = Vector3.new(r.Position.X - onRoute.X, 0, r.Position.Z - onRoute.Z)
			end
		end
	else
		ask(a, now, "first") -- the first route is still on its way
	end
	local hint, along, visible = 1, tr.index, 0
	for k = 1, MAX do
		local transparency = 1
		local s = tr.marks[k]
		if route and k <= n and s <= tr.probedTo then
			local i, f = GuideLogic.bracket(tr.probeS, tr.probes, s, hint)
			if i then
				hint = i
				local pa, pb = tr.probeP[i], tr.probeP[i + 1]
				local na, nb = tr.probeN[i], tr.probeN[i + 1]
				if tr.probeOk[i] and tr.probeOk[i + 1] and GuideLogic.span(pa, na, pb, nb) then
					local nrm = na:Lerp(nb, f).Unit
					local dir, j = GuideLogic.heading(route, s, along)
					along = j
					local at = pa:Lerp(pb, f)
					local w, dw = GuideLogic.leadIn(s, tr.progress)
					if w > 0 and lead ~= Vector3.zero then
						at = GuideLogic.leadPoint(at, nrm, lead * w)
						-- `dir` spans HEADING studs, so the blend's own slope is scaled the same
						dir += lead * (dw * GuideLogic.HEADING)
					end
					local fwd = GuideLogic.forward(dir, nrm)
					if fwd then
						local cf = CFrame.fromMatrix(at + nrm * RAISE, fwd:Cross(nrm), nrm)
						tr.moves[2 * k - 1] = cf * RIGHT_ARM
						tr.moves[2 * k] = cf * LEFT_ARM
						local wave = 0.5
							+ 0.5
								* math.sin(
									(s - now * GuideController.PULSE_SPEED) / GuideController.PULSE_LENGTH * 2 * math.pi
								)
						transparency = 1 - GuideLogic.alpha(s, tr.progress, route.total) * (0.6 + 0.35 * wave)
					end
				end
			end
		end
		if transparency < 0.98 then
			visible += 1
		end
		setChevron(tr, k, transparency)
	end
	tr.visible = visible
	if visible > 0 then
		Workspace:BulkMoveTo(tr.arms, tr.moves, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- the target: two ripples half a period apart, and the light pillar
	local phase = now / GuideController.RIPPLE_PERIOD
	local grow = GuideController.RIPPLE_TO - GuideController.RIPPLE_FROM
	for j, rp in tr.ripples do
		local ph = (phase + (j - 1) * 0.5) % 1
		local d = GuideController.RIPPLE_FROM + grow * ph
		rp.Size = Vector3.new(0.1, d, d)
		rp.Transparency = 0.3 + 0.7 * ph
	end
	tr.pillar.Enabled = true
end

local function step(dt: number)
	local a = active
	if not a then
		return
	end
	local tr = a.trail
	local r = rootPart()
	if not r or CatchController.chasing() then
		hideAll(tr) -- respawning, or the player's runner is out: the trail comes back afterwards
		return
	end
	sinceArrive += dt
	if sinceArrive >= GuideController.ARRIVE_EVERY then
		sinceArrive = 0
		if ZoneLogic.arrived(r.Position, a.target) then
			GuideController.stop()
			HudController.toast(T.arrived, "good")
			return
		end
	end
	tr.hidden = false
	draw(a, r, os.clock())
end

-- Public API ------------------------------------------------------------------------------------------

function GuideController.activeKey(): string?
	return if active then active.key else nil
end

function GuideController.hasArrows(): boolean
	local a = active
	return a ~= nil and a.trail.visible > 0
end

-- Removes the trail (second press, arrival, or another guide replacing it).
function GuideController.stop()
	local a = active
	if not a then
		return
	end
	active = nil
	a.trail.folder:Destroy()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

-- Shows the guide `key` towards `target`, or removes it when it is the one showing. Returns true
-- when a trail is now showing. `startText` is toasted when the trail starts (nil: no toast).
function GuideController.toggle(key: string, target: ZoneLogic.Target, startText: string?): boolean
	if active and active.key == key then
		GuideController.stop()
		return false
	end
	local r = rootPart()
	if r and ZoneLogic.arrived(r.Position, target) then
		GuideController.stop()
		HudController.toast(T.already, "info")
		return false
	end
	GuideController.stop()
	active = { key = key, target = target, trail = build(target), since = os.clock() }
	sinceArrive = 0
	heartbeat = RunService.Heartbeat:Connect(step)
	if startText then
		HudController.toast(startText, "info")
	end
	return true
end

-- Home: the way to the player's own pen.
function GuideController.home(): boolean
	return GuideController.toggle("home", ZoneLogic.penTarget(player:GetAttribute("BaseIndex")), T.guideHome)
end

-- For checks (Studio): what the trail shows now.
function GuideController.state(): { [string]: any }?
	local a = active
	if not a then
		return nil
	end
	local tr = a.trail
	local route = tr.route
	local ok = 0
	for i = 1, tr.probes do
		if tr.probeOk[i] then
			ok += 1
		end
	end
	return {
		key = a.key,
		target = a.target.pos,
		goal = tr.goal, -- the target on the floor (pillar and ripple)
		source = tr.source, -- "path" | "partial" | "gates" | nil while the first route is computed
		route = if route then table.clone(route.points) else {},
		length = if route then route.total else 0,
		pathed = math.min(tr.pathedTo, if route then route.total else 0), -- studs walked by a path
		progress = tr.progress,
		arrows = tr.visible, -- chevrons showing
		probes = tr.probes,
		probesOk = ok, -- probes on walkable floor
		from = if route then route.points[1] else nil,
		age = os.clock() - a.since,
	}
end

function GuideController.init()
	HudController.onHome(function()
		GuideController.home()
	end)
	if RunService:IsStudio() then
		-- Studio-only hook: execute_luau on the client runs in its own Lua state (LESSONS CORE-08)
		local qa = Instance.new("BindableFunction")
		qa.Name = "GuideQA"
		qa.OnInvoke = function(cmd: string): any
			if cmd == "home" then
				return GuideController.home()
			elseif cmd == "stop" then
				GuideController.stop()
				return true
			elseif cmd == "state" then
				return GuideController.state()
			end
			return nil
		end
		qa.Parent = player:WaitForChild("PlayerScripts")
	end
end

function GuideController.start(_snapshot: { [string]: any }) end

return GuideController
