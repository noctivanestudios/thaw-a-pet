--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local Shared = game:GetService("ReplicatedStorage").Shared
local R = require(Data.Recovery) :: any
local O = require(Data.PetProvenance) :: any
local SP = (require(Shared.Config.Pets) :: any).list[1].id
local function pet(id: string, tr: string?, freeze: boolean?): any
	local r: any =
		{ id = id, sp = SP, sz = 1, sk = 4, stars = 1, va = "normal", at = 1, src = "thaw", pv = O.origin("thaw", 1) }
	if tr then
		r.pv = O.hop(r, tr)
	end
	if freeze then
		r.fz = { c = "c5", r = "pet.dupe", at = 6 }
	end
	return r
end
local function fixture(): any
	local cases: { ops: { any }, [string]: any } = {
		primary = 1,
		id = "c5",
		t = 6,
		confirmed = true,
		ops = {
			{ k = "petRemove", uid = "bad", trade = "one" },
			{ k = "petRemove", uid = "bad", trade = "other" },
			{ k = "restoreGiven", uid = "gift", trade = "one" },
			{ k = "coinsClaw", amount = 120 },
			{ k = "voucherRemove", sku = "incomeRush", amount = 1 },
			{ k = "unfreeze", uid = "ok" },
		},
	}
	local d: any = {}
	for i = 1, 6 do
		d[i] = {
			coins = 100,
			pets = {},
			album = {},
			stats = {},
			exhibit = {},
			followers = {},
			purchases = { paid = 123 },
			vouchers = { incomeRush = 2 },
			voucherStats = { admin = {}, removed = {} },
			earnedStats = { admin = {}, removed = {} },
			earnedItems = { incomeRush = 1 },
			voucherHolds = {},
			sec = { items = {} },
		}
	end
	local x = pet("bad", "one", true)
	local y = table.clone(x)
	y.pv = O.hop(y, "two")
	d[3].pets.bad = y
	d[4].pets.bad = pet("bad", "other", true)
	d[1].pets.gift = pet("gift", "one")
	d[1].pets.ok = pet("ok", nil, true)
	local function trade(id: string, a: number, b: number, card: any, returned: any?): any
		return {
			v = 1,
			id = id,
			state = "committed",
			at = 2,
			a = { n = "A", u = a, give = { card } },
			b = { n = "B", u = b, give = if returned then { returned } else {} },
		}
	end
	local l: any = {
		one = trade("one", 1, 2, pet("bad"), pet("gift")),
		two = trade("two", 2, 3, x),
		other = trade("other", 1, 4, pet("bad")),
		foreign = trade("foreign", 5, 6, pet("foreign")),
	}
	local w: any = { d = d, c = cases, l = l, reads = {}, receipts = {}, audits = {}, writes = 0 }
	w.case = function(user: number, id: string)
		return if user == 1 and id == "c5" then cases else nil
	end
	w.plans = (require(Data.StorePort) :: any).memory("recovery")
	local seq = 0
	w.newId = function()
		seq += 1
		return string.format("af34d673-6301-4ca0-8ce6-6212fd21%04d", seq)
	end
	w.now = function()
		return 100
	end
	w.profile = function(u: number)
		w.reads[u] = true
		return d[u]
	end
	w.ledger = function(id: string)
		return l[id]
	end
	w.registry = function(uid: string)
		return if uid == "bad" then { st = "trade", tr = "two" } else nil
	end
	w.receipt = function(step: any)
		return w.receipts[step.key]
	end
	w.transact = function(step: any, apply: any)
		if w.receipts[step.key] then
			return w.receipts[step.key]
		end
		local updated, result = apply(d)
		for u, new in updated do
			d[u] = new
		end
		if step.transfer then
			assert(l[step.transfer.id] == nil, "ledger repeated")
			l[step.transfer.id] = step.transfer
		end
		w.receipts[step.key] = result
		w.writes += 1
		if w.fail == w.writes then
			error("response lost")
		end
		return result
	end
	w.audit = function(key: string, _op: any, result: any)
		if w.offline then
			return false
		end
		w.audits[key] = result
		return true
	end
	return w
end
local function consoleFixture(t: any): any
	local admin = (game:GetService("ServerScriptService") :: any):FindFirstChild("Admin")
	if not admin then
		t.skip("admin place adapter in Lune")
	end
	local p = fixture()
	local port = require(Data.StorePort) :: any
	local w: any = {
		security = port.memory("security"),
		journal = port.memory("journal"),
		trades = port.memory("ledger"),
		admin = port.memory("admin"),
		staff = port.memory("staff"),
		petReg = port.memory("registry"),
		id = "dev",
		held = {},
		writes = 0,
	}
	local r = require(Data.Rbac) :: any
	local owner = next((require(Data.StaffConfig) :: any).OWNERS)
	local roster = r.change(r.empty(), owner, 99, "Admin", 1, "staff record", 0)
	roster = r.change(roster, owner, 20, "Moderator", 2, "staff record", 1)
	w.staff.update(r.KEY, function()
		return roster
	end)
	p.c.confirmedBy = 20
	w.security.update("S_1", function()
		return { cases = { p.c } }
	end)
	for id, l in p.l do
		w.trades.update("trade_" .. id, function()
			return l
		end)
	end
	w.petReg.update("R_bad", function()
		return { tr = "two", st = "trade" }
	end)
	local deps = {
		newId = p.newId,
		now = p.now,
		view = function(_ch: any, u: number)
			return { Data = port.deepCopy(p.d[u]), Session = if w.online == u then {} else nil }
		end,
		lock = function(_ch: any, u: number): (any?, string?)
			if w.busy == u then
				return nil, "busy"
			end
			assert(not w.held[u], "already held")
			w.held[u] = true
			return {
				u = u,
				Data = port.deepCopy(p.d[u]),
				IsActive = function()
					return w.held[u]
				end,
			},
				nil
		end,
		finish = function(s: any)
			w.held[s.u] = nil
			if w.drop == s.u and s.Data.pendingTrade == "" and p.d[s.u].pendingTrade ~= "" then
				w.drop = nil
				return false
			end
			p.d[s.u] = s.Data
			w.writes += 1
			return w.lose ~= w.writes
		end,
		saveWait = function(s: any, f: any)
			p.d[s.u] = port.deepCopy(s.Data)
			return f(p.d[s.u])
		end,
		prepare = function()
			return nil
		end,
	}
	local kind = (require(admin.RecoveryKind) :: any).new(deps)
	local actor = { userId = 99, name = "fixture" }
	w.preview = function(caseId: string?)
		local payload, view, why =
			kind.preview(actor, w, { target = 1, caseId = caseId or "c5", ops = { { k = "coinsClaw", amount = 1 } } })
		assert(payload, why)
		w.view = view
		return payload
	end
	w.commit = function(plan: any)
		return kind.commit(actor, w, plan, "fixture review")
	end
	w.profiles = {
		MessageAsync = function(_self: any, _key: any, msg: any)
			w.message = msg
			return true
		end,
	}
	w.d = p.d
	return w
end

-- Distinct from the duplicate-case fixture. Each step starts with one
-- owner, passes both sides through TradeJournal and updates the registry.
local function ordinaryRevert(t: any, bundle: boolean?): any
	local w = consoleFixture(t)
	local h = (require(script.Parent.OfflineLocked) :: any)(t, w)
	local trade = require(Data.TradeJournal) :: any
	local reg = require(Data.PetReg) :: any
	local migrate = require(Data.Migrate) :: any
	local port = require(Data.StorePort) :: any
	w.trades, w.petReg = port.memory("clean-ledgers"), port.memory("clean-registry")
	h.id = "8ae31215-e581-4e2c-9050-8256a05d3511"
	h.pet = "8ae31215-e581-4e2c-9050-8256a05d3512"
	for i = 1, 4 do
		local d: any = { version = 7 }
		migrate.run(d)
		w.d[i] = d
	end
	w.d[1].pets[h.pet] = pet(h.pet)
	if bundle then
		h.other = "8ae31215-e581-4e2c-9050-8256a05d3515"
		w.d[1].pets[h.other] = pet(h.other)
	end
	local function give(id: string, a: number, b: number, at: number)
		local l = {
			v = 1,
			state = "committed",
			id = id,
			at = at,
			a = { n = "giver", u = a, give = { trade.auditCard(w.d[a].pets[h.pet]) } },
			b = { n = "holder", u = b, give = {} },
		}
		if bundle and id == h.id then
			table.insert(l.a.give, trade.auditCard(w.d[a].pets[h.other]))
		end
		w.trades.update(trade.key(id), function()
			return l
		end)
		for _, u in { a, b } do
			w.d[u].pendingTrade = id
			assert(
				trade.apply(w.d[u], l, u, function()
					return false
				end),
				"seed ledger"
			)
		end
		for _, card in l.a.give do
			local job = reg.job(w.d[b].pets[card.id], id, at, "trade", a)
			w.petReg.update(job.key, function(old: any)
				local row, why = reg.transform(old, job.row)
				assert(row, why)
				return row
			end)
		end
	end
	give(h.id, 1, 2, 20)
	h.reacquire = function()
		give("8ae31215-e581-4e2c-9050-8256a05d3513", 2, 3, 30)
		give("8ae31215-e581-4e2c-9050-8256a05d3514", 3, 2, 40)
	end
	h.w = w
	return h
end

return function(t: any)
	t.test("INV-02 real item.drift evidence purges only unexplained units and refuses stale locks", function()
		local w = consoleFixture(t)
		local console = (game:GetService("ServerScriptService") :: any).Admin
		local mod = (require(console.CaseKind) :: any).new(function()
			return 10
		end, function()
			return "drift"
		end)
		local data = w.d[1]
		local items = require(Data.ItemSecurity) :: any
		local score = require(game:GetService("ServerScriptService").Server.Logic.SuspicionLogic) :: any
		local migrate = require(Data.Migrate) :: any
		local fresh: any = { version = 6 }
		migrate.run(fresh)
		migrate.sanitize(fresh)
		local v = require(Shared.Logic.VoucherLogic) :: any
		assert(v.add(fresh, "incomeRush", "paid", 2))
		fresh.vouchers.incomeRush += 1
		local changes = items.check(fresh, 10)
		local rec = score.empty()
		local event = score.add(rec, score.defaults(), "item.drift", 10, 1, { ref = "paid:incomeRush" })
		changes[1].lock.c = event.caseId
		for k, value in fresh do
			data[k] = value
		end
		w.security.update("S_1", function()
			return rec
		end)
		w.profiles.GetAsync = function()
			return { Data = data }
		end
		local actor = { userId = 20 }
		local args = {
			target = 1,
			caseId = event.caseId,
			confirm = true,
			ops = {
				{ k = "itemRestore", sku = "incomeRush", n = 10 },
			},
		}
		local get = w.profiles.GetAsync
		w.profiles.GetAsync = function()
			error("read failed")
		end
		t.expect(mod.preview(actor, w, args) == nil).toBe(true)
		w.profiles.GetAsync = get
		local p = mod.preview(actor, w, args)
		t.expect(p.ops[1].k).toBe("itemRemove")
		t.expect(p.ops[1].n).toBe(1)
		assert(mod.commit(actor, w, p, "reviewed evidence"))
		local plan = w.preview(event.caseId)
		data.sec.items["paid:incomeRush"].c = "different"
		t.expect(#w.commit(plan).failed).toBe(1)
		t.expect(w.d[1].vouchers.incomeRush).toBe(3)
		w.d[1].sec.items["paid:incomeRush"].c = event.caseId
		t.expect(#w.commit(w.preview(event.caseId)).done).toBe(1)
		t.expect(w.d[1].vouchers.incomeRush).toBe(2)
		t.expect(w.d[1].sec.items["paid:incomeRush"]).toBe(nil)
		t.expect(#items.check(w.d[1], 11)).toBe(0)
	end)

	local function approvedDebit(): any
		local w = consoleFixture(t)
		local console = (game:GetService("ServerScriptService") :: any).Admin
		local mod = (require(console.CaseKind) :: any).new(function()
			return 10
		end, function()
			return "debit"
		end)
		local cases = require(Data.ItemCases) :: any
		local acts = require(Data.AdminActions) :: any
		local act = { k = "item", sku = "incomeRush", origin = "paid", delta = -1 }
		local result = acts.apply(w.d[1], act, { now = 5, auditId = "review", reason = "removed unit" })
		assert(result.ok, "paid debit failed")
		local entry = {
			id = "review",
			at = 5,
			by = 99,
			target = 1,
			phase = "applied",
			ch = w.id,
			act = act,
			before = result.before,
			after = result.after,
		}
		assert(cases.debit(w.security, 1, entry))
		assert(cases.debit(w.security, 1, entry))
		local state = w.security.dump().S_1
		t.expect(#state.itemReviews).toBe(1)
		t.expect(#state.cases).toBe(1)
		local actor = { userId = 20 }
		local args = {
			target = 1,
			caseId = "i1",
			confirm = true,
			ops = { { k = "itemRestore", sku = "incomeRush", n = 10 } },
		}
		t.expect(mod.preview(actor, w, args)).toBe(nil)
		assert((require(Data.AdminAudit) :: any).append(w.admin, entry))
		local p = mod.preview(actor, w, args)
		t.expect(p.ops[1].n).toBe(1)
		assert(mod.commit(actor, w, p, "wrong debit"))
		return w
	end
	t.test(
		"INV-02 undo a verified paid debit once, hold the restored unit and keep it outside sanction cases",
		function()
			local w = approvedDebit()
			t.expect(#w.commit(w.preview("i1")).done).toBe(1)
			t.expect(#w.commit(w.preview("i1")).done).toBe(1)
			t.expect(w.d[1].vouchers.incomeRush).toBe(2)
			t.expect(w.d[1].voucherStats.admin.incomeRush).toBe(1)
			t.expect(w.d[1].voucherStats.removed.incomeRush).toBe(1)
			t.expect(w.d[1].voucherHolds[1].n).toBe(1)
		end
	)
	t.test("INV-02 a saved online case retry writes one journal event before the applied audit", function()
		local w = approvedDebit()
		local plan = w.preview("i1")
		w.online = 1
		t.expect(#w.commit(plan).failed).toBe(1)
		t.expect(w.message.id).toBe(plan.plan.steps[1].receiptId)
		t.expect(w.message.caseId).toBe("i1")
		local inbox = require(Data.RecoveryInbox) :: any
		local ports = {
			staff = w.staff,
			security = w.security,
			admin = w.admin,
			channel = w.id,
			current = function()
				return w.d[1]
			end,
			busy = function()
				return false
			end,
			apply = function(d: any, _step: any, work: any)
				for _, field in { "vouchers", "voucherStats", "voucherHolds", "earnedItems", "earnedStats" } do
					d[field] = work[field]
				end
				return true
			end,
		}
		local outcome, step = inbox.receive(ports, 1, w.message)
		t.expect(outcome).toBe("applied")
		t.expect(w.d[1].sec.recoveries[step.receiptId]).toBe(true)
		t.expect(inbox.receive(ports, 1, w.message)).toBe("duplicate")
		local items = require(Data.AdminItems) :: any
		w.journal.failNext(1)
		t.expect(items.journalCase(w.journal, step, 10)).toBe(false)
		t.expect(#w.admin.dump().feed.e).toBe(1)
		t.expect(items.journalCase(w.journal, step, 11)).toBe(true)
		t.expect(#w.commit(w.preview("i1")).done).toBe(1)
		t.expect(#w.commit(w.preview("i1")).done).toBe(1)
		local ok, page = (require(Data.JournalStore) :: any).readPage(w.journal, 1, 1)
		t.expect(ok).toBe(true)
		t.expect(#page.e).toBe(1)
		t.expect(page.e[1].k).toBe("itemIn")
		t.expect(page.e[1].d.ref).toBe("i1")
		t.expect(w.d[1].vouchers.incomeRush).toBe(2)
		t.expect(w.d[1].voucherStats.admin.incomeRush).toBe(1)
		t.expect(w.d[1].voucherHolds[1].n).toBe(1)
		t.expect(#w.admin.dump().feed.e).toBe(2)
		t.expect(w.admin.dump().feed.e[2].id).toBe(step.key)
	end)
	t.test("INV-02 player card separates offers, timed holds, freezes and stale samples", function()
		local d = fixture().d[1]
		local items = require(Data.AdminItems) :: any
		d.vouchers.incomeRush = 7
		d.voucherStats.bought = { incomeRush = 7 }
		d.voucherHolds = { { t = "incomeRush", n = 2, u = 600 } }
		d.sec.items["paid:incomeRush"] = { n = 1, c = "review" }
		local function card(online: boolean, stamp: number): any
			for _, r in items.card(d, 500, online, { at = stamp, offers = { ["1"] = { incomeRush = 3 } } }, 1) do
				if r.sku == "incomeRush" then
					return r
				end
			end
			error("missing item row")
		end
		local r = card(true, 480)
		t.expect(r.paidStats.bought).toBe(7)
		t.expect(r.free).toBe(1)
		t.expect(r.earned).toBe(1)
		t.expect(r.held).toBe(2)
		t.expect(r.offered).toBe(3)
		t.expect(r.paidFrozen).toBe(1)
		t.expect(card(true, 454).offered).toBe("unknown")
		t.expect(card(false, 480).free).toBe(4)
	end)
	t.test("INV-02 staff adjustments separate earned grants, held paid offers and removal counters", function()
		local acts = require(Data.AdminActions) :: any
		local d = fixture().d[1]
		local ctx: any = {
			now = 50,
			auditId = "a1",
			reason = "reviewed item",
			offered = function()
				return 1
			end,
		}
		local function adjust(n: number, origin: any): boolean
			return acts.apply(d, { k = "item", sku = "incomeRush", origin = origin, delta = n }, ctx).ok
		end
		t.expect(adjust(1, nil)).toBe(true)
		t.expect(d.earnedItems.incomeRush).toBe(2)
		t.expect(d.earnedStats.admin.incomeRush).toBe(1)
		for _, bad in { 0, 0 / 0, 1.5, math.huge, 1001 } do
			t.expect(adjust(bad, "earned")).toBe(false)
		end
		t.expect(adjust(1, false)).toBe(false)
		t.expect(adjust(1, "paid")).toBe(false)
		ctx.preview = true
		t.expect(adjust(1, "paid")).toBe(false)
		ctx.preview = nil
		t.expect(adjust(-2, "paid")).toBe(false)
		t.expect(adjust(-1, "paid")).toBe(true)
		t.expect(d.voucherStats.removed.incomeRush).toBe(1)
		t.expect(d.vouchers.incomeRush).toBe(1)
		t.expect(adjust(-1, "paid")).toBe(false)
		d.pendingTrade = "waiting"
		t.expect(adjust(-1, "earned")).toBe(false)
		d.pendingTrade = ""
		t.expect(adjust(-1, "earned")).toBe(true)
		t.expect(d.earnedStats.removed.incomeRush).toBe(1)
		t.expect(d.earnedItems.incomeRush).toBe(1)
	end)
	t.test("INV-02 staff command locks only the named stack and requires a reason to lift", function()
		local acts = require(Data.AdminActions) :: any
		local commands = require(Data.AdminCommands) :: any
		local d = fixture().d[1]
		local ctx: any = { now = 51, auditId = "a2", reason = "reviewed lock" }
		local function parse(value: string): any
			return commands.parse("freeze", 1, { value = value }, "reviewed lock", 2, "test", 51)
		end
		for _, bad in
			{
				"+paid:incomeRush:0",
				"-paid:incomeRush:1",
				"+cash:incomeRush:1",
				"+earned:fake:1",
				"+earned:incomeRush:1.2",
			}
		do
			t.expect(parse(bad)).toBe(nil)
		end
		local lock = parse("+paid:incomeRush:1").act
		t.expect(acts.apply(d, lock, ctx).ok).toBe(true)
		t.expect(d.sec.items["paid:incomeRush"].n).toBe(1)
		t.expect(d.sec.items["earned:incomeRush"]).toBe(nil)
		local lift = parse("-paid:incomeRush:0").act
		ctx.reason = "no"
		t.expect(acts.apply(d, lift, ctx).ok).toBe(false)
		ctx.reason = "verified lift"
		t.expect(acts.apply(d, lift, ctx).ok).toBe(true)
		t.expect(d.sec.items["paid:incomeRush"]).toBe(nil)
		lock.code = "trade.anomaly"
		lock.caseId = "trade1"
		ctx.system = true
		t.expect(acts.apply(d, lock, ctx).ok).toBe(true)
		t.expect(acts.apply(d, lock, ctx).ok).toBe(true)
		t.expect(d.sec.items["paid:incomeRush"].n).toBe(1)
	end)
	t.test(
		"INV-02 approved paid restoration and earned removal survive replay and write each journal event once",
		function()
			local w = approvedDebit()
			w.security.update("S_1", function(s: any)
				s.cases[1].ops = {
					{ k = "itemRemove", sku = "incomeRush", origin = "earned", n = 1 },
				}
				return s
			end)
			for _ = 1, 2 do
				t.expect(#w.commit(w.preview("i1")).done).toBe(1)
				t.expect(#w.commit(w.preview()).done).toBe(1)
			end
			t.expect(w.d[1].voucherStats.admin.incomeRush).toBe(1)
			t.expect(w.d[1].vouchers.incomeRush).toBe(2)
			t.expect(w.d[1].earnedItems.incomeRush).toBe(nil)
			t.expect(w.d[1].earnedStats.removed.incomeRush).toBe(1)
			local ok, page = (require(Data.JournalStore) :: any).readPage(w.journal, 1, 1)
			t.expect(ok).toBe(true)
			t.expect(#page.e).toBe(2)
			t.expect(page.e[1].k).toBe("itemIn")
			t.expect(page.e[1].d.origin).toBe("paid")
			t.expect(page.e[2].k).toBe("itemOut")
			t.expect(page.e[2].d.origin).toBe("earned")
			t.expect(page.e[2].d.ref).toBe("c5")
		end
	)
	t.test("INV-02 old unverified case plans cannot grant paid units but retain durable receipt repair", function()
		for _, online in { false, true } do
			local w = consoleFixture(t)
			local old = fixture()
			old.c.confirmedBy = 20
			old.c.ops = { { k = "itemRestore", sku = "incomeRush", origin = "paid", n = 1 } }
			assert(w.security.update("S_1", function(s: any)
				s.cases[1] = old.c
				return s
			end))
			local plan = assert(R.preview(old, 1, "c5"))
			w.online = if online then 1 else nil
			local step = plan.steps[1]
			local result = w.commit({ plan = plan })
			t.expect(#result.failed).toBe(1)
			t.expect(w.d[1].vouchers.incomeRush).toBe(2)
			t.expect(w.message).toBe(nil)
			t.expect(pcall(w.preview)).toBe(false)
			-- Simulate an older deployment which already saved the credit and receipt.
			w.d[1] = R.prepareSingle(step, w.d[1])
			w.d[1].sec.recoveries = { [step.receiptId] = true }
			t.expect(#w.commit(w.preview()).done).toBe(1)
			t.expect(w.d[1].vouchers.incomeRush).toBe(3)
			t.expect(w.d[1].voucherStats.admin.incomeRush).toBe(1)
			t.expect(#w.admin.dump().feed.e).toBe(1)
		end
	end)
	t.test("SAFE-09 private evidence never enters the case preview, stored audit or legacy audit response", function()
		local w = consoleFixture(t)
		w.d[3].pets.bad.nk = "private"
		local plan = w.preview()
		local record = w.view.steps[1].changes.before["3"].record
		t.expect(record.id).toBe("bad")
		t.expect(record.nk or record.pv).toBe(nil)
		t.expect(plan.plan.steps[1].view.before["3"].record.nk).toBe("private")
		t.expect(#w.commit(plan).done).toBe(6)
		t.expect(w.admin.dump().feed.e[1].before["3"].record.nk).toBe(nil)
		w.admin.update("feed", function(old: any)
			old.e[1].before["3"].record.nk = "legacy"
			return old
		end)
		local audit = require(Data.AdminAudit) :: any
		local _, entries = audit.read(w.admin)
		t.expect(entries[#entries].before["3"].record.nk).toBe(nil)
		t.expect(w.admin.dump().feed.e[1].before["3"].record.nk).toBe("legacy")
	end)
	t.test("SAFE-09 only the verified positive coin gap can become a debit, once per window", function()
		local w = consoleFixture(t)
		local console = (game:GetService("ServerScriptService") :: any).Admin
		local mod = (require(console.CaseKind) :: any).new(function()
			return 180
		end, function()
			return "decision"
		end)
		local actor = { userId = 20 }
		w.security.update("S_1", function()
			return {
				cases = {
					{ id = "c5", s = "econ.drift", r = "60 40", t = 120 },
					{ id = "c6", s = "econ.drift", r = "60 40", t = 121 },
				},
			}
		end)
		local args = { target = 1, caseId = "c5", confirm = true, ops = { { k = "coinsClaw", amount = 999 } } }
		t.expect(mod.preview(actor, w, args)).toBe(nil)
		local index = require(Data.JournalStore) :: any
		local journal = require(Data.JournalLogic) :: any
		local window = { t = 60, k = "coins", d = { b0 = 55, bal = 100, inn = { Income = 5 }, out = {}, w = 60 } }
		t.expect(index.append(w.journal, 1, 1, { window }, "original")).toBe(true)
		local plan = mod.preview(actor, w, args)
		t.expect(plan.ops[1].amount).toBe(40)
		local function replaceSource(value: number)
			w.journal.update(journal.pageKey(1, journal.slotOf(1)), function(page: any)
				page.e[1].d.b0 = value
				return page
			end)
		end
		replaceSource(56)
		t.expect(mod.commit(actor, w, plan, "verify source")).toBe(nil)
		t.expect(w.d[1].coins).toBe(100)
		replaceSource(55)
		t.expect(mod.commit(actor, w, plan, "confirmed source").confirmed).toBe(true)
		args.caseId = "c6"
		t.expect(mod.commit(actor, w, mod.preview(actor, w, args), "duplicate source")).toBe(nil)
		t.expect(#w.commit(w.preview()).done).toBe(1)
		t.expect(#w.commit(w.preview()).done).toBe(1)
		t.expect(w.d[1].coins).toBe(60)
		t.expect(index.append(w.journal, 1, 1, { window }, "duplicate")).toBe(true)
		t.expect(mod.preview(actor, w, args)).toBe(nil)
	end)
	t.test("SAFE-09 system duplicate report offers only its locked conflicting copy after confirmation", function()
		local w = consoleFixture(t)
		local console = (game:GetService("ServerScriptService") :: any).Admin
		local serial = 0
		local mod = (require(console.CaseKind) :: any).new(function()
			return 10
		end, function()
			serial += 1
			return `decision-{serial}`
		end)
		local actor = { userId = 20 }
		w.security.update("S_4", function()
			return { cases = { { id = "c5", s = "pet.dupe", r = "bad", t = 6 } } }
		end)
		local args = { target = 4, caseId = "c5", confirm = true, ops = { { k = "coinsClaw", amount = 1 } } }
		local unverified = mod.preview(actor, w, args)
		t.expect(unverified.ops).toBe(nil)
		t.expect(mod.commit(actor, w, unverified, "confirm signal").confirmed).toBe(true)
		local pending = (require(console.CaseKind) :: any).list(w, { userId = 4 })
		t.expect(pending[1].recheck).toBe(true)
		t.expect(mod.preview(actor, w, args)).toBe(nil)
		local audit = require(Data.AdminAudit) :: any
		audit.append(w.admin, {
			id = "system",
			phase = "applied",
			ch = w.id,
			by = 0,
			target = 4,
			act = { k = "pet.dupe", caseId = "c5", uid = "bad", first = "one", second = "other" },
		})
		local preview = mod.preview(actor, w, args)
		t.expect(#preview.ops).toBe(1)
		t.expect(preview.ops[1].trade).toBe("other")
		t.expect(mod.commit(actor, w, preview, "evidence checked").confirmed).toBe(true)
		t.expect(w.d[4].pets.bad.id).toBe("bad")
		t.expect(w.security.dump().S_4.cases[1].ops[1].k).toBe("petRemove")
	end)
	t.test(
		"SAFE-09 online message carries only a pointer, rejects stale or unapproved changes and applies once",
		function()
			local w = consoleFixture(t)
			local inbox = require(Data.RecoveryInbox) :: any
			w.online = 3
			local first = w.preview()
			t.expect(#w.commit(first).failed).toBe(1)
			local m = w.message
			t.expect(m.op or m.amount or m.uid).toBe(nil)
			local count = 0
			local ports: any = {
				staff = w.staff,
				security = w.security,
				channel = w.id,
				current = function()
					return w.d[3]
				end,
				busy = function()
					return false
				end,
				apply = function(d: any, _s: any, work: any)
					count += 1
					d.pets = work.pets
					return true
				end,
			}
			t.expect(inbox.receive(ports, 4, m)).toBe("invalid")
			m.by = 20
			t.expect(inbox.receive(ports, 3, m)).toBe("denied")
			m.by = 99
			w.d[3].coins += 1
			t.expect(inbox.receive(ports, 3, m)).toBe("stale")
			w.d[3].coins -= 1
			m.op = { k = "coinsClaw", amount = 99 }
			t.expect(inbox.receive(ports, 3, m)).toBe("applied")
			t.expect(inbox.receive(ports, 3, m)).toBe("duplicate")
			t.expect(count).toBe(1)
			t.expect(w.d[3].coins).toBe(100)
			t.expect(w.d[3].pets.bad).toBe(nil)
			t.expect(#w.commit(w.preview()).done).toBe(6)
		end
	)
	t.test("SAFE-09 missing ledger resumes its own markers and a durable abort gets a new reviewed id", function()
		for _, abort in { false, true } do
			local w = consoleFixture(t)
			local start = w.preview()
			local id = start.plan.steps[3].transfer.id
			local update = w.trades.update
			w.trades.update = function()
				return false
			end
			t.expect(#w.commit(start).failed).toBe(1)
			w.trades.update = update
			t.expect(w.d[1].pendingTrade).toBe(id)
			t.expect(w.d[2].pendingTrade).toBe(id)
			if abort then
				update("trade_" .. id, function()
					return { v = 1, state = "aborted", id = id, at = 7 }
				end)
				w.d[2].pendingTrade = ""
			end
			local again = w.preview()
			t.expect(again.plan.steps[3].transfer.id ~= id).toBe(abort)
			local result = w.commit(again)
			assert(#result.failed == 0, result.failed[1] and result.failed[1].why)
			t.expect(w.d[2].pets.gift.id).toBe("gift")
			t.expect(w.d[1].pendingTrade).toBe("")
			t.expect(w.d[2].pendingTrade).toBe("")
			t.expect(#w.admin.dump().feed.e).toBe(6)
		end
	end)
	t.test("SAFE-09 interrupted audit follows committed descendants only and never rewinds ownership", function()
		local w = consoleFixture(t)
		local plan = w.preview()
		local update = w.admin.update
		w.admin.update = function(key: string, fn: any)
			if w.petReg.dump().R_gift then
				return false, nil
			end
			return update(key, fn)
		end
		t.expect(#w.commit(plan).done).toBe(2)
		w.admin.update = update
		local card = w.d[2].pets.gift
		w.petReg.update("R_gift", function(old: any)
			old.h += 1
			old.tr = "later"
			return old
		end)
		w.d[2].pets.gift = nil
		local nextCard = table.clone(card)
		nextCard.pv = O.hop(card, "later")
		w.d[3].pets.gift = nextCard
		local function ledger(from: number)
			w.trades.update("trade_later", function()
				return {
					id = "later",
					state = "committed",
					at = 20,
					a = { u = from, give = { card } },
					b = { u = 3, give = {} },
				}
			end)
		end
		t.expect(#w.commit(w.preview()).done).toBe(2)
		ledger(4)
		t.expect(#w.commit(w.preview()).done).toBe(2)
		ledger(2)
		t.expect(#w.commit(w.preview()).done).toBe(6)
		t.expect(#w.commit(w.preview()).done).toBe(6)
		t.expect(w.d[2].pets.gift).toBe(nil)
		t.expect(w.d[3].pets.gift.id).toBe("gift")
		t.expect(w.petReg.dump().R_gift.tr).toBe("later")
		t.expect(#w.admin.dump().feed.e).toBe(6)
	end)
	t.test("SAFE-09 primary dropped the save before claw and later returned gift moved on", function()
		local w = consoleFixture(t)
		w.drop = 1
		local plan = w.preview()
		t.expect(#w.commit(plan).failed).toBe(1)
		t.expect(w.d[1].pendingTrade).toBe(plan.plan.steps[3].transfer.id)
		t.expect(#w.commit(w.preview()).done).toBe(6)
		w.petReg.update("R_gift", function(old: any)
			old.h += 1
			old.tr = "later"
			return old
		end)
		t.expect(#w.commit(w.preview()).done).toBe(6)
		t.expect(w.petReg.dump().R_gift.tr).toBe("later")
		t.expect(#w.admin.dump().feed.e).toBe(6)
	end)
	t.test("SAFE-09 console adapter saves receipts, resumes interrupted transfers and audits exactly once", function()
		local w = consoleFixture(t)
		local first = w.preview()
		t.expect(#first.plan.steps).toBe(6)
		w.lose = 1
		t.expect(#w.commit(first).failed).toBe(1)
		t.expect(w.d[3].pets.bad).toBe(nil)
		w.busy = 2
		t.expect(#w.commit(w.preview()).failed).toBe(1)
		t.expect(next(w.held) == nil).toBe(true)
		w.busy = nil
		w.drop = 2
		local partial = w.commit(w.preview())
		t.expect(#partial.failed).toBe(1)
		t.expect(w.d[2].pendingTrade).toBe(first.plan.steps[3].transfer.id)
		local complete = w.commit(w.preview())
		assert(#complete.failed == 0, complete.failed[1] and complete.failed[1].why)
		t.expect(#complete.done).toBe(6)
		t.expect(#w.commit(w.preview()).done).toBe(6)
		t.expect(w.d[1].coins).toBe(0)
		t.expect(w.d[1].vouchers.incomeRush).toBe(1)
		t.expect(w.d[2].pets.gift.id).toBe("gift")
		t.expect(w.d[1].pets.gift).toBe(nil)
		t.expect(#w.admin.dump().feed.e).toBe(6)
		t.expect(w.petReg.dump().R_gift.tr).toBe(first.plan.steps[3].transfer.id)
		t.expect(next(w.held) == nil).toBe(true)
	end)
	t.test("SAFE-09 offline claw retries lost history acknowledgements without repeating the debit", function()
		local index = require(Data.JournalStore) :: any
		local journal = require(Data.JournalLogic) :: any
		local days = require(Data.EconomyDays) :: any
		local audit = require(Data.AdminAudit) :: any
		for _, lost in { "page", "head", "day" } do
			local w = consoleFixture(t)
			w.security.update("S_1", function(old: any)
				old.cases[1].ops = { { k = "coinsClaw", amount = 120 } }
				return old
			end)
			local target = if lost == "page"
				then journal.pageKey(1, journal.slotOf(1))
				elseif lost == "head" then journal.headKey(1)
				else days.key(1)
			local store = if lost == "day" then w.security else w.journal
			local save = store.update
			local dropped = false
			store.update = function(key: string, transform: any, uid: number?)
				local ok = save(key, transform, uid)
				if ok and key == target and not dropped then
					dropped = true
					return false -- committed but not acknowledged
				end
				return ok
			end
			local payload = w.preview()
			local step = payload.plan.steps[1]
			local partial = w.commit(payload)
			assert(dropped, "no attempt to write " .. lost)
			t.expect(#partial.failed).toBe(1)
			t.expect(w.d[1].coins).toBe(0)
			t.expect(w.d[1].sec.recoveries[step.receiptId]).toBe(true)
			local ok, rows = audit.read(w.admin, 1)
			assert(ok and #rows == 0, "premature success audit")
			for _ = 1, 2 do
				local report = w.commit(w.preview())
				t.expect(#report.done).toBe(1)
				t.expect(w.writes).toBe(1)
				t.expect(w.d[1].coins).toBe(0)
				t.expect(next(w.held)).toBe(nil)
				local headOk, head = index.readHead(w.journal, 1)
				assert(headOk and #journal.pagesOf(head) == 1, "missing searchable journal head after lost " .. lost)
				local pageOk, page = index.readPage(w.journal, 1, journal.pagesOf(head)[1].pn)
				assert(pageOk and #page.e == 2, "expected exactly one window and one coinBig")
				local win, big = page.e[1], page.e[2]
				t.expect(win.k).toBe("coins")
				t.expect(win.d.recovery).toBe(step.receiptId)
				t.expect(win.d.b0).toBe(100)
				t.expect(win.d.bal).toBe(0)
				t.expect(win.d.out).toEqual({ ["Admin:recovery"] = 100 })
				t.expect(days.drift(win.d)).toBe(0)
				t.expect(big.k).toBe("coinBig")
				t.expect(big.d.amount).toBe(100)
				t.expect(big.d.ref).toBe(step.receiptId)
				local ledger = days.decode(w.security.dump().E_1)
				t.expect(ledger.u).toBe(1)
				t.expect(#ledger.days).toBe(1)
				local day = ledger.days[1]
				t.expect(day.n).toBe(1)
				t.expect(day.b0).toBe(100)
				t.expect(day.bal).toBe(0)
				t.expect(day.drift).toBe(0)
				t.expect(day.out).toEqual({ Admin = 100 })
				ok, rows = audit.read(w.admin, 1)
				assert(ok and #rows == 1, "expected a single audit")
				t.expect(rows[1].id).toBe(step.key)
				t.expect(rows[1].note).toBe("Outstanding 20")
				t.expect(#w.admin.dump().feed.e).toBe(1)
			end
		end
	end)
	t.test("SAFE-09 a pending claw survives 32 later hourly merges before staff resume", function()
		local w = consoleFixture(t)
		local days = require(Data.EconomyDays) :: any
		w.security.update("S_1", function(old: any)
			old.cases[1].ops = { { k = "coinsClaw", amount = 120 } }
			return old
		end)
		local save = w.security.update
		w.security.update = function(key: string, transform: any, uid: number?)
			local ok = save(key, transform, uid)
			return ok and key ~= "E_1" -- committed, response lost
		end
		t.expect(#w.commit(w.preview()).failed).toBe(1)
		w.security.update = save
		t.expect(w.d[1].coins).toBe(0)
		-- Normal play can evict the original daily batch ID before the retry.
		for i = 1, 32 do
			local rows = {}
			days.add(rows, { t = 100 + i * 3600, d = { b0 = i - 1, bal = i, inn = { Income = 1 } } })
			local batch = string.format("e4309b50-6301-4ca0-8ce6-6212fd21%04d", i)
			assert(
				save("E_1", function(old: any)
					return days.encode(days.merge(days.decode(old), 1, batch, rows))
				end, 1),
				"hourly merge failed"
			)
			w.d[1].coins = i
		end
		local before = days.decode(w.security.dump().E_1).days
		t.expect(#before).toBe(2)
		t.expect(before[2].out.Admin).toBe(100)
		t.expect(before[2].n).toBe(24)
		t.expect(before[1].bal).toBe(32)
		for _ = 1, 2 do
			t.expect(#w.commit(w.preview()).done).toBe(1)
			t.expect(w.writes).toBe(1)
			t.expect(w.d[1].coins).toBe(32)
			local after = days.decode(w.security.dump().E_1).days
			t.expect(after[2].out.Admin).toBe(100)
			t.expect(after).toEqual(before)
			t.expect(#w.admin.dump().feed.e).toBe(1)
		end
	end)
	t.test("SAFE-09 a stale case read cannot override a newer decision during profile acquisition", function()
		local w = consoleFixture(t)
		local plan = w.preview()
		local stale = w.security.dump().S_1
		w.security.update("S_1", function(record: any)
			record.cases[1].overturned = true
			return record
		end)
		local get = w.security.get
		w.security.get = function(key: string)
			if key == "S_1" then
				return true, stale
			end
			return get(key)
		end
		local saved = (require(Data.StorePort) :: any).deepCopy(w.d)
		local report = w.commit(plan)
		t.expect(#report.failed).toBe(1)
		t.expect(#report.done).toBe(0)
		t.expect(w.d).toEqual(saved)
	end)
	t.test("SAFE-09 console refuses foreign participants and lost case approval", function()
		local w = consoleFixture(t)
		local plan = w.preview()
		local commands = require(Data.AdminCommands) :: any
		local roster = (require(Data.Rbac) :: any).empty()
		roster.members["3"] = { r = "Admin" }
		t.expect(commands.check(roster, 99, "Admin", "recovery", plan)).toBe(false)
		w.security.update("S_1", function(old: any)
			old.cases[1].overturned = true
			return old
		end)
		t.expect(#w.commit(plan).failed).toBe(1)
		t.expect(w.writes).toBe(0)
	end)
	t.test("SAFE-09 uid-only resolution checks ownership history and existing trade locks", function()
		local p = fixture()
		p.d[1].pets.gift.fz = { c = "c5", r = "pet.dupe", at = 6 }
		p.c.ops = { { k = "unfreeze", uid = "gift" }, { k = "petRemove", uid = "bad" } }
		local plan, why = R.preview(p, 1, "c5")
		assert(plan, why)
		t.expect(plan.steps[1].last).toBe("one")
		t.expect(plan.steps[2].last).toBe("two")
		t.expect(#R.commit(p, plan).done).toBe(2)
		t.expect(p.d[1].pets.gift.fz).toBe(nil)
		t.expect(p.d[3].pets.bad).toBe(nil)
		p = fixture()
		p.c.ops = { { k = "petRemove", uid = "foreign" } }
		p.registry = function()
			return { st = "trade", tr = "foreign" }
		end
		t.expect(R.preview(p, 1, "c5")).toBe(nil)
		t.expect(p.reads[6]).toBe(nil)
	end)
	t.test("SAFE-09 stale amounts require a fresh review and retain the committed prefix", function()
		for _, partial in { false, true } do
			local p = fixture()
			if not partial then
				p.c.ops = { { k = "coinsClaw", amount = 120 } }
			end
			local first = R.preview(p, 1, "c5")
			if partial then
				p.fail = 3
				t.expect(#R.commit(p, first).failed).toBe(1)
			end
			p.d[1].coins = 101
			t.expect(#R.commit(p, first).failed).toBe(1)
			t.expect(p.writes).toBe(if partial then 3 else 0)
			p.receipt = function()
				error("store unavailable")
			end
			t.expect(R.preview(p, 1, "c5")).toBe(nil)
			p.receipt = function(step: any)
				return p.receipts[step.key]
			end
			local fresh = R.preview(p, 1, "c5")
			local index = if partial then 4 else 1
			t.expect(fresh.steps[index].view.before["1"].coins).toBe(101)
			t.expect(fresh.steps[index].view.outstanding).toBe(19)
			t.expect(#R.commit(p, fresh).failed).toBe(0)
			t.expect(#R.commit(p, first).failed).toBe(1)
			t.expect(p.writes).toBe(#first.steps)
			t.expect(p.d[1].coins).toBe(0)
		end
	end)
	t.test("SAFE-09 return of an evolved six-hop gift preserves parent ids and the 320 byte cap", function()
		local p = fixture()
		local function guid(n: number): string
			return string.format("af34d673-6301-4ca0-8ce6-6212fd21%04d", n)
		end
		local r = pet(guid(80))
		r.stars = 2
		r.pv = O.origin("evolve", 1800000000, "observatory", guid(99), { guid(70), guid(71), guid(72) })
		for i = 1, 5 do
			r.pv = O.hop(r, guid(10 + i) .. (if i >= 3 then "-R" .. tostring(i - 2) else ""))
		end
		local tr = guid(41)
		local row = p.l.one
		p.l[tr] = row
		p.l.one = nil
		row.id = tr
		row.b.give = { table.clone(r) }
		r.pv = O.hop(r, tr)
		p.d[1].pets[r.id] = r
		p.c.ops = { { k = "restoreGiven", trade = tr, uid = r.id } }
		local plan = R.preview(p, 1, "c5")
		t.expect(#R.commit(p, plan).done).toBe(1)
		local pv = p.d[2].pets[r.id].pv
		t.expect(#pv.tr).toBe(6)
		t.expect(pv.h).toBe(7)
		t.expect(O.expand(pv.tr[6])).toBe(plan.steps[1].transfer.id)
		t.expect(O.expand(pv.p[3])).toBe(guid(72))
		t.expect(#game:GetService("HttpService"):JSONEncode(pv) <= 320).toBe(true)
	end)
	t.test("SAFE-09 resolve duplicate branches, preview each participant and leave inputs alone", function()
		local p = fixture()
		local plan, why = R.preview(p, 1, "c5")
		assert(plan, why)
		t.expect(plan.profiles["1"].before.coins).toBe(100)
		t.expect(plan.profiles["1"].after.coins).toBe(0)
		t.expect(plan.steps[4].view.outstanding).toBe(20)
		t.expect(plan.profiles["3"].after.pets).toBe(0)
		t.expect(plan.profiles["4"].after.pets).toBe(0)
		t.expect(plan.profiles["2"].after.pets).toBe(1)
		t.expect(p.d[1].coins).toBe(100)
		t.expect(p.d[3].pets.bad.id).toBe("bad")
		p.d[1].pets.gift = nil
		local missing = R.preview(p, 1, "c5")
		t.expect(missing.skipped[1]).toBe(3)
		t.expect(#missing.steps).toBe(5)
	end)
	t.test("SAFE-09 response loss after every step, resume and replay with no repeated debit", function()
		for i = 1, 6 do
			local p = fixture()
			local copy = (require(Data.StorePort) :: any).deepCopy
			local untouched = copy({ p.d[5], p.d[6] })
			local function checkBystanders()
				t.expect({ p.d[5], p.d[6] }).toEqual(untouched)
				t.expect(p.reads[5]).toBe(nil)
				t.expect(p.reads[6]).toBe(nil)
			end
			local plan = R.preview(p, 1, "c5")
			p.fail = i
			local partial = R.commit(p, plan)
			t.expect(#partial.failed).toBe(1)
			t.expect(#partial.pending).toBe(6 - i)
			checkBystanders()
			local committed = copy(p.receipts)
			for j, step in plan.steps do
				t.expect(committed[step.key] ~= nil).toBe(j <= i)
			end
			plan = nil
			local reloaded, why = R.preview(p, 1, "c5")
			assert(reloaded, why)
			plan = reloaded
			for _ = 1, 2 do
				t.expect(#R.commit(p, plan).done).toBe(6)
				checkBystanders()
				for key, receipt in committed do
					t.expect(p.receipts[key]).toEqual(receipt)
				end
			end
			t.expect(p.writes).toBe(6)
			t.expect(p.d[1].coins).toBe(0)
			t.expect(p.d[1].vouchers.incomeRush).toBe(1)
			t.expect(p.d[1].earnedItems.incomeRush).toBe(1)
			t.expect(p.d[1].pets.ok.fz).toBe(nil)
			t.expect(p.d[1].pets.gift).toBe(nil)
			t.expect(p.d[2].pets.gift.id).toBe("gift")
			t.expect(p.d[3].pets.bad).toBe(nil)
			t.expect(p.d[4].pets.bad).toBe(nil)
			for _, step in plan.steps do
				t.expect(p.receipts[step.key] ~= nil).toBe(true)
				t.expect(p.audits[step.key]).toEqual(p.receipts[step.key])
			end
			for _, profile in p.d do
				t.expect(profile.purchases.paid).toBe(123)
			end
		end
	end)
	t.test(
		"SAFE-09 unaffiliated accounts, case substitution, new ownership and concurrent trades fail closed",
		function()
			local p = fixture()
			t.expect(R.preview(p, 2, "c5")).toBe(nil)
			t.expect(R.preview(p, 1, "c9")).toBe(nil)
			local bad: { any } = {
				{ k = "reset" },
				{ k = "petRemove", uid = "absent" },
				{ k = "coinsClaw", amount = 120, target = 5 },
				{ k = "unfreeze", uid = "ok", caseId = "c7" },
				{ k = "tradeRevert", trade = "foreign" },
				{ k = "petRemove", uid = "foreign", trade = "foreign" },
				{ k = "coinsClaw", amount = -1 },
			}
			for _, op in bad do
				p.c.ops = { op }
				t.expect(R.preview(p, 1, "c5")).toBe(nil)
			end
			for user in p.reads do
				t.expect(user).toBe(1)
			end
			p = fixture()
			local plan = R.preview(p, 1, "c5")
			p.d[3].pendingTrade = "other"
			t.expect(#R.commit(p, plan).failed).toBe(1)
			p.d[3].pendingTrade = ""
			p.d[3].pets.bad.fz.c = "c6"
			t.expect(#R.commit(p, plan).failed).toBe(1)
			p.c.overturned = true
			t.expect(#R.commit(p, plan).failed).toBe(1)
			t.expect(p.writes).toBe(0)
		end
	)
	t.test("SAFE-09 two returned gifts, earned-only reversal and durable compact IDs", function()
		local p = fixture()
		local ops: { any } = {
			{ k = "restoreGiven", trade = "one", uid = "gift" },
			{ k = "restoreGiven", trade = "one", uid = "gift2" },
			{ k = "voucherRemove", sku = "incomeRush", origin = "earned", amount = 1 },
		}
		p.c.ops = ops
		table.insert(p.l.one.b.give, pet("gift2"))
		p.d[1].pets.gift2 = pet("gift2", "one")
		local plan = R.preview(p, 1, "c5")
		p.plans.failNext(1)
		t.expect(#R.commit(p, plan).failed).toBe(1)
		t.expect(p.writes).toBe(0)
		t.expect(#R.commit(p, plan).done).toBe(3)
		t.expect(p.d[1].earnedItems.incomeRush).toBe(nil)
		t.expect(p.d[1].vouchers.incomeRush).toBe(2)
		for _, id in { "gift", "gift2" } do
			local pv = p.d[2].pets[id].pv
			t.expect(#pv.tr[2]).toBe(23)
			t.expect(p.l[O.expand(pv.tr[2])].revert).toBe("one")
		end
	end)
	t.test("SAFE-06 rollback cannot resurrect a duplicate removed by recovery on the noncanonical branch", function()
		local w = consoleFixture(t)
		local h = (require(script.Parent.OfflineLocked) :: any)(t, w)
		local copy = (require(Data.StorePort) :: any).deepCopy
		h.snapshots[4] = copy(w.d[4])
		h.snapshots[4].pets.bad.fz = nil -- before the review
		w.security.update("S_1", function(old: any)
			old.cases[1].ops = { { k = "petRemove", uid = "bad", trade = "other" } }
			return old
		end)
		t.expect(#w.commit(w.preview()).done).toBe(1)
		t.expect(w.d[4].pets.bad).toBe(nil)
		t.expect(w.d[3].pets.bad.id).toBe("bad")
		t.expect(w.petReg.dump().R_bad.tr).toBe("two")
		local plan, view = h.rollback.preview(h.actor, w, { target = 4, version = "before" })
		t.expect(plan == nil).toBe(true)
		t.expect(#view.blockers).toBe(1)
		t.expect(w.d[4].pets.bad == nil).toBe(true)
		t.expect(w.d[3].pets.bad.id).toBe("bad")
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-06 a concurrent recovery wins after rollback preview but before session lock", function()
		local w = consoleFixture(t)
		local h = (require(script.Parent.OfflineLocked) :: any)(t, w)
		h.snapshots[4] = (require(Data.StorePort) :: any).deepCopy(w.d[4])
		h.snapshots[4].pets.bad.fz = nil
		w.security.update("S_1", function(old: any)
			old.cases[1].ops = { { k = "petRemove", uid = "bad", trade = "other" } }
			return old
		end)
		local plan, _, why = h.rollback.preview(h.actor, w, { target = 4, version = "before" })
		assert(plan, why)
		h.beforeLock = function(u: number)
			assert(u == 4, "unexpected participant")
			assert(#w.commit(w.preview()).done == 1, "competing recovery")
		end
		local result, issue = h.rollback.commit(h.actor, w, plan, "fixture rollback")
		t.expect(result).toBe(nil)
		t.expect(issue).toBe("a recovery was applied after this version")
		t.expect(w.d[4].pets.bad).toBe(nil)
		t.expect(next(w.d[4].sec.recoveries) ~= nil).toBe(true)
		t.expect(w.d[3].pets.bad.id).toBe("bad")
		t.expect(w.petReg.dump().R_bad.tr).toBe("two")
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-06 rollback preserves a newer review and never reopens a cleared one", function()
		for _, active in { true, false } do
			local h = ordinaryRevert(t)
			local w = h.w
			local copy = (require(Data.StorePort) :: any).deepCopy
			w.d[2].sec.recoveries = { old = true }
			h.snapshots[2] = copy(w.d[2])
			h.snapshots[2].pets[h.pet].fz = { c = "c3", r = "staff", at = 4 }
			local current = if active then { c = "c5", r = "staff", at = 6 } else nil
			w.d[2].pets[h.pet].fz = current
			local plan, _, why = h.rollback.preview(h.actor, w, { target = 2, version = "before" })
			assert(plan, why)
			local value, msg = h.rollback.commit(h.actor, w, plan, "fixture rollback")
			assert(value, msg)
			t.expect(value.saved).toBe(true)
			local lock = w.d[2].pets[h.pet].fz
			t.expect(if lock then lock.c else "clear").toBe(if active then "c5" else "clear")
			t.expect(w.d[2].pets[h.pet].pv.h).toBe(1)
			t.expect(w.d[2].sec.recoveries.old).toBe(true)
			t.expect(next(w.held)).toBe(nil)
		end
	end)

	t.test("SAFE-06 rollback quarantines damaged historical pet data even after a staff release", function()
		local h = ordinaryRevert(t)
		local w = h.w
		h.snapshots[2] = (require(Data.StorePort) :: any).deepCopy(w.d[2])
		local old = h.snapshots[2].pets[h.pet]
		old.sz = 7
		old.fz = { c = "c3", r = "staff", at = 4 }
		local plan, _, why = h.rollback.preview(h.actor, w, { target = 2, version = "before" })
		assert(plan, why)
		local value, msg = h.rollback.commit(h.actor, w, plan, "fixture rollback")
		assert(value, msg)
		local restored = w.d[2].pets[h.pet]
		t.expect(restored.sz).toBe(1)
		t.expect(restored.fz and restored.fz.r).toBe("invalid")
		t.expect(restored.fz.c).toBe(nil)
		t.expect(restored.pv.h).toBe(1)
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-07 restitution cannot be reversed as a new trade", function()
		local w = consoleFixture(t)
		local h = (require(script.Parent.OfflineLocked) :: any)(t, w)
		w.security.update("S_1", function(old: any)
			old.cases[1].ops = { { k = "restoreGiven", uid = "gift", trade = "one" } }
			return old
		end)
		local plan = w.preview()
		local id = plan.plan.steps[1].transfer.id
		t.expect(#w.commit(plan).done).toBe(1)
		t.expect(w.d[2].pets.gift.pv.h).toBe(2)
		local result, _, why = h.revert.preview(h.actor, w, { id = id })
		t.expect(result).toBe(nil)
		t.expect(why).toBe("this transfer is already a reversal")
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-07 a valid owner-locked return has one recipient, one hop and one registry advance", function()
		local h = ordinaryRevert(t)
		local w = h.w
		w.d[2].pets[h.pet].lk = true
		local plan, view, why = h.revert.preview(h.actor, w, { id = h.id })
		assert(plan, why)
		t.expect(view.pets[1].card.pv).toBe(nil)
		local value, msg = h.revert.commit(h.actor, w, plan, "fixture revert")
		assert(value, msg)
		t.expect(value.result).toBe("done")
		t.expect(#value.unlocked).toBe(1)
		t.expect(w.d[2].pets[h.pet]).toBe(nil)
		local pv = w.d[1].pets[h.pet].pv
		t.expect(pv.h).toBe(2)
		t.expect(O.expand(pv.tr[2])).toBe(h.id .. "-R1")
		t.expect(w.petReg.dump()["R_" .. h.pet].tr).toBe(h.id .. "-R1")
		t.expect(h.revert.commit(h.actor, w, plan, "fixture retry")).toBe(nil)
		t.expect(w.d[1].pets[h.pet].pv.h).toBe(2)
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-06 a review lock blocks revert preview even if the owner lock can be lifted", function()
		local h = ordinaryRevert(t)
		local r = h.w.d[2].pets[h.pet]
		r.fz = { c = "c7", r = "pet.dupe", at = 26 }
		r.lk = true
		t.expect(h.revert.preview(h.actor, h.w, { id = h.id }) == nil).toBe(true)
		t.expect(r.fz.c).toBe("c7")
		t.expect(r.lk).toBe(true)
	end)

	t.test("SAFE-06 a review added under lock never clears an owner lock or saves a pending trade", function()
		local h = ordinaryRevert(t, true)
		local w = h.w
		w.d[2].pets[h.pet].lk = true
		local plan, _, why = h.revert.preview(h.actor, w, { id = h.id })
		assert(plan, why)
		h.beforeLock = function(u: number)
			if u == 2 then
				w.d[2].pets[h.other].fz = { c = "c7", r = "pet.dupe", at = 26 }
			end
		end
		local result, msg = h.revert.commit(h.actor, w, plan, "fixture revert")
		t.expect(result).toBe(nil)
		t.expect(msg).toBe("under review")
		t.expect(w.d[2].pets[h.pet].lk).toBe(true)
		t.expect(w.d[2].pets[h.other].fz.c).toBe("c7")
		t.expect(w.d[2].pendingTrade).toBe("")
		t.expect(w.d[1].pendingTrade).toBe("")
		t.expect(w.trades.dump()["trade_" .. h.id .. "-R1"]).toBe(nil)
		t.expect(next(w.held)).toBe(nil)
	end)

	t.test("SAFE-07 a later acquisition of the same pet cannot be reverted as the old trade", function()
		local h = ordinaryRevert(t)
		local w = h.w
		local plan, _, why = h.revert.preview(h.actor, w, { id = h.id })
		assert(plan, why)
		h.beforeLock = function(u: number)
			if u == 2 then
				h.reacquire()
			end
		end
		local value, msg = h.revert.commit(h.actor, w, plan, "fixture revert")
		t.expect(value).toBe(nil)
		t.expect(msg).toBe("trade history changed")
		t.expect(w.d[2].pets[h.pet].pv.h).toBe(3)
		t.expect(w.d[1].pets[h.pet]).toBe(nil)
		t.expect(w.d[3].pets[h.pet]).toBe(nil)
		t.expect(w.trades.dump()["trade_" .. h.id .. "-R1"]).toBe(nil)
		t.expect(next(w.held)).toBe(nil)
		t.expect(h.revert.preview(h.actor, w, { id = h.id }) == nil).toBe(true)
	end)

	t.test("SAFE-09 whole reversal only with both original recipients and an intact ledger", function()
		local p = fixture()
		p.c.ops = { { k = "tradeRevert", trade = "one" } }
		t.expect(R.preview(p, 1, "c5")).toBe(nil)
		p.d[2].pets.bad = pet("bad", "one")
		local plan, why = R.preview(p, 1, "c5")
		assert(plan, why)
		p.offline = true
		t.expect(#R.commit(p, plan).failed).toBe(1)
		p.offline = false
		t.expect(#R.commit(p, plan).done).toBe(1)
		t.expect(p.writes).toBe(1)
		t.expect(p.d[2].pets.gift.id).toBe("gift")
		t.expect(p.d[1].pets.bad.id).toBe("bad")
		t.expect(p.l[plan.steps[1].transfer.id].revert).toBe("one")
	end)
end
