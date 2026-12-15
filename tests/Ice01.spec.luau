--!strict
-- ICE-01: blocks spawn with a fixed, visible prize. AC1 (unit): tier frequencies of each class in
-- Birch match the class weights restricted to the Birch mix within 1 % absolute, sizes stay inside
-- the class range, every species is a Birch species; spec rev 20: a refilled Birch slot (class from
-- the per-spawn weights, then rarity from that class's pool) gives the tier shares of
-- IceSpawnLogic.onView within 1 %. AC2 (engine, needs Play): every spawned block replicates the
-- server record (Species, Rarity, Variant, Class, Size, Heat) before any trace. AC3 (spec rev 38,
-- owner 2026-12-04: "a small block can't hold a huge pet"): no block is smaller than its species'
-- minimum class (zone rolls in every zone, class and many seeds; fixed rolls; re-frozen blocks), and
-- a tier with no species the class may hold falls back to the nearest tier (the more common on a tie).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any

local N = 40000

return function(t: any)
	t.test("ICE-01-AC1 class rolls in Birch follow the restricted class weights", function()
		local birch = Biomes.starter
		for ci, cls in IceClasses.list do
			-- expected shares: class weights on the tiers Birch has species for
			local expected: { [string]: number } = {}
			local total = 0
			for i, r in Rarities.list do
				local w = cls.weights[i] or 0
				local list = PetsConfig.byBiomeRarity[birch.id][r.id]
				if w > 0 and (birch.mix[i] or 0) > 0 and list and #list > 0 then
					expected[r.id] = w
					total += w
				end
			end
			local counts: { [string]: number } = {}
			local rng = Random.new(1000 + ci)
			local badSize, badBiome, badClass = 0, 0, 0
			for _ = 1, N do
				local roll = IceLogic.rollClass(birch.id, cls.id, rng, 0)
				counts[roll.rarity] = (counts[roll.rarity] or 0) + 1
				if roll.sz < cls.size[1] or roll.sz > cls.size[2] or roll.sz ~= math.round(roll.sz * 100) / 100 then
					badSize += 1
				end
				if PetsConfig.byId[roll.sp].biome ~= birch.id or PetsConfig.byId[roll.sp].rarity ~= roll.rarity then
					badBiome += 1
				end
				if roll.cls ~= cls.id then
					badClass += 1
				end
			end
			for rarity, n in counts do
				t.expect(expected[rarity] ~= nil).toBe(true) -- no tier outside the restricted pool
				local diff = math.abs(n / N - expected[rarity] / total)
				if diff > 0.01 then
					error(`{cls.id} {rarity}: {n / N} vs {expected[rarity] / total}`, 0)
				end
			end
			t.expect(badSize).toBe(0)
			t.expect(badBiome).toBe(0)
			t.expect(badClass).toBe(0)
		end
	end)

	t.test("ICE-01-AC1 rev 20: a refilled Birch slot rolls its class per spawn, then its rarity", function()
		local birch = Biomes.starter
		-- expected tier shares of one refill: the uncapped class shares through each class's pool
		local fresh = IceSpawnLogic.classCounts(birch.id, "fresh")
		local expected = IceSpawnLogic.onView(birch.id, fresh)
		local rng = Random.new(4242)
		local counts: { [string]: number } = {}
		for _ = 1, N do
			local cls = IceSpawnLogic.pickClass(birch.id, {}, rng)
			local roll = IceLogic.rollClass(birch.id, cls, rng, 0)
			counts[roll.rarity] = (counts[roll.rarity] or 0) + 1
			if roll.cls ~= cls then
				error(`roll class {roll.cls} ~= picked {cls}`)
			end
			if IceSpawnLogic.cap(birch.id, cls) == 0 then
				error(`Birch rolled a {cls} block, capped at 0 there`)
			end
		end
		for rarity, n in counts do
			local share = (expected[rarity] or 0) / IceSpawnLogic.PER_ZONE
			if math.abs(n / N - share) > 0.01 then
				error(`{rarity}: {n / N} vs {share}`, 0)
			end
		end
		for rarity, v in expected do
			t.expect(v > 0 and counts[rarity] ~= nil).toBe(true) -- every expected tier shows up
		end
		-- rev 38: no Birch tier needs the size fallback, so the class weights above are the real shares
		for _, cls in IceClasses.list do
			for rarity in IceLogic.classWeights(birch.id, cls.id) do
				t.expect(IceLogic.fitTier(birch.id, cls.id, rarity)).toBe(rarity)
			end
		end
	end)

	t.test("ICE-01-AC3 rev 38: no block holds a species above its class, in any zone, class or seed", function()
		local order: { [string]: number } = {}
		for i, c in IceClasses.list do
			order[c.id] = i
		end
		local function minOrder(spId: string): number
			return order[PetsConfig.sizeClassById[PetsConfig.byId[spId].sizeClass].minBlock]
		end
		local bad: { string } = {}
		local rolls = 0
		for bi, b in Biomes.list do
			for ci, cls in IceClasses.list do
				-- the shown odds and the roll agree on what the class may hold, and sum to 1
				local sum = 0
				for spId, p in IceLogic.classOdds(b.id, cls.id) do
					sum += p
					if minOrder(spId) > ci then
						table.insert(bad, `{b.id}/{cls.id} odds hold {spId}`)
					end
				end
				if math.abs(sum - 1) > 1e-9 then
					table.insert(bad, `{b.id}/{cls.id} odds sum {sum}`)
				end
				for seed = 1, 1500 do
					local roll = IceLogic.rollClass(b.id, cls.id, Random.new(bi * 100000 + ci * 10000 + seed), 0)
					rolls += 1
					local sp = PetsConfig.byId[roll.sp]
					if minOrder(roll.sp) > ci or not IceLogic.holds(cls.id, roll.sp) then
						table.insert(bad, `{b.id}/{cls.id} rolled {roll.sp} ({sp.sizeClass})`)
					end
					if sp.biome ~= b.id or sp.rarity ~= roll.rarity or roll.cls ~= cls.id then
						table.insert(bad, `{b.id}/{cls.id} rolled {roll.sp} as {roll.rarity}/{roll.cls}`)
					end
					if #bad > 20 then
						error(table.concat(bad, "; "))
					end
				end
			end
		end
		t.expect(rolls).toBe(#Biomes.list * #IceClasses.list * 1500)
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("ICE-01-AC3 rev 38: an empty tier falls back to the nearest tier with a species that fits", function()
		local checked, moved = 0, 0
		for _, b in Biomes.list do
			for ci, cls in IceClasses.list do
				local function fits(i: number): boolean
					local r = Rarities.list[i]
					if not r or (b.mix[i] or 0) <= 0 then
						return false
					end
					for _, sp in PetsConfig.byBiomeRarity[b.id][r.id] or {} do
						local need = PetsConfig.sizeClassById[sp.sizeClass].minBlock
						if IceClasses.get(need).order <= ci then
							return true
						end
					end
					return false
				end
				for rarity in IceLogic.classWeights(b.id, cls.id) do
					local at = Rarities.byId[rarity].tier
					-- independent: widen the search one tier at a time, the more common side first
					local want: string? = nil
					for step = 1, #Rarities.list + 1 do
						local d = step - 1
						for _, i in { at - d, at + d } do
							if want == nil and fits(i) then
								want = Rarities.list[i].id
							end
						end
						if want then
							break
						end
					end
					checked += 1
					t.expect(IceLogic.fitTier(b.id, cls.id, rarity)).toBe(want)
					if want ~= rarity then
						moved += 1
					end
				end
			end
		end
		t.expect(checked > 100).toBe(true)
		t.expect(moved > 0).toBe(true) -- the catalogue has such tiers (Coral's Large Legendary: two whales)
		t.expect(IceLogic.fitTier("coral", "large", "legendary")).toBe("epic")
		t.expect(IceLogic.fitTier("coral", "large", "mythic")).toBe("epic")
		-- spec rev 84 (pet likeness): the drillhorn, Amber's Legendary, is huge now, so Amber's Large
		-- Legendary and Mythic fall back to Epic too (it still comes in Titan and Core blocks)
		t.expect(IceLogic.fitTier("amber", "large", "legendary")).toBe("epic")
		t.expect(IceLogic.fitTier("amber", "large", "mythic")).toBe("epic")
		t.expect(IceLogic.fitTier("coral", "titan", "legendary")).toBe("legendary")
		-- a Small block never needs it: every zone has tiny or small Commons, Uncommons and Rares
		for _, b in Biomes.list do
			for rarity in IceLogic.classWeights(b.id, "small") do
				t.expect(IceLogic.fitTier(b.id, "small", rarity)).toBe(rarity)
			end
		end
	end)

	t.test(
		"ICE-01-AC3 rev 38: fixed rolls (QA, Core Ice picks) and re-frozen blocks take the species' minimum class",
		function()
			local expectMin = { tiny = "small", small = "small", medium = "medium", large = "large", huge = "titan" }
			for _, sp in PetsConfig.list do
				local need = expectMin[sp.sizeClass]
				t.expect(IceLogic.minClass(sp.id)).toBe(need)
				local roll = IceLogic.fixed(sp.id, 0)
				t.expect(roll.cls).toBe(need)
				t.expect(IceLogic.holds(roll.cls, sp.id)).toBe(true)
				-- the block looks its class: size at least the class's smallest
				t.expect(roll.sz >= IceClasses.get(need).size[1] - 1e-9).toBe(true)
				t.expect(roll.sz).toBe(math.max(1, IceClasses.get(need).size[1]))
				-- re-frozen (Ice.refrozenClass): max(Small, minimum); a bigger asked class is kept
				t.expect(IceLogic.fitClass("small", sp.id)).toBe(need)
				t.expect(IceLogic.fitClass(nil, sp.id)).toBe(need)
				t.expect(IceLogic.fitClass("core", sp.id)).toBe("core")
				t.expect(IceLogic.holds("small", sp.id)).toBe(need == "small")
			end
			-- the owner's "Так": a tiny animal may come in a Titan or Core block
			t.expect(IceLogic.holds("titan", "temple_mouse")).toBe(true)
			t.expect(IceLogic.holds("core", "temple_mouse")).toBe(true)
			t.expect(IceLogic.holds("large", "beluga")).toBe(false)
		end
	)

	t.test("ICE-01-AC3 rev 38 engine: the server's re-frozen block class and spawn guard", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		for _, sp in PetsConfig.list do
			t.expect(Ice.refrozenClass(sp.id)).toBe(IceLogic.fitClass("small", sp.id))
		end
	end)

	t.test("ICE-01 heat need per class and the heater that meets it (rev 90: need and full-speed heat)", function()
		local birch = Biomes.starter
		-- rev 90: zone heat x the class need (Small 1, Medium 1.5, Large 5, Titan 15, Core 50), heats x10
		t.expect(IceLogic.requiredHeat(birch.id, "small")).toBe(10)
		t.expect(IceLogic.requiredHeat(birch.id, "medium")).toBe(15)
		t.expect(IceLogic.requiredHeat(birch.id, "core")).toBe(500)
		t.expect(IceLogic.requiredHeat(Biomes.list[2].id, "large")).toBe(150)
		-- the full-speed heat: zone heat x the class heat (1, 3, 10, 25, 50), the rev 89 need
		t.expect(IceLogic.fullHeat("medium", 15)).toBe(30)
		t.expect(IceLogic.fullHeat("large", 150)).toBe(300)
		t.expect(IceLogic.fullHeat("core", 500)).toBe(500)
		t.expect(IceLogic.heaterHeat(1)).toBe(10)
		t.expect(IceLogic.heaterFor(10)).toBe(1)
		t.expect(IceLogic.heaterFor(15)).toBe(2)
		t.expect(IceLogic.heaterFor(500)).toBe(5) -- Magma Cannon (1000) is the first tier at or above 500
		t.expect(IceLogic.heaterFor(10 ^ 9)).toBe(nil)
		-- without a bonus every class needs the same heater as before rev 90 (need = the class heat)
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				local need = IceLogic.requiredHeat(b.id, cls.id)
				t.expect(IceLogic.heaterFor(need)).toBe(IceLogic.heaterFor(IceLogic.fullHeat(cls.id, need)))
			end
		end
		-- a waived need (Core Ice) never needs more than the player has, and thaws at full speed or faster
		t.expect(IceLogic.reachHeat("medium", 45, 10)).toBe(5)
		t.expect(IceLogic.fullHeat("medium", IceLogic.reachHeat("medium", 45, 10))).toBe(10)
		t.expect(IceLogic.reachHeat("small", 30, 100)).toBe(30)
	end)

	-- Spec rev 19 (owner 2026-12-04: "DO NOT PUT ICE IN FRONT OF THE BASE. REMOVE IT."): no personal
	-- starter blocks; the only blocks at a pen are the rare personal ones (Core Ice, QA; rev 151: no Embers).
	t.test("rev 19: no starter blocks at the pens", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		t.expect(Ice.FTUE_STARTERS).toBe(nil)
		t.expect(Ice.respawnStartersForQA).toBe(nil)
		for _, b in Ice.all() do
			if b.kind == "starter" then
				error(`starter block {b.id} spawned`)
			end
		end
	end)

	t.test("ICE-01-AC2 every spawned block replicates its server record", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		local birchBlocks, mismatches = 0, {}
		for _, b in Ice.all() do
			local part = b.part
			local function check(attr: string, want: any)
				if part:GetAttribute(attr) ~= want then
					table.insert(mismatches, `{b.id}.{attr}={tostring(part:GetAttribute(attr))}~={tostring(want)}`)
				end
			end
			check("Species", b.roll.sp)
			check("Rarity", b.roll.rarity)
			check("Variant", b.roll.va)
			check("Class", b.cls)
			check("Size", b.roll.sz)
			check("Heat", IceLogic.requiredHeat(b.biome, b.cls))
			if b.kind == "biome" and b.biome == Biomes.starter.id and not b.cracked then
				birchBlocks += 1
				local cls = IceClasses.byId[b.cls]
				if b.roll.sz < cls.size[1] or b.roll.sz > cls.size[2] then
					table.insert(mismatches, `{b.id} size {b.roll.sz} outside {b.cls}`)
				end
			end
		end
		t.expect(table.concat(mismatches, "; ")).toBe("")
		t.expect(birchBlocks >= 25).toBe(true) -- 30 slots, a few may be respawning
	end)
end
