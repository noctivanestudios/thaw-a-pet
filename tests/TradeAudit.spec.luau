--!strict
-- ANL-02. Commit real cards through TradeJournal with independent memory copies
-- for the decision, each pending save and each player's trade index.
local Data = game:GetService("ServerScriptService").Server.Data
local Pets = require(game:GetService("ReplicatedStorage").Shared.Config.Pets) :: any
local Provenance = require(Data.PetProvenance) :: any
local Registry = require(Data.PetReg) :: any
local Trade = require(Data.TradeJournal) :: any
local Logic = require(Data.JournalLogic) :: any
local Store = require(Data.JournalStore) :: any
local Ports = require(Data.StorePort) :: any
local Candidate = require(script.Parent.TradeLedgerCandidate)
local Http = game:GetService("HttpService")
local USERS = { 78101, 78102 }
local NOW = 1800000000
local ID = "aaaabbbb-0000-4000-8000-000000000123"
local JOB = "deaddead-0000-4000-8000-000000000456"

local function guid(i: number): string
	return string.format("aaaabbbb-0000-4000-8000-%012d", i)
end

local function scenario(hops: number, distinct: boolean?)
	local port = Ports.memory("ledger")
	local profiles: { [number]: any } = {}
	local backup: { [number]: any } = {}
	local parties = {}
	for side, uid in USERS do
		local offered = {}
		local pets = {}
		for i = 1, 6 do
			local id = guid(side * 10 + i)
			local pet = {
				id = id,
				sp = Pets.list[i].id,
				sz = 1.25,
				va = "normal",
				stars = 3,
				sk = 8,
				src = if hops == 0 then "thaw" else "trade",
				at = NOW - i,
				zn = "lobby",
				pv = Provenance.origin("thaw", NOW - 1000, "lobby", JOB),
			}
			for hop = 1, hops do
				pet.pv = Provenance.hop(pet, guid(1000 + i * 10 + hop + (if distinct then 100 * side else 0)))
			end
			pets[id] = pet
			table.insert(offered, id)
		end
		profiles[uid] = { pets = pets, exhibit = {}, followers = {}, album = {}, stats = {}, pendingTrade = "" }
		table.insert(parties, { userId = uid, give = offered, name = "Test" .. side, uname = "User" .. side })
	end
	local decision: any = nil
	local env: any = {
		cap = 500,
		profile = function(uid: number)
			return profiles[uid]
		end,
		now = function()
			return NOW
		end,
		step = function() end,
		save = function() end,
		budgetOk = function()
			return true
		end,
		discover = function()
			return false
		end,
		meta = function()
			return { job = JOB, place = 1234567890, ch = "dev" }
		end,
		value = function(rec: any)
			return 123.456, Pets.byId[rec.sp].rarity
		end,
		index = function(users: { number }, id: string, at: number)
			for side, uid in users do
				assert(Store.indexTrade(port, uid, { id = id, at = at, w = users[3 - side], s = "open" }))
			end
			return true
		end,
		savePending = function(users: { number })
			local ok = {}
			for _, uid in users do
				backup[uid] = Ports.deepCopy(profiles[uid])
				ok[uid] = true
			end
			return ok
		end,
		decide = function(_id: string, proposed: any)
			if not decision then
				decision = Ports.deepCopy(proposed)
				-- Committed, but the acknowledgement was lost.
				return nil, nil
			end
			return decision.state, Ports.deepCopy(decision)
		end,
	}
	local outcome = Trade.commit(env, ID, parties)
	assert(outcome.result == "unknown", outcome.reason)
	assert(decision.state == "committed", "expected a durable commit")
	return port, env, decision, backup
end

return function(t: any)
	local function transfer(value: any): any
		return Http:JSONDecode(Http:JSONEncode(value))
	end

	local function checkRoundTrip(ledger: any, label: string)
		local snapshot = Ports.deepCopy(ledger)
		local encoded, why, bytes = Candidate.encode(ledger)
		print("ANL-02 candidate", label, Logic.size(ledger), bytes, why or "fits")
		assert(encoded, why or "missing envelope")
		t.expect(Trade.isLedger(encoded)).toBe(false)
		t.expect(Logic.size(encoded) < 4096).toBe(true)
		local decoded, err = Candidate.decode(transfer(encoded))
		t.expect(err).toBe(nil)
		t.expect(decoded).toEqual(snapshot)
		t.expect(ledger).toEqual(snapshot)
		return decoded
	end

	for _, distinct in { false, true } do
		local label = if distinct then "72 distinct hop IDs" else "36 shared hop IDs"
		t.test("ANL-02 candidate JSON roundtrip and actual two-side recovery with " .. label, function()
			local _, env, decision, profiles = scenario(6, distinct)
			local restored = checkRoundTrip(decision, label)
			local replay = table.clone(env)
			replay.decide = function()
				return restored.state, Ports.deepCopy(restored)
			end
			for _, uid in USERS do
				local expected = Ports.deepCopy(profiles[uid])
				local accepted, result = Trade.recover(env, expected, uid)
				assert(accepted and result == "applied", "original recovery")
				local ok, kind = Trade.recover(replay, profiles[uid], uid)
				t.expect(ok and kind).toBe("applied")
				t.expect(profiles[uid]).toEqual(expected)
				local _, nextKind = Trade.recover(replay, profiles[uid], uid)
				t.expect(nextKind).toBe("none")
			end
		end)
	end

	t.test("ANL-02 candidate keeps optional fields, voucher sides, revert metadata, exact IDs and times", function()
		local _, _, ledger = scenario(6)
		ledger.id = ID .. "-R2"
		ledger.m = {
			job = JOB,
			ch = "dev",
			place = 91425961797923,
			admin = 12094198501,
			adminName = "Admin",
			reason = "Перевірка",
			revert = ID,
		}
		ledger.a.vg = { festival = 7 }
		ledger.b.vg = { heater = 3 }
		table.remove(ledger.a.give)
		table.remove(ledger.b.give)
		local one = ledger.a.give[1]
		one.id = "legacy-739"
		one.pv.k = ID .. "-2-1"
		one.pv.a = string.upper(ID)
		one.pv.p = { guid(1), guid(2), guid(3), guid(4) }
		one.pv.tr = { guid(1) .. "-R1", guid(2) .. "-R3", ID, string.upper(ID) }
		one.pv.h = 987654321
		one.pv.t, one.ot = 1734567891, 1755555555
		one.sz, one.inc = 1.234567, 123456789.12
		one.zn, one.ra = nil, nil
		ledger.b.give[1].pv = nil
		ledger.b.give[2].pv = { o = "legacy", t = 0 }
		checkRoundTrip(ledger, "mixed audit fields")
	end)

	t.test("ANL-02 candidate preserves v1/v2 reads and rejects unsupported fields and dangling references", function()
		local _, _, ledger = scenario(6)
		for _, v in { 1, 2 } do
			local legacy = Ports.deepCopy(ledger)
			legacy.v = v
			if v == 1 then
				for _, side in { legacy.a, legacy.b } do
					side.vg, side.vo = nil, nil
				end
			end
			t.expect((Candidate.decode(transfer(legacy)))).toEqual(legacy)
			local aborted = { v = v, state = "aborted", id = ID, at = NOW }
			t.expect((Candidate.decode(transfer(aborted)))).toEqual(aborted)
		end
		local encoded = assert(Candidate.encode(ledger))
		encoded.payload.a.give[1][12][6][1] = #encoded.dict + 1
		t.expect((Candidate.decode(encoded))).toBe(nil)
		encoded.format = "unknown"
		t.expect((Candidate.decode(encoded))).toBe(nil)
		local badTime = Ports.deepCopy(ledger)
		badTime.b.give[1].ot = NOW - 0.5
		t.expect((Candidate.encode(badTime))).toBe(nil)
		ledger.a.give[2].newField = "preserve"
		t.expect((Candidate.encode(ledger))).toBe(nil)
	end)

	t.test("ANL-02 packed case, revert suffixes and all tail bits survive JSON", function()
		local _, _, ledger = scenario(6, true)
		local offset = 0
		for _, side in { ledger.a, ledger.b } do
			for _, card in side.give do
				card.pv.tr, card.pv.h = {}, 0
				for _ = 1, 6 do
					local id = string.format("fbdcedfc-8ed0-49a1-aaa1-%012x", 100000 + offset)
					local tag = math.floor(offset / 4) % 8
					if tag >= 4 then
						id = string.upper(id)
					end
					if tag % 4 ~= 0 then
						id ..= "-R" .. tag % 4
					end
					card.pv = Provenance.hop(card, id)
					t.expect(Provenance.expand(card.pv.tr[#card.pv.tr])).toBe(id)
					offset += 1
				end
			end
		end
		checkRoundTrip(ledger, "case and revert tags")
		local wire = assert(Candidate.encode(ledger))
		local refs = wire.payload.a.give[1][12][6]
		t.expect(type(refs)).toBe("string")
		wire.payload.a.give[1][12][6] = string.sub(refs, 1, #refs - 1)
		t.expect((Candidate.decode(wire))).toBe(nil)
	end)

	t.test("ANL-02 an eight-transfer chain with old and candidate records retains the original owner trail", function()
		local _, _, ledger = scenario(0)
		local pet = ledger.a.give[1]
		local raw: { [string]: any } = {}
		local mixed: { [string]: any } = {}
		local last = ""
		for i = 1, 8 do
			local id = guid(9000 + i) .. (if i == 6 then "-R1" else "")
			ledger.id, ledger.at = id, NOW + i
			ledger.a.u, ledger.b.u = 100 + i, 101 + i
			ledger.a.give, ledger.b.give = { pet }, {}
			raw[id] = Ports.deepCopy(ledger)
			if i % 2 == 0 then
				local envelope = assert(Candidate.encode(ledger))
				mixed[id] = transfer(envelope)
				t.expect((Registry.transfer(mixed[id], pet.id))).toBe(nil)
			else
				mixed[id] = transfer(ledger)
			end
			last = id
			pet.pv = Provenance.hop(pet, id)
		end
		local original = Registry.chain(pet.id, last, function(id: string)
			return raw[id]
		end, 10)
		local restored = Registry.chain(pet.id, last, function(id: string)
			return assert(Candidate.decode(mixed[id]))
		end, 10)
		t.expect(#restored.hops).toBe(8)
		t.expect(restored.hops[8].from).toBe(101)
		t.expect(restored.hops[1].to).toBe(109)
		t.expect(restored.hops[3].id).toBe(guid(9006) .. "-R1")
		t.expect(restored).toEqual(original)
	end)

	t.test("ANL-02 complete ancestry fits the fixture and larger records refuse storage without truncation", function()
		local _, _, ledger = scenario(6, true)
		for i, side in { ledger.a, ledger.b } do
			for j, card in side.give do
				local parents = {}
				for k = 1, 4 do
					table.insert(parents, guid(5000 + i * 1000 + j * 10 + k))
				end
				local pv = Provenance.origin("evolve", NOW - 500, "lobby", JOB, parents)
				pv.tr, pv.h = card.pv.tr, 6
				card.pv = pv
			end
		end
		local original = Ports.deepCopy(ledger)
		local encoded, why, bytes = Candidate.encode(ledger)
		print("ANL-02 candidate 72 distinct hops plus 48 parents", Logic.size(ledger), bytes, why or "fits")
		assert(encoded, why or "missing envelope")
		t.expect((Candidate.decode(transfer(encoded)))).toEqual(original)
		t.expect(ledger).toEqual(original)
		t.expect((Candidate.decode(transfer(ledger)))).toEqual(original)
		ledger.m.reason = ""
		local _, _, baseSize = Candidate.encode(ledger)
		local padding = 4095 - assert(baseSize, "missing size")
		assert(padding >= 0 and padding < 200, "boundary padding")
		ledger.m.reason = string.rep("x", padding)
		local under = assert(Candidate.encode(ledger))
		t.expect(Logic.size(under)).toBe(4095)
		t.expect((Candidate.decode(transfer(under)))).toEqual(ledger)
		ledger.m.reason ..= "x"
		local tooBig, _, threshold = Candidate.encode(ledger)
		t.expect(tooBig).toBe(nil)
		t.expect(threshold).toBe(4096)
		ledger.m.reason = string.rep("x", 200)
		local refused, reason, exceeded = Candidate.encode(ledger)
		print("ANL-02 candidate with extra audit text", Logic.size(ledger), exceeded, reason)
		t.expect(refused).toBe(nil)
		t.expect(reason).toBe("over budget")
		t.expect(ledger.m.reason).toBe(string.rep("x", 200))
	end)

	for _, hops in { 0, 6 } do
		t.test(
			"ANL-02 both indexes and all 12 cards survive ambiguous commit with " .. hops .. " prior hops",
			function()
				local port, env, decision, backup = scenario(hops)
				t.expect(decision.m).toEqual({ job = JOB, place = 1234567890, ch = "dev" })
				for side, record in { decision.a, decision.b } do
					t.expect(record.un).toBe("User" .. side)
					t.expect(#record.give).toBe(6)
					for i, rec in record.give do
						t.expect(rec.src).toBe(if hops == 0 then "thaw" else "trade")
						t.expect(rec.ot).toBe(NOW - i)
						t.expect(rec.ra).toBe(Pets.list[i].rarity)
						t.expect(rec.inc).toBe(123.46)
						t.expect(rec.pv.h).toBe(hops)
					end
				end
				local bytes = Logic.size(decision)
				print("ANL-02 full ledger JSON bytes", hops, bytes)
				if hops == 0 then
					t.expect(bytes < 4096).toBe(true)
				end
				for side, uid in USERS do
					local other = USERS[3 - side]
					local alive = backup[uid]
					local _, before = Store.readIndex(port, uid)
					t.expect(before.ids).toEqual({ { id = ID, at = NOW, w = other, s = "open" } })
					local ok, result, res = Trade.recover(env, alive, uid)
					t.expect(ok).toBe(true)
					t.expect(result).toBe("applied")
					t.expect(res.entry.with).toBe(other)
					t.expect(#res.added).toBe(6)
					t.expect(#res.removed).toBe(6)
					t.expect(#res.removedCards).toBe(6)
					for i, outgoing in res.removedCards do
						t.expect(outgoing.id).toBe(res.removed[i])
						t.expect(Logic.petOut(outgoing, "trade", ID)).toEqual({
							id = guid(side * 10 + i),
							sp = Pets.list[i].id,
							sz = 1.25,
							va = "normal",
							st = 3,
							sk = 8,
							how = "trade",
							tr = ID,
						})
					end
					for _, rec in res.added do
						t.expect(rec.pv.h).toBe(hops + 1)
					end
					for _ = 1, 2 do
						assert(
							Store.indexTrade(
								port,
								uid,
								{ id = res.entry.id, at = res.entry.at, w = res.entry.with, s = "committed" }
							)
						)
					end
					local _, again = Trade.recover(env, alive, uid)
					t.expect(again).toBe("none")
					t.expect(alive.stats.trades).toBe(1)
					local _, index = Store.readIndex(port, uid)
					t.expect(index.ids).toEqual({ { id = ID, at = NOW, w = other, s = "committed" } })
				end
			end
		)
	end

	t.test("ANL-02 delayed decisions record the final index state or failed attempt on both recovery paths", function()
		local ok, fs = pcall(require :: any, "@lune/fs")
		if not ok then
			t.skip("source review uses the offline runner")
		end
		local source = string.gsub(fs.readFile("src/server/Systems/Trade.luau"), "%-%-[^\n]*", "")
		local close = assert(string.match(source, "local function close%((.-)\nend"))
		t.expect(string.find(close, '"tradeTry"', 1, true) ~= nil).toBe(true)
		local applied = assert(string.match(source, "local function journalApplied%((.-)\nend"))
		t.expect(string.find(applied, "Journal.petOut(", 1, true) ~= nil).toBe(true)
		t.expect(string.find(applied, "if load then%s*Journal%.petIn%(") ~= nil).toBe(true)
		for _, marker in { "local function resolveLater", "function Trade.settle" } do
			local at = assert(string.find(source, marker, 1, true))
			local stop = assert(string.find(source, "\nend", at, true))
			local body = string.sub(source, at, stop)
			t.expect(string.find(body, "Journal.indexOne(", 1, true) ~= nil).toBe(true)
			t.expect(string.find(body, '"tradeTry"', 1, true) ~= nil).toBe(true)
		end
	end)
end
