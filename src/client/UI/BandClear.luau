--!strict
-- While the thaw focus is on, world billboards whose screen box reaches into the top HUD band are
-- hidden for this player and shown again once they leave it or the focus ends (Studio check on a
-- phone 2026-12-04: "YOUR PEN" sat under the Coins pill, a Core block's rarity tag likewise). So are
-- billboards whose screen box overlaps the traced face (TRC-02 Studio gate 2026-12-05 P3: another
-- block's name tag sat over the face on a 667 x 375 phone), whatever their distance (round 6 S4: the
-- rule is FocusFrame.boardHides). So are the billboards on the local player's own character for the
-- whole focus (round 8, TRC-02 close gate S10: after a Divine catch the player's own name and title
-- tag floated large beside the face; owner: minimal player text).
-- BeamController calls start on focus enter, update every frame and stop on exit. It hides through
-- BillboardGui.PlayerToHideFrom (local to this client), never through Enabled, which other
-- controllers toggle.
--
-- Cost (Codex audit 2026-12-04, 3.5): the billboards are kept in a registry built once per session
-- (one Workspace scan on the first focus, then DescendantAdded / DescendantRemoving), and a pass
-- over them runs only when something changed: the band, the focus framing, the viewport or field
-- of view, a billboard added or removed, or RECHECK seconds since the last pass (moving adornees,
-- Enabled toggled elsewhere). A settled focus frame costs a few comparisons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FocusFrame = require(ReplicatedStorage:WaitForChild("Shared").Logic.FocusFrame)

local BandClear = {}

BandClear.RECHECK = 0.25 -- seconds: a pass at least this often while nothing else changes

local player = Players.LocalPlayer
-- the registry: every BillboardGui under the watched root (Workspace), kept for the session
local guis: { [BillboardGui]: boolean } = {}
-- billboard -> its PlayerToHideFrom before this hid it (false: none)
local hidden: { [BillboardGui]: Instance | false } = {}
local watched: Instance? = nil
local conns: { RBXScriptConnection } = {}
local active = false
local focusedBlock: BasePart? = nil
local lastOtherIce = 0
local dirty = true -- the registry changed since the last pass
local scans, passes = 0, 0 -- full root scans and update passes (stats, tests)
local lastBand, lastUnder, lastTop, lastOver, lastOwn = 0, 0, math.huge, 0, 0
local lastView: CFrame? = nil
local lastFace: FocusFrame.Face? = nil
local lastSize, lastFov, lastPass = Vector2.zero, 0, -math.huge

-- Shows a billboard this hid (one hidden by anything else stays hidden).
local function show(gui: BillboardGui)
	local before = hidden[gui]
	if before == nil then
		return
	end
	hidden[gui] = nil
	if gui.PlayerToHideFrom == player then
		gui.PlayerToHideFrom = if before then before else nil :: any
	end
end

local function track(inst: Instance)
	if inst:IsA("BillboardGui") then
		guis[inst] = true
		dirty = true
	end
end

-- A billboard leaving the root: dropped from the registry, and shown again if this hid it (it may be
-- pooled and come back).
local function untrack(inst: Instance)
	if inst:IsA("BillboardGui") and guis[inst] then
		guis[inst] = nil
		show(inst)
		dirty = true
	end
end

-- Builds the registry for `root` once; later focus entries reuse it.
local function watch(root: Instance)
	if watched == root then
		return
	end
	for _, c in conns do
		c:Disconnect()
	end
	for gui in hidden do
		show(gui)
	end
	table.clear(guis)
	table.clear(hidden)
	watched = root
	scans += 1
	for _, inst in root:GetDescendants() do
		track(inst)
	end
	conns = { root.DescendantAdded:Connect(track), root.DescendantRemoving:Connect(untrack) }
	dirty = true
end

-- The world point a billboard hangs at, or nil when it is not in the world.
local function anchor(gui: BillboardGui): Vector3?
	local a = gui.Adornee or gui.Parent
	if a == nil or not a:IsDescendantOf(Workspace) then
		return nil
	elseif a:IsA("BasePart") then
		return a.Position
	elseif a:IsA("Attachment") then
		return a.WorldPosition
	elseif a:IsA("Model") then
		return (a:GetBoundingBox()).Position
	end
	return nil
end

-- Whether `gui` hangs on the local player's character (parented or adorned there; round 8 S10: the
-- TitleController tag on the head). None in the server's copy (no LocalPlayer).
local function own(gui: BillboardGui): boolean
	local c = player and player.Character
	if not c then
		return false
	end
	if gui:IsDescendantOf(c) then
		return true
	end
	local a: Instance? = gui.Adornee -- nil when unset (the definitions type it as always set)
	return if a then a:IsDescendantOf(c) else false
end

-- Whether `gui` hides seen from the focus framing `cf` (FocusFrame.boardHides: under the band, over
-- the face's px box flo..fhi or on the own character), whether it is over the face, and its box's top
-- edge (nil: not in the world or behind the camera). Round 6 (Studio QA S4): neither its MaxDistance
-- nor Enabled is consulted. The engine drew a chip with MaxDistance 70 that stood 76 studs from the
-- camera (60 from Camera.Focus), so a guess at "drawn" left it over the face; hiding one the engine
-- does not draw changes nothing, and one Enabled again by its controller is already hidden.
local function judge(
	cam: Camera,
	cf: CFrame,
	gui: BillboardGui,
	band: number,
	flo: Vector2?,
	fhi: Vector2?,
	mine: boolean
): (boolean, boolean, number?)
	local at = anchor(gui)
	if not at then
		return mine, false, nil
	end
	return FocusFrame.boardHides(
		cf,
		cam.FieldOfView,
		cam.ViewportSize,
		at + gui.StudsOffsetWorldSpace,
		gui.StudsOffset,
		gui.Size,
		gui.SizeOffset,
		band,
		flo,
		fhi,
		mine
	)
end

-- Focus entered: the registry (built on the first call; `root` is Workspace outside tests) is checked
-- on the next update.
function BandClear.start(root: Instance?, block: BasePart?)
	BandClear.stop()
	watch(root or Workspace)
	focusedBlock = block
	active = true
	dirty = true
end

-- Hides the billboards reaching above `band` (viewport px: the HUD band's bottom edge) or over the
-- traced `face` seen from the focus framing `view`, and shows the ones that left them. Skipped while
-- nothing changed (see header).
function BandClear.update(band: number, view: CFrame, face: FocusFrame.Face?)
	local cam = Workspace.CurrentCamera
	if not cam or not active then
		return
	end
	local now = os.clock()
	local size, fov = cam.ViewportSize, cam.FieldOfView
	if
		not dirty
		and band == lastBand
		and view == lastView
		and face == lastFace
		and size == lastSize
		and fov == lastFov
		and now - lastPass < BandClear.RECHECK
	then
		return
	end
	dirty, lastView, lastFace, lastSize, lastFov, lastPass = false, view, face, size, fov, now
	passes += 1
	lastOtherIce = 0
	lastBand, lastUnder, lastTop, lastOver, lastOwn = band, 0, math.huge, 0, 0
	local flo, fhi
	if face then
		flo, fhi = FocusFrame.pxRect(view, fov, size, FocusFrame.facePoints(face))
	end
	for gui in guis do
		if not gui:IsDescendantOf(watched :: Instance) then
			guis[gui] = nil -- left without DescendantRemoving (should not happen): drop it the same way
			show(gui)
			continue
		end
		local mine = own(gui)
		local under, over, y = judge(cam, view, gui, band, flo, fhi, mine)
		if y then
			lastTop = math.min(lastTop, y)
		end
		if over then
			lastOver += 1
		end
		if mine then
			lastOwn += 1
		end
		if under then
			lastUnder += 1
		end
		-- Other ice chips can overlap one another beyond the traced face.
		-- Include streamed chips in this same pass. Leave unrelated boards
		-- and the focused block subject to the existing framing rules.
		if focusedBlock and gui.Adornee ~= focusedBlock and gui:GetAttribute("IceBlockChip") == true then
			lastOtherIce += 1
			under = true
		end
		if under and hidden[gui] == nil and gui.PlayerToHideFrom ~= player then
			hidden[gui] = gui.PlayerToHideFrom or false
			gui.PlayerToHideFrom = player
		elseif not under and hidden[gui] ~= nil then
			show(gui)
		end
	end
end

-- What it tracks and hides now, the last band, and how often it scanned the root and ran a pass
-- (BeamQA "state", tests).
function BandClear.stats(): {
	tracked: number,
	otherIce: number, -- chips belonging to blocks outside focus
	hidden: number,
	band: number,
	under: number, -- hidden now: under the band, over the face or on the own character
	over: number, -- over the face
	own: number, -- on the local player's character (round 8 S10)
	top: number,
	scans: number,
	passes: number,
}
	local tracked, n = 0, 0
	for _ in guis do
		tracked += 1
	end
	for _ in hidden do
		n += 1
	end
	return {
		tracked = tracked,
		otherIce = lastOtherIce,
		hidden = n,
		band = lastBand,
		under = lastUnder,
		over = lastOver,
		own = lastOwn,
		top = lastTop,
		scans = scans,
		passes = passes,
	}
end

-- Whether the thaw focus runs this now (B68 D7: FollowerController leaves follower tags to it then).
function BandClear.isActive(): boolean
	return active
end

-- Focus left: shows every billboard this hid. The registry stays (its two connections only file
-- billboards), so the next focus entry does not scan the root again.
function BandClear.stop()
	active = false
	focusedBlock = nil
	lastOtherIce = 0
	for gui in hidden do
		show(gui)
	end
	table.clear(hidden)
	lastView, lastFace = nil, nil
end

return BandClear
