--!strict
-- INV-02. Exercise the console adapters over isolated player, security and audit stores.
local S = game:GetService("ServerScriptService")
local Data = S.Server.Data
local Store = require(Data.StorePort) :: any
local Audit = require(Data.AdminAudit) :: any
local Cases = require(Data.ItemCases) :: any
local Actions = require(Data.AdminActions) :: any
local actor = { userId = 20 }
local admin = { userId = 99 }
local args = { target = 1, caseId = "i1", confirm = true }

local function fixture(t: any): any
	local console = (S :: any):FindFirstChild("Admin")
	if not console then
		t.skip("admin place adapters in Lune")
	end
	local w: any = {
		id = "dev",
		security = Store.memory("security"),
		admin = Store.memory("admin"),
		staff = Store.memory("roster"),
		journal = Store.memory("journal"),
		d = { version = 6 },
	}
	local r = require(Data.Rbac) :: any
	local owner = next((require(Data.StaffConfig) :: any).OWNERS)
	local roster = r.change(r.empty(), owner, 99, "Admin", 1, "staff record", 0)
	roster = r.change(roster, owner, 20, "Moderator", 2, "staff record", 1)
	w.staff.update(r.KEY, function()
		return roster
	end)
	w.revoke = function(id: number)
		assert(w.staff.update(r.KEY, function(record: any)
			record.members[tostring(id)] = nil
			record.rev += 1
			return record
		end))
	end
	local migrate = require(Data.Migrate) :: any
	migrate.run(w.d)
	migrate.sanitize(w.d)
	local vouchers = require(game:GetService("ReplicatedStorage").Shared.Logic.VoucherLogic) :: any
	assert(vouchers.add(w.d, "heatRush", "paid", 2))
	local act = { k = "item", origin = "paid", sku = "heatRush", delta = -1 }
	local res = Actions.apply(w.d, act, { now = 5, auditId = "debit", reason = "reviewed adjustment" })
	assert(res.ok, "debit failed")
	w.entry = {
		id = "debit",
		at = 5,
		target = 1,
		by = 99,
		phase = "applied",
		ch = w.id,
		act = act,
		before = res.before,
		after = res.after,
	}
	assert(Audit.append(w.admin, w.entry))
	assert(Cases.debit(w.security, 1, w.entry))
	local seq = 0
	local function id()
		seq += 1
		return "request-" .. seq
	end
	local function now()
		return 100
	end
	w.decide = (require(console.CaseKind) :: any).new(now, id)
	w.confirm = function()
		local p = assert(w.decide.preview(actor, w, args))
		assert(w.decide.commit(actor, w, p, "reviewed debit"))
	end
	w.profiles = {
		MessageAsync = function(_self: any, _key: any, msg: any)
			w.message = msg
			return true
		end,
	}
	w.recover = (require(console.RecoveryKind) :: any).new({
		now = now,
		newId = id,
		view = function()
			return { Data = Store.deepCopy(w.d), Session = if w.online then {} else nil }
		end,
		lock = function()
			if w.onLock then
				w.onLock()
			end
			return {
				Data = Store.deepCopy(w.d),
				IsActive = function()
					return true
				end,
			}
		end,
		prepare = function()
			return nil
		end,
		finish = function(s: any)
			w.d = s.Data
			return true
		end,
	})
	w.review = function()
		return w.security.dump().S_1.itemReviews[1]
	end
	w.modify = function(fn: any)
		assert(w.security.update("S_1", function(s: any)
			fn(s.itemReviews[1])
			return s
		end))
	end
	w.cacheReads = function()
		for _, port in { w.security, w.staff } do
			local snapshot = port.dump()
			port.get = function(k: string)
				return true, Store.deepCopy(snapshot[k])
			end
		end
	end
	w.erase = function()
		assert(w.admin.remove(Audit.key(1)))
	end
	return w
end

return function(t: any)
	t.test("INV-02 debit audit survives interrupted delivery and settlement recycles only decided reviews", function()
		local w = fixture(t)
		local sec, adminLog = Store.memory("reviews"), Store.memory("audit")
		local e = w.entry
		local pending = { entry = e, permit = Cases.prepare(sec, adminLog, 1, e) }
		local d: any = { pendingDebit = pending }
		local function yes(id: string)
			return id == e.id
		end
		t.expect(Cases.flush(d, sec, adminLog, function()
			return false
		end)).toBe(false)
		t.expect(sec.dump().S_1).toBe(nil)
		local feed = table.clone(adminLog)
		feed.update = function(k: any, fn: any, u: any)
			if k == Audit.FEED_KEY then
				return false
			end
			return adminLog.update(k, fn, u)
		end
		t.expect(Cases.flush(d, sec, feed, yes)).toBe(false)
		t.expect(d.pendingDebit ~= nil).toBe(true)
		sec.failNext(1)
		t.expect(Cases.flush(d, sec, adminLog, yes)).toBe(false)
		local snapshot = Store.deepCopy(d)
		assert(Cases.flush(d, sec, adminLog, yes), "retry")
		assert(Cases.flush(snapshot, sec, adminLog, yes), "reconnect")
		t.expect(snapshot.pendingDebit).toBe(nil)
		t.expect(#sec.dump().S_1.itemReviews).toBe(1)
		t.expect(#adminLog.dump().feed.e).toBe(1)
		t.expect(#adminLog.dump()[Audit.key(1)].e).toBe(1)
		for i = 2, 20 do
			local row = table.clone(e)
			row.id, row.at = "pay" .. i, 10 + i
			assert(Cases.debit(sec, 1, row, Cases.prepare(sec, adminLog, 1, row)), "fill")
		end
		local last = table.clone(e)
		last.id, last.at = "pay21", 31
		t.expect(Cases.prepare(sec, adminLog, 1, last)).toBe(nil)
		sec.update("S_1", function(s: any)
			s.itemReviews[1].confirmed = true
			return s
		end)
		t.expect(Cases.prepare(sec, adminLog, 1, last)).toBe(nil)
		local decision = table.clone(last)
		decision.id, decision.act = "1-i1-1", { k = "itemRestore", caseId = "i1" }
		assert(Audit.append(adminLog, decision))
		local permit = assert(Cases.prepare(sec, adminLog, 1, last), "settled slot")
		assert(Cases.debit(sec, 1, last, permit), "debit")
		t.expect(Cases.debit(sec, 1, e, pending.permit)).toBe(false)
		t.expect(Cases.prepare(sec, adminLog, 1, e)).toBe(nil)
		t.expect(#sec.dump().S_1.itemReviews).toBe(20)
		t.expect(sec.dump().S_1.itemReviews[20].id).toBe("i21")
	end)

	t.test("INV-02 the receiving game rechecks paid proof and case after dispatch", function()
		local inbox = require(Data.RecoveryInbox) :: any
		for _, change in { "valid", "deleted", "replaced", "operator", "reviewer", "unavailable", "approval outage" } do
			local w = fixture(t)
			w.confirm()
			w.online = true
			local plan = assert(w.recover.preview(admin, w, args))
			w.recover.commit(admin, w, plan, "review debit")
			w.cacheReads()
			local count = 0
			local ports: any = {
				staff = w.staff,
				security = w.security,
				admin = table.clone(w.admin),
				channel = w.id,
				current = function()
					return w.d
				end,
				busy = function()
					return false
				end,
				apply = function(d: any, _step: any, work: any)
					count += 1
					d.vouchers = work.vouchers
					d.voucherStats = work.voucherStats
					d.voucherHolds = work.voucherHolds
					return true
				end,
			}
			if change == "deleted" then
				w.erase()
			elseif change == "replaced" then
				ports.admin.get = function(k: string)
					w.modify(function(c: any)
						c.n = 2
					end)
					return w.admin.get(k)
				end
			elseif change ~= "valid" then
				ports.admin.get = function(k: string)
					if change == "unavailable" then
						w.staff.failNext(1)
					elseif change == "approval outage" then
						w.security.failNext(1)
					else
						w.revoke(if change == "operator" then 99 else 20)
					end
					return w.admin.get(k)
				end
			end
			local outcome = inbox.receive(ports, 1, w.message)
			t.expect(outcome).toBe(if change == "valid" then "applied" else "denied")
			t.expect(count).toBe(if change == "valid" then 1 else 0)
			t.expect(w.d.vouchers.heatRush).toBe(1 + count)
			if change == "valid" then
				w.erase()
				t.expect((inbox.receive(ports, 1, w.message))).toBe("duplicate")
				t.expect(count).toBe(1)
			end
		end
	end)
	t.test("INV-02 console rechecks withdrawal roles after audit reads for online and offline targets", function()
		for _, online in { true, false } do
			for _, revoked in { "reviewer", "operator", "approval" } do
				local w = fixture(t)
				w.confirm()
				w.online = online
				local plan = assert(w.recover.preview(admin, w, args))
				local get = w.admin.get
				w.admin.get = function(key: string)
					w.cacheReads()
					if revoked == "approval" then
						w.modify(function(c: any)
							c.overturned = true
						end)
					else
						w.revoke(if revoked == "operator" then 99 else 20)
					end
					return get(key)
				end
				local result = w.recover.commit(admin, w, plan, "review debit")
				t.expect(#result.failed).toBe(1)
				t.expect(w.message).toBe(nil)
				t.expect(w.d.vouchers.heatRush).toBe(1)
				t.expect(w.d.sec.recoveries).toBe(nil)
			end
		end
	end)
	t.test("INV-02 debit confirmation requires the same withdrawal audit and case", function()
		for _, change in { "audit", "amount", "actor", "balances", "outage" } do
			local w = fixture(t)
			local p = assert(w.decide.preview(actor, w, args))
			if change == "amount" then
				w.modify(function(c: any)
					c.n = 2
				end)
			elseif change == "outage" then
				w.admin.failNext(1)
			else
				w.erase()
				if change == "actor" then
					w.entry.by = 98
				elseif change == "balances" then
					w.entry.before.units += 1
					w.entry.after.units += 1
				end
				if change ~= "audit" then
					assert(Audit.append(w.admin, w.entry))
				end
			end
			t.expect(w.decide.commit(actor, w, p, "reviewed debit")).toBe(nil)
			t.expect(w.review().confirmed).toBe(nil)
		end
	end)

	t.test("INV-02 changed evidence during session locking refuses paid restoration", function()
		local w = fixture(t)
		w.confirm()
		local plan = assert(w.recover.preview(admin, w, args))
		w.onLock = w.erase
		local result = w.recover.commit(admin, w, plan, "review debit")
		t.expect(#result.failed).toBe(1)
		t.expect(w.d.vouchers.heatRush).toBe(1)
		t.expect(w.d.sec.recoveries).toBe(nil)
	end)

	t.test("INV-02 dispatch refuses a missing audit and a changed approval", function()
		for _, change in { "audit", "quantity", "overturn", "actor", "valid" } do
			local w = fixture(t)
			w.confirm()
			w.online = true
			local plan = assert(w.recover.preview(admin, w, args))
			if change == "audit" then
				w.erase()
			elseif change == "quantity" then
				w.modify(function(c: any)
					c.n = 2
				end)
			elseif change == "overturn" then
				local get = w.admin.get
				w.admin.get = function(k: string)
					w.modify(function(c: any)
						c.overturned = true
					end)
					return get(k)
				end
			elseif change == "actor" then
				w.erase()
				w.entry.by = 80
				assert(Audit.append(w.admin, w.entry))
			end
			w.recover.commit(admin, w, plan, "review debit")
			t.expect(w.message ~= nil).toBe(change == "valid")
			t.expect(w.d.vouchers.heatRush).toBe(1)
		end
	end)

	t.test("INV-02 debit proof refuses ambiguous or altered grants and malformed audit evidence", function()
		local w = fixture(t)
		w.confirm()
		local proof = require(Data.DebitProof) :: any
		local function valid(c: any): boolean
			return proof.matches(w.admin, w.id, 1, c)
		end
		t.expect(valid(w.review())).toBe(true)
		local c = w.review()
		c.ops[2] = table.clone(c.ops[1])
		t.expect(valid(c)).toBe(false)
		c = w.review()
		c.ops[1].n = 2
		t.expect(valid(c)).toBe(false)
		c = w.review()
		c.ops[1].origin = "earned"
		t.expect(valid(c)).toBe(false)
		c = w.review()
		c.t += 1
		t.expect(valid(c)).toBe(false)
		w.erase()
		w.entry.after = nil
		assert(Audit.append(w.admin, w.entry))
		t.expect(valid(w.review())).toBe(false)
	end)

	t.test("INV-02 a drift lock lifted after preview cannot be confirmed", function()
		local w = fixture(t)
		local items = require(Data.ItemSecurity) :: any
		local review = { id = "c1", s = "item.drift", r = "paid:heatRush", t = 10 }
		w.d.vouchers.heatRush += 1
		items.check(w.d, 10)[1].lock.c = review.id
		w.profiles.GetAsync = function()
			return { Data = w.d }
		end
		assert(w.security.update("S_1", function(s: any)
			s.cases = { review }
			return s
		end))
		local p = assert(w.decide.preview(actor, w, { target = 1, caseId = "c1", confirm = true }))
		w.d.sec.items[review.r] = nil
		t.expect(w.decide.commit(actor, w, p, "no longer held")).toBe(nil)
		t.expect(w.security.dump().S_1.cases[1].confirmed).toBe(nil)
	end)

	t.test("INV-02 confirmed legacy debit needs its audit until the receipt is saved", function()
		local w = fixture(t)
		w.confirm()
		w.modify(function(c: any)
			c.debitProof = nil
		end)
		local plan = assert(w.recover.preview(admin, w, args))
		local result = w.recover.commit(admin, w, plan, "restore once")
		t.expect(#result.done).toBe(1)
		w.erase()
		local replay = assert(w.recover.preview(admin, w, args))
		t.expect(#w.recover.commit(admin, w, replay, "repair audit").done).toBe(1)
		t.expect(w.d.vouchers.heatRush).toBe(2)
		t.expect(w.d.voucherStats.admin.heatRush).toBe(1)
	end)
end
