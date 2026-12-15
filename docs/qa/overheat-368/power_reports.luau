--!nocheck
-- OVH-02-AC2. One offline Lune process with a private Guard transport and recorder.
local env = require("../../../tools/sim/lune_env")
local server = env.services.ServerScriptService.Server
local systems = server.Systems
local players = env.services.Players
local a = { Name = "Starter", Parent = players, UserId = 11 }
local b = { Name = "Forge", Parent = players, UserId = 22 }
local profiles = {
	[a] = { zones = { birch = true }, settings = { power = "normal" } },
	[b] = { zones = { birch = true, amber = true, forge = true }, settings = { power = "normal" } },
}
local events, modes, dirty = {}, {}, {}
local function noop() end
env.globals.task = {
	spawn = function(fn, ...)
		local ok, err = coroutine.resume(coroutine.create(fn), ...)
		assert(ok, tostring(err))
	end,
	wait = coroutine.yield,
	delay = noop,
}
local mocks = {
	[server.Data.PlayerData] = {
		get = function(player)
			return profiles[player]
		end,
	},
	[systems.Sync] = {
		markDirty = function(player)
			dirty[player] = (dirty[player] or 0) + 1
		end,
	},
	[systems.QA] = { register = noop },
	[systems.Achievements] = {},
	[server.Analytics] = {
		custom = function(player, event, count, fields)
			if event == "ThawModes" then
				table.insert(modes, `{player.Name}/{fields[1]}={count}`)
				return
			end
			table.insert(events, `{player.Name}/{event}/{fields[2]}/{fields[1]}={count}`)
		end,
	},
}
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end
local Guard = env.require(server.Net.Guard)
local Rate = env.require(server.Net.RateLimit)
local Power = env.require(systems.Power)
local Reports = env.require(systems.ThawRejects)
Guard.setTransport({ listen = noop, notify = noop, log = noop })
local now = 0
Rate.setClock(function()
	return now
end)
local rejections = {}
Guard.onReject(function(_, _, reason, count)
	rejections[reason] = (rejections[reason] or 0) + count
end)
Reports.start()
Reports.start() -- must not double-register
Power.start()
for _, v in { 0, 4, 2.5, "3", 1, 3, 1 } do
	Guard.dispatch("PowerSet", a, v)
end
Guard.dispatch("PowerSet", b, 3)
assert(Power.get(b) == "overdrive" and Reports.flush(b) == 0, "independent Forge player")
assert(
	Power.get(a) == "normal" and rejections.args == 4 and rejections.power == 2 and rejections.rate == 1,
	"first burst"
)
now += 0.25
Guard.dispatch("PowerSet", a, 1)
assert(rejections.power == 3 and Power.get(a) == "normal", "one token refill")
local n = Reports.flush(a)
print(`Guard args={rejections.args}, power={rejections.power}, rate={rejections.rate}. ThawRejected rows={n}`)
assert(
	n == 1 and #events == 1 and events[1] == "Starter/ThawRejected/PowerSet/power=3",
	"expected exactly one locked-mode row of 3"
)
assert(Reports.flush(a) == 0, "duplicate flush")
assert(not dirty[a] and dirty[b] == 1, "only the Forge player changed mode")
profiles[a].zones.amber = true
now += 0.25
Guard.dispatch("PowerSet", a, 1)
assert(Power.get(a) == "low" and Reports.flush(a) == 0, "Low should unlock in Amber")
now += 0.25
Guard.dispatch("PowerSet", a, 3)
players.PlayerRemoving:Fire(a)
assert(#events == 2 and events[2] == "Starter/ThawRejected/PowerSet/power=1", "leave failed to drain once")
assert(Reports.flush(a) == 0, "post-leave duplicate")
print(table.concat(events, ", "))
assert(dirty[a] == 1 and profiles[a].settings.power == "low", "only one saved change after Amber")

-- AC7. Inject accepted beam seconds only. No trace or external analytics service is used.
Power.beamTime(b, 2)
Power.beamTime(b, 10, "normal")
Power.beamTime(b, 1)
assert(#modes == 0, "ThawModes fired before departure")
players.PlayerRemoving:Fire(b)
assert(table.concat(modes, ", ") == "Forge/normal=10, Forge/overdrive=3", "beam totals on leave")
assert(Power.flush(b) == 0 and #events == 2, "duplicate mode or rejection rows")
print(table.concat(modes, ", "))

-- Rev 207. Test both sides and the exact value of each ratio threshold.
local logic = env.services.ReplicatedStorage.Shared.Logic
local Heat = env.require(logic.OverheatLogic)
local Modes = env.require(logic.PowerLogic)
local caps = { birch = 0, amber = 10, coral = 8, pine = 7, forge = 6, grotto = 5, polar = 4, sanctum = 3 }
local cases = 0
for zone, cap in caps do
	for _, boundary in { 30, 100, 1000 } do
		for _, delta in { -0.001, 0, 0.001 } do
			local ratio = boundary + delta
			local band = if ratio < 100 then "fair" elseif ratio < 1000 then "brittle" else "shatter"
			for _, core in { false, true } do
				local tool = Heat.tool({ zone = zone, kind = if core then "core" else nil, ratio = ratio })
				local metered = not core and cap > 0 and (ratio < 100 or (zone == "amber" and ratio < 1000))
				local id = `{zone}, core={core}, P={ratio}`
				assert(tool.cap == (if metered then cap else 0) and Heat.canFail(tool) == metered, `capacity {id}`)
				assert(tool.band == (if core then "fair" else band) and tool.weak == (core or ratio >= 30), `band {id}`)
				assert(Modes.controlModes({ birch = true }, metered) == 0, `Birch controls {id}`)
				assert(
					Modes.controlModes(profiles[a].zones, metered) == (if metered then 2 else 0),
					`Amber controls {id}`
				)
				assert(
					Modes.controlModes(profiles[b].zones, metered) == (if metered then 3 else 0),
					`Forge controls {id}`
				)
				for _, mode in { "low", "normal", "overdrive" } do
					assert(Heat.modeFor(tool, mode) == (if metered then mode else "normal"), `{mode} melt {id}`)
				end
				cases += 1
			end
		end
	end
end
print(`Passed {cases} zone, kind and ratio cases across three unlock states and three modes.`)
