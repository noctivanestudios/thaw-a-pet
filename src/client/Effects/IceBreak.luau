--!strict
-- The block breaking open (rev 66 thaw feel, GAME_SPEC §4 Thaw): when a block cracks, every client
-- that sees it throws a short burst of ice shards from it (a dozen anchored wedges flown by one
-- Heartbeat connection, no physics) with a sharp snap, then the existing escape-and-catch takes over.
-- Shards never collide, query or touch; everything is gone within the burst's life. Far blocks (beyond
-- RANGE studs from the camera) skip it. Spec rev 162b: the life is the block class's shard flight in
-- Config/Breakout, the same number the server holds the pet's runner still for (it bolts only after the
-- last shard is gone, plus a beat).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")
local Debris = game:GetService("Debris")

local Breakout = require(ReplicatedStorage:WaitForChild("Shared").Config.Breakout)
local Sfx = require(script.Parent.Sfx)

local IceBreak = {}

IceBreak.SHARDS = 12
IceBreak.LIFE = Breakout.SHARD_LONGEST -- seconds a shard flies when no class is given (Config/Breakout)
IceBreak.RANGE = 160 -- studs from the camera
IceBreak.GRAVITY = 60 -- studs/s^2 (a little floaty: the shards read as light ice)

type Shard = { part: BasePart, from: CFrame, vel: Vector3, spin: Vector3, size: Vector3, delay: number }

local live = 0 -- bursts running (QA: IceBreak.running)

-- Only the local final sweep records a contact. Replication can deliver another block's
-- crack first. Never lend that crack this contact, or clear a newer one on expiry.
type Contact = { part: BasePart, point: Vector3, normal: Vector3, tangent: Vector3, expires: number }
local pending: Contact? = nil
local CONTACT_LIFE = 0.8

function IceBreak.forget(part: BasePart)
	if pending and pending.part == part then
		pending = nil
	end
end

function IceBreak.mark(part: BasePart, point: Vector3, normal: Vector3, tangent: Vector3)
	local along = tangent - normal * tangent:Dot(normal)
	if along.Magnitude < 1e-3 or normal.Magnitude < 1e-3 then
		IceBreak.forget(part)
		return
	end
	local mark =
		{ part = part, point = point, normal = normal.Unit, tangent = along.Unit, expires = os.clock() + CONTACT_LIFE }
	pending = mark
	task.delay(CONTACT_LIFE, function()
		if pending == mark then
			pending = nil
		end
	end)
end

-- The first thin plate lifts exactly at the sweep. The rest hug the two edges,
-- starting on the nearer side first. Resolve gravity in the same camera plane
-- as the fan so even a downward-looking thaw camera never gets a shard in its lens.
local function peel(
	shard: Shard,
	k: number,
	mark: Contact,
	view: CFrame,
	center: Vector3,
	size: Vector3,
	unit: number,
	life: number,
	low: boolean,
	still: boolean
)
	local right, up = view.RightVector, view.UpVector
	local x = (mark.point - center):Dot(right)
	local side = if (if math.abs(x) < unit * 0.3 then mark.tangent:Dot(right) else x) < 0 then -1 else 1
	local pos = mark.point
	local rank = math.floor(k / 2)
	local twist = 0
	if k > 1 then
		if k % 2 == 1 then
			side = -side
		end
		local offset = shard.from.Position - center
		local width = math.min(size.X, size.Z)
		pos = center + right * (side * width * (0.29 + 0.03 * rank)) + up * offset:Dot(up)
		twist = shard.spin.X * 0.09
		shard.delay = life * (0.05 + 0.018 * rank + 0.022 * (k % 2))
	end
	shard.from = CFrame.fromMatrix(pos, mark.normal, mark.tangent) * CFrame.Angles(twist, 0, 0)
	shard.size = if k == 1
		then Vector3.new(0.32, 1.55, 1.1) * unit
		else Vector3.new(shard.size.X * 0.52, shard.size.Y, shard.size.Z)
	local travel = if still then 0 elseif low then 0.45 else 1
	-- Two large faces hinge away on either side of the pet. Keep the middle
	-- clear and the other nine chips smaller, with a few white glints.
	if travel == 1 and (k == 2 or k == 3) then
		local edge = center + right * (side * unit * 1.48) + up * (unit * 0.24)
		shard.from = CFrame.fromMatrix(edge, -view.LookVector * side, up)
		shard.size = Vector3.new(0.5, 3.15, 1.56) * unit
		shard.vel = (right * (side * 6.8) + up * 4.2) * unit
		shard.spin = Vector3.new(-2.5, side * 1.9, 0.4)
		shard.delay = 0
		return
	end
	local lift = if k == 1 then 10 + mark.tangent:Dot(up) * 4 else 10 + shard.spin.Y
	shard.vel = (right * side * (if k == 1 then 22 else 11 + rank * 1.65) + up * lift + view.LookVector * 2) * travel
	shard.spin = if still or low then Vector3.zero else Vector3.new(shard.spin.X, -side * 6, shard.spin.Z * 0.5)
end

-- A burst at a block (its hitbox CFrame and size), in the ice's colour and accent. `classId`: the block's
-- ice class (its shard flight, Config/Breakout); nil: the longest (Great Ice, Core Ice).
function IceBreak.play(
	cf: CFrame,
	size: Vector3,
	color: Color3,
	accent: Color3,
	classId: string?,
	part: BasePart?,
	lowFx: boolean?
)
	local life = Breakout.shardLife(classId)
	local mark = pending
	if part and mark and mark.part == part then
		pending = nil
		if os.clock() >= mark.expires then
			mark = nil
		end
	else
		mark = nil
	end
	local cam = Workspace.CurrentCamera
	if cam and (cam.CFrame.Position - cf.Position).Magnitude > IceBreak.RANGE then
		return
	end
	local view = if mark and cam then cam.CFrame else nil
	local still = GuiService.ReducedMotionEnabled
	local motion = if still then 0 elseif lowFx then 0.45 else 1
	local down = (if view then view.UpVector else Vector3.yAxis) * motion
	local rng = Random.new()
	local folder = Instance.new("Folder")
	folder.Name = "IceBreak"
	local shards: { Shard } = {}
	local unit = math.clamp(math.min(size.X, size.Y, size.Z) * 0.22, 0.35, 2.2)
	for k = 1, IceBreak.SHARDS do
		local p = Instance.new("WedgePart")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Glacier
		p.Color = if k % 3 == 0 then accent else color
		p.Transparency = 0.15
		local s = Vector3.new(
			unit * (0.5 + rng:NextNumber() * 0.7),
			unit * (0.6 + rng:NextNumber() * 0.9),
			unit * (0.3 + rng:NextNumber() * 0.5)
		)
		-- start somewhere in the block, fly out from its centre and up
		local offset = Vector3.new(
			(rng:NextNumber() - 0.5) * size.X * 0.8,
			(rng:NextNumber() - 0.3) * size.Y * 0.8,
			(rng:NextNumber() - 0.5) * size.Z * 0.8
		)
		local out = Vector3.new(offset.X, 0, offset.Z)
		out = if out.Magnitude > 1e-3 then out.Unit else Vector3.new(1, 0, 0)
		local speed = 10 + rng:NextNumber() * 12
		local from = cf
			* CFrame.new(offset)
			* CFrame.Angles(rng:NextNumber() * 6.28, rng:NextNumber() * 6.28, rng:NextNumber() * 6.28)
		local shard: Shard = {
			part = p :: BasePart,
			from = from,
			vel = cf:VectorToWorldSpace(out) * speed + Vector3.new(0, 14 + rng:NextNumber() * 10, 0),
			spin = Vector3.new(rng:NextNumber() - 0.5, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5) * 14,
			size = s,
			delay = 0,
		}
		if mark and view then
			peel(shard, k, mark, view, cf.Position, size, unit, life, lowFx == true, still)
			if k == 1 then
				p.Color = accent
			elseif motion == 1 and k % 4 == 0 then
				p.Color = accent:Lerp(Color3.new(1, 1, 1), 0.72)
				p.Material = Enum.Material.Neon
				shard.size *= 0.45
			end
			if shard.delay > 0 then
				p.Transparency = 1
			end
		elseif motion < 1 then
			shard.vel *= motion
			shard.spin = Vector3.zero
		end
		p.CFrame = shard.from
		p.Size = shard.size
		p.Parent = folder
		table.insert(shards, shard)
	end
	-- the snap, from where the block stood (a holder part that outlives the shards for the sound)
	local holder = Instance.new("Part")
	holder.Name = "IceBreakSound"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = cf
	holder.Parent = folder
	folder.Parent = Workspace
	Sfx.play("ice_shatter", holder, 0.06)
	live += 1
	local t0 = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		if t >= life or not folder.Parent then
			if conn then
				conn:Disconnect()
			end
			for _, s in shards do
				s.part:Destroy()
			end
			live -= 1
			return
		end
		local fade = math.clamp((t / life - 0.45) / 0.55, 0, 1)
		local shrink = 1 - 0.6 * fade
		for _, s in shards do
			if t < s.delay then
				continue
			end
			-- Focused: let the plates read before they fall. Distant bursts
			-- retain their full arc. Both end on the same chase beat.
			local age = (t - s.delay) * ((if view and motion == 1 then 0.43 else 0.9) / life)
			local pos = s.from.Position + s.vel * age - down * (IceBreak.GRAVITY * 0.5 * age * age)
			local rot = s.from.Rotation * CFrame.Angles(s.spin.X * age, s.spin.Y * age, s.spin.Z * age)
			s.part.CFrame = CFrame.new(pos) * rot
			s.part.Size = s.size * shrink
			s.part.Transparency = 0.15 + 0.85 * fade
		end
	end)
	Debris:AddItem(folder, 4) -- the sound holder; the shards are already gone by then
end

-- Bursts running now (Studio QA: nothing should stay behind).
function IceBreak.running(): number
	return live
end

return IceBreak
