--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Goals = require(Shared.Logic.TrailGoals) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Gates = require(Shared.Logic.ZoneGateLogic) :: any
local Ice = require(Shared.Logic.IceLogic) :: any
local Assist = require(Shared.Logic.ThawAssist) :: any
return function(t: any)
	t.test("only the first compatible pair prompts and inventory replication order does not matter", function()
		local a: any = { id = "a", sp = "moss_bun", stars = 1, va = "normal" }
		local b: any = { id = "b", sp = "moss_bun", stars = 1, va = "normal" }
		local pets: any = { a = a }
		local taught = {}
		t.expect(Goals.firstPair(b, pets, { "a" }, taught)).toBe(false)
		a.lk = true
		t.expect(Goals.firstPair(b, pets, nil, taught)).toBe(false)
		a.lk = nil
		a.va = "frost"
		t.expect(Goals.firstPair(b, pets, nil, taught)).toBe(false)
		a.va = "normal"
		a.stars = 2
		t.expect(Goals.firstPair(b, pets, nil, taught)).toBe(false)
		a.stars = 1
		t.expect(Goals.firstPair(b, pets, nil, taught)).toBe(true)
		t.expect(pets.b).toBe(nil)
		pets.b = b
		t.expect(Goals.firstPair(b, pets, nil, taught)).toBe(false)
		t.expect(Goals.firstPair(b, pets, nil, {})).toBe(true)
		pets.c = table.clone(a)
		t.expect(Goals.firstPair(b, pets, nil, {})).toBe(false)
	end)
	t.test("HUD tracks the next locked biome and requires coins and local discoveries", function()
		local s: any = { zones = { birch = true }, coins = 0, album = {} }
		t.expect(Goals.next({})).toBe(nil)
		local a = Goals.next(s)
		t.expect(a.id).toBe("amber")
		s.coins = a.price
		t.expect(Goals.next(s).affordable).toBe(false)
		for id in Gates.set("birch") do
			s.album[id] = { d = true, c = 1 }
		end
		t.expect(Goals.next(s).affordable).toBe(true)
		s.coins = a.price - 1
		t.expect(Goals.next(s).affordable).toBe(false)
		s.zones.amber = true
		t.expect(Goals.next(s).id).toBe("coral")
		for _, b in Biomes.list do
			s.zones[b.id] = true
		end
		t.expect(Goals.next(s)).toBe(nil)
	end)
	t.test("compact HUD gives Core Ice the slot if both cards would cover touch controls", function()
		local w, h, e, y, stack = Goals.layout(568, 280, 80, true)
		t.expect(stack).toBe(false)
		t.expect(w < 284 and y + math.max(h, e) <= 160).toBe(true)
		local _, _, _, _, both = Goals.layout(1920, 1080, 120, true)
		t.expect(both).toBe(true)
	end)
	t.test("starter heater shortens dwell only on regular starter blocks, never trace coverage", function()
		local size = Vector3.new(6, 6, 6)
		local assist = Assist.player({})
		for _, zone in { "birch", "amber" } do
			for _, kind in { "biome", "core", "great" } do
				for _, cls in { "small", "medium" } do
					local a = {
						Rarity = "common",
						Seed = 79,
						Heat = Ice.requiredHeat(zone, cls),
						Class = cls,
						Biome = zone,
						Kind = kind,
					}
					local function thaw(tier: number)
						return Ice.thawFromAttributes(a, 100, 1, 1, assist, size, 1, nil, tier)
					end
					local base, fast = thaw(1), thaw(2)
					local actual = Ice.thaw({
						rarity = a.Rarity,
						seed = a.Seed,
						cls = cls,
						biome = zone,
						need = a.Heat,
						heat = 100,
						speed = 1,
						width = 1,
						assist = assist,
						face = Ice.faceSize(size, 1),
						heater = if kind == "biome" then 2 else nil,
					})
					t.expect(fast.need).toBe(actual.need)
					t.expect(fast.need < base.need).toBe(zone == "birch" and kind == "biome")
					t.expect(thaw(3).need).toBe(fast.need)
					for _, k in { "thick", "width", "initial", "complexity" } do
						t.expect(fast[k]).toBe(base[k])
					end
					t.expect(table.concat(Assist.counts(base.layers), ","))
						.toBe(table.concat(Assist.counts(fast.layers), ","))
				end
			end
		end
	end)
end
