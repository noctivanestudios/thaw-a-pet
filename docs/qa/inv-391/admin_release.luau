--!nocheck
-- INV-02. Standalone Lune process. Delay a real Writer message until after the lock changes.
local env = require("../../../tools/sim/lune_env")
local sss = env.services.ServerScriptService
local data, systems, admin = sss.Server.Data, sss.Server.Systems, sss.Admin
local function noop() end
local receive, profile, sent
local target = { UserId = 11, Name = "Fixture" }
local actor = { userId = 99, name = "Tester", channel = "dev" }
env.services.TextService = {}
env.game.JobId = "offline"
env.globals.task = {
	spawn = function(fn, ...)
		fn(...)
	end,
}
local mocks = {
	[admin.Channels] = {},
	[data.PlayerData] = {
		CHANNEL = "dev",
		USE_MOCK = true,
		onLoaded = noop,
		save = noop,
		get = function()
			return profile
		end,
		setMessageHandler = function(fn)
			receive = fn
		end,
	},
	[systems.Trade] = { sessionOf = noop, isResolving = noop, refreshReview = noop },
	[systems.Vouchers] = {
		offered = function()
			return 0
		end,
	},
	[systems.Suspicion] = { onHard = noop, onTier = noop },
	[systems.Sync] = { markDirty = noop },
	[systems.QA] = { register = noop },
	[systems.Pets] = {},
	[systems.PetRegistry] = { onConflict = noop },
	[systems.Journal] = { log = noop },
}
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end
local Writer = env.require(admin.Writer)
local act = assert(Writer.kind("act"), "admin action")
local inbox = env.require(systems.AdminInbox)
local security = env.require(data.ItemSecurity)
local actions = env.require(data.AdminActions)
local migrate = env.require(data.Migrate)
local voucher = env.require(env.services.ReplicatedStorage.Shared.Logic.VoucherLogic)
local ports = env.require(data.StorePort)
local audit = env.require(data.AdminAudit)
local stores = env.require(data.Stores)
local function checkKey(key)
	assert(key == stores.profileKey(target.UserId), "unexpected profile key")
end
local channel = {
	id = "dev",
	profiles = {
		GetAsync = function(_, key)
			checkKey(key)
			return { Data = Writer.deepCopy(profile) }
		end,
		MessageAsync = function(_, key, message)
			checkKey(key)
			sent = Writer.deepCopy(message)
			return true
		end,
	},
}
inbox.start()
local function run(mode)
	sent = nil
	channel.admin = ports.memory(mode)
	inbox.setPort(channel.admin)
	profile = { version = 6 }
	migrate.run(profile)
	migrate.sanitize(profile)
	assert(voucher.add(profile, "incomeRush", "paid", 3), "seed paid copies")
	local release = { k = "freeze", scope = "item", sku = "incomeRush", origin = "paid", on = false, n = 0 }
	local lock = table.clone(release)
	lock.on, lock.n, lock.caseId = true, 1, "c7"
	local ctx = { now = 90, reason = "reviewed paid item", auditId = "original" }
	assert(actions.apply(profile, lock, ctx).ok, "seed lock")
	local payload, _, why = act.preview(actor, channel, { target = target.UserId, act = release })
	assert(payload, tostring(why))
	local queued, err = act.commit(actor, channel, payload, "release reviewed unit")
	assert(queued and queued.queued and sent, tostring(err))
	-- The saved profile was unchanged through confirmation. Only the delivery is delayed.
	if mode == "replacement" then
		assert(
			actions.apply(
				profile,
				{ k = "freeze", scope = "item", origin = "paid", sku = "incomeRush", n = 0, on = false, caseId = "c7" },
				ctx
			).ok,
			"resolve earlier case"
		)
	end
	if mode ~= "unchanged" then
		assert(security.anomaly(profile, "incomeRush", 2, "another-trade", 110), "new trade hold")
	end
	local tag = "paid:incomeRush"
	local before = Writer.deepCopy(profile.sec.items[tag])
	local acknowledgements = 0
	local function processed()
		acknowledgements += 1
	end
	receive(target, profile, sent, processed)
	receive(target, profile, sent, processed)
	assert(acknowledgements == 2 and profile.vouchers.incomeRush == 3, "delivery or replay")
	local ok, rows = audit.read(channel.admin, target.UserId)
	assert(ok, "audit read")
	local outcomes = {}
	for _, row in rows do
		if row.id == sent.id and row.phase ~= "queued" then
			table.insert(outcomes, row.phase)
		end
	end
	local after = profile.sec.items[tag]
	print(
		mode,
		"before",
		before.c,
		before.n,
		"after",
		if after then after.c else "-",
		if after then after.n else 0,
		"audit",
		table.concat(outcomes, ",")
	)
	assert(#outcomes == 1, "expected one outcome")
	if mode == "unchanged" then
		return after == nil and outcomes[1] == "applied"
	end
	return after ~= nil
		and after.n == before.n
		and after.c == before.c
		and after.r == before.r
		and after.at == before.at
		and outcomes[1] == "refused"
end
local failures = {}
for _, mode in { "unchanged", "replacement", "expanded" } do
	if not run(mode) then
		table.insert(failures, mode)
	end
end
assert(#failures == 0, "unexpected item release result: " .. table.concat(failures, ", "))
