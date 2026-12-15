-- Local regression for reward cards, helpers, events and album notifications.
-- Exercise the actual wallet with only session services replaced.
local env = require("./lune_env")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local server = env.game:GetService("ServerScriptService").Server
local systems = server.Systems
local economy = env.require(env.game:GetService("ReplicatedStorage").Shared.Config.Economy)
local max = economy.MAX_COINS
local player = { Name = "wallet" }
local profile, paused
local analytics, journal, dirty = 0, 0, 0
local mocks = {
	[server.Data.PlayerData] = {
		get = function()
			return profile
		end,
	},
	[systems.KillSwitch] = {
		withholds = function(source)
			return source == paused
		end,
		tellWithheld = function() end,
	},
	[server.Analytics] = {
		economy = function(_, _, amount)
			analytics += amount
		end,
	},
	[systems.Sync] = {
		markDirty = function()
			dirty += 1
		end,
	},
	[systems.Journal] = {
		coins = function(_, flow, amount)
			if flow == "source" then
				journal += amount
			end
		end,
	},
}
local wallet = luau.load(fs.readFile("src/server/Systems/Wallet.luau"), {
	environment = {
		script = systems.Wallet,
		game = env.game,
		require = function(node)
			return mocks[node] or env.require(node)
		end,
	},
})()
local probes = 0
local function check(source, amount, expected, refused)
	local before = profile and profile.coins
	local earned = profile and profile.stats and profile.stats.coinsEarned
	analytics, journal, dirty = 0, 0, 0
	local balance, credited = wallet.add(player, amount, source, "probe")
	assert(credited == expected and (balance == nil) == (refused == true), source)
	assert(journal == credited and analytics == credited and dirty == (if credited > 0 then 1 else 0))
	if before then
		assert(profile.coins - before == credited)
		assert(refused or profile.coins == balance)
	end
	if earned then
		assert(profile.stats.coinsEarned - earned == credited)
	end
	probes += 1
end
for _, source in { "Catch", "Comet", "CoreIce", "GreatIce", "Milestone", "Income" } do
	profile = { coins = max - 5, stats = { coinsEarned = 0 } }
	paused = source
	check(source, 10, 0)
	paused = nil
	check(source, 0, 0)
	check(source, 3, 3)
	check(source, 50, 2)
	check(source, 50, 0)
	for _, bad in { 0 / 0, math.huge, -1, 0.5 } do
		check(source, bad, 0, true)
	end
	profile = { coins = 0 }
	check(source, 5, 0, true)
	profile = nil
	check(source, 5, 0, true)
end
print(`Wallet payout, balance, earned, sync and accounting agree in {probes} cases`)
