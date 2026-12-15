--!strict
-- ANA-01 local journey. Run in its own Lune process, never in Studio.
-- Exercise the server handlers with an in-memory profile and a recorder.
local env = require("./lune_env")
local roblox = require("@lune/roblox")
local services = env.services
local server = services.ServerScriptService.Server
local systems = server.Systems
local shared = services.ReplicatedStorage.Shared
local function noop() end
local sleeping
local function spawn(fn, ...)
	local thread = coroutine.create(fn)
	local ok, err = coroutine.resume(thread, ...)
	assert(ok, tostring(err))
	if coroutine.status(thread) == "suspended" then
		sleeping = thread
	end
end
-- The background timers stop at their first wait. No wall-clock game loop runs.
env.globals.task = { spawn = spawn, defer = spawn, wait = coroutine.yield }
env.globals.Instance = {
	new = function()
		return { Destroy = noop, SetAttribute = noop }
	end,
}
env.globals.RaycastParams = {
	new = function()
		return {}
	end,
}
env.globals.Random = {
	new = function(seed)
		return env.Random.new(seed or 353)
	end,
}
services.MarketplaceService = {}
services.CollectionService = {
	AddTag = noop,
	GetTagged = function()
		return {}
	end,
}
services.Workspace = {
	FindFirstChild = noop,
	Raycast = noop,
	GetServerTimeNow = os.clock,
	GetAttribute = function(_, key)
		if key == "Weather" then
			return "blizzard"
		end
		return nil
	end,
	SetAttribute = noop,
	WaitForChild = function()
		return {}
	end,
}
local root = {
	IsA = function(_, name)
		return name == "BasePart"
	end,
}
local player = {
	UserId = 101,
	Name = "Fixture",
	DisplayName = "Fixture",
	SetAttribute = noop,
	Parent = services.Players,
	Character = {
		FindFirstChild = function()
			return root
		end,
		GetPivot = function()
			return roblox.CFrame.identity
		end,
	},
	IsA = function(_, name)
		return name == "Player"
	end,
}
local partner = table.clone(player)
partner.UserId = 102
partner.Name, partner.DisplayName = "Partner", "Partner"
env.globals.typeof = function(obj)
	return if obj == player then "Instance" else typeof(obj)
end
services.Players.GetPlayers = function()
	return { player }
end
local Migrate = env.require(server.Data.Migrate)
local profile = { version = Migrate.CURRENT }
Migrate.run(profile)
Migrate.sanitize(profile)
local Analytics = env.require(server.Analytics)
local keys = roblox.Enum.AnalyticsCustomFieldKeys
local calls = {}
local function record(who, name, value, fields)
	assert(who == player or who == partner, "wrong player")
	table.insert(calls, { who = who, name = name, value = value, fields = fields })
end
Analytics.setBackend({
	onboarding = function(who, step, name)
		record(who, name, step)
		return true
	end,
	custom = record,
	economy = function(who, flow, currency, amount, balance, kind, sku)
		record(who, kind, amount, { flow, currency, balance, sku })
	end,
})
local function expect(sequence)
	local actual = {}
	for i, call in calls do
		actual[i] = call.name
	end
	local names = table.concat(actual, ",")
	assert(names == sequence, `expected {sequence}, got {names}`)
	print(`ok  {sequence}`)
	local result = calls
	calls = {}
	return result
end

local Ice = {
	ftue = function(who, step)
		return Analytics.funnel(who, step, profile.ftue)
	end,
}
local mocks = {
	[shared.Net] = {
		event = function()
			return { FireClient = noop }
		end,
	},
	[server.Net.Guard] = { on = noop },
	[server.Data.PlayerData] = {
		get = function(who)
			return if who == player then profile else nil
		end,
	},
	[systems.KillSwitch] = {
		withholds = function()
			return false
		end,
	},
	[systems.Sync] = { addProvider = noop, markDirty = noop, petAdded = noop },
	[systems.Journal] = { log = noop, coins = noop },
	[systems.Weather] = {
		effects = function()
			return { catchCoins = 1 }
		end,
		current = function()
			return "blizzard"
		end,
	},
	[systems.Ice] = Ice,
	[systems.Perks] = {
		get = function()
			return {}
		end,
		setCoreWarmth = noop,
	},
	[systems.Exhibit] = {
		autoFill = noop,
		refresh = noop,
		incomePerSecond = function()
			return 50
		end,
	},
	[systems.Achievements] = { catchFlags = {} },
	[systems.Focus] = { start = noop, add = noop },
	[systems.Movement] = {
		walkSpeed = function()
			return 16
		end,
		check = function()
			return true, env.require(shared.Logic.ZoneLogic).barrierFront(2)
		end,
	},
	[systems.Titles] = { check = noop },
	[systems.HeaterTool] = { equip = noop },
	[systems.QA] = { register = noop },
	[systems.VipDaily] = {},
	[systems.SteadyIncome] = {},
	[systems.Bonuses] = {
		netRadius = function()
			return 7
		end,
	},
	[systems.RareFind] = { chase = noop },
	[systems.Encounters] = { new = noop },
}
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end

-- Supply the four milestones normally detected from input and world geometry.
for _, step in { "Spawned", "IceTargeted", "TraceStarted", "TraceCompleted" } do
	Ice.ftue(player, step)
	Ice.ftue(player, step)
end
expect("Spawned,IceTargeted,TraceStarted,TraceCompleted")
local Rewards = env.require(systems.Rewards)
local Catch = env.require(systems.Catch)
Catch.start()
local catchLoop = assert(sleeping, "catch loop did not start")
local Biomes = env.require(shared.Config.Biomes)
local species = env.require(shared.Config.Pets).list[1]
local function catch(seconds)
	local prize =
		Rewards.create(player, { sp = species.id, sz = 1, va = "normal", rarity = species.rarity, sk = 9 }, "thaw")
	prize.mode = "catch"
	prize.cls = "large"
	assert(Rewards.grant(prize, seconds), "grant refused")
	assert(not Rewards.grant(prize, seconds), "duplicate grant")
end
catch(3.25)
local first = expect("NewSpecies,Catch,PetCaught,FirstPet")
assert(first[3].value == 3.25, `expected 3.25 seconds, got {first[3].value}`)
assert(first[3].fields[keys.CustomField01.Name] == species.rarity, "rarity missing")
assert(first[3].fields[keys.CustomField02.Name] == "S+", "grade missing")
assert(first[3].fields[keys.CustomField03.Name] == "large|blizzard", "class or weather missing")
catch(2)
expect("Catch,PetCaught,SecondPet")

-- Resume only the catch loop, at the end of a freeze with a known safe spot.
-- The physical block may still fail to spawn. A loss must not count as a refreeze.
Catch.recheckSpot = function()
	return roblox.CFrame.identity
end
Ice.timeLeft = function()
	return 10
end
for _, success in { true, false } do
	Ice.spawnRefrozen = function()
		return if success then { id = "fixture-ice", part = { SetAttribute = noop } } else nil
	end
	local prize =
		Rewards.create(player, { sp = species.id, sz = 1, va = "normal", rarity = species.rarity, sk = 9 }, "thaw")
	prize.at, prize.biome, prize.cls = roblox.Vector3.zero, Biomes.starter.id, "small"
	assert(Rewards.release(prize, "catch"), "release failed")
	Catch.runFor(player).freeze = { at = 0, why = "far" }
	local ok, err = coroutine.resume(catchLoop)
	assert(ok, tostring(err))
	assert(not Catch.runFor(player), "runner left active")
	if success then
		local refrozen = expect("CatchRefrozen")
		assert(refrozen[1].fields[keys.CustomField01.Name] == "far", "refreeze reason")
		assert(refrozen[1].fields[keys.CustomField02.Name] == species.rarity, "refreeze rarity")
	else
		assert(#calls == 0 and prize.state == "discarded", "failed spawn counted")
	end
end

-- Seed the next-zone gate and sufficient Coins so the test does not simulate a grind.
profile.coins = 1000000
local Upgrades = env.require(systems.Upgrades)
assert(Upgrades.buy(player, "heater", 2))
assert(not Upgrades.buy(player, "heater", 2), "duplicate accepted")
local upgraded = expect("Heater,FirstUpgrade,HeaterBought")
assert(upgraded[1].fields[3] == profile.coins and upgraded[1].fields[1] == "sink", "wrong debit")
local zones = env.require(systems.Zones)
local gate = env.require(shared.Logic.ZoneGateLogic)
for id in gate.set(Biomes.starter.id) do
	profile.album[id] = { d = true, v = {} }
end
local second = Biomes.list[2].id
assert(zones.handle(player, "unlock", second))
assert(not zones.handle(player, "unlock", second), "duplicate unlock")
local unlocked = expect("Zone,ZoneUnlocked,SecondZone")
assert(unlocked[1].fields[3] == profile.coins and unlocked[1].fields[4] == second, "zone debit")
assert(profile.ftue.step == 8, "funnel incomplete")

-- Feed the real Core Ice listener one completed share. Stub the physical block and trace input.
local joined, cracked
Ice.onJoined = function(fn)
	joined = fn
end
Ice.onShareCracked = function(fn)
	cracked = fn
end
Ice.onShareProgress = noop
Ice.thawFor = noop
Ice.spawnBlock = function(_, kind, roll)
	return { id = "fixture-core", kind = kind, cls = roll.cls, roll = roll, part = { SetAttribute = noop }, seed = 295 }
end
Ice.openShared = function(block)
	block.share = { total = 1, work = { [player] = { length = 1, lines = 1 } } }
end
Ice.setThawFactor = noop
local Core = env.require(systems.CoreIce)
Core.start()
local block = assert(Core.spawn(), "core failed")
joined(player, block)
joined(player, block)
block.cracked = true
cracked(block)
cracked(block)
local core = expect("CoreIceJoined,CoreIce,NewSpecies,Catch,PetCaught,CoreIceRewarded,CoreIceEnd")
assert(core[5].value == 0 and core[5].fields[keys.CustomField03.Name] == "core|blizzard", "instant grant")
assert(core[2].fields[1] == "source" and core[2].fields[4] == "reward", "core credit")

-- One pet gift through the normal two-sided commit, with two in-memory profiles.
local other = { version = Migrate.CURRENT }
Migrate.run(other)
Migrate.sanitize(other)
local profiles = { [player] = profile, [partner] = other }
root.Position = roblox.Vector3.zero
env.game.JobId, env.game.PlaceId = "fixture", 0
services.Players.GetPlayerByUserId = function(_, id)
	return if id == partner.UserId then partner else player
end
local data = mocks[server.Data.PlayerData]
data.get = function(who)
	return profiles[who]
end
data.USE_MOCK = true
data.save = noop
local pendingRecipient
local function snapshot(t)
	local copy = {}
	for k, value in t do
		copy[k] = if type(value) == "table" then snapshot(value) else value
	end
	return copy
end
data.saveConfirmed = function(who, _, check)
	if who == partner then
		pendingRecipient = snapshot(profiles[who])
	end
	return check(profiles[who])
end
mocks[systems.KillSwitch].refusal = noop
mocks[systems.Exhibit].publishFollower = noop
mocks[systems.Sync].petsRemoved = noop
mocks[systems.Settings] = {}
mocks[systems.PetRegistry] = { note = noop }
mocks[systems.Vouchers] = {
	isSaving = function()
		return false
	end,
}
mocks[systems.Perks].policy = function()
	return { paidTrading = true }
end
mocks[systems.Journal].indexTrade = noop
mocks[systems.Journal].indexOne = noop
mocks[systems.Journal].indexOpen = function()
	return true
end
Ice.inFocus = function()
	return false
end
local ledger = {}
mocks[server.Data.TradeStore] = {
	decide = function(id, proposed)
		ledger[id] = ledger[id] or proposed
		return ledger[id].state, ledger[id]
	end,
}
local now = 0
env.globals.os = {
	time = os.time,
	clock = function()
		return now
	end,
}
local countdown = env.require(shared.Logic.TradeLogic).COUNTDOWN
local timer
env.globals.task.delay = function(seconds, fn)
	if seconds == countdown then
		timer = fn
	end
end
local Trade = env.require(systems.Trade)
assert(Trade.invite(player, partner.UserId))
assert(Trade.respond(partner, Trade.invitesOf(partner)[1].id, true))
local gift = profile.followers[1]
assert(Trade.setOffer(player, { gift }))
local seen = Trade.sessionOf(player).offer
for _, who in { player, partner } do
	assert(Trade.setReady(who, true, seen))
end
assert(Trade.confirm(player, seen))
assert(Trade.confirm(partner, seen))
assert(Trade.confirm(partner, seen))
assert(#calls == 0, "premature trade")
now += countdown
timer()
timer()
assert(profile.pets[gift] == nil and other.pets[gift], "gift not committed")
local trade = expect("TradeCompleted,NewSpecies,TradeCompleted")
assert(trade[1].who == player and trade[3].who == partner, "missing side")

-- Simulate a crash after event delivery but before the recipient's final save.
-- The last confirmed snapshot still has pendingTrade. Recovery must not double count.
assert(pendingRecipient.pendingTrade ~= "" and not pendingRecipient.pets[gift], "expected pending gift")
assert(Trade.settle(partner, pendingRecipient), "settle failed")
assert(pendingRecipient.pets[gift] and #calls == 0, "recovered gift was lost or logged twice")

-- No marketplace calls. The real grant and receipt callbacks only see a local offer and profile.
local Purchases = env.require(systems.Purchases)
local Receipts = env.require(systems.Receipts)
local offer = table.clone(env.require(shared.Products).byKey.coinsS)
offer.id = 90001
local purchaseEnv = table.clone(Purchases.env)
purchaseEnv.playerFor = function()
	return player
end
purchaseEnv.offerForProduct = function()
	return offer
end
purchaseEnv.save = function()
	return false
end
local receipt =
	{ PlayerId = player.UserId, ProductId = offer.id, PurchaseId = "fixture-ana", CurrencySpent = offer.price }
assert(Receipts.process(receipt, purchaseEnv) == "NotProcessedYet", "failed save acknowledged")
assert(#calls == 0, "failed save logged as a purchase")
purchaseEnv.save = function(_, confirm)
	return confirm(profile)
end
assert(Receipts.process(receipt, purchaseEnv) == "PurchaseGranted", "grant failed")
assert(Receipts.process(receipt, purchaseEnv) == "PurchaseGranted", "replay failed")
local purchased = expect("IAP,PurchaseConfirmed")
assert(purchased[1].fields[2] == "Vouchers" and purchased[1].fields[3] == 1, "receipt balance")
assert(purchased[2].fields[keys.CustomField01.Name] == "coinsS", "product missing")
