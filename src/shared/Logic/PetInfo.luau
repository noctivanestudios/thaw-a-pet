--!strict
-- What the Pets panel's detail view says about one pet (owner 2026-12-04: "I can't see the stats of
-- caught pets"). Pure: built from the client's mirror of the server's records and state (nothing the
-- client could change), so tests/PetsPanel.spec checks every line offline.
--
-- describe builds the saved facts and the current bonus. details orders the visible
-- rows, including separate verbal size bands for the species and this individual.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local PetTypes = require(ReplicatedStorage.Shared.Config.PetTypes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PetLogic = require(ReplicatedStorage.Shared.Logic.PetLogic)
local SpecimenSize = require(ReplicatedStorage.Shared.Logic.SpecimenSize)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkView = require(ReplicatedStorage.Shared.Logic.SparkView)
local BonusText = require(ReplicatedStorage.Shared.Logic.BonusText)

local T = UiText.collection

local PetInfo = {}

export type Row = { key: string, label: string, value: string, dim: boolean? }

export type Info = {
	name: string,
	rarity: string,
	rarityColor: Color3,
	variant: string,
	types: string,
	size: string,
	animal: string?, -- "Medium": species size in the open world
	spark: number?, -- the Spark grade 1..9 (the "Spark B" chip), nil when the record has none
	stars: number,
	rows: { Row },
	onShow: boolean,
	slot: number?,
	locked: boolean,
	following: boolean,
	evolveReady: boolean,
}

export type Context = {
	pets: { [string]: any },
	exhibit: { [string]: string },
	slots: number, -- active exhibit slots
	followers: { [string]: boolean }, -- rev 60 (R40): the pets that follow
	trade: { [string]: boolean }?, -- the pets offered in the player's open trade (the place row is off)
	incomeMult: number, -- the server's IncomeMult attribute (1 when missing)
	date: ((number) -> string)?, -- formats a unix time (the client passes DateTime; tests a stub)
	bonus: { [string]: any }?, -- rev 55: pet uid -> the server's bonus line (ProfileController.bonus)
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- "1.3" from 1.30, "1" from 1.00, "0.85" from 0.85: two decimals at most, no trailing zeros.
function PetInfo.number(n: number): string
	if not finite(n) then
		return "0"
	end
	local text = string.format("%.2f", math.floor(n * 100 + 0.5) / 100)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text
end

-- The evolve line ("1/3: 2 more like this", "2/3: 1 more like this (1 locked)") and whether the
-- three are ready. QA 2026-12-04: naming the species, variant and stars ("1/3: 2 more Golden
-- Silverbirch Stags, 2 stars") wrapped and its second line was cut at the lines' bottom; the title
-- and chips above it already name them.
function PetInfo.evolveText(pets: { [string]: any }, id: string, trade: { [string]: boolean }?): (string, boolean)
	local rec = pets[id]
	if type(rec) ~= "table" then
		return T.none, false
	end
	local offer = PetLogic.evolvePicks(pets, id, trade)
	if offer.ids then
		return string.format(T.evolveReady, offer.need, offer.need), true
	end
	local reason = offer.reason
	if reason == "max stars" then
		return T.evolveMax, false
	elseif reason == "need more" then
		local text = string.format(T.evolveMore, offer.have, offer.need, offer.need - offer.have)
		if offer.lockedMatches > 0 then
			text ..= string.format(T.evolveLockedNote, offer.lockedMatches)
		end
		return text, false
	end
	return (reason and (T.evolveBlocked[reason] or UiText.reason[reason])) or UiText.reason.default, false
end

-- One note fits. Name the consumed high grade first, otherwise follow PlaceLogic.placeEvolved
-- precedence even when the three inputs include both followers and pets on show.
function PetInfo.evolveNote(pets: { [string]: any }, plan: PetLogic.EvolvePlan, active: number): (string, boolean)
	local loss = PetLogic.evolveLoss(pets, plan.ids)
	if loss >= SparkDisplay.EVOLVE_WARN_FROM then
		return string.format(T.evolveUsesUp, SparkLogic.letter(loss)), true
	end
	-- At x2 the new earner covers two inputs at their best Spark. Three active inputs can
	-- cost more than that. Actual net income also depends on replacements and bonuses.
	if not plan.follower and #plan.cleared == #plan.ids - 1 and EconomyLogic.earnsPetIncome(plan.result.sp) then
		local last = ExhibitLogic.slotFromKey(plan.cleared[#plan.cleared])
		if last and last <= active then
			return T.evolveBaseRisk, true
		end
	end
	return if plan.follower then T.evolveTakesFollow elseif plan.slot then T.evolveTakesSlot else "", false
end

local function longest(list: { string }): string
	local best = ""
	for _, s in list do
		if (utf8.len(s) or #s) > (utf8.len(best) or #best) then
			best = s
		end
	end
	return best
end

-- The grade (1..9) whose text is the longest of `texts(sk)`, ties to the highest grade.
local function longestGrade(text: (number) -> string): number
	local best, len = SparkLogic.COUNT, -1
	for sk = SparkLogic.COUNT, 1, -1 do
		local n = utf8.len(text(sk)) or 0
		if n > len then
			best, len = sk, n
		end
	end
	return best
end

-- The Spark chip's mark width beside its text (CollectionLayout.stats `chipExtra`): the chips are
-- CHIP_H (26) px tall.
local CHIP_H = 26

function PetInfo.sparkChipExtra(sk: any): number
	return SparkView.markExtra(sk, CHIP_H)
end

-- The longest name, chips and first three stat lines the detail view can show, measured by
-- CollectionLayout.choose to decide whether the side pane has room (else the page with Back): the
-- longest species name, rarity and variant chip plus the top stars chip and the widest Spark chip (its
-- text and mark; spec rev 152: no animal chip); the longest Spark line, an income and an on-show line with large numbers
-- (no size line since rev 51); `words`: every word of every species name, once (the pane's name
-- must fit the widest whole, QA 2026-12-04).
function PetInfo.reference(): {
	title: string,
	chips: { string },
	values: { string },
	chipExtra: { number },
	words: { string },
}
	local names, rarities, variants = {}, {}, {}
	local words, seen = {}, {}
	for _, sp in PetsConfig.list do
		table.insert(names, sp.name)
		for _, word in string.split(sp.name, " ") do
			if word ~= "" and not seen[word] then
				seen[word] = true
				table.insert(words, word)
			end
		end
	end
	for _, r in Rarities.list do
		table.insert(rarities, r.name)
	end
	for _, v in T.variants do
		table.insert(variants, v)
	end
	local title = longest(names)
	local big = ExhibitLogic.incomeText(999.9e12) -- a long income ("999.9T")
	local chipGrade = longestGrade(SparkView.chip)
	local lineGrade = longestGrade(SparkView.value)
	return {
		title = title,
		-- the order the detail view shows them in (rarity, Spark, variant, stars)
		chips = {
			longest(rarities),
			SparkView.chip(chipGrade),
			longest(variants),
			tostring(Economy.MAX_STAR), -- the count; the drawn star is chipExtra (CNT-02, no glyph)
		},
		chipExtra = { 0, PetInfo.sparkChipExtra(chipGrade), 0, Variants.STAR.chipIcon + Variants.STAR.chipGap },
		values = {
			SparkView.value(lineGrade),
			string.format(T.perSecond, big),
			string.format(T.withBonus, big, PetInfo.number(2.75)),
		},
		words = words,
	}
end

-- How many of a view's first rows lead the detail, before the chips where those scroll with the lines
-- (CollectionLayout.stats `lead`): the bonus line (Studio QA 2026-12-05: hidden under eight rows).
function PetInfo.leadCount(rows: { Row }): number
	return if rows[1] and rows[1].key == "bonus" then 1 else 0
end

-- The ice class controls which block can hold the pet. Both menus describe the
-- free-standing species, separately from the size rolled for this specimen.
function PetInfo.speciesSize(speciesId: string): string?
	local sp = PetsConfig.byId[speciesId]
	if not sp or type(sp.sizeClass) ~= "string" then
		return nil
	end
	return if PetLogic.isGiant(speciesId) then T.sizes.giant else T.sizes[sp.sizeClass]
end

-- Everything the detail view shows for pet `id`, or nil when it is not owned.
function PetInfo.describe(id: string, ctx: Context): Info?
	local rec = ctx.pets[id]
	if type(rec) ~= "table" then
		return nil
	end
	local sp = PetsConfig.byId[rec.sp]
	local rarity = (sp and Rarities.byId[sp.rarity]) or Rarities.list[1]
	local slot = ExhibitLogic.slotOf(ctx.exhibit, id)
	local earning = slot ~= nil and slot <= ctx.slots
	local base = if sp then EconomyLogic.petIncome(rec, sp) else 0
	local rows: { Row } = {}
	local function add(key: string, value: string)
		table.insert(rows, { key = key, label = T.stat[key], value = value })
	end

	local earnsIncome = EconomyLogic.earnsPetIncome(rec.sp)
	local graded = SparkLogic.isGrade(rec.sk)
	-- spec rev 152 (visual review 2026-12-08): the line only where it says more than the "Spark C" chip
	if earnsIncome and graded and SparkView.percent(rec.sk) ~= 0 then
		add("spark", SparkView.value(rec.sk)) -- "B, +7% income": Spark's own modifier only
	end
	add("income", if earnsIncome then string.format(T.perSecond, ExhibitLogic.incomeText(base)) else T.noIncome)
	if earnsIncome and slot then
		local mult = if finite(ctx.incomeMult) and ctx.incomeMult > 0 then ctx.incomeMult else 1
		add(
			"onShow",
			if earning
				then string.format(T.withBonus, ExhibitLogic.incomeText(base * mult), PetInfo.number(mult))
				else T.notEarning
		)
	end
	-- the saved catch zone, else the species' home zone (owner: the filter showed it, the line did not)
	local biome = (if type(rec.zn) == "string" then Biomes.byId[rec.zn] else nil)
		or (if sp then Biomes.byId[sp.biome] else nil)
	add("zone", if biome then biome.name else T.none)
	local when = T.none
	if ctx.date and finite(rec.at) and rec.at > 0 then
		when = ctx.date(rec.at)
	end
	table.insert(
		rows,
		{ key = "caught", label = if rec.src == "evolve" then T.stat.evolved else T.stat.caught, value = when }
	)
	local evolve, ready = PetInfo.evolveText(ctx.pets, id, ctx.trade)
	add("evolve", evolve)
	local state = {}
	if ctx.trade and ctx.trade[id] then
		table.insert(state, T.statusTrade)
	end
	if slot then
		table.insert(state, string.format(T.statusShow, slot))
	end
	if rec.lk == true then
		table.insert(state, T.statusLocked)
	end
	if ctx.followers[id] then
		table.insert(state, T.statusFollowing)
	end
	add("status", if #state > 0 then table.concat(state, ", ") else T.statusStored)
	-- rev 55: the bonus line, bright while it counts, grey otherwise (§8; Common to Rare have none).
	-- Studio QA 2026-12-05 (petmeta-qa): it leads the lines, so it shows without scrolling on phones
	-- (it was the last of nine rows in an 81 px scroll on the 667 x 375 frame; PetInfo.leadCount).
	local line = ctx.bonus and ctx.bonus[id]
	if type(line) == "table" and type(line.k) == "string" and type(line.v) == "number" then
		table.insert(rows, 1, {
			key = "bonus",
			label = UiText.petMeta.statLabel,
			value = BonusText.line(line),
			dim = not BonusText.counts(line),
		})
	end

	return {
		name = if sp then sp.name else tostring(rec.sp),
		rarity = rarity.name,
		rarityColor = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color,
		variant = T.variants[rec.va] or T.variants.normal,
		types = PetTypes.label(rec.sp),
		size = SpecimenSize.label(rec.sz),
		animal = PetInfo.speciesSize(rec.sp),
		spark = if graded then rec.sk else nil,
		stars = if finite(rec.stars) then rec.stars else 1,
		rows = rows,
		onShow = slot ~= nil,
		slot = slot,
		locked = rec.lk == true,
		following = ctx.followers[id] == true,
		evolveReady = ready,
	}
end

-- Keyed rows keep earnings and the two independent size categories in stable
-- columns, even for multi-type species. Keep the bonus in the phone summary.
function PetInfo.details(view: Info): ({ Row }, number)
	local rows: { Row } = {}
	if view.types ~= "" then
		table.insert(rows, { key = "types", label = T.stat.types, value = view.types })
	end
	local bonus: Row? = nil
	for _, row in view.rows do
		if row.key == "income" then
			table.insert(rows, row)
		elseif row.key == "bonus" then
			bonus = row
		end
	end
	if view.animal then
		table.insert(rows, { key = "speciesSize", label = T.stat.speciesSize, value = view.animal })
	end
	table.insert(rows, { key = "size", label = T.stat.size, value = view.size })
	if bonus then
		-- Keep the ability visible even when a phone has only a few rows.
		table.insert(rows, 1, bonus)
	end
	local lead = #rows
	for _, row in view.rows do
		if row.key ~= "income" and row.key ~= "bonus" then
			table.insert(rows, row)
		end
	end
	return rows, lead
end

return PetInfo
