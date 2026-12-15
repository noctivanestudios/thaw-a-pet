--!strict
-- Keeps the thaw view and the chase clear (GAME_SPEC R41, FOL-03; owner in capitals: followers must
-- absolutely not block the view while thawing). Local to this client: everything goes through
-- LocalTransparencyModifier, and billboards over a hidden pet through MaxDistance (a property no other
-- controller writes on follower tags; BandClear uses PlayerToHideFrom and PetFxController Enabled).
--
-- Thaw focus (`start` / `stop`): the sight lines run from the camera to the 3 x 3 face grid
-- (FocusFrame.viewPoints), to points every 0.25 face units along each seam, along the beam (heater
-- hand to the face centre) and to the character's head, torso and heater hand. Any follower (the
-- player's own or another player's) with a part on a sight line is hidden: LocalTransparencyModifier 1
-- after a FADE_TIME fade, its tag and star badge off; it comes back when it leaves the view or the
-- focus ends. So is any follower with a drawn part on the screen rectangle of the block (its face and
-- its back corners: the ice is clear, a pet behind it shows through) and the character with its heater
-- (`keep`; Studio review 2026-12-04: pets seen through the ice and just behind the character cluttered
-- the view). Every follower's name tag and star badge are off for the whole focus (they float above
-- the pet and drew over the face, the heater and the character's head). Other players' characters on a
-- sight line fade to FADE as before. The local character is never faded (the focus places it beside the
-- face). Own followers that found no spot behind the face (FollowerController) are hidden through
-- `forceHide` until the focus ends.
--
-- World props (TRC-02 Studio gate 2026-12-05 P2, P3: a pen's name sign stood between the focus camera
-- and the face on a phone): any world part on a sight line fades to FADE with its decals, and its
-- SurfaceGuis (the sign's lettering) go off, until it leaves the view or the focus ends. The ground, a
-- path or a platform under the block (not PROP_LIFT over the face's lowest edge) and the block itself
-- never fade. Round 5 (Studio gate S1 HIGH: a terrace above the block hid the whole face on a phone):
-- a part of any size fades while it hides the face (it never faded over PROP_MAX 24 studs, so a
-- terrace, a cliff or a building did not); the camera first rises over the world's solids
-- (FocusFrame.unblocked), so what still fades is what no camera place within the framing clears. The
-- candidates come from one spatial query over the box from the camera to the face
-- (Workspace:GetPartBoundsInBox): at focus start, when the camera has moved PROP_MOVE studs, and every
-- PROP_REFRESH seconds (Codex audit 2026-12-05b C6: a sign that streamed in after the camera settled
-- stayed opaque; FocusFrame.propsDue); never a world scan.
-- Round 9 (AC8 re-check S11 MEDIUM: a lamp's Post faded and its Collar, between the sight lines, stayed
-- over the face as a floating box): at each refresh the candidates are grouped (FocusFrame.propUnits).
-- A decor prop (the Model with a PropKind attribute, FocusFrame.propGroup) fades whole, every part with
-- its decals and lettering, while one of its candidate parts lies on a sight line or covered the face on
-- screen at the refresh (FocusFrame.overFace); all of it comes back together. Architecture (no decor
-- Model above the part: terraces, stairs, walls; or a decor Model over FocusFrame.PROP_WHOLE) keeps the
-- round 5 rule: that part alone, while on a sight line.
--
-- Other ice blocks (round 8, TRC-02 close gate S9 HIGH: a neighbouring block's opaque frost cap hid
-- most of two lines on a phone): a block is an invisible hitbox the query drops and drawn parts with
-- CanQuery false the query never returns, so blocks do not come from it. At the same refresh the
-- "IceBlock" tag list gives the hitboxes and IceController.visualFor their drawn models; a block whose
-- sphere comes near the sight lines keeps the boxes of its drawn parts (FocusFrame.nearBlocks), and each
-- pass a kept block with a box on a sight line hides whole (BLOCK_HIDE: shell, frost cap, chipped
-- corners, pet, its chip) until it leaves the view or the focus ends. The focused block never does.
--
-- Chase (`chase`): any follower crossing the line from the camera to the player's own runner fades
-- to FADE until it leaves it or the chase ends.
--
-- Walking (`walk`, FOL-01; Studio review 2026-12-04: a huge follower at size 2.6 behind its owner
-- held the default camera inside its body): outside the thaw focus any follower on the line from the
-- camera to the character's head or torso fades to FADE, and one whose box comes within WALK_NEAR of
-- the camera (or holds it) is hidden (a faded body that close still fills half the screen), and one
-- that covers more than WALK_AREA of the screen fades to WALK_BIG (visual review 2026-12-04: a huge pet
-- at size 2.6 beside the owner took 40% of the default view and hid the guide arrows), at WALK_HZ,
-- until it leaves the line. Rev 72 (FOL-04, Studio 2026-12-05): a follower standing in a clear rest
-- slot (`resting`, FollowFormation.restsClear) never gets the big-on-screen fade
-- (FollowFormation.walkFade); the line and the camera inside it still fade it.
--
-- Cost: CHECK_HZ passes a second. Each follower's box is projected once against the kept screen
-- rectangle (8 corners) and only a box on it has its parts projected; a box wholly behind the face
-- plane skips the sight lines (none reaches behind it), else it is tested against every sight line and
-- only a box on one has its parts tested (FocusFrame.segmentHitsBox, no raycasts: follower parts are
-- CanQuery = false). Fades run on Heartbeat only while a value is changing.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FocusFrame = require(Shared.Logic.FocusFrame)
local FollowFormation = require(Shared.Logic.FollowFormation)
local PetDisplay = require(Shared.PetDisplay)
local IceController = require(script.Parent.Parent.Controllers.IceController)

local FocusClear = {}

FocusClear.FADE = 0.85 -- other players' characters in the view; followers on the chase line
FocusClear.HIDE = 1 -- followers in the thaw view
FocusClear.FADE_TIME = 0.15 -- seconds from shown to hidden (and back)
-- 20 passes a second: a follower that walks into the view is fully hidden within 0.2 s (one pass,
-- at most 0.05 s, plus the 0.15 s fade; FOL-03-AC4)
FocusClear.CHECK_HZ = 20
FocusClear.WALK_HZ = 10 -- passes a second outside the focus (walking: camera to character)
FocusClear.WALK_NEAR = 3 -- studs from the camera to a follower's box: hidden, not faded, while walking
FocusClear.WALK_AREA = 0.25 -- share of the screen a follower's box may cover while walking
FocusClear.WALK_BIG = 0.6 -- the fade of a follower over WALK_AREA (the world and arrows show through)
FocusClear.PROP_LIFT = 0.3 -- studs a prop must reach over the face's lowest edge to count
FocusClear.PROP_MOVE = 2 -- studs the camera moves before the prop candidates are queried again
FocusClear.PROP_REFRESH = 0.5 -- seconds: the candidates are queried again this often (parts streaming in)
-- other ice blocks on a sight line (round 8 S9): hidden, not ghosted; a ghost of another block's ice
-- and dark pet silhouette over the face reads as a second pet inside it
FocusClear.BLOCK_HIDE = 1

local player = Players.LocalPlayer

-- What a focus needs each pass: the character's head, torso and heater hand (nil while missing).
export type Body = () -> (Vector3?, Vector3?, Vector3?)

local face: FocusFrame.Face? = nil
local seamPts: { Vector3 } = {}
local bodyFn: Body? = nil
local runnerFn: (() -> Model?)? = nil
local walkOn = false
-- rev 72 (FOL-04): whether a follower model stands in a clear rest slot (FollowerController.start sets
-- it): such a follower is never given the walk's big-on-screen fade (FollowFormation.walkFade)
local restingFn: ((Model) -> boolean)? = nil
local conn: RBXScriptConnection? = nil
local acc = 0

type Fade = {
	target: number, -- where it is heading (0 shown)
	value: number, -- the modifier applied now
}
-- a Model (a follower, a character, a decor prop faded whole) or a world prop's BasePart -> its fade
local fades: { [Instance]: Fade } = {}
-- world props: the candidates near the sight lines (`propList`) and their fade units (round 9 S11: a
-- decor Model whole, else one part), which decor Models fade whole (FocusFrame.wholeProp, per focus), the
-- camera position they were queried from, what else the query leaves out (the focus's own models), and
-- surface guis turned off -> Enabled
local props: { BasePart } = {}
local units: { FocusFrame.PropUnit } = {}
local propFits: { [Instance]: boolean } = {}
local propEye: Vector3? = nil
local propAt = 0 -- os.clock() of the last query
local propSkip: { Instance } = {}
-- other ice blocks near the sight lines, found at the same refresh (round 8 S9), and the focused block's
-- hitbox (never one of them)
local blocks: { FocusFrame.Block } = {}
local focusBlock: BasePart? = nil
local surfSaved: { [SurfaceGui]: boolean } = {}
-- billboards turned off (a hidden model's, every follower's in focus) -> their MaxDistance before
local guiSaved: { [BillboardGui]: number } = {}
local forced: { [Model]: boolean } = {} -- own followers with no spot: hidden for the whole focus
local testOthers: { Model } = {} -- Studio checks: stand-ins treated like other players' characters
local stats = {
	passes = 0,
	tested = 0,
	partTests = 0,
	keepTests = 0,
	blockScans = 0,
	blockTests = 0,
	unitTests = 0,
}

local function setGui(d: BillboardGui, off: boolean)
	local saved = guiSaved[d]
	if off and saved == nil then
		guiSaved[d] = d.MaxDistance
		d.MaxDistance = 1e-3 -- nothing is that close to the camera (0 would mean no limit)
	elseif not off and saved ~= nil then
		d.MaxDistance = saved
		guiSaved[d] = nil
	end
end

local function isFollower(m: Model): boolean
	local folder = Workspace:FindFirstChild("Followers")
	return folder ~= nil and m.Parent == folder
end

-- A model's billboards are off while it is fully hidden, and a follower's for the whole focus.
local function guisOff(m: Model, fd: Fade?): boolean
	return (face ~= nil and isFollower(m)) or (fd ~= nil and fd.value >= 0.999 and fd.target >= 0.999)
end

local function setSurface(d: SurfaceGui, off: boolean)
	local saved = surfSaved[d]
	if off and saved == nil then
		surfSaved[d] = d.Enabled
		d.Enabled = false
	elseif not off and saved ~= nil then
		d.Enabled = saved
		surfSaved[d] = nil
	end
end

-- A decor prop faded whole (round 9 S11): a world Model with a PropKind attribute (never a follower or
-- a character).
local function decor(inst: Instance): boolean
	return inst:IsA("Model") and inst:GetAttribute("PropKind") ~= nil
end

local function apply(inst: Instance, f: Fade)
	local k = f.value
	-- a world prop: one part (itself, its decals, its surface lettering) or a decor Model whole (every
	-- part in it with theirs)
	local whole = decor(inst)
	if inst:IsA("BasePart") or whole then
		if inst:IsA("BasePart") then
			inst.LocalTransparencyModifier = k
		end
		for _, d in inst:GetDescendants() do
			if (whole and d:IsA("BasePart")) or d:IsA("Decal") or d:IsA("Texture") then
				(d :: any).LocalTransparencyModifier = k
			elseif d:IsA("SurfaceGui") then
				setSurface(d, k > 0)
			end
		end
		return
	end
	local m = inst :: Model
	local off = guisOff(m, f)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("ParticleEmitter") then
			(d :: any).LocalTransparencyModifier = k
		elseif k > 0 and d:IsA("Trail") and d.Enabled and d.Parent and d.Parent:HasTag(PetDisplay.TAG_AURORA) then
			-- Ribbons ignore the host's fade. Remove their history on the
			-- first faded frame. PetFxController reselects them once clear.
			d.Enabled = false
			d:Clear()
		elseif d:IsA("BillboardGui") then
			setGui(d, off)
		end
	end
end

local function tags(m: Model)
	local off = guisOff(m, fades[m])
	for _, d in m:GetDescendants() do
		if d:IsA("BillboardGui") then
			setGui(d, off)
		end
	end
end

local function want(m: Instance, target: number)
	local f = fades[m]
	if not f then
		-- nothing to fade outside the Workspace (a cached candidate that left it; audit 05c #6)
		if target <= 0 or not m:IsDescendantOf(Workspace) then
			return
		end
		f = { target = target, value = 0 }
		fades[m] = f
	end
	f.target = target
end

local function sightTargets(f: FocusFrame.Face): { Vector3 }
	local pts = FocusFrame.viewPoints(f)
	table.move(seamPts, 1, #seamPts, #pts + 1, pts)
	local body = bodyFn
	if body then
		local head, torso, hand = body()
		for _, p in { head, torso, hand } do
			if p then
				table.insert(pts, p)
			end
		end
		if hand then
			local beam = FollowFormation.beamPoints(f, hand)
			table.move(beam, 1, #beam, #pts + 1, pts)
		end
	end
	return pts
end
FocusClear.sightTargets = function(): { Vector3 }
	local f = face
	return if f then sightTargets(f) else {}
end

-- Whether `m` has a part on a segment from `eye` to any of `targets` (its box first).
local function onSight(m: Model, eye: Vector3, targets: { Vector3 }): boolean
	local ok, cf, size = pcall(function()
		return m:GetBoundingBox()
	end)
	if not ok then
		return false
	end
	local half = (size :: Vector3) / 2
	local box = cf :: CFrame
	local hit = false
	for _, pt in targets do
		if FocusFrame.segmentHitsBox(eye, pt, box, half) then
			hit = true
			break
		end
	end
	stats.tested += 1
	if not hit then
		return false
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			stats.partTests += 1
			local ph = d.Size / 2
			for _, pt in targets do
				if FocusFrame.segmentHitsBox(eye, pt, d.CFrame, ph) then
					return true
				end
			end
		end
	end
	return false
end

local function corners(cf: CFrame, size: Vector3, out: { Vector3 })
	local h = size / 2
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				table.insert(out, cf:PointToWorldSpace(Vector3.new(x * h.X, y * h.Y, z * h.Z)))
			end
		end
	end
end

local function screenRect(camera: Camera, pts: { Vector3 }): (Vector2?, Vector2?)
	local vp = camera.ViewportSize
	local aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9
	return FocusFrame.rect(camera.CFrame, camera.FieldOfView, aspect, pts)
end

-- The share of the screen (0..1) a box covers: its screen rectangle cut to the screen; a box reaching
-- behind the camera counts as the whole screen (it wraps round the view).
local function screenShare(camera: Camera, cf: CFrame, size: Vector3): number
	local pts: { Vector3 } = {}
	corners(cf, size, pts)
	local lo, hi = screenRect(camera, pts)
	if not (lo and hi) then
		return 1
	end
	local w = math.clamp(hi.X, -1, 1) - math.clamp(lo.X, -1, 1)
	local h = math.clamp(hi.Y, -1, 1) - math.clamp(lo.Y, -1, 1)
	return math.max(w, 0) * math.max(h, 0) / 4
end

-- The screen rectangle the thaw view keeps (min, max; -1..1): the block's face and back corners and the
-- local character's box (with its heater), on the camera now.
local function keepRect(camera: Camera, f: FocusFrame.Face): (Vector2?, Vector2?)
	local pts = FocusFrame.facePoints(f)
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			table.insert(pts, f.centre + f.u * a * f.hw + f.v * b * f.hh - f.n * f.depth)
		end
	end
	local c = player.Character
	if c then
		local ok, cf, size = pcall(function()
			return (c :: Model):GetBoundingBox()
		end)
		if ok then
			corners(cf :: CFrame, size :: Vector3, pts)
		end
	end
	return screenRect(camera, pts)
end

local function overlaps(alo: Vector2, ahi: Vector2, blo: Vector2, bhi: Vector2): boolean
	return alo.X < bhi.X and ahi.X > blo.X and alo.Y < bhi.Y and ahi.Y > blo.Y
end

-- Whether a drawn part of `m` shows inside lo..hi (its box first). A box reaching behind the camera is
-- left to the sight lines.
local function inKeep(m: Model, camera: Camera, lo: Vector2, hi: Vector2): boolean
	local ok, cf, size = pcall(function()
		return m:GetBoundingBox()
	end)
	if not ok then
		return false
	end
	local pts = {}
	corners(cf :: CFrame, size :: Vector3, pts)
	local blo, bhi = screenRect(camera, pts)
	stats.keepTests += 1
	if not blo or not bhi or not overlaps(blo, bhi, lo, hi) then
		return false
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local ppts = {}
			corners(d.CFrame, d.Size, ppts)
			local plo, phi = screenRect(camera, ppts)
			if plo and phi and overlaps(plo, phi, lo, hi) then
				return true
			end
		end
	end
	return false
end

-- Whether the model's box lies wholly behind the face plane (then no sight line can reach it).
local function behind(m: Model, f: FocusFrame.Face): boolean
	local ok, cf, size = pcall(function()
		return m:GetBoundingBox()
	end)
	if not ok then
		return false
	end
	return FollowFormation.planeReach(f, cf :: CFrame, size :: Vector3) < 0
end

-- The world props that may stand between `eye` and the face `f`: one spatial query over the box from
-- the camera to the face (with the face's diagonal round it), queried again when the camera has moved
-- PROP_MOVE studs or PROP_REFRESH seconds have passed (FocusFrame.propsDue). Characters, followers and
-- the focus's own models are left out, and so is anything FocusFrame.isProp turns down (the ground,
-- the block). Other ice blocks come from the tag list at the same refresh (round 8 S9,
-- FocusFrame.nearBlocks): their hitbox is invisible and their drawn parts are never queried. The
-- candidates are then grouped into fade units on `camera` now (round 9 S11, FocusFrame.propUnits: a
-- decor Model whole, its screen test against the face here and not per pass).
local function propList(camera: Camera, f: FocusFrame.Face, eye: Vector3, targets: { Vector3 })
	local now = os.clock()
	if not FocusFrame.propsDue(propEye, propAt, eye, now, FocusClear.PROP_MOVE, FocusClear.PROP_REFRESH) then
		return
	end
	propEye, propAt = eye, now
	table.clear(props)
	units = {}
	stats.blockScans += 1
	blocks = FocusFrame.nearBlocks(
		eye,
		f.centre,
		targets,
		CollectionService:GetTagged("IceBlock"),
		focusBlock,
		IceController.visualFor
	)
	local to = f.centre - eye
	local len = to.Magnitude
	if len < 1e-3 then
		return
	end
	local r = math.sqrt(f.hw * f.hw + f.hh * f.hh) + 1
	local skip: { Instance } = table.clone(propSkip)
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
	params.MaxParts = 256
	local box = CFrame.lookAt(eye + to / 2, f.centre)
	for _, part in Workspace:GetPartBoundsInBox(box, Vector3.new(2 * r, 2 * r, len + 2), params) do
		local size = part.Size
		if
			part.Transparency < 0.98
			and not part:IsA("Terrain")
			and FocusFrame.isProp(f, part.CFrame, size / 2, FocusClear.PROP_LIFT)
		then
			local model = part:FindFirstAncestorOfClass("Model")
			if not (model and model:FindFirstChildOfClass("Humanoid")) then
				table.insert(props, part)
			end
		end
	end
	local vp = camera.ViewportSize
	local aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9
	units = FocusFrame.propUnits(props, camera.CFrame, camera.FieldOfView, aspect, f, propFits)
end

local function followerModels(): { Model }
	local out: { Model } = {}
	local folder = Workspace:FindFirstChild("Followers")
	if folder then
		for _, m in folder:GetChildren() do -- FollowerController: one Model per follower
			if m:IsA("Model") then
				table.insert(out, m)
			end
		end
	end
	return out
end

local function pass()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	stats.passes += 1
	local eye = camera.CFrame.Position
	local now: { [Instance]: number } = {}
	local f = face
	if f then
		local targets = sightTargets(f)
		propList(camera, f, eye, targets)
		for _, u in units do
			stats.unitTests += 1
			if u.inst.Parent and FocusFrame.unitOnSight(eye, targets, u) then
				now[u.inst] = FocusClear.FADE
			end
		end
		for _, b in blocks do
			stats.blockTests += 1
			if b.model.Parent and FocusFrame.blockOnSight(eye, targets, b) then
				now[b.model] = FocusClear.BLOCK_HIDE
			end
		end
		local lo, hi = keepRect(camera, f)
		for _, m in followerModels() do
			tags(m)
			if
				forced[m]
				or (lo and hi and inKeep(m, camera, lo, hi))
				or (not behind(m, f) and onSight(m, eye, targets))
			then
				now[m] = FocusClear.HIDE
			end
		end
		for _, p in Players:GetPlayers() do
			local c = p.Character
			if p ~= player and c and onSight(c, eye, targets) then
				now[c] = FocusClear.FADE
			end
		end
		for _, c in testOthers do
			if c.Parent and onSight(c, eye, targets) then
				now[c] = FocusClear.FADE
			end
		end
	end
	-- walking: the camera to the character's head and torso (never in focus: the focus rules win)
	local character = player.Character
	if walkOn and not f and character then
		local head = character:FindFirstChild("Head")
		local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
		local targets: { Vector3 } = {}
		for _, part in { head, torso } do
			if part and part:IsA("BasePart") then
				table.insert(targets, part.Position)
			end
		end
		if #targets > 0 then
			for _, m in followerModels() do
				local cf, size = m:GetBoundingBox()
				local lp = cf:PointToObjectSpace(eye)
				local gap = Vector3.new(
					math.max(math.abs(lp.X) - size.X / 2, 0),
					math.max(math.abs(lp.Y) - size.Y / 2, 0),
					math.max(math.abs(lp.Z) - size.Z / 2, 0)
				)
				-- the camera in it or right next to it, on the line to the character, big on screen (each
				-- found only when the ones before it are not: the line and the screen share cost most);
				-- rev 72: a follower standing in a clear rest slot is never faded for its size
				local near = gap.Magnitude <= FocusClear.WALK_NEAR
				local onLine = not near and onSight(m, eye, targets)
				local resting = not near and not onLine and restingFn ~= nil and restingFn(m)
				local big = not near
					and not onLine
					and not resting
					and screenShare(camera, cf, size) > FocusClear.WALK_AREA
				local kind = FollowFormation.walkFade(near, onLine, big, resting)
				if kind == "hide" then
					now[m] = FocusClear.HIDE
				elseif kind == "fade" then
					now[m] = FocusClear.FADE
				elseif kind == "big" then
					now[m] = FocusClear.WALK_BIG
				end
			end
		end
	end
	local runner = runnerFn and runnerFn()
	if runner and runner.Parent then
		local ok, at = pcall(function(): Vector3
			return (runner :: Model):GetBoundingBox().Position
		end)
		if ok then
			for _, m in followerModels() do
				if now[m] == nil and onSight(m, eye, { at }) then
					now[m] = FocusClear.FADE
				end
			end
		end
	end
	for m, target in now do
		want(m, target)
	end
	for m, fd in fades do
		if now[m] == nil then
			fd.target = 0
		end
		if m.Parent then
			apply(m, fd) -- a respawned limb or a rebuilt follower part picks the value up too
		end
	end
end

local function step(dt: number)
	local rate = dt / FocusClear.FADE_TIME
	for m, fd in fades do
		-- a model or prop that left the Workspace (streamed out, removed) gets its own properties back
		-- before its record goes (Codex audit 2026-12-05c #6, FocusFrame.fadeTick)
		local write, drop = FocusFrame.fadeTick(fd, rate, m:IsDescendantOf(Workspace))
		if write then
			apply(m, fd)
		end
		if drop then
			fades[m] = nil
		end
	end
	acc += dt
	if acc >= 1 / (if face or runnerFn then FocusClear.CHECK_HZ else FocusClear.WALK_HZ) then
		acc = 0
		if face or runnerFn or walkOn then
			pass()
		end
	end
	if not face and not runnerFn and not walkOn and next(fades) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function run()
	acc = 1 -- check on the first frame
	if not conn then
		conn = RunService.Heartbeat:Connect(step)
	end
end

-- Thaw focus on `f`: `seams` the seam points in world space (FollowFormation.seamPoints), `body`
-- the character's head, torso and heater hand each pass.
-- `skip`: models of the focus itself a prop query leaves out (its drawn lines). `block`: the focused
-- block's hitbox; its drawn model is never hidden (round 8 S9 hides other blocks only).
function FocusClear.start(f: FocusFrame.Face, seams: { Vector3 }?, body: Body?, skip: { Instance }?, block: BasePart?)
	face = f
	seamPts = seams or {}
	bodyFn = body
	propSkip = skip or {}
	focusBlock = block
	propEye = nil
	table.clear(props)
	units = {}
	table.clear(propFits)
	blocks = {}
	run()
end

-- Focus left: every faded or hidden model and prop eases back to shown (`step`), the tags and
-- lettering come back.
function FocusClear.stop()
	face = nil
	seamPts = {}
	bodyFn = nil
	propSkip = {}
	focusBlock = nil
	propEye = nil
	table.clear(props)
	units = {}
	table.clear(propFits)
	blocks = {}
	table.clear(forced)
	for _, fd in fades do
		fd.target = 0
	end
	for d, saved in guiSaved do -- the tags come back (a hidden pet's with its fade)
		d.MaxDistance = saved
	end
	table.clear(guiSaved)
	for d, saved in surfSaved do -- a prop's lettering comes back with its fade; a removed one's at once
		if not d:IsDescendantOf(Workspace) then
			d.Enabled = saved
			surfSaved[d] = nil
		end
	end
end

-- An own follower with no spot behind the face: hidden until the focus ends (or `on` false).
function FocusClear.forceHide(m: Model, on: boolean)
	if on then
		forced[m] = true
		want(m, FocusClear.HIDE)
		run()
	else
		forced[m] = nil
	end
end

-- Walking (FOL-01): followers between the camera and the character fade (on from the start).
function FocusClear.walk(on: boolean)
	walkOn = on
	if on then
		run()
	end
end

-- Rev 72 (FOL-04, Studio 2026-12-05): `fn(model)` tells whether a follower stands in a clear rest slot
-- (FollowFormation.restsClear); the walk then never fades it for covering much of the screen. Nil: none.
function FocusClear.resting(fn: ((Model) -> boolean)?)
	restingFn = fn
end

-- The player's own chase: `runner` gives its drawn pet (nil ends the chase mode).
function FocusClear.chase(runner: (() -> Model?)?)
	runnerFn = runner
	if runner then
		run()
	else
		for m, fd in fades do
			if
				fd.target == FocusClear.FADE
				and m:IsA("Model")
				and not decor(m) -- a decor prop faded whole in the thaw view keeps its fade
				and not Players:GetPlayerFromCharacter(m)
			then
				fd.target = 0
			end
		end
	end
end

-- The thaw view now (FOL-03 checks): the face, the camera-independent sight targets.
-- Studio checks (FOL-03-AC4): models treated like other players' characters (a second client's
-- character cannot be placed from one client).
function FocusClear.setTestOthers(list: { Model })
	testOthers = list
end

function FocusClear.view(): FocusFrame.Face?
	return face
end

-- The modifier a model is at and heading to (checks), and pass counters.
function FocusClear.state(m: Model): (number, number)
	local fd = fades[m]
	return if fd then fd.value else 0, if fd then fd.target else 0
end

-- Pass counters; blockScans: tag list walks (one per prop refresh), blockTests: kept blocks tested,
-- unitTests: prop fade units tested (round 9 S11).
function FocusClear.stats(): {
	passes: number,
	tested: number,
	partTests: number,
	keepTests: number,
	blockScans: number,
	blockTests: number,
	unitTests: number,
}
	return table.clone(stats)
end

-- The world prop candidates of this focus now (checks).
function FocusClear.props(): { BasePart }
	return table.clone(props)
end

-- World props of this focus now (checks, BeamQA; round 9 S11): the fade units, the decor Models faded
-- whole (or heading there; `over`: one of their parts covered the face on screen at the last refresh)
-- and how many single parts (architecture) fade.
function FocusClear.propState(): { units: number, whole: { string }, over: { string }, parts: number }
	local whole, over, parts = {}, {}, 0
	for _, u in units do
		local fd = fades[u.inst]
		if fd and fd.target > 0 then
			if decor(u.inst) then
				table.insert(whole, u.inst.Name)
			else
				parts += 1
			end
		end
		if u.over then
			table.insert(over, u.inst.Name)
		end
	end
	return { units = #units, whole = whole, over = over, parts = parts }
end

-- Other ice blocks of this focus now (checks, BeamQA; round 8 S9): the kept ones near the sight lines
-- and the names of the drawn models hidden or heading there.
function FocusClear.blocks(): { near: number, hidden: { string } }
	local hidden = {}
	for _, b in blocks do
		local fd = fades[b.model]
		if fd and fd.target > 0 then
			table.insert(hidden, b.model.Name)
		end
	end
	return { near = #blocks, hidden = hidden }
end

-- The kept screen rectangle on the camera now (checks): min, max, or nil outside a focus.
function FocusClear.keep(): (Vector2?, Vector2?)
	local f, camera = face, Workspace.CurrentCamera
	if not f or not camera then
		return nil, nil
	end
	return keepRect(camera, f)
end

-- Whether a drawn part of `m` shows inside the kept rectangle now (checks; ignores its modifier).
function FocusClear.inKeep(m: Model): boolean
	local camera = Workspace.CurrentCamera
	local lo, hi = FocusClear.keep()
	return camera ~= nil and lo ~= nil and hi ~= nil and inKeep(m, camera, lo, hi)
end

return FocusClear
