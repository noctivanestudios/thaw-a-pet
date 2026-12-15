--!strict
-- SHP-01 receipt ledger safety (docs/qa/2026-12-13-receipt-capacity.md, same-timestamp follow-up):
-- a PurchaseId that was granted is never granted again while Roblox may still redeliver it (inside
-- the 90-day retention), whatever the timestamps, their ties, the clock skew between servers, the
-- order receipts arrive in and the ledger capacity. Runs the real router (Systems/Receipts) and
-- PurchaseLogic with a fake store; no Studio needed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Products = require(Shared:WaitForChild("Products")) :: any
local PurchaseLogic = require(Shared.Logic:WaitForChild("PurchaseLogic")) :: any
local Receipts =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("Systems"):WaitForChild("Receipts")) :: any

local GRANTED, NOT_YET = "PurchaseGranted", "NotProcessedYet"
local USER = -9120
local ACTIVE_ID = 201 -- the festival voucher with a registered-looking id
local RETIRED_IDS = { starter = 202, charge = 203 }

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = deepCopy(v)
	end
	return out
end

-- One player, one profile and a store that keeps a deep copy of each confirmed save. `applied[id]`
-- counts how often the goods of a PurchaseId were applied on the current timeline.
local function world(): (any, any)
	local festival = table.clone(Products.byKey.festival)
	festival.id = ACTIVE_ID
	local state: any = {
		profile = { purchases = {}, pendingGrants = {}, tokens = 0 },
		player = { UserId = USER, Name = "fakeLedger" },
		clock = 1000000000,
		save = "ok", -- "ok", "refuse", "throw", "stale" or "late" (refused, but the write lands)
		applyOk = true,
		stored = nil :: any,
		applied = {} :: { [string]: number },
	}
	local env: any = {
		offerForProduct = function(id: number): any
			return if id == ACTIVE_ID then festival else nil
		end,
		retiredForProduct = function(id: number): any
			for key, rid in RETIRED_IDS do
				if rid == id then
					return Products.retiredByKey[key]
				end
			end
			return nil
		end,
		playerFor = function(uid: number): any
			return if uid == USER then state.player else nil
		end,
		profileFor = function(): any
			return state.profile
		end,
		save = function(_player: any, confirm: (any) -> boolean): boolean
			if state.save == "throw" then
				error("simulated save exception")
			elseif state.save == "refuse" then
				return false
			elseif state.save == "late" then
				state.stored = deepCopy(state.profile)
				return false
			elseif state.save == "stale" then
				return confirm({ purchases = {}, pendingGrants = {} })
			end
			state.stored = deepCopy(state.profile)
			return confirm(state.stored)
		end,
		handlers = {
			voucher = {
				apply = function(_player: any, p: any): boolean
					if not state.applyOk then
						return false
					end
					p.tokens += 1
					return true
				end,
				after = function(_player: any, _p: any, _offer: any, _entry: any, purchaseId: string)
					state.applied[purchaseId] = (state.applied[purchaseId] or 0) + 1
				end,
			},
		},
		now = function(): number
			return state.clock
		end,
		wait = function() end,
	}
	return env, state
end

local function receipt(purchaseId: string, productId: number?): { [string]: any }
	return { PurchaseId = purchaseId, PlayerId = USER, ProductId = productId or ACTIVE_ID, CurrencySpent = 149 }
end

-- `n` settled receipts saved by an earlier session, all at the same second.
local function settleTied(state: any, n: number, at: number)
	for i = 1, n do
		state.profile.purchases[string.format("old%03d", i)] = at
	end
	state.stored = deepCopy(state.profile)
end

-- A new server loads the stored copy and applies its pending grants. Goods applied on the discarded
-- timeline count again only if the stored copy still holds their grant as pending.
local function reload(env: any, state: any)
	state.profile = deepCopy(state.stored)
	for id in state.applied do
		state.applied[id] = if state.profile.pendingGrants[id] ~= nil then 0 else 1
	end
	Receipts.recover(env, state.player, USER, state.profile, true)
end

return function(t: any)
	t.test("same-timestamp ties: redelivering A after B never pays A twice (B active or retired)", function()
		local failures: { string } = {}
		local cases = 0
		for _, settled in { PurchaseLogic.MAX_RECEIPTS - 1, PurchaseLogic.MAX_RECEIPTS } do
			for _, b in { ACTIVE_ID, RETIRED_IDS.starter, RETIRED_IDS.charge } do
				cases += 1
				local env, state = world()
				settleTied(state, settled, state.clock)
				local dA = Receipts.process(receipt("A"), env)
				Receipts.process(receipt("B", b), env)
				local dA2, why = Receipts.process(receipt("A"), env)
				local once = if dA == GRANTED then 1 else 0
				local label = `{settled} settled, B product {b}`
				if (state.applied.A or 0) ~= once or state.profile.tokens ~= once then
					table.insert(failures, `{label}: A applied {state.applied.A or 0}, tokens {state.profile.tokens}`)
				elseif dA == GRANTED and why ~= "duplicate" then
					table.insert(failures, `{label}: redelivery {dA2} {why}`)
				else
					-- and after the next join
					reload(env, state)
					Receipts.process(receipt("A"), env)
					if (state.applied.A or 0) ~= once or state.profile.tokens ~= once then
						table.insert(failures, `{label} after reload: A applied {state.applied.A or 0}`)
					end
				end
			end
		end
		t.expect(cases).toBe(6)
		t.expect(`{#failures} failed: {table.concat(failures, "; ")}`).toBe("0 failed: ")
	end)

	t.test("a full ledger keeps every live receipt and closes product prompts until one expires", function()
		local env, state = world()
		settleTied(state, PurchaseLogic.MAX_RECEIPTS - 1, state.clock)
		state.clock += 1
		t.expect(select(2, Receipts.process(receipt("A"), env))).toBe("granted")
		t.expect(PurchaseLogic.ledgerFull(state.profile, state.clock)).toBe(true)
		t.expect(select(2, Receipts.process(receipt("B"), env))).toBe("ledger full")
		t.expect(state.profile.purchases.B).toBe(nil)
		t.expect(select(2, Receipts.process(receipt("A"), env))).toBe("duplicate")
		local offer = table.clone(Products.byKey.festival)
		offer.id = ACTIVE_ID
		t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false, receiptsFull = true })).toBe("unavailable")
		t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false, receiptsFull = false })).toBe(nil)
		-- the tied receipts pass the retention one second before A does: B settles, A stays a duplicate
		state.clock += PurchaseLogic.RETENTION_SECONDS
		t.expect(PurchaseLogic.ledgerFull(state.profile, state.clock)).toBe(false)
		t.expect(select(2, Receipts.process(receipt("B"), env))).toBe("granted")
		t.expect(state.stored.purchases.A ~= nil).toBe(true)
		t.expect(select(2, Receipts.process(receipt("A"), env))).toBe("duplicate")
		t.expect(state.profile.tokens).toBe(2)
	end)

	-- Property: random interleavings of new receipts (active and retired), redeliveries of every
	-- settled id, equal, rising and falling timestamps (clock skew), failed, thrown, stale and late
	-- saves, grants that cannot apply yet, and reloads, starting below, at and over capacity. No
	-- PurchaseId inside the retention is ever applied twice, the goods always match the applied ids,
	-- every PurchaseGranted id is in the store, and new receipts never grow the ledger past the bound.
	t.test("property: no interleaving grants a PurchaseId twice while it may be redelivered", function()
		local SEEDS, STEPS = 120, 150
		local DAY = 24 * 3600
		local seen: { [string]: number } =
			{ granted = 0, duplicate = 0, full = 0, failed = 0, ties = 0, back = 0, reloads = 0 }
		local violations: { string } = {}
		for seed = 1, SEEDS do
			-- Park-Miller generator: products stay below 2^53, so the run is the same everywhere
			local s = seed * 7919 % 2147483647
			local function roll(n: number): number
				s = s * 48271 % 2147483647
				return s % n + 1
			end
			local env, state = world()
			local start = state.clock
			local settledAt: { [string]: number } = {}
			local productOf: { [string]: number } = {}
			local ids: { string } = {}
			local legacy: { [string]: boolean } = {}
			local acked: { [string]: boolean } = {}
			-- earlier sessions: below, at and over capacity; tied, spread or about to expire
			local legacyCount = ({ 0, 280, PurchaseLogic.MAX_RECEIPTS - 1, PurchaseLogic.MAX_RECEIPTS, 305 })[roll(5)]
			local shape = roll(3)
			for i = 1, legacyCount do
				local id = string.format("old%03d", i)
				local at = if shape == 1
					then start
					elseif shape == 2 then start - roll(30 * DAY)
					else start - 89 * DAY + roll(2 * DAY)
				state.profile.purchases[id] = at
				settledAt[id], productOf[id], legacy[id] = at, ACTIVE_ID, true
				table.insert(ids, id)
			end
			state.stored = deepCopy(state.profile)
			local fresh = 0
			local bound = math.max(PurchaseLogic.MAX_RECEIPTS, legacyCount)

			-- Roblox may redeliver a settled id inside the retention. It is measured from the latest clock any
			-- server showed: a receipt one server dropped as expired stays expired on a server behind it.
			local peak = state.clock
			local function redeliverable(id: string): boolean
				return peak - settledAt[id] <= PurchaseLogic.RETENTION_SECONDS
			end
			local function check(where: string)
				local sum = 0
				for id, n in state.applied do
					if legacy[id] or n > 1 then
						table.insert(
							violations,
							`seed {seed} {where}: {id} applied {n}{if legacy[id] then " (legacy)" else ""}`
						)
					end
					sum += n
				end
				if state.profile.tokens ~= sum then
					table.insert(violations, `seed {seed} {where}: tokens {state.profile.tokens}, applied {sum}`)
				end
				for id in acked do
					if redeliverable(id) and (state.stored == nil or state.stored.purchases[id] == nil) then
						table.insert(violations, `seed {seed} {where}: granted {id} missing from the store`)
					end
				end
				local live = 0 -- counted here, not with PurchaseLogic, so the oracle is independent
				for id, at in state.profile.purchases do
					if
						state.profile.pendingGrants[id] ~= nil
						or state.clock - at <= PurchaseLogic.RETENTION_SECONDS
					then
						live += 1
					end
				end
				if live > bound then
					table.insert(violations, `seed {seed} {where}: ledger grew past {bound}`)
				end
			end
			local function deliver(id: string, where: string): string
				local mode = roll(100)
				state.save = if mode <= 70
					then "ok"
					elseif mode <= 78 then "refuse"
					elseif mode <= 86 then "throw"
					elseif mode <= 93 then "stale"
					else "late"
				state.applyOk = roll(10) > 1
				local d, why = Receipts.process(receipt(id, productOf[id]), env)
				state.save, state.applyOk = "ok", true
				if d == GRANTED then
					acked[id] = true
					if settledAt[id] == nil then
						settledAt[id] = state.profile.purchases[id] or state.clock
					end
					if why == "duplicate" then
						seen.duplicate += 1
					else
						seen.granted += 1
					end
				elseif why == "ledger full" then
					seen.full += 1
				elseif d == NOT_YET then
					seen.failed += 1
				end
				check(where)
				return why
			end

			for step = 1, STEPS do
				local action = roll(100)
				if action <= 45 then
					fresh += 1
					local id = `n{fresh}`
					local kind = roll(10)
					productOf[id] = if kind <= 7
						then ACTIVE_ID
						elseif kind <= 9 then RETIRED_IDS.starter
						else RETIRED_IDS.charge
					table.insert(ids, id)
					deliver(id, `step {step} new {id}`)
				elseif action <= 85 then
					local id = ids[roll(#ids + 1)] -- may be nil (no ids yet)
					if id and (settledAt[id] == nil or redeliverable(id)) then
						deliver(id, `step {step} redeliver {id}`)
					end
				elseif action <= 90 then
					reload(env, state)
					seen.reloads += 1
					check(`step {step} reload`)
				elseif action <= 93 then
					Receipts.recover(env, state.player, USER, state.profile, true)
					check(`step {step} recover`)
				end
				-- the next receipt's clock: a tie, a few seconds, hours to a day, or a server behind
				local c = roll(100)
				if c <= 40 then
					seen.ties += 1
				elseif c <= 75 then
					state.clock += roll(5)
				elseif c <= 82 then
					state.clock += roll(DAY)
				elseif c <= 90 then
					state.clock -= roll(600)
					seen.back += 1
				else
					state.clock += roll(120)
				end
				peak = math.max(peak, state.clock)
				if #violations > 0 then
					break
				end
			end
			-- every settled id that Roblox may still redeliver, now and after the next join
			for pass = 1, 2 do
				for _, id in ids do
					if acked[id] or legacy[id] then
						if redeliverable(id) then
							local why = deliver(id, `final {pass} {id}`)
							if why ~= "duplicate" then
								table.insert(violations, `seed {seed} final {pass}: {id} settled again ({why})`)
							end
						end
					end
				end
				reload(env, state)
				check(`final {pass} reload`)
			end
			if #violations > 0 then
				break
			end
		end
		t.expect(`{#violations} violations: {table.concat(violations, "; ", 1, math.min(#violations, 5))}`)
			.toBe("0 violations: ")
		-- the run reached the cases it claims to cover
		for what, n in seen do
			t.expect(`{what} {n > 0}`).toBe(`{what} true`)
		end
	end)
end
