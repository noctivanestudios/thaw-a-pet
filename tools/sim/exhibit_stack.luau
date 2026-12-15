--!nocheck
-- Offline integration probe. Keep the actual server's multiplier, accrual,
-- display, steady-income and expiry code. Substitute session services only.
local env = require("./lune_env")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
env.services.CollectionService, env.services.Workspace = {}, {}
local server = env.game:GetService("ServerScriptService").Server
local shared = env.game:GetService("ReplicatedStorage").Shared
local systems = server.Systems
local Bonus = env.require(shared.Logic.BonusLogic)
local Live = env.require(shared.Logic.LiveOpsLogic)
local Cash = env.require(shared.Logic.EconomyLogic)
local Pets = env.require(shared.Config.Pets)
local Spark = env.require(shared.Logic.SparkLogic)
local profile = {
	pets = { a = { id = "a", sp = "ripple_otter", stars = 1, sk = Spark.DEFAULT, sz = 1, va = "normal" } },
	exhibit = { ["1"] = "a" },
	slotsBought = 0,
	collector = { stored = 0 },
	zones = { amber = true },
	milestones = {},
}
local player = {
	SetAttribute = function(self, name, v)
		self[name] = v
	end,
	GetAttribute = function(self, name)
		return self[name]
	end,
}
local flags = {
	doubleCoins = true,
	festival = true,
	incomeRush = true,
	live = Live.modifiers({ income = { mult = 2 } }),
	bonus = Bonus.modifiers({ totals = { income = 1 }, skills = {} }),
}
local dirty, activeUntil, album = 0, os.time() + 1000, 0
local mocks = {
	[server.Data.PlayerData] = {
		get = function()
			return profile
		end,
	},
	[server.Net.Guard] = {},
	[systems.Movement] = {},
	[systems.Perks] = {
		get = function()
			return flags
		end,
		activeUntil = function()
			return activeUntil
		end,
	},
	[systems.Sync] = {
		markDirty = function()
			dirty += 1
		end,
	},
	[systems.Wallet] = {},
}
local function loadSystem(name)
	return luau.load(fs.readFile("src/server/Systems/" .. name .. ".luau"), {
		environment = {
			script = systems[name],
			game = env.game,
			require = function(node)
				return mocks[node] or env.require(node)
			end,
		},
	})()
end
local exhibit = loadSystem("Exhibit")
mocks[systems.Exhibit] = exhibit
local steady = loadSystem("SteadyIncome")
exhibit.setAlbumBonus(function()
	return album
end)
local base = Cash.petIncome(profile.pets.a, Pets.byId.ripple_otter)
assert(base > 0)
local function tick(mult, factor, blocked, syncs)
	local stored = profile.collector.stored
	exhibit.accrue(player, 1)
	assert(math.abs(profile.collector.stored - stored - base * mult) < 1e-6)
	assert(player.IncomeMult == mult and player.IncomePerSec == math.floor(base * mult * 1000 + 0.5) / 1000)
	assert(exhibit.rushBlocked(player) == blocked)
	assert(dirty == syncs, "unexpected HUD refresh count " .. dirty)
	assert(math.abs(exhibit.activityForSync(player) - factor) < 1e-8)
	assert(steady.get(player) == base * 4) -- Double Coins and pet income only
end
assert(exhibit.activityForSync(player) == 1)
tick(24, 1, false, 0)
flags.incomeRush = false
tick(20, 1.25, false, 1)
tick(20, 1.25, false, 1)
album = 0.25
tick(24, 1.2, true, 2)
-- Festival, Album and activity can reach the cap one floating-point ULP short.
album = 0.43000000000000005
assert(exhibit.rushBlocked(player), "43% album should block a fresh Rush")
album = 0.25
activeUntil = 0
tick(20, 1, false, 3)
flags.live = Live.modifiers({ income = { mult = 2 }, coins = { mult = 2 } })
tick(24, 1, true, 4)
flags.live = {}
tick(10, 1, false, 5)
profile.pets.a.src, profile.pets.a.at = "trade", os.time()
assert(steady.get(player, true) == 0 and steady.get(player) == base * 4)
print("Exhibit | 7 accruals, 5 HUD transitions, timed boosts excluded, fresh trade cutoff intact")
