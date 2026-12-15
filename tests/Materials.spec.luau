--!strict
-- MAT-01 AC1: every surface role of spec §7 Textures resolves to the MaterialVariant that
-- Config/MaterialPalette names; the variant exists under MaterialService with the part's material as
-- its BaseMaterial; no stock material that the palette folds is left; each area uses at most
-- MAX_PER_AREA materials. Checked on a fresh detached build and on the live Workspace.World.
-- Codex audit B17: the audit passed an empty World (nothing to check is not a pass). It first asks for
-- the hub and every biome of Config/Biomes, parts in each, and parts of every role.
-- MaterialService is not emulated offline: it is fetched inside the tests that need it, so the build
-- audits also run in Lune (`lune run tools/sim/run_specs.luau --dom Materials.spec`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local World = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("World")) :: any
local MaterialPalette =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("MaterialPalette"))
local Biomes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Biomes")) :: any
local HeartwoodLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HeartwoodLayout")) :: any

-- area id -> area model
local function areas(root: Instance): { [string]: Instance }
	local out: { [string]: Instance } = {}
	local hub = root:FindFirstChild("Hub")
	if hub then
		out.hub = hub
	end
	local biomes = root:FindFirstChild("Biomes")
	if biomes then
		for _, b in biomes:GetChildren() do
			local id = b:GetAttribute("Biome")
			if type(id) == "string" then
				out[id] = b
			end
		end
	end
	-- SCAR-05: the Heartwood, dressed with its zone's palette (the Radiant Scar's)
	local heartwood = root:FindFirstChild("Heartwood")
	if heartwood then
		out.heartwood = heartwood
	end
	return out
end

-- The palette an area resolves with: its own id, the Heartwood its zone's.
local function paletteId(id: string): string
	return if id == "heartwood" then HeartwoodLayout.ZONE else id
end

-- Problems in one world: missing areas, empty areas, roles no part uses (audit B17: an empty World
-- passed), folded stock materials left, role parts without their variant, areas over the budget.
local function audit(root: Instance): { string }
	local bad: { string } = {}
	local found = areas(root)
	local expected = { "hub" }
	for _, b in Biomes.list do
		table.insert(expected, b.id)
	end
	table.insert(expected, "heartwood")
	for _, id in expected do
		if not found[id] then
			table.insert(bad, `missing area {id}`)
		end
	end
	local roleParts: { [Enum.Material]: number } = {}
	for id, area in found do
		local used: { [Enum.Material]: boolean } = {}
		local n = 0
		local parts = 0
		for _, d in area:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				if not used[d.Material] then
					used[d.Material] = true
					n += 1
				end
				if MaterialPalette.resolve(d.Material, paletteId(id)) ~= d.Material then
					table.insert(bad, `{id}: {d:GetFullName()} still {d.Material.Name}`)
				end
				-- the role's variant, or none on a role kept to flat boards (wood, Studio review 2)
				local role = MaterialPalette.roleFor(d.Material)
				if role then
					local want = MaterialPalette.variantFor(role, d.Size, d.CFrame)
					if want ~= "" then
						roleParts[d.Material] = (roleParts[d.Material] or 0) + 1
					end
					if d.MaterialVariant ~= want then
						table.insert(
							bad,
							`{id}: {d:GetFullName()} {d.Material.Name} has variant "{d.MaterialVariant}", not "{want}"`
						)
					end
				end
			end
			if #bad > 12 then
				return bad
			end
		end
		if parts == 0 then
			table.insert(bad, `{id}: no parts`)
		end
		if n > MaterialPalette.MAX_PER_AREA then
			local names = {}
			for m in used do
				table.insert(names, m.Name)
			end
			table.sort(names)
			table.insert(bad, `{id}: {n} materials ({table.concat(names, ", ")})`)
		end
	end
	local names = {}
	for name in MaterialPalette.roles do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local role = MaterialPalette.roles[name]
		if (roleParts[role.base] or 0) == 0 then
			table.insert(bad, `role {name}: no {role.base.Name} part in any area`)
		end
	end
	return bad
end

-- MaterialService in the engine; nil in Lune (not emulated).
local function materialService(): any
	local ok, service = pcall(function()
		return game:GetService("MaterialService")
	end)
	return if ok then service else nil
end

return function(t: any)
	t.test("every palette role names a MaterialVariant in MaterialService on its base material", function()
		local MaterialService = materialService()
		if not MaterialService then
			t.skip("MaterialService is not emulated offline")
		end
		assert(MaterialService, "MaterialService")
		local count, missing = 0, {}
		for name, role in MaterialPalette.roles do
			count += 1
			local v = MaterialService:GetMaterialVariant(role.base, role.variant)
			if not v then
				table.insert(missing, `{name}: {role.variant} ({role.base.Name})`)
			else
				-- ColorMap is PluginSecurity: readable from execute_luau/command bar, not from a game
				-- script (QA runTests runs in the live server). Check the map only where readable.
				local readable, map = pcall(function()
					return v.ColorMap
				end)
				if v.BaseMaterial ~= role.base or (readable and map == "") then
					table.insert(
						missing,
						`{name}: {role.variant} has base {v.BaseMaterial.Name}, map "{tostring(map)}"`
					)
				end
			end
		end
		if #missing > 0 then
			error(table.concat(missing, "\n"))
		end
		t.expect(count <= MaterialPalette.MAX_VARIANTS).toBe(true)
		-- the variants actually installed, not only the ones the palette names
		local installed = 0
		for _, d in MaterialService:GetDescendants() do
			if d:IsA("MaterialVariant") then
				installed += 1
			end
		end
		if installed > MaterialPalette.MAX_VARIANTS then
			error(`{installed} MaterialVariants under MaterialService (cap {MaterialPalette.MAX_VARIANTS})`)
		end
	end)

	t.test("the roles cover spec §7 Textures: ground, snow, ice, rock, walls, paths, wood", function()
		for _, name in { "ground", "snow", "ice", "rock", "walls", "paths", "wood" } do
			t.expect(MaterialPalette.roles[name] ~= nil).toBe(true)
		end
	end)

	-- Studio review 2 2026-12-09: TP_Wood's boards read as brick on signs, posts, timbers and sleepers;
	-- the map stays only on flat boards (decks, floors), every other Wood part is stock Wood
	t.test("wood: TP_Wood only on flat boards; signs, posts, sleepers and crates stay stock Wood", function()
		local wood = MaterialPalette.roles.wood
		local function v(size: Vector3, cf: CFrame): string
			return MaterialPalette.variantFor(wood, size, cf)
		end
		local turned = CFrame.Angles(0, 0.7, 0)
		t.expect(v(Vector3.new(6, 0.5, 16), turned)).toBe("TP_Wood") -- the Birch dock's deck
		-- the observatory's floor: a flat wedge, its thickness along local X
		local flat = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, Vector3.xAxis, -Vector3.zAxis)
		t.expect(v(Vector3.new(0.3, 18.2, 4.88), flat)).toBe("TP_Wood")
		t.expect(v(Vector3.new(22, 5, 0.6), turned)).toBe("") -- a sign board stands up
		t.expect(v(Vector3.new(0.7, 2.2, 0.7), CFrame.new())).toBe("") -- a post
		t.expect(v(Vector3.new(6, 0.4, 1), turned)).toBe("") -- a sleeper: one side under 3 studs
		t.expect(v(Vector3.new(2.5, 2.5, 2.5), CFrame.new())).toBe("") -- a crate
		t.expect(v(Vector3.new(3.7, 1.1, 3.7), turned)).toBe("") -- a tree's root flare: a block, not a board
		t.expect(v(Vector3.new(6, 0.5, 16), CFrame.Angles(0.6, 0, 0))).toBe("") -- a ramp, tilted 34 degrees
		-- the other roles keep their variant on every part
		for name, role in MaterialPalette.roles do
			if name ~= "wood" then
				t.expect(MaterialPalette.variantFor(role, Vector3.new(0.5, 3, 0.5), CFrame.new())).toBe(role.variant)
			end
		end
	end)

	t.test("audit B17: an empty World, one without a biome or without a role fails the audit", function()
		local empty = Instance.new("Model")
		local bad = audit(empty)
		t.expect(#bad > 0).toBe(true)
		t.expect(bad[1]).toBe("missing area hub")
		-- a fresh build less one biome: that area is missing; less every role part: each role reported
		local root = World.buildDetached()
		local biomes = root:FindFirstChild("Biomes") :: Instance
		local first = biomes:GetChildren()[1]
		local id = first:GetAttribute("Biome")
		first:Destroy()
		local text = table.concat(audit(root), " | ")
		t.expect(string.find(text, `missing area {id}`, 1, true) ~= nil).toBe(true)
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and MaterialPalette.roleFor(d.Material) == MaterialPalette.roles.wood then
				d.Material = Enum.Material.SmoothPlastic
				d.MaterialVariant = ""
			end
		end
		text = table.concat(audit(root), " | ")
		root:Destroy()
		t.expect(string.find(text, "role wood: no Wood part", 1, true) ~= nil).toBe(true)
	end)

	t.test("a fresh build: every role part has its variant, no folded material left, <= 8 per area", function()
		local root = World.buildDetached()
		local bad = audit(root)
		root:Destroy()
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	t.test("the live world in the Workspace passes the same material audit", function()
		if not materialService() then
			t.skip("no live world offline")
		end
		local live = Workspace:FindFirstChild("World")
		t.expect(live ~= nil).toBe(true)
		local bad = audit(live :: Instance)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)
end
