--!strict
-- UPG-01: heaters, Beam, Speed (Boots), Net, slots, and the ALB-01 Bestiary Research row. AC1 every
-- number is computed from EconomyData.json and compared to the literal value in the AC; AC2 refusals
-- (insufficient Coins, kind "x", max level, stale level) change nothing, in the pure logic and through
-- the server path; AC4 the Speed card texts; the held heater recipes (AC3 needs a two-player
-- playtest, see docs/notes/UPG-01.md). The engine test needs Play with a player (t.skip otherwise).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Economy = require(Shared.Config.Economy) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local UpgradeLogic = require(Shared.Logic.UpgradeLogic) :: any
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local HeaterModels = require(Shared.HeaterModels) :: any

local function close(a: number?, b: number, eps: number?): boolean
	return type(a) == "number" and math.abs(a - b) <= (eps or 1e-9)
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 0,
		heater = 1,
		beam = 0,
		boots = 0,
		net = 0,
		slotsBought = 0,
		zones = { [Biomes.starter.id] = true },
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function snapshot(p: { [string]: any }): string
	return `{p.coins}|{p.heater}|{p.beam}|{p.boots}|{p.net}|{p.slotsBought}`
end

return function(t: any)
	t.test("the Coins cap keeps whole-number debits exact and is above every price", function()
		local cap = Economy.MAX_COINS
		t.expect(cap).toBe(2 ^ 53 - 1)
		-- at the cap a 60-Coin purchase still lowers the balance by exactly 60 (no free buys)
		t.expect(cap - 60).toBe(9007199254740931)
		t.expect(cap - 60 ~= cap).toBe(true)
		local highest = 0
		for _, h in EconomyData.heaters do
			highest = math.max(highest, h.price or 0)
		end
		for _, z in EconomyData.zones do
			highest = math.max(highest, z.unlock or 0)
		end
		t.expect(highest > 0 and highest < cap).toBe(true)
	end)

	-- AC1 ---------------------------------------------------------------------------------------
	t.test("UPG-01-AC1 Heat Gun 30/100, Boots 60 -> 17, Net 7.3, slot 5 for 400, Large zone 2 heat 150", function()
		-- Heat Gun: heat 30, price 100 (tier 2, bought from tier 1; rev 90: every heat x10)
		local gun = EconomyLogic.heater(2)
		t.expect(gun.name).toBe("Heat Gun")
		t.expect(gun.heat).toBe(30)
		t.expect(UpgradeLogic.price("heater", 1)).toBe(100)
		-- Boots 0 -> 1: price 60, walk speed 17 (rev 100: 16 + 1 x level; was 16.45)
		t.expect(UpgradeLogic.price("boots", 0)).toBe(60)
		t.expect(close(EconomyLogic.walkSpeed(1), 17)).toBe(true)
		-- Net level 1: radius 7.3
		t.expect(close(CatchLogic.netRadius(1), 7.3)).toBe(true)
		-- slot 5: price 400 (4 free slots, the first purchase opens slot 5)
		t.expect(EconomyLogic.slotCount(0)).toBe(4)
		t.expect(EconomyLogic.slotCount(1)).toBe(5)
		t.expect(UpgradeLogic.price("slot", 0)).toBe(400)
		t.expect(UpgradeLogic.sku("slot", 1)).toBe("slot5")
		-- Large in zone 2 needs heat 150 (rev 90: zone heat 30 x need 5; full speed at 300)
		t.expect(IceLogic.requiredHeat(Biomes.list[2].id, "large")).toBe(150)
	end)

	t.test("UPG-01-AC1 thaw time at the full-speed heat equals the class seconds (every zone, class)", function()
		local bad = {}
		for _, biome in Biomes.list do
			for _, cls in EconomyData.classes do
				local need = IceLogic.requiredHeat(biome.id, cls.id)
				local full = IceLogic.fullHeat(cls.id, need)
				local seconds = EconomyLogic.thawTime(cls.id, need, full, 0, nil)
				if not close(seconds, cls.seconds) then
					table.insert(bad, `{biome.id}/{cls.id}: {seconds} ~= {cls.seconds}`)
				end
				-- rev 90: at exactly the needed heat (opened early by a Heat bonus) it thaws slower
				local early = EconomyLogic.thawTime(cls.id, need, need, 0, nil)
				if not close(early, cls.seconds * (full / need) ^ EconomyData.thaw.exponent) then
					table.insert(bad, `{biome.id}/{cls.id} at the need: {early}`)
				end
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- R14 shape: Heat above the full-speed heat thaws no faster (rev 124), less than the need cannot
		-- thaw (R18), Thaw Speed divides (rev 136: the class seconds from EconomyData, were pinned 5 and 3)
		local medium = EconomyLogic.baseSeconds("medium", nil)
		local small = EconomyLogic.baseSeconds("small", nil)
		t.expect(close(EconomyLogic.thawTime("medium", 15, 100, 0, nil), medium)).toBe(true)
		t.expect(EconomyLogic.thawTime("medium", 15, 10, 0, nil)).toBe(math.huge)
		t.expect(close(EconomyLogic.thawTime("medium", 15, 15, 0, nil), medium * 2 ^ 0.6)).toBe(true)
		t.expect(close(EconomyLogic.thawTime("small", 10, 10, 5, nil), small / 1.2)).toBe(true)
		-- paid speed never lowers the minimum below EconomyData thaw.minSeconds (rev 136: with Wide Beam
		-- too, as Small Common's 6 s at Thaw Speed 20 and both boosts is 0.83 s, above the floor)
		local fast = EconomyLogic.thawTime(
			"small",
			10,
			3000000,
			20,
			{ doubleHeat = true, heatRush = true, wideBeam = true, ["huddle:owlParliament"] = true }
		)
		t.expect(fast).toBe(EconomyData.thaw.minSeconds)
	end)

	t.test("UPG-01 prices and caps of every level come from EconomyData", function()
		local bad = {}
		for tier = 1, #EconomyData.heaters - 1 do
			if UpgradeLogic.price("heater", tier) ~= EconomyData.heaters[tier + 1].price then
				table.insert(bad, `heater {tier}`)
			end
		end
		if UpgradeLogic.price("heater", #EconomyData.heaters) ~= nil then
			table.insert(bad, "heater max")
		end
		for _, kind in { "beam", "boots", "net" } do
			local d = EconomyData[kind]
			for level = 0, d.maxLevel - 1 do
				if UpgradeLogic.price(kind, level) ~= math.floor(d.base * d.growth ^ level) then
					table.insert(bad, `{kind} {level}`)
				end
			end
			if UpgradeLogic.price(kind, d.maxLevel) ~= nil then
				table.insert(bad, `{kind} max`)
			end
			if UpgradeLogic.TRACKS[kind].max ~= d.maxLevel then
				table.insert(bad, `{kind} cap`)
			end
		end
		for i, price in EconomyData.slots.prices do
			if UpgradeLogic.price("slot", i - 1) ~= price then
				table.insert(bad, `slot {i}`)
			end
		end
		if UpgradeLogic.price("slot", #EconomyData.slots.prices) ~= nil then
			table.insert(bad, "slot max")
		end
		t.expect(table.concat(bad, ", ")).toBe("")
		-- caps: heater 12, Beam 20, Boots 48 (rev 100), Net 30, slots bought 6 (4 + 6 = 10, R7)
		t.expect(UpgradeLogic.TRACKS.heater.max).toBe(12)
		t.expect(UpgradeLogic.TRACKS.beam.max).toBe(20)
		t.expect(UpgradeLogic.TRACKS.boots.max).toBe(48)
		t.expect(UpgradeLogic.TRACKS.net.max).toBe(30)
		t.expect(EconomyLogic.slotCount(UpgradeLogic.TRACKS.slot.max)).toBe(10)
		t.expect(EconomyLogic.slotCount(6, { exhibitPlus = true, vip = true })).toBe(14)
		-- the legacy constants read the same file (EXH-01, Sync and Arc01 use them)
		t.expect(Economy.BASE_SLOTS).toBe(EconomyData.slots.free)
		t.expect(Economy.SLOT_COSTS[1]).toBe(EconomyData.slots.prices[1])
		t.expect(Economy.BEAM_BASE).toBe(EconomyData.beam.base)
		t.expect(Economy.BEAM_MAX).toBe(EconomyData.beam.maxLevel)
	end)

	-- AC2 ---------------------------------------------------------------------------------------
	t.test("UPG-01-AC2 refusals: short Coins, kind 'x', max level, stale level; nothing changes", function()
		local cases: { { p: { [string]: any }, kind: any, expected: number?, want: string } } = {
			{ p = profile({ coins = 59 }), kind = "boots", want = "not enough coins" },
			{ p = profile({ coins = 99 }), kind = "heater", want = "not enough coins" },
			{ p = profile({ coins = 0 / 0 }), kind = "net", want = "not enough coins" },
			{ p = profile({ coins = 1e6 }), kind = "x", want = "option" },
			{ p = profile({ coins = 1e6 }), kind = 5, want = "option" },
			{ p = profile({ coins = 1e6 }), kind = nil, want = "option" },
			{ p = profile({ coins = 1e6 }), kind = string.rep("b", 40), want = "option" },
			{ p = profile({ coins = 1e18, boots = 48 }), kind = "boots", want = "max level" },
			{ p = profile({ coins = 1e18, heater = 12 }), kind = "heater", want = "max level" },
			{ p = profile({ coins = 1e18, slotsBought = 6 }), kind = "slot", want = "max level" },
			{ p = profile({ coins = 1e6 }), kind = "boots", expected = 2, want = "stale" }, -- skips a level
			{ p = profile({ coins = 1e6, boots = 1 }), kind = "boots", expected = 1, want = "stale" }, -- double tap
		}
		for i, c in cases do
			local before = snapshot(c.p)
			local ok, reason = UpgradeLogic.check(c.p, c.kind, c.expected)
			t.expect(`{i}:{tostring(ok)}:{tostring(reason)}`).toBe(`{i}:false:{c.want}`)
			t.expect(snapshot(c.p)).toBe(before)
		end
		-- the next level is accepted, and only that track moves
		local p = profile({ coins = 60 })
		local ok, reason, price, nextLevel = UpgradeLogic.check(p, "boots", 1)
		t.expect(ok).toBe(true)
		t.expect(reason).toBe(nil)
		t.expect(price).toBe(60)
		t.expect(nextLevel).toBe(1)
		t.expect(UpgradeLogic.apply(p, "boots")).toBe(1)
		t.expect(snapshot(p)).toBe("60|1|0|1|0|0") -- Coins are spent by Systems/Wallet, not by apply
	end)

	-- AC4 ---------------------------------------------------------------------------------------
	t.test("UPG-01-AC4 Speed card: 16.0 -> 17.0, 17.0 -> 18.0, 64.0 at the max (rev 100)", function()
		local c0 = UpgradeLogic.card(profile({ coins = 1000, boots = 0 }), "boots", nil)
		t.expect(c0.title).toBe("Speed")
		t.expect(c0.line).toBe("Walk speed 16.0 -> 17.0 studs/s")
		t.expect(c0.price).toBe(60)
		t.expect(c0.affordable).toBe(true)
		local c1 = UpgradeLogic.card(profile({ coins = 1000, boots = 1 }), "boots", nil)
		t.expect(c1.line).toBe("Walk speed 17.0 -> 18.0 studs/s")
		t.expect(c1.price).toBe(96) -- 60 x 1.6135 (rev 100: the 2.15 curve sampled 1.6 times as densely)
		local c30 = UpgradeLogic.card(profile({ coins = 1e18, boots = 48 }), "boots", nil)
		t.expect(c30.line).toBe("Walk speed 64.0 studs/s (max)")
		t.expect(c30.maxed).toBe(true)
		t.expect(c30.price).toBe(nil)
		t.expect(c30.affordable).toBe(false)
		t.expect(c30.reason).toBe("max level")
		t.expect(close(EconomyLogic.walkSpeed(2), 18)).toBe(true)
		t.expect(EconomyLogic.walkSpeed(48)).toBe(64)
		-- short of Coins: the card says how many more
		local short = UpgradeLogic.card(profile({ coins = 20, boots = 0 }), "boots", nil)
		t.expect(short.affordable).toBe(false)
		t.expect(short.need).toBe("Need 40 more")
	end)

	t.test("UPG-01 other cards: heater Heat line, Beam, Net, slots before -> after", function()
		local h = UpgradeLogic.card(profile({ coins = 100 }), "heater", nil)
		t.expect(h.title).toBe("Heater: Pocket Heater")
		t.expect(h.line).toBe("Heat 10 -> 30 (Heat Gun)")
		t.expect(h.note).toBe("") -- 2026-12-06 owner: no "Opens ... ice" note on the heater
		t.expect(h.affordable).toBe(true)
		local zones = { [Biomes.list[1].id] = true, [Biomes.list[2].id] = true }
		local h2 = UpgradeLogic.card(profile({ coins = 0, heater = 2, zones = zones }), "heater", nil)
		t.expect(h2.line).toBe("Heat 30 -> 100 (Thermal Blaster)")
		t.expect(h2.note).toBe("") -- rev 123: the heater card has no opens note
		t.expect(h2.need).toBe("Need 600 more") -- rev 122 price
		local hMax = UpgradeLogic.card(profile({ heater = 12 }), "heater", nil)
		t.expect(hMax.title).toBe("Heater: Divine Sun")
		t.expect(hMax.line).toBe("Heat 3M (max)")
		-- rev 90: the card shows the player's Heat, heater x (1 + bonus) (the snapshot's heatBonus)
		local boosted = UpgradeLogic.card(profile({ coins = 0, heatBonus = 0.5 }), "heater", nil)
		t.expect(boosted.line).toBe("Heat 15 -> 45 (Heat Gun)")
		t.expect(boosted.note).toBe("")
		local b2 = UpgradeLogic.card(profile({ coins = 0, heatBonus = 0.5, zones = zones }), "heater", nil)
		t.expect(b2.note).toBe("")
		t.expect(UpgradeLogic.card(profile({ heatBonus = 5 }), "heater", nil).line).toBe("Heat 20 -> 60 (Heat Gun)")
		-- rev 90: Thaw Speed (was Beam Width): the thaw time cut, +4 % a level (line width 1 / (1 + 0.04 x level))
		local thaw = UpgradeLogic.card(profile({}), "beam", nil)
		t.expect(thaw.title).toBe("Thaw Speed")
		t.expect(thaw.line).toBe("Thaw speed +0% -> +4%")
		t.expect(thaw.note).toBe("")
		t.expect(UpgradeLogic.card(profile({ beam = 20 }), "beam", nil).line).toBe("Thaw speed +80% (max)")
		t.expect(UpgradeLogic.card(profile({}), "net", nil).line).toBe("Net radius 7.0 -> 7.3 studs")
		-- 2026-12-06 owner: the Net note shows how the catch ring speed changes
		t.expect(UpgradeLogic.card(profile({}), "net", nil).note).toBe("Bigger net, catch ring +0% -> +6% faster")
		t.expect(UpgradeLogic.card(profile({ net = 10 }), "net", nil).note)
			.toBe("Bigger net, catch ring +60% -> +66% faster")
		t.expect(UpgradeLogic.card(profile({}), "slot", nil).line).toBe("Slots 4 -> 5")
		t.expect(UpgradeLogic.card(profile({ slotsBought = 6 }), "slot", nil).line).toBe("Slots 10 (max)")
		t.expect(UpgradeLogic.decimal(16)).toBe("16.0")
		t.expect(UpgradeLogic.decimal(16.45)).toBe("16.45")
	end)

	-- ALB-01 rev 35: Bestiary research is the sixth row of the panel (the Bestiary has no buy button);
	-- FOL-02 (rev 60) added follow slots as the seventh; rev 106 (OVH-03) the three tool rows after them.
	t.test("ALB-01 Bestiary Research row: sixth track, prices from EconomyData, 0..4, card texts", function()
		t.expect(table.concat(UpgradeLogic.KINDS, ","))
			.toBe("heater,beam,boots,net,slot,bestiary,follow,cooling,capacity")
		local prices = EconomyData.bestiary.research
		t.expect(UpgradeLogic.TRACKS.bestiary.max).toBe(#prices)
		t.expect(UpgradeLogic.TRACKS.bestiary.sink).toBe("Bestiary")
		for level = 0, #prices - 1 do
			t.expect(UpgradeLogic.price("bestiary", level)).toBe(prices[level + 1])
		end
		t.expect(UpgradeLogic.price("bestiary", #prices)).toBe(nil)
		local fresh = profile({ coins = prices[1] - 1 })
		t.expect(UpgradeLogic.level(fresh, "bestiary")).toBe(0) -- a save without the field
		local c = UpgradeLogic.card(fresh, "bestiary", nil)
		t.expect(c.title).toBe("Bestiary Research")
		t.expect(c.line).toBe("Heat +0% -> +5%") -- rev 90: research's part of the Heat bonus
		t.expect(c.note).toBe("Unfound pets: shape and zone") -- rev 81
		t.expect(c.need).toBe("Need 1 more")
		t.expect(UpgradeLogic.card(profile({ bestiaryLevel = 2 }), "bestiary", nil).note)
			.toBe("Unfound pets: chance per zone")
		t.expect(UpgradeLogic.card(profile({ bestiaryLevel = 4 }), "bestiary", nil).line).toBe("Heat +20% (max)")
		local before = snapshot(fresh)
		t.expect(select(2, UpgradeLogic.check(fresh, "bestiary", 1))).toBe("not enough coins")
		t.expect(snapshot(fresh)).toBe(before)
	end)

	-- Spec rev 20: Birch spawns no Titan or Core blocks, so no heater claims to open them there.
	t.test("UPG-01 heater opens only classes the zone spawns (rev 20: no Birch Titan or Core)", function()
		local birchOnly = { [Biomes.list[1].id] = true }
		-- Birch Titan needs 150 (heater 4, 300) and Birch Core 500 (heater 5, 1000)
		t.expect(#UpgradeLogic.opens(birchOnly, 100, 300)).toBe(0)
		t.expect(#UpgradeLogic.opens(birchOnly, 300, 1000)).toBe(0)
		local zone2 = { [Biomes.list[2].id] = true }
		local opened = UpgradeLogic.opens(zone2, 300, 1000) -- zone 2 Titan needs 450
		t.expect(#opened).toBe(1)
		t.expect(opened[1].class).toBe("titan")
	end)

	-- AC3 (data half): one part-built heater per tier -------------------------------------------
	t.test("UPG-01-AC3 data: every heater tier has a distinct part-built model with a grip and a tip", function()
		local seen: { [string]: number } = {}
		for tier, h in EconomyData.heaters do
			local r = HeaterModels.recipe(tier)
			t.expect(r.id).toBe(h.id)
			local sig = `{r.body}|{r.nozzle}|{r.fins}|{r.rings}|{r.crest}|{r.color:ToHex()}|{r.glow:ToHex()}`
			t.expect(seen[sig]).toBe(nil)
			seen[sig] = tier
			local model = Instance.new("Model")
			local handle = HeaterModels.build(tier, model)
			t.expect(handle.Name).toBe("Handle")
			t.expect(handle.Parent).toBe(model)
			t.expect(handle:FindFirstChild("Tip") ~= nil).toBe(true)
			t.expect(model:GetAttribute("HeaterTier")).toBe(tier)
			t.expect(model:GetAttribute("HeaterId")).toBe(h.id)
			local parts = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
					t.expect(d.CanCollide or d.Anchored).toBe(false)
					t.expect(d.Massless).toBe(true)
					if d ~= handle then
						local weld = d:FindFirstChildOfClass("WeldConstraint")
						t.expect(weld ~= nil and weld.Part0 == handle).toBe(true)
					end
				end
			end
			t.expect(parts >= 4 and parts <= 60).toBe(true) -- HTR-01-AC1 budget (was 20 before HTR-01)
			model:Destroy()
		end
	end)

	-- Server path (AC2, AC3 owner side, AC4 walk speed) -----------------------------------------
	t.test("UPG-01-AC2/AC4 server: BuyUpgrade refuses without change, buys spend and apply", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Upgrades = require(Server.Systems.Upgrades) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local HeaterTool = require(Server.Systems.HeaterTool) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local prof = PlayerData.get(p)
		local humanoid = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		t.expect(prof ~= nil and humanoid ~= nil).toBe(true)
		local hum = humanoid :: Humanoid
		local saved = {
			coins = prof.coins,
			heater = prof.heater,
			beam = prof.beam,
			boots = prof.boots,
			net = prof.net,
			slotsBought = prof.slotsBought,
			exhibit = table.clone(prof.exhibit),
			ftue = prof.ftue.step,
		}
		PlayerData.markQA(p)
		local ok, err = pcall(function()
			prof.heater, prof.boots, prof.slotsBought = 1, 0, 0
			Wallet.setForQA(p, 59)
			-- AC2: short Coins and kind "x": refused with a reason, Coins and levels unchanged
			for _, c in { { kind = "boots", want = "not enough coins" }, { kind = "x", want = "option" } } do
				local okB, why = Upgrades.buy(p, c.kind)
				t.expect(okB).toBe(false)
				t.expect(why).toBe(c.want)
				t.expect(prof.coins).toBe(59)
				t.expect(prof.boots).toBe(0)
			end
			-- AC4: two Speed purchases, walk speed 17 then 18 on the server-set character (rev 100)
			Wallet.setForQA(p, 60 + 96 + 100)
			t.expect((Upgrades.buy(p, "boots", 1))).toBe(true)
			t.expect(prof.coins).toBe(196)
			t.expect(close(hum.WalkSpeed, 17, 1e-4)).toBe(true)
			local okTap, whyTap = Upgrades.buy(p, "boots", 1) -- a second tap for the same level
			t.expect(okTap).toBe(false)
			t.expect(whyTap).toBe("stale")
			t.expect(prof.coins).toBe(196)
			t.expect((Upgrades.buy(p, "boots", 2))).toBe(true)
			t.expect(prof.boots).toBe(2)
			t.expect(close(hum.WalkSpeed, 18, 1e-4)).toBe(true)
			-- AC3 owner side: the Heat Gun replaces the Pocket Heater in the hand
			t.expect((Upgrades.buy(p, "heater"))).toBe(true)
			t.expect(prof.heater).toBe(2)
			t.expect(prof.coins).toBe(0)
			local tool = HeaterTool.find(p)
			t.expect(tool ~= nil and tool.Parent == p.Character).toBe(true)
			t.expect(tool and tool:GetAttribute("HeaterId")).toBe("heatgun")
			-- AC4: Boots 48 by QA -> 64 (rev 100), another Speed purchase refused with Coins unchanged
			t.expect(Upgrades.setForQA(p, "boots", 48)).toBe(true)
			t.expect(close(hum.WalkSpeed, 64, 1e-4)).toBe(true)
			Wallet.setForQA(p, 1e12)
			local okMax, whyMax = Upgrades.buy(p, "boots")
			t.expect(okMax).toBe(false)
			t.expect(whyMax).toBe("max level")
			t.expect(prof.coins).toBe(1e12)
		end)
		-- restore the tester's profile
		prof.heater, prof.beam, prof.boots, prof.net = saved.heater, saved.beam, saved.boots, saved.net
		prof.slotsBought, prof.exhibit, prof.ftue.step = saved.slotsBought, saved.exhibit, saved.ftue
		Wallet.setForQA(p, saved.coins)
		Movement.apply(p)
		HeaterTool.equip(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
