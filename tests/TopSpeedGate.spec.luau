--!strict
-- Spec rev 100 (Speed 0..48, 64 studs/s at the top) against the zone gates (integration pass 3): a
-- running jump at the top Speed must not carry a player into a zone they have not unlocked. Humanoid
-- jumps set the vertical speed from JumpHeight or JumpPower only, so walking faster lengthens a jump
-- (about 35 studs at 64, 39 with a full Sure-foot line) but never raises it.
-- Pure: the jump in both Humanoid modes at the engine defaults (JumpHeight 7.2, JumpPower 50, gravity
-- 196.2), the Seal against the jump, the boundary lid and one physics step, and the server's R13
-- presence decision for every landing one jump past a locked zone's seal.
-- World (offline with --dom, or Studio): inside every gate passage nothing a player can stand on, even
-- with jumps of a top-speed length between surfaces, lets a jump top the Seal.
-- Engine (Play with a player): a server-owned rig with the place's jump settings measures the running
-- jump at the top speed against the built Seals, and the 1 Hz presence check returns a player at Speed
-- 48 who stands one measured jump inside a locked zone.

local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

-- The Workspace, looked up when a test needs it (plain Lune has none; --dom and Studio do).
local function workspaceOf(): Instance
	return game:GetService("Workspace")
end
local Biomes = require(Shared.Config.Biomes) :: any
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local HubLayout = require(Shared.HubLayout) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any

-- engine defaults (Creator Docs: Workspace.Gravity, StarterPlayer.CharacterJumpHeight / JumpPower)
local GRAVITY = 196.2
local JUMP_HEIGHT = 7.2
local JUMP_POWER = 50
local FRAME = 1 / 60 -- the slowest step a character moves in (physics itself steps at 240 Hz)

type Jump = { apex: number, air: number, across: number }

-- A jump from flat ground with take-off speed `v0` (studs/s up) at walk speed `walk`.
local function jumpOf(v0: number, walk: number): Jump
	local air = 2 * v0 / GRAVITY
	return { apex = v0 * v0 / (2 * GRAVITY), air = air, across = walk * air }
end

-- The higher and longer of the two Humanoid jump modes at `walk`.
local function worstJump(walk: number): Jump
	local byHeight = jumpOf(math.sqrt(2 * GRAVITY * JUMP_HEIGHT), walk)
	local byPower = jumpOf(JUMP_POWER, walk)
	return {
		apex = math.max(byHeight.apex, byPower.apex),
		air = math.max(byHeight.air, byPower.air),
		across = math.max(byHeight.across, byPower.across),
	}
end

-- Top walk speeds: Speed 48 alone, and with a full Sure-foot follower line (the only walkSpeed modifier).
local function topSpeeds(): (number, number)
	local top = EconomyLogic.walkSpeed(Economy.BOOTS_MAX)
	return top, top * (1 + EconomyData.skills.sureFoot.walkCap)
end

local function worldBuilders(): any?
	local folder = ServerStorage:FindFirstChild("WorldBuilders")
	if not folder then
		return nil
	end
	local ok, mods = pcall(function()
		return {
			World = require(folder:WaitForChild("World")) :: any,
			Bounds = require(folder:WaitForChild("Bounds")) :: any,
			Biome = require(folder:WaitForChild("Biome")) :: any,
		}
	end)
	return if ok then mods else nil
end

type Box = { part: BasePart, lo: Vector3, hi: Vector3, solid: boolean }

local function same(a: Vector3?, b: Vector3?): boolean
	return a ~= nil and b ~= nil and (a - b).Magnitude < 1e-6
end

local function gapXZ(a: Box, b: Box): number
	local gx = math.max(0, b.lo.X - a.hi.X, a.lo.X - b.hi.X)
	local gz = math.max(0, b.lo.Z - a.hi.Z, a.lo.Z - b.hi.Z)
	return math.sqrt(gx * gx + gz * gz)
end

-- Every Seal in `root`: one per locked-able zone (2..8), with the zone it guards.
local function seals(root: Instance): { { seal: BasePart, zone: any } }
	local out = {}
	for _, d in root:GetDescendants() do
		if d.Name == "Seal" and d:IsA("BasePart") and d.Parent and d.Parent.Name == "FrostBarrier" then
			local zoneId = d:GetAttribute("Zone")
			local zone = if type(zoneId) == "string" then Biomes.get(zoneId) else nil
			if zone then
				table.insert(out, { seal = d, zone = zone })
			end
		end
	end
	return out
end

-- An unturned block: its box is its shape, so it fills everything its box covers.
local function boxShaped(p: BasePart): boolean
	if not (p:IsA("Part") and p.Shape == Enum.PartType.Block) then
		return false
	end
	local cf = p.CFrame
	for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
		if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.999 then
			return false
		end
	end
	return true
end

-- Whether any of `b`'s top can be stood on: false when unturned blocks resting on it (or rising through
-- it) cover the whole top, sampled every half stud. World lint debt 2026-12-09: the Polar wall's face
-- (world/WallCreep, rebuilt as one layer of flush blocks in 008d148) stacks blocks whose tops (7.5, 10,
-- 17.5) lie inside the wall, and the passage check read them as a stair to the gate's lintel and the
-- wall crests ("NECrest1Snow (top 40.8) reaches 48.3"). A top that is buried is not a floor. Only unturned
-- blocks cover (a turned part's or a wedge's box is larger than its shape), so the check stays on the
-- safe side.
local function exposedTop(b: Box, near: { Box }): boolean
	local y = b.hi.Y
	local cover: { Box } = {}
	for _, c in near do
		if
			c ~= b
			and c.solid
			and c.lo.Y <= y + 0.05
			and c.hi.Y > y + 0.05
			and c.lo.X < b.hi.X
			and c.hi.X > b.lo.X
			and c.lo.Z < b.hi.Z
			and c.hi.Z > b.lo.Z
		then
			table.insert(cover, c)
		end
	end
	if #cover == 0 then
		return true
	end
	local nx = math.max(2, math.ceil((b.hi.X - b.lo.X) / 0.5) + 1)
	local nz = math.max(2, math.ceil((b.hi.Z - b.lo.Z) / 0.5) + 1)
	for i = 0, nx - 1 do
		local x = b.lo.X + 0.05 + (b.hi.X - b.lo.X - 0.1) * i / (nx - 1)
		for j = 0, nz - 1 do
			local z = b.lo.Z + 0.05 + (b.hi.Z - b.lo.Z - 0.1) * j / (nz - 1)
			local covered = false
			for _, c in cover do
				if x >= c.lo.X and x <= c.hi.X and z >= c.lo.Z and z <= c.hi.Z then
					covered = true
					break
				end
			end
			if not covered then
				return true
			end
		end
	end
	return false
end

-- Problems of the gate passages in `root` for a jump that rises `up` studs and spans `across`: a surface
-- inside a passage (between the two zones' edges, the seal's width plus 6 studs either side) reachable
-- from the passage floor by such jumps, from which one more jump tops the seal. A part whose whole top
-- is buried under blocks resting on it is no surface (exposedTop).
local function passageProblems(root: Instance, Bounds: any, up: number, across: number): ({ string }, number)
	local bad: { string } = {}
	local found = 0
	local parts: { Box } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and d.Name ~= "Seal" and not Bounds.isBoundary(d) then
			local lo, hi = Bounds.aabb(d)
			table.insert(parts, { part = d, lo = lo, hi = hi, solid = boxShaped(d) })
		end
	end
	for _, s in seals(root) do
		found += 1
		local seal, zone = s.seal, s.zone
		local prev = Biomes.list[zone.index - 1]
		local top = seal.Position.Y + seal.Size.Y / 2
		local floor = seal.Position.Y - seal.Size.Y / 2
		local x0 = seal.Position.X - seal.Size.X / 2 - 6
		local x1 = seal.Position.X + seal.Size.X / 2 + 6
		local z0, z1 = Biomes.entryZ(zone), Biomes.exitZ(prev)
		local inStrip: { Box } = {}
		local ux0, ux1, uz0, uz1 = x0, x1, z0, z1
		for _, b in parts do
			if b.hi.X > x0 and b.lo.X < x1 and b.hi.Z > z0 and b.lo.Z < z1 then
				table.insert(inStrip, b)
				ux0, ux1 = math.min(ux0, b.lo.X), math.max(ux1, b.hi.X)
				uz0, uz1 = math.min(uz0, b.lo.Z), math.max(uz1, b.hi.Z)
			end
		end
		-- the blocks that may bury a top in the strip (they can reach past it)
		local near: { Box } = {}
		for _, b in parts do
			if b.solid and b.hi.X > ux0 and b.lo.X < ux1 and b.hi.Z > uz0 and b.lo.Z < uz1 then
				table.insert(near, b)
			end
		end
		local open: { Box } = {}
		for _, b in inStrip do
			if exposedTop(b, near) then
				table.insert(open, b)
			end
		end
		inStrip = open
		local reached: { [Box]: boolean } = {}
		local queue: { Box } = {}
		for _, b in inStrip do
			if b.hi.Y <= floor + up then
				reached[b] = true
				table.insert(queue, b)
			end
		end
		local head = 1
		while head <= #queue do
			local a = queue[head]
			head += 1
			for _, b in inStrip do
				if not reached[b] and b.hi.Y <= a.hi.Y + up and gapXZ(a, b) <= across then
					reached[b] = true
					table.insert(queue, b)
				end
			end
		end
		local highest = floor
		local from = "the floor"
		for _, b in queue do
			if b.hi.Y > highest then
				highest = b.hi.Y
				from = b.part:GetFullName()
			end
		end
		if highest + up >= top - 0.5 then
			table.insert(
				bad,
				string.format(
					"%s seal top %.1f: a jump from %s (top %.1f) reaches %.1f",
					zone.id,
					top,
					from,
					highest,
					highest + up
				)
			)
		end
	end
	return bad, found
end

return function(t: any)
	t.test("rev 100 top speed: a running jump is longer, never higher; the Seal holds and is thick enough", function()
		local top, withSkills = topSpeeds()
		t.expect(top).toBe(64) -- owner-approved top (rev 100); this spec never lowers it
		local j64, jAll = worstJump(top), worstJump(withSkills)
		-- the coordinator's estimate of 33-35 studs at 64 holds for both jump modes
		t.expect(`{j64.across >= 32 and j64.across <= 35}`).toBe("true")
		t.expect(`{jAll.across < 39}`).toBe("true")
		-- the rise does not depend on the walk speed
		t.expect(worstJump(16).apex).toBe(j64.apex)
		t.expect(math.abs(j64.apex - JUMP_HEIGHT) < 1e-9).toBe(true)
		local W = worldBuilders()
		if W then
			-- the jump the world was built for still covers the rise
			t.expect(j64.apex <= W.Bounds.REACH_UP).toBe(true)
			-- the Seal rises past the boundary lid over the gate (no gap between them) and far above a jump
			t.expect(W.Biome.SEAL_HEIGHT >= W.Bounds.GATE_TOP).toBe(true)
			t.expect(`{W.Biome.SEAL_HEIGHT - jAll.apex >= 20}`).toBe("true")
			-- one 60 Hz frame at the top speed moves 1.2 studs: two frames still end inside the 4-stud Seal
			t.expect(`{withSkills * FRAME * 2 < W.Biome.SEAL_THICK}`).toBe("true")
			-- boundary walls rise far above any jump from the highest wall top
			t.expect(W.Bounds.TOP > 60 + jAll.apex).toBe(true)
		end
	end)

	t.test("rev 100 top speed: every landing one jump past a locked seal is sent back by R13", function()
		local _, withSkills = topSpeeds()
		local reach = worstJump(withSkills).across
		local home = HubLayout.base(1).spawn.Position
		for k = 2, #Biomes.list do
			local zone = Biomes.list[k]
			local open: { [string]: boolean } = {}
			for i = 1, k - 1 do
				open[Biomes.list[i].id] = true
			end
			local safe = HubLayout.zoneArrival(Biomes.list[k - 1].id).Position
			local gate = ZoneLogic.gateZ(k)
			local inside = 0
			-- every spot from the seal to one jump (+ 20 studs of run-out) past it
			for d = 0, math.ceil(reach) + 20 do
				local pos = Vector3.new(zone.origin.X, 3, gate - d)
				local area = ZoneLogic.areaAt(pos)
				t.expect(`{k}:{d}:{area == nil or area == zone.id}`).toBe(`{k}:{d}:true`)
				local target, last = ZoneLogic.presence(pos, open, safe, home)
				if area == zone.id then
					inside += 1
					t.expect(`{k}:{d}:{ZoneLogic.allowed(pos, open)}`).toBe(`{k}:{d}:false`)
					t.expect(`{k}:{d}:{same(target, safe)}`).toBe(`{k}:{d}:true`)
				else
					-- the rest of the border passage: allowed, never kept as a spot to return to
					t.expect(`{k}:{d}:{target == nil and same(last, safe)}`).toBe(`{k}:{d}:true`)
				end
			end
			-- one jump from the seal lands inside the locked zone (so R13 is what keeps it locked)
			t.expect(`{k}:{inside > 0 and ZoneLogic.areaAt(Vector3.new(zone.origin.X, 3, gate - reach)) == zone.id}`)
				.toBe(`{k}:true`)
		end
	end)

	t.test("rev 100 top speed: no surface in a gate passage lets a top-speed jump clear the Seal", function()
		local W = worldBuilders()
		if not W then
			t.skip("needs the world builders (lune --dom or Studio)")
		end
		local _, withSkills = topSpeeds()
		local jump = worstJump(withSkills)
		local root: Instance? = if RunService:IsRunning() then workspaceOf():FindFirstChild("World") else nil
		if not root then
			local ok, built = pcall(function()
				return (W :: any).World.buildDetached()
			end)
			if not ok then
				t.skip(`world build unavailable here: {built}`)
			end
			root = built
		end
		local bad, found = passageProblems(root :: Instance, (W :: any).Bounds, (W :: any).Bounds.REACH_UP, jump.across)
		t.expect(found).toBe(#Biomes.list - 1)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- Engine ------------------------------------------------------------------------------------------

	-- Runs a server-owned rig with the place's jump settings at `walk` on a temporary flat strip far from
	-- the world; returns the measured jump (apex of the root, horizontal take-off to landing).
	local function measureJump(walk: number): Jump?
		local StarterPlayer = game:GetService("StarterPlayer")
		local desc = Instance.new("HumanoidDescription")
		local rig = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		local floorPart = Instance.new("Part")
		floorPart.Name = "TopSpeedGateFloor"
		floorPart.Anchored = true
		floorPart.Size = Vector3.new(40, 2, 600)
		floorPart.CFrame = CFrame.new(6000, 999, 0)
		floorPart.Parent = workspaceOf()
		local h = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
		h.UseJumpPower = StarterPlayer.CharacterUseJumpPower
		h.JumpPower = StarterPlayer.CharacterJumpPower
		h.JumpHeight = StarterPlayer.CharacterJumpHeight
		h.WalkSpeed = walk
		rig:PivotTo(CFrame.new(6000, 1000 + h.HipHeight + root.Size.Y / 2 + 0.5, 280))
		rig.Parent = workspaceOf()
		root:SetNetworkOwner(nil)
		local result: Jump? = nil
		local ok, err = pcall(function()
			h:Move(Vector3.new(0, 0, -1))
			local t0 = os.clock()
			while os.clock() - t0 < 5 do
				RunService.Heartbeat:Wait()
				local v = root.AssemblyLinearVelocity
				if Vector3.new(v.X, 0, v.Z).Magnitude >= walk * 0.97 and h.FloorMaterial ~= Enum.Material.Air then
					break
				end
			end
			local start = root.Position
			local apex = start.Y
			h.Jump = true
			local airborne = false
			local land: Vector3? = nil
			local t1 = os.clock()
			while os.clock() - t1 < 3 do
				RunService.Heartbeat:Wait()
				local p = root.Position
				apex = math.max(apex, p.Y)
				if h.FloorMaterial == Enum.Material.Air then
					airborne = true
				elseif airborne then
					land = p
					break
				end
			end
			if land then
				result = {
					apex = apex - start.Y,
					air = os.clock() - t1,
					across = Vector3.new(land.X - start.X, 0, land.Z - start.Z).Magnitude,
				}
			end
		end)
		rig:Destroy()
		floorPart:Destroy()
		if not ok then
			error(err, 0)
		end
		return result
	end

	t.test("rev 100 engine: a measured top-speed running jump does not top any built Seal", function()
		if not RunService:IsRunning() or not RunService:IsServer() then
			t.skip("needs Play (server)")
		end
		local W = worldBuilders()
		local world = workspaceOf():FindFirstChild("World")
		if not W or not world then
			t.skip("needs the built Workspace.World")
		end
		local _, withSkills = topSpeeds()
		local m = measureJump(withSkills)
		t.expect(m ~= nil).toBe(true)
		local jump = m :: Jump
		print(
			string.format(
				"[TopSpeedGate] walk %.2f: apex %.2f studs, %.2f studs across",
				withSkills,
				jump.apex,
				jump.across
			)
		)
		-- the rise stays the walk-independent jump (a margin for the step-up of the landing)
		t.expect(`{jump.apex <= (W :: any).Bounds.REACH_UP + 0.5}`).toBe("true")
		t.expect(`{jump.across > 20 and jump.across <= worstJump(withSkills).across * 1.15}`).toBe("true")
		local bad, found = passageProblems(world :: Instance, (W :: any).Bounds, jump.apex, jump.across)
		t.expect(found).toBe(#Biomes.list - 1)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	t.test("rev 100 engine: a Speed 48 player one jump inside a locked zone is back in 2 s", function()
		local p = QaTarget.player()
		local c = p and p.Character
		if not RunService:IsRunning() or not p or not c or not c:FindFirstChild("HumanoidRootPart") then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Zones = require(Server.Systems.Zones) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local player = p :: Player
		local character = c :: Model
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local prof = PlayerData.get(player)
		t.expect(prof ~= nil).toBe(true)
		PlayerData.markQA(player)
		local birch, amber = Biomes.list[1], Biomes.list[2]
		local saved = { zones = table.clone(prof.zones), boots = prof.boots, cf = character:GetPivot() }
		local ok, err = pcall(function()
			prof.zones = { [birch.id] = true }
			prof.boots = Economy.BOOTS_MAX
			Movement.apply(player)
			local h = character:FindFirstChildOfClass("Humanoid") :: Humanoid
			t.expect(h.WalkSpeed >= 64 - 1e-3).toBe(true)
			Zones.moveForQA(player, birch.id)
			task.wait(0.3)
			Zones.checkPresence(player) -- Birch becomes the last safe spot
			local _, withSkills = topSpeeds()
			local landing = Vector3.new(
				amber.origin.X,
				ZoneLogic.GUIDE_Y,
				ZoneLogic.gateZ(amber.index) - worstJump(withSkills).across
			)
			t.expect(ZoneLogic.areaAt(landing)).toBe(amber.id)
			t.expect(Movement.allowedAt(player, landing)).toBe(false)
			local t0 = os.clock()
			character:PivotTo(CFrame.new(landing) * root.CFrame.Rotation)
			local back: number? = nil
			while os.clock() - t0 < 3 do
				task.wait(0.05)
				if ZoneLogic.areaAt(root.Position) ~= amber.id then
					back = os.clock() - t0
					break
				end
			end
			t.expect(`{back ~= nil and (back :: number) <= 2}`).toBe("true")
			t.expect(ZoneLogic.areaAt(root.Position)).toBe(birch.id)
			t.expect(Zones.state(player).lastReturnFrom).toBe(amber.id)
		end)
		prof.zones = saved.zones
		prof.boots = saved.boots
		Movement.apply(player)
		character:PivotTo(saved.cf)
		Movement.reset(player)
		if not ok then
			error(err, 0)
		end
	end)
end
