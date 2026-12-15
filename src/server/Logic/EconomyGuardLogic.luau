--!strict
-- SAFE-04. Server-side observations only. Never feeds into payouts, rolls or eligibility.
local Shared = game:GetService("ReplicatedStorage").Shared
local E = require(Shared.Config.Economy)
local Economy = require(Shared.Logic.EconomyLogic)
local Pets = require(Shared.Config.Pets)
local Spark = require(Shared.Logic.SparkLogic)
local Bonus = require(Shared.Logic.BonusLogic)
local Exhibit = require(Shared.Logic.ExhibitLogic)
local Core = require(Shared.Logic.CoreIceLogic)
local Great = require(Shared.Logic.GreatIceLogic)
local Album = require(Shared.Logic.AlbumLogic)
local Achievements = require(Shared.Config.Achievements)
local Achievement = require(Shared.Logic.AchievementLogic)
local Shop = require(Shared.Logic.ShopLogic)
local Products = require(Shared.Products)
local Purchase = require(Shared.Logic.PurchaseLogic)
local Biomes = require(Shared.Config.Biomes)
local Days = require(script.Parent.Parent.Data.EconomyDays)

local Logic = {}
-- catch_sim --gear 20 --speed 31 --runs 12 --bot lead. 576 chases,
-- 99th percentile of 60 / chase seconds = 33 1/3. Ignore thaw and travel.
Logic.CATCH_LIMIT = 50

local function model()
	local bestIncome, catch, base = 0, 0, 0
	local catchFactor = E.COIN_MULT_CAP * (1 + Bonus.cap("coins"))
	for _, sp in Pets.list do
		local rec = { sp = sp.id, va = "normal", sz = 1, stars = 1, sk = Spark.COUNT }
		catch = math.max(catch, math.floor(Economy.thawCoins(rec, sp) * catchFactor))
		rec.stars = E.MAX_STAR
		bestIncome = math.max(bestIncome, Economy.petIncome(rec, sp))
	end
	local rate = bestIncome * E.MAX_SLOTS * E.INCOME_MULT_CAP
	local bank = Exhibit.cap(rate, Exhibit.CAP_SECONDS + 60 * Bonus.cap("collector"))
	local core = 0
	for _, zone in Biomes.list do
		base = math.max(base, zone.rules.income)
		core = math.max(core, Core.shareCoins(Core.coins(rate, zone.id, E.COIN_MULT_CAP), 1, 2))
	end
	local packs: { [string]: number } = {}
	local largest = 0
	for key, offer in Products.byKey do
		local amount = Purchase.coinPackAmount(offer, rate, base)
		if amount then
			packs[key] = amount
			largest = math.max(largest, amount)
		end
	end
	local notes: { [string]: number } = {}
	local sum, maxNote = 0, 0
	for _, m in Album.MILESTONES do
		notes[m.id] = Album.milestoneCoins(m, rate)
	end
	for _, a in Achievements.list do
		for _, tier in a.tiers do
			if tier.reward.kind == "coins" then
				notes[a.id] = Achievement.coins(a)
			end
		end
	end
	for _, amount in notes do
		sum += amount
		maxNote = math.max(maxNote, amount)
	end
	local single = {
		Catch = catch,
		Income = math.ceil(bank),
		Milestone = maxNote,
		CoinPack = largest,
		VipDaily = Shop.vipAmount(rate),
		CoreIce = core,
		GreatIce = Great.coins(Great.amount(rate, E.COIN_MULT_CAP), 1, 2, true),
		Comet = catch,
	} :: { [string]: number }
	for key, v in single do
		single[key] = math.min(v, E.MAX_COINS)
	end
	local minute = table.clone(single)
	minute.Catch = catch * Logic.CATCH_LIMIT
	minute.Income = math.ceil(bank + rate * 60)
	minute.Milestone = sum
	return table.freeze({
		single = table.freeze(single),
		minute = table.freeze(minute),
		notes = table.freeze(notes),
		packs = table.freeze(packs),
	})
end
Logic.model = model()

export type Checks = {
	invalid: string?,
	seen: { [string]: boolean },
	counts: { [string]: number },
}
function Logic.window(): Checks
	return { seen = {}, counts = {} }
end

-- A traded voucher has no purchase receipt in the receiver's profile.
-- Match the one-use server debit against the exact stack and its usage counter instead.
function Logic.matchesDebit(profile: any, debit: any, sku: string, amount: number, ref: string?): boolean
	if
		type(debit) ~= "table"
		or debit.sku ~= sku
		or debit.amount ~= amount
		or (debit.origin ~= "paid" and debit.origin ~= "earned")
		or type(debit.serial) ~= "number"
		or debit.serial % 1 ~= 0
		or debit.serial < 1
		or type(debit.units) ~= "number"
		or debit.units % 1 ~= 0
		or debit.units < 1
		or ref ~= `voucher/{debit.origin}/{sku}/{debit.serial}`
	then
		return false
	end
	local paid = debit.origin == "paid"
	local stack = if paid then profile.vouchers else profile.earnedItems
	local stats = if paid then profile.voucherStats else profile.earnedStats
	return type(stack) == "table"
		and (stack[sku] or 0) == debit.units - 1
		and type(stats) == "table"
		and type(stats.used) == "table"
		and stats.used[sku] == debit.serial
end

-- Reference validation happens before the journal trims its display list to eight.
function Logic.credit(
	w: Checks,
	kind: string,
	sku: string,
	amount: number,
	ref: string?,
	duplicateDaily: boolean?,
	verifiedDebit: boolean?
)
	if kind == "Admin" then
		return
	end
	local cap: number? = Logic.model.single[kind]
	if kind == "Milestone" then
		cap = Logic.model.notes[sku]
	end
	if kind == "CoinPack" then
		cap = if verifiedDebit then Logic.model.packs[sku] else nil
	end
	w.counts[kind] = (w.counts[kind] or 0) + 1
	local key = if kind == "Milestone" then sku else ref
	if kind == "VipDaily" and (duplicateDaily or w.counts[kind] > 1) then
		w.invalid = "VipDaily"
	elseif not cap or amount > cap or amount > E.MAX_COINS then
		w.invalid = kind
	elseif kind ~= "Income" and kind ~= "Catch" and kind ~= "VipDaily" then
		if not key or key == "" or w.seen[kind .. ":" .. key] then
			w.invalid = kind
		else
			w.seen[kind .. ":" .. key] = true
		end
	end
end

-- Return at most one hard and one drift finding per window, with the signed gap.
function Logic.check(d: any, w: Checks): { [string]: string }
	local flags: { [string]: string } = {}
	local delta = Days.drift(d)
	if delta and delta ~= 0 then
		flags["econ.drift"] = tostring(delta)
	elseif d.counterDrop or (d.e0 and d.earned and d.earned < d.e0) then
		flags["econ.drift"] = if d.e0 and d.earned then `earned {d.earned - d.e0}` else "earned"
	end
	local impossible = w.invalid
	local rate = nil :: string?
	for kind, amount in d.inn do
		local cap = Logic.model.minute[kind]
		if kind == "Admin" then
			continue
		end
		if kind == "CoinPack" or kind == "Comet" or kind == "CoreIce" or kind == "GreatIce" then
			cap = (cap or 0) * (w.counts[kind] or 0)
		end
		if not cap or amount >= 3 * cap then
			impossible = kind
		elseif amount > 1.5 * cap then
			rate = kind
		end
	end
	if impossible then
		flags["econ.impossible"] = impossible
	elseif rate then
		flags["econ.rate"] = rate
	end
	return flags
end

function Logic.petMismatch(expected: { [string]: boolean }, owned: any, thaws: number): string?
	if thaws > Logic.CATCH_LIMIT then
		return `thaws {thaws}`
	end
	for uid in expected do
		if not owned[uid] then
			return "missing uid"
		end
	end
	for uid in owned do
		if not expected[uid] then
			return "unlogged uid"
		end
	end
	return nil
end

return table.freeze(Logic)
