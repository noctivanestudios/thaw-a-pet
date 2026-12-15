--!strict
-- Spec rev 168 (owner 2026-12-10: "Ще прибери daily нагороди", also remove the daily rewards): the free
-- daily reward (SOC-01, rev 22-167) is gone from the server and from player view, and saves that still
-- hold its fields load. Unit, also offline under Lune (`lune run tools/sim/run_specs.luau
-- DailyRemoved.spec`):
-- * no remote (DailyClaim, GetDaily), module (Systems/Daily, Config/Daily, Logic/DailyLayout,
--   Controllers/DailyController), top-strip button, card text, Coins grant, toast, achievement row or
--   analytics source of the daily reward remains (the registries, and the source with comments removed);
-- * a save written before rev 168 (cycle day, last claim, 9 claims, Week of Thaws done) loads through the
--   real load path (Migrate.supported, run, sanitize): nothing errors, Coins and pets are untouched, the
--   daily record stays as it was (readable, ignored), the retired Week of Thaws mark is dropped, and no
--   achievement or state tier reads the old counter;
-- * the helpers the VIP daily reward and the Coin Packs still read (UTC day, 2-significant-digit rounding,
--   steady income without timed boosts) keep their rules (moved here from the removed Daily.spec).
-- Engine (Play with a player, t.skip otherwise): no daily remote exists under ReplicatedStorage.Remotes,
-- the state snapshot carries no `daily` record, and the VIP reward still reads the steady income.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net) :: any
local UiText = require(Shared.Config.UiText) :: any
local Achievements = require(Shared.Config.Achievements) :: any
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local DailyLogic = require(Shared.Logic.DailyLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local FocusGate = require(Shared.Logic.FocusGate) :: any
local Format = require(Shared.Format) :: any
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Migrate = require(Server:WaitForChild("Data"):WaitForChild("Migrate")) :: any
local Template = require(Server:WaitForChild("Data"):WaitForChild("Template")) :: any

-- Engine services, read only when a test needs them (the offline Lune runner has none).
local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

-- Coins a Format.short text stands for ("41K" -> 41000, "1.3K" -> 1300, "600" -> 600). Digits are
-- read as an integer and scaled by a power of ten, so "8.3Qa" stays exact near 2^53.
local SUFFIX = { K = 3, M = 6, B = 9, T = 12, Qa = 15 }
local function parseShort(s: string): number
	local whole, frac, suffix = string.match(s, "^(%d+)%.?(%d*)(%a*)$")
	assert(whole and frac and suffix, `not a short number: {s}`)
	local exp = if suffix == "" then 0 else SUFFIX[suffix]
	assert(exp, `unknown suffix in {s}`)
	return (tonumber(whole .. frac) :: number) * 10 ^ (exp - #frac)
end

local function has(list: { string }, name: string): boolean
	return table.find(list, name) ~= nil
end

-- Every source file of the game (path -> code with `--` comments removed): offline the files under
-- src/, in Studio the Source of every script the place holds from src/ (command bar or QA runTests).
-- nil when neither is readable.
local ROOTS = {
	{ path = { "ServerScriptService", "Server" }, dir = "src/server" },
	{ path = { "ReplicatedStorage", "Shared" }, dir = "src/shared" },
	{ path = { "StarterPlayer", "StarterPlayerScripts", "Client" }, dir = "src/client" },
	{ path = { "ReplicatedFirst" }, dir = "src/first" },
}

local function strip(code: string): string
	return (string.gsub(code, "%-%-[^\n]*", ""))
end

local function sources(): { [string]: string }?
	local okFs, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	if okFs and fs then
		local out: { [string]: string } = {}
		local function scan(dir: string)
			for _, name in fs.readDir(dir) do
				local path = `{dir}/{name}`
				if fs.isDir(path) then
					scan(path)
				elseif string.sub(name, -5) == ".luau" then
					out[path] = strip(fs.readFile(path))
				end
			end
		end
		for _, root in ROOTS do
			if fs.isDir(root.dir) then
				scan(root.dir)
			end
		end
		return if next(out) then out else nil
	end
	local out: { [string]: string } = {}
	local ok = pcall(function()
		for _, root in ROOTS do
			local node: Instance? = game
			for _, name in root.path do
				node = if node then node:FindFirstChild(name) else nil
			end
			if node then
				for _, d in (node :: Instance):GetDescendants() do
					if d:IsA("LuaSourceContainer") then
						out[d:GetFullName()] = strip((d :: any).Source)
					end
				end
			end
		end
	end)
	return if ok and next(out) then out else nil
end

-- A save as the store holds it before rev 168: a player on cycle day 5 who claimed today, 9 claims in
-- all and Week of Thaws done (the rev 111 row), with Coins, a zone and one pet.
local function oldSave(): any
	local d = deepCopy(Template)
	d.version = Migrate.CURRENT
	d.coins = 123456
	d.zones = { birch = true, amber = true }
	d.daily = { day = 5, lastClaim = 1765000000 }
	d.stats.dailyClaims = 9
	d.achievements.done["gen.daily"] = 1
	d.achievements.done["birch.catch5"] = 1
	d.pets = { p1 = { sp = "birch_fawn", r = "common", sz = 1, va = "normal", stars = 1 } }
	return d
end

-- the load path of Data/PlayerData: supported, migrate and sanitise a copy
local function load(data: any): (any, { string })
	assert(Migrate.supported(data), "save not supported")
	local copy = deepCopy(data)
	Migrate.run(copy)
	return copy, Migrate.sanitize(copy)
end

return function(t: any)
	-- Registries the client and server read: nothing names the daily reward.
	t.test("rev 168 registries: no daily remote, top button, card text, achievement row or stat", function()
		for _, list in { Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS } do
			for _, name in list do
				t.expect(`{name}:{string.find(string.lower(name), "daily", 1, true) == nil or name == "vipDaily"}`)
					.toBe(`{name}:true`)
			end
		end
		t.expect(has(Net.EVENTS, "DailyClaim")).toBe(false)
		t.expect(has(Net.FUNCTIONS, "GetDaily")).toBe(false)
		-- the top strip: Home and Settings only, in and out of Thaw focus
		t.expect(table.concat(HudLayout.TOP_ORDER, ",")).toBe("Home,Settings")
		t.expect(FocusGate.topVisible("Home", "focus")).toBe(true)
		t.expect(UiText.top.Daily).toBe(nil)
		t.expect(UiText.daily).toBe(nil)
		t.expect(UiText.reason["daily claimed"]).toBe(nil)
		-- the strip still lays out with the two buttons and no third slot on a phone and a desktop
		for _, size in { { 474, 36 }, { 1800, 58 } } do
			local s = HudLayout.topStrip(size[1], size[2])
			local names = {}
			for name in s.buttons do
				table.insert(names, name)
			end
			table.sort(names)
			t.expect(table.concat(names, ",")).toBe("Home,Settings")
		end
		-- no achievement row or tier reads daily claims; Week of Thaws is gone and its id is not reused
		t.expect(Achievements.byId["gen.daily"]).toBe(nil)
		t.expect(Achievements.STATS.dailyClaims).toBe(nil)
		for _, a in Achievements.list do
			for _, tier in a.tiers do
				t.expect(`{a.id}:{tier.rule.value == "dailyClaims"}`).toBe(`{a.id}:false`)
			end
		end
		-- the economy numbers of the daily reward are gone (VIP daily keeps its own, Logic/ShopLogic)
		t.expect(EconomyData.daily).toBe(nil)
	end)

	-- The game's source: no module, require, remote, grant, toast or profile read of the daily reward.
	t.test("rev 168 source: no daily module, remote, grant, toast or profile read remains", function()
		local all = sources()
		if not all then
			t.skip("needs the source files (offline runner) or the scripts' Source (Studio command bar)")
			return
		end
		local found: { string } = {}
		local function forbid(path: string, code: string, needle: string, plain: boolean)
			if string.find(code, needle, 1, plain) then
				table.insert(found, `{path}: {needle}`)
			end
		end
		local count = 0
		for path, code in all do
			count += 1
			local name = string.match(path, "([^/%.]+)%.luau$") or string.match(path, "([^%.]+)$") or path
			t.expect(`{path}:{name == "Daily" or name == "DailyLayout" or name == "DailyController"}`)
				.toBe(`{path}:false`)
			for _, needle in
				{
					'"DailyClaim"',
					'"GetDaily"',
					"DailyController",
					"DailyLayout",
					"Systems.Daily)",
					"Parent.Daily)",
					"Config.Daily)",
					"UiText.daily",
					"onClaimed",
				}
			do
				forbid(path, code, needle, true)
			end
			-- a Coins grant with source Daily, the claim toast, the profile's daily record (Template keeps it)
			forbid(path, code, 'Wallet%.add%([^\n]*"Daily"', false)
			forbid(path, code, 'FireClient%([^\n]*"daily"', false)
			forbid(path, code, '[^%w_]kind == "daily"', false)
			forbid(path, code, "profile%.daily[^%w_]", false)
			forbid(path, code, "stats%.dailyClaims", false)
			forbid(path, code, '"Daily"%s*=%s*true', false)
			forbid(path, code, "[^%w_]Daily%s*=%s*true", false)
		end
		-- the Migrate clamp of the old counter is the one allowed reader (it keeps old saves loading)
		local kept: { string } = {}
		for _, f in found do
			if not (string.find(f, "Data[/%.]Migrate") and string.find(f, "dailyClaims", 1, true)) then
				table.insert(kept, f)
			end
		end
		t.expect(count > 100).toBe(true)
		t.expect(table.concat(kept, "\n")).toBe("")
	end)

	-- Owner rule (never treat a load failure as a new player): an old save loads and keeps everything.
	t.test("rev 168 an old save with daily fields loads: Coins and pets kept, the record ignored", function()
		local stored = oldSave()
		local loaded, repaired = load(stored)
		t.expect(loaded.version).toBe(Migrate.CURRENT)
		t.expect(loaded.coins).toBe(123456)
		t.expect(loaded.zones.amber).toBe(true)
		t.expect(loaded.pets.p1 ~= nil).toBe(true)
		-- the record is left as it was: readable by an older server, read by nothing here
		t.expect(loaded.daily.day).toBe(5)
		t.expect(loaded.daily.lastClaim).toBe(1765000000)
		t.expect(loaded.stats.dailyClaims).toBe(9)
		-- the retired row's done mark is an unknown id now: dropped on load, the other marks kept
		t.expect(loaded.achievements.done["gen.daily"]).toBe(nil)
		t.expect(loaded.achievements.done["birch.catch5"]).toBe(1)
		t.expect(table.find(repaired, "achievements.done.gen.daily") ~= nil).toBe(true)
		-- a second load changes nothing more (stable)
		local again, repaired2 = load(loaded)
		t.expect(again.coins).toBe(123456)
		t.expect(table.find(repaired2, "achievements.done.gen.daily")).toBe(nil)
		-- no state tier is due from the old counter or the old record
		for _, c in AchievementLogic.due(again) do
			t.expect(c.ach.id == "gen.daily").toBe(false)
		end
		-- a broken old counter is clamped, never an error; a missing record is filled by the template
		local broken = oldSave()
		broken.stats.dailyClaims = -3
		local fixed = load(broken)
		t.expect(fixed.stats.dailyClaims).toBe(0)
		local nan = oldSave()
		nan.stats.dailyClaims = 0 / 0
		t.expect(load(nan).stats.dailyClaims).toBe(0)
		local none = oldSave()
		none.daily = nil
		none.stats.dailyClaims = nil
		local fresh = load(none)
		t.expect(fresh.coins).toBe(123456)
		-- a version 3 save (before rev 111) with a daily record migrates as before
		local v3 = oldSave()
		v3.version = 3
		v3.achievements = nil
		v3.style = nil
		v3.stats.dailyClaims = nil
		local migrated = load(v3)
		t.expect(migrated.version).toBe(Migrate.CURRENT)
		t.expect(migrated.coins).toBe(123456)
		t.expect(migrated.daily.day).toBe(5)
	end)

	-- Kept helpers (moved from the removed Daily.spec): the VIP daily reward and the Coin Packs read them.
	t.test("rev 168 kept helpers: UTC day, 2 significant digits, steady income without timed boosts", function()
		local midnight = 20000 * 86400
		t.expect(DailyLogic.utcDay(midnight + 86399)).toBe(20000)
		t.expect(DailyLogic.canClaim(0, midnight)).toBe(true)
		t.expect(DailyLogic.canClaim(midnight + 10, midnight + 86399)).toBe(false)
		t.expect(DailyLogic.canClaim(midnight + 86399, midnight + 86400)).toBe(true)
		local cases = {
			{ 41234, 41000 },
			{ 1250, 1300 },
			{ 1249, 1200 },
			{ 99.5, 100 },
			{ 995, 1000 },
			{ 12.4, 12 },
			{ 7, 7 },
			{ 0, 0 },
			{ -5, 0 },
			{ 0 / 0, 0 },
			{ math.huge, 0 },
		}
		for _, c in cases do
			t.expect(`{c[1]}:{DailyLogic.nice(c[1])}`).toBe(`{c[1]}:{c[2]}`)
		end
		t.expect(DailyLogic.nice(1e300)).toBe(Economy.MAX_COINS)
		-- a rounded amount is stable and reads back exactly from its short form (the VIP card and the coin
		-- packs show Format.short)
		local n = 0.37
		while n < 1e13 do
			local v = DailyLogic.nice(n * 60)
			t.expect(`{v}:{DailyLogic.nice(v) == v and parseShort(Format.short(v)) == v}`).toBe(`{v}:true`)
			n *= 1.9
		end
		-- steady income: Income Rush and the festival are left out, the rest stays
		local liveOps = require(Shared.Logic.LiveOpsLogic) :: any
		local flags = {
			incomeRush = true,
			festival = true,
			heatRush = true,
			doubleCoins = true,
			vip = true,
			live = liveOps.modifiers({ income = { mult = 2 }, coins = { mult = 2 } }),
		}
		local steady = DailyLogic.steadyFlags(flags)
		t.expect(steady.incomeRush).toBe(nil)
		t.expect(steady.festival).toBe(nil)
		t.expect(steady.live).toBe(nil)
		t.expect(#flags.live).toBe(2)
		t.expect(steady.doubleCoins).toBe(true)
		t.expect(steady.vip).toBe(true)
		t.expect(flags.incomeRush).toBe(true) -- the caller's table is not changed
		local bonus = 0.1
		local current = EconomyLogic.incomeMult(flags, bonus)
		local mult = EconomyLogic.incomeMult(steady, bonus)
		-- 50 Coins/s of pets, Bestiary +10 %, Double Coins: 110/s steady whatever the boosts
		t.expect(math.abs(DailyLogic.steadyIncome(50 * current, current, mult) - 110) < 1e-9).toBe(true)
		t.expect(DailyLogic.steadyIncome(0, 2, 1)).toBe(0)
		t.expect(DailyLogic.steadyIncome(100, 0, 1)).toBe(0)
		t.expect(DailyLogic.steadyIncome(0 / 0, 2, 1)).toBe(0)
	end)

	t.test("rev 168 engine: no daily remote in Play, no daily record in the state snapshot", function()
		local RunService = service("RunService")
		local p = QaTarget.player()
		if not RunService or not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		t.expect(remotes ~= nil).toBe(true)
		for _, name in { "DailyClaim", "GetDaily" } do
			t.expect(`{name}:{(remotes :: Instance):FindFirstChild(name) == nil}`).toBe(`{name}:true`)
		end
		local Systems = Server:WaitForChild("Systems")
		t.expect(Systems:FindFirstChild("Daily")).toBe(nil)
		local Sync = require(Systems:WaitForChild("Sync")) :: any
		local SteadyIncome = require(Systems:WaitForChild("SteadyIncome")) :: any
		local VipDaily = require(Systems:WaitForChild("VipDaily")) :: any
		local snap = Sync.snapshot(p)
		t.expect(snap ~= nil).toBe(true)
		t.expect((snap :: any).daily).toBe(nil)
		-- the VIP reward still pays from the steady income (SHP-03; Systems/SteadyIncome)
		local ShopLogic = require(Shared.Logic.ShopLogic) :: any
		t.expect(VipDaily.amount(p)).toBe(ShopLogic.vipAmount(SteadyIncome.get(p)))
	end)
end
