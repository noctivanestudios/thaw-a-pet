--!strict
-- ZON-06-AC3 (world part): the Forge's warm vents (GAME_SPEC R30, world/Vents.luau). Runs offline with
-- the DOM: `lune run tools/sim/run_specs.luau --dom Vents.spec` (World.spec holds the lint of the whole
-- world). Builds every zone detached and checks: the Forge has 4-6 vents, every other zone none; each
-- vent is a multi-part prop (PropKind WarmVent, 3+ visible parts, tag WarmVent, Biome = forge) on the
-- zone's open ground; the vents stand in uneven clumps; their warm disks (14 studs) cover a share of
-- the zone near the economy model's WARM_SHARE (tools/sim/economy_model.mjs: 0.04).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Builders = ServerStorage:WaitForChild("WorldBuilders")
local Biome = require(Builders:WaitForChild("Biome")) :: any
local Vents = require(Builders:WaitForChild("Vents")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared:WaitForChild("Config"):WaitForChild("Biomes")) :: any
local VentLogic = require(Shared:WaitForChild("Logic"):WaitForChild("VentLogic")) :: any

local function ventsIn(area: Instance): { Model }
	local out: { Model } = {}
	for _, d in area:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") == "WarmVent" then
			table.insert(out, d)
		end
	end
	return out
end

return function(t: any)
	local root = Instance.new("Folder")
	root.Name = "VentsSpec"
	local built: { [string]: Instance } = {}
	for _, b in Biomes.list do
		built[b.id] = Biome.build(root, b.id)
	end

	t.test("ZON-06-AC3: the Forge has 4-6 warm vents and no other zone has any", function()
		for id, area in built do
			local n = #ventsIn(area)
			if id == Vents.ZONE then
				t.expect(n >= 4 and n <= 6).toBe(true)
				t.expect(n).toBe(Vents.count())
			else
				t.expect(`{id} {n}`).toBe(`{id} 0`)
			end
		end
		t.expect(Biomes.byId[Vents.ZONE] ~= nil).toBe(true)
	end)

	t.test("ZON-06-AC3: every vent is a tagged multi-part prop of the Forge on the zone's ground", function()
		local forge = Biomes.byId[Vents.ZONE]
		for _, v in ventsIn(built[Vents.ZONE]) do
			local parts = 0
			for _, d in v:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 0.95 then
					parts += 1
				end
			end
			t.expect(parts >= 3).toBe(true)
			t.expect(v:HasTag(VentLogic.TAG) or CollectionService:HasTag(v, VentLogic.TAG)).toBe(true)
			t.expect(v:GetAttribute("Biome")).toBe(Vents.ZONE)
			-- inside the zone, clear of the side walls
			local p = v:GetPivot().Position
			local half = forge.size / 2
			t.expect(math.abs(p.X - forge.origin.X) <= half.X - Vents.SIDE + 1e-6).toBe(true)
			t.expect(math.abs(p.Z - forge.origin.Z) <= half.Y + 1e-6).toBe(true)
		end
	end)

	t.test("ZON-06-AC3: the vents stand in uneven clumps, never closer than VENT_GAP", function()
		local list = ventsIn(built[Vents.ZONE])
		local pos = {}
		for i, v in list do
			pos[i] = v:GetPivot().Position
		end
		for i = 1, #pos do
			for j = i + 1, #pos do
				local d = Vector3.new(pos[i].X - pos[j].X, 0, pos[i].Z - pos[j].Z).Magnitude
				t.expect(d >= Vents.VENT_GAP - 1e-6).toBe(true)
			end
		end
		-- clumps of different sizes (owner rule: organic, no even spacing)
		local sizes = table.clone(Vents.CLUMPS)
		table.sort(sizes)
		t.expect(sizes[1] ~= sizes[#sizes]).toBe(true)
	end)

	t.test("ZON-06-AC3: the warm disks cover a share of the Forge near the economy model's 4 %", function()
		local forge = Biomes.byId[Vents.ZONE]
		local centres = {}
		for i, v in ventsIn(built[Vents.ZONE]) do
			centres[i] = v:GetPivot().Position
		end
		-- the zone floor sampled on a 2-stud grid inside the side keep (where blocks of every class
		-- stand): the share whose centre would be warm
		local half = forge.size / 2
		local warm, total = 0, 0
		local x = -half.X + Vents.SIDE
		while x <= half.X - Vents.SIDE do
			local z = -half.Y
			while z <= half.Y do
				total += 1
				if VentLogic.warmAt(forge.origin + Vector3.new(x, 0, z), centres) then
					warm += 1
				end
				z += 2
			end
			x += 2
		end
		local share = warm / total
		print(`[ZON-06] warm share of the Forge floor: {math.floor(share * 1000 + 0.5) / 10} %`)
		t.expect(share > 0.01 and share < 0.08).toBe(true)
	end)
end
