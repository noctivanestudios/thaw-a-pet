--!strict
local Config = game:GetService("ReplicatedStorage").Shared.Config
local PetTypes = require(Config.PetTypes)
local Pets = require(Config.Pets)

return function(t: any)
	t.test("Each listed species has one or two known tags and every tag resolves to a species", function()
		local fairies = 0
		for id, tags in PetTypes.bySpecies do
			t.expect(Pets.byId[id] ~= nil).toBe(true)
			t.expect(#tags == 1 or #tags == 2).toBe(true)
			t.expect(PetTypes.label(id)).toBe(table.concat(tags, " + "))
			for _, tag in tags do
				t.expect(table.find(PetTypes.list, tag) ~= nil and PetTypes.has(id, tag)).toBe(true)
			end
		end
		for _, sp in Pets.list do
			t.expect(PetTypes.label(sp.id) ~= "").toBe(true)
			t.expect(PetTypes.has(sp.id, "Fairy")).toBe(sp.plan == "heroine")
			if PetTypes.has(sp.id, "Fairy") then
				fairies += 1
				t.expect(sp.rarity).toBe(if sp.id == "sir_briar" then "legendary" else "celestial")
			end
		end
		t.expect(fairies).toBe(4)
		t.expect(PetTypes.has("snow_penguin", "Aquatic")).toBe(true)
		t.expect(PetTypes.has("snow_penguin", "Avian")).toBe(true)
		t.expect(PetTypes.has("ice_wyvern", "Dragon")).toBe(true)
		t.expect(PetTypes.has("ice_wyvern", "Elemental")).toBe(true)
		t.expect(PetTypes.has("star_mammoth", "Beast")).toBe(true)
		t.expect(PetTypes.label("?")).toBe("")
	end)
end
