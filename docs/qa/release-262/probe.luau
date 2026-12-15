--!strict
-- Chrrxs scoped server evaluation in an isolated 0/0 mock with two fresh guests.
local ss = game:GetService("ServerStorage")
local pl = game:GetService("Players")
local rs = game:GetService("RunService")
local H = game:GetService("HttpService")
assert(
	rs:IsServer() and rs:IsStudio() and rs:IsRunning() and game.GameId == 0 and game.PlaceId == 0,
	"isolated running server required"
)
assert(workspace:GetAttribute("LiveDevData") ~= true and #pl:GetPlayers() == 2, "two local guests required")
assert(
	require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.Effects.SilentSession),
	"silent fixture required"
)
local a = assert(pl:GetPlayerByUserId(-2), "guest A unavailable")
local b = assert(pl:GetPlayerByUserId(-1), "guest B unavailable")
local S = game:GetService("ServerScriptService").Server
local D = require(S.Data.PlayerData) :: any
local P = require(S.Systems.Pets) :: any
local J = require(S.Data.TradeJournal) :: any
local AA = require(S.Data.AdminActions) :: any
local M = require(S.Data.Migrate) :: any
local Pv = require(S.Data.PetProvenance) :: any
local Reg = require(S.Data.PetReg) :: any
local Port = require(S.Data.StorePort) :: any
local SU = require(S.Systems.Suspicion) :: any
local EG = require(S.Systems.EconomyGuard) :: any
local T = require(S.Systems.Trade) :: any
local Syn = require(S.Systems.Sync) :: any
local QA = ss.QA
local copy = D.deepCopy
assert(D.USE_MOCK and SU.mode() == "memory" and not SU.enforcing(), "memory-only QA required")
local function signals(p: Player)
	local s = SU.snapshot(p)
	return {
		score = s.score,
		dupe = s.counts["pet.dupe"] or 0,
		anomaly = s.counts["trade.anomaly"] or 0,
		econ = s.counts["econ.pets"] or 0,
		cases = #s.cases,
	}
end
for _, p in { a, b } do
	local d = D.get(p)
	assert(
		d
			and d.version == 7
			and not next(d.pets)
			and not next(d.album)
			and not T.isBusy(p)
			and d.coins == 0
			and not d.sec.tradeBlock,
		"fresh v7 guests required"
	)
	assert(QA:Invoke("state", p.UserId).loaded, "mock profile unavailable")
end
local report: any = { inputs = {}, hops = {}, origins = {}, conflicts = {}, before = { signals(a), signals(b) } }
local function test()
	local profile = D.get(a)
	D.markQA(a)
	local function guid()
		return H:GenerateGUID(false)
	end
	local function grant(src: string, zone: string)
		local pet =
			assert(P.grant(a, { sp = "birch_fawn", va = "normal", sz = 1, sk = 4 }, src, zone), "origin grant rejected")
		return pet
	end
	local records =
		{ grant("thaw", "birch"), grant("core", "hub"), grant("comet", "birch"), grant("great", "heartwood") }
	local parents = {}
	for _ = 1, 3 do
		table.insert(parents, grant("thaw", "birch").id)
	end
	local evolved, why, pet = P.evolve(a, parents)
	assert(evolved, tostring(why))
	table.insert(records, pet)
	for i, key in parents do
		assert(profile.pets[key] == nil and Pv.expand(pet.pv.p[i]) == key, "parent retained or incorrect")
	end
	report.inputs = parents
	local audit = guid()
	report.audit = audit
	local profiles: any = { [-2] = copy(profile), [-1] = copy(D.get(b)) }
	local admin = AA.apply(
		profiles[-2],
		{ k = "petAdd", sp = "birch_fawn", va = "normal", sz = 1, sk = 5 },
		{ now = os.time(), newId = guid, auditId = audit, reason = "Local QA origin" }
	)
	assert(admin.ok and #admin.added == 1 and admin.added[1].pv.a == audit, "admin grant mismatch")
	table.insert(records, admin.added[1])
	local origins = { "thaw", "core", "comet", "great", "evolve", "admin" }
	local allowed = { o = true, s = true, z = true, t = true, h = true, tr = true, p = true, a = true }
	local function check(r: any, src: string, n: number)
		local pv = r.pv
		assert(
			pv and pv.o == src and pv.h == n and Pv.valid(pv) and Pv.public(r).pv == nil,
			"invalid or exposed provenance"
		)
		assert(
			pv.t == report.origins[src].initial.t
				and pv.s == report.origins[src].initial.s
				and pv.z == report.origins[src].initial.z,
			"origin mutated"
		)
		for k in pv do
			assert((allowed :: any)[k], "unexpected field " .. tostring(k))
		end
		if src == "evolve" then
			for i, key in parents do
				assert(Pv.expand(pv.p[i]) == key, "evolution parent mismatch")
			end
		end
		if src == "admin" then
			assert(pv.a == audit, "audit changed")
		end
		local bytes = #H:JSONEncode(pv)
		table.insert(report.origins[src].bytes, bytes)
		assert(bytes <= 320, src .. " over cap " .. bytes)
	end
	local ids = {}
	for i, rec in records do
		local src = origins[i]
		table.insert(ids, rec.id)
		report.origins[src] = { uid = rec.id, initial = copy(rec.pv), bytes = {} }
		assert(rec.at == rec.pv.t, "acquisition time mismatch")
		check(rec, src, 0)
	end
	local legacy = copy(records[1])
	legacy.pv = nil
	local form: any = { version = 6, pets = { [legacy.id] = legacy } }
	M.run(form)
	local first = legacy.pv
	M.run(form)
	assert(
		form.version == 7 and first == legacy.pv and first.o == "legacy" and first.t == legacy.at,
		"migration changed twice"
	)
	report.legacy = { pv = first, bytes = #H:JSONEncode(first), unchanged = true }
	local entries = Port.memory("qa-ledger")
	local saves = Port.memory("qa-snapshots")
	local reg = Port.memory("qa-pet-reg")
	local function read(k: string)
		local ok, v = entries.get(J.key(k))
		assert(ok, "ledger read failed")
		return v
	end
	local function save(user: number)
		assert(
			saves.update(tostring(user), function()
				return profiles[user]
			end),
			"snapshot write failed"
		)
	end
	local function offer(job: any, _row: any, reason: string)
		table.insert(report.conflicts, { job.uid, reason })
	end
	local enqueue = Reg.queue(reg, offer, function(dt: number, fn: () -> ())
		assert(dt == 0, "unexpected registry retry")
		fn()
	end, read)
	local env: any = {
		profile = function(id: number)
			return profiles[id]
		end,
		savePending = function(users: { number }, id: string)
			local saved: any = {}
			for _, u in users do
				save(u)
				local ok, x = saves.get(tostring(u))
				saved[u] = ok and x.pendingTrade == id
			end
			return saved
		end,
		decide = function(id: string, proposed: any)
			assert(
				entries.update(J.key(id), function(old: any)
					return old or proposed
				end),
				"ledger update failed"
			)
			local final = read(id)
			return final.state, final
		end,
		save = save,
		discover = P.discover,
		step = function() end,
		now = os.time,
		cap = 500,
		budgetOk = function()
			return true
		end,
		duplicate = function()
			error("unexpected uid conflict")
		end,
	}
	local keys = { guid(), guid(), guid() }
	table.insert(keys, keys[3] .. "-R1")
	for _ = 1, 3 do
		table.insert(keys, guid())
	end
	for i, key in keys do
		local giver = if i % 2 == 1 then -2 else -1
		local receiver = if giver == -2 then -1 else -2
		env.meta = function()
			return if i == 4 then { revert = keys[3], reason = "QA reversal" } else {}
		end
		local result = J.commit(
			env,
			key,
			{ { userId = giver, name = "giver", give = ids }, { userId = receiver, name = "receiver", give = {} } }
		)
		assert(result.result == "done", tostring(result.reason))
		local incoming = result.applied[receiver]
		assert(
			#incoming.added == 6 and #result.applied[giver].removed == 6 and #result.applied[giver].missing == 0,
			"transfer mismatch"
		)
		assert(not J.apply(profiles[receiver], result.ledger, receiver, P.discover), "duplicate application")
		assert(profiles[giver].pendingTrade == "" and profiles[receiver].pendingTrade == "", "pending trade retained")
		if i == 4 then
			assert(result.ledger.m.revert == keys[3], "missing reversal metadata")
		end
		table.insert(
			report.hops,
			{ id = key, from = giver, to = receiver, at = result.ledger.at, reverse = result.ledger.m.revert }
		)
		for j, uid in ids do
			local src = origins[j]
			local rec = assert(profiles[receiver].pets[uid], "pet missing")
			assert(not profiles[giver].pets[uid], "uid retained by giver")
			check(rec, src, i)
			local list = rec.pv.tr
			assert(#list == math.min(i, 6), "window length mismatch")
			for k, v in list do
				assert(Pv.expand(v) == keys[i - #list + k], "wrong hop order")
			end
			local job = assert(Reg.job(rec, key, result.ledger.at, "trade", giver), "invalid registry job")
			enqueue(job)
			local ok, row = reg.get(job.key)
			assert(ok and row.h == i and row.tr == key, "registry state stale")
			if i == 4 or i == 7 then
				local route = Reg.chain(uid, key, read, 12)
				assert(not route.issue and #route.hops == i and route.origin.o == src, "broken audit chain")
				for k, h in route.hops do
					local orig = report.hops[i - k + 1]
					assert(
						h.id == orig.id and h.at == orig.at and h.from == orig.from and h.to == orig.to,
						"ledger route mismatch"
					)
				end
				report.origins[src][if i == 4 then "reversed" else "rolled"] = copy(rec.pv)
			end
		end
	end
	assert(#report.conflicts == 0, "unexpected registry conflict")
	task.wait(0.45)
	report.after = { signals(a), signals(b) }
	return true
end
local passed, why = xpcall(test, debug.traceback)
report.passed = passed
if not passed then
	report.error = tostring(why)
end
-- Only A received test pets. Remove them through the normal hooks, then restore the fresh mock.
for id in table.clone(D.get(a).pets) do
	P.remove(a, id)
end
task.wait(0.25)
assert(QA:Invoke("reset", a.UserId), "mock reset failed")
EG.join(a, D.get(a), os.time())
Syn.petsFull(a)
Syn.markDirty(a)
task.wait(0.5)
report.cleaned = not next(D.get(a).pets)
	and not next(D.get(a).album)
	and not next(D.get(b).pets)
	and not next(D.get(b).album)
report.final = { signals(a), signals(b) }
return H:JSONEncode(report)
