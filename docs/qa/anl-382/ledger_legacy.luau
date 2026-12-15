--!nocheck
-- Exercise both existing ledger versions on the actual admin read path. No shared stores.
local env = require("../../../tools/sim/lune_env")
local server = env.services.ServerScriptService
local data = server.Server.Data
local Witness = env.require(env.services.ServerStorage.Tests.TradeLedgerFixture)
local Trade = env.require(data.TradeJournal)
local Port = env.require(data.StorePort)
local equal = env.require(data.Recovery).sameEvidence
local Stores = env.require(data.Stores)
local handlers = {}
env.globals.require = function(node)
	if node == server.Admin.Channels then
		return {}
	end
	if node == server.Admin.Writer then
		return {
			deepCopy = Port.deepCopy,
			register = function(name, handler)
				handlers[name] = handler
			end,
		}
	end
	return env.require(node)
end
local Reader = env.require(server.Admin.Reader)
env.require(server.Admin.Locked).register()
local exposed = 0
local previewExposed = 0
local nestedPreview = false
for _, version in { 1, 2 } do
	local w = Witness(nil, true)
	local historical = Port.deepCopy(w.ledger)
	historical.v = version
	-- Older SAFE-09 copied each held record including private storage fields.
	-- V2 is a defensive check that no existing card can echo player text.
	for _, side in { historical.a, historical.b } do
		if version == 1 then
			side.vo, side.vg, side.un = nil, nil, nil
			local record = w.backup[side.u].pets[side.give[1].id]
			side.give[1] = Port.deepCopy(record)
		end
		side.give[1].nk = "StoredText"
	end
	if version == 1 then
		historical.m = nil
		historical.revert = w.guid()
	end
	assert(Trade.isLedger(historical), "fixture must be readable")
	assert(
		w.trades.update(Trade.key(historical.id), function()
			return historical
		end),
		"fixture write"
	)
	local detail = assert(Reader.ledger(w, { id = historical.id }))
	assert(detail.ledger.state == "committed" and detail.ledger.v == version, "legacy version")
	for _, key in { "a", "b" } do
		local source = historical[key].give[1]
		local shown = detail.ledger[key].give[1]
		assert(
			shown.id == source.id and detail.names[source.id] and shown.sp == source.sp and equal(shown.pv, source.pv),
			"lost identity"
		)
		if shown.nk ~= nil then
			exposed += 1
		end
		assert(shown.ot == (source.ot or source.at) and shown.ot ~= nil, "obtained time")
		assert(shown.lk == nil and shown.bd == nil and shown.fz == nil, "private storage flags")
		local chain = assert(Reader.ledger(w, { id = historical.id, uid = source.id }))
		assert(#chain.hops == 6 and chain.nextId and chain.hops[1].from == historical[key].u, "chain")
		local pending = Port.deepCopy(w.backup[historical[key].u])
		local ok, why = Trade.recover({
			now = function()
				return w.now
			end,
			discover = function()
				return false
			end,
			decide = function(id)
				return "committed", w.read(id)
			end,
		}, pending, historical[key].u)
		assert(ok and why == "applied" and equal(pending, w.profiles[historical[key].u]), "legacy recovery")
	end
	assert(equal(w.read(historical.id), historical), "read changed the original")
	w.profilesByKey = {}
	for _, u in { w.a, w.b } do
		w.profilesByKey[Stores.profileKey(u)] = { Data = Port.deepCopy(w.profiles[u]) }
	end
	local ch = { trades = w.trades, profiles = {
		GetAsync = function(_, key)
			return w.profilesByKey[key]
		end,
	} }
	local payload, view, why = handlers.revert.preview({ userId = 99 }, ch, { id = historical.id })
	print("V" .. tostring(version), "ordinary revert preview accepted", payload ~= nil, why or "")
	local function inspect(result)
		for _, row in (if result then result.pets else {}) do
			if row.card and row.card.nk then
				previewExposed += 1
			end
		end
	end
	inspect(view)
	if version == 2 then
		assert(payload and view and #view.pets == 2, "ordinary preview missing")
		local held = w.profilesByKey[Stores.profileKey(w.a)].Data.pets
		local id = historical.b.give[1].id
		local provenance = held[id].pv
		for _, missing in { {}, { o = "legacy", t = held[id].at }, { o = "trade", t = held[id].at, h = 0, tr = {} } } do
			held[id].pv = if next(missing) then missing else nil
			local unproven, warning = handlers.revert.preview({ userId = 99 }, ch, { id = historical.id })
			assert(not unproven and warning and #warning.blockers > 0, "revert without latest-transfer proof")
			local identified = false
			for _, row in warning.pets do
				if row.uid == id and row.status == "trade history changed" then
					identified = true
				end
			end
			assert(identified, "unproven card not identified")
			inspect(warning)
		end
		held[id].pv = provenance
		local nested = Port.deepCopy(historical)
		nested.m.revert = w.guid()
		assert(
			w.trades.update(Trade.key(historical.id), function()
				return nested
			end),
			"seed metadata reversal"
		)
		local redo, reversalView, reason = handlers.revert.preview({ userId = 99 }, ch, { id = historical.id })
		assert(
			not redo and not reversalView and reason == "this transfer is already a reversal",
			"metadata reversal accepted"
		)
		assert(
			w.trades.update(Trade.key(historical.id), function()
				return historical
			end),
			"restore fixture"
		)
		print("Three missing-proof cases and m.revert refused")
		-- Handler returns the view even on a blocked preview.
		held[id] = nil
		local blocked, advice = handlers.revert.preview({ userId = 99 }, ch, { id = historical.id })
		assert(not blocked and advice and #advice.blockers > 0 and #advice.fixes > 0, "missing-pet warning")
		inspect(advice)
	else
		nestedPreview = payload ~= nil
	end
	assert(equal(w.read(historical.id), historical), "preview changed legacy receipt")
	print("V" .. tostring(version), "legacy chain, identity, saved decision and both recoveries intact")
end
assert(exposed == 0, tostring(exposed) .. "/4 old cards expose stored nicknames to Reader.ledger")
assert(previewExposed == 0, tostring(previewExposed) .. " cards expose stored nicknames in revert preview")
assert(not nestedPreview, "SAFE-09 reversal offered for reversal again")
print("No nickname returned in any of 4 cards")
