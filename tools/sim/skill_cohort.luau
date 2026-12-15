--!nocheck
-- Offline integration of the real Bonuses.start/tick/recompute path. Three
-- synthetic profiles, validated positions and a controlled one-second clock.
-- No network, saved data, rewards, character movement or visual replication.
local env = require("./lune_env")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local V = require("@lune/roblox").Vector3
local noop = function() end
local server = env.game:GetService("ServerScriptService").Server
local shared = env.game:GetService("ReplicatedStorage").Shared
local systems = server.Systems
local profiles, positions, offers, queued = {}, {}, {}, {}
local function join(id, x)
	local player = {
		UserId = id,
		GetAttribute = function(self, k)
			return self[k]
		end,
		SetAttribute = function(self, k, v)
			self[k] = v
		end,
	}
	positions[player] = V.new(x, 0, 0)
	profiles[player] = { pets = {}, exhibit = {}, followers = {}, album = {}, net = 20, followSlots = 5 }
	offers[player] = {}
	return player
end
local a, b, c = join(1, 0), join(2, -4), join(3, 15)
local onLeave, change, readMods, heartbeat
local now = 0
local magnet = 0
local function ice(id, rarity, x)
	return {
		BlockId = id,
		Position = V.new(x, 0, 0),
		Rarity = rarity,
		Biome = "birch",
		Heat = 1,
		IsA = function(_, class)
			return class == "BasePart"
		end,
		GetAttribute = function(self, k)
			return self[k]
		end,
	}
end
local best, other = ice("premium", "epic", 45), ice("lesser", "rare", 16)
local blocks = { best, other }
local cold, received = {}, {}
env.services.CollectionService = {
	GetTagged = function(_, tag)
		assert(tag == "IceBlock")
		return blocks
	end,
}
env.services.Players = {
	GetPlayers = function()
		return { a, b, c }
	end,
	PlayerRemoving = {
		Connect = function(_, cb)
			onLeave = cb
		end,
	},
}
local sessions = {
	[shared.Net] = {
		event = function(name)
			return {
				FireClient = function(_, p, id)
					if name == "KeenNose" then
						received[p] = id
					end
				end,
			}
		end,
	},
	[server.Analytics] = { custom = noop },
	[server.Data.PlayerData] = {
		get = function(p)
			return profiles[p]
		end,
		onLoaded = noop,
	},
	[server.Net.Guard] = { on = noop },
	[server.Net.Contracts] = {
		get = function()
			return {}
		end,
	},
	[server.PetMeta.Huddles] = { list = {}, REVEAL = "" },
	[systems.Movement] = {
		areaAt = function()
			return "birch"
		end,
		lastValid = function(p)
			return positions[p]
		end,
		apply = noop,
	},
	[systems.Heat] = {
		of = function()
			return 10
		end,
		setPets = noop,
	},
	[systems.Overheat] = {
		setStatsSource = noop,
		cooling = function(p, id)
			return if cold[p] == id then 3 else nil
		end,
	},
	[systems.Perks] = {
		setBonusProvider = function(cb)
			readMods = cb
		end,
		get = function(p)
			return { bonus = readMods(p) }
		end,
	},
	[systems.Sync] = { markDirty = noop, addProvider = noop },
	[systems.Pets] = {
		onGranted = noop,
		onRemoved = noop,
		setHuddleCheck = noop,
		tradeSet = function(p)
			return offers[p]
		end,
	},
	[systems.Exhibit] = {
		slotCount = function()
			return 1
		end,
		onPublished = function(cb)
			change = cb
		end,
		setHuddleIncome = noop,
		setHuddleKeep = noop,
		collect = function(p, source)
			assert(p == c and source == "magnet")
			magnet += 1
		end,
	},
}
local bonuses = luau.load(fs.readFile("src/server/Systems/Bonuses.luau"), {
	environment = {
		script = systems.Bonuses,
		game = env.game,
		require = function(node)
			return sessions[node] or env.require(node)
		end,
		os = {
			clock = function()
				return now
			end,
			time = os.time,
		},
		task = {
			spawn = function(cb)
				heartbeat = coroutine.wrap(cb)
				assert(heartbeat() == 1)
			end,
			defer = function(cb)
				table.insert(queued, cb)
			end,
			wait = coroutine.yield,
		},
	},
})()
bonuses.start()
local function tick(seconds)
	assert((seconds or 1) >= 0)
	for _, cb in queued do
		cb()
	end
	table.clear(queued)
	now += seconds or 1
	assert(heartbeat() == 1)
end
local function follow(p, ...)
	local profile = profiles[p]
	profile.followers = { ... }
	for _, id in profile.followers do
		profile.pets[id] = { id = id, sp = id, stars = 1 }
	end
	change(p)
end
local function check(p, hearth, frost)
	local m = 1
	for _, mod in readMods(p) or {} do
		if mod.id == "pet.hearth" then
			m *= mod.mult
		end
	end
	assert(math.abs(1 / m - 1 - hearth) < 1e-6, "hearth " .. (1 / m - 1))
	assert(math.abs(bonuses.frostNear(p) - frost) < 1e-6, "frost " .. bonuses.frostNear(p))
end
follow(a, "flare_fennec", "walrus_pup")
follow(b, "solar_phoenix", "beluga")
tick()
assert(a.Hearth == 1 and b.Hearth == 4)
assert(a.Frost and b.Frost and a.Frost < b.Frost)
local lower, higher = a.Frost * 0.04, b.Frost * 0.04
for _, p in { a, b, c } do
	check(p, 0.12, higher)
end
for _, x in { 16, 16.01, 17, 20, 20.01, 25 } do
	positions[c] = V.new(x, 0, 0)
	tick()
	if x <= 16 then
		check(c, 0.12, higher)
	elseif x <= 20 then
		check(c, 0.03, lower)
	else
		check(c, 0, 0)
	end
end
positions[c] = V.new(15, 0, 0)
positions[b] = nil
tick()
check(c, 0.03, lower)
positions[b] = V.new(-4, 0, 0)
offers[b] = { solar_phoenix = true, beluga = true }
change(b)
tick()
check(c, 0.03, lower)
offers[b] = {}
change(b)
tick()
check(c, 0.12, higher)
follow(b)
tick()
check(c, 0.03, lower)
assert(not b.Hearth and not b.Frost)
onLeave(a)
tick()
check(c, 0, 0)
local radius = c.NetRadius
follow(c, "manta_glider", "silverbirch_stag", "snow_hare", "longsnout")
tick()
assert(c.NetRadius > radius)
local magnetStart = now
local state = bonuses.state(c)
assert(state.skills.sureFoot.uid == "silverbirch_stag" and state.skills.magnet)
assert(state.lines.snow_hare.st == "off" and state.lines.silverbirch_stag.st == "on")
follow(c, "manta_glider", "snow_hare", "longsnout", "howl_wolf")
follow(b, "moon_maid")
cold[c] = best.BlockId
tick()
assert(bonuses.state(c).lines.snow_hare.st == "on" and c.NetRadius > radius)
assert(received[c] == "lesser" and received[b] == "premium")
best.ReservedBy = 3
cold[c] = nil
tick()
assert(received[b] == "lesser" and received[c] == "premium")
positions[c] = nil
tick()
assert(received[c] == "" and received[b] == "lesser")
positions[c] = V.new(15, 0, 0)
best.Heat = 11
other.Cracked = true
tick()
assert(received[c] == "" and received[b] == "")
best.Heat = 1
best.ReservedBy = nil
tick()
assert(received[c] == "premium" and received[b] == "premium")
follow(b)
follow(c, "longsnout")
tick()
assert(received[c] == "" and received[b] == "")
local skill = env.require(shared.Logic.BonusLogic)
local interval = skill.skillValues("magnet", state.skills.magnet.s).minutes * 60
tick(magnetStart + interval - now - 1)
assert(magnet == 0)
tick()
assert(magnet == 1)
tick(0)
assert(magnet == 1)
follow(c)
tick()
assert(c.NetRadius == radius)
tick(interval)
assert(magnet == 1)
print(
	"Bonuses | three profiles, strongest aura, both distance edges, missing root, offer, store, leave, tie handoff, private Keen Nose, Net and Magnet passed"
)
