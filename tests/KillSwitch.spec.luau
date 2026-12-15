--!strict
-- SAFE-05 (spec rev 166, rev 173 pet acts, §4 Security "Containment: kill switches"; AC1 and the offline half
-- of AC3). Every expectation below is a literal from the spec (GAME_SPEC §4 Security,
-- docs/notes/ANTICHEAT-RBAC-166.md 5.1), never read back from Config/KillSwitches, so a wrong config fails here.
--   * Logic/KillLogic: the 18 switches, effective = config OR record, JobId scopes, untilAt, write validation,
--     the config can only pause, the fail rules, which Coins sources are withheld, and the malformed-state
--     policy (Codex S5-M1: a value that is present but unusable is unknown, never an empty state).
--   * Data/KillStore: the record, then the mirror, then the ping; nothing after a refused or failed write; the
--     MemoryStore mirror (`mirrorTo` over a fake hash map) never moves back, also when writes finish reversed.
--   * Data/JournalLogic: withheld Coins are counted in the window's `wh`, never as income.
--   * Systems/KillSwitch with fake stores and a fake clock (its own `step` scheduler): trade held "starting"
--     until the first read while income runs, the state holding through later failed and malformed reads, the
--     8 s mirror poll without MessagingService, both ends of the ping delay and the 60-80 s record poll, a ping
--     that arrives mid-read, JobId scope, untilAt, the rev never going back (also on a fresh server), one
--     withheld notice per pause, and the silent fail-open pet acts `flight` and `stun` (the CAT-05/06 hook).
-- The store ports answer only the literal key "kill" (the port boundary), so a renamed key fails here.
-- Runs offline: lune run tools/sim/run_specs.luau KillSwitch.spec (also in Studio: it swaps the live module's
-- ports and clock and restores them).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = ServerScriptService:WaitForChild("Server")
local KillSwitches = require(Shared:WaitForChild("Config"):WaitForChild("KillSwitches")) :: any
local KillLogic = require(Shared:WaitForChild("Logic"):WaitForChild("KillLogic")) :: any
local StorePort = require(Server:WaitForChild("Data"):WaitForChild("StorePort")) :: any
local Stores = require(Server.Data:WaitForChild("Stores")) :: any
local KillStore = require(Server.Data:WaitForChild("KillStore")) :: any
local JournalLogic = require(Server.Data:WaitForChild("JournalLogic")) :: any
local KillSwitch = require(Server:WaitForChild("Systems"):WaitForChild("KillSwitch")) :: any

local NOW = 1_800_000_000 -- a Coins window start (multiple of 60)
local JOB_A = "c0ffee00-1111-4aaa-8aaa-aaaaaaaaaaaa"
local JOB_B = "c0ffee00-2222-4bbb-8bbb-bbbbbbbbbbbb"
local KEY = "kill" -- the record's and the mirror's key (spec §4 Security, §11 stores)

-- The spec's lists (rev 166; rev 168 removed `daily` and `src.Daily`; rev 173 added the pet acts).
local MECHANICS =
	{ "trade", "tradeVouchers", "release", "evolve", "rename", "shop", "voucherUse", "vipDaily", "staffInGame" }
local ACTS = { "flight", "stun" } -- silent and fail-open
local SOURCES =
	{ "src.Catch", "src.Income", "src.CoreIce", "src.GreatIce", "src.Comet", "src.Milestone", "src.VipDaily" }
local FAIL_CLOSED = { trade = true, tradeVouchers = true }
local INCOME = {
	Catch = "src.Catch",
	Income = "src.Income",
	CoreIce = "src.CoreIce",
	GreatIce = "src.GreatIce",
	Comet = "src.Comet",
	Milestone = "src.Milestone",
	VipDaily = "src.VipDaily",
}

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local GOOD = { id = "trade", on = true, scope = "all", reason = "dupe report", by = 7 }
local function with(over: { [string]: any }): any
	local c = table.clone(GOOD)
	for k, v in over do
		c[k] = v
	end
	return c
end

local function eff(record: any, config: any, now: number, job: string): string
	local rec = KillLogic.parse(record)
	local set = KillLogic.parseConfig(config)
	assert(rec and set, "eff: a valid record and config")
	return KillLogic.key(KillLogic.effective(rec, set, now, job))
end

-- A fake MemoryStore hash map (UpdateAsync / GetAsync) that logs the keys and expiries it is called with.
local function fakeMap(): any
	local m: any = { store = {}, calls = {}, expiries = {}, fail = false }
	function m.UpdateAsync(self: any, key: string, fn: (any) -> any, expiry: number): any
		table.insert(self.calls, `update:{key}`)
		table.insert(self.expiries, expiry)
		if self.fail then
			error("MemoryStore down (test)")
		end
		local nextValue = fn(StorePort.deepCopy(self.store[key]))
		if nextValue ~= nil then
			self.store[key] = StorePort.deepCopy(nextValue)
		end
		return nextValue
	end
	function m.GetAsync(self: any, key: string): any
		table.insert(self.calls, `get:{key}`)
		if self.fail then
			error("MemoryStore down (test)")
		end
		return StorePort.deepCopy(self.store[key])
	end
	return m
end

-- A fake server around Systems/KillSwitch: memory stores, a clock moved by `tick`, reads run inline.
type H = {
	clock: { t: number },
	job: string,
	rand: string, -- "lo" | "hi": which end of every random range (ping delay, record jitter)
	port: any,
	setMirror: any,
	getMirror: any,
	failMirror: any,
	cfg: { value: any },
	raw: { [string]: any }, -- a value a port answers instead of the store (a corrupt one)
	stale: boolean, -- the record and mirror ports answer the state before any write (nil)
	down: { [string]: boolean },
	calls: { [string]: number },
	notes: { any },
	write: (change: any, pingOk: boolean) -> any,
	tick: (n: number) -> (),
	restore: () -> (),
}

local function harness(map: any?): H
	local savedEnv = table.clone(KillSwitch.env)
	local savedPorts = KillSwitch.ports()
	local h: any = {
		clock = { t = NOW },
		job = JOB_A,
		rand = "lo",
		cfg = { value = nil },
		raw = {},
		stale = false,
		down = { record = false, mirror = false, config = false },
		calls = { record = 0, mirror = 0, config = 0 },
		notes = {},
	}
	h.port = StorePort.memory("ThawPet_test_LiveOps_v1")
	if map then
		h.setMirror, h.getMirror = KillStore.mirrorTo(map)
		h.failMirror = function(_n: number)
			error("use map.fail")
		end
	else
		h.setMirror, h.getMirror, h.failMirror = KillStore.memoryMirror()
	end
	KillSwitch.hold(true)
	KillSwitch.env.now = function(): number
		return h.clock.t
	end
	KillSwitch.env.jobId = function(): string
		return h.job
	end
	KillSwitch.env.spawn = function(fn: () -> ())
		fn()
	end
	KillSwitch.env.random = function(lo: number, hi: number): number
		return if h.rand == "hi" then hi else lo
	end
	KillSwitch.env.notify = function(player: any, payload: any)
		table.insert(h.notes, { player = player, payload = payload })
	end
	KillSwitch.env.log = function(_line: string) end
	KillSwitch.setPorts({
		record = function(): (boolean, any)
			h.calls.record += 1
			if h.down.record then
				return false, "down (test)"
			end
			if h.raw.record ~= nil then
				return true, h.raw.record
			end
			if h.stale then
				return true, nil
			end
			return h.port.get(KEY) -- the literal key: a writer under another key is never read
		end,
		mirror = function(): (boolean, any)
			h.calls.mirror += 1
			if h.down.mirror then
				return false, "down (test)"
			end
			if h.raw.mirror ~= nil then
				return true, h.raw.mirror
			end
			if h.stale then
				return true, nil
			end
			return h.getMirror()
		end,
		config = function(): (boolean, any)
			h.calls.config += 1
			if h.down.config then
				return false, "down (test)"
			end
			return true, h.cfg.value
		end,
	})
	KillSwitch.reset()
	h.write = function(change: any, pingOk: boolean): any
		return KillStore.write(h.port, h.setMirror, function(data: any): (boolean, string?)
			if not pingOk then
				return false, "MessagingService off (test)"
			end
			KillSwitch.onPing(data)
			return true, nil
		end, change, h.clock.t)
	end
	h.tick = function(n: number)
		for _ = 1, n do
			h.clock.t += 1
			KillSwitch.step()
		end
	end
	h.restore = function()
		for k, v in savedEnv do
			KillSwitch.env[k] = v
		end
		KillSwitch.setPorts(savedPorts)
		KillSwitch.reset()
		KillSwitch.hold(false)
	end
	return h :: H
end

local function withHarness(fn: (h: H) -> (), map: any?)
	local h = harness(map)
	local ok, err = pcall(function()
		fn(h)
	end)
	h.restore()
	if not ok then
		error(err, 0)
	end
end

-- Ticks until trade refuses "paused"; the tick it did (nil: never within `limit`).
local function arrival(h: H, limit: number): number?
	for i = 1, limit do
		h.tick(1)
		if KillSwitch.refusal("trade") == "paused" then
			return i
		end
	end
	return nil
end

return function(t: any)
	t.test("SAFE-05-AC1 the 18 switches (rev 173): 9 mechanics, 2 silent pet acts, 7 Coins sources", function()
		local seen: { [string]: any } = {}
		for _, s in KillSwitches.LIST do
			t.expect(seen[s.id]).toBe(nil) -- no id twice
			seen[s.id] = s
		end
		for _, id in MECHANICS do
			t.expect(`{id}: {seen[id] and seen[id].kind}`).toBe(`{id}: mechanic`)
			t.expect(`{id}: {seen[id].silent == true}`).toBe(`{id}: false`)
		end
		for _, id in ACTS do
			t.expect(`{id}: {seen[id] and seen[id].kind}`).toBe(`{id}: act`)
			t.expect(`{id}: {seen[id].silent}`).toBe(`{id}: true`)
		end
		for _, id in SOURCES do
			t.expect(`{id}: {seen[id] and seen[id].kind}`).toBe(`{id}: source`)
		end
		t.expect(count(seen)).toBe(18)
		t.expect(#MECHANICS + #ACTS + #SOURCES).toBe(18)
		for id, s in seen do
			t.expect(`{id}={s.failClosed}`).toBe(`{id}={FAIL_CLOSED[id] == true}`)
		end
		-- rev 168: no daily switch; CoinPack and receipts never
		for _, id in { "daily", "src.Daily", "src.CoinPack", "CoinPack", "receipts" } do
			t.expect(seen[id]).toBe(nil)
		end
		t.expect(count(KillSwitches.INCOME)).toBe(count(INCOME))
		for source, id in INCOME do
			t.expect(`{source}->{KillSwitches.INCOME[source]}`).toBe(`{source}->{id}`)
		end
		t.expect(KillSwitches.INCOME.CoinPack).toBe(nil)
	end)

	t.test("SAFE-05-AC1 store names and keys are the spec's literals at the port boundary", function()
		t.expect(KillSwitches.KEY).toBe("kill")
		t.expect(KillSwitches.CONFIG_KEY).toBe("killswitch")
		t.expect(KillSwitches.PING).toBe("kill")
		t.expect(KillSwitches.MIRROR_EXPIRY).toBe(3888000) -- the MemoryStore maximum (45 days)
		-- the stores Systems/KillSwitch and the admin place open (Data/Stores; GAME_SPEC §11)
		local dev = Stores.names("dev")
		t.expect(dev.liveOps).toBe("ThawPet_dev_LiveOps_v1")
		t.expect(dev.live).toBe("ThawPet_dev_Live")
		t.expect(dev.topic).toBe("ThawPet_dev_Ops")
		t.expect(Stores.names("prod").liveOps).toBe("ThawPet_prod_LiveOps_v1")
		-- the writer stores under "kill", the mirror is written and read under "kill" with the 45-day expiry
		local port = StorePort.memory("ThawPet_dev_LiveOps_v1")
		local map = fakeMap()
		local set, get = KillStore.mirrorTo(map)
		local res = KillStore.write(port, set, function(data: any): (boolean, string?)
			t.expect(`{data.t}:{data.rev}`).toBe("kill:1")
			return true, nil
		end, GOOD, NOW)
		t.expect(res.why).toBe(nil)
		t.expect(port.dump().kill.rev).toBe(1)
		t.expect(count(port.dump())).toBe(1)
		get()
		t.expect(table.concat(map.calls, " ")).toBe("update:kill get:kill")
		t.expect(map.expiries[1]).toBe(3888000)
	end)

	t.test("SAFE-05-AC1 effective = config OR record; JobId scope; untilAt; unknown ids ignored", function()
		local rec = {
			v = 1,
			rev = 3,
			sw = {
				trade = { on = true, scope = "all", by = 7, reason = "dupe report", at = NOW - 10 },
				release = { on = false, scope = "all", by = 7, reason = "fixed now", at = NOW - 5 },
				daily = { on = true, scope = "all", by = 7, reason = "old switch", at = NOW - 5 }, -- rev 168: unknown
				bogus = { on = true, scope = "all", by = 7, reason = "never a switch", at = NOW - 5 },
				["src.Comet"] = { on = true, scope = JOB_A, by = 7, reason = "comet farm", at = NOW - 5 },
				evolve = { on = true, scope = "all", by = 7, reason = "timed pause", at = NOW - 5, untilAt = NOW + 120 },
			},
		}
		t.expect(eff(rec, nil, NOW, JOB_A)).toBe("evolve,src.Comet,trade")
		t.expect(eff(rec, nil, NOW, JOB_B)).toBe("evolve,trade") -- the JobId switch is only on its server
		t.expect(eff(rec, nil, NOW, "")).toBe("evolve,trade") -- Studio (no JobId)
		t.expect(eff(rec, nil, NOW + 119, JOB_A)).toBe("evolve,src.Comet,trade")
		t.expect(eff(rec, nil, NOW + 120, JOB_A)).toBe("src.Comet,trade") -- untilAt ends it
		-- the config only adds: false never clears a record switch
		t.expect(eff(rec, { trade = false, evolve = false }, NOW, JOB_B)).toBe("evolve,trade")
		t.expect(eff(rec, { shop = true, bogus = true, daily = true }, NOW, JOB_B)).toBe("evolve,shop,trade")
		t.expect(eff(nil, { rename = true }, NOW, JOB_A)).toBe("rename")
		t.expect(eff(nil, { "shop", "nope" }, NOW, JOB_A)).toBe("shop") -- array form
		t.expect(eff(nil, { flight = true, stun = true }, NOW, JOB_A)).toBe("flight,stun")
		t.expect(eff(nil, {}, NOW, JOB_A)).toBe("")
		t.expect(eff(nil, nil, NOW, JOB_A)).toBe("") -- never written, no config key: nothing paused
		-- an unknown id is kept in the record (a newer server's switch is never erased) but never applies
		local read = KillLogic.parse(rec)
		t.expect(read.rev).toBe(3)
		t.expect(read.sw.daily ~= nil).toBe(true)
		local after = KillLogic.apply(rec, with({ id = "shop" }), NOW)
		t.expect(after.rev).toBe(4)
		t.expect(after.sw.daily.reason).toBe("old switch")
		t.expect(after.sw.trade.reason).toBe("dupe report")
	end)

	t.test("SAFE-05 S5-M1 malformed is unknown, not empty: parse, parseConfig and the writer refuse it", function()
		-- valid empty states: never written / expired (nil), an empty record, a config without the key
		local empty = KillLogic.parse(nil)
		t.expect(empty.rev).toBe(0)
		t.expect(count(empty.sw)).toBe(0)
		t.expect(KillLogic.parse({ v = 1, rev = 0, sw = {} }).rev).toBe(0)
		t.expect(KillLogic.parse({ v = 1, rev = 7, sw = {} }).rev).toBe(7)
		t.expect(count(KillLogic.parseConfig(nil))).toBe(0)
		t.expect(count(KillLogic.parseConfig({}))).toBe(0)
		t.expect(KillLogic.key(KillLogic.parseConfig({ trade = false, shop = true }))).toBe("shop")
		local records: { { any } } = {
			{ "a string", "x" },
			{ "a number", 5 },
			{ "a boolean", true },
			{ "no rev", { v = 1, sw = {} } },
			{ "rev a string", { v = 1, rev = "3", sw = {} } },
			{ "rev a fraction", { v = 1, rev = 2.5, sw = {} } },
			{ "rev negative", { v = 1, rev = -1, sw = {} } },
			{ "rev NaN", { v = 1, rev = 0 / 0, sw = {} } },
			{ "rev inf", { v = 1, rev = math.huge, sw = {} } },
			{ "no sw", { v = 1, rev = 3 } },
			{ "sw a string", { v = 1, rev = 3, sw = "trade" } },
			{ "entry a boolean", { v = 1, rev = 3, sw = { trade = true } } },
			{ "on a string", { v = 1, rev = 3, sw = { trade = { on = "yes", scope = "all" } } } },
			{ "on missing", { v = 1, rev = 3, sw = { trade = { scope = "all" } } } },
			{ "scope bad", { v = 1, rev = 3, sw = { trade = { on = true, scope = "bad scope!" } } } },
			{ "scope missing", { v = 1, rev = 3, sw = { trade = { on = true } } } },
			{ "untilAt a string", { v = 1, rev = 3, sw = { trade = { on = true, scope = "all", untilAt = "soon" } } } },
			{ "numeric id", { v = 1, rev = 3, sw = { { on = true, scope = "all" } } } },
			{ "long id", { v = 1, rev = 3, sw = { [string.rep("x", 41)] = { on = true, scope = "all" } } } },
		}
		for _, case in records do
			local rec, why = KillLogic.parse(case[2])
			t.expect(`{case[1]}: {rec == nil} {type(why)}`).toBe(`{case[1]}: true string`)
		end
		local configs: { { any } } = {
			{ "JSON text not decoded", '{"trade": true}' },
			{ "a number", 1 },
			{ "a boolean", true },
			{ "value a string", { trade = "true" } },
			{ "value a number", { trade = 1 } },
			{ "array item a number", { "shop", 5 :: any } },
			{ "key a fraction", { [1.5] = "shop" } },
		}
		for _, case in configs do
			local set, why = KillLogic.parseConfig(case[2])
			t.expect(`{case[1]}: {set == nil} {type(why)}`).toBe(`{case[1]}: true string`)
		end
		-- the writer never builds on an unreadable record: no write, no mirror, no ping
		local _, why = KillLogic.apply({ v = 1, rev = "9", sw = {} }, GOOD, NOW)
		t.expect(string.find(why or "", "unreadable", 1, true) ~= nil).toBe(true)
		local port = StorePort.memory("ThawPet_test_LiveOps_v1")
		port.update(KEY, function(): any
			return { v = 1, rev = 9, sw = { trade = { on = "corrupt" } } }
		end)
		local calls: { string } = {}
		local res = KillStore.write(port, function(rec: any): (boolean, string?)
			table.insert(calls, `mirror:{rec.rev}`)
			return true, nil
		end, function(data: any): (boolean, string?)
			table.insert(calls, `ping:{data.rev}`)
			return true, nil
		end, GOOD, NOW)
		t.expect(string.find(res.why or "", "unreadable", 1, true) ~= nil).toBe(true)
		t.expect(table.concat(calls, " ")).toBe("")
		t.expect(port.dump().kill.sw.trade.on).toBe("corrupt") -- left as it was
	end)

	t.test("SAFE-05-AC1 writes: CoinPack, receipts, non-booleans, bad reasons and past ends are refused", function()
		local refused: { any } = {
			{ "CoinPack", with({ id = "CoinPack" }) },
			{ "src.CoinPack", with({ id = "src.CoinPack" }) },
			{ "receipts", with({ id = "receipts" }) },
			{ "daily (rev 168)", with({ id = "daily" }) },
			{ "unknown id", with({ id = "nope" }) },
			{ "number id", with({ id = 5 }) },
			{ "on string", with({ on = "true" }) },
			{ "on number", with({ on = 1 }) },
			{ "reason 4", with({ reason = "abcd" }) },
			{ "reason 201", with({ reason = string.rep("r", 201) }) },
			{ "reason number", with({ reason = 12345 }) },
			{ "untilAt now", with({ untilAt = NOW }) },
			{ "untilAt past", with({ untilAt = NOW - 1 }) },
			{ "untilAt fraction", with({ untilAt = NOW + 0.5 }) },
			{ "untilAt > 30 days", with({ untilAt = NOW + 30 * 86400 + 1 }) },
			{ "untilAt on a resume", with({ on = false, untilAt = NOW + 60 }) },
			{ "scope empty", with({ scope = "" }) },
			{ "scope number", with({ scope = 5 }) },
			{ "scope spaces", with({ scope = "no spaces here!" }) },
			{ "scope long", with({ scope = string.rep("a", 65) }) },
			{ "by 0", with({ by = 0 }) },
			{ "by fraction", with({ by = 1.5 }) },
		}
		local noOn = with({})
		noOn.on = nil
		table.insert(refused, { "on missing", noOn })
		for _, case in refused do
			local rec, why = KillLogic.apply(nil, case[2], NOW)
			t.expect(`{case[1]}: {rec == nil}`).toBe(`{case[1]}: true`)
			t.expect(`{case[1]}: {type(why)}`).toBe(`{case[1]}: string`)
		end
		t.expect(select(2, KillLogic.apply(nil, with({ id = "CoinPack" }), NOW)))
			.toBe("Coin Packs and receipts are never paused")
		t.expect(select(2, KillLogic.apply(nil, with({ id = "receipts" }), NOW)))
			.toBe("Coin Packs and receipts are never paused")
		local accepted = {
			with({ reason = "abcde" }),
			with({ reason = string.rep("r", 200) }),
			with({ untilAt = NOW + 1 }),
			with({ untilAt = NOW + 30 * 86400 }),
			with({ scope = JOB_A }),
			with({ on = false }),
			with({ id = "src.Catch" }),
			with({ id = "staffInGame" }),
			with({ id = "flight" }), -- rev 173 pet acts
			with({ id = "stun", untilAt = NOW + 600 }),
			with({ by = -3 }), -- Studio test admin
		}
		for i, change in accepted do
			local rec, why = KillLogic.apply(nil, change, NOW)
			t.expect(`{i}: {why}`).toBe(`{i}: nil`)
			t.expect(rec.rev).toBe(1)
		end
		local r1 = KillLogic.apply(nil, with({ untilAt = NOW + 600 }), NOW)
		t.expect(r1.sw.trade.on).toBe(true)
		t.expect(r1.sw.trade.scope).toBe("all")
		t.expect(r1.sw.trade.by).toBe(7)
		t.expect(r1.sw.trade.reason).toBe("dupe report")
		t.expect(r1.sw.trade.at).toBe(NOW)
		t.expect(r1.sw.trade.untilAt).toBe(NOW + 600)
		local r2 = KillLogic.apply(r1, with({ on = false, reason = "fixed and deployed" }), NOW + 5)
		t.expect(r2.rev).toBe(2)
		t.expect(r2.sw.trade.on).toBe(false)
		t.expect(r2.sw.trade.untilAt).toBe(nil)
		-- the preview validates before a reason is typed; the commit needs one
		local noReason = with({})
		noReason.reason = nil
		t.expect(KillLogic.validate(noReason, NOW, false)).toBe(true)
		t.expect((KillLogic.validate(noReason, NOW))).toBe(false)
	end)

	t.test("SAFE-05-AC1 refusals: trade fail-closed before the first read, everything else fail-open", function()
		t.expect(KillLogic.refusal("trade", {}, false)).toBe("starting")
		t.expect(KillLogic.refusal("tradeVouchers", {}, false)).toBe("starting")
		for _, id in MECHANICS do
			if not FAIL_CLOSED[id] then
				t.expect(`{id}: {KillLogic.refusal(id, {}, false)}`).toBe(`{id}: nil`)
			end
			t.expect(`{id}: {KillLogic.refusal(id, {}, true)}`).toBe(`{id}: nil`)
			t.expect(`{id}: {KillLogic.refusal(id, { [id] = true }, true)}`).toBe(`{id}: paused`)
		end
		-- the pet acts never refuse anything (silent), read or not, on or off
		for _, id in ACTS do
			for _, known in { false, true } do
				t.expect(`{id}: {KillLogic.refusal(id, { [id] = true }, known)}`).toBe(`{id}: nil`)
			end
		end
		t.expect(KillLogic.refusal("release", { trade = true, evolve = true }, true)).toBe(nil)
		local all: { [string]: boolean } = {}
		for _, id in SOURCES do
			all[id] = true
		end
		all["src.CoinPack"] = true
		all["src.Daily"] = true
		for source, id in INCOME do
			t.expect(`{source}: {KillLogic.withholds({ [id] = true }, source)}`).toBe(`{source}: true`)
			t.expect(`{source}: {KillLogic.withholds({}, source)}`).toBe(`{source}: false`)
			t.expect(`{source}: {KillLogic.withholds({ trade = true, ["src.Other"] = true }, source)}`)
				.toBe(`{source}: false`)
		end
		-- one source's switch withholds only that source
		t.expect(KillLogic.withholds({ ["src.Comet"] = true }, "Catch")).toBe(false)
		t.expect(KillLogic.withholds({ ["src.Catch"] = true }, "Comet")).toBe(false)
		-- receipts are never withheld, whatever is on
		t.expect(KillLogic.withholds(all, "CoinPack")).toBe(false)
		t.expect(KillLogic.withholds(all, "Daily")).toBe(false)
	end)

	t.test("SAFE-05 writer: record, then mirror, then ping; a refused or failed write does nothing else", function()
		local calls: { string } = {}
		local port = StorePort.memory("ThawPet_test_LiveOps_v1")
		local realUpdate = port.update
		port.update = function(key: string, fn: any, userId: number?): boolean
			table.insert(calls, `record:{key}`)
			return realUpdate(key, fn, userId)
		end
		local setMirror, getMirror, failMirror = KillStore.memoryMirror()
		local mirrorOk = true
		local function mirror(rec: any): (boolean, string?)
			table.insert(calls, `mirror:{rec.rev}`)
			if not mirrorOk then
				return false, "mirror down (test)"
			end
			return setMirror(rec)
		end
		local pingOk = true
		local function publish(data: any): (boolean, string?)
			table.insert(calls, `ping:{data.t}:{data.rev}`)
			return pingOk, if pingOk then nil else "MessagingService off (test)"
		end
		local res = KillStore.write(port, mirror, publish, GOOD, NOW)
		t.expect(table.concat(calls, " ")).toBe("record:kill mirror:1 ping:kill:1")
		t.expect(res.why).toBe(nil)
		t.expect(res.record.rev).toBe(1)
		t.expect(res.mirrored).toBe(true)
		t.expect(res.pinged).toBe(true)
		t.expect(res.note).toBe(nil)
		t.expect(res.before).toBe(nil)
		local _, mirrored = getMirror()
		t.expect(mirrored.rev).toBe(1)
		t.expect(mirrored.sw.trade.on).toBe(true)
		-- refused: no mirror, no ping, the record unchanged
		table.clear(calls)
		res = KillStore.write(port, mirror, publish, with({ id = "CoinPack" }), NOW + 1)
		t.expect(res.why).toBe("Coin Packs and receipts are never paused")
		t.expect(table.concat(calls, " ")).toBe("record:kill")
		t.expect(port.dump().kill.rev).toBe(1)
		-- the record write fails: nothing else runs
		table.clear(calls)
		port.failNext(1)
		res = KillStore.write(port, mirror, publish, with({ id = "shop" }), NOW + 2)
		t.expect(res.why).toBe("kill switch write failed")
		t.expect(table.concat(calls, " ")).toBe("record:kill")
		t.expect(port.dump().kill.rev).toBe(1)
		-- the mirror fails: still pinged, the note says so; the previous rev keeps its entry for `before`
		table.clear(calls)
		mirrorOk = false
		res = KillStore.write(port, mirror, publish, with({ on = false, reason = "fixed and deployed" }), NOW + 3)
		t.expect(table.concat(calls, " ")).toBe("record:kill mirror:2 ping:kill:2")
		t.expect(res.mirrored).toBe(false)
		t.expect(res.pinged).toBe(true)
		t.expect(res.before.on).toBe(true)
		t.expect(string.find(res.note or "", "mirror failed", 1, true) ~= nil).toBe(true)
		-- the ping fails: the note says the mirror poll brings it
		mirrorOk, pingOk = true, false
		res = KillStore.write(port, mirror, publish, with({ id = "shop" }), NOW + 4)
		t.expect(res.pinged).toBe(false)
		t.expect(res.mirrored).toBe(true)
		t.expect(string.find(res.note or "", "mirror within 10 s", 1, true) ~= nil).toBe(true)
		-- the in-memory mirror never moves back to an older rev
		setMirror(KillLogic.apply(port.dump().kill, with({ id = "rename" }), NOW + 5))
		t.expect(select(2, getMirror()).rev).toBe(4)
		setMirror({ v = 1, rev = 2, sw = {} })
		t.expect(select(2, getMirror()).rev).toBe(4)
		failMirror(1)
		t.expect((getMirror())).toBe(false)
	end)

	t.test(
		"SAFE-05 S5-M1 the MemoryStore mirror (mirrorTo) never moves back, also when writes finish reversed",
		function()
			local map = fakeMap()
			local set, get = KillStore.mirrorTo(map)
			local port = StorePort.memory("ThawPet_test_LiveOps_v1")
			local function ping(_data: any): (boolean, string?)
				return true, nil
			end
			-- two admins write rev 1 and rev 2 through the real writer and mirror
			KillStore.write(port, set, ping, GOOD, NOW)
			KillStore.write(port, set, ping, with({ id = "shop" }), NOW + 1)
			local ok, value = get()
			t.expect(ok).toBe(true)
			t.expect(value.rev).toBe(2)
			t.expect(value.sw.shop.on).toBe(true)
			-- two racing writers built rev 4 and rev 5; rev 5's UpdateAsync finishes first, rev 4's second
			local rec4 = KillLogic.apply(value, with({ id = "rename" }), NOW + 2)
			rec4.rev = 4
			local rec5 = KillLogic.apply(value, with({ id = "evolve" }), NOW + 2)
			rec5.rev = 5
			t.expect((set(rec5))).toBe(true)
			t.expect((set(rec4))).toBe(true)
			value = select(2, get())
			t.expect(value.rev).toBe(5)
			t.expect(value.sw.evolve.on).toBe(true)
			t.expect(value.sw.rename).toBe(nil)
			-- the same rev again keeps what is there
			set(rec5)
			t.expect(select(2, get()).rev).toBe(5)
			-- an unreadable mirror value is replaced by the next record (the record is the source of truth)
			map.store.kill = { rev = "corrupt", sw = 5 }
			set(KillLogic.apply(nil, GOOD, NOW + 3))
			t.expect(select(2, get()).rev).toBe(1)
			-- MemoryStore errors are failed reads and writes, never a value
			map.fail = true
			local wrote, err = set(rec5)
			t.expect(wrote).toBe(false)
			t.expect(type(err)).toBe("string")
			t.expect((get())).toBe(false)
			-- every call used the literal key and every write the 45-day expiry
			for _, c in map.calls do
				t.expect(string.match(c, ":(.*)$")).toBe("kill")
			end
			for _, e in map.expiries do
				t.expect(e).toBe(3888000)
			end
		end
	)

	t.test("SAFE-05 journal: withheld Coins are counted in `wh`, never as income", function()
		local a = JournalLogic.addCoins(nil, NOW, "source", 10, "Catch", "Common", 110)
		local b = JournalLogic.addCoins(a, NOW + 1, "held", 25, "Catch", "Rare", 110)
		local c = JournalLogic.addCoins(b, NOW + 2, "held", 5, "Income", "Exhibit", 110)
		t.expect(c.inn.Catch).toBe(10)
		t.expect(c.inn.Income).toBe(nil)
		t.expect(c.wh.Catch).toBe(25)
		t.expect(c.wh.Income).toBe(5)
		t.expect(c.n).toBe(1) -- withheld Coins are not a balance change
		t.expect(c.bal).toBe(110)
		local ev = JournalLogic.closeCoins(c)
		t.expect(ev.d.wh).toEqual({ Catch = 25, Income = 5 })
		t.expect(ev.d.inn).toEqual({ Catch = 10 })
		-- a window with nothing withheld carries no `wh`
		local plain = JournalLogic.closeCoins(JournalLogic.addCoins(nil, NOW, "source", 1, "Catch", "x", 1))
		t.expect(plain.d.wh).toBe(nil)
	end)

	t.test("SAFE-05-AC3 trade held 'starting' while every read fails; income and other mechanics run", function()
		withHarness(function(h)
			h.down.record, h.down.mirror, h.down.config = true, true, true
			h.tick(1)
			-- every read was tried and failed (the held path is reached, not just the default)
			t.expect(h.calls.record).toBe(1)
			t.expect(h.calls.mirror).toBe(1)
			t.expect(h.calls.config).toBe(1)
			local st = KillSwitch.state()
			t.expect(st.failures.record + st.failures.mirror + st.failures.config).toBe(3)
			t.expect(KillSwitch.known()).toBe(false)
			t.expect(KillSwitch.refusal("trade")).toBe("starting")
			t.expect(KillSwitch.refusal("tradeVouchers")).toBe("starting")
			for _, id in MECHANICS do
				if not FAIL_CLOSED[id] then
					t.expect(`{id}: {KillSwitch.refusal(id)}`).toBe(`{id}: nil`)
				end
			end
			for source in INCOME do
				t.expect(`{source}: {KillSwitch.withholds(source)}`).toBe(`{source}: false`)
			end
			h.tick(30)
			t.expect(KillSwitch.refusal("trade")).toBe("starting")
			t.expect(h.calls.mirror).toBe(4) -- +1, +9, +17, +25: two seconds for scheduling and the read
			t.expect(h.calls.config).toBe(4) -- +1, then 2, 5 and 10 s apart: +3, +8, +18
			t.expect(h.calls.record).toBe(1) -- next at +61
			-- the record comes back: the first kill state (nothing paused)
			h.down.record = false
			h.tick(30)
			t.expect(h.calls.record).toBe(2)
			t.expect(KillSwitch.known()).toBe(true)
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			-- every read fails again: the state read holds
			h.down.record = true
			h.tick(300)
			t.expect(KillSwitch.state().failures.record >= 4).toBe(true)
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			t.expect(KillSwitch.known()).toBe(true)
		end)
	end)

	t.test("SAFE-05 rejects JSON null and a nonempty synthetic revision without opening trade", function()
		withHarness(function()
			t.expect(KillSwitch.ingest("config", true, "null")).toBe(false)
			t.expect(
				KillSwitch.ingest("record", true, { v = 1, rev = 0, sw = { trade = { on = true, scope = "all" } } })
			)
				.toBe(false)
			t.expect(KillSwitch.refusal("trade")).toBe("starting")
			t.expect(KillSwitch.ingest("config", true, '{"trade": true}')).toBe(true)
			t.expect(KillSwitch.ingest("config", true, " null ")).toBe(false)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			t.expect(KillSwitch.ingest("config", true, nil)).toBe(true)
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
		end)
	end)

	t.test("SAFE-05-AC3 a paused state holds through later failed and malformed reads", function()
		withHarness(function(h)
			h.cfg.value = '{"shop": true}' -- the owner's config pause, JSON text as ConfigService gives it
			h.write(with({ id = "trade" }), false)
			h.write(with({ id = "src.Catch" }), false)
			h.tick(1)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			t.expect(KillSwitch.refusal("shop")).toBe("paused")
			t.expect(KillSwitch.withholds("Catch")).toBe(true)
			h.down.record, h.down.mirror, h.down.config = true, true, true
			h.tick(400)
			t.expect(KillSwitch.state().failures.mirror >= 40).toBe(true)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			t.expect(KillSwitch.withholds("Catch")).toBe(true)
			t.expect(KillSwitch.withholds("Income")).toBe(false)
			-- the stores answer again, with garbage: a corrupt non-nil mirror, a corrupt record, and config JSON
			-- that does not decode or does not parse (as ConfigSnapshot.UpdateAvailable hands it over)
			h.down.record, h.down.mirror = false, false
			h.raw.mirror = { v = 1, rev = 99, sw = "corrupt" }
			h.raw.record = { v = 1, rev = 100 }
			t.expect(KillSwitch.ingest("config", true, "{not json")).toBe(false)
			t.expect(KillSwitch.ingest("config", true, '{"shop": "yes"}')).toBe(false)
			h.tick(90)
			local st = KillSwitch.state()
			t.expect(st.malformed.mirror >= 9).toBe(true)
			t.expect(st.malformed.record >= 1).toBe(true)
			t.expect(st.malformed.config).toBe(2)
			t.expect(st.rev).toBe(2)
			t.expect(KillSwitch.refusal("trade")).toBe("paused") -- a corrupt value never opens trade
			t.expect(KillSwitch.refusal("shop")).toBe("paused") -- nor replaces the config pause with nothing
			t.expect(KillSwitch.withholds("Catch")).toBe(true)
			-- a good config that drops the pause still clears it (only the config's own pause)
			t.expect(KillSwitch.ingest("config", true, '{"shop": false}')).toBe(true)
			t.expect(KillSwitch.refusal("shop")).toBe(nil)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
		end)
	end)

	t.test(
		"SAFE-05-AC3 first read: the config or a stored mirror counts; a missing or malformed one does not",
		function()
			withHarness(function(h)
				h.down.record, h.down.config = true, true -- the mirror answers: never written (nil)
				h.tick(12)
				t.expect(h.calls.mirror).toBe(2)
				t.expect(KillSwitch.known()).toBe(false)
				t.expect(KillSwitch.refusal("trade")).toBe("starting")
				h.down.config = false -- the config loads (no `killswitch` key): a kill state was read
				h.tick(10)
				t.expect(KillSwitch.state().configKnown).toBe(true)
				t.expect(KillSwitch.refusal("trade")).toBe(nil)
			end)
			withHarness(function(h)
				h.down.record, h.down.config = true, true
				h.setMirror(KillLogic.apply(nil, with({ id = "rename" }), NOW))
				h.tick(1)
				t.expect(KillSwitch.known()).toBe(true)
				t.expect(KillSwitch.refusal("trade")).toBe(nil)
				t.expect(KillSwitch.refusal("rename")).toBe("paused")
			end)
			-- Codex S5-M1: a corrupt non-nil mirror, a corrupt record and malformed config JSON are not a first read
			withHarness(function(h)
				h.down.record, h.down.config = true, true
				h.raw.mirror = { v = 1, rev = "3", sw = {} }
				h.tick(1)
				t.expect(h.calls.mirror).toBe(1)
				t.expect(KillSwitch.state().malformed.mirror).toBe(1)
				t.expect(KillSwitch.known()).toBe(false)
				t.expect(KillSwitch.refusal("trade")).toBe("starting")
				h.down.record = false
				h.raw.record = "garbage"
				h.tick(60) -- the record poll at +61
				t.expect(h.calls.record).toBe(2)
				t.expect(KillSwitch.state().malformed.record).toBe(1)
				t.expect(KillSwitch.refusal("trade")).toBe("starting")
				-- the config loads at its next retry (+68) with JSON that does not decode
				h.down.config = false
				h.cfg.value = '{"trade": tru'
				h.tick(7)
				t.expect(h.calls.config).toBe(6)
				t.expect(KillSwitch.state().malformed.config).toBe(1)
				t.expect(KillSwitch.known()).toBe(false)
				t.expect(KillSwitch.refusal("trade")).toBe("starting")
				t.expect(KillSwitch.state().configLoaded).toBe(false)
				-- The next scheduled read recovers even if the refresh signal was missed.
				h.cfg.value = '["shop"]'
				h.tick(59)
				t.expect(h.calls.config).toBe(6)
				t.expect(KillSwitch.known()).toBe(false)
				h.tick(1)
				t.expect(h.calls.config).toBe(7)
				t.expect(KillSwitch.state().configLoaded).toBe(true)
				t.expect(KillSwitch.known()).toBe(true)
				t.expect(KillSwitch.refusal("trade")).toBe(nil)
				t.expect(KillSwitch.refusal("shop")).toBe("paused")
			end)
		end
	)

	t.test("SAFE-05-AC3 without MessagingService a switch arrives through the 8 s mirror poll", function()
		withHarness(function(h)
			h.tick(1) -- every read at +1: nothing stored, trade open
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			local recordReads, mirrorReads = h.calls.record, h.calls.mirror
			local res = h.write(with({}), false) -- the ping fails
			t.expect(res.pinged).toBe(false)
			t.expect(res.mirrored).toBe(true)
			t.expect(arrival(h, 90)).toBe(8) -- leave room for the tick and the store reply
			t.expect(h.calls.mirror).toBe(mirrorReads + 1)
			t.expect(h.calls.record).toBe(recordReads) -- not the DataStore poll (next at +61)
		end)
	end)

	t.test("SAFE-05-AC3 timing ends: the ping re-reads within 0.5-3 s, the record poll is 60 s and 80 s", function()
		for _, case in { { "lo", 1, 60 }, { "hi", 3, 80 } } :: { { any } } do
			-- a ping with the mirror down: the record re-read after the ping delay (1 s steps)
			withHarness(function(h)
				h.rand = case[1]
				h.down.mirror = true
				h.tick(1)
				local before = h.calls.record
				local res = h.write(with({}), true)
				t.expect(res.pinged).toBe(true)
				t.expect(`{case[1]} ping: {arrival(h, 10)}`).toBe(`{case[1]} ping: {case[2]}`)
				t.expect(h.calls.record).toBe(before + 1)
			end)
			-- no mirror, no ping: the DataStore poll is the last resort, at both ends of its jitter
			withHarness(function(h)
				h.rand = case[1]
				h.down.mirror = true
				h.tick(1)
				h.write(with({}), false)
				t.expect(`{case[1]} record poll: {arrival(h, 120)}`).toBe(`{case[1]} record poll: {case[3]}`)
			end)
		end
	end)

	t.test("SAFE-05 S5-M1 a ping that arrives while a read is running re-reads once that read answers", function()
		withHarness(function(h)
			local queued: { () -> () } = {}
			KillSwitch.env.spawn = function(fn: () -> ())
				table.insert(queued, fn)
			end
			h.tick(1) -- the record, mirror and config reads start and stay in flight
			t.expect(#queued).toBe(3)
			local res = h.write(with({}), true) -- trade on; the ping arrives mid-read
			t.expect(res.pinged).toBe(true)
			h.tick(1) -- the ping's re-read is due while the reads still run: nothing new starts
			t.expect(#queued).toBe(3)
			-- the reads in flight answer the state from before the write (nothing stored)
			h.stale = true
			for _, fn in queued do
				fn()
			end
			table.clear(queued)
			h.stale = false
			t.expect(KillSwitch.known()).toBe(true)
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			KillSwitch.env.spawn = function(fn: () -> ())
				fn()
			end
			local records, mirrors = h.calls.record, h.calls.mirror
			h.tick(1) -- the re-read the ping asked for runs at the next step, not at the next poll
			t.expect(h.calls.record).toBe(records + 1)
			t.expect(h.calls.mirror).toBe(mirrors + 1)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
		end)
	end)

	t.test("SAFE-05-AC3 a JobId switch stops only that server; untilAt ends it by itself", function()
		withHarness(function(h)
			local heard: { string } = {}
			local off = KillSwitch.onChanged(function(id: string, on: boolean)
				table.insert(heard, `{id}:{on}`)
			end)
			h.tick(1)
			h.write(with({ scope = JOB_A, untilAt = h.clock.t + 120 }), true) -- untilAt = NOW + 121
			h.tick(1)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			h.job = JOB_B -- the same record on another server
			h.tick(1)
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			h.job = JOB_A
			h.tick(1)
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			h.tick(116) -- NOW + 120
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			h.tick(1) -- NOW + 121
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			off()
			t.expect(table.concat(heard, " ")).toBe("trade:true trade:false trade:true trade:false")
		end)
	end)

	t.test("SAFE-05 the state never goes back to an older rev; stale reads after a reset are dropped", function()
		withHarness(function(h)
			KillSwitch.ingest("mirror", true, { v = 1, rev = 5, sw = { trade = { on = true, scope = "all" } } })
			KillSwitch.ingest("record", true, { v = 1, rev = 4, sw = {} }) -- an older record read
			t.expect(KillSwitch.refusal("trade")).toBe("paused")
			t.expect(KillSwitch.state().rev).toBe(5)
			KillSwitch.ingest("record", true, { v = 1, rev = 6, sw = {} })
			t.expect(KillSwitch.refusal("trade")).toBe(nil)
			-- a read still running when the server state is reset answers into nothing
			local queued: { () -> () } = {}
			KillSwitch.env.spawn = function(fn: () -> ())
				table.insert(queued, fn)
			end
			KillSwitch.reset()
			h.setMirror(KillLogic.apply(nil, with({}), h.clock.t))
			h.tick(1)
			t.expect(#queued >= 1).toBe(true)
			KillSwitch.reset()
			for _, fn in queued do
				fn()
			end
			t.expect(KillSwitch.known()).toBe(false)
			t.expect(KillSwitch.refusal("trade")).toBe("starting")
		end)
	end)

	t.test(
		"SAFE-05 S5-M1 a fresh server meeting a stale mirror keeps the newer record, in either answer order",
		function()
			for _, order in { "mirror first", "record first" } do
				withHarness(function(h)
					-- rev 1 (trade on) reached the mirror; rev 2 (trade off) was written but its mirror write failed
					h.write(with({}), false)
					h.failMirror(1)
					local res = h.write(with({ on = false, reason = "fixed and deployed" }), false)
					t.expect(res.mirrored).toBe(false)
					t.expect(select(2, h.getMirror()).rev).toBe(1)
					-- a fresh server: the first step starts all three reads; they answer in `order`
					KillSwitch.reset()
					local queued: { () -> () } = {}
					KillSwitch.env.spawn = function(fn: () -> ())
						table.insert(queued, fn)
					end
					local due = KillSwitch.step() -- the reads due, started in this order
					t.expect(table.concat(due, ",")).toBe("mirror,record,config")
					local byKind = { mirror = queued[1], record = queued[2], config = queued[3] }
					local first, second = byKind.mirror, byKind.record
					if order == "record first" then
						first, second = byKind.record, byKind.mirror
					end
					first()
					second()
					byKind.config()
					t.expect(`{order}: rev {KillSwitch.state().rev}`).toBe(`{order}: rev 2`)
					t.expect(`{order}: {KillSwitch.refusal("trade")}`).toBe(`{order}: nil`)
					-- the stale mirror read again at its next poll changes nothing
					KillSwitch.env.spawn = function(fn: () -> ())
						fn()
					end
					h.tick(11)
					t.expect(KillSwitch.state().rev).toBe(2)
					t.expect(KillSwitch.refusal("trade")).toBe(nil)
				end)
			end
		end
	)

	t.test("SAFE-05 rev 173 pet acts: silent, fail-open; isOn and onChanged are the CAT-05/06 hook", function()
		withHarness(function(h)
			h.down.record, h.down.mirror, h.down.config = true, true, true
			h.tick(1)
			t.expect(KillSwitch.known()).toBe(false)
			-- fail-open: before any read the pets keep their acts
			t.expect(KillSwitch.isOn("flight")).toBe(false)
			t.expect(KillSwitch.isOn("stun")).toBe(false)
			local heard: { string } = {}
			local off = KillSwitch.onChanged(function(id: string, on: boolean)
				table.insert(heard, `{id}:{on}`)
			end)
			h.down.record = false
			h.write(with({ id = "stun" }), true)
			h.write(with({ id = "flight" }), true)
			h.tick(1)
			t.expect(KillSwitch.isOn("stun")).toBe(true)
			t.expect(KillSwitch.isOn("flight")).toBe(true)
			t.expect(table.concat(heard, " ")).toBe("flight:true stun:true") -- a running stun can end at once
			-- silent: no refusal through the mechanic API, no notice, nothing else paused
			t.expect(function()
				KillSwitch.refusal("flight")
			end).toThrow()
			t.expect(function()
				KillSwitch.refusal("stun")
			end).toThrow()
			for _, id in MECHANICS do
				t.expect(`{id}: {KillSwitch.refusal(id)}`).toBe(`{id}: nil`)
			end
			for source in INCOME do
				t.expect(`{source}: {KillSwitch.withholds(source)}`).toBe(`{source}: false`)
			end
			t.expect(#h.notes).toBe(0)
			-- an unknown id is a caller bug
			t.expect(function()
				KillSwitch.isOn("fly")
			end).toThrow()
			-- resumed: the acts come back
			h.write(with({ id = "stun", on = false, reason = "fixed and deployed" }), true)
			h.tick(1)
			t.expect(KillSwitch.isOn("stun")).toBe(false)
			t.expect(KillSwitch.isOn("flight")).toBe(true)
			off()
			t.expect(table.concat(heard, " ")).toBe("flight:true stun:true stun:false")
		end)
	end)

	t.test("SAFE-05 one withheld notice per pause state; unknown and source ids are not mechanics", function()
		withHarness(function(h)
			local player: any = { Name = "test" }
			KillSwitch.ingest("record", true, KillLogic.apply(nil, with({ id = "src.Catch" }), NOW))
			KillSwitch.tellWithheld(player)
			KillSwitch.tellWithheld(player)
			KillSwitch.tellWithheld(player)
			t.expect(#h.notes).toBe(1)
			t.expect(h.notes[1].payload.what).toBe("income")
			KillSwitch.ingest(
				"record",
				true,
				KillLogic.apply({ v = 1, rev = 1, sw = {} }, with({ id = "src.Income" }), NOW)
			)
			KillSwitch.tellWithheld(player)
			t.expect(#h.notes).toBe(2)
			t.expect(function()
				KillSwitch.refusal("daily")
			end).toThrow()
			t.expect(function()
				KillSwitch.refusal("src.Catch")
			end).toThrow()
		end)
	end)
end
