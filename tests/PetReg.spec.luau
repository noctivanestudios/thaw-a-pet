--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local Reg = require(Data.PetReg) :: any
local Pv = require(Data.PetProvenance) :: any
local Port = require(Data.StorePort) :: any
local Http = game:GetService("HttpService")
local function guid(i: number): string
	return string.format("af34d673-6301-4ca0-8ce6-6212fd21%04d", i)
end
return function(t: any)
	t.test("SAFE-07 each origin survives three transfers and a reversal", function()
		for _, source in { "thaw", "core", "comet", "great", "evolve", "admin" } do
			local card: any = {
				id = guid(13),
				pv = Pv.origin(source, 100, "forge", guid(42), { guid(21), guid(22), guid(23) }, "audit-id"),
			}
			local ledgers: any = {}
			for i, id in { guid(1), guid(2), guid(3), guid(3) .. "-R1" } do
				local r = if i == 4 then 3 else i + 1
				ledgers[id] = {
					id = id,
					state = "committed",
					a = { u = i, give = { table.clone(card) } },
					b = {
						u = r,
						give = {},
					},
					at = 100 + i,
				}
				card.pv = Pv.hop(card, id)
				t.expect(Pv.valid(card.pv)).toBe(true)
				t.expect(card.pv.h).toBe(i)
				t.expect(Pv.expand(card.pv.tr[i])).toBe(id)
				t.expect(#Http:JSONEncode(card.pv) <= 320).toBe(true)
			end
			local result = Reg.chain(card.id, guid(3) .. "-R1", function(id: string)
				return ledgers[id]
			end, 6)
			t.expect(#result.hops).toBe(4)
			t.expect(result.hops[1].to).toBe(3)
			t.expect(result.origin.o).toBe(source)
			if source == "evolve" then
				t.expect(Pv.expand(result.origin.p[2])).toBe(guid(22))
			end
			if source == "admin" then
				t.expect(result.origin.a).toBe("audit-id")
			end
		end
	end)
	t.test("SAFE-07 same incident in scan and ledger scores once, including retries", function()
		local take = Reg.incidents(2)
		local entry, fresh, holder = take("T1", "a", 1, 2)
		t.expect(fresh and holder).toBe(true)
		entry.caseId = "c1"
		local again, second, extra = take("T1", "a", 1, 2)
		t.expect(again.caseId).toBe("c1")
		t.expect(second or extra).toBe(false)
		local third, score, freeze = take("T1", "a", 1, 3)
		t.expect(third.caseId).toBe("c1")
		t.expect(not score and freeze).toBe(true)
		t.expect(select(2, take("T1", "b", 1, 2))).toBe(true)
		t.expect(select(2, take("T2", "a", 1, 2))).toBe(true)
		t.expect(select(2, take("T1", "a", 1, 2))).toBe(true)
	end)
	t.test("SAFE-07 copied provenance at the right hop cannot replace the true holder", function()
		local port = Port.memory("reg-diverged")
		local pet: any = { id = guid(3), pv = { o = "thaw", t = 7, h = 1, tr = { guid(1) } } }
		local first = Reg.job(pet, guid(1), 8, "trade", 1)
		local conflict = nil :: any
		local function read(id: string): any
			return { id = id, state = "committed", a = { u = 1, give = { { id = pet.id } } }, b = { u = 2, give = {} } }
		end
		local q = Reg.queue(port, function(_job: any, prev: any, status: string)
			conflict = { prev.tr, status }
		end, function(_d: number, f: any)
			f()
		end, read)
		q(first)
		pet.pv = Pv.hop(pet, guid(2))
		q(Reg.job(pet, guid(2), 9, "trade", 3))
		t.expect(conflict[1]).toBe(guid(1))
		t.expect(conflict[2]).toBe("dupe")
		local _, row = port.get(first.key)
		t.expect(row.h).toBe(1)
		q(Reg.job(pet, guid(2), 9, "trade", 2))
		local _, nextRow = port.get(first.key)
		t.expect(nextRow.h).toBe(2)
	end)
	t.test("SAFE-07 canonical IDs and all revert keys round trip in a six-hop evolved record", function()
		local parents = { guid(10), guid(11), guid(12) }
		local pet: any = { id = guid(99), pv = Pv.origin("evolve", 1800000000, "observatory", guid(100), parents) }
		for i = 1, 9 do
			local id = if i % 2 == 0 then string.upper(guid(i)) else guid(i)
			if i > 6 then
				id ..= "-R" .. tostring(i - 6)
			end
			pet.pv = Pv.hop(pet, id)
			pet.pv = Pv.hop(pet, id)
			t.expect(Pv.expand(pet.pv.tr[#pet.pv.tr])).toBe(id)
			t.expect(pet.pv.h).toBe(i)
		end
		for i, p in pet.pv.p do
			t.expect(Pv.expand(p)).toBe(parents[i])
		end
		t.expect(#pet.pv.tr).toBe(6)
		t.expect(Pv.expand(pet.pv.tr[1])).toBe(string.upper(guid(4)))
		t.expect(#Http:JSONEncode(pet.pv) <= 320).toBe(true)
	end)
	t.test("SAFE-07 first, next, replay, divergent same-hop and removal tombstone", function()
		local row = { h = 1, tr = "first", at = 8, st = "trade" }
		local nextRow = { h = 2, tr = "next", at = 9, st = "trade" }
		local first, status = Reg.transform(nil, row)
		t.expect(status).toBe("first")
		local after, status2 = Reg.transform(first, nextRow)
		t.expect(status2).toBe("next")
		local same, replay = Reg.transform(after, nextRow)
		t.expect(same == nil and replay == "repeat").toBe(true)
		local invalid, why = Reg.transform(after, row)
		t.expect(invalid == nil and why == "dupe").toBe(true)
		local _, conflict = Reg.transform(after, { h = 2, tr = "alt", at = 10, st = "trade" })
		t.expect(conflict).toBe("dupe")
		local gone = Reg.transform(after, { h = 3, tr = "removal", at = 11, st = "remove" })
		local _, restored = Reg.transform(gone, { h = 4, tr = "again", at = 12, st = "trade" })
		t.expect(restored).toBe("dupe")
	end)
	t.test("SAFE-07 async ordered retries never stall the caller or advance before prior success", function()
		local port = Port.memory("registry-test")
		local pending: any = {}
		local alerts: any = {}
		local enqueue = Reg.queue(port, function(job: any, prev: any, status: string)
			table.insert(alerts, { job = job, prev = prev, status = status })
		end, function(delay: number, fn: any)
			table.insert(pending, { delay = delay, fn = fn })
		end)
		local pet: any = { id = guid(8), pv = { o = "thaw", h = 1, t = 4 } }
		port.failNext(3)
		enqueue(Reg.job(pet, guid(1), 4, "trade"))
		pet.pv.h = 2
		enqueue(Reg.job(pet, guid(2), 5, "trade"))
		enqueue(Reg.job(pet, guid(3), 6, "trade"))
		t.expect(#pending).toBe(1)
		for _, delay in { 0, 1, 3, 9, 0, 0 } do
			local op = table.remove(pending, 1) :: any
			t.expect(op.delay).toBe(delay)
			op.fn()
		end
		t.expect(#alerts).toBe(1)
		t.expect(alerts[1].status).toBe("dupe")
		t.expect(alerts[1].prev.tr).toBe(guid(2))
		local ok, r = port.get("R_" .. pet.id)
		t.expect(ok and r.h == 2 and r.tr == guid(2)).toBe(true)
	end)
	t.test("SAFE-07 a missing prior ledger delays just its pet and retries before the next transfer", function()
		local port = Port.memory("registry-lookup")
		local pending: any = {}
		local reads: any = {}
		local pet: any = { id = guid(88), pv = Pv.origin("thaw", 7) }
		local other: any = { id = guid(89), pv = Pv.origin("core", 7) }
		local enqueue = Reg.queue(port, function()
			error("unexpected conflict")
		end, function(delay: number, fn: any)
			table.insert(pending, { delay = delay, fn = fn })
		end, function(id: string): any
			table.insert(reads, id)
			if #reads == 1 then
				return nil
			end
			local giver = if id == guid(1) then 1 else 2
			return {
				id = if #reads == 2 then guid(99) else id,
				state = "committed",
				a = { u = giver, give = { { id = pet.id } } },
				b = { u = giver + 1, give = {} },
			}
		end)
		local function run(delay: number)
			local op = table.remove(pending, 1) :: any
			t.expect(op.delay).toBe(delay)
			op.fn()
		end
		for i = 1, 3 do
			pet.pv = Pv.hop(pet, guid(i))
			enqueue(Reg.job(pet, guid(i), 7 + i, "trade", i))
		end
		t.expect(#pending).toBe(1)
		run(0)
		other.pv = Pv.hop(other, guid(4))
		enqueue(Reg.job(other, guid(4), 10, "trade", 2))
		run(0) -- hop two cannot establish the giver yet
		run(0) -- the unrelated queue still runs
		t.expect(port.dump()["R_" .. pet.id].tr).toBe(guid(1))
		t.expect(port.dump()["R_" .. other.id].tr).toBe(guid(4))
		run(1)
		t.expect(port.dump()["R_" .. pet.id].tr).toBe(guid(1)) -- correct giver, wrong ledger
		run(3)
		t.expect(port.dump()["R_" .. pet.id].tr).toBe(guid(2))
		run(0)
		t.expect(port.dump()["R_" .. pet.id].tr).toBe(guid(3))
		t.expect(#pending).toBe(0)
		t.expect(table.concat(reads, ",")).toBe(table.concat({ guid(1), guid(1), guid(1), guid(2) }, ","))
	end)
	t.test("SAFE-07 transient misses on either conflict ledger still identify both offline holders", function()
		local probe = require(script.Parent.OfflinePetRegistry) :: any
		for _, id in { "none", "first", "second" } do
			local events = probe(t, id)
			t.expect(events.incidents).toBe(1)
			t.expect(events.receiver).toBe(9)
			t.expect(events.holders[8]).toBe(true)
			t.expect(events.holders[9]).toBe(true)
			t.expect(#events.audits).toBe(1)
			t.expect(events.audits[1].act.caseId).toBe("case-a")
			t.expect(events.audits[1].act.first).toBe("first")
			t.expect(events.audits[1].act.second).toBe("second")
			t.expect(events.calls).toBe(if id == "first" then 2 else 1)
			if id == "first" then
				t.expect(events.initialDelays).toBe(0)
				t.expect(events.initialOther).toBe(nil)
			end
		end
	end)
	t.test("SAFE-07 an unavailable prior ledger retries only within budget and protects the known holder", function()
		local probe = require(script.Parent.OfflinePetRegistry) :: any
		local events = probe(t, "first", "outage")
		t.expect(events.calls).toBe(1)
		t.expect(events.receiver).toBe(9)
		t.expect(events.initialOther).toBe(nil)
		t.expect(#events.audits).toBe(1)
		t.expect(table.concat(events.delays, ",")).toBe("1,3,9,30,60")
		t.expect(events.reads.first).toBe(6)
		t.expect(events.reads.second).toBe(1)
		t.expect(#events.warnings).toBe(1)
		t.expect(events.warnings[1]).toBe("[PetRegistry] unresolved ledger first pet")
	end)
	t.test("SAFE-07 a mismatched ledger cannot direct a review to an unrelated profile", function()
		local probe = require(script.Parent.OfflinePetRegistry) :: any
		for _, id in { "first", "second" } do
			local events = probe(t, id, "mismatch")
			t.expect(events.holders[99]).toBe(nil)
			t.expect(events.incidents).toBe(1)
			t.expect(events.receiver).toBe(9)
			t.expect(events.holders[8]).toBe(true)
		end
	end)
	t.test("SAFE-07 delayed ancestry lookup distinguishes a replay from a divergent branch", function()
		local probe = require(script.Parent.OfflinePetRegistry) :: any
		local replay = probe(t, "third", "ancestor")
		t.expect(replay.calls).toBe(0)
		local fork = probe(t, "third", "diverged")
		t.expect(fork.incidents).toBe(1)
		t.expect(fork.receiver).toBe(9)
		t.expect(fork.holders[10]).toBe(true)
	end)
	t.test("SAFE-07 paginated chain spans more than the six saved ids, identifies both parties and origin", function()
		local logs: any = {}
		local pet: any = { id = guid(10), pv = Pv.origin("admin", 7, nil, "", nil, "audit") }
		for i = 1, 9 do
			local id = guid(i)
			logs[id] = {
				id = id,
				state = "committed",
				at = i + 8,
				a = { u = i, give = { table.clone(pet) } },
				b = {
					u = i + 1,
					give = {},
				},
			}
			pet.pv = Pv.hop(pet, id)
		end
		local function read(id: string): any
			return logs[id]
		end
		local a = Reg.chain(pet.id, guid(9), read, 6)
		t.expect(#a.hops).toBe(6)
		t.expect(a.hops[1].to).toBe(10)
		t.expect(a.nextId).toBe(guid(3))
		local b = Reg.chain(pet.id, a.nextId, read, 6)
		t.expect(#b.hops).toBe(3)
		t.expect(b.hops[3].from).toBe(1)
		t.expect(b.origin.a).toBe("audit")
		t.expect(b.nextId == nil).toBe(true)
	end)
end
