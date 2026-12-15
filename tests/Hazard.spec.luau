--!strict
-- Spec rev 153 (GAME_SPEC §4 Hazards): the Radiant Scar's molten pool. Runs offline with the DOM:
-- `lune run tools/sim/run_specs.luau --dom Hazard.spec`. The rules (Logic/HazardLogic: the grace, the
-- burn, the clock kept through a hop and reset after RESET, the feet of R15 and R6 rigs) and the built
-- pool (world/Landmarks): one invisible hazard box over the pool, under the bank's top; feet wading on the
-- pool's floor and feet on the bank burn. The rim and Lantern 4 are safe.
-- Systems/Hazards (TakeDamage, HazardDeath, QA hazard) is checked in the Studio playtest.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Builders = ServerStorage:WaitForChild("WorldBuilders")
local Biome = require(Builders:WaitForChild("Biome")) :: any
local Landmarks = require(Builders:WaitForChild("Landmarks")) :: any
local Bounds = require(Builders:WaitForChild("Bounds")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local HazardLogic = require(Shared:WaitForChild("Logic"):WaitForChild("HazardLogic")) :: any
local SecretLogic = require(Shared:WaitForChild("Logic"):WaitForChild("SecretLogic")) :: any

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

return function(t: any)
	t.test("rev 153: no damage in the grace, then DPS for every second past it", function()
		local s = HazardLogic.newState()
		t.expect(HazardLogic.step(s, true, 0.9)).toBe(0)
		t.expect(s.inside).toBe(0)
		local total = 0
		local steps = math.floor(HazardLogic.GRACE / HazardLogic.TICK)
		for _ = 1, steps do
			total += HazardLogic.step(s, true, HazardLogic.TICK)
		end
		t.expect(total).toBe(0)
		for _ = 1, 4 do
			total += HazardLogic.step(s, true, HazardLogic.TICK)
		end
		t.expect(near(total, HazardLogic.DPS * 4 * HazardLogic.TICK)).toBe(true)
		-- 15 burn units per second after the initial hit
		t.expect(HazardLogic.DPS >= 10 and HazardLogic.DPS <= 20).toBe(true)
		t.expect(HazardLogic.TICK >= 0.25 and HazardLogic.TICK <= 0.5).toBe(true)
	end)

	t.test("rev 153: a hop out keeps the clock; RESET seconds out start it again", function()
		local s = HazardLogic.newState()
		t.expect(HazardLogic.step(s, true, 0.9)).toBe(0)
		t.expect(s.inside).toBe(0)
		HazardLogic.step(s, true, 1)
		t.expect(HazardLogic.step(s, false, 0.5)).toBe(0)
		-- back in at once: no new grace
		t.expect(near(HazardLogic.step(s, true, 0.25), HazardLogic.DPS * 0.25)).toBe(true)
		HazardLogic.step(s, false, HazardLogic.RESET)
		t.expect(s.inside).toBe(0)
		t.expect(HazardLogic.step(s, true, 0.25)).toBe(0)
	end)

	t.test("rev 153: a server hitch counts as MAX_STEP; NaN or a negative step as nothing", function()
		local s = HazardLogic.newState()
		t.expect(HazardLogic.step(s, true, 0.9)).toBe(0)
		t.expect(s.inside).toBe(0)
		HazardLogic.step(s, true, HazardLogic.GRACE)
		t.expect(near(HazardLogic.step(s, true, 60), HazardLogic.DPS * HazardLogic.MAX_STEP)).toBe(true)
		t.expect(HazardLogic.step(s, true, 0 / 0)).toBe(0)
		t.expect(HazardLogic.step(s, true, -5)).toBe(0)
	end)

	t.test("rev 153: feet from the root (R15 hip height, R6 legs) and a turned box", function()
		local feet = HazardLogic.feet(Vector3.new(0, 3, 0), 2, 2)
		t.expect(near(feet.Y, 0)).toBe(true)
		local r6 = HazardLogic.feet(Vector3.new(0, 3, 0), 2, HazardLogic.R6_HIP)
		t.expect(near(r6.Y, 0)).toBe(true)
		local area = {
			cframe = CFrame.new(10, -3, 5) * CFrame.Angles(0, math.rad(37), 0),
			size = Vector3.new(20, 2, 4),
		}
		local along = area.cframe:PointToWorldSpace(Vector3.new(9, 0, 1.5))
		t.expect(HazardLogic.inArea(area, along)).toBe(true)
		t.expect(HazardLogic.inArea(area, along + Vector3.new(0, 1.2, 0))).toBe(false)
		t.expect(HazardLogic.inArea(area, area.cframe:PointToWorldSpace(Vector3.new(0, 0, 2.5)))).toBe(false)
		t.expect(HazardLogic.inAny({ area }, along)).toBe(true)
		t.expect(HazardLogic.inAny({}, along)).toBe(false)
	end)

	t.test("rev 153: HazardDeath is a known analytics event", function()
		local loaded, Analytics = pcall(function()
			return require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics")) :: any
		end)
		if not loaded then
			t.skip("Server/Analytics needs AnalyticsService (not emulated offline)")
			return
		end
		t.expect(Analytics.CUSTOM.HazardDeath).toBe(true)
	end)

	t.test("rev 182: pool and scorched bank burn, rim and secrets are safe", function()
		local root = Instance.new("Folder")
		root.Name = "HazardSpec"
		local zone = Biome.build(root, "sanctum")
		local S = Landmarks.SANCTUM
		local boxes: { BasePart } = {}
		for _, d in zone:GetDescendants() do
			if d:IsA("BasePart") and CollectionService:HasTag(d, HazardLogic.TAG) then
				table.insert(boxes, d)
			end
		end
		t.expect(#boxes).toBe(1)
		local box = boxes[1]
		t.expect(box:GetAttribute("Hazard")).toBe("moltenPool")
		local areas = HazardLogic.burnAreas(box)
		t.expect(#areas > 8).toBe(true)
		local pool = box.Parent :: Instance
		local melt = pool:FindFirstChild("Melt") :: BasePart
		-- wading: feet on the zone's base under the cut, anywhere over the melt's middle
		t.expect(HazardLogic.inAny(areas, Vector3.new(melt.Position.X, S.POOL_BED, melt.Position.Z))).toBe(true)
		t.expect(HazardLogic.inAny(areas, Vector3.new(melt.Position.X, S.POOL_TOP, melt.Position.Z))).toBe(true)
		-- standing on any bank piece burns, while a jump and the berm crests stay safe
		local crater = (zone:FindFirstChild("Landmark") :: Instance):FindFirstChild("Crater") :: Instance
		local checked = 0
		for _, d in (crater:FindFirstChild("Pit") :: Instance):GetChildren() do
			if d:IsA("BasePart") and string.match(d.Name, "^Bank%d+$") then
				local _, hi = Bounds.aabb(d)
				local top = Vector3.new(d.Position.X, hi.Y, d.Position.Z)
				t.expect(HazardLogic.inAny(areas, top)).toBe(true)
				t.expect(HazardLogic.inAny(areas, top + Vector3.new(0, 0.1, 0))).toBe(true)
				t.expect(HazardLogic.inAny(areas, top + Vector3.new(0, 1, 0))).toBe(false)
				checked += 1
			end
		end
		t.expect(checked + 1).toBe(#areas)
		for _, d in (crater:FindFirstChild("Berm") :: Instance):GetChildren() do
			if d:IsA("BasePart") then
				local _, hi = Bounds.aabb(d)
				t.expect(HazardLogic.inAny(areas, Vector3.new(d.Position.X, hi.Y, d.Position.Z))).toBe(false)
				checked += 1
			end
		end
		t.expect(checked >= 20).toBe(true)
		-- Lantern 4 stands outside the box, on the ground (owner 2026-12-09: the Hidden Shrine is gone from
		-- the crater; its secret moves to the Heartwood). Location secrets are shelved for launch
		-- (SecretLogic.ENABLED false, pinned by Secrets.spec): no lantern is built until they return.
		local found = 0
		for _, d in zone:GetDescendants() do
			local kind = d:GetAttribute("PropKind")
			t.expect(kind == "Shrine").toBe(false)
			if d:IsA("Model") and kind == "StoneLantern" then
				local at = d:GetPivot().Position
				t.expect(HazardLogic.inAny(areas, Vector3.new(at.X, 0, at.Z))).toBe(false)
				t.expect(HazardLogic.inAny(areas, Vector3.new(at.X, S.POOL_BED, at.Z))).toBe(false)
				found += 1
			end
		end
		t.expect(found).toBe(if SecretLogic.ENABLED then 1 else 0)
		root:Destroy()
	end)
end
