--!strict
-- Wild contact is server-only. One lockout covers every runner and CAT-06.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Encounter = require(Shared.Logic.EncounterLogic)
local Crossing = require(Shared.Logic.WildCrossing)
local Snapshot = require(Shared.Logic.SnapshotLogic)
local Pets = require(Shared.Config.Pets)
local Archetypes = require(Shared.Config.Archetypes)
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local CatchLogic = require(Shared.Logic.CatchLogic)
local ZoneLogic = require(Shared.Logic.ZoneLogic)
local HazardLogic = require(Shared.Logic.HazardLogic)
local Movement = require(script.Parent.Movement)
local Hearts = require(script.Parent.Hearts)
local Ragdoll = require(script.Parent.Ragdoll)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Encounters = {}

export type State = {
	move: Encounter.Move,
	tracks: boolean,
	count: number,
	nextAt: number,
	lane: Encounter.Lane?,
	target: Model?,
}

function Encounters.new(species: string, size: number, style: string): State?
	local move = Encounter.move(species, size, style)
	if not move then
		return nil
	end
	return { move = move, tracks = Crossing.tracks(species), count = 0, nextAt = 0, lane = nil, target = nil }
end

local function body(
	player: Player,
	position: Vector3?,
	biome: string,
	now: number,
	immunity: { [Player]: number },
	panels: { [Player]: boolean }
): (BasePart?, Vector3?)
	local char = player.Character
	if
		not char
		or not position
		or now < (immunity[player] or 0)
		or panels[player]
		or player:GetAttribute("Trading")
		or Movement.isStunned(player)
		or char:GetAttribute("Invulnerable")
		or char:FindFirstChildOfClass("ForceField")
		or ZoneLogic.areaAt(position) ~= biome
	then
		return nil, nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if
		not root
		or not root:IsA("BasePart")
		or root.Anchored
		or not hum
		or hum.Health <= 0
		or hum.PlatformStand
		or hum.Sit
	then
		return nil, nil
	end
	local hip = if hum.RigType == Enum.HumanoidRigType.R6 then HazardLogic.R6_HIP else hum.HipHeight
	return root, HazardLogic.feet(position, root.Size.Y, hip)
end

local function safe(at: Vector3, w: CatchLogic.World, boxes: { HazardLogic.Area }): boolean
	if w.slick and w.slick(at.X, at.Z) then
		return false
	end
	for _, box in boxes do
		if CatchLogic.boxGap(box, at) < 8 then
			return false
		end
	end
	return true
end

-- An impulse on the client-owned root alone can disappear as the joints split.
-- Own the mechanism briefly and give each distinct body assembly the same delta-v.
local function launch(char: Model, root: BasePart, velocity: Vector3)
	if not root:CanSetNetworkOwnership() then
		return
	end
	local auto, previous = root:GetNetworkOwnershipAuto(), root:GetNetworkOwner()
	root:SetNetworkOwner(nil)
	task.delay(0.25, function()
		if root.Parent ~= char or not root:CanSetNetworkOwnership() or root:GetNetworkOwner() then
			return
		end
		if auto or (previous and previous.Parent ~= Players) then
			root:SetNetworkOwnershipAuto()
		else
			root:SetNetworkOwner(previous)
		end
	end)
	local seen: { [BasePart]: boolean } = {}
	for _, limb in char:GetChildren() do
		if limb:IsA("BasePart") then
			local assembly = limb.AssemblyRootPart
			if assembly and not seen[assembly] and assembly:IsDescendantOf(char) then
				seen[assembly] = true
				local mass = assembly.AssemblyMass
				if mass > 0 and mass < math.huge then
					assembly:ApplyImpulse(velocity * mass)
				end
			end
		end
	end
end

local function contact(
	player: Player,
	owner: Player,
	checked: Vector3?,
	biome: string,
	w: CatchLogic.World,
	lane: Encounter.Lane,
	start: number,
	pos: Vector3,
	move: Encounter.Move,
	now: number,
	immunity: { [Player]: number },
	panels: { [Player]: boolean },
	boxes: { HazardLogic.Area },
	harmless: boolean?
)
	local char = player.Character
	if not char then
		return
	end
	local at = checked
	if player ~= owner then
		local root = char:FindFirstChild("HumanoidRootPart")
		if
			not root
			or not root:IsA("BasePart")
			or (root.Position - pos).Magnitude > 14
			or not PlayerData.get(player)
		then
			return
		end
		if not Movement.canContact(player, root) then
			return
		end
		at = root.Position
	end
	local root, feet = body(player, at, biome, now, immunity, panels)
	if not root or not feet or not Encounter.contact(lane, start, feet, pos.Y) then
		return
	end
	local delta = Vector3.new(feet.X - pos.X, 0, feet.Z - pos.Z)
	local probe = w.probe
	if probe and delta.Magnitude > 0.01 and probe(pos, delta.Unit, delta.Magnitude) < delta.Magnitude then
		return
	end
	-- Bystanders take no damage and travel less far. Recovery follows the animal's size.
	local scale = if player == owner then 1 else 0.6
	local projected = feet + lane.direction * (move.impulse * scale * 0.45)
	if not safe(feet, w, boxes) or not safe(projected, w, boxes) or ZoneLogic.areaAt(projected) ~= biome then
		return
	end
	local mass = root.AssemblyMass
	if not (mass > 0 and mass < math.huge) then
		return
	end
	if move.fall > 0 and player == owner and not harmless then
		if not Hearts.hit(char, move.fall) then
			return
		end
	elseif move.fall > 0 then
		Ragdoll.fall(char, move.fall, false)
	end
	if move.fall > 0 then
		-- A lethal hit has already zeroed Health, so stun skips the dead rig.
		Movement.stun(player, move.fall, "knockdown")
	end
	launch(char, root, (lane.direction * move.impulse + Vector3.yAxis * move.lift) * scale)
	immunity[player] = now + move.fall + Encounter.IMMUNITY
	lane.hit = true
end

-- The passing animal has a replication marker only. It never enters the
-- reservation, catch, inventory, bestiary or reward pipelines.
export type Visitor = {
	part: BasePart,
	target: Model,
	lane: Encounter.Lane,
	runner: CatchLogic.Runner,
	move: Encounter.Move,
	started: number,
}

function Encounters.visit(
	player: Player,
	checked: Vector3,
	velocity: Vector3?,
	biome: string,
	species: string,
	prey: Vector3,
	w: CatchLogic.World,
	now: number,
	immunity: { [Player]: number },
	panels: { [Player]: boolean },
	boxes: { HazardLogic.Area },
	folder: Folder
): Visitor?
	local _, feet = body(player, checked, biome, now, immunity, panels)
	local char = player.Character
	local sp = Pets.listed(species)
	if not char or not sp or sp.biome ~= biome or not feet or not safe(feet, w, boxes) then
		return nil
	end
	local style = Archetypes.forSpecies(sp) or "runner"
	local move = Encounter.move(species, 1, style)
	if not move or move.kind ~= "tumble" then
		return nil
	end
	local lane = Crossing.plan(move, feet, prey, w, now, velocity)
	if not lane then
		return nil
	end
	local to = lane.from + lane.direction * lane.length
	if not safe(lane.from, w, boxes) or not safe(to, w, boxes) or not safe((lane.from + to) * 0.5, w, boxes) then
		return nil
	end
	local marker = Instance.new("Part")
	marker.Name = "WildCrossing"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanTouch = false
	marker.CanQuery = false
	marker.Transparency = 1
	marker.CFrame = CFrame.lookAlong(lane.from, lane.direction)
	marker:SetAttribute("Species", species)
	marker:SetAttribute("Variant", "normal")
	marker:SetAttribute("Size", 1)
	marker:SetAttribute("Archetype", style)
	marker:SetAttribute("Style", Archetypes.byId[style].style)
	marker:SetAttribute("Rarity", sp.rarity)
	marker:SetAttribute("Crossing", player.UserId)
	marker:SetAttribute("TrickOrigin", lane.from)
	marker:SetAttribute("TrickTo", to)
	marker:SetAttribute("TrickDur", Crossing.TELL)
	marker:SetAttribute("State", "rushTell")
	marker:SetAttribute("Pose", Snapshot.encode(Workspace:GetServerTimeNow(), lane.from, lane.direction, 0))
	CollectionService:AddTag(marker, "PetRunner")
	marker.Parent = folder
	return {
		part = marker :: BasePart,
		target = char,
		lane = lane,
		runner = CatchLogic.newRunner(lane.from, lane.direction),
		move = move,
		started = now,
	}
end

local function steer(
	lane: Encounter.Lane,
	part: BasePart,
	checked: Vector3,
	w: CatchLogic.World,
	boxes: { HazardLogic.Area },
	dt: number,
	now: number
)
	local dir = Crossing.aim(lane, checked, w, dt, now)
	if not dir then
		return
	end
	local to = lane.from + dir * lane.length
	if safe(to, w, boxes) and safe((lane.from + to) * 0.5, w, boxes) then
		lane.direction = dir
		part:SetAttribute("TrickTo", to)
	end
end

function Encounters.pass(
	v: Visitor,
	player: Player,
	checked: Vector3?,
	biome: string,
	w: CatchLogic.World,
	dt: number,
	now: number,
	immunity: { [Player]: number },
	panels: { [Player]: boolean },
	boxes: { HazardLogic.Area }
): boolean
	if player.Character ~= v.target or not checked or panels[player] or now - v.started > 3.2 then
		return false
	end
	local lane = v.lane
	if lane.phase == "rushRest" and now >= lane.untilTime then
		return false
	end
	steer(lane, v.part, checked, w, boxes, dt, now)
	local start = Encounter.advance(lane, v.runner, w, dt, now)
	local pos = v.runner.pos
	if start then
		local was = lane.hit
		for _, p in Players:GetPlayers() do
			contact(p, player, checked, biome, w, lane, start, pos, v.move, now, immunity, panels, boxes, true)
		end
		if lane.hit and not was then
			v.part:SetAttribute("RushImpact", 1)
		end
	end
	v.part.CFrame = CFrame.lookAlong(pos, v.runner.heading)
	v.part:SetAttribute("Pose", Snapshot.encode(Workspace:GetServerTimeNow(), pos, v.runner.heading, 0))
	v.part:SetAttribute("State", lane.phase)
	return true
end

function Encounters.step(
	s: State,
	owner: Player,
	biome: string,
	checked: Vector3?,
	r: CatchLogic.Runner,
	w: CatchLogic.World,
	style: string,
	dt: number,
	now: number,
	immunity: { [Player]: number },
	panels: { [Player]: boolean },
	boxes: { HazardLogic.Area },
	part: BasePart
): Encounter.Lane?
	local move, lane = s.move, s.lane
	if not lane then
		if not checked or not Encounter.ready(move, s.count, s.nextAt, r, w, now, dt) then
			return nil
		end
		local _, feet = body(owner, checked, biome, now, immunity, panels)
		if not feet then
			return nil
		end
		lane, s.nextAt = Encounter.plan(move, r, w, style, feet, now)
		if not lane then
			return nil
		end
		if not safe(feet, w, boxes) then
			s.nextAt = now + 0.35
			return nil
		end
		s.count += 1
		s.target = owner.Character
		s.lane = lane
	end
	if not lane then
		return nil
	end
	if owner.Character ~= s.target or not checked or (lane.phase == "rushRest" and now >= lane.untilTime) then
		s.lane, s.target = nil, nil
		CatchLogic.stunRecovery(r, style, w, 0.35)
		return nil
	end
	local target = s.target
	if target and move.fall > 0 and lane.phase ~= "rushRest" then
		Hearts.danger(target)
	end
	if s.tracks then
		steer(lane, part, checked, w, boxes, dt, now)
	end
	local start = Encounter.advance(lane, r, w, dt, now)
	if start then
		local hitBefore = lane.hit
		for _, player in Players:GetPlayers() do
			contact(player, owner, checked, biome, w, lane, start, r.pos, move, now, immunity, panels, boxes)
		end
		if lane.hit and not hitBefore then
			part:SetAttribute("RushImpact", s.count)
		end
	end
	return lane
end
return Encounters
