--!strict
-- INV-02 AC3. A persisted pending receipt can outlive its server's journal flush.
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = game:GetService("ServerScriptService").Server
local Logic = require(Server.Data.JournalLogic)
local Migrate = require(Server.Data.Migrate)
local Pages = require(Server.Data.JournalStore)
local Store = require(Server.Data.StorePort)
local Receipts = require(Server.Systems.Receipts)
local Voucher = require(Shared.Logic.VoucherLogic)
local Products = require(Shared.Products)
local uid = 44
local now = os.time()

local function item(id: string, recovered: boolean?): Logic.Event
	return assert(Logic.event(now, "itemIn", Logic.purchaseItem("heatRush", id, recovered)))
end

return function(t: any)
	for _, flushed in { false, true } do
		t.test(`INV-02 one paid item after receipt crash, initial journal flushed={flushed}`, function()
			local p: any = { version = 6 }
			Migrate.run(p)
			Migrate.sanitize(p)
			local saved: any
			local port = Store.memory("receipt")
			local offer = table.clone(Products.byKey.heatRush)
			offer.id = 101
			local env: any = {
				offerForProduct = function()
					return offer
				end,
				playerFor = function()
					return { UserId = uid }
				end,
				profileFor = function()
					return p
				end,
				now = function()
					return now
				end,
				save = function(_player: any, confirm: any)
					saved = Store.deepCopy(p)
					return confirm(saved)
				end,
				handlers = {
					voucher = {
						apply = function(_player: any, d: any, o: any, entry: any)
							return Voucher.purchase(d, o.key, entry.at)
						end,
						after = function(_player: any, _d: any, _offer: any, _entry: any, id: string)
							if flushed then
								assert(Pages.append(port, uid, 1, { item(id) }, "initial"))
							end
						end,
					},
				},
			}
			local info = { PlayerId = uid, ProductId = 101, PurchaseId = "order1" }
			t.expect((Receipts.process(info, env))).toBe("PurchaseGranted")
			t.expect(p.vouchers.heatRush).toBe(1)
			t.expect(saved.vouchers.heatRush).toBe(nil)
			t.expect(saved.pendingGrants.order1.k).toBe("heatRush")
			local _, first = Pages.readPage(port, uid, 1)
			t.expect(first ~= nil).toBe(flushed)
			-- Neither rejoin keeps its applied profile. Each flush has a new batch id.
			for i = 1, 2 do
				p = Store.deepCopy(saved)
				local keys, ids = {}, {}
				Migrate.run(p)
				Migrate.sanitize(p, keys, ids)
				t.expect(keys).toEqual({ "heatRush" })
				t.expect(ids).toEqual({ "order1" })
				t.expect(p.vouchers.heatRush).toBe(1)
				t.expect(p.voucherStats.bought.heatRush).toBe(1)
				local join = assert(Logic.event(now, "join", { job = i }))
				local events = { join, item(ids[1], true) }
				for _ = 1, 2 do
					local ok, _, stored = Pages.append(port, uid, 1, events, `join-{i}`)
					assert(ok, "recovery append")
					t.expect(stored).toBe(2)
				end
			end
			local ok, page = Pages.readPage(port, uid, 1)
			assert(ok, "read recovery page")
			t.expect(#page.e).toBe(3)
			local seen = 0
			for _, ev in page.e do
				if ev.k == "itemIn" then
					seen += 1
					t.expect(ev.d.how).toBe("buy")
					t.expect(ev.d.ref).toBe("order1")
					t.expect(ev.d.origin).toBe("paid")
					t.expect(ev.d.n).toBe(1)
				end
			end
			t.expect(seen).toBe(1)
		end)
	end

	t.test("INV-02 recovery across pages preserves other origins, IDs and unrelated references", function()
		local port = Store.memory("pages")
		local prefix = string.rep("a", Logic.STRING_MAX)
		local id, distinct = prefix .. "00000001", prefix .. "00000002"
		local reads = 0
		local get = port.get
		port.get = function(key: string)
			reads += 1
			return get(key)
		end
		assert(Pages.append(port, uid, 1, { item(id) }, "original"))
		assert(Pages.append(port, uid, 2, { assert(Logic.event(now, "leave")) }, "later"))
		t.expect(reads).toBe(0)
		local unrelated = assert(Logic.event(now, "itemIn", { origin = "earned", ref = prefix, how = "admin" }))
		local batch = { item(id, true), item(distinct, true), unrelated, item(distinct, true) }
		assert(port.failNext, "memory port")(1)
		local ok, _, stored = Pages.append(port, uid, 2, batch, "retry")
		t.expect(ok).toBe(false)
		t.expect(stored).toBe(0)
		assert(Pages.append(port, uid, 2, batch, "retry"))
		t.expect(reads <= Logic.SLOTS + 1).toBe(true)
		local _, page = Pages.readPage(port, uid, 2)
		t.expect(#page.e).toBe(3)
		t.expect(Logic.purchaseRef(page.e[2])).toBe(distinct)
		t.expect(page.e[3]).toEqual(unrelated)
	end)

	t.test("INV-02 a late receipt flush between recovery read and append survives a page roll once", function()
		local port = Store.memory("interleaved")
		local get = port.get
		local late = false
		port.get = function(key: string)
			local ok, value = get(key)
			if not late then
				late = true
				local batch = { item("order1") }
				for _ = 2, Logic.PAGE_EVENTS do
					table.insert(batch, assert(Logic.event(now, "join")))
				end
				assert(Pages.append(port, uid, 1, batch, "late"))
			end
			return ok, value
		end
		local join = assert(Logic.event(now, "join", { job = "new" }))
		local ok, pn, stored = Pages.append(port, uid, 1, { item("order1", true), join }, "rejoin")
		assert(ok, "append with late receipt")
		t.expect(pn).toBe(2)
		t.expect(stored).toBe(2)
		local _, previous = Pages.readPage(port, uid, 1)
		t.expect(#previous.e).toBe(Logic.PAGE_EVENTS)
		t.expect(Logic.purchaseRef(previous.e[1])).toBe("order1")
		local _, page = Pages.readPage(port, uid, pn)
		t.expect(page.e).toEqual({ join })
	end)
end
