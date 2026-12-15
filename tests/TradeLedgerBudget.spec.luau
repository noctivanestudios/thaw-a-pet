--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local Http = game:GetService("HttpService")
local Trade = require(Data.TradeJournal) :: any
local Pv = require(Data.PetProvenance) :: any
local Registry = require(Data.PetReg) :: any
local Port = require(Data.StorePort) :: any
local Logic = require(Data.JournalLogic) :: any
local Witness = require(script.Parent.TradeLedgerFixture)
local Candidate = require(script.Parent.TradeLedgerCandidate)

return function(t: any)
	t.test("ANL-02 six evolved pets per side with six prior transfers exceed the old readers' minimum", function()
		local w = Witness()
		local original = w.ledger
		assert(Trade.isLedger(original) and not Trade.hasVouchers(original), "ordinary 6+6")
		local projected = Port.deepCopy(original)
		-- Stronger bound than a migration to V1. Omit even the envelope, time and sides.
		local required = {}
		local references: { [string]: boolean } = {}
		local count = 0
		for _, side in { projected.a, projected.b } do
			t.expect(#side.give).toBe(6)
			for _, r in side.give do
				assert(Pv.valid(r.pv) and r.pv.h == 6 and #r.pv.tr == 6 and #r.pv.p == 3, "evolved provenance")
				for _, ids in { r.pv.p, r.pv.tr } do
					for _, ref in ids do
						assert(#ref == 23 and #Pv.expand(ref) == 36 and not references[ref], "distinct packed UUIDs")
						references[ref] = true
						count += 1
					end
				end
				-- Only values the existing contract has to carry unchanged. No inc, src, ot,
				-- ra, zn, va, stars, sz or sk charged, even though recovery and support need them.
				table.insert(
					required,
					{ id = r.id, sp = r.sp, pv = { o = r.pv.o, t = r.pv.t, h = r.pv.h, p = r.pv.p, tr = r.pv.tr } }
				)
			end
			-- V1 remains readable for a trade that contains no vouchers.
			side.vo, side.vg = nil, nil
		end
		projected.v = 1
		t.expect(count).toBe(108)
		local v1 = Http:JSONDecode(Http:JSONEncode(projected))
		assert(Trade.isLedger(v1), "V1 must be readable")
		local lower = Logic.size(required)
		local _, why, bytes = Candidate.encode(original)
		print(
			"ANL-02 evolved witness: V2 / V1 / required subset / experimental",
			Logic.size(original),
			Logic.size(v1),
			lower,
			bytes,
			why or "fits"
		)
		-- This documents a lower bound for these readers, not a production size pass.
		assert(lower >= 4096 and Logic.size(v1) > lower, "review old-reader bound if ID or card representation changes")
		for _, u in { w.a, w.b } do
			local pending = Port.deepCopy(w.backup[u])
			local env: any = {
				now = function()
					return w.now
				end,
				discover = function()
					return false
				end,
				decide = function()
					return v1.state, Port.deepCopy(v1)
				end,
			}
			local ok, status = Trade.recover(env, pending, u)
			assert(ok and status == "applied", "V1 recovery")
			t.expect(pending).toEqual(w.profiles[u])
			t.expect(select(2, Trade.recover(env, pending, u))).toBe("none")
			for id, pet in pending.pets do
				local chain = Registry.chain(id, v1.id, function(trade: string)
					return if trade == v1.id then v1 else w.read(trade)
				end, 8)
				assert(
					#chain.hops == 7 and not chain.issue and not chain.nextId and chain.hops[1].to == u,
					"full chain"
				)
				assert(
					chain.origin.o == "evolve" and #chain.origin.p == 3 and pet.pv.h == 7 and #pet.pv.tr == 6,
					"ancestor"
				)
			end
		end
	end)
end
