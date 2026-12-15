--!nocheck
-- Offline ANL-02 reader and reversal probe. Report failures together, including whether evidence survived.
local env = require("../../../tools/sim/lune_env")
env.game.JobId = "aaaabbbb-1223-4111-8500-000000000012"
env.game.PlaceId = 1234567890
local server = env.services.ServerScriptService
local data = server.Server.Data
local admin = server.Admin
local Witness = env.require(env.services.ServerStorage.Tests.TradeLedgerFixture)
local Trade = env.require(data.TradeJournal)
local Pv = env.require(data.PetProvenance)
local Logic = env.require(data.JournalLogic)
local Port = env.require(data.StorePort)
local Audit = env.require(data.AdminAudit)
local Registry = env.require(data.PetReg)
local equal = env.require(data.Recovery).sameEvidence
local RecoveryKind = env.require(admin.RecoveryKind)
-- Reader imports Channels for its type. Never construct a service-backed channel.
env.globals.require = function(node)
	if node == admin.Channels then
		return {}
	end
	return env.require(node)
end
local Reader = env.require(admin.Reader)

local findings = {}
local function check(ok, message)
	if not ok then
		table.insert(findings, message)
		print("FAIL", message)
	end
end
local function probe(action, failure)
	local w = Witness(nil, true)
	local ch = {
		id = "dev",
		trades = w.trades,
		journal = w.journal,
		security = Port.memory("security"),
		petReg = Port.memory("registry"),
		admin = Port.memory("audit"),
	}
	local first = w.ledger
	local target = first.b.give[1].id
	local incoming = w.profiles[w.a].pets[target]
	incoming.nk = "Sparrow" -- local nickname applied after the transaction
	local actionArgs = { k = action, trade = first.id, uid = if action == "restoreGiven" then target else nil }
	local case = { id = "c5", t = w.now + 25, confirmed = true, confirmedBy = 20, ops = { actionArgs } }
	assert(
		ch.security.update("S_" .. w.a, function()
			return { cases = { case } }
		end),
		"case"
	)
	for _, u in { w.a, w.b } do
		local indexPage = assert(Reader.trades(ch, { userId = u }))
		local partner = if u == w.a then w.b else w.a
		assert(
			indexPage.trades[1].id == first.id
				and indexPage.trades[1].w == partner
				and indexPage.trades[1].s == "committed",
			"ordinary partner"
		)
		for _, p in w.profiles[u].pets do
			local job = Registry.job(p, first.id, first.at, "trade", partner)
			assert(job and ch.petReg.update(job.key, function()
				return job.row
			end), "registry")
		end
	end
	local full = assert(Reader.ledger(ch, { id = first.id }))
	assert(full.ledger.m.job and full.ledger.a.un and full.ledger.b.un and full.names[target], "ordinary detail")
	local card = full.ledger.b.give[1]
	assert(card.ot and card.ra and card.inc and card.src and not card.nk, "ordinary card")
	local page = assert(Reader.ledger(ch, { id = first.id, uid = target }))
	local tail = assert(Reader.ledger(ch, { id = page.nextId, uid = target }))
	assert(#page.hops == 6 and #tail.hops == 1 and not tail.nextId and #tail.origin.p == 3, "chain pagination")
	local kind = RecoveryKind.new({
		newId = w.guid,
		now = function()
			return w.now + 50
		end,
		view = function(_, u)
			return { Data = Port.deepCopy(w.profiles[u]) }
		end,
		lock = function(_, u)
			return {
				u = u,
				Data = Port.deepCopy(w.profiles[u]),
				IsActive = function()
					return true
				end,
			}
		end,
		prepare = function()
			return nil
		end,
		saveWait = function(s, f)
			w.profiles[s.u] = Port.deepCopy(s.Data)
			return f(w.profiles[s.u])
		end,
		finish = function(s)
			w.profiles[s.u] = Port.deepCopy(s.Data)
			return true
		end,
	})
	local actor = { userId = 99, name = "FixtureAdmin" }
	local payload, _, why = kind.preview(actor, ch, { target = w.a, caseId = "c5" })
	assert(payload, why or "preview")
	local step = payload.plan.steps[1]
	local writes = 0
	local update = ch.journal.update
	if failure then
		ch.journal.update = function(...)
			writes += 1
			if writes == 2 + failure then
				return false
			end -- two open entries, then two final entries
			return update(...)
		end
	end
	local result, err = kind.commit(actor, ch, payload, "fixture reversal")
	if failure then
		ch.journal.update = update
		assert(result and #result.failed == 1 and result.failed[1].why == "audit pending", "failure hidden")
		local stored = w.read(step.transfer.id)
		assert(stored and stored.state == "committed" and w.profiles[w.b].pets[target], "no committed reversal")
		for i, u in { w.a, w.b } do
			local row = assert(Reader.trades(ch, { userId = u })).trades[1]
			assert(
				row.id == stored.id and row.s == (if i < failure then "committed" else "open"),
				"unexpected partial index"
			)
		end
		local previous = Port.deepCopy(w.profiles)
		local resumed, _, issue = kind.preview(actor, ch, { target = w.a, caseId = "c5" })
		assert(resumed, issue or "retry preview")
		result, err = kind.commit(actor, ch, resumed, "attempt with different retry reason")
		assert(equal(previous, w.profiles) and equal(stored, w.read(stored.id)), "retry changed final data")
		print(action, "interrupted index", failure, "replayed without repeating transfer")
	end
	assert(result and #result.done == 1 and #result.failed == 0, err or "failed")
	local ok, audit = Audit.read(ch.admin, w.a)
	assert(ok and #audit > 0 and audit[#audit].by == actor.userId, "separate admin audit")
	local rev = w.read(step.transfer.id)
	local shown = assert(Reader.ledger(ch, { id = step.transfer.id })).ledger
	check(shown.a.give[1].nk == nil, action .. ": private nickname visible in admin view")
	assert(Trade.isLedger(rev) and rev.revert == first.id and rev.state == "committed", "committed reversal")
	local rec = rev.a.give[1]
	local after = w.profiles[w.b].pets[target]
	assert(
		after and not after.nk and not w.profiles[w.a].pets[target] and Pv.expand(after.pv.tr[6]) == rev.id,
		"restored without nickname"
	)
	local chain = assert(Reader.ledger(ch, { id = rev.id, uid = target }))
	assert(chain.hops[1].to == w.b and chain.hops[2].id == first.id, "reversal chain")
	print(action, "separate audit present, partner and chain verified, reversal ledger bytes", Logic.size(rev))
	check(rec.nk == nil, action .. ": recovery ledger contains private nickname")
	check(
		rec.ot and rec.ra and rec.inc and rec.src and rev.a.un and rev.b.un,
		action .. ": missing time, rarity, income or username fields"
	)
	check(
		rev.m
			and rev.m.job == env.game.JobId
			and rev.m.place == env.game.PlaceId
			and rev.m.ch == ch.id
			and rev.m.admin == actor.userId
			and rev.m.reason == "fixture reversal"
			and rev.m.revert == first.id,
		action .. ": missing server and reversal metadata"
	)
	for _, u in { w.a, w.b } do
		local r = assert(Reader.trades(ch, { userId = u })).trades[1]
		assert(r.id == rev.id and r.w == (if u == w.a then w.b else w.a), "recovery partner")
		check(
			r.s == "committed" or r.s == "revert",
			action .. ": index remains " .. tostring(r.s) .. " for " .. tostring(u)
		)
		-- Reconstruct a stale open marker after an interrupted index finalization.
		assert(
			ch.journal.update(Logic.indexKey(u), function(old)
				assert(old.ids[#old.ids].id == rev.id, "latest marker")
				old.ids[#old.ids].s = "open"
				return old
			end),
			"seed stale marker"
		)
	end
	local before = Port.deepCopy(w.profiles)
	local again, problem = kind.commit(actor, ch, payload, "fixture reversal")
	assert(again and #again.done == 1 and #again.failed == 0, problem or "retry")
	assert(equal(before, w.profiles) and equal(w.read(rev.id), rev), "retry changed profile or immutable ledger")
	local auditOk, retriedAudit = Audit.read(ch.admin, w.a)
	assert(auditOk and #retriedAudit == 1 and #audit == 1, "duplicate audit")
	for _, u in { w.a, w.b } do
		local indexPage = assert(Reader.trades(ch, { userId = u }))
		local r = indexPage.trades[1]
		assert(
			indexPage.total == 3 and r.id == rev.id and r.w == (if u == w.a then w.b else w.a),
			"retry duplicated index"
		)
		check(r.s == "committed" or r.s == "revert", action .. ": retry left stale index for " .. tostring(u))
	end
end

for _, action in { "tradeRevert", "restoreGiven" } do
	probe(action)
	probe(action, 1)
	probe(action, 2)
end
local name = string.rep(utf8.char(0x5C71), 11)
assert(utf8.len(name) == 11, "valid input")
local w = Witness(name, true)
local label = w.ledger.a.n
print(
	"Display name bytes",
	#name,
	#label,
	"valid name after trade",
	utf8.len(label) ~= nil,
	"isLedger",
	Trade.isLedger(w.ledger)
)
check(
	utf8.len(label) ~= nil and #label <= 32 and label == name:sub(1, 30),
	"display name cut inside a UTF-8 code point"
)
local exact = string.rep(utf8.char(0x0410), 16)
assert(Witness(exact, true).ledger.a.n == exact, "valid 32-byte boundary changed")
assert(#findings == 0, tostring(#findings) .. " ANL-02 discrepancies")
