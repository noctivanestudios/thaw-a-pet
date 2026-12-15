--!strict
-- BST-08, BST-09, FTU-01. Exercise the joins between eligibility, disclosure,
-- ownership, title repair, placement and income using the shipped tables.
local Shared = game:GetService("ReplicatedStorage").Shared
local Pets = require(Shared.Config.Pets)
local Titles = require(Shared.Config.Titles)
local Album = require(Shared.Logic.AlbumLogic)
local Conditions = require(Shared.Logic.SpeciesConditions)
local Ice = require(Shared.Logic.IceLogic)
local Title = require(Shared.Logic.TitleLogic)
local Economy = require(Shared.Logic.EconomyLogic)
local Exhibit = require(Shared.Logic.ExhibitLogic)
local Place = require(Shared.Logic.PlaceLogic)
local Guide = require(Shared.Logic.GuideLogic)

local INNER = { "radiant_sentinel", "gildhorn_stag", "lumenbark_bear", "wandering_bellshrine" }
local FAIRIES = { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" }

local function income(record: any): number
	return Economy.petIncome(record, Pets.byId[record.sp])
end

-- Same order as Rewards.grant. The engine spec checks attribute replication.
local function placeCatch(p: any, id: string, species: string)
	local pet: any = Ice.fixed(species)
	pet.id, pet.stars, pet.sk = id, 1, 1
	p.pets[id] = pet
	Place.followFirstCatch(p, id)
	p.stats.freed += 1
	local following = Place.followerSet(p)
	p.exhibit = Exhibit.fill(p.exhibit, p.pets, Economy.slotCount(0, nil), income, function(uid: string)
		return following[uid] == true
	end)
end

return function(t: any)
	t.test("BST-08 Heartwood stays secret until discovery or level 2 and never offers comet odds", function()
		for _, id in INNER do
			local sp = Pets.byId[id]
			for level = 0, Album.MAX_LEVEL do
				for _, found in { false, true } do
					local album = if found then { [id] = { d = true, v = { normal = true } } } else {}
					local e = Album.entry(album, sp.number, level)
					t.expect(e.id).toBe(if found then id else nil)
					if found or level >= 2 then
						t.expect(Album.whenText(e.cond)).toBe("Heartwood only")
					else
						t.expect(e.cond).toBe(nil)
						t.expect(e.chance).toBe(nil)
						t.expect(e.lore).toBe(nil)
						t.expect(e.desc).toBe(nil)
						if level == 1 then
							t.expect(e.zones[1].id).toBe("sanctum")
						end
					end
					t.expect(e.chance ~= nil).toBe(found or level >= 3)
					for _, chance in e.chance or {} do
						t.expect(chance.comet).toBe(nil)
					end
				end
			end
		end
	end)

	t.test("BST-08 every Heartwood candidate is replaced on an outer roll, including a comet", function()
		local rng = Random.new(366)
		for _, id in INNER do
			local sp = Pets.byId[id]
			for _, cls in { "small", "medium", "large", "titan" } do
				if not Ice.holds(cls, id) then
					continue
				end
				for _, comet in { true, false } do
					local exclusions = if comet then Ice.cometExcluded(nil) else nil
					local areas: { string } = if comet then { "" } else { "", "outer", "inner" }
					for _, area in areas do
						local ctx = { night = true, weather = "aurora", area = area }
						local roll = Conditions.apply(Ice.fixed(id), sp.biome, cls, rng, ctx, exclusions)
						t.expect(roll.sp == id).toBe(area == "inner")
						t.expect(Conditions.holds(Pets.byId[roll.sp], ctx)).toBe(true)
						-- The nearest eligible tier is allowed when the original one is empty.
						if #Conditions.allowed(sp.biome, sp.rarity, cls, ctx) > 0 then
							t.expect(roll.rarity).toBe(sp.rarity)
						end
						t.expect(Pets.byId[roll.sp].rarity).toBe(roll.rarity)
						t.expect(Ice.holds(cls, roll.sp)).toBe(true)
					end
				end
			end
		end
	end)

	t.test("BST-09 fairies share the existing rarity budget on every class that holds them", function()
		for i, id in FAIRIES do
			local sp = Pets.byId[id]
			t.expect(sp.number).toBe(151 + i)
			local eligible = 0
			for cls in Album.classShares(sp.biome) do
				local weights = Ice.classWeights(sp.biome, cls)
				local odds = Ice.classOdds(sp.biome, cls)
				if not odds[id] then
					continue
				end
				eligible += 1
				local total, budget, actual = 0, 0, 0
				for tier, w in weights do
					total += w
					if Ice.fitTier(sp.biome, cls, tier) == sp.rarity then
						budget += w
					end
				end
				local peers = Ice.allowed(sp.biome, sp.rarity, cls)
				for _, peer in peers do
					local share = odds[peer.id]
					t.expect(math.abs(share - odds[id]) < 1e-10).toBe(true)
					actual += share
				end
				t.expect(math.abs(actual - budget / total) < 1e-10).toBe(true)
			end
			t.expect(eligible > 0).toBe(true)
		end
	end)

	t.test(
		"BST-09 legacy discovery never backfills a chase, equipped pink title survives repair once earned",
		function()
			local title = Titles.byId.sheWasAFairy
			for _, id in FAIRIES do
				local p: any = {
					stats = {},
					album = { [id] = { d = true, v = { golden = true } } },
					pets = {
						gift = { sp = id, stars = 5 },
					},
				}
				Title.repairProfile(p)
				t.expect(Title.quantity(p, title.rule)).toBe(0)
				t.expect(Title.visible(p, title)).toBe(false)
				local rarity = Pets.byId[id].rarity
				Title.countCatch(p.stats, rarity, "normal", "clear", id)
				t.expect(table.find(Title.newlyEarned(p), title.id) ~= nil).toBe(true)
				p.titles.owned[title.id] = true
				p.titles.equipped = title.id
				Title.repairProfile(p)
				t.expect(Title.equipped(p)).toBe(title)
				t.expect(table.find(Title.newlyEarned(p), title.id)).toBe(nil)
				t.expect(Title.chatPrefix(title.id, "Player"))
					.toBe('<font color="#FF93CC">[She was a fairy]</font> Player')
			end
		end
	)

	t.test("FTU-01 every Birch catch pair keeps the first follower and pays real slot-one income", function()
		local starters = Pets.byBiome.birch
		t.expect(#starters > 0).toBe(true)
		for _, first in starters do
			for _, second in starters do
				local p: any = { stats = { freed = 0 }, followers = {}, pets = {}, exhibit = {} }
				placeCatch(p, "a", first.id)
				t.expect(p.followers[1]).toBe("a")
				t.expect(next(p.exhibit)).toBe(nil)
				placeCatch(p, "b", second.id)
				t.expect(p.exhibit["1"]).toBe("b")
				local rate = income(p.pets[p.exhibit["1"]])
				assert(rate > 0 and Exhibit.accrue(0, rate, 60) > 0, second.id)
				placeCatch(p, "c", first.id)
				t.expect(table.concat(p.followers, ",")).toBe("a")
				t.expect(p.exhibit["1"]).toBe("b")
				t.expect(p.exhibit["2"]).toBe("c")
			end
		end
	end)

	t.test("FTU-01 a third catch cannot erase a paired prompt or charge hidden time", function()
		local c = Guide.newCount()
		local p: Guide.Praise? = nil
		for n = 1, 3 do
			local before = assert(Guide.countCatch(c, 3, `pet{n}`, n))
			p = Guide.praiseFor(before, n, p) or p
		end
		local pending, key = Guide.stepPraise(p, 5, false, true)
		t.expect(key).toBe(nil)
		local visible, paired = Guide.stepPraise(pending, 6, false)
		t.expect(paired).toBe("bothPets")
		t.expect(Guide.holdFollower(3, 99, visible, false, 6)).toBe(false)
		local paused = Guide.stepPraise(visible, 8, false, true)
		local resumed = Guide.stepPraise(paused, 18, false)
		local _, last = Guide.stepPraise(resumed, 21.99, false)
		t.expect(last).toBe("bothPets")
		t.expect(Guide.stepPraise(resumed, 22, false)).toBe(nil)
	end)
end
