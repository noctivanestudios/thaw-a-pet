--!strict
-- Large ice is the first shared class that can hold these animals in all three zones.
local Shared = game:GetService("ReplicatedStorage").Shared
local Pets = require(Shared.Config.Pets)
local IceClasses = require(Shared.Config.IceClasses)
local Archetypes = require(Shared.Config.Archetypes)
local Encounter = require(Shared.Logic.EncounterLogic)
local IceLogic = require(Shared.Logic.IceLogic)
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic)
local PetLogic = require(Shared.Logic.PetLogic)
local PetBuilder = require(Shared.PetBuilder)

local early: { [string]: { [string]: { string } } } = {
	birch = { uncommon = { "fernfox" }, rare = { "dambuilder" } },
	amber = { uncommon = { "rollshell" }, rare = { "scaleroll" } },
	coral = { uncommon = { "tide_seal" }, rare = { "reef_turtle", "inky_octopus" } },
}

return function(t: any)
	for zone, tiers in early do
		t.test(`Large Uncommon and Rare animals fit normal {zone} spawns without displacing a tier`, function()
			local odds = IceLogic.classOdds(zone, "large")
			t.expect(IceSpawnLogic.classWeights(zone, {}).large > 0).toBe(true)
			for tier, ids in tiers do
				for _, class in { "small", "medium", "large" } do
					t.expect(IceLogic.fitTier(zone, class, tier)).toBe(tier)
				end
				for _, id in ids do
					local sp = Pets.byId[id]
					t.expect(sp.rarity).toBe(tier)
					t.expect(sp.sizeClass).toBe("large")
					t.expect((odds[id] or 0) > 0).toBe(true)
					t.expect(IceLogic.holds("medium", id)).toBe(false)
					local style = Archetypes.forSpecies(sp) or "runner"
					t.expect(assert(Encounter.move(id, 1, style)).kind).toBe("tumble")
					for _, sz in IceClasses.get("large").size do
						local model =
							PetBuilder.build(id, "normal", { scale = PetLogic.worldScale(id, sz), sparkle = false })
						local box = Vector3.new(
							model:GetAttribute("Length") :: number,
							model:GetAttribute("Height") :: number,
							model:GetAttribute("Width") :: number
						)
						model:Destroy()
						t.expect(math.abs(math.max(box.X, box.Y, box.Z) - 6.9 * sz) < 0.01).toBe(true)
						t.expect(IceLogic.fits(IceLogic.blockFor(zone, { sp = id, sz = sz }), box)).toBe(true)
						t.expect(assert(Encounter.move(id, sz, style)).kind).toBe("charge")
					end
				end
			end
		end)
	end
end
