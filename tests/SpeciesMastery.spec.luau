--!strict
-- ALB-02: count only the owner's successful catches.
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = game:GetService("ServerScriptService").Server
local Mastery = require(Shared.Logic.SpeciesMastery) :: any
local Album = require(Shared.Logic.AlbumLogic) :: any
local Catalogue = require(Shared.Config.Pets) :: any
local Migrate = require(Server.Data.Migrate) :: any
local Trade = require(Server.Data.TradeJournal) :: any
local QaTarget = require(script.Parent.QaTarget) :: any
local Heartwood = require(Shared.Logic.HeartwoodLogic) :: any
local Great = require(Shared.Logic.GreatIceLogic) :: any
local id = "birch_fawn"
local function profile(): any
	local p: any = { version = Migrate.CURRENT, album = { [id] = { d = true, v = {}, b = 9 } } }
	Migrate.run(p)
	Migrate.sanitize(p)
	return p
end

local function pet(size: number, grade: number, look: string): any
	return { id = "a", sp = id, sz = size, sk = grade, va = look, stars = 1, rarity = Catalogue.byId[id].rarity }
end

return function(t: any)
	t.test("ALB-02 only reachable colors count for Heartwood and ordinary comet species", function()
		local p = profile()
		local totals = { radiant_sentinel = 4, gildhorn_stag = 4, lumenbark_bear = 5, honey_queen = 5 }
		for key in totals do
			p.album[key] = { d = true, v = {} }
		end
		local entries = Album.view(p).entries
		for key, expected in totals do
			local entry = entries[Catalogue.byId[key].number]
			t.expect(entry.records.total).toBe(expected)
		end
	end)

	t.test("ALB-02 independently recover valid size history across load and next catch", function()
		for _, broken in { "min", "max" } do
			local p = profile()
			Mastery.caught(p, pet(0.8, 4, "normal"))
			Mastery.caught(p, pet(2.6, 5, "normal"))
			p.speciesRecords[id][broken] = "bad"
			Migrate.sanitize(p)
			Mastery.caught(p, pet(1.4, 3, "normal"))
			local r = p.speciesRecords[id]
			t.expect(r.count).toBe(3)
			t.expect(r.min).toBe(if broken == "min" then 1.4 else 0.8)
			t.expect(r.max).toBe(if broken == "max" then 1.4 else 2.6)
		end
	end)

	t.test("ALB-02 max mastery never opens Heartwood or Great Ice and losing it never relocks", function()
		local p = profile()
		local before = Heartwood.progress(p)
		for _ = 1, 250 do
			Mastery.caught(p, pet(1, 4, "normal"))
		end
		t.expect(Mastery.view(p, id, false, false).level).toBe(5)
		t.expect(Heartwood.progress(p).found).toBe(before.found)
		t.expect(Heartwood.opens(p)).toBe(false)
		t.expect(Great.open(p)).toBe(false)
		p.speciesRecords = {}
		for _, sp in Catalogue.list do
			p.album[sp.id] = { d = true, v = {} }
		end
		t.expect(Heartwood.shouldStamp(p)).toBe(true)
		t.expect(Heartwood.stamp(p, 1234)).toBe(true)
		t.expect(Great.open(p)).toBe(true)
	end)

	t.test("ALB-02 every rank boundary on every listed species, including all nine rarities", function()
		local max = {
			common = 250,
			uncommon = 175,
			rare = 125,
			epic = 75,
			legendary = 30,
			mythic = 15,
			celestial = 10,
			transcendent = 7,
			divine = 5,
		} :: { [string]: number }
		local seen = {}
		for _, sp in Catalogue.list do
			local key = sp.rarity
			seen[key] = true
			local count = 0
			for expected = 0, 5 do
				local level, target = Mastery.rank(key, count)
				t.expect(level).toBe(expected)
				if expected < 5 then
					t.expect(target > count).toBe(true)
					t.expect(Mastery.rank(key, target - 1)).toBe(expected)
					count = target
				else
					t.expect(target).toBe(nil)
					t.expect(count).toBe(max[key])
				end
			end
		end
		for key in max do
			t.expect(seen[key]).toBe(true)
		end
	end)

	t.test("ALB-02 announce each rank once, including catches with a size record", function()
		local seen = {}
		for _, sp in Catalogue.list do
			if seen[sp.rarity] then
				continue
			end
			seen[sp.rarity] = true
			local p = {}
			local previous = 0
			for count = 1, 251 do
				local item = pet(if count == 1 then 0.8 else 0.9, 4, "normal")
				item.sp, item.rarity = sp.id, sp.rarity
				local record, promotion = Mastery.caught(p, item)
				local level, target = Mastery.rank(sp.rarity, count)
				if count == 2 then
					t.expect(record.kind).toBe("largest")
				end
				if level > previous then
					t.expect(promotion.level).toBe(level)
					t.expect(promotion.remaining).toBe(if target then target - count else nil)
				else
					t.expect(promotion).toBe(nil)
				end
				previous = level
			end
			t.expect(previous).toBe(5)
		end
	end)

	local function starfallLedger(version: number?)
		return {
			v = version,
			id = "trade",
			state = "committed",
			at = 100,
			a = { u = 1, n = "A", give = {} },
			b = { u = 2, n = "B", give = { pet(2.6, 9, "starfall") } },
		}
	end

	t.test("An unversioned Starfall ledger cannot transfer a pet or clear the pending trade", function()
		local p = profile()
		p.pendingTrade = "trade"
		local ledger = starfallLedger(nil)
		t.expect(Trade.isLedger(ledger)).toBe(false)
		t.expect(Trade.apply(p, ledger, 1, function()
			error("unversioned trade must not discover a pet")
		end)).toBe(nil)
		t.expect(p.pendingTrade).toBe("trade")
		t.expect(p.pets.a).toBe(nil)
		t.expect(next(p.speciesRecords)).toBe(nil)
	end)

	t.test("ALB-02 legacy discovery and incoming Starfall trade grant no capture credit", function()
		local p = profile()
		t.expect(next(p.speciesRecords)).toBe(nil)
		p.pendingTrade = "trade"
		local ledger = starfallLedger(1)
		t.expect(Trade.isLedger(ledger)).toBe(true)
		local function discover(data: any, rec: any)
			data.album[rec.sp].v[rec.va] = true
			return false
		end
		t.expect(Trade.apply(p, ledger, 1, discover) ~= nil).toBe(true)
		t.expect(p.pets.a.va).toBe("starfall")
		local e = Album.view(p).entries[Catalogue.byId[id].number]
		t.expect(e.records.count).toBe(0)
		t.expect(e.records.colors).toBe(0)
		t.expect(e.best).toBe(9)
		t.expect(e.records.spark).toBe(nil)
		t.expect(Mastery.caught(p, pet(1, 4, "normal"))).toBe(nil)
		t.expect(p.speciesRecords[id].spark).toBe(4)
	end)

	t.test("ALB-02 strict records, ties, simultaneous improvements and independent evolution", function()
		local p = profile()
		local base = Album.view(p)
		t.expect(Mastery.caught(p, pet(1, 4, "normal"))).toBe(nil)
		t.expect(Mastery.caught(p, pet(1, 4, "normal"))).toBe(nil)
		local high = Mastery.caught(p, pet(2.6, 7, "golden"))
		t.expect(high.kind).toBe("largest")
		t.expect(high.before).toBe(1)
		t.expect(high.after).toBe(2.6)
		t.expect(p.speciesRecords[id].spark).toBe(7)
		t.expect(Mastery.caught(p, pet(0.8, 2, "golden")).kind).toBe("smallest")
		t.expect(Mastery.caught(p, pet(1, 8, "frost")).kind).toBe("spark")
		Mastery.evolved(p, id)
		p.pets = {}
		Migrate.run(p)
		Migrate.sanitize(p)
		local v = Album.view(p)
		local e = v.entries[Catalogue.byId[id].number]
		t.expect(e.owned).toBe(0)
		t.expect(e.records.count).toBe(5)
		t.expect(e.records.min).toBe(0.8)
		t.expect(e.records.max).toBe(2.6)
		t.expect(e.records.colors).toBe(3)
		t.expect(e.records.total).toBe(4)
		t.expect(e.records.spark).toBe(8)
		t.expect(e.records.evolved).toBe(true)
		t.expect(v.found).toBe(base.found)
		t.expect(v.bonus).toBe(base.bonus)
		t.expect(v.level).toBe(base.level)
		t.expect(Mastery.repair(p)).toBe(false)
	end)

	t.test("ALB-02 hidden species do not leak and malformed progress never grants a rank", function()
		local p = profile()
		p.speciesRecords =
			{ bad = {}, [id] = { count = 0 / 0, min = -1, max = math.huge, looks = { normal = true }, spark = 10 } }
		t.expect(Mastery.repair(p)).toBe(true)
		t.expect(next(p.speciesRecords)).toBe(nil)
		Mastery.evolved(p, id)
		t.expect(p.speciesRecords[id].count).toBe(0)
		Mastery.caught(p, pet(1, 8, "normal"))
		p.album = {}
		for level = 0, 4 do
			p.bestiaryLevel = level
			local v = Album.view(p)
			t.expect(v.entries[Catalogue.byId[id].number].records).toBe(nil)
			t.expect(v.found).toBe(0)
		end
	end)

	t.test("ALB-02 engine grants, duplicate and discarded prizes, fusion and removal", function()
		local player = QaTarget.player()
		if not player or not game:GetService("RunService"):IsStudio() then
			t.skip("needs Studio QA player")
		end
		local Data = require(Server.Data.PlayerData) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		Data.markQA(player)
		local p = Data.get(player)
		local old = p.speciesRecords[id]
		local n = if old then old.count else 0
		local prize = Rewards.create(player, pet(1, 4, "normal"), "thaw")
		local ok, _, outcome = Rewards.grant(prize)
		t.expect(ok).toBe(true)
		local previous = Mastery.rank(Catalogue.byId[id].rarity, n)
		local current = Mastery.rank(Catalogue.byId[id].rarity, n + 1)
		local promotion = Rewards.reveal(outcome).mastery
		t.expect(promotion and promotion.level).toBe(if current > previous then current else nil)
		t.expect(Rewards.grant(prize)).toBe(false)
		local discarded = Rewards.create(player, pet(2.6, 9, "frost"), "thaw")
		Rewards.discard(discarded, "expired")
		t.expect(Rewards.grant(discarded)).toBe(false)
		Pets.remove(player, outcome.record.id)
		local ids = {}
		for _ = 1, 3 do
			local roll = pet(1, 9, "golden")
			roll.stars = 4
			local record = Pets.grant(player, roll, "qa")
			table.insert(ids, record.id)
		end
		local fused, _, result = Pets.evolve(player, ids)
		t.expect(fused).toBe(true)
		Pets.remove(player, result.id)
		local r = p.speciesRecords[id]
		t.expect(r.count).toBe(n + 1)
		t.expect(r.evolved).toBe(true)
	end)
end
