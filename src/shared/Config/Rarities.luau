--!strict
-- The nine rarity tiers (GAME_SPEC §3). Index order is the tier order; ids are stable.
-- The reveal card's timing and effects per tier live in Logic/RevealTiming (JUI-01).

export type Rarity = {
	id: string,
	tier: number,
	name: string,
	color: Color3,
	icon: string, -- shape key drawn by UI/RarityIcon
	income: number, -- income multiplier (EconomyData.json rarities, rev 3)
	seam: number, -- total seam length in seam units (rev 31: + the removed hot spots' hold, 0.6 each)
	spawnWeight: number, -- base weight before biome tilt
}

local Rarities = {}

Rarities.list = {
	{
		id = "common",
		tier = 1,
		name = "Common",
		color = Color3.fromHex("#B9C4CF"),
		icon = "round",
		income = 1,
		seam = 3.0,
		spawnWeight = 1000,
	},
	{
		id = "uncommon",
		tier = 2,
		name = "Uncommon",
		color = Color3.fromHex("#5DD16B"),
		icon = "square",
		income = 2,
		seam = 3.5,
		spawnWeight = 420,
	},
	{
		id = "rare",
		tier = 3,
		name = "Rare",
		color = Color3.fromHex("#3FA2F6"),
		icon = "diamond",
		income = 4,
		seam = 4.8,
		spawnWeight = 170,
	},
	{
		id = "epic",
		tier = 4,
		name = "Epic",
		color = Color3.fromHex("#A55CF0"),
		icon = "triangle",
		income = 9,
		seam = 5.6,
		spawnWeight = 64,
	},
	{
		id = "legendary",
		tier = 5,
		name = "Legendary",
		color = Color3.fromHex("#FFB320"),
		icon = "star",
		income = 20,
		seam = 7.2,
		spawnWeight = 22,
	},
	{
		id = "mythic",
		tier = 6,
		name = "Mythic",
		color = Color3.fromHex("#FF4D7A"),
		icon = "flame",
		income = 48,
		seam = 8.2,
		spawnWeight = 7,
	},
	{
		id = "celestial",
		tier = 7,
		name = "Celestial",
		color = Color3.fromHex("#33DDE0"),
		icon = "moon",
		income = 120,
		seam = 9.8,
		spawnWeight = 2.2,
	},
	{
		id = "transcendent",
		tier = 8,
		name = "Transcendent",
		color = Color3.fromHex("#FF7B2E"),
		icon = "sun",
		income = 320,
		seam = 10.8,
		spawnWeight = 0.6,
	},
	{
		id = "divine",
		tier = 9,
		name = "Divine",
		color = Color3.fromHex("#FFF1B8"),
		icon = "crown",
		income = 900,
		seam = 11.8,
		spawnWeight = 0.12,
	},
} :: { Rarity }

-- Income multipliers come from EconomyData.json (rev 3, the numbers the economy sim runs): the
-- table above keeps look and feel only; `income` is overwritten here so there is one source.
do
	local data = (require(script.Parent.EconomyData) :: any).rarities
	for i, r in Rarities.list do
		local d = data[i]
		assert(d and d.id == r.id, `EconomyData rarity {i} must be {r.id}`)
		r.income = d.income
	end
end

Rarities.byId = {} :: { [string]: Rarity }
for _, r in Rarities.list do
	Rarities.byId[r.id] = r
end

Rarities.DIVINE_RIM = Color3.fromHex("#E8B33A")

function Rarities.get(id: string): Rarity
	local r = Rarities.byId[id]
	assert(r, `unknown rarity {id}`)
	return r
end

return Rarities
