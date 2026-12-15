--!strict
-- Run in a separate Lune process from the repo root. Real server modules, local ports.
local env = require("../../../tools/sim/lune_env")
require("../../../tools/sim/world_env").install(env)
local roblox = require("@lune/roblox")
local V, CF = roblox.Vector3, roblox.CFrame
local g = env.globals
local server = env.services.ServerScriptService.Server
local sys, shared = server.Systems, env.services.ReplicatedStorage.Shared
local players, ws = env.services.Players, env.services.Workspace
local now, epoch = 0, 1800000000
local function noop() end
local function yes()
	return true
end
local function clock()
	return now
end
local function serverTime()
	return epoch + now
end
g.os = {
	clock = clock,
	time = function()
		return math.floor(serverTime())
	end,
	date = os.date,
}
g.warn = error
g.OverlapParams = {
	new = function()
		return {}
	end,
}
rawset(ws, "GetServerTimeNow", serverTime)
local blocked = false
rawset(ws, "GetPartBoundsInBox", function()
	return if blocked then { true } else {}
end)
-- Lune's default fake GUID varies only in its last digits. Ice uses the first thirteen.
local guid, seed = 0, 418
env.services.HttpService.GenerateGUID = function()
	guid += 1
	return string.format("%08x-0000-4000-8000-000000000000", guid)
end
g.Random = {
	new = function(n)
		seed += 1
		return env.Random.new(n or seed)
	end,
}
local timers, pending = {}, {}
local function resume(thread)
	local ok, waitFor = coroutine.resume(thread)
	assert(ok, tostring(waitFor))
	return waitFor
end
g.task = {
	spawn = function(fn, ...)
		local args = table.pack(...)
		local thread = coroutine.create(function()
			fn(table.unpack(args, 1, args.n))
		end)
		local interval = resume(thread)
		if interval then
			table.insert(timers, { thread = thread, interval = interval })
		end
	end,
	wait = coroutine.yield,
	delay = function(s, fn, ...)
		local args = table.pack(...)
		table.insert(pending, {
			at = now + s,
			invoke = function()
				fn(table.unpack(args, 1, args.n))
			end,
		})
	end,
	defer = function(fn)
		g.task.delay(0, fn)
	end,
}
local function tick(timer)
	assert(resume(timer.thread) == timer.interval, "timer changed interval")
end
local function advance(t)
	assert(t >= now, "clock moved backwards")
	now = t
	while true do
		local i = 1
		for j = 2, #pending do
			if pending[j].at < pending[i].at then
				i = j
			end
		end
		if not pending[i] or pending[i].at > now then
			break
		end
		table.remove(pending, i).invoke()
	end
end
local roster, profiles, messages, credits, analytics = {}, {}, {}, {}, {}
local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, v in value do
		out[key] = copy(v)
	end
	return out
end
local template = env.require(server.Data.Template)
local function join(id, zones, inner)
	local p = { UserId = id, DisplayName = "User" .. id, Parent = players }
	profiles[p] = copy(template)
	profiles[p].zones = zones
	profiles[p].areas = if inner then { inner = epoch } else {}
	table.insert(roster, p)
	return p
end
local function leave(p)
	table.remove(roster, assert(table.find(roster, p), "player already left"))
	p.Parent = nil
	players.PlayerRemoving:Fire(p)
	profiles[p] = nil
end
players.GetPlayers = function()
	return table.clone(roster)
end
players.GetPlayerByUserId = function(_, id)
	for _, p in roster do
		if p.UserId == id then
			return p
		end
	end
	return nil
end
local function event(channel)
	return {
		FireClient = function(_, p, kind, payload)
			assert(table.find(roster, p), "sent to absent player")
			table.insert(messages, { p = p, channel = channel, kind = kind, payload = payload })
		end,
	}
end
local function expectMessage(channel, kind, list)
	local payload
	for _, p in list do
		local msg = table.remove(messages, 1)
		assert(
			msg and msg.channel == channel and msg.kind == kind and msg.p == p,
			"unexpected send for " .. kind .. " to " .. p.DisplayName
		)
		payload = msg.payload
	end
	assert(#messages == 0, "unexpected extra send")
	return payload
end
local overrides = {
	[shared.Net] = { event = event },
	[server.Data.PlayerData] = {
		get = function(p)
			return profiles[p]
		end,
	},
	[server.Analytics] = {
		custom = function(p, name, value, fields)
			table.insert(analytics, { p = p, name = name, value = value, fields = fields })
		end,
		funnel = noop,
		economy = noop,
	},
	[server.Net.Guard] = { on = noop, onReject = noop },
	[sys.QA] = { register = noop },
	[sys.KillSwitch] = { withholds = noop },
	[sys.Journal] = {
		coins = function(p, flow, amount, kind, sku, balance, ref)
			table.insert(
				credits,
				{ p = p, flow = flow, amount = amount, kind = kind, sku = sku, balance = balance, ref = ref }
			)
		end,
	},
	[sys.Perks] = {
		get = function()
			return {}
		end,
		hasAbility = noop,
	},
	[sys.Heat] = {
		of = function()
			return 1e9
		end,
	},
	[sys.Power] = {
		allowed = yes,
		get = function()
			return "normal"
		end,
	},
	[sys.Titles] = { check = noop },
	[sys.Exhibit] = { autoFill = noop, refresh = noop },
	[sys.BeamRelay] = {},
	[sys.Sync] = { addProvider = noop, markDirty = noop, petAdded = noop },
	[sys.Movement] = { onReturned = noop },
	[sys.Vents] = {
		loadVents = noop,
		placed = noop,
		flags = function(flags)
			return flags
		end,
	},
	[sys.Weather] = {
		effects = function()
			return { thawSpeed = 1, catchCoins = 1 }
		end,
		current = function()
			return "clear"
		end,
		onChanged = noop,
	},
}
g.require = function(node)
	return overrides[node] or env.require(node)
end
local world = g.Instance.new("Folder", ws)
world.Name = "World"
local biomes = env.require(shared.Config.Biomes)
local spawnLogic = env.require(shared.Logic.IceSpawnLogic)
for index, b in biomes.list do
	local origin = V.new(index * 800, 0, 0)
	local field = g.Instance.new("Folder", world)
	local attrs = spawnLogic.toAttributes({
		biome = b.id,
		origin = origin,
		halfX = 250,
		halfZ = 250,
		path = { origin - V.new(0, 0, 250), origin + V.new(0, 0, 250) },
		pathWidth = 6,
		landmark = origin,
		landmarkRadius = 8,
	})
	for k, v in attrs do
		field:SetAttribute(k, v)
	end
	field:AddTag("IceField")
end
local rewards = env.require(sys.Rewards)
local pets = env.require(sys.Pets)
local releasedPrizes = {}
rewards.registerMode("test", function(prize)
	table.insert(releasedPrizes, prize)
	return rewards.setState(prize, "running"), nil, { granted = false }
end)
local ice = env.require(sys.Ice)
local comets = env.require(sys.Comets)
local great = env.require(sys.GreatIce)
local rare = env.require(sys.RareFind)
local rarities = env.require(shared.Config.Rarities)
local function flushFind(prize)
	advance(now)
	if rarities.get(prize.roll.rarity).tier >= rarities.get("mythic").tier then
		assert(expectMessage("WorldFx", "rareFind", roster).id == prize.id, "wrong deferred find")
	end
	assert(#messages == 0, "unexpected event after grant")
end
ice.start()
comets.start()
great.start()
rare.start()
local cometTimer, greatTimer = timers[2], timers[3]
assert(cometTimer.interval == 1 and greatTimer.interval == 1, "expected one-second polls")
assert(#timers == 4, "unexpected timer count")

local function step(t)
	advance(t)
	tick(cometTimer)
end
local function checkComet(state, list)
	local packet = expectMessage("WorldFx", "comet", list)
	local log = comets.sent()
	local last = log[#log]
	assert(last.state == state and packet.state == state and #last.sentTo == #list, "wrong comet state or count")
	for i, p in list do
		assert(last.sentTo[i] == p.UserId, "wrong logged recipient")
	end
	return packet
end
local function oneBlock()
	local block
	for _, b in ice.all() do
		if b.kind == "comet" then
			assert(not block, "duplicate comet")
			block = b
		end
	end
	return block
end
local function position(p, pos)
	if p.Character then
		p.Character:Destroy()
	end
	local character = g.Instance.new("Model", world)
	local root = g.Instance.new("Part", character)
	root.Name = "HumanoidRootPart"
	root.CFrame = CF.new(pos)
	root.AssemblyLinearVelocity = V.zero
	p.Character = character
end
local function stand(p, block)
	local face = env.require(shared.Logic.FocusFrame).face(block.part.CFrame, block.part.Size, 1)
	position(p, face.centre + face.n * 4)
end
local function begin(p, block, reason)
	local ok, why = ice.handlers.begin(p, block.id, 1, 1)
	assert(
		ok == (reason == nil) and why == reason,
		"TraceBegin expected " .. tostring(reason) .. " got " .. tostring(why)
	)
	if ok then
		expectMessage("Notify", "traceSync", { p })
		assert(block.reservedBy == p and block.part:GetAttribute("ReservedBy") == p.UserId, "reservation missing")
	end
end
-- First periodic opportunity on an empty server, then every candidate overlaps scenery.
step(360)
assert(not comets.current() and #comets.sent() == 0, "started on empty server")
local first = join(101, { birch = true })
local allZones = {}
for _, b in biomes.list do
	allZones[b.id] = true
end
local veteran = join(102, table.clone(allZones), true)
local scar = join(103, table.clone(allZones))
local zoneLogic = env.require(shared.Logic.ZoneLogic)
for person, id in { [first] = "birch", [veteran] = "amber", [scar] = "sanctum" } do
	position(person, biomes.byId[id].origin)
	assert(zoneLogic.areaAt(person.Character:FindFirstChild("HumanoidRootPart").Position) == id, "wrong starting zone")
end
step(379)
assert(not comets.current(), "early retry on join")
blocked = true
step(380)
assert(not comets.current() and #messages == 0, "spawn despite obstructed field")
blocked = false
step(399)
assert(not comets.current(), "early obstruction retry")
step(400)
local zone = comets.current().zone
local audience = if zone == "birch" then roster else { veteran, scar }
assert(profiles[veteran].zones[zone], "invalid natural zone")
local fall = checkComet("falling", audience)
assert(fall.zone == zone and fall.at == serverTime() + 2.6, "incorrect timing or zone")
assert(not oneBlock() and not comets.land("amber"), "spawn or second fall before impact")
step(402.59)
assert(not oneBlock() and #messages == 0, "early impact")
advance(402.6)
local natural = oneBlock()
assert(natural and natural.biome == zone and natural.cometLandedAt == now, "wrong impact time or place")
checkComet("landed", audience)
assert(not comets.land("amber"), "overlapping comets")
step(582.59)
assert(oneBlock() == natural, "early fade")
step(582.61)
assert(not oneBlock() and not comets.current(), "missed fade")
checkComet("faded", audience)
step(582.62)
assert(#messages == 0, "duplicate fade")
print("PASS natural " .. zone .. ", two 20s retries, 2.6s fall, 180s fade, single spawn and notification")
-- Unlock while falling, late join, real first-trace arbitration at the fade boundary.
local hold = assert(comets.land("amber"))
checkComet("falling", { veteran, scar })
profiles[first].zones.amber = true
local late = join(104, { birch = true })
advance(now + 2.6)
local b = oneBlock()
assert(b and b.roll.sp == hold.roll.sp, "prize changed before impact")
checkComet("landed", { first, veteran, scar })
stand(first, b)
stand(veteran, b)
stand(late, b)
begin(late, b, "locked zone")
advance(b.cometLandedAt + 179.9)
begin(first, b, nil)
begin(veteran, b, "reserved")
step(b.cometLandedAt + 180.1)
assert(oneBlock() == b and comets.current().reserved, "reservation expired at fade")
leave(first)
assert(not b.reservedBy, "leaver kept reservation")
begin(veteran, b, "stale")
step(now + 1)
checkComet("faded", { veteran, scar })
assert(not oneBlock(), "stale comet survived")
print("PASS mid-fall unlock, locked/first/second trace, reservation through fade, leave and stale retry")
-- Lost scheduler wake-up. The backup step must spawn once and a late callback must do nothing.
local old = now
assert(comets.land("amber", { starfall = true }))
checkComet("falling", { veteran, scar })
now = old + 3.61
tick(cometTimer)
checkComet("landed", { veteran, scar })
local claimed = oneBlock()
advance(now)
assert(
	oneBlock() == claimed and #messages == 0 and claimed.roll.va == "starfall",
	"late impact duplicated or changed the block"
)
stand(veteran, claimed)
begin(veteran, claimed, nil)
local ok, why, prize = ice.crack(veteran, claimed, nil, "test")
assert(ok and prize.src == "comet" and prize.biome == "amber", why)
assert(not ice.crack(veteran, claimed, nil, "test"), "double crack")
assert(rewards.grant(prize), "grant failed")
assert(not rewards.grant(prize), "duplicate grant")
assert(
	#credits == 1 and credits[1].kind == "Comet" and credits[1].ref == prize.id and credits[1].amount > 0,
	"incorrect wallet source"
)
assert(pets.count(profiles[veteran]) == 1, "incorrect pet count")
flushFind(prize)
local record = analytics[#analytics]
assert(
	profiles[veteran].stats.comets == 1 and record.p == veteran and record.name == "CometClaimed",
	"missing stat or claim event"
)
assert(
	record.fields[1] == "amber" and record.fields[2] == prize.roll.rarity and record.fields[3] == "starfall",
	"wrong claim analytics"
)
step(now + 1)
assert(checkComet("claimed", { veteran, scar }).name == veteran.DisplayName, "wrong winner")
assert(not comets.current(), "claim did not close cycle")
step(now + 3)
assert(not oneBlock() and #messages == 0, "claimed block or send left behind")
print("PASS fallback impact, late callback, single crack, CometClaimed fields, gated claim and cleanup")
local previousEnd = now - 3
for i = 1, 8 do
	step(previousEnd + 239)
	assert(not comets.current() and #messages == 0, "early reschedule")
	while not comets.current() and now < previousEnd + 360 do
		step(now + 1)
	end
	local live = comets.current()
	assert(live and live.falling and now - previousEnd >= 240 and now - previousEnd <= 360, "outside timer range")
	local open = if live.zone == "birch" then roster else { veteran, scar }
	assert(profiles[scar].zones[live.zone], "zone was not open")
	checkComet("falling", open)
	advance(now + 2.6)
	checkComet("landed", open)
	local current = assert(oneBlock(), "missing natural block")
	if i == 1 then
		ice.remove(current)
		step(now + 1)
		assert(#messages == 0, "external removal sent a toast")
	else
		step(now + 180.01)
		checkComet("faded", open)
	end
	assert(not oneBlock() and not comets.current(), "cycle did not end")
	previousEnd = now
end
assert(#comets.sent() == 10, "unbounded history")
print("PASS eight periodic cycles within 240..360s after claim, removal or fade, bounded history")
-- Rev 158 owner amendment in GAME_SPEC sections 8 and 11: finds are global, chases are local.
local function mythic(id, zoneId, src)
	return { id = id, biome = zoneId, src = src, owner = veteran, roll = { sp = "test", rarity = "mythic", sk = "S+" } }
end
local sample = mythic("a", "amber", "thaw")
local runner = g.Instance.new("Part")
assert(rare.chase(sample, runner) and runner:GetAttribute("RareChase"), "missing runner tag")
assert(rare.chase(sample, runner), "re-thaw lost chase status")
local chase = expectMessage("WorldFx", "rareChase", { veteran, scar })
assert(chase.id == sample.id and not chase.sk, "wrong chase or leaked grade")
assert(rare.found(sample) and not rare.found(sample) and #messages == 0, "find not deferred once")
advance(now)
local found = expectMessage("WorldFx", "rareFind", roster)
assert(found.id == sample.id and not found.sk, "wrong find or leaked grade")
profiles[late].zones.amber = true
assert(rare.chase(mythic("b", "amber", "thaw"), runner), "unlocked chase missing")
expectMessage("WorldFx", "rareChase", roster)
assert(rare.chase(mythic("c", "sanctum", "great"), runner), "Great Ice chase missing")
expectMessage("WorldFx", "rareChase", { veteran })
print("PASS Mythic chase suppression, dedupe and unlock, deferred global Mythic find, Heartwood-only chase")
local function greatStep(t)
	advance(t)
	tick(greatTimer)
	advance(t)
end
local function view(list)
	return expectMessage("WorldFx", "greatIceView", list)
end
local start = now
great.announce()
great.announce()
expectMessage("Notify", "greatIceSoon", { veteran })
advance(now)
local soon = assert(view({ veteran }).soon, "missing rise timestamp")
assert(soon == serverTime() + 45, "incorrect lead time")
profiles[scar].areas.inner = epoch
greatStep(start + 1)
assert(view({ scar }).soon == soon, "unlock snapshot differs")
greatStep(start + 2)
assert(#messages == 0, "resent unchanged view")
leave(scar)
scar = join(103, table.clone(allZones), true)
greatStep(start + 3)
assert(view({ scar }).soon == soon, "rejoin snapshot differs")
greatStep(start + 44)
assert(not great.live() and #messages == 0, "rose early")
greatStep(start + 45)
local liveView = view({ veteran, scar })
assert(liveView.live and liveView.phase == 1 and liveView.progress == 0 and not liveView.soon, "wrong rise view")
local eventBlock = great.live()
assert(eventBlock and eventBlock.kind == "great", "missing live Great Ice")
profiles[late].zones = table.clone(allZones)
greatStep(start + 46)
assert(#messages == 0, "Scar alone received Heartwood view")
profiles[late].areas.inner = epoch
greatStep(start + 47)
assert(view({ late }).live, "late unlock missed live block")
greatStep(start + 224)
assert(great.live() == eventBlock and #messages == 0, "sank early or repeated view")
greatStep(start + 225)
assert(not great.live() and great.lastEnd().outcome == "sunk", "missed sink")
assert(next(view(roster)) == nil, "stale tree view")
assert(not ice.get(eventBlock.id), "sunk block still present")
for k in ws:GetAttributes() do
	assert(not string.match(k, "^GreatIce"), "public Great Ice attribute")
end
print("PASS Great Ice single toast, within-one-tick unlock, rejoin, 45s rise, live unlock, 180s sink")

-- Two additional acceptance assertions. Collect both failures before returning a nonzero exit.
local failures = {}
local function check(condition, description)
	if not condition then
		table.insert(failures, description)
	end
	print((if condition then "PASS " else "FAIL ") .. description)
end
local gate = env.require(shared.Logic.EventGate)
local heart = profiles[veteran]
assert(
	gate.sees(heart, nil, "inner") and gate.sees(heart, "sanctum", "inner") and not gate.sees(heart, "atlantis"),
	"gate controls failed"
)
local sees = gate.sees(heart, "atlantis", "inner")
local recipients = gate.recipients({ { player = veteran, view = heart } }, "atlantis", "inner")
print("Unknown zone with inner", sees, #recipients)
check(not sees and #recipients == 0, "EVT-01-AC1 rejects an unknown zone even when the area is inner")

-- Real client callback with a local WorldFx signal and a recording toast sink.
local hud, settings, fx = {}, {}, {}
local toasts, onClient = {}, nil
overrides[hud] = {
	toast = function(text)
		table.insert(toasts, text)
	end,
}
overrides[settings] = {}
overrides[fx] = {}
local clientNet = {
	event = function(channel)
		assert(channel == "WorldFx", "unexpected channel")
		return { OnClientEvent = {
			Connect = function(_, fn)
				onClient = fn
			end,
		} }
	end,
}
local network = overrides[shared.Net]
overrides[shared.Net] = clientNet
local controller = env.require({
	_file = "src/client/Controllers/CometController.luau",
	Parent = { HudController = hud, SettingsController = settings, Parent = { Effects = { CometFall = fx } } },
})
controller.init()
overrides[shared.Net] = network
local function crackAndSend(disconnect)
	local b2 = assert(comets.land("amber", { instant = true }))
	checkComet("landed", roster)
	stand(veteran, b2)
	begin(veteran, b2, nil)
	assert(ice.crack(veteran, b2, nil, "test"))
	if disconnect then
		leave(veteran)
	end
	step(now + 1)
	local packet = checkComet("claimed", roster)
	table.clear(toasts)
	onClient("comet", packet)
	print("Claim disconnect=" .. tostring(disconnect) .. " name='" .. tostring(packet.name) .. "' toasts=" .. #toasts)
	step(now + 2)
	assert(#messages == 0, "extra claim message")
	return #toasts == 1 and packet.name == veteran.DisplayName
end
assert(crackAndSend(false), "normal claim toast missing")
check(
	crackAndSend(true),
	"SOC-02 eligible observer receives a claim toast if the winner disconnects before the next tick"
)
-- The winner comes back in a new session. Old release-mode prizes must not settle.
local returned = join(veteran.UserId, { birch = true })
assert(#releasedPrizes == 3, "unexpected pending prize count")
for i = 2, 3 do
	local oldPrize = releasedPrizes[i]
	assert(
		oldPrize.state == "discarded" and not rewards.get(oldPrize.id) and not rewards.grant(oldPrize),
		"old session settled"
	)
end
assert(#credits == 1, "credit carried over from a disconnected session")
local audience2 = { late, scar }
local retry = assert(comets.land("amber", { instant = true }))
checkComet("landed", audience2)
stand(returned, retry)
begin(returned, retry, "locked zone")
profiles[returned].zones.amber = true
begin(returned, retry, nil)
local profile = profiles[returned]
local startingCoins = profile.coins
local cap = env.require(shared.Config.Economy).COLLECTION_CAP
for i = 1, cap do
	profile.pets["slot" .. i] = { id = "slot" .. i }
end
local countBefore = #credits
local function noClaim()
	step(now + 1)
	assert(
		#messages == 0 and oneBlock() == retry and comets.current().id == retry.id,
		"premature claim or missing retry"
	)
	assert(profile.coins == startingCoins and #credits == countBefore and profile.stats.comets == 0, "premature grant")
	assert(not retry.cometClaimName and retry.reservedBy == returned, "premature name or lost reservation")
end
local full, fullReason = ice.crack(returned, retry, nil, "instant")
assert(not full and fullReason == "Collection full" and not retry.cracked, "full inventory consumed comet")
noClaim()
profile.pets.slot1 = nil
assert(pets.hasRoom(returned), "free slot unavailable")
local refused
rewards.registerMode("pause", function(item)
	refused = item
	coroutine.yield("pending")
	return false, "simulated refusal", nil
end)
local attempt = coroutine.create(function()
	local released, whyNot = ice.crack(returned, retry, nil, "pause")
	assert(not released and whyNot == "simulated refusal", "expected release refusal")
end)
assert(resume(attempt) == "pending" and retry.cracked and rewards.get(refused.id) == refused, "release did not suspend")
noClaim()
assert(not comets.land("birch"), "second comet while waiting")
assert(not ice.crack(returned, retry, nil, "instant"), "double crack in flight")
-- A separate event must still reach its own recipients while the release is pending.
assert(rare.chase(mythic("parallel", "sanctum", "great"), runner), "missing concurrent chase")
expectMessage("WorldFx", "rareChase", audience2)
resume(attempt)
assert(coroutine.status(attempt) == "dead" and not retry.cracked, "refusal did not roll back")
assert(
	not rewards.get(refused.id) and refused.state == "discarded" and not rewards.grant(refused),
	"refused prize still live"
)
noClaim()
begin(returned, retry, nil)
local paid, reasonPaid, prizePaid = ice.crack(returned, retry, nil, "instant")
assert(paid and prizePaid.state == "granted", reasonPaid)
expectMessage("BlockCracked", retry.id, { returned })
flushFind(prizePaid)
assert(not rewards.grant(prizePaid) and not ice.crack(returned, retry, nil, "instant"), "retry granted twice")
local credit = credits[#credits]
assert(
	#credits == countBefore + 1 and credit.kind == "Comet" and credit.ref == prizePaid.id and credit.amount > 0,
	"payment count or source"
)
assert(
	profile.coins == startingCoins + credit.amount and profile.stats.comets == 1 and pets.count(profile) == cap,
	"wrong grant totals"
)
step(now + 1)
local function toastFor(p)
	local packet = checkComet("claimed", roster)
	table.clear(toasts)
	onClient("comet", packet)
	assert(packet.name == p.DisplayName and #toasts == 1, "wrong or duplicate claim")
end
toastFor(returned)
step(now + 2)
assert(not oneBlock() and #messages == 0, "retry did not clean up")
print(
	"PASS full inventory, suspended then refused release with concurrent chase, retry paid one pet and one Comet credit"
)
-- A different winner claims the next comet. Re-enter with the old ID before and after that crack.
local nextBlock = assert(comets.land("birch", { instant = true }))
checkComet("landed", roster)
assert(nextBlock.id ~= retry.id and not nextBlock.cometClaimName, "reused comet state")
begin(returned, retry, "stale")
stand(late, nextBlock)
begin(late, nextBlock, nil)
begin(returned, nextBlock, "reserved")
local paidNext, reasonNext, secondPrize = ice.crack(late, nextBlock, nil, "instant")
assert(paidNext and secondPrize.state == "granted", reasonNext)
expectMessage("BlockCracked", nextBlock.id, { late })
flushFind(secondPrize)
step(now + 1)
toastFor(late)
begin(returned, retry, "stale")
step(now + 2)
assert(not oneBlock() and not comets.current() and #messages == 0, "old claim replayed")
assert(#credits == countBefore + 2 and credits[#credits].p == late and profile.stats.comets == 1, "winner cross-credit")
print("PASS rejoined player, next winner, stale block rejection, no cross-credit or replay")
assert(#failures == 0, table.concat(failures, " | "))
