--!nocheck
-- Run from the game repository with Lune. No service calls or player data.
local env = require("../../../tools/sim/lune_env")
local server = env.services.ServerScriptService
local data = server.Server.Data
local Case = env.require(server.Admin.CaseKind)
local Guard = env.require(server.Server.Logic.EconomyGuardLogic)
local Score = env.require(server.Server.Logic.SuspicionLogic)
local Journal = env.require(data.JournalLogic)
local Index = env.require(data.JournalStore)
local Audit = env.require(data.AdminAudit)
local Origin = env.require(data.PetProvenance)
local Port = env.require(data.StorePort)
local Recovery = env.require(data.Recovery)
local actor = { userId = 20 }
local serial = 0
local decisions = Case.new(function()
	return 181
end, function()
	serial += 1
	return "decision-" .. serial
end)
local function fixture(signal, ref)
	local record = Score.empty()
	local reported = Score.add(record, Score.defaults(), signal, 120, 1, { ref = ref })
	assert(
		reported.case and reported.case.id == "c1" and reported.case.r == ref,
		"signal did not record expected reference"
	)
	local ch = {
		id = "dev",
		security = Port.memory("security"),
		journal = Port.memory("journal"),
		admin = Port.memory("audit"),
		trades = Port.memory("trades"),
	}
	assert(ch.security.update("S_4", function()
		return record
	end, 4))
	local args = {
		target = 4,
		caseId = "c1",
		confirm = true,
		ops = { { k = "coinsClaw", amount = 999 } },
		coinProof = {
			pn = 9,
		},
	}
	local function preview()
		return decisions.preview(actor, ch, args)
	end
	local function commit(p)
		return decisions.commit(actor, ch, p, "independent review")
	end
	local function stored()
		return ch.security.dump().S_4.cases[1]
	end
	return ch, preview, commit, stored
end
local function coins(spend)
	local agg = Journal.addCoins(nil, 61, "source", 5, "Income", "exhibit", 60)
	agg.bal = 100 -- unexplained 40 on top of the recorded 5
	if spend then
		agg = Journal.addCoins(agg, 62, "sink", spend, "Zone", "coral", 100 - spend)
	end
	local window = Journal.closeCoins(agg)
	local diff = Guard.check(window.d, Guard.window())["econ.drift"]
	assert(diff == "40", "expected positive delta")
	local ch, preview, commit, stored = fixture("econ.drift", `{window.t} {diff}`)
	assert(not preview(), "the signal alone does not prove a debit")
	assert(Index.append(ch.journal, 4, 1, { window }, "source"), "source append failed")
	return ch, preview, commit, stored, window
end
local function edit(ch, fn)
	assert(ch.journal.update(Journal.pageKey(4, Journal.slotOf(1)), function(page)
		fn(page, page.e[1].d)
		return page
	end, 4))
end
for _, spent in { 0, 90, 100 } do
	local ch, preview, commit, stored = coins(spent)
	local payload, summary = preview()
	assert(payload.ops[1].amount == 40 and #payload.ops == 1, "wrong approved amount")
	assert(summary.proposedRecovery[1].k == "coinsClaw" and payload.coinProof.pn == 1, "preview missing trusted page")
	assert(commit(payload).confirmed, "approval failed")
	assert(commit(payload).confirmed, "approval replay failed")
	assert(stored().decisionRev == 1 and not preview(), "case confirmed twice")
	local c = stored()
	c.primary = 4
	local plan, why = Recovery.preview({
		plans = ch.security,
		case = function()
			return c
		end,
		profile = function()
			return { coins = 100 - spent, pets = {} }
		end,
		newId = function()
			return "a0dd3520-b61a-4807-aafd-ddda2fd49812"
		end,
		now = function()
			return 182
		end,
	}, 4, "c1")
	assert(plan, why)
	local step = plan.steps[1]
	assert(step.view.outstanding == math.max(0, spent - 60), "incorrect uncovered amount")
	assert(step.view.after["4"].coins == math.max(0, 60 - spent), "deduction exceeded balance")
end
print("PASS actual guard, suspicion, trusted decision and plan at closing balances 100, 10, 0")
for _, pair in
	{
		{ "econ.drift", "60 -40" },
		{ "econ.drift", "60 earned" },
		{ "econ.drift", "60 0" },
		{ "econ.impossible", "60 40" },
	}
do
	local ch, preview, commit, stored = fixture(pair[1], pair[2])
	local p = preview()
	assert(p and not p.ops and not p.coinProof, "unexpected debit proposal")
	assert(
		commit(p).confirmed and not stored().ops and not Case.list(ch, { userId = 4 })[1].recoverable,
		"case marked recoverable without debit"
	)
end
assert(
	not Score.add(Score.empty(), Score.defaults(), "econ.rate", 120, 1, { ref = "60 40" }).case,
	"rate opened hard case"
)
print("PASS negative, earned counter, zero and model cap cases carry no debit, soft rate opens no case")

for _, mode in
	{
		"head outage",
		"page outage",
		"foreign head",
		"foreign page",
		"source changed",
		"window replacement",
		"duplicate",
		"rollover",
		"changed operation",
		"changed case",
	}
do
	local ch, preview, commit, stored, window = coins()
	local p = assert(preview(), "valid fixture preview failed")
	if mode == "head outage" then
		ch.journal.failNext(1)
	elseif mode == "page outage" then
		ch.journal.remove(Journal.pageKey(4, Journal.slotOf(1)))
	elseif mode == "foreign head" then
		ch.journal.update(Journal.headKey(4), function(head)
			head.u = 5
			return head
		end)
	elseif mode == "foreign page" then
		edit(ch, function(page)
			page.u = 5
		end)
	elseif mode == "source changed" then
		edit(ch, function(_, d)
			d.inn = { Milestone = 5 }
		end)
	elseif mode == "window replacement" then
		edit(ch, function(_, d)
			d.b0 = 56
			d.inn.Income = 4
		end)
	elseif mode == "duplicate" then
		assert(Index.append(ch.journal, 4, 2, { window }, "second"), "duplicate append failed")
	elseif mode == "rollover" then
		for pn = 2, Journal.SLOTS + 1 do
			assert(
				Index.append(ch.journal, 4, pn, { { k = "join", t = 120 * pn } }, "page-" .. pn),
				"journal rollover fixture failed"
			)
		end
		assert(not preview(), "evicted window must not authorize a fresh debit")
	elseif mode == "changed operation" then
		p.ops[1].amount = 41
	elseif mode == "changed case" then
		ch.security.update("S_4", function(record)
			record.cases[1].r = "60 41"
			return record
		end)
	end
	assert(not commit(p) and not stored().confirmed and not stored().ops, mode)
end
print("PASS ten interrupted or changed evidence paths including retained-ring rollover")

local function duplicate()
	local ch, preview, commit, stored = fixture("pet.dupe", "bad")
	local function trade(id, source, target)
		local card = { id = "bad", sp = "snow", pv = Origin.origin("thaw", 1) }
		local row = {
			v = 1,
			id = id,
			state = "committed",
			at = 7,
			a = { u = source, n = "A", give = { card } },
			b = {
				u = target,
				n = "B",
				give = {},
			},
		}
		assert(ch.trades.update("trade_" .. id, function()
			return row
		end))
	end
	trade("first", 1, 3)
	trade("conflict", 1, 4)
	local function attach(id, override)
		local event = {
			id = id,
			phase = "applied",
			target = 4,
			by = 0,
			ch = "dev",
			act = { k = "pet.dupe", caseId = "c1", uid = "bad", first = "first", second = "conflict" },
		}
		if override then
			override(event)
		end
		assert(Audit.append(ch.admin, event), "audit append failed")
	end
	local function listed()
		return Case.list(ch, { userId = 4 })[1]
	end
	return ch, preview, commit, stored, trade, attach, listed
end
do
	local ch, preview, commit, stored, trade, attach, listed = duplicate()
	local unproven = preview()
	assert(not unproven.ops and commit(unproven).confirmed, "unexpected operation before audit")
	assert(
		stored().decisionRev == 1 and listed().recheck and not listed().recoverable and not preview(),
		"case should await audit"
	)
	attach("staff", function(e)
		e.by = 42
	end)
	attach("wrong channel", function(e)
		e.ch = "other"
	end)
	attach("wrong case", function(e)
		e.act.caseId = "c7"
	end)
	attach("same branch", function(e)
		e.act.first = e.act.second
	end)
	assert(not preview() and listed().recheck, "foreign evidence accepted")
	attach("late")
	local p = preview()
	assert(p.revision == 1 and p.request ~= unproven.request and #p.ops == 1, "recheck request mismatch")
	assert(
		p.ops[1].k == "petRemove" and p.ops[1].trade == "conflict" and p.ops[1].uid == "bad",
		"wrong conflicting branch"
	)
	ch.admin.failNext(1)
	assert(not commit(p) and not stored().ops, "confirmation during audit outage")
	trade("first", 2, 3)
	assert(not commit(p) and not preview(), "inconsistent senders accepted")
	trade("first", 1, 3)
	ch.trades.failNext(1)
	assert(not commit(p) and not stored().ops, "confirmation during trade outage")
	local rival = preview()
	assert(commit(p).confirmed, "recheck failed")
	assert(not commit(rival) and not preview(), "stale reviewer confirmed")
	assert(commit(p).confirmed and stored().decisionRev == 2, "recheck replay changed revision")
	assert(
		#stored().ops == 1 and stored().ops[1].trade == "conflict" and not listed().recheck and listed().recoverable,
		"unexpected reviewed operation"
	)
end
do
	local _, preview, commit, stored, _, attach = duplicate()
	local unproven = preview()
	attach("before confirmation")
	assert(not commit(unproven) and not stored().confirmed, "stale evidence accepted")
	assert(
		commit(preview()).confirmed and stored().decisionRev == 1 and #stored().ops == 1,
		"fresh audit omitted from decision"
	)
end
do
	local ch, preview, commit, stored, _, attach, listed = duplicate()
	assert(commit(preview()).confirmed, "initial decision failed")
	attach("late")
	local second = preview()
	local overturn = decisions.preview(actor, ch, { target = 4, caseId = "c1", confirm = false })
	assert(commit(overturn) and stored().overturned, "overturn failed")
	assert(
		not commit(second) and not preview() and not listed().recoverable and not listed().recheck,
		"overturned case still available"
	)
end
print("PASS late system audit, recheck, missing stores, branch change, stale reviewer, replay, race and overturn")

do
	local agg = Journal.addCoins(nil, 61, "held", 0, "Income", "", 0)
	agg.bal = 9007199254740991
	local win = Journal.closeCoins(agg)
	local diff = Guard.check(win.d, Guard.window())["econ.drift"]
	local ch, preview, commit, stored = fixture("econ.drift", `{win.t} {diff}`)
	assert(Index.append(ch.journal, 4, 1, { win }, "ceiling"), "ceiling append failed")
	local p = preview()
	assert(p and p.ops[1].amount == agg.bal and commit(p).confirmed, "maximum whole delta was lost")
	local events = {}
	for i = 1, 25 do
		events[i] = { s = "econ.drift", q = i, k = 1, t = 240 + 120 * i, r = `{120 + i * 120} 10` }
	end
	for i = 1, 2 do
		assert(ch.security.update("S_4", function(old)
			local merged = Score.rebase(Score.read(old), Score.defaults(), events, "followup", 4000 + i * 60)
			return Score.forStore(merged)
		end, 4))
	end
	local record = Score.read(ch.security.dump().S_4)
	assert(#record.cases == 20 and record.cn == 26, "unexpected cap or duplicate signals")
	assert(
		stored().confirmedBy == actor.userId and stored().decisionRev == 1 and stored().ops[1].amount == agg.bal,
		"later signal replaced prior decision"
	)
	assert(not preview(), "confirmed debit was offered twice")
	print("PASS maximum exact delta, capped case list and retried later suspicion batch")
end

do
	local ch, preview, commit = coins()
	assert(commit(preview()).confirmed, "initial debit approval failed")
	ch.security.update("S_4", function(r)
		table.insert(r.cases, { id = "c2", s = "econ.drift", t = 121, r = "060 040" })
		return r
	end)
	local alias = decisions.preview(actor, ch, { target = 4, caseId = "c2", confirm = true })
	assert(not alias or not alias.ops, "noncanonical second reference created another claw")
end
for name, damage in
	{
		negativeSource = function(d)
			d.inn.Income = -5
			d.b0 = 65
		end,
		fractionalSink = function(d)
			d.out.Zone = 0.5
			d.b0 = 55.5
		end,
		fractionalBalances = function(d)
			d.b0 = 55.5
			d.bal = 100.5
		end,
		negativeBalance = function(d)
			d.b0 = -5
			d.bal = 40
		end,
		unbounded = function(d)
			d.b0 = 2 ^ 53
			d.bal = 2 ^ 53 + 44
		end,
		missingSources = function(d)
			d.inn = nil
			d.b0 = 60
		end,
		missingSinks = function(d)
			d.out = nil
		end,
		nonStringKind = function(d)
			d.inn = { [1] = 5 }
		end,
		emptyKind = function(d)
			d.inn = { [""] = 5 }
		end,
		invalidLength = function(d)
			d.w = 59
		end,
	}
do
	local ch, preview, commit, stored = coins()
	local p = assert(preview(), "missing initial approval")
	edit(ch, function(_, d)
		damage(d)
	end)
	assert(not preview() and not commit(p) and not stored().confirmed, name)
end
print("PASS noncanonical duplicate reference and ten malformed-window checks")
do
	local audit = Port.memory("privacy")
	local rec = {
		id = "pet",
		sp = "snow",
		sz = 4,
		sk = 3,
		stars = 2,
		va = "normal",
		nk = "fixture text",
		pv = Origin.origin("thaw", 1),
		fz = {
			c = "c1",
		},
	}
	local e = {
		id = "preview",
		phase = "applied",
		target = 4,
		by = 20,
		ch = "dev",
		act = { k = "petRemove", caseId = "c1", uid = "pet" },
		before = { ["4"] = { coins = 5, pets = 1, record = rec } },
		after = { ["5"] = { coins = 1, pets = 1, record = rec } },
	}
	local function check(row)
		for _, r in { row.before["4"].record, row.after["5"].record } do
			assert(
				Recovery.sameEvidence(r, { id = "pet", sp = "snow", sz = 4, sk = 3, stars = 2, va = "normal" }),
				"unexpected projected pet fields"
			)
		end
	end
	assert(Audit.append(audit, e), "fixture audit append failed")
	assert(e.before["4"].record.nk and e.after["5"].record.pv, "input records mutated")
	for _, key in { "feed", Audit.key(4) } do
		check(audit.dump()[key].e[1])
		assert(audit.update(key, function(raw)
			raw.e[1] = e
			return raw
		end))
		local ok, rows = Audit.read(audit, if key == "feed" then nil else 4)
		assert(ok and #rows == 1, "audit unavailable")
		check(rows[1])
		assert(audit.dump()[key].e[1].before["4"].record.nk == "fixture text", "legacy input was rewritten")
	end
end
print("PASS projected per-player and feed records preserve private inputs and legacy rows")

do
	local economy = env.require(env.services.ReplicatedStorage.Shared.Config.Economy)
	local price, maximum = economy.BEAM_BASE, economy.MAX_COINS
	local agg = Journal.addCoins(nil, 61, "sink", price, "Beam", "1", maximum - price)
	agg = Journal.addCoins(agg, 62, "source", price, "Income", "exhibit", maximum)
	local balanced = Journal.closeCoins(agg)
	local flags = Guard.check(balanced.d, Guard.window())
	assert(not flags["econ.drift"], "spending and refilling at the wallet cap raised a false signal")
	-- A previously recorded false signal must not authorize a debit after the fix.
	local ch, preview = fixture("econ.drift", "60 1")
	assert(Index.append(ch.journal, 4, 1, { balanced }, "balanced"), "balanced fixture append failed")
	assert(not preview(), "balanced window wrongly proposed a one-Coin debit")
	edit(ch, function(_, d)
		d.b0 -= 1
	end)
	local p = preview()
	assert(p and p.ops[1].amount == 1, "an actual one-Coin discrepancy was lost")
	print("PASS wallet ceiling, previously recorded false signal and genuine one-Coin drift")
end
