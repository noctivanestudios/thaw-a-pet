--!strict
-- CORE-00: rarity colours match GAME_SPEC §3 and nothing outside glow is brighter than the ice white.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Theme"))

-- Copied from GAME_SPEC §3 (the spec is the reference; Config/Rarities must agree with it).
local SPEC_RARITY: { [string]: string } = {
	common = "B9C4CF",
	uncommon = "5DD16B",
	rare = "3FA2F6",
	epic = "A55CF0",
	legendary = "FFB320",
	mythic = "FF4D7A",
	celestial = "33DDE0",
	transcendent = "FF7B2E",
	divine = "FFF1B8",
}

return function(t: any)
	t.test("rarity colours equal the spec hex values", function()
		local n = 0
		for id, want in SPEC_RARITY do
			local c: Color3? = Theme.rarity[id]
			if not c then
				error(`missing rarity {id}`)
			end
			t.expect(string.upper((c :: Color3):ToHex())).toBe(want)
			n += 1
		end
		t.expect(n).toBe(9)
		t.expect(string.upper(Theme.DIVINE_RIM:ToHex())).toBe("E8B33A")
	end)

	t.test("no palette colour is brighter than the ice white", function()
		local limit = Theme.luminance(Theme.ICE_WHITE)
		local bad = {}
		local function check(group: string, list: { [string]: Color3 })
			for name, c in list do
				if Theme.luminance(c) > limit + 1e-6 then
					table.insert(bad, `{group}.{name} #{c:ToHex()}`)
				end
			end
		end
		check("palette", Theme.palette)
		check("world", Theme.world)
		local rarities: { [string]: Color3 } = {}
		for id, c in Theme.rarity do
			if id ~= "divine" then -- Divine is a glow colour (listed in GLOW)
				rarities[id] = c
			end
		end
		check("rarity", rarities)
		if #bad > 0 then
			error("brighter than #F2F7FF: " .. table.concat(bad, ", "))
		end
	end)

	t.test("gap rule", function()
		t.expect(Theme.minGap(64)).toBe(12.8)
		t.expect(Theme.minGap(48)).toBe(12)
		t.expect(Theme.size.railGap >= Theme.minGap(Theme.size.railButton)).toBe(true)
	end)
end
