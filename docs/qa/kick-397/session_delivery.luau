--!nocheck
-- ADM-05. Standalone Lune regression. Reader, Writer, PlayerData and AdminInbox
-- run unchanged. The queue and profile session below are local test doubles.
local env = require("../../../tools/sim/lune_env")
local sss = env.services.ServerScriptService
local data, systems, admin = sss.Server.Data, sss.Server.Systems, sss.Admin
local players = env.services.Players
local actor = { userId = 99, name = "Tester", channel = "dev" }
local id = 11
local job = "e2ae8077-400b-412e-bc4d-13162355494f"
local adminJob = "34501110-5671-45dd-99ca-78adebe7b24d"
local reason = "filtered test reason"
local fixture = {}
local function noop() end
local function sync(fn, ...)
	local ok, why = coroutine.resume(coroutine.create(fn), ...)
	assert(ok, tostring(why))
end
local function signal()
	local s = {}
	function s:Connect(fn)
		self.fire = fn
	end
	return s
end
env.game.JobId = job
env.game.PlaceId = 123
env.game.PlaceVersion = 17
env.services.TextService = {}
local warnings = {}
env.globals.warn = function(message)
	table.insert(warnings, message)
end
env.globals.task = { spawn = sync, defer = sync, wait = coroutine.yield }
players.PlayerAdded = signal()
players.GetPlayerByUserId = function(_, uid)
	if uid == id and fixture.player and fixture.player.Parent == players then
		return fixture.player
	end
	return nil
end
sss.ServerPackages = { ProfileStore = {} }
local ports = env.require(data.StorePort)
local stores = env.require(data.Stores)
table.insert(stores.DEVELOPMENT_PLACE_IDS, env.game.PlaceId)
local accountKey = stores.profileKey(id)
local profiles = {}
local function wakeRemote()
	fixture.wakes += 1
	return false -- Simulate the profile notification being lost after durable enqueue.
end
local channel = { id = "dev", profiles = profiles, admin = ports.memory("test-audit") }
function channel.publish(_ping)
	fixture.pings += 1
	return false, "simulated ping lost"
end
local function session(jobId)
	return { PlaceId = env.game.PlaceId, JobId = jobId }
end
function profiles:GetAsync(key)
	assert(key == accountKey, "unexpected read target")
	if fixture.read == "throw" then
		error("simulated unreadable profile")
	end
	if fixture.read == "missing" then
		return nil
	end
	return {
		Data = ports.deepCopy(fixture.profile.Data),
		Session = ports.deepCopy(fixture.visible),
		SessionLoadCount = fixture.load,
	}
end
function profiles:MessageAsync(key, msg)
	assert(key == accountKey, "unexpected delivery target")
	fixture.attempts += 1
	if fixture.send == "throw" then
		error("simulated rejected message")
	end
	if fixture.send == "refuse" then
		return false
	end
	table.insert(fixture.queue, ports.deepCopy(msg))
	wakeRemote()
	return true
end
function profiles.StartSessionAsync(_, key, params)
	assert(key == accountKey and not params.Cancel(), "unexpected session request")
	local profile = {
		SessionLoadCount = fixture.load,
		Session = session(job),
		Data = ports.deepCopy(env.require(data.Template)),
		OnSessionEnd = signal(),
		active = true,
		Reconcile = noop,
		Save = noop,
	}
	function profile:AddUserId(uid)
		assert(uid == id, "unexpected associated user")
	end
	function profile:IsActive()
		return self.active
	end
	function profile:EndSession()
		self.active = false
	end
	function profile:MessageHandler(fn)
		self.receive = fn
	end
	fixture.profile = profile
	return profile
end
local mocks = {
	[admin.Channels] = {
		get = function(channelId)
			assert(channelId == "dev", "unknown channel")
			return channel
		end,
	},
	[sss.ServerPackages.ProfileStore] = {
		New = function(name)
			assert(name == stores.names("dev").profiles, "unexpected profile channel")
			return profiles
		end,
	},
	[systems.Suspicion] = { onHard = noop, onTier = noop },
	[systems.Sync] = { markDirty = noop },
	[systems.QA] = { register = noop },
	[systems.Pets] = {},
	[systems.PetRegistry] = { onConflict = noop },
	[systems.Journal] = {
		log = function(player, kind, fields)
			assert(player == fixture.player and kind == "admin", "unexpected journal target")
			table.insert(fixture.events, ports.deepCopy(fields))
		end,
	},
}
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end
local writer = env.require(admin.Writer)
local kick = assert(writer.kind("kick"), "missing kick action")
local inbox = env.require(systems.AdminInbox)
local playerData = env.require(data.PlayerData)
local audit = env.require(data.AdminAudit)
local ban = env.require(data.BanLogic)
inbox.setPort(channel.admin)
inbox.start()
playerData.start()
local function join(load)
	local player = { UserId = id, Name = "Fixture", Parent = players }
	function player:Kick(text)
		table.insert(fixture.kicks, { who = self, text = text })
	end
	fixture.player = player
	fixture.load = load
	fixture.visible = session(job)
	players.PlayerAdded.fire(player)
	assert(fixture.profile.receive and playerData.get(player) == fixture.profile.Data, "profile listener not installed")
	return player
end
local function leave()
	local player = fixture.player
	players.PlayerRemoving:Fire(player)
	player.Parent = nil
	fixture.visible = nil
	assert(not fixture.profile.active and not playerData.get(player), "session still active")
end
local function reset()
	if fixture.player and fixture.player.Parent then
		leave()
	end
	fixture = { queue = {}, wakes = 0, pings = 0, attempts = 0, kicks = {}, events = {}, acks = 0 }
	channel.admin = ports.memory("fixture-audit")
	inbox.setPort(channel.admin)
	join(7)
end
local function consoleCall(fn, ...)
	env.game.JobId = adminJob
	local result = table.pack(fn(...))
	env.game.JobId = job
	return table.unpack(result, 1, result.n)
end
local function preview()
	return consoleCall(
		kick.preview,
		actor,
		channel,
		{ target = id, job = "ignored", load = 200, reason = "client text" }
	)
end
local function commit(p)
	return consoleCall(kick.commit, actor, channel, p, reason)
end
local function deliver(msg)
	local before = fixture.acks
	fixture.profile.receive(msg, function()
		fixture.acks += 1
	end)
	assert(fixture.acks == before + 1, "delivery must invoke processed once")
end

local function idle()
	assert(
		fixture.attempts == 0 and #fixture.queue == 0 and fixture.pings == 0 and #fixture.kicks == 0,
		"unexpected delivery or kick"
	)
end
local function phase(expectation, messageId)
	for _, key in { audit.key(id), audit.FEED_KEY } do
		local rows = channel.admin.dump()[key]
		assert(rows, "missing audit entries")
		local found = 0
		for _, row in rows.e do
			if row.phase == expectation and (not messageId or row.id == messageId) then
				assert(
					row.target == id and row.by == actor.userId and row.ch == "dev" and row.act.k == "kick",
					"audit identity"
				)
				assert(row.reason == reason, "unfiltered audit reason")
				local applied = expectation == "applied"
				assert(
					row.placeVersion == 17
						and row.via == (if applied then "game" else "place")
						and row.job == (if applied then job else adminJob),
					"wrong audit origin"
				)
				found += 1
			end
		end
		assert(found == 1, "expected one " .. expectation .. " record in " .. key)
	end
end
local function prepared()
	local payload, view, why = preview()
	assert(payload and view and view.online, tostring(why))
	idle()
	return payload
end
local function queued()
	local p = prepared()
	local ack, err = commit(p)
	assert(ack and ack.queued and not err, tostring(err))
	assert(fixture.attempts == 1 and #fixture.queue == 1 and #fixture.kicks == 0, "expected one deferred message")
	assert(fixture.pings == 0 and fixture.wakes == 1, "durable message required when wake is lost")
	local m = fixture.queue[1]
	phase("queued", m.id)
	assert(
		m.kind == "kick" and m.target == id and m.by == actor.userId and m.ch == channel.id,
		"recipient or issuer changed"
	)
	assert(m.job == job and m.load == 7 and m.reason == reason, "sender must use the read session and filtered reason")
	assert(type(m.id) == "string" and #m.id > 0 and m.id == ack.id, "missing message id")
	return m
end
for _, mode in
	{ "missing", "offline", "unreadable", "no job", "empty job", "missing load", "zero load", "fractional load" }
do
	reset()
	if mode == "missing" then
		fixture.read = "missing"
	elseif mode == "offline" then
		fixture.visible = nil
	elseif mode == "unreadable" then
		fixture.read = "throw"
	elseif mode == "no job" then
		fixture.visible.JobId = nil
	elseif mode == "empty job" then
		fixture.visible.JobId = ""
	elseif mode == "missing load" then
		fixture.load = nil
	elseif mode == "zero load" then
		fixture.load = 0
	elseif mode == "fractional load" then
		fixture.load = 1.25
	end
	local payload, _, why = preview()
	assert(not payload and why, "unauthorized preview: " .. mode)
	idle()
end
print("PASS no usable online session refuses preview")
for _, mode in { "left", "job changed", "same job rejoin", "read failure" } do
	reset()
	local p = prepared()
	if mode == "left" then
		leave()
	elseif mode == "job changed" then
		fixture.visible = session("different-job")
	elseif mode == "same job rejoin" then
		leave()
		join(8)
	elseif mode == "read failure" then
		fixture.read = "throw"
	end
	local result, err = commit(p)
	assert(not result and err, "must reject stale preview: " .. mode)
	idle()
end
print("PASS session changes during preview and confirm")
for _, mode in { "refuse", "throw" } do
	reset()
	fixture.send = mode
	local result, err = commit(prepared())
	assert(not result and err, "failed message reported as queued")
	phase("failed")
	assert(
		fixture.attempts > 0 and #fixture.queue == 0 and fixture.pings == 0 and #fixture.kicks == 0,
		"failed delivery must not cause a kick"
	)
end
print("PASS failed and thrown delivery do not kick")
reset()
local msg = queued()
assert(playerData.sessionLoadCount(fixture.player) == 7, "active load count missing")
local initial = fixture.profile.Data.coins
deliver(msg)
assert(#fixture.kicks == 1 and fixture.kicks[1].who == fixture.player, "active session missed kick")
phase("applied", msg.id)
assert(
	#fixture.events == 1
		and fixture.events[1].act == "kicked"
		and fixture.events[1].a == msg.id
		and fixture.events[1].by == actor.userId,
	"kick missing in the journal"
)
assert(fixture.kicks[1].text == ban.KICK_MESSAGE, "unexpected player-facing text")
assert(fixture.profile.Data.coins == initial, "unrelated balance changed")
local previous = fixture.player
local oldCallback = fixture.profile.receive
leave()
assert(not playerData.sessionLoadCount(previous), "stale player retained session count")
join(8)
assert(playerData.sessionLoadCount(fixture.player) == 8, "rejoined load count missing")
oldCallback(msg, function()
	error("released profile acknowledged a live message")
end)
assert(#fixture.kicks == 1, "released callback still active")
deliver(msg)
assert(#fixture.kicks == 1 and fixture.acks == 2, "message replay kicked a later session")
phase("applied", msg.id)
assert(#fixture.events == 1, "stale message logged as another kick")
print("PASS delayed profile delivery, callback and same-server replay")
for _, mode in
	{
		"new load",
		"different job",
		"foreign channel",
		"different recipient",
		"missing load",
		"missing job",
		"bad id",
		"bad issuer",
		"bad reason",
		"short reason",
	}
do
	reset()
	local message = queued()
	if mode == "new load" then
		leave()
		join(8)
	elseif mode == "different job" then
		message.job = "other"
	elseif mode == "foreign channel" then
		message.ch = "other"
	elseif mode == "different recipient" then
		message.target = id + 1
	elseif mode == "missing load" then
		message.load = nil
	elseif mode == "missing job" then
		message.job = nil
	elseif mode == "bad id" then
		message.id = ""
	elseif mode == "bad issuer" then
		message.by = 0
	elseif mode == "bad reason" then
		message.reason = string.rep("x", 201)
	elseif mode == "short reason" then
		message.reason = "x"
	end
	deliver(message)
	assert(#fixture.kicks == 0 and #fixture.events == 0, "wrong player or session: " .. mode)
	local refused = false
	for _, row in channel.admin.dump().feed.e do
		assert(row.phase ~= "applied", "stale message marked applied")
		refused = refused or (row.phase == "refused" and row.id == message.id and row.via == "game")
	end
	assert(refused == (mode == "new load" or mode == "different job"), "unexpected refusal status: " .. mode)
end
print("PASS stale delivery after rejoin and misrouted messages acknowledged without effect")

local handler = env.require(admin.Handler)
local staff = env.require(admin.Staff)
local rbac = env.require(data.Rbac)
local sender = { UserId = actor.userId, Name = actor.name }
channel.staff = ports.memory("fixture-staff")
local members = rbac.empty()
members.members[tostring(sender.UserId)] = { r = "Moderator" }
channel.staff.update(rbac.KEY, function()
	return members
end)
-- Populate the local role cache by refreshing with no token (no charge).
staff.authorize(sender, "dev", "commit", "kick", { target = id }, nil)
assert(staff.join(sender, "dev"), "staff session unavailable")
local function console(mode)
	reset()
	local function now()
		return 100
	end
	local api = handler.new({
		roleOf = staff.roleOf,
		authorize = staff.authorize,
		audit = staff.audit,
		filter = function(text, uid)
			assert(text == "fixture raw input" and uid == sender.UserId, "wrong text source")
			return if mode == "filter" then nil else reason
		end,
		kind = writer.kind,
		channel = mocks[admin.Channels].get,
		newId = writer.newId,
		defaultChannel = "dev",
		now = now,
		clock = now,
		log = noop,
		warn = error,
	})
	api.join(sender)
	local pending, why = consoleCall(
		api.handle,
		sender,
		"preview",
		{ kind = "kick", args = { target = id, job = "ignored", load = 999 } }
	)
	assert(pending and pending.token, tostring(why))
	idle()
	if mode == "audit" then
		channel.admin.failNext(1)
	end
	if mode == "revoked" then
		channel.staff.update(rbac.KEY, function(old)
			old.rev += 1
			old.members[tostring(sender.UserId)] = nil
			return old
		end)
	end
	local args = { token = pending.token, reason = "fixture raw input", target = id + 9, job = "wrong", load = 200 }
	local out, err = consoleCall(api.handle, sender, "commit", args)
	if mode == "success" then
		assert(out and out.queued and not err, tostring(err))
		local m = fixture.queue[1]
		assert(m.target == id and m.reason == reason and m.job == job and m.load == 7, "untrusted confirmation fields")
		local key = "quota_" .. sender.UserId
		assert(#channel.staff.dump()[key] == 1, "expected one authorized action")
		for _, row in channel.admin.dump().feed.e do
			assert(row.phase ~= "applied", "effect reported before receiver observed it")
		end
		assert(not consoleCall(api.handle, sender, "commit", args) and #fixture.queue == 1, "consumed token reused")
		deliver(m)
		assert(#fixture.kicks == 1 and #fixture.events == 1, "kick or journal missing")
	else
		assert(not out and err, "expected refusal")
		idle()
	end
end
console("filter")
local previousWarnings = #warnings
console("audit")
assert(
	#warnings == previousWarnings + 1 and string.find(warnings[#warnings], "audit append failed", 1, true),
	"unexpected audit failure warning"
)
console("success")
console("revoked")
print("PASS real Handler, staff authorization, filter and audit failure, single-use token and trusted delivery")

-- Confirm removing the old kick listener did not remove distinct ban enforcement.
reset()
local callbacks = {}
mocks[systems.LiveOps] = {
	onMessage = function(kind, fn)
		callbacks[kind] = fn
	end,
}
local bans = env.require(systems.Bans)
local store = ports.memory("fixture-bans")
bans.setPort(store)
bans.start()
assert(not callbacks.kick and callbacks.ban, "unexpected moderation subscriptions")
callbacks.ban({ u = id })
assert(#fixture.kicks == 0, "empty ban record had an effect")
store.update(ban.key(id), function()
	return { active = true, untilAt = 0 }
end)
callbacks.ban({ u = id })
assert(#fixture.kicks == 1 and fixture.kicks[1].text == ban.KICK_MESSAGE, "active ban missed")
store.update(ban.key(id), function()
	return { active = false }
end)
callbacks.ban({ u = id })
assert(#fixture.kicks == 1, "unbanned player affected")
print("PASS ordinary bans still check records and session kicks bypass the old ping listener")
