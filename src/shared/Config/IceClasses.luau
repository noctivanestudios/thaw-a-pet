--!strict
-- Ice block classes (GAME_SPEC §3 rev 3, §4 Extension seams, ARC-01): Small, Medium, Large, Titan,
-- Core. The numbers are EconomyData.json `classes` (the single source the economy sim reads); this
-- module gives them a typed, keyed shape and room for per-class content later (look, mechanics).
--
-- Adding a class: add it to EconomyData.json `classes` (then re-run the sim) and give it a depth range,
-- bias and gap in Logic/IceSpawnLogic.BANDS; give it a look in `looks` below if it needs one. A zone slot rolls
-- its class per spawn from `spawnWeight` among the classes below `spawnCap` (spec rev 20).

local EconomyData = require(script.Parent.EconomyData) :: any

export type IceClass = {
	id: string,
	order: number, -- 1 = smallest
	heat: number, -- x zone heat = the full-speed heat: the block thaws in `seconds` at this Heat (R14)
	need: number, -- x zone heat = the Heat needed to thaw it at all (R18, spec rev 90)
	seconds: number, -- active thaw seconds at the full-speed heat
	seams: { number }, -- min, max
	size: { number }, -- min, max scale
	spawnWeight: number, -- chance weight of this class when a zone slot refills (rev 20)
	spawnCap: number?, -- at most this many of the class on view (or waiting for a place) per zone
	weights: { number }, -- rarity weights, Common..Divine
	mechanics: { string }, -- typed slot for class-specific rules (none yet)
}

local IceClasses = {}

IceClasses.list = {} :: { IceClass }
IceClasses.byId = {} :: { [string]: IceClass }

for i, c in EconomyData.classes do
	local cls: IceClass = {
		id = c.id,
		order = i,
		heat = c.heat,
		need = c.need or c.heat,
		seconds = c.seconds,
		seams = c.seams,
		size = c.size,
		spawnWeight = c.spawnWeight,
		spawnCap = c.spawnCap,
		weights = c.weights,
		mechanics = {},
	}
	assert(IceClasses.byId[cls.id] == nil, `duplicate ice class {cls.id}`)
	assert(type(cls.spawnWeight) == "number" and cls.spawnWeight >= 0, `ice class {cls.id}: spawnWeight`)
	assert(cls.need > 0 and cls.need <= cls.heat, `ice class {cls.id}: need must be in (0, heat]`)
	table.insert(IceClasses.list, cls)
	IceClasses.byId[cls.id] = cls
end

function IceClasses.get(id: string): IceClass
	local c = IceClasses.byId[id]
	assert(c, `unknown ice class {id}`)
	return c
end

return IceClasses
