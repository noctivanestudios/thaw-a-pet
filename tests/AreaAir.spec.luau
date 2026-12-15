--!strict
-- Owner 2026-12-09 (Studio QA H02/H06b: the Heartwood's gold tree read as a blue-grey ghost in the haze): the
-- per-area air and look (LightingData.AREA_AIR / AREA_LOOK). Pure config, so it runs offline too
-- (tools/sim/run_specs.luau AreaAir.spec). Lighting.spec checks the place's Lighting in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LightingData = require(Shared:WaitForChild("Config"):WaitForChild("LightingData")) :: any
local Biomes = require(Shared:WaitForChild("Config"):WaitForChild("Biomes")) :: any
local HeartwoodLayout = require(Shared:WaitForChild("HeartwoodLayout")) :: any

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

return function(t: any)
	t.test("the global air is the place's Atmosphere and every area but the Scar breathes it", function()
		local a, g = LightingData.ATMOSPHERE, LightingData.AIR
		t.expect(near(g.density, a.Density) and near(g.offset, a.Offset)).toBe(true)
		t.expect(near(g.haze, a.Haze) and near(g.glare, a.Glare)).toBe(true)
		local areas = { "hub" }
		for _, b in Biomes.list do
			table.insert(areas, b.id)
		end
		local special = 0
		for _, area in areas do
			local air = LightingData.air(area)
			if area == HeartwoodLayout.ZONE then
				special += 1
			else
				t.expect(air).toBe(g)
				t.expect(LightingData.AREA_LOOK[area]).toBe(nil)
				t.expect(LightingData.blendTime(area, "hub")).toBe(LightingData.BLEND)
			end
		end
		t.expect(special).toBe(1)
		for k in LightingData.AREA_AIR do
			t.expect(k).toBe(HeartwoodLayout.ZONE)
		end
	end)

	t.test("the Scar and the Heartwood (one look area) breathe clearer, golden air", function()
		local air, g = LightingData.air(HeartwoodLayout.ZONE), LightingData.AIR
		-- the Heartwood lies past the Scar's exit: the same look area
		t.expect(LightingData.areaAt(HeartwoodLayout.TREE.Z)).toBe(HeartwoodLayout.ZONE)
		t.expect(LightingData.areaAt(HeartwoodLayout.RECT.minZ)).toBe(HeartwoodLayout.ZONE)
		t.expect(air.density < g.density * 0.7).toBe(true)
		t.expect(air.haze < g.haze * 0.7).toBe(true)
		-- Atmosphere docs: a low Offset lets the sky show through distant parts ("ghosting")
		t.expect(air.offset >= 0.5 and air.offset > g.offset).toBe(true)
		-- the decay shows only with Haze and Glare above 0
		t.expect(air.glare > 0 and air.haze > 0).toBe(true)
		local look = LightingData.look(HeartwoodLayout.ZONE)
		t.expect(look.fog.R > look.fog.B).toBe(true)
		t.expect(look.decay.R > look.decay.B).toBe(true)
		-- owner 2026-12-09 ("a golden fog in the Sanctum area"): its own warm grade, not the cold one
		t.expect(look.tint.R > look.tint.B).toBe(true)
		t.expect(look.tint.B > 0.7).toBe(true) -- warm, not washed out
		-- the golden air comes in slowly from the Polar Expanse and leaves as slowly
		local polar = Biomes.list[Biomes.byId[HeartwoodLayout.ZONE].index - 1].id
		t.expect(LightingData.blendTime(polar, HeartwoodLayout.ZONE) > LightingData.BLEND).toBe(true)
		t.expect(LightingData.blendTime(HeartwoodLayout.ZONE, polar) > LightingData.BLEND).toBe(true)
		-- the weather's density and haze scale by the area's share of the global air
		local dk, hk = LightingData.airScale(air)
		t.expect(near(dk, air.density / g.density) and near(hk, air.haze / g.haze)).toBe(true)
		local gd, gh = LightingData.airScale(g)
		t.expect(near(gd, 1) and near(gh, 1)).toBe(true)
	end)

	-- Studio QA R2 2026-12-09 (P01/E06 FAIL: from the Polar Expanse the tree read as a faint blue ghost): the far
	-- gold glow (Controllers/TreeAuraController) is full in the cold global air at the Polar Expanse's far end
	-- (about 1,080 studs from the trunk), off inside the golden sanctum air and near the tree, and gone past
	-- far1 (the tree is a speck there)
	t.test("the far glow: full in the cold air far off, off in the gold air and near the tree", function()
		local g, sanctum = LightingData.AIR, LightingData.AREA_AIR.sanctum
		local G = LightingData.FAR_GLOW
		t.expect(near(LightingData.farGlow(g, 1080), 1)).toBe(true)
		t.expect(LightingData.farGlow(sanctum, 1080)).toBe(0)
		t.expect(LightingData.farGlow(g, G.near0 - 1)).toBe(0)
		t.expect(LightingData.farGlow(g, G.far1 + 1)).toBe(0)
		-- it rises and falls smoothly (no pop at the ramps' ends)
		local mid = LightingData.farGlow(g, (G.near0 + G.near1) / 2)
		t.expect(mid > 0.4 and mid < 0.6).toBe(true)
		-- halfway through the 4-second blend from the gold air to the cold, half the glow
		local half = {
			density = (g.density + sanctum.density) / 2,
			offset = (g.offset + sanctum.offset) / 2,
			haze = 2,
			glare = 0,
		}
		t.expect(math.abs(LightingData.farGlow(half, 1080) - 0.5) < 1e-6).toBe(true)
		-- the Highlight's colours are warm gold (red over green over blue)
		t.expect(G.fill.R > G.fill.G and G.fill.G > G.fill.B).toBe(true)
	end)
end
