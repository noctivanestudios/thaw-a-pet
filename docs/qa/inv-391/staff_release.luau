--!nocheck
-- INV-02. Standalone Lune. Run the in-game Guard, AdminAgent, StaffCommand, Inbox and audit.
local env = require("../../../tools/sim/lune_env")
local server = env.services.ServerScriptService.Server
local data, systems = server.Data, server.Systems
local players = env.services.Players
local actor = { UserId = 33, Name = "Tester", Parent = players }
local target = { UserId = 11, Name = "Fixture", Parent = players }
local now, role, profile, reply = 0, nil, nil, nil
local function noop() end
local function yes()
	return true
end
env.game.JobId = "offline"
env.services.MessagingService = {}
env.services.TextChatService = {}
env.services.TextService = {
	FilterStringAsync = function()
		return {
			GetNonChatStringForBroadcastAsync = function()
				return "filtered test"
			end,
		}
	end,
}
env.globals.Instance = {
	new = function(name)
		assert(name == "TextChatCommand", "unexpected instance")
		return { Triggered = { Connect = noop } }
	end,
}
players.GetPlayerByUserId = function(_, uid)
	return if uid == actor.UserId then actor elseif uid == target.UserId then target else nil
end
local mocks = {
	[env.services.ReplicatedStorage.Shared.Net] = {
		event = function(name)
			assert(name == "StaffCommand", "unexpected remote")
			return {
				FireClient = function(_, player, result)
					assert(player == actor, "response recipient")
					reply = result
				end,
			}
		end,
	},
	[data.PlayerData] = {
		CHANNEL = "dev",
		USE_MOCK = true,
		save = noop,
		get = function(player)
			return if player == target then profile else nil
		end,
	},
	[systems.StaffAccess] = {
		role = function(uid)
			return if uid == actor.UserId then role else nil
		end,
		charge = yes,
	},
	[systems.KillSwitch] = { isOn = noop },
	[systems.Trade] = { refreshReview = noop },
	[systems.Vouchers] = {
		offered = function()
			return 0
		end,
	},
	[systems.Suspicion] = {},
	[systems.Sync] = { markDirty = noop },
	[systems.Pets] = {},
	[systems.Bans] = {},
	[systems.PetRegistry] = {},
	[systems.Journal] = { log = noop },
}
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end
local Guard = env.require(server.Net.Guard)
Guard.setTransport({ listen = noop, notify = noop, log = error })
env.require(server.Net.RateLimit).setClock(function()
	return now
end)
local Inbox = env.require(systems.AdminInbox)
local Items = env.require(data.ItemSecurity)
local Vouchers = env.require(env.services.ReplicatedStorage.Shared.Logic.VoucherLogic)
local Migrate = env.require(data.Migrate)
local Port = env.require(data.StorePort)
local Audit = env.require(data.AdminAudit)
env.require(systems.AdminAgent).start()

local function send(cmd, value)
	reply = nil
	now += 2
	Guard.dispatch(
		"StaffCommand",
		actor,
		cmd,
		target.UserId,
		{ value = value },
		if cmd == "confirm" then "" else "reviewed paid items"
	)
	return assert(reply, "missing staff reply")
end
local function run(rank, mode)
	role = rank
	profile = { version = 6 }
	Migrate.run(profile)
	Migrate.sanitize(profile)
	assert(Vouchers.add(profile, "incomeRush", "paid", 3), "seed paid stack")
	local audit = Port.memory(rank .. mode)
	Inbox.setPort(audit)
	local preview = send("freeze", if mode == "capped" then "+paid:incomeRush:3" else "+paid:incomeRush:1")
	local tag = "paid:incomeRush"
	if rank == "Helper" then
		assert(preview.error == "permission" and not profile.sec.items[tag], "helper allowed")
		print(rank, mode, preview.error)
		return
	end
	assert(preview.token and not send("confirm", preview.token).error, "initial freeze")
	local before = profile.sec.items[tag]
	assert(before and before.n == (if mode == "capped" then 3 else 1), "wrong initial lock")
	local lift = send("freeze", "-paid:incomeRush:0")
	assert(lift.token, "missing release preview")
	if mode == "replacement" then
		assert(Items.set(profile, "incomeRush", "paid", 0, "separate release", 112, "other"), "resolve earlier lock")
	end
	if mode ~= "unchanged" then
		assert(Items.anomaly(profile, "incomeRush", 2, "new-trade", 113), "new anomaly")
	end
	local expected = table.clone(profile.sec.items[tag])
	local result = send("confirm", lift.token)
	local after = profile.sec.items[tag]
	local ok, rows = Audit.read(audit, target.UserId)
	assert(ok, "audit read")
	local applied, refused = 0, 0
	for _, row in rows do
		if row.phase == "applied" then
			applied += 1
		end
		if row.phase == "refused" then
			refused += 1
		end
	end
	print(
		rank,
		mode,
		result.error or "applied",
		"before",
		expected.n,
		"after",
		if after then after.n else 0,
		"applied",
		applied,
		"refused",
		refused
	)
	assert(profile.vouchers.incomeRush == 3, "balance changed")
	if mode == "unchanged" then
		assert(not result.error and not after and applied == 2 and refused == 0, "valid release")
	else
		assert(
			result.error and after and after.n == expected.n and after.c == expected.c and applied == 1 and refused == 1,
			"stale release cleared " .. mode
		)
	end
	assert(send("confirm", lift.token).error == "token", "token reuse")
end
for _, rank in { "Helper", "Moderator", "Admin", "Owner" } do
	run(rank, "unchanged")
end
for _, mode in { "replacement", "expanded", "capped" } do
	run("Moderator", mode)
end
