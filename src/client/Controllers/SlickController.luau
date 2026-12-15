--!strict
-- Slick ice drift for the local character (GAME_SPEC R32, ZON-08, spec rev 73).
--
-- On a Polar slick sheet the character keeps momentum: each frame its horizontal velocity moves
-- towards what the player asks for by at most SlickLogic.ACCEL studs/s² and never exceeds the walk
-- speed the server set (Systems/Movement), so the R21 server movement check never sees more than a
-- normal walk. The sheets come from each zone's IceField (Logic/SlickLogic, the same layout the world
-- builder and Systems/Catch use), once the world has built them; nothing is sent to the server.
--
-- How: after the default ControlModule turns input into Humanoid.MoveDirection (RenderPriority.Input)
-- and before the frame's physics, at RenderPriority.Character + 1, the drifted velocity replaces the
-- input: Humanoid.WalkSpeed = its length (never above the server's value) and Humanoid:Move(its
-- direction). Off the ice, or in the air, the server's WalkSpeed is put back and input is untouched.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic)
local SlickLogic = require(Shared.Logic.SlickLogic)
local ProfileController = require(script.Parent.ProfileController)

local SlickController = {}
SlickController.order = 60

local STEP_NAME = "SlickDrift"
local MIN_SPEED = 0.05 -- studs/s: below this the character stands

local player = Players.LocalPlayer
local sheets: { SlickLogic.Sheet } = {}
local seen: { [Instance]: boolean } = {}

local onIce = false
local velocity = Vector3.zero
local base: number? = nil -- the server's WalkSpeed while drifting
local written: number? = nil -- the WalkSpeed this controller last wrote

-- Zones whose sheets the world has not built yet (no invisible ice: SlickLogic.FOLDER), rechecked
-- every RECHECK seconds.
local RECHECK = 1
local pending: { { inst: Instance, sheets: { SlickLogic.Sheet } } } = {}
local recheckIn = 0

local function built(inst: Instance): boolean
	local area = inst.Parent
	local folder = area and area:FindFirstChild(SlickLogic.FOLDER)
	return folder ~= nil and folder:FindFirstChildWhichIsA("BasePart", true) ~= nil
end

local function addField(inst: Instance)
	if seen[inst] then
		return
	end
	local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
	if not field then
		return
	end
	seen[inst] = true
	local zoneSheets = SlickLogic.forZone(field)
	if #zoneSheets == 0 then
		return
	end
	if not built(inst) then
		table.insert(pending, { inst = inst, sheets = zoneSheets })
		return
	end
	for _, s in zoneSheets do
		table.insert(sheets, s)
	end
end

local function recheck(dt: number)
	recheckIn -= dt
	if recheckIn > 0 then
		return
	end
	recheckIn = RECHECK
	for i = #pending, 1, -1 do
		local item = pending[i]
		if item.inst.Parent == nil then
			table.remove(pending, i)
		elseif built(item.inst) then
			table.remove(pending, i)
			for _, s in item.sheets do
				table.insert(sheets, s)
			end
		end
	end
end

local function leave(h: Humanoid?)
	if onIce and h and base and written and h.WalkSpeed == written then
		h.WalkSpeed = base
	end
	onIce = false
	base = nil
	written = nil
end

local function step(dt: number)
	if #pending > 0 then
		recheck(dt)
	end
	local character = player.Character
	local h = character and character:FindFirstChildOfClass("Humanoid")
	local root = h and h.RootPart
	if not h or not root or h.Health <= 0 or #sheets == 0 then
		leave(h)
		return
	end
	local p = root.Position
	local grounded = h.FloorMaterial ~= Enum.Material.Air
	if not grounded or not SlickLogic.on(sheets, p.X, p.Z) then
		leave(h)
		return
	end
	if not onIce then
		onIce = true
		local v = root.AssemblyLinearVelocity
		velocity = Vector3.new(v.X, 0, v.Z)
		base = h.WalkSpeed
	elseif written and h.WalkSpeed ~= written then
		base = h.WalkSpeed -- the server changed the walk speed (Boots, a boost) while drifting
	end
	local walk = base or h.WalkSpeed
	local want = h.MoveDirection * walk
	-- Sure-foot (R38, Systems/Bonuses): the server's slick limit in the synced state, else ACCEL
	local accel = ProfileController.state.slickAccel
	velocity = SlickLogic.drift(velocity, want, walk, dt, if type(accel) == "number" then accel else nil)
	local speed = velocity.Magnitude
	if speed < MIN_SPEED then
		velocity = Vector3.zero
		h:Move(Vector3.zero, false)
		return
	end
	written = speed
	h.WalkSpeed = speed
	h:Move(velocity / speed, false)
end

function SlickController.init()
	for _, inst in CollectionService:GetTagged("IceField") do
		addField(inst)
	end
	CollectionService:GetInstanceAddedSignal("IceField"):Connect(addField)
	player.CharacterAdded:Connect(function()
		onIce = false
		base = nil
		written = nil
		velocity = Vector3.zero
	end)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Character.Value + 1, step)
end

return SlickController
