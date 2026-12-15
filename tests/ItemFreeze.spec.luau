--!strict
-- INV-02. Real profile migration, trade logic, ledger, voucher and suspicion rules, in memory.
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = game:GetService("ServerScriptService").Server
local Items = require(Server.Data.ItemSecurity)
local Migrate = require(Server.Data.Migrate)
local Journal = require(Server.Data.JournalLogic)
local Ledger = require(Server.Data.TradeJournal)
local Score = require(Server.Logic.SuspicionLogic)
local Use = require(Shared.Logic.VoucherLogic)
local Trade = require(Shared.Logic.TradeLogic)
local now = os.time()

local function fresh(): any
	local p: any = { version = 6 }
	Migrate.run(p)
	Migrate.sanitize(p)
	return p
end

return function(t: any)
	t.test("INV-02 staff dismissal recognizes only the reviewed excess on load", function()
		local sss = game:GetService("ServerScriptService")
		local console = (sss :: any):FindFirstChild("Admin")
		if not console then
			t.skip("console adapter runs in Lune")
		end
		local cases = require(Server.Data.ItemCases)
		local store = require(Server.Data.StorePort) :: any
		local p, tag = fresh(), "paid:incomeRush"
		assert(Use.add(p, "incomeRush", "paid", 2))
		assert(Items.set(p, "incomeRush", "paid", 1, "manual", now, "staff"))
		p.vouchers.incomeRush += 1
		local lock = Items.check(p, now)[1].lock
		local rec = Score.empty()
		local event = Score.add(rec, Score.defaults(), "item.drift", now, 1, { ref = tag })
		lock.c = event.caseId
		local ch: any = {
			security = store.memory("sec"),
			profiles = {
				GetAsync = function()
					return { Data = p }
				end,
			},
		}
		ch.security.update("S_1", function()
			return rec
		end)
		local mod = (require(console.CaseKind) :: any).new(function()
			return now
		end, function()
			return "decision"
		end)
		local actor = { userId = 20 }
		local args = { target = 1, caseId = event.caseId, confirm = false }
		local preview = assert(mod.preview(actor, ch, args))
		t.expect(preview.release).toBe(1)
		p.vouchers.incomeRush += 1
		t.expect(mod.commit(actor, ch, preview, "obsolete count")).toBe(nil)
		p.vouchers.incomeRush -= 1
		assert(mod.commit(actor, ch, preview, "reviewed correction"))
		cases.reconcile(p, ch.security.dump().S_1)
		t.expect(p.vouchers.incomeRush).toBe(3)
		t.expect(p.sec.items[tag].n).toBe(1)
		t.expect(p.sec.items[tag].c).toBe("staff")
		t.expect(#Items.check(p, now)).toBe(0)
		assert(Use.use(p, "incomeRush", { now = now, restricted = false }))
		t.expect(#Items.check(p, now)).toBe(0)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(1)
	end)

	t.test("INV-02 balance repair releases drift without losing a single reserved unit", function()
		local p, tag = fresh(), "paid:incomeRush"
		assert(Use.add(p, "incomeRush", "paid", 2))
		assert(Items.set(p, "incomeRush", "paid", 2, "manual", now, "owner"))
		for _, extra in { 2, 1, 0 } do
			p.vouchers.incomeRush = 2 + extra
			Migrate.sanitize(p)
			Items.check(p, now)
			t.expect(p.sec.items[tag].n).toBe(2 + extra)
			t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(0)
		end
		t.expect(p.sec.items[tag].proof).toBe(nil)
		assert(Items.set(p, "incomeRush", "paid", 0, "clear", now, "release"))
		p.vouchers.incomeRush += 1
		Items.check(p, now)
		p.vouchers.incomeRush -= 1
		Migrate.sanitize(p)
		Items.check(p, now)
		t.expect(p.sec.items[tag]).toBe(nil)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(2)
	end)

	t.test("INV-02 unbound drift retries only without an existing case and respects an exact dismissal", function()
		local Cases = require(Server.Data.ItemCases)
		local p, tag = fresh(), "paid:incomeRush"
		assert(Use.add(p, "incomeRush", "paid", 2))
		p.vouchers.incomeRush += 1
		Items.check(p, now)
		Cases.reconcile(p, {})
		local proof = Items.check(p, now)[1].lock
		local record: any = Score.empty()
		local cfg = Score.defaults()
		for i = 1, 20 do
			Score.add(record, cfg, "pet.dupe", now, 1, { ref = "other" .. i })
		end
		local result = Score.add(record, cfg, "item.drift", now, 1, { ref = tag })
		local c = assert(result.case, "must have review even when general history full") :: any
		t.expect(#record.cases).toBe(20)
		Cases.reconcile(p, record)
		t.expect(proof.c).toBe(c.id)
		t.expect(#Items.check(p, now)).toBe(0)
		c.overturned, c.overturnedBy, c.decisionId = true, 123, "decision"
		c.release = 2
		Cases.reconcile(p, record)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(2)
		c.release = 1
		Cases.reconcile(p, record)
		Cases.reconcile(p, record)
		t.expect(p.sec.items[tag]).toBe(nil)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(3)
		t.expect(#Items.check(p, now)).toBe(0)
		p.vouchers.incomeRush += 1
		t.expect(Items.check(p, now)[1].lock.n).toBe(1)
	end)
	t.test("INV-02 drift evidence changes with the excess and outlives manual release", function()
		local Cases = require(Server.Data.ItemCases)
		local Admin = require(Server.Data.AdminItems)
		local p, tag = fresh(), "paid:incomeRush"
		assert(Use.add(p, "incomeRush", "paid", 2))
		assert(Items.set(p, "incomeRush", "paid", 1, "manual", now, "review"))
		p.vouchers.incomeRush += 1
		local first = Items.check(p, now)[1].lock
		first.c = "c1"
		t.expect(Cases.excess(p, tag, "c1").n).toBe(1)
		p.vouchers.incomeRush += 1
		local second = Items.check(p, now)[1].lock
		second.c = "c2"
		first.c = "late"
		t.expect(Cases.excess(p, tag, "c1")).toBe(nil)
		t.expect(Cases.excess(p, tag, "late")).toBe(nil)
		t.expect(Cases.excess(p, tag, "c2").n).toBe(2)
		assert(Items.set(p, "incomeRush", "paid", 0, "release", now, "clear"))
		t.expect(p.sec.items[tag].n).toBe(2)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(2)
		t.expect((Items.set(p, "incomeRush", "paid", 0, "release", now, "clear"))).toBe(false)
		t.expect(#Items.check(p, now)).toBe(0)
		p.sec.items[tag].drift = nil
		t.expect(#Items.check(p, now)).toBe(0)
		local op = Cases.excess(p, tag, "c2")
		assert(Admin.recover(p, op).ok, "restore pure drift")
		t.expect(p.sec.items[tag]).toBe(nil)
		t.expect(p.vouchers.incomeRush).toBe(2)
	end)
	t.test("INV-02 pure drift supersedes its case and a trade hold survives the purge", function()
		local Cases = require(Server.Data.ItemCases)
		local Admin = require(Server.Data.AdminItems)
		local p, tag = fresh(), "paid:incomeRush"
		assert(Use.add(p, "incomeRush", "paid", 3))
		p.vouchers.incomeRush += 1
		local first = Items.check(p, now)[1].lock
		first.c = "c1"
		p.vouchers.incomeRush += 1
		local second = Items.check(p, now)[1].lock
		second.c = "c2"
		t.expect(Cases.excess(p, tag, "c1")).toBe(nil)
		assert(Items.anomaly(p, "incomeRush", 1, "trade", now))
		assert(Admin.recover(p, Cases.excess(p, tag, "c2")).ok, "mixed drift")
		t.expect(p.sec.items[tag].n).toBe(1)
		t.expect(p.sec.items[tag].c).toBe("trade")
		t.expect(#Items.check(p, now)).toBe(0)
	end)
	t.test("INV-02 newly unexplained units do not consume an existing staff lock or refreeze on retry", function()
		local p = fresh()
		assert(Use.add(p, "incomeRush", "paid", 2))
		assert(Items.set(p, "incomeRush", "paid", 2, "other hold", now, "review1"))
		p.vouchers.incomeRush += 1
		t.expect(#Items.check(p, now)).toBe(1)
		local lock = p.sec.items["paid:incomeRush"]
		t.expect(lock.n).toBe(3)
		t.expect(lock.c).toBe("review1")
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(0)
		assert(Use.add(p, "incomeRush", "paid", 1))
		p.sec.itemDelta = nil
		Items.check(p, now)
		t.expect(lock.n).toBe(3)
		t.expect(Use.available(p, "incomeRush", "paid", 0)).toBe(1)
		p.vouchers.incomeRush += 1
		Items.check(p, now)
		t.expect(lock.n).toBe(4)
		Migrate.sanitize(p)
		t.expect(#Items.check(p, now)).toBe(0)
		t.expect(p.sec.items["paid:incomeRush"].n).toBe(4)
	end)
	t.test("INV-02 a v6 profile gets isolated locks, reasoned releases and frozen-only refusal", function()
		local p = fresh()
		t.expect(p.version).toBe(7)
		t.expect(p.sec.items).toEqual({})
		assert(Use.add(p, "heatRush", "earned", 2))
		assert(Use.add(p, "heatRush", "paid", 3))
		assert(Items.set(p, "heatRush", "earned", 1, "earned lock", now, "c1"))
		assert(Items.set(p, "heatRush", "paid", 2, "other lock", now, "c2"))
		t.expect(Trade.checkVouchers(p, { heatRush = 2 }, now)).toBe("not enough vouchers")
		t.expect(Trade.checkVouchers(p, { heatRush = 1 }, now)).toBe(nil)
		local ctx = { now = now, restricted = false }
		t.expect(assert(Use.use(p, "heatRush", ctx)).origin).toBe("earned")
		t.expect(assert(Use.use(p, "heatRush", ctx)).origin).toBe("paid")
		local no, why = Use.use(p, "heatRush", ctx)
		t.expect(no).toBe(nil)
		t.expect(why).toBe("Under review")
		t.expect(p.boosts.heatUntil).toBe(now + 1800)
		t.expect(p.vouchers.heatRush).toBe(2)
		t.expect(p.earnedItems.heatRush).toBe(1)
		for _, reason in { "", "four", "    a ", string.rep("a", 201) } do
			t.expect((Items.set(p, "heatRush", "paid", 0, reason, now, "release"))).toBe(false)
			t.expect(p.sec.items["paid:heatRush"].n).toBe(2)
		end
		assert(Items.set(p, "heatRush", "paid", 0, "clear", now, "release"))
		t.expect(p.sec.items["earned:heatRush"].n).toBe(1)
		p.sec.tradeBlock = { r = "staff" }
		t.expect(Use.tradable(p, "heatRush", now)).toBe(0)
		t.expect((Use.check(p, "heatRush", ctx))).toBe("paid")
		p.sec.hold = true
		local _, held = Use.use(p, "heatRush", ctx)
		t.expect(held).toBe("Under review")
		t.expect(p.vouchers.heatRush).toBe(2)
		t.expect(#Items.check(p, now)).toBe(0)
	end)

	t.test("INV-02 every damaged lock is logged once and missing or invalid units never create a lock", function()
		local p = fresh()
		assert(Use.add(p, "heatRush", "paid", 3))
		assert(Use.add(p, "heatRush", "earned", 2))
		assert(Use.add(p, "vip", "paid", 2))
		assert(Use.add(p, "incomeRush10", "earned", 1))
		local rows: { [string]: any } = {
			["paid:missing"] = { n = 1, r = "bad key" },
			["unknown:vip"] = { n = 1, r = "origin" },
			["paid:vip"] = { n = 1 },
			["earned:incomeRush10"] = { n = 0, r = "zero" },
			["paid:heatRush"] = { n = 8, r = "manual" },
			["earned:heatRush"] = { n = 1.8, r = "freeze" },
			["earned:vip"] = "invalid",
			["paid:incomeRush10"] = { n = 1, r = "wrong origin" },
		}
		p.sec.items = table.clone(rows)
		local log = Migrate.sanitize(p)
		for key in rows do
			t.expect(table.find(log, "sec.items." .. key) ~= nil).toBe(true)
		end
		t.expect(p.sec.items)
			.toEqual({ ["paid:heatRush"] = { n = 3, r = "manual" }, ["earned:heatRush"] = { n = 1, r = "freeze" } })
		Migrate.run(p)
		t.expect(#Migrate.sanitize(p)).toBe(0)
		t.expect(#Items.check(p, now)).toBe(0)
	end)

	t.test("INV-02 each excess triggers one 50-point case, survives reload and cannot be spent", function()
		for _, origin in { "earned", "paid" } do
			local p = fresh()
			assert(Use.adminGrant(p, "heatRush", origin, 2))
			local stats = if origin == "paid" then p.voucherStats else p.earnedStats
			t.expect(stats.admin.heatRush).toBe(2)
			t.expect(stats.got.heatRush).toBe(nil)
			t.expect(p.voucherStats.bought.heatRush).toBe(nil)
			t.expect(#Items.check(p, now)).toBe(0)
			local stack = if origin == "paid" then p.vouchers else p.earnedItems
			stack.heatRush += 1
			local changes = Items.check(p, now)
			t.expect(#changes).toBe(1)
			local change = changes[1]
			t.expect(change.origin).toBe(origin)
			t.expect(change.expected).toBe(2)
			t.expect(change.held).toBe(3)
			t.expect(change.lock.n).toBe(1)
			local result =
				Score.add(Score.empty(), Score.defaults(), change.lock.r, now, 1, { ref = origin .. ":heatRush" })
			t.expect(result.pts).toBe(50)
			t.expect(result.hard).toBe(true)
			t.expect(result.case ~= nil).toBe(true)
			t.expect(Use.available(p, "heatRush", origin, 0)).toBe(2)
			t.expect(stack.heatRush).toBe(3)
			Migrate.run(p)
			Migrate.sanitize(p)
			t.expect(#Items.check(p, now + 1)).toBe(0)
			assert(Use.use(p, "heatRush", { now = now, restricted = false }))
			t.expect(#Items.check(p, now + 2)).toBe(0)
			t.expect(Use.available(p, "heatRush", origin, 0)).toBe(1)
		end
	end)

	t.test("INV-02 short even at zero is journaled without freezing; repair alone is not drift", function()
		local p = fresh()
		p.earnedItems.vip = 0 / 0
		p.vouchers.heatRush = 2.7
		p.voucherStats.bought.heatRush = 2
		Migrate.sanitize(p)
		t.expect(#Items.check(p, now)).toBe(0)
		p.vouchers.heatRush = nil
		local changes = Items.check(p, now)
		t.expect(#changes).toBe(1)
		local row = assert(Journal.event(now, "itemShort", changes[1]))
		t.expect(row.d).toEqual({ type = "heatRush", origin = "paid", expected = 2, held = 0 })
		t.expect(p.sec.items).toEqual({})
		t.expect(#Items.check(p, now + 1)).toBe(0)
		p.vouchers.heatRush = 2
		t.expect(#Items.check(p, now + 2)).toBe(0)
		p.vouchers.heatRush = 1
		t.expect(#Items.check(p, now + 3)).toBe(1)
	end)

	t.test("INV-02 a committed short debit freezes only the recipient's paid transfer, even on replay", function()
		local a, b = fresh(), fresh()
		assert(Use.add(a, "heatRush", "paid", 1))
		assert(Use.add(b, "heatRush", "paid", 4))
		assert(Use.add(b, "heatRush", "earned", 3))
		local ledger = {
			v = 2,
			id = "trade-1",
			state = "committed",
			at = now,
			a = { u = 1, give = {}, vo = "paid", vg = { heatRush = 2 } },
			b = { u = 2, give = {}, vo = "paid", vg = {} },
		}
		a.pendingTrade, b.pendingTrade = ledger.id, ledger.id
		local function noPet(): boolean
			error("unexpected pet")
		end
		local out = assert(Ledger.apply(a, ledger, 1, noPet))
		local incoming = assert(Ledger.apply(b, ledger, 2, noPet))
		t.expect(out.missingVouchers.heatRush).toBe(1)
		t.expect(incoming.entry.gotVouchers.heatRush).toBe(2)
		t.expect(out.entry.with).toBe(2)
		for _ = 1, 2 do
			assert(Items.anomaly(b, "heatRush", out.entry.gaveVouchers.heatRush, out.entry.id, now))
			t.expect(Use.tradable(b, "heatRush", now)).toBe(4)
			t.expect(b.sec.items["paid:heatRush"].n).toBe(2)
			t.expect(b.earnedItems.heatRush).toBe(3)
			t.expect(b.sec.items["earned:heatRush"]).toBe(nil)
			t.expect(#Items.check(a, now)).toBe(0)
			t.expect(#Items.check(b, now)).toBe(0)
		end
	end)
end
