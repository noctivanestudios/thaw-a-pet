--!nocheck
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local V = require("@lune/roblox").Vector3
local env = require("../../../tools/sim/lune_env")
local shared = env.services.ReplicatedStorage.Shared
local C = env.require(shared.Logic.CatchLogic)
local snap = env.require(shared.Logic.SnapshotLogic)
local source = fs.readFile("docs/qa/r361pairs/r364_server.luau")
local server = fs.readFile("src/server/Systems/Catch.luau"):gsub("\r", "")
local head = assert(server:find("local function ringTick(", 1, true), "ringTick missing")
local tail = assert(server:find("\nend", head, true), "ringTick end missing")
local actual = server:sub(head, tail + 3) .. "\nreturn ringTick"
local cfg = { studio = true, server = true, running = true, solo = true }
local player = {
	Character = {
		FindFirstChildOfClass = function()
			return { Health = cfg.health }
		end,
	},
	GetNetworkPing = function()
		return 0
	end,
}
local run
local W = {
	GetServerTimeNow = function()
		return 1000 + cfg.tick
	end,
	GetAttribute = function()
		return cfg.live
	end,
	Raycast = function(_, origin, dir)
		assert(origin == cfg.root and dir.Y == -11, "unexpected floor ray")
		return if cfg.floor then { Position = V.new(0, cfg.floor, 0) } else nil
	end,
}
local calls = 0
local M = {
	isStunned = function()
		return cfg.stun == true
	end,
	check = function()
		calls += 1
		return cfg.ok, if cfg.ok then cfg.root else nil
	end,
}
local catch = {
	runFor = function(who)
		assert(who == player, "wrong owner")
		return run
	end,
}
local systems = { Catch = catch, Movement = M }
local services = {
	Workspace = W,
	Players = {
		GetPlayers = function()
			return if cfg.solo then { player } else { player, {} }
		end,
	},
	RunService = {
		IsStudio = function()
			return cfg.studio
		end,
		IsServer = function()
			return cfg.server
		end,
		IsRunning = function()
			return cfg.running
		end,
	},
	ServerScriptService = { Server = { Systems = systems } },
	ReplicatedStorage = { Shared = { Logic = { CatchLogic = C } } },
}
local game = {
	GameId = 0,
	PlaceId = 0,
	GetService = function(_, k)
		return services[k]
	end,
}
local callbacks = {}
local function install()
	return luau.load(source, {
		debugName = "r364",
		environment = {
			game = game,
			require = function(x)
				return x
			end,
			task = {
				delay = function(dt, fn)
					assert(dt == 240, "timer")
					table.insert(callbacks, fn)
				end,
			},
		},
	})()
end
local panelOpen = {}
local ringTick = luau.load(actual, {
	debugName = "Catch.ringTick",
	environment = {
		Movement = M,
		CatchLogic = C,
		Vector3 = V,
		Vector2 = require("@lune/roblox").Vector2,
		Workspace = W,
		panelOpen = panelOpen,
		reachListeners = {},
	},
})()
local bases = table.clone(C)
local unstunned = M.isStunned
local function restored()
	for k, v in bases do
		assert(C[k] == v, k)
	end
	assert(M._R364 == nil and M.isStunned == unstunned, "movement not restored")
end
for _, key in { "studio", "server", "running", "solo", "live" } do
	local before = cfg[key]
	cfg[key] = not before
	assert(not pcall(install), key)
	cfg[key] = before
	restored()
end
for _, key in { "PlaceId", "GameId" } do
	game[key] = 1
	assert(not pcall(install), key)
	game[key] = 0
	restored()
end
services.ReplicatedStorage.Shared.Logic.CatchLogic = table.freeze(table.clone(C))
assert(not pcall(install), "frozen module")
services.ReplicatedStorage.Shared.Logic.CatchLogic = C
restored()
local function one(name)
	local pet = V.new(10.928112, 0, -766.672974)
	cfg.root = V.new(14.47705, 6.54048, -773.3584)
	cfg.health = if name == "dead" then 0 else 100
	cfg.stun = name == "stun"
	cfg.ok = name ~= "invalid"
	cfg.floor = if name == "no-floor" then nil else 0
	panelOpen[player] = name == "panel"
	cfg.tick = (cfg.tick or 0) + 1
	if name == "far" or name == "rewind" then
		pet += V.new(22, 0, 0)
	end
	if name == "jump" then
		cfg.root += V.new(0, 6, 0)
	end
	local attrs = { Pose = snap.encode(1000 + cfg.tick, pet, V.new(1, 0, 0), 0), State = "running" }
	run = {
		r = { pos = pet, speed = 20.8, vanished = name == "dig" },
		world = { reach = 7.9 },
		owner = player,
		ring = 0.3994,
		rate = 0.2,
		inRangeFor = 0,
		outFor = 0.1,
		giveUpFor = 0.1,
		farFor = 0.1,
		state = if name == "dig" then "dig" else "running",
		trail = {},
		part = {
			GetAttribute = function(_, key)
				return attrs[key]
			end,
			SetAttribute = function(_, key, value)
				attrs[key] = value
			end,
		},
	}
	if name == "rewind" then
		bases.record(run.trail, cfg.tick - 0.15, V.new(cfg.root.X, 0, cfg.root.Z))
	end
	C.record({}, cfg.tick, pet)
	C.record(run.trail, cfg.tick, pet)
	local pre = if name == "prechecked" then true else nil
	ringTick(run, 0.1, {}, cfg.root, cfg.tick, name ~= "beat", pre, if pre then cfg.root else nil)
	return { attrs.InRange, attrs.Ring, run.ring, run.inRangeFor, run.outFor, run.giveUpFor, run.farFor }
end
local tests =
	{ "flat", "no-floor", "invalid", "rewind", "dig", "far", "jump", "panel", "dead", "stun", "beat", "prechecked" }
local baseline = {}
for i, name in tests do
	baseline[i] = one(name)
end
local checks = calls
calls = 0
assert(install().active, "install")
local api = M._R364
assert(not pcall(install), "double install")
assert(api == M._R364, "nested attempt changed capture")
for i, name in tests do
	local got = one(name)
	for j, value in baseline[i] do
		assert(got[j] == value, name .. " changed outcome")
	end
	local page = api.read(i, 1)
	assert(page.total == i and #page.rows == 1 and page.active and not page.problem, name)
	local row = page.rows[1]
	assert(row.seq == i and row.chase == i, name)
	if name == "stun" then
		assert(row.status == "stunned", name)
	elseif name == "beat" then
		assert(row.status == "step", name)
	else
		assert(row.status == "decision" and row.after == got[3] and row.flag == got[1], name)
		assert(row.valid == cfg.ok and row.alive == (cfg.health > 0), name)
		if row.valid then
			assert(row.ground == cfg.floor and row.root[2] == cfg.root.Y, name)
			assert(row.rewind == C.rewind(0) and row.radius == 7.9, name)
		end
		if name == "rewind" then
			assert(row.near and row.match[1] ~= row.pet[1], name)
		end
		if name == "dig" then
			assert(row.paused and row.flag and row.after == row.before, name)
		end
		if name == "panel" or name == "dead" then
			assert(row.near and not row.stepped, name)
		end
		if name == "flat" then
			assert(row.flag and row.at[2] == 3, name)
		end
		if name == "no-floor" then
			assert(not row.flag and row.at[2] > 6, name)
		end
	end
end
assert(checks == calls, "extra movement checks")
local final = api.stop()
assert(#final.rows == #tests and final.conflicts == 0 and not final.active and not final.problem, "stop")
assert(#serde.encode("json", final) > 500, "serialization")
restored()
assert(install().active, "reinstall")
callbacks[1]()
assert(M._R364.read().active, "old timeout removed new capture")
callbacks[2]()
restored()
assert(install().active, "error reinstall")
local original = W.GetServerTimeNow
W.GetServerTimeNow = function()
	error("expected observation fault")
end
assert(one("flat")[1], "observer fault changed gameplay")
W.GetServerTimeNow = original
assert(M._R364.stop().problem:find("expected observation fault", 1, true), "unreported error")
restored()
assert(install().active, "conflict reinstall")
local replacement = function()
	return false
end
C.inRange = replacement
assert(M._R364.stop().conflicts == 1 and C.inRange == replacement, "clobbered newer hook")
C.inRange = bases.inRange
restored()
print(
	string.format(
		"PASS %d ringTick fixtures, %d checks each run, %d rows, refusal, timeout, restore, error, conflict",
		#tests,
		checks,
		#final.rows
	)
)
