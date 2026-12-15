--!strict
-- ADM-02, ADM-05, ADM-06 (spec rev 164): admin actions on a profile (Data/AdminActions: shape checks,
-- apply with before/after, refusals for a full collection, a pet in a trade or an unsettled trade, a
-- registry for later kinds), bans (Data/BanLogic: timed and permanent, unban, history cap) and the audit
-- log (Data/AdminAudit: per player and feed, deduplicated retries, caps, newest first), plus the store
-- names and keys (Data/Stores) the console shares with the game.
-- Runs offline: lune run tools/sim/run_specs.luau AdminActions.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Data = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local AdminActions = require(Data:WaitForChild("AdminActions")) :: any
local AdminAudit = require(Data:WaitForChild("AdminAudit")) :: any
local BanLogic = require(Data:WaitForChild("BanLogic")) :: any
local Stores = require(Data:WaitForChild("Stores")) :: any
local StorePort = require(Data:WaitForChild("StorePort")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Economy = require(Shared.Config.Economy) :: any

local SP = (function(): string
	for _, s in PetsConfig.list do
		if PetsConfig.listed(s.id) then
			return s.id
		end
	end
	error("no listed species")
end)()

local NOW = 1_800_000_000
local ids = 0
local CTX = {
	now = NOW,
	newId = function(): string
		ids += 1
		return `new{ids}`
	end,
	locked = function(uid: string): boolean
		return uid == "locked1"
	end,
}

local function profile(): any
	return {
		version = 5,
		coins = 1000,
		heater = 3,
		pets = {
			p1 = { id = "p1", sp = SP, sz = 1, va = "normal", stars = 1, sk = 5, lk = false, bd = false },
			locked1 = { id = "locked1", sp = SP, sz = 1, va = "normal", stars = 1, sk = 5, lk = false, bd = false },
		},
		exhibit = { ["1"] = "p1" },
		followers = {},
		album = {},
		boosts = { heatUntil = 0, incomeUntil = 0 },
		pendingTrade = "",
	}
end

return function(t: any)
	t.test("ADM-02: Coins change by a whole delta and never go below 0", function()
		local p = profile()
		local r = AdminActions.apply(p, { k = "coins", delta = 250 }, CTX)
		t.expect(r.ok).toBe(true)
		t.expect(r.before.coins).toBe(1000)
		t.expect(r.after.coins).toBe(1250)
		local r2 = AdminActions.apply(p, { k = "coins", delta = -5000 }, CTX)
		t.expect(r2.after.coins).toBe(0)
		t.expect(p.coins).toBe(0)
		for _, bad in { 0, 1.5, 0 / 0, math.huge, 1e16, "5" } :: { any } do
			t.expect((AdminActions.validate({ k = "coins", delta = bad }))).toBe(false)
		end
	end)

	t.test("ADM-02: Heat is set through the heater tier 1-12", function()
		local p = profile()
		local r = AdminActions.apply(p, { k = "heater", tier = 12 }, CTX)
		t.expect(r.ok).toBe(true)
		t.expect(r.before.heater).toBe(3)
		t.expect(p.heater).toBe(12)
		t.expect((AdminActions.validate({ k = "heater", tier = 13 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "heater", tier = 0 }))).toBe(false)
	end)

	t.test("ADM-02: a pet is added with species, variant, size, stars and Spark grade", function()
		local p = profile()
		local r = AdminActions.apply(p, { k = "petAdd", sp = SP, va = "normal", sz = 1.234, stars = 3, sk = 7 }, CTX)
		t.expect(r.ok).toBe(true)
		local rec = p.pets[r.after.id]
		t.expect(rec.sp).toBe(SP)
		t.expect(rec.sz).toBe(1.23)
		t.expect(rec.stars).toBe(3)
		t.expect(rec.sk).toBe(7)
		t.expect(rec.src).toBe("admin")
		t.expect(rec.lk).toBe(false)
		t.expect(p.album[SP].d).toBe(true)
		t.expect((AdminActions.validate({ k = "petAdd", sp = "nope", va = "normal", sz = 1 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "petAdd", sp = SP, va = "plaid", sz = 1 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "petAdd", sp = SP, va = "normal", sz = 3 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "petAdd", sp = SP, va = "normal", sz = 1, stars = 6 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "petAdd", sp = SP, va = "normal", sz = 1, sk = 10 }))).toBe(false)
	end)

	t.test("ADM-02: a full collection refuses a new pet", function()
		local p = profile()
		for i = 1, Economy.COLLECTION_CAP - 2 do
			p.pets[`f{i}`] = { id = `f{i}`, sp = SP, sz = 1, va = "normal", stars = 1, sk = 5 }
		end
		local r = AdminActions.apply(p, { k = "petAdd", sp = SP, va = "normal", sz = 1 }, CTX)
		t.expect(r.ok).toBe(false)
		t.expect(r.why).toBe("collection full")
	end)

	t.test("ADM-02: removing a pet leaves its place; a pet in a trade or an unsettled trade refuses", function()
		local p = profile()
		local r = AdminActions.apply(p, { k = "petRemove", uid = "p1" }, CTX)
		t.expect(r.ok).toBe(true)
		t.expect(p.pets.p1).toBe(nil)
		t.expect(p.exhibit["1"]).toBe(nil)
		t.expect(r.before.sp).toBe(SP)
		local locked = AdminActions.apply(p, { k = "petRemove", uid = "locked1" }, CTX)
		t.expect(locked.ok).toBe(false)
		t.expect(p.pets.locked1 ~= nil).toBe(true)
		local missing = AdminActions.apply(p, { k = "petRemove", uid = "zzz" }, CTX)
		t.expect(missing.ok).toBe(false)
		local p2 = profile()
		p2.pendingTrade = "trade-x"
		local busy = AdminActions.apply(p2, { k = "petRemove", uid = "p1" }, CTX)
		t.expect(busy.ok).toBe(false)
		t.expect(p2.pets.p1 ~= nil).toBe(true)
	end)

	t.test("ADM-02: boosts add minutes from now or from their end; 0 clears", function()
		local p = profile()
		local r = AdminActions.apply(p, { k = "boost", b = "heatRush", minutes = 30 }, CTX)
		t.expect(r.ok).toBe(true)
		t.expect(p.boosts.heatUntil).toBe(NOW + 1800)
		AdminActions.apply(p, { k = "boost", b = "heatRush", minutes = 30 }, CTX)
		t.expect(p.boosts.heatUntil).toBe(NOW + 3600)
		AdminActions.apply(p, { k = "boost", b = "heatRush", minutes = 0 }, CTX)
		t.expect(p.boosts.heatUntil).toBe(0)
		t.expect((AdminActions.validate({ k = "boost", b = "luck", minutes = 5 }))).toBe(false)
		t.expect((AdminActions.validate({ k = "boost", b = "incomeRush", minutes = 1441 }))).toBe(false)
	end)

	t.test("ADM-02: unknown kinds refuse; later features register theirs (vouchers)", function()
		t.expect((AdminActions.validate({ k = "voucher", code = "A" }))).toBe(false)
		t.expect((AdminActions.validate("coins"))).toBe(false)
		AdminActions.register("voucher", {
			label = "Voucher",
			validate = function(act: any): (boolean, string?)
				return type(act.code) == "string", "code"
			end,
			apply = function(prof: any, act: any, _ctx: any): any
				prof.voucher = act.code
				return { ok = true, before = {}, after = { code = act.code }, added = {}, removed = {} }
			end,
		})
		local p = profile()
		t.expect(AdminActions.apply(p, { k = "voucher", code = "A" }, CTX).ok).toBe(true)
		t.expect(p.voucher).toBe("A")
		t.expect(AdminActions.kinds().voucher).toBe("Voucher")
	end)

	t.test("ADM-05: bans are timed or permanent, unban keeps the history, history is capped", function()
		local rec = BanLogic.ban(nil, 7, 1, "cheating report", 3600, NOW)
		t.expect(BanLogic.banned(rec, NOW + 10)).toBe(true)
		t.expect(BanLogic.banned(rec, NOW + 3600)).toBe(false)
		local forever = BanLogic.ban(rec, 7, 1, "repeat offender", 0, NOW)
		t.expect(BanLogic.banned(forever, NOW + 10 * 365 * 86400)).toBe(true)
		local lifted = BanLogic.unban(forever, 7, 1, "appeal accepted", NOW + 5)
		t.expect(BanLogic.banned(lifted, NOW + 6)).toBe(false)
		t.expect(#lifted.history).toBe(3)
		t.expect((BanLogic.ban(nil, 7, 1, "no", 60, NOW))).toBe(nil) -- reason too short
		t.expect((BanLogic.ban(nil, 7, 1, "cheating", -1, NOW))).toBe(nil)
		t.expect((BanLogic.ban(nil, 7, 1, "cheating", BanLogic.MAX_SECONDS + 1, NOW))).toBe(nil)
		local h = nil
		for i = 1, BanLogic.HISTORY_MAX + 5 do
			h = BanLogic.ban(h, 7, 1, `reason {i}`, 60, NOW + i)
		end
		t.expect(#h.history).toBe(BanLogic.HISTORY_MAX)
		t.expect(BanLogic.banned("junk", NOW)).toBe(false)
		t.expect(BanLogic.key(7)).toBe("B_7")
	end)

	t.test("ADM-06: the audit log keeps who, when, target, action, before/after and reason", function()
		local port = StorePort.memory("A")
		local entry = {
			id = "req1",
			phase = "queued",
			at = NOW,
			by = 1,
			byName = "owner",
			target = 7,
			act = { k = "coins", delta = 5 },
			reason = "refund",
			before = { coins = 1 },
			after = { coins = 6 },
			ch = "dev",
		}
		t.expect(AdminAudit.append(port, entry)).toBe(true)
		t.expect(AdminAudit.append(port, entry)).toBe(true) -- a retried append
		local applied = table.clone(entry)
		applied.phase = "applied"
		AdminAudit.append(port, applied)
		AdminAudit.append(port, { id = "op1", phase = "done", at = NOW + 1, by = 1, act = { k = "op" }, ch = "dev" })
		local ok, mine = AdminAudit.read(port, 7)
		t.expect(ok).toBe(true)
		t.expect(#mine).toBe(2)
		t.expect(mine[1].phase).toBe("applied") -- newest first
		t.expect(mine[2].reason).toBe("refund")
		local _, feed = AdminAudit.read(port, nil)
		t.expect(#feed).toBe(3)
		t.expect(feed[1].id).toBe("op1")
		local capped = nil
		for i = 1, AdminAudit.PER_PLAYER + 3 do
			capped = AdminAudit.appendTo(capped, { id = `e{i}`, phase = "done" } :: any, AdminAudit.PER_PLAYER)
		end
		t.expect(#capped.e).toBe(AdminAudit.PER_PLAYER)
		t.expect(capped.e[1].id).toBe("e4")
	end)

	t.test("ADM-01: the console shares the game's store names; per-player keys carry the UserId", function()
		for _, ch in Stores.CHANNELS do
			local names = Stores.names(ch)
			for _, key in { "profiles", "trades", "journal", "admin", "bans", "liveOps", "servers", "topic" } do
				t.expect(type(names[key])).toBe("string")
				t.expect(#names[key] <= 50).toBe(true)
				t.expect(string.find(names[key], ch, 1, true) ~= nil).toBe(true)
			end
		end
		t.expect(Stores.names("dev").journal ~= Stores.names("prod").journal).toBe(true)
		t.expect(Stores.profileKey(42)).toBe("Player_42")
		t.expect(AdminAudit.key(42)).toBe("A_42")
	end)
end
