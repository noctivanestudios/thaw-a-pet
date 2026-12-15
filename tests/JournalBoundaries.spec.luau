--!strict
-- ANL-01 / ANL-02 storage boundaries exercised through the server's memory port.
local Data = game:GetService("ServerScriptService").Server.Data
local Logic = require(Data.JournalLogic) :: any
local Store = require(Data.JournalStore) :: any
local Ports = require(Data.StorePort) :: any
local UID = 78101

local function pages(port: any): { any }
	local ok, head = Store.readHead(port, UID)
	assert(ok, "head unavailable")
	local out = {}
	for _, hp in Logic.pagesOf(head) do
		local read, page = Store.readPage(port, UID, hp.pn)
		assert(read and page, "listed page missing")
		table.insert(out, page)
	end
	return out
end

local function entry(at: number, id: string?, state: string?): any
	return { id = id or tostring(at), at = at, w = 78102, s = state or "committed" }
end

return function(t: any)
	t.test("ANL-01 a failed head write retries the hidden page with no duplicate event", function()
		local port = Ports.memory("head")
		local update = port.update
		local offline = true
		port.update = function(key: string, fn: any, u: number?)
			if offline and key == Logic.headKey(UID) then
				return false
			end
			return update(key, fn, u)
		end
		local events = { Logic.event(1, "join", { job = "local" }) }
		local ok, pn, stored = Store.append(port, UID, 1, events, "batch")
		t.expect(ok).toBe(false)
		t.expect(stored).toBe(0)
		offline = false
		t.expect((Store.append(port, UID, pn, events, "batch"))).toBe(true)
		local result, n = Logic.query(pages(port), {})
		t.expect(n).toBe(1)
		t.expect(result[1].k).toBe("join")
	end)

	t.test("ANL-01 an ambiguous first page write remains visible on replay", function()
		local port = Ports.memory("commit")
		local update = port.update
		local lost = true
		port.update = function(key: string, fn: any, u: number?)
			local ok = update(key, fn, u)
			if lost and key == Logic.pageKey(UID, 0) then
				lost = false
				return false
			end
			return ok
		end
		local events = { Logic.event(2, "trade", { id = "id1" }) }
		t.expect((Store.append(port, UID, 1, events, "batch"))).toBe(false)
		t.expect((Store.append(port, UID, 1, events, "batch"))).toBe(true)
		local _, total = Logic.query(pages(port), { kinds = { trade = true } })
		t.expect(total).toBe(1)
	end)

	t.test("ANL-01 page rollover includes the next batch marker in 48000 JSON bytes", function()
		local page: any = { v = 1, u = UID, pn = 1, b = { "first" }, e = {} }
		local chunk = { Logic.event(2, "trade", { id = "id1" }) }
		while Logic.size(page) + Logic.size(chunk) + 220 < 48000 do
			table.insert(page.e, Logic.event(1, "admin", { a = string.rep("x", 120) }))
		end
		local last = Logic.event(1, "admin", { a = "", b = "" })
		table.insert(page.e, last)
		local room = 48000 - Logic.size(page) - Logic.size(chunk)
		assert(room >= 0 and room <= 240, tostring(room))
		last.d.a = string.rep("a", math.min(120, room))
		last.d.b = string.rep("b", math.max(room - 120, 0))
		local nextPage, status = Logic.appendTo(page, UID, 1, chunk, string.rep("y", 36) .. ".2.1")
		t.expect(status).toBe("full")
		t.expect(nextPage).toBe(nil)
	end)

	t.test("ANL-01 UTF-8 data stays valid across the string limit", function()
		local value = string.rep("q", 119) .. "їі"
		local clean = Logic.event(1, "admin", { before = value })
		t.expect((utf8.len(clean.d.before))).toBe(120)
		t.expect(clean.d.before).toBe(string.rep("q", 119) .. "ї")
		local item = Logic.event(1, "itemIn", Logic.purchaseItem("gift", value))
		t.expect(Logic.purchaseRef(item)).toBe(value)
		local invalid = string.char(255)
		t.expect(Logic.sanitize({ [invalid] = "invalid key", bad = invalid, keep = true })).toEqual({ keep = true })
	end)

	t.test("ANL-01 a single oversized payload reports one gap and leaves the next event searchable", function()
		local port = Ports.memory("oversize")
		local fields = table.create(24, table.create(24, string.rep("x", 120)))
		local bad = Logic.event(1, "admin", { before = fields })
		assert(Logic.size(bad) > 48000, "payload must exceed one page")
		local good = Logic.event(2, "buy", { r = "receipt" })
		local chunks = Logic.split({ bad, good })
		for _, chunk in chunks do
			t.expect(Logic.size(chunk) <= 16000).toBe(true)
		end
		assert(Store.append(port, UID, 1, { bad, good }, "oversize"))
		local result, n = Logic.query(pages(port), {})
		t.expect(n).toBe(2)
		t.expect(result[1]).toEqual(good)
		t.expect(result[2].k).toBe("gap")
		t.expect(result[2].d.n).toBe(1)
	end)

	t.test("ANL-01 filter newest first across tied times and ring slots, with inclusive bounds", function()
		local port = Ports.memory("search")
		for pn = 1, 10 do
			local rows = {
				Logic.event(500, "buy", { r = "receipt" .. pn }),
				Logic.event(499, "trade", { id = pn }),
				Logic.event(500, "tradeTry", { r = "busy", id = pn }),
				Logic.event(501, "trade", { id = pn }),
			}
			assert(Store.append(port, UID, pn, rows, "window" .. pn))
		end
		local stored = pages(port)
		t.expect(#stored).toBe(8)
		local first, total =
			Logic.query(stored, { kinds = { buy = true, tradeTry = true }, from = 500, to = 500, limit = 3 })
		t.expect(total).toBe(16)
		t.expect(first[1].d.id).toBe(10)
		t.expect(first[2].d.r).toBe("receipt10")
		t.expect(first[3].d.id).toBe(9)
		local last = Logic.query(stored, { kinds = { buy = true, tradeTry = true }, offset = 15 })
		t.expect(#last).toBe(1)
		t.expect(last[1].d.r).toBe("receipt3")
		local none, count = Logic.query(stored, { from = 501, to = 500 })
		t.expect(#none).toBe(0)
		t.expect(count).toBe(0)
	end)

	t.test("ANL-02 a late recovery cannot evict a newer trade at the 5000 id limit", function()
		local index: any = { ids = {} }
		for i = 2, 5001 do
			table.insert(index.ids, entry(i))
		end
		local changed = Logic.indexAdd(index, UID, entry(1))
		t.expect(#changed.ids).toBe(5000)
		t.expect(changed.ids[1].at).toBe(2)
		t.expect(changed.ids[5000].at).toBe(5001)
	end)

	t.test("ANL-02 out-of-order decisions retain trade time order and cannot reopen a commit", function()
		local index = Logic.indexAdd(nil, UID, entry(123, "late"))
		index = Logic.indexAdd(index, UID, entry(121, "prior"))
		index = Logic.indexAdd(index, UID, entry(123, "late", "open"))
		t.expect(#index.ids).toBe(2)
		t.expect(index.ids[2]).toEqual(entry(123, "late"))
		t.expect(index.ids[1]).toEqual(entry(121, "prior"))
	end)
end
