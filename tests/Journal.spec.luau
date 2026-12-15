--!strict
-- ANL-01 and ANL-02 (spec rev 164): the per-player journal and trade index (Data/JournalLogic,
-- Data/JournalStore) over an in-memory store port. Keys carry the UserId statically (RTBF templates), pages
-- form an 8-slot ring, every limit holds (events and JSON characters per page and per append, buffer cap
-- with Coins windows dropped first, field and string caps), a retried append is stored once, a failed
-- write reports what was stored, flushes wait for the request budget, Coins aggregate per minute, the trade
-- index deduplicates and caps, and the admin query filters and pages newest first.
-- Runs offline: lune run tools/sim/run_specs.luau Journal.spec

local ServerScriptService = game:GetService("ServerScriptService")

local Data = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local JournalLogic = require(Data:WaitForChild("JournalLogic")) :: any
local JournalStore = require(Data:WaitForChild("JournalStore")) :: any
local StorePort = require(Data:WaitForChild("StorePort")) :: any

local U = 123456789

local function events(n: number, t0: number, kind: string?): { any }
	local out = {}
	for i = 1, n do
		table.insert(out, JournalLogic.event(t0 + i, kind or "zone", { z = `zone{i}` }))
	end
	return out
end

local function allStored(port: any, userId: number): { any }
	local ok, head = JournalStore.readHead(port, userId)
	assert(ok, "head")
	local pages = {}
	for _, hp in JournalLogic.pagesOf(head) do
		local pOk, page = JournalStore.readPage(port, userId, hp.pn)
		assert(pOk, "page")
		if page then
			table.insert(pages, page)
		end
	end
	return pages
end

return function(t: any)
	t.test("SAFE-08 one window with bounded references and separate large movements", function()
		local a = JournalLogic.addCoins(nil, 120, "source", 100, "Income", "Exhibit", 1100)
		a = JournalLogic.addCoins(a, 130, "source", 200, "CoinPack", "coinsS", 1300, "purchase-7")
		a = JournalLogic.addCoins(a, 140, "source", 200, "Milestone", "first", 1500)
		local spent, previous, big = JournalLogic.addCoins(a, 150, "sink", 600, "Zone", "coral", 900)
		t.expect(previous).toBe(nil)
		t.expect(big.k).toBe("coinBig")
		t.expect(big.d.b0).toBe(1500)
		t.expect(big.d.amount).toBe(600)
		for i = 1, 10 do
			spent = JournalLogic.addCoins(spent, 151 + i, "source", 1, "Milestone", tostring(i), 900 + i)
		end
		local _, closed = JournalLogic.addCoins(spent, 180, "held", 10, "Income", "Exhibit", 910)
		t.expect(closed.t).toBe(120)
		t.expect(closed.d.b0).toBe(1000)
		t.expect(closed.d.bal).toBe(910)
		t.expect(closed.d.inn.Milestone).toBe(210)
		t.expect(closed.d.out["Zone:coral"]).toBe(600)
		t.expect(#closed.d.refs).toBe(8)
		t.expect(closed.d.refs[1]).toBe("CoinPack:purchase-7")
		t.expect(closed.d.refs[2]).toBe("Milestone:first")
		local _, _, boundary = JournalLogic.addCoins(nil, 240, "sink", 1e9, "Zone", "x", 3e9)
		t.expect(boundary).toBe(nil)
		local _, _, huge = JournalLogic.addCoins(nil, 240, "source", 1e9 + 1, "Income", "x", 9e9)
		t.expect(huge.k).toBe("coinBig")
	end)
	t.test("ANL-01: every key carries the UserId as a static pattern and the ring has 8 page slots", function()
		t.expect(JournalLogic.headKey(U)).toBe(`J_{U}_h`)
		t.expect(JournalLogic.pageKey(U, 0)).toBe(`J_{U}_0`)
		t.expect(JournalLogic.indexKey(U)).toBe(`T_{U}`)
		t.expect(#JournalLogic.keysOf(U)).toBe(10)
		t.expect(JournalLogic.slotOf(1)).toBe(0)
		t.expect(JournalLogic.slotOf(8)).toBe(7)
		t.expect(JournalLogic.slotOf(9)).toBe(0)
		for _, key in JournalLogic.keysOf(2 ^ 53 - 1) do
			t.expect(#key <= 50).toBe(true) -- DataStore key length limit
		end
	end)

	t.test("ANL-01: event data is sanitised (finite numbers, short strings, depth and field caps)", function()
		local deep = { a = { b = { c = { d = 1 } } } }
		local wide = {}
		for i = 1, 40 do
			wide[`k{i}`] = i
		end
		local ev = JournalLogic.event(100, "admin", {
			nan = 0 / 0,
			inf = math.huge,
			s = string.rep("x", 500),
			deep = deep,
			wide = wide,
			fn = function() end,
		})
		t.expect(ev.d.nan).toBe(nil)
		t.expect(ev.d.inf).toBe(nil)
		t.expect(#ev.d.s).toBe(JournalLogic.STRING_MAX)
		t.expect(ev.d.fn).toBe(nil)
		t.expect(ev.d.deep.a.b).toBe(nil) -- depth 3: data, deep, a
		local n = 0
		for _ in ev.d.wide do
			n += 1
		end
		t.expect(n).toBe(JournalLogic.FIELDS_MAX)
		t.expect(JournalLogic.event(100, "nosuchkind", {})).toBe(nil)
	end)

	t.test("ANL-01: other features add event kinds through register (vouchers, rev 163)", function()
		t.expect(JournalLogic.known("voucher")).toBe(false)
		t.expect(JournalLogic.register("voucher")).toBe(true)
		t.expect(JournalLogic.known("voucher")).toBe(true)
		t.expect(JournalLogic.event(5, "voucher", { code = "X" }).k).toBe("voucher")
		t.expect(JournalLogic.register("bad kind!")).toBe(false)
		t.expect(JournalLogic.register(string.rep("a", 30))).toBe(false)
		t.expect(table.find(JournalLogic.kinds(), "voucher") ~= nil).toBe(true)
	end)

	t.test("ANL-01: Coins aggregate per 60 s window, sources by type and sinks by type:sku", function()
		local agg, closed = JournalLogic.addCoins(nil, 120, "source", 50, "catch", "", 50)
		t.expect(closed).toBe(nil)
		agg, closed = JournalLogic.addCoins(agg, 130, "source", 25, "catch", "", 75)
		agg, closed = JournalLogic.addCoins(agg, 140, "source", 10, "income", "", 85)
		agg, closed = JournalLogic.addCoins(agg, 150, "sink", 30, "gear", "beam", 55)
		t.expect(closed).toBe(nil)
		t.expect(agg.inn.catch).toBe(75)
		t.expect(agg.inn.income).toBe(10)
		t.expect(agg.out["gear:beam"]).toBe(30)
		t.expect(agg.n).toBe(4)
		t.expect(agg.bal).toBe(55)
		local nextAgg, done = JournalLogic.addCoins(agg, 181, "source", 5, "catch", "", 60)
		t.expect(done ~= nil).toBe(true)
		t.expect(done.k).toBe("coins")
		t.expect(done.t).toBe(120)
		t.expect(done.d.inn.catch).toBe(75)
		t.expect(done.d.out["gear:beam"]).toBe(30)
		t.expect(done.d.bal).toBe(55)
		t.expect(nextAgg.t0).toBe(180)
		-- zero, negative and NaN amounts are not counted
		local same = JournalLogic.addCoins(nextAgg, 182, "source", 0 / 0, "catch", "", 60)
		t.expect(same.n).toBe(1)
	end)

	t.test("ANL-01: the buffer is capped and drops the oldest Coins window first", function()
		local buf = {}
		table.insert(buf, JournalLogic.event(1, "join", {}))
		table.insert(buf, JournalLogic.event(2, "coins", { n = 1 }))
		table.insert(buf, JournalLogic.event(3, "buy", { r = "x" }))
		local dropped = JournalLogic.push(buf, JournalLogic.event(4, "zone", { z = "a" }), 3)
		t.expect(dropped).toBe(1)
		t.expect(#buf).toBe(3)
		t.expect(buf[1].k).toBe("join")
		t.expect(buf[2].k).toBe("buy")
		t.expect(buf[3].k).toBe("zone")
		-- no Coins window left: the oldest event goes
		JournalLogic.push(buf, JournalLogic.event(5, "zone", { z = "b" }), 3)
		t.expect(buf[1].k).toBe("buy")
	end)

	t.test("ANL-01: flushes are batched (40 events or 120 s + jitter) and keep a request reserve", function()
		t.expect(JournalLogic.due(0, 0, 10000, 0)).toBe(false)
		t.expect(JournalLogic.due(39, 1000, 1010, 0)).toBe(false)
		t.expect(JournalLogic.due(40, 1000, 1010, 0)).toBe(true)
		t.expect(JournalLogic.due(1, 1000, 1119, 0)).toBe(false)
		t.expect(JournalLogic.due(1, 1000, 1120, 0)).toBe(true)
		t.expect(JournalLogic.due(1, 1000, 1130, 20)).toBe(false)
		t.expect(JournalLogic.budgetOk(39, 100, false)).toBe(false)
		t.expect(JournalLogic.budgetOk(100, 39, false)).toBe(false)
		t.expect(JournalLogic.budgetOk(40, 40, false)).toBe(true)
		t.expect(JournalLogic.budgetOk(1, 1, true)).toBe(true)
		t.expect(JournalLogic.budgetOk(0, 5, true)).toBe(false)
	end)

	t.test("ANL-01: a long flush is split into appends under the event and size limits", function()
		local evs = events(400, 1000)
		local chunks = JournalLogic.split(evs)
		local total = 0
		for _, c in chunks do
			t.expect(#c <= JournalLogic.CHUNK_EVENTS).toBe(true)
			t.expect(JournalLogic.size(c) <= JournalLogic.CHUNK_BYTES).toBe(true)
			total += #c
		end
		t.expect(total).toBe(400)
	end)

	t.test("ANL-01: appendTo reports new, append, dup, full and ahead", function()
		local chunk = events(5, 0)
		local page, st = JournalLogic.appendTo(nil, U, 1, chunk, "b1")
		t.expect(st).toBe("new")
		local again, st2 = JournalLogic.appendTo(page, U, 1, chunk, "b1")
		t.expect(st2).toBe("dup")
		t.expect(again).toBe(nil)
		local more, st3 = JournalLogic.appendTo(page, U, 1, events(5, 10), "b2")
		t.expect(st3).toBe("append")
		t.expect(#more.e).toBe(10)
		local fullPage = { v = 1, u = U, pn = 1, e = events(JournalLogic.PAGE_EVENTS, 0), b = {} }
		local _, st4 = JournalLogic.appendTo(fullPage, U, 1, events(1, 0), "b3")
		t.expect(st4).toBe("full")
		local _, st5, ahead = JournalLogic.appendTo({ v = 1, u = U, pn = 9, e = {}, b = {} }, U, 1, chunk, "b4")
		t.expect(st5).toBe("ahead")
		t.expect(ahead).toBe(9)
		-- an older page of the ring is replaced by the new one
		local replaced, st6 =
			JournalLogic.appendTo({ v = 1, u = U, pn = 1, e = events(3, 0), b = {} }, U, 9, chunk, "b5")
		t.expect(st6).toBe("new")
		t.expect(replaced.pn).toBe(9)
		t.expect(#replaced.e).toBe(5)
	end)

	t.test("ANL-01: pages roll, the ring keeps the newest 8 and every page stays under its limits", function()
		local port = StorePort.memory("J")
		local pn = 1
		local stored = 0
		for i = 1, 20 do
			local ok, nextPn, n = JournalStore.append(port, U, pn, events(300, i * 1000), `job.{i}`)
			t.expect(ok).toBe(true)
			pn = nextPn
			stored += n
		end
		t.expect(stored).toBe(6000)
		t.expect(pn).toBe(10)
		local pages = allStored(port, U)
		t.expect(#pages).toBe(JournalLogic.SLOTS)
		for _, page in pages do
			t.expect(#page.e <= JournalLogic.PAGE_EVENTS).toBe(true)
			t.expect(JournalLogic.size(page) <= JournalLogic.PAGE_BYTES + JournalLogic.CHUNK_BYTES).toBe(true)
			t.expect(page.u).toBe(U)
		end
		-- page 1 and 2 were overwritten by pages 9 and 10
		local ok1, p1 = JournalStore.readPage(port, U, 1)
		t.expect(ok1).toBe(true)
		t.expect(p1).toBe(nil)
		t.expect(JournalStore.readPn(port, U)).toBe(10)
	end)

	t.test("ANL-01: a retried append is stored once; a failed write reports what was stored", function()
		local port = StorePort.memory("J")
		local evs = events(400, 0) -- 3 chunks
		port.failNext(0)
		local ok, pn, n = JournalStore.append(port, U, 1, evs, "job.1")
		t.expect(ok).toBe(true)
		t.expect(n).toBe(400)
		local ok2, _, n2 = JournalStore.append(port, U, pn, evs, "job.1") -- the same batch again
		t.expect(ok2).toBe(true)
		t.expect(n2).toBe(400)
		local count = 0
		for _, page in allStored(port, U) do
			count += #page.e
		end
		t.expect(count).toBe(400)
		-- a store that fails: nothing stored, the caller keeps the events
		local port2 = StorePort.memory("J2")
		port2.failNext(1)
		local ok3, _, n3 = JournalStore.append(port2, U, 1, evs, "job.2")
		t.expect(ok3).toBe(false)
		t.expect(n3).toBe(0)
		local ok4, _, n4 = JournalStore.append(port2, U, 1, evs, "job.2")
		t.expect(ok4).toBe(true)
		t.expect(n4).toBe(400)
	end)

	t.test("ANL-02: the trade index deduplicates by id, keeps both sides and caps at 5000", function()
		local port = StorePort.memory("J")
		t.expect(JournalStore.indexTrade(port, 1, { id = "t1", at = 10, w = 2, s = "committed" })).toBe(true)
		t.expect(JournalStore.indexTrade(port, 2, { id = "t1", at = 10, w = 1, s = "committed" })).toBe(true)
		JournalStore.indexTrade(port, 1, { id = "t1", at = 10, w = 2, s = "committed" })
		local _, a = JournalStore.readIndex(port, 1)
		local _, b = JournalStore.readIndex(port, 2)
		t.expect(#a.ids).toBe(1)
		t.expect(a.ids[1].w).toBe(2)
		t.expect(b.ids[1].w).toBe(1)
		local idx = nil
		for i = 1, JournalLogic.TRADE_INDEX_MAX + 7 do
			idx = JournalLogic.indexAdd(idx, 1, { id = `t{i}`, at = i, w = 2, s = "committed" })
		end
		t.expect(#idx.ids).toBe(JournalLogic.TRADE_INDEX_MAX)
		t.expect(idx.dropped).toBe(7)
		t.expect(idx.ids[1].id).toBe("t8")
	end)

	t.test("ANL-01: the admin query filters by kind and time and pages newest first", function()
		local page1 = { v = 1, u = U, pn = 1, b = {}, e = {} }
		local page2 = { v = 1, u = U, pn = 2, b = {}, e = {} }
		for i = 1, 60 do
			table.insert(page1.e, JournalLogic.event(i, if i % 2 == 0 then "coins" else "zone", { i = i }))
		end
		for i = 61, 100 do
			table.insert(page2.e, JournalLogic.event(i, "buy", { i = i }))
		end
		local out, total = JournalLogic.query({ page2, page1 }, { limit = 10 })
		t.expect(total).toBe(100)
		t.expect(#out).toBe(10)
		t.expect(out[1].t).toBe(100)
		t.expect(out[10].t).toBe(91)
		local second = JournalLogic.query({ page1, page2 }, { offset = 10, limit = 10 })
		t.expect(second[1].t).toBe(90)
		local coins, nCoins = JournalLogic.query({ page1, page2 }, { kinds = { coins = true }, limit = 200 })
		t.expect(nCoins).toBe(30)
		for _, e in coins do
			t.expect(e.k).toBe("coins")
		end
		local _, nRange = JournalLogic.query({ page1, page2 }, { from = 50, to = 70 })
		t.expect(nRange).toBe(21)
	end)
end
