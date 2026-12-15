--!strict
-- SAFE-01 (spec rev 166, R49, §4 Security Prevention): remote contracts and the Guard pipeline, offline.
-- Every expected outcome here is literal or comes from tests/SecurityDomains (the independent oracle: domains,
-- budgets, call shapes, identifier policy), never from Net/Contracts or Net/Validate (Codex test review
-- 2026-12-10). Resolution of that review: docs/reviews/SAFE-01-codex-test-review.md.
--   AC1  Shared/Net lists every remote once, each with one contract of its direction and its literal budget;
--        argument specs are well formed and every named validator answers its literal cases (and agrees with
--        the handler's parser); every refusal reason a remote's sources return has the literal class of that
--        remote; only Net/Guard connects remotes; one literal registration per client-to-server remote, on
--        its system's start path; every official client call site has an honest shape; a remote whose
--        transport cannot bind stays missing.
--   AC2  (Guard layer) the real Guard pipeline of every contract with a recording stub handler: the client's
--        own call shapes arrive unchanged; the hostile corpus, boundaries, nested malformed lists, omitted
--        trailing arguments and extra arguments are refused "args" exactly where the oracle says, with the
--        oracle's reason; the trace report shape follows the protocol; TraceBegin's argument refusals echo the
--        focus; server-to-client sinks bind reliable / unreliable and refuse a client "direction"; handler
--        refusals carry their class and an accepted call none; a RemoteFunction call in flight makes only that
--        player's next call of it busy, and every ending clears it.
--   AC3  (Guard layer) 500 calls of every remote in one second: at most burst + rate pass (literal budgets),
--        the handler sees exactly the passed calls, the drops reach the hooks aggregated; another player's
--        valid calls and the flooding player's other remotes are served; the drop window's timer reports the
--        rest and a new window carries what was left.
-- The engine half (real handlers, live profiles, state before and after) is SecurityFuzz.spec. The Guard
-- harness needs a Guard with no registrations: it runs offline (lune run tools/sim/run_specs.luau --dom
-- SecurityContract.spec) and skips in a running server. The source reads need the offline runner too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = Shared:WaitForChild("Logic")
local NetFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Net")
local Net = require(Shared:WaitForChild("Net")) :: any
local Contracts = require(NetFolder:WaitForChild("Contracts")) :: any
local Validate = require(NetFolder:WaitForChild("Validate")) :: any
local RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any
local BeamLogic = require(Logic:WaitForChild("BeamLogic")) :: any
local TradeLogic = require(Logic:WaitForChild("TradeLogic")) :: any
local PetLogic = require(Logic:WaitForChild("PetLogic")) :: any
local PetNameLogic = require(Logic:WaitForChild("PetNameLogic")) :: any
local SecurityCorpus = require(script.Parent:WaitForChild("SecurityCorpus")) :: any
local D = require(script.Parent:WaitForChild("SecurityDomains")) :: any

local P = D.P
local UID = D.UID
local UID2 = "7c9e6679-7425-40de-944b-e07fc1f90ae7"
local UID3 = "16fd2706-8baf-433b-82eb-8c7fada847da"

type Args = { [number]: any, n: number }

-- Refusal classes (docs/notes/ANTICHEAT-RBAC-166.md section 3), literal: a reason reclassified in Net/Contracts
-- fails here until this table is changed with it (Codex test review 2026-12-10 #5).
local CLASS_SET = { stale = true, forge = true, args = true, rate = true, paused = true, error = true }
local STALE = {
	"stale",
	"quiet",
	"moved",
	"cooldown",
	"busy",
	"face",
	"sight",
	"heat",
	"too far",
	"reserved",
	"helpers",
	"rite",
	"shell",
	"layer",
	"power",
	"not yours",
	"Collection full",
	"collection full",
	"partner full",
	"owner left",
	"not enough coins",
	"nothing to release",
	"in trade",
	"trade",
	"locked",
	"bound",
	"exhibit",
	"follower",
	"follow",
	"show",
	"stored",
	"slots",
	"swap",
	"hidden",
	"members",
	"place",
	"empty",
	"build none",
	"build empty",
	"renaming",
	"name filter",
	"name long",
	"name invalid",
	"name blank",
	"vip claimed",
	"in progress",
	"not vip",
	"restricted",
	"unavailable",
	"Trade in progress",
	"Under review",
	"Not available for your account",
	"Already yours",
	"Boost full (4 h max)",
	"Amount changed",
	"Coins full",
	"Festival full",

	"boost full",
	"vouchers full",
	"grant waiting",
	"no trade",
	"invite gone",
	"invite expired",
	"absent",
	"trade off",
	"your trade off",
	"trade policy",
	"voucher policy",
	"not enough vouchers",
	"their vouchers full",
	"trade far",
	"trading",
	"you trading",
	"invite pending",
	"invite limit",
	"invite cooldown",
	"trade closing",
	"trade cooldown",
	"trade limit",
	"partner cooldown",
	"trade focus",
	"you focus",
	"trade bound",
	"shelved",
	"changed",
	"not ready",
	"range",
	"order",
	"species",
	"zone",
	"profile",
}
local FORGE = {
	"not owned",
	"owned",
	"locked zone",
	"max level",
	"max stars",
	"no match",
	"duplicate",
	"too many",
	"invite not yours",
	"self",
	"offer full",
	"unknown voucher",
	"voucher count",
	"not earned",
	"unknown title",
	"unknown",
	"unowned",
	"slot locked",
}
local ARGS = { "option", "type", "length", "kind", "no travel" }
local ERRORS = { "invalid state", "mode", "release error" }
-- Guard's own reasons (before or around a handler); `paused` and `starting` are the kill switches' (SAFE-05)
local GUARD = {
	rate = "rate",
	args = "args",
	error = "error",
	refused = "error",
	paused = "paused",
	starting = "paused",
	direction = "forge",
}
-- SAFE-05 kill-switch gates (literal, from GAME_SPEC §4 Security "Containment" and Config/KillSwitches): the
-- remote, the mechanic switch its handler asks, and whether that switch is fail-closed ("starting" first).
local KILL_GATES: { { remote: string, id: string, closed: boolean } } = {
	{ remote = "TradeInvite", id = "trade", closed = true },
	{ remote = "TradeRespond", id = "trade", closed = true },
	{ remote = "TradeSetOffer", id = "trade", closed = true },
	{ remote = "TradeReady", id = "trade", closed = true },
	{ remote = "TradeConfirm", id = "trade", closed = true },
	{ remote = "PetAction", id = "release", closed = false },
	{ remote = "PetAction", id = "evolve", closed = false },
	{ remote = "PetRename", id = "rename", closed = false },
	{ remote = "VoucherAction", id = "voucherUse", closed = false },
	{ remote = "ShopAction", id = "shop", closed = false },
	{ remote = "ShopAction", id = "vipDaily", closed = false },
}
-- a remote's own meaning of a word
local OVERRIDES: { [string]: { [string]: string } } = {
	StaffCommand = { ["player left"] = "stale", loading = "stale", ["review failed"] = "stale", command = "args" },
	TradeSetOffer = { bound = "forge" },
	VoucherAction = { args = "forge" },
	ShopAction = { owned = "stale" }, -- the pass or offer is owned already (an honest second tap)
}

local EXPECTED: { [string]: string } = {}
for class, list in { stale = STALE, forge = FORGE, args = ARGS, error = ERRORS } :: { [string]: { string } } do
	for _, reason in list do
		EXPECTED[reason] = class
	end
end

local function expectedClass(remote: string, reason: string): string?
	local own = OVERRIDES[remote]
	if own and own[reason] then
		return own[reason]
	end
	return GUARD[reason] or EXPECTED[reason]
end

-- Literals on refusal lines of a contract's sources that are not refusals of a remote (where they come from).
local NOT_REFUSALS: { [string]: string } = {
	player = "Systems/Upgrades QA command buyUpgrade (no remote)",
	["player id"] = "Logic/PurchaseLogic receipt parsing (ProcessReceipt, no remote)",
	["product id"] = "Logic/PurchaseLogic receipt parsing (ProcessReceipt, no remote)",
	["purchase id"] = "Logic/PurchaseLogic receipt parsing (ProcessReceipt, no remote)",
	receipt = "Logic/PurchaseLogic receipt parsing (ProcessReceipt, no remote)",
}

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Source files (offline runner only).
local function fsModule(): any?
	local ok, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	return if ok then fs else nil
end

-- Code without comments.
local function code(text: string): string
	return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
end

local function luauFiles(fs: any, dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			luauFiles(fs, path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
end

-- Names listed more than once across Shared/Net's three lists (a set would collapse them).
local function repeated(...: { string }): { string }
	local seen: { [string]: number } = {}
	for _, list in { ... } do
		for _, name in list do
			seen[name] = (seen[name] or 0) + 1
		end
	end
	local out = {}
	for name, n in seen do
		if n > 1 then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

-- Argument lists of a call starting at `open` (the index of its "("): the text between the parentheses and
-- the index after the closing one. Strings and nested brackets are skipped.
local function callArgs(src: string, open: number): (string?, number)
	local depth = 0
	local i = open
	local quote: string? = nil
	while i <= #src do
		local ch = string.sub(src, i, i)
		if quote then
			if ch == "\\" then
				i += 1
			elseif ch == quote then
				quote = nil
			end
		elseif ch == '"' or ch == "'" or ch == "`" then
			quote = ch
		elseif ch == "(" or ch == "{" or ch == "[" then
			depth += 1
		elseif ch == ")" or ch == "}" or ch == "]" then
			depth -= 1
			if depth == 0 then
				return string.sub(src, open + 1, i - 1), i + 1
			end
		end
		i += 1
	end
	return nil, i
end

-- Top-level arguments in an argument list's text.
local function arity(text: string): number
	if string.match(text, "^%s*$") then
		return 0
	end
	local depth, n = 0, 1
	local quote: string? = nil
	local i = 1
	while i <= #text do
		local ch = string.sub(text, i, i)
		if quote then
			if ch == "\\" then
				i += 1
			elseif ch == quote then
				quote = nil
			end
		elseif ch == '"' or ch == "'" or ch == "`" then
			quote = ch
		elseif ch == "(" or ch == "{" or ch == "[" then
			depth += 1
		elseif ch == ")" or ch == "}" or ch == "]" then
			depth -= 1
		elseif ch == "," and depth == 0 then
			n += 1
		end
		i += 1
	end
	return n
end

-- A client remote picked at run time: the remotes it can name (the expression as written in src/client).
local DYNAMIC: { [string]: { string } } = {
	["HuddlesLayout.actionRemote(view)"] = { "HuddleFollow", "HuddleBase" },
}

-- The offline Guard harness: the real Guard with a recording transport and stub handlers --------------------

type Call = { player: any, args: { [number]: any, n: number }, n: number }
type Refusal = { player: any, remote: string, reason: string, count: number, class: string }

type Harness = {
	Guard: any,
	calls: { [string]: { Call } },
	refusals: { Refusal },
	notices: { { player: any, payload: { [string]: any } } },
	logs: { string },
	behaviour: { [string]: (...any) -> ...any },
	bound: { [string]: { binding: string, pipeline: (...any) -> ...any } },
}

local harness: Harness? = nil

local function stub(h: Harness, name: string, kind: string): (player: any, ...any) -> ...any
	return function(player: any, ...: any): ...any
		table.insert(h.calls[name], { player = player, args = table.pack(...) :: any, n = select("#", ...) })
		local b = h.behaviour[name]
		if b then
			return b(...)
		end
		return if kind == "function" then "answer" else true
	end
end

local function setup(t: any): Harness
	if RunService:IsRunning() then
		t.skip("offline Guard harness (needs a Guard with no registrations); the engine half is SecurityFuzz.spec")
	end
	if type(task) ~= "table" or type((task :: any).delay) ~= "function" then
		t.skip("the offline Guard harness needs the task shim (run_specs --dom)")
	end
	if harness then
		return harness
	end
	local Guard = require(NetFolder:WaitForChild("Guard")) :: any
	local h: Harness = {
		Guard = Guard,
		calls = {},
		refusals = {},
		notices = {},
		logs = {},
		behaviour = {},
		bound = {},
	}
	Guard.setTransport({
		listen = function(name: string, binding: string, pipeline: any)
			h.bound[name] = { binding = binding, pipeline = pipeline }
		end,
		notify = function(player: any, payload: { [string]: any })
			table.insert(h.notices, { player = player, payload = payload })
		end,
		log = function(line: string)
			table.insert(h.logs, line)
		end,
	})
	Guard.onReject(function(player: any, remote: string, reason: string, n: number, class: string)
		table.insert(h.refusals, { player = player, remote = remote, reason = reason, count = n, class = class })
	end)
	for name, contract in Contracts.REMOTES do
		h.calls[name] = {}
		if contract.kind == "event" then
			Guard.on(name, stub(h, name, "event"))
		elseif contract.kind == "function" then
			Guard.onInvoke(name, stub(h, name, "function"))
		end
	end
	Guard.start()
	harness = h
	return h
end

-- A fake clock for RateLimit: every call gets a full bucket unless a test steps it itself.
local now = 1_000_000
local function freshClock()
	now += 1000
	RateLimit.setClock(function()
		return now
	end)
end

-- A call exactly as the transport delivers it: through the pipeline Guard bound (pcall'd: (ok, answer)).
local function send(h: Harness, name: string, player: any, args: { [number]: any }, n: number): (boolean, any)
	local bound = h.bound[name]
	if not bound then
		return false, `{name}: nothing bound`
	end
	return pcall(function()
		return bound.pipeline(player, table.unpack(args, 1, n))
	end)
end

local function standIn(id: number): any
	return { Name = `StandIn{id}`, UserId = -id }
end

-- The records after index `from` (refusals, notices, logs).
local function since<T>(list: { T }, from: number): { T }
	local out = {}
	for k = from + 1, #list do
		table.insert(out, list[k])
	end
	return out
end

-- "" when `r` is exactly one refusal with these fields, else what differs.
local function oneRefusal(list: { Refusal }, player: any, remote: string, reason: string, class: string): string
	if #list ~= 1 then
		local seen = {}
		for _, r in list do
			table.insert(seen, `{r.remote} {r.reason}/{r.class} x{r.count}`)
		end
		return `{#list} refusals ({table.concat(seen, "; ")}), want one {reason}/{class}`
	end
	local r = list[1]
	local got = `{r.player == player} {r.remote} {r.reason} {r.class} {r.count}`
	local want = `true {remote} {reason} {class} 1`
	return if got == want then "" else `refusal {got}, want {want}`
end

-- A fresh Guard module (no registrations) for a test that must break a bind.
local function freshGuard(): any
	local node: any = NetFolder:WaitForChild("Guard")
	if typeof(node) == "Instance" then
		local copy = node:Clone()
		copy.Parent = node.Parent
		local g = require(copy) :: any
		copy:Destroy()
		return g
	end
	return require(table.clone(node) :: any) :: any
end

return function(t: any)
	-- AC1 ---------------------------------------------------------------------------------------------------

	t.test("SAFE-01-AC1 Shared/Net lists each remote once with one contract of its direction and budget", function()
		local fails = {}
		-- RemoteInventoryRejectsDuplicates: the detector itself finds a planted repeat
		t.expect(table.concat(repeated({ "A", "B" }, { "B" }, {}), ",")).toBe("B")
		t.expect(table.concat(repeated({ "A", "A" }, {}, {}), ",")).toBe("A")
		local dupes = repeated(Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS)
		t.expect(table.concat(dupes, ", ")).toBe("")
		local names: { [string]: string } = {}
		for list, kind in { [Net.EVENTS] = "event", [Net.UNRELIABLE] = "unreliable", [Net.FUNCTIONS] = "function" } do
			for _, n in list :: { string } do
				names[n] = kind
			end
		end
		-- 25 client-to-server events, 2 functions and 9 sinks (spec rev 168 removed DailyClaim and GetDaily)
		t.expect(#Net.EVENTS + #Net.UNRELIABLE + #Net.FUNCTIONS).toBe(37)
		for name, list in names do
			local c = Contracts.REMOTES[name]
			if not c then
				table.insert(fails, `{name}: no contract`)
				continue
			end
			local s2c = D.SERVER_TO_CLIENT[name]
			local want = if s2c then "s2c" elseif list == "function" then "function" else "event"
			if c.kind ~= want then
				table.insert(fails, `{name}: kind {c.kind}, want {want}`)
			end
			if (list == "unreliable") ~= (s2c == "unreliable") or (list == "unreliable") ~= (c.unreliable == true) then
				table.insert(fails, `{name}: unreliable in Shared/Net {list == "unreliable"}, contract {c.unreliable}`)
			end
			local budget = D.BUDGETS[name]
			if not budget then
				table.insert(fails, `{name}: no literal budget in tests/SecurityDomains`)
			elseif c.rate ~= budget[1] or c.burst ~= budget[2] then
				table.insert(fails, `{name}: rate {c.rate} burst {c.burst}, want {budget[1]}/{budget[2]}`)
			end
			if type(c.args) ~= "table" then
				table.insert(fails, `{name}: no args list`)
			end
		end
		for name in Contracts.REMOTES do
			if names[name] == nil then
				table.insert(fails, `{name}: a contract for a remote Shared/Net does not create`)
			end
		end
		for name in D.SERVER_TO_CLIENT do
			if names[name] == nil then
				table.insert(fails, `{name}: listed server-to-client but not in Shared/Net`)
			end
		end
		t.expect(count(D.BUDGETS)).toBe(37)
		t.expect(names.FtueStep).toBe(nil)
		t.expect(Contracts.REMOTES.FtueStep).toBe(nil)
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test("SAFE-01-AC1 argument specs are well formed: known kinds, finite ordered limits, enum contents", function()
		local fails = {}
		local kinds =
			{ number = true, int = true, string = true, bool = true, enum = true, userId = true, check = true }
		local finite = function(v: any): boolean
			return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
		end
		local checked = 0
		for name, c in Contracts.REMOTES do
			local domains = D.DOMAINS[name]
			if c.kind ~= "s2c" and (not domains or #domains ~= #c.args) then
				table.insert(fails, `{name}: {#c.args} contract args, {domains and #domains or "no"} domains`)
			end
			if c.kind == "s2c" and #c.args ~= 0 then
				table.insert(fails, `{name}: a server-to-client sink takes no argument`)
			end
			for i, spec in c.args do
				local where = `{name} arg{i}`
				if not kinds[spec.kind] then
					table.insert(fails, `{where}: kind {spec.kind}`)
				end
				if spec.min ~= nil and not finite(spec.min) then
					table.insert(fails, `{where}: min {spec.min}`)
				end
				if spec.max ~= nil and not finite(spec.max) then
					table.insert(fails, `{where}: max {spec.max}`)
				end
				if spec.min ~= nil and spec.max ~= nil and spec.min > spec.max then
					table.insert(fails, `{where}: min {spec.min} > max {spec.max}`)
				end
				if spec.kind == "string" then
					local m = spec.maxLength
					if not finite(m) or m < 1 or m % 1 ~= 0 then
						table.insert(fails, `{where}: maxLength {m}`)
					end
				end
				if spec.kind == "enum" then
					local n = 0
					for k, v in spec.options or {} do
						n += 1
						if type(k) ~= "string" or v ~= true then
							table.insert(fails, `{where}: option {tostring(k)} = {tostring(v)}`)
						end
					end
					if n == 0 then
						table.insert(fails, `{where}: an enum without options`)
					end
				end
				if spec.kind == "check" then
					checked += 1
					local mod, fnName = string.match(spec.validator or "", "^(%w+)%.(%w+)$")
					local fn: any = nil
					if mod == "Contracts" then
						fn = Contracts[fnName :: string]
					elseif mod and Logic:FindFirstChild(mod :: string) then
						fn = (require(Logic:FindFirstChild(mod :: string) :: any) :: any)[fnName :: string]
					end
					if type(spec.fn) ~= "function" or fn ~= spec.fn then
						table.insert(fails, `{where}: validator {spec.validator} does not name its fn`)
					end
				end
			end
		end
		t.expect(checked).toBe(7) -- StaffCommand, PetAction, TradeSetOffer x2, SettingSet, TraceUpdate x2 at SAFE-01
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test("SAFE-01-AC1 named validators answer their literal cases and agree with the handlers' parsers", function()
		local fails = {}
		local function uids(n: number): { string }
			local out = {}
			for i = 1, n do
				out[i] = `{UID}{i}`
			end
			return out
		end
		local keyed: { [any]: any } = { UID }
		keyed.x = UID2
		local CASES: { [string]: { { any } } } = {
			["Contracts.uidOrUids"] = {
				{ UID, true },
				{ { UID }, true },
				{ { UID, UID2, UID3 }, true },
				{ uids(128), true },
				{ uids(129), false },
				{ {}, false },
				{ "", false },
				{ 5, false },
				{ { 5 }, false },
				{ { UID, "a\u{200B}b" }, false },
				{ { [1] = UID, [3] = UID2 } :: any, false },
				{ keyed, false },
				{ "a\u{85}b", false },
			},
			["Contracts.staffArgs"] = {
				{ {}, true },
				{ { value = "id" }, true },
				{ { value = "" }, false },
				{ { value = string.rep("a", 65) }, false },
				{ { x = "extra" }, false },
				{ { value = {} }, false },
				{ false, false },
			},
			["Contracts.uidList"] = {
				{ {}, true },
				{ { UID, UID2 }, true },
				{ uids(64), true },
				{ uids(65), false },
				{ { UID, 5 } :: { any }, false },
				{ { UID, "\u{FEFF}x" }, false },
				{ UID, false },
			},
			["Contracts.voucherMap"] = {
				{ {}, true },
				{ { festival = 1, incomeRush = 2 }, true },
				{ { [""] = 1 }, false },
				{ { [string.rep("x", 33)] = 1 }, false },
				{ { ["coin pack"] = 1 }, false },
				{ { 1 }, false },
				{ { vip = "1" }, false },
				{ { vip = math.huge }, false },
				{ { vip = 0 / 0 }, false },
				{ false, false },
			},
			["Contracts.settingValue"] = {
				{ true, true },
				{ false, true },
				{ 0.4, true },
				{ 7, true },
				{ 0 / 0, false },
				{ math.huge, false },
				{ "x", false },
				{ {}, false },
			},
			["OverheatLogic.wireOk"] = {
				{ 0, true },
				{ 1.5, true },
				{ 1.50001, false },
				{ -0.0001, false },
				{ 0 / 0, false },
				{ "1", false },
			},
			["TraceLogic.samplesOk"] = D.SAMPLE_CASES,
		}
		local seen = 0
		for name, c in Contracts.REMOTES do
			for i, spec in c.args do
				if spec.kind ~= "check" then
					continue
				end
				local cases = CASES[spec.validator]
				if not cases then
					table.insert(fails, `{name} arg{i}: validator {spec.validator} has no literal cases here`)
					continue
				end
				for k, case in cases do
					local value, want = case[#case - 1], case[#case]
					local ok, got = pcall(spec.fn, value)
					if not ok or got ~= want then
						table.insert(fails, `{spec.validator} case {k}: {tostring(got)}, want {tostring(want)}`)
					end
					seen += 1
				end
			end
		end
		t.expect(seen).toBe(68) -- every literal case at SAFE-01
		-- the handlers' parsers take every shape the contract admits and refuse the rest with a classed reason
		local function parsed(remote: string, value: any, list: any, why: any, want: string?)
			local got = if list ~= nil then "ok" else tostring(why)
			if got ~= (want or "ok") then
				table.insert(fails, `{remote} parser: {got}, want {want or "ok"}`)
			end
			if list == nil and expectedClass(remote, why) == nil then
				table.insert(fails, `{remote} parser reason {why}: no literal class`)
			end
			local admitted = false
			for _, spec in Contracts.get(remote).args do
				if spec.kind == "check" and spec.fn(value) then
					admitted = true
				end
			end
			if not admitted then
				table.insert(fails, `{remote}: the contract refuses a shape the parser is meant to judge`)
			end
		end
		parsed("TradeSetOffer", { UID, UID2 }, (TradeLogic.parseOffer(1, { UID, UID2 })))
		parsed("TradeSetOffer", {}, (TradeLogic.parseOffer(1, {})))
		parsed(
			"TradeSetOffer",
			uids(7),
			select(1, TradeLogic.parseOffer(1, uids(7))),
			select(2, TradeLogic.parseOffer(1, uids(7))),
			"offer full"
		)
		parsed(
			"TradeSetOffer",
			{ UID, UID },
			select(1, TradeLogic.parseOffer(1, { UID, UID })),
			select(2, TradeLogic.parseOffer(1, { UID, UID })),
			"duplicate"
		)
		parsed("PetAction", { UID }, PetLogic.parseUids({ UID }))
		parsed(
			"PetAction",
			{ UID, UID },
			select(1, PetLogic.parseUids({ UID, UID })),
			select(2, PetLogic.parseUids({ UID, UID })),
			"duplicate"
		)
		parsed(
			"PetAction",
			uids(101),
			select(1, PetLogic.parseUids(uids(101))),
			select(2, PetLogic.parseUids(uids(101))),
			"too many"
		)
		parsed("PetAction", { UID, UID2, UID3 }, PetLogic.parseEvolve({ UID, UID2, UID3 }))
		parsed(
			"PetAction",
			{ UID, UID2 },
			select(1, PetLogic.parseEvolve({ UID, UID2 })),
			select(2, PetLogic.parseEvolve({ UID, UID2 })),
			"args"
		)
		-- the handlers call those parsers (source, offline)
		local fs = fsModule()
		if fs then
			local trade = fs.readFile("src/server/Systems/Trade.luau")
			local pets = fs.readFile("src/shared/Logic/PetLogic.luau")
			for _, pair in
				{
					{ trade, "TradeLogic.parseOffer(" },
					{ pets, "PetLogic.parseUids(value)" },
					{ pets, "PetLogic.parseEvolve(value)" },
				}
			do
				if not string.find(code(pair[1]), pair[2], 1, true) then
					table.insert(fails, `the handler does not call {pair[2]}`)
				end
			end
		end
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test("SAFE-01-AC1 refusal classes match each remote's semantics (literal reason / class pairs)", function()
		local fails = {}
		local valid = {}
		for _, c in Contracts.CLASSES do
			valid[c] = true
		end
		t.expect(count(valid)).toBe(6)
		for c in CLASS_SET do
			if not valid[c] then
				table.insert(fails, `class {c} missing from Contracts.CLASSES`)
			end
		end
		-- every reason Net/Contracts classes is in the literal table with the same class, and the reverse
		for reason, class in Contracts.REASONS do
			if EXPECTED[reason] ~= class then
				table.insert(fails, `"{reason}": Contracts {class}, literal {tostring(EXPECTED[reason])}`)
			end
		end
		for reason, class in EXPECTED do
			if Contracts.REASONS[reason] ~= class then
				table.insert(fails, `"{reason}": literal {class}, Contracts {tostring(Contracts.REASONS[reason])}`)
			end
		end
		for reason, class in GUARD do
			if Contracts.GUARD_REASONS[reason] ~= class then
				table.insert(fails, `Guard "{reason}": {tostring(Contracts.GUARD_REASONS[reason])}, want {class}`)
			end
		end
		t.expect(count(Contracts.GUARD_REASONS)).toBe(count(GUARD))
		for name, c in Contracts.REMOTES do
			for reason, class in c.classes or {} do
				if OVERRIDES[name] == nil or OVERRIDES[name][reason] ~= class then
					table.insert(fails, `{name} "{reason}" -> {class}: no such literal override`)
				end
			end
		end
		for name, own in OVERRIDES do
			for reason, class in own do
				if Contracts.classOf(name, reason) ~= class then
					table.insert(fails, `{name} "{reason}": {tostring(Contracts.classOf(name, reason))}, want {class}`)
				end
			end
		end
		-- the design's examples (docs/notes/ANTICHEAT-RBAC-166.md section 3)
		t.expect(Contracts.classOf("TradeSetOffer", "not owned")).toBe("forge") -- an unowned uid in an offer
		t.expect(Contracts.classOf("TitleEquip", "unknown title")).toBe("forge")
		t.expect(Contracts.classOf("TraceBegin", "locked zone")).toBe("forge") -- a block of another zone
		t.expect(Contracts.classOf("BuyUpgrade", "max level")).toBe("forge")
		t.expect(Contracts.classOf("TradeCancel", "no trade")).toBe("stale") -- a closed window
		t.expect(Contracts.classOf("TraceBegin", "cooldown")).toBe("stale") -- an honest wait, never scored
		t.expect(Contracts.classOf("ShopAction", "owned")).toBe("stale")
		t.expect(Contracts.classOf("PetFollow", "owned")).toBe("forge")
		t.expect(Contracts.classOf("TitleEquip", "qa-not-a-reason")).toBe(nil)
		t.expect(Contracts.classOf("TradeConfirm", "starting")).toBe("paused") -- SAFE-05: trade before a read
		t.expect(Contracts.classOf("ShopAction", "paused")).toBe("paused")
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test(
		"SAFE-01-AC1 source read: every refusal a remote's sources return has that remote's literal class",
		function()
			local fs = fsModule()
			if not fs then
				t.skip("reads the sources (offline runner)")
			end
			local byFile: { [string]: { string } } = {}
			for name, c in Contracts.REMOTES do
				for _, path in c.sources do
					byFile[path] = byFile[path] or {}
					table.insert(byFile[path], name)
				end
			end
			local fails = {}
			local found, files, pairs = 0, 0, 0
			local seen: { [string]: boolean } = {}
			local function judge(path: string, remotes: { string }, literal: string)
				found += 1
				seen[literal] = true
				if NOT_REFUSALS[literal] then
					return
				end
				for _, name in remotes do
					pairs += 1
					local want = expectedClass(name, literal)
					local got = Contracts.classOf(name, literal)
					if want == nil then
						table.insert(fails, `{path}: "{literal}" ({name}) has no literal class in this spec`)
					elseif got ~= want then
						table.insert(fails, `{path}: {name} "{literal}" is {tostring(got)}, want {want}`)
					end
				end
			end
			for path, remotes in byFile do
				if not fs.isFile(path) then
					table.insert(fails, `{path}: listed as a source but missing`)
					continue
				end
				files += 1
				for line in string.gmatch(code(fs.readFile(path)), "[^\n]+") do
					local rest = string.match(line, "^%s*return%s+false%s*,(.*)$")
						or string.match(line, "^%s*return%s+nil%s*,(.*)$")
					if not rest then
						continue
					end
					for literal in string.gmatch(rest, '"([^"]*)"') do
						judge(path, remotes, literal)
					end
					-- reasons returned through a module constant (PetNameLogic.INVALID, ZoneLogic.REASON[kind], ...)
					for mod, key in string.gmatch(rest, "([%a_]+)%.([%u_]+)") do
						local m = Logic:FindFirstChild(mod)
						local value = if m then (require(m :: any) :: any)[key] else nil
						if type(value) == "string" then
							judge(path, remotes, value)
						elseif type(value) == "table" then
							for _, v in value do
								if type(v) == "string" then
									judge(path, remotes, v)
								end
							end
						end
					end
				end
			end
			-- not vacuous: the scan reads the sources and meets known reasons, constants included
			t.expect(files >= 25).toBe(true)
			t.expect(found >= 100).toBe(true)
			t.expect(pairs >= 300).toBe(true)
			for _, known in
				{
					"not owned",
					"unknown title",
					"invite gone",
					"vip claimed",
					"locked zone",
					"max level",
					"name invalid",
					"cooldown",
					"power",
					"order",
				}
			do
				t.expect(`{known} {seen[known] == true}`).toBe(`{known} true`)
			end
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test(
		"SAFE-01-AC1 source read: only Net/Guard connects remotes; one literal registration each, on a start path",
		function()
			local fs = fsModule()
			if not fs then
				t.skip("reads the sources (offline runner)")
			end
			local files = {}
			luauFiles(fs, "src", files)
			t.expect(#files > 100).toBe(true)
			local fails = {}
			local registered: { [string]: { any } } = {}
			local init = code(fs.readFile("src/server/init.server.luau"))
			for _, path in files do
				local src = code(fs.readFile(path))
				local guardFile = path == "src/server/Net/Guard.luau"
				if
					not guardFile
					and (string.find(src, "OnServerEvent", 1, true) or string.find(src, "OnServerInvoke", 1, true))
				then
					table.insert(fails, `{path}: connects OnServerEvent / OnServerInvoke outside Net/Guard`)
				end
				if string.find(src, "Guard%.onUnreliable") then
					table.insert(fails, `{path}: Guard.onUnreliable (no such registration)`)
				end
				local system = string.match(path, "^src/server/Systems/(%w+)%.luau$")
				local startAt = if system then string.find(src, `function {system}.start(`, 1, true) else nil
				local startEnd = if startAt then string.find(src, "\nend", startAt, true) else nil
				local at = 1
				while true do
					local s, e, fnMatch, restMatch = string.find(src, "Guard%.(on%a*)%(%s*([^,)]*)", at)
					if not s then
						break
					end
					at = (e :: number) + 1
					local fn, rest = fnMatch :: string, restMatch :: string
					if guardFile or (fn ~= "on" and fn ~= "onInvoke") then
						continue -- Guard's own definitions; onReject
					end
					local name = string.match(rest, '^"(%w+)"$')
					if not name then
						table.insert(fails, `{path}: Guard.{fn}({rest}, ...) needs a literal remote name`)
						continue
					end
					local list = registered[name :: string]
					if not list then
						list = {}
						registered[name :: string] = list
					end
					table.insert(list :: { any }, { fn = fn, path = path })
					-- the registration runs at boot: inside its system's start(), which the server bootstrap calls
					if system then
						if not (startAt and startEnd and s > startAt and s < startEnd) then
							table.insert(fails, `{path}: {name} is registered outside {system}.start()`)
						elseif not string.find(init, `{system}.start`, 1, true) then
							table.insert(fails, `{path}: {system}.start is never called by the server bootstrap`)
						end
					elseif path ~= "src/server/init.server.luau" then
						table.insert(fails, `{path}: {name} registered outside a system and the bootstrap`)
					end
				end
			end
			local events = 0
			for name, c in Contracts.REMOTES do
				local sites: { any } = registered[name] or {}
				local where = {}
				for _, site in sites do
					table.insert(where, `{site.fn} {site.path}`)
				end
				if c.kind == "s2c" then
					if #sites > 0 then
						table.insert(fails, `{name}: server-to-client but registered at {table.concat(where, "; ")}`)
					end
				elseif #sites ~= 1 then
					table.insert(fails, `{name}: {#sites} registrations ({table.concat(where, "; ")})`)
				elseif sites[1].fn ~= (if c.kind == "function" then "onInvoke" else "on") then
					table.insert(fails, `{name}: registered as {where[1]} for a {c.kind} remote`)
				else
					events += 1
					-- the registering file is one of the remote's sources (its own refusals are scanned)
					if not table.find(c.sources, sites[1].path) and sites[1].path ~= "src/server/init.server.luau" then
						table.insert(fails, `{name}: registered in {sites[1].path}, not one of its sources`)
					end
				end
			end
			for name, sites in registered do
				if Contracts.REMOTES[name] == nil then
					table.insert(fails, `{name}: registered ({#sites}) with no contract`)
				end
			end
			t.expect(events).toBe(28) -- 26 client-to-server events and 2 functions
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test("SAFE-01-AC1 source read: every client call site names a contract and has an honest shape", function()
		local fs = fsModule()
		if not fs then
			t.skip("reads the sources (offline runner)")
		end
		local files = {}
		luauFiles(fs, "src/client", files)
		local fails = {}
		local sites: { [string]: { [number]: string } } = {}
		local total, parsed = 0, 0
		for _, path in files do
			local src = code(fs.readFile(path))
			local at = 1
			while true do
				local s, e = string.find(src, ":[FI][in][rv][eo][Sk][ee][rS]%a*%(", at)
				if not s then
					break
				end
				at = (e :: number) + 1
				local method = string.match(string.sub(src, s, e :: number), "^:(%a+)%($")
				if method ~= "FireServer" and method ~= "InvokeServer" then
					continue
				end
				total += 1
				local lineStart = 1
				for k = s, 1, -1 do
					if string.sub(src, k, k) == "\n" then
						lineStart = k + 1
						break
					end
				end
				local receiver = string.sub(src, lineStart, s - 1)
				local kind, inner = string.match(receiver, "Net%.(%a+)%((.*)%)%s*$")
				local text = callArgs(src, e :: number)
				local names = nil
				if kind and inner then
					local literal = string.match(inner, '^"(%w+)"$')
					names = if literal then { literal } else DYNAMIC[inner]
				end
				if not names or not text then
					table.insert(fails, `{path}: a {method} call this scan cannot read ({receiver})`)
					continue
				end
				parsed += 1
				local n = arity(text :: string)
				for _, name in names :: { string } do
					local c = Contracts.REMOTES[name]
					local want = if method == "InvokeServer" then "function" else "event"
					if not c or c.kind ~= want then
						table.insert(fails, `{path}: {method} of {name}, a {c and c.kind or "missing"} remote`)
					end
					sites[name] = sites[name] or {}
					sites[name][n] = path
				end
			end
		end
		-- the dynamic name resolves to exactly those remotes
		local huddles = code(fs.readFile("src/shared/Logic/HuddlesLayout.luau"))
		t.expect(string.find(huddles, 'then "HuddleBase" else "HuddleFollow"', 1, true) ~= nil).toBe(true)
		t.expect(total).toBe(parsed)
		t.expect(total >= 40).toBe(true)
		for name, c in Contracts.REMOTES do
			if c.kind == "s2c" then
				if sites[name] then
					table.insert(fails, `{name}: the client fires a server-to-client remote`)
				end
				continue
			end
			-- every client-to-server remote has a call site (an orphan like FtueStep fails here)
			if not sites[name] then
				table.insert(fails, `{name}: no client call site (an orphan remote)`)
				continue
			end
			for n, path in sites[name] do
				local shaped = false
				for _, args in D.HONEST[name] or {} do
					if args.n == n then
						shaped = true
					end
				end
				if not shaped then
					table.insert(fails, `{name}: {path} sends {n} arguments, no honest example with {n}`)
				end
			end
		end
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test("SAFE-01 queued GetProfile can run synchronously while the transport binds", function()
		setup(t)
		local g = freshGuard()
		local answer
		g.setTransport({
			listen = function(_name: string, _binding: string, pipeline: any)
				answer = pipeline(standIn(199))
			end,
			notify = function() end,
			log = function() end,
		})
		g.onInvoke("GetProfile", function()
			return "ready"
		end)
		t.expect(answer).toBe("ready")
		t.expect(g.stats("GetProfile").passed).toBe(1)
		t.expect(g.stats("GetProfile").handled).toBe(1)
	end)

	t.test("SAFE-01-AC1 Guard: a remote whose transport cannot bind stays missing; a later bind records it", function()
		setup(t) -- the offline conditions
		local g = freshGuard()
		local failing: { [string]: boolean } = { GetBestiary = true, BeamSync = true }
		local bound: { [string]: string } = {}
		g.setTransport({
			listen = function(name: string, binding: string)
				if failing[name] then
					error(`no remote {name}`)
				end
				bound[name] = binding
			end,
			notify = function() end,
			log = function() end,
		})
		local errors = {}
		for name, contract in Contracts.REMOTES do
			local ok = true
			if contract.kind == "event" then
				ok = pcall(g.on, name, function()
					return true
				end)
			elseif contract.kind == "function" then
				ok = pcall(g.onInvoke, name, function()
					return "answer"
				end)
			end
			if not ok then
				table.insert(errors, name)
			end
		end
		t.expect(pcall(g.start)).toBe(true) -- a sink that cannot bind is warned; the others still bind
		t.expect(table.concat(errors, ",")).toBe("GetBestiary")
		t.expect(table.concat(g.missing(), ",")).toBe("BeamSync,GetBestiary")
		t.expect(g.registered().GetBestiary).toBe(nil)
		t.expect(bound.BlockProgress).toBe("unreliable")
		t.expect(pcall(g.invoke, "GetBestiary", standIn(30))).toBe(false)
		-- the transport binds now: the same registration succeeds (a failed bind claimed nothing)
		failing.GetBestiary = false
		t.expect(pcall(g.onInvoke, "GetBestiary", function()
			return "answer"
		end)).toBe(true)
		t.expect(table.concat(g.missing(), ",")).toBe("BeamSync")
		t.expect(bound.GetBestiary).toBe("invoke")
	end)

	-- AC2 (Guard layer) ---------------------------------------------------------------------------------------

	t.test("SAFE-01-AC2 Guard: the client's own call shapes arrive unchanged in count and contents", function()
		local h = setup(t)
		local fails = {}
		local p = standIn(1)
		local reached = 0
		for name, c in Contracts.REMOTES do
			if c.kind == "s2c" then
				continue
			end
			local examples = D.HONEST[name]
			if not examples or #examples == 0 then
				table.insert(fails, `{name}: no honest example`)
				continue
			end
			for k, args in examples do
				freshClock()
				local n = args.n -- with its nils (TraceUpdate's progress, ExhibitAction's uid)
				local sentCopy = D.copy(args)
				local before, rBefore, nBefore = #h.calls[name], #h.refusals, #h.notices
				local ok, result = send(h, name, p, args, n)
				local where = `{name} #{k}`
				if not ok then
					table.insert(fails, `{where}: error {result}`)
				elseif #h.calls[name] ~= before + 1 then
					local r = h.refusals[#h.refusals]
					table.insert(fails, `{where}: not reached ({if r then r.reason else "?"})`)
				else
					local call = h.calls[name][#h.calls[name]]
					if call.n ~= n then
						table.insert(fails, `{where}: {call.n} arguments arrived, {n} sent`)
					end
					for i = 1, math.max(n, call.n) do
						-- contents, not references: a pipeline that edits a table in place fails both checks
						local d = D.diff(call.args[i], sentCopy[i], `arg{i}`)
						if d then
							table.insert(fails, `{where}: arrived {d}`)
						end
						local d2 = D.diff(args[i], sentCopy[i], `arg{i}`)
						if d2 then
							table.insert(fails, `{where}: the sent value changed {d2}`)
						end
					end
					if call.player ~= p then
						table.insert(fails, `{where}: another player reached the handler`)
					end
					if #h.refusals ~= rBefore or #h.notices ~= nBefore then
						table.insert(fails, `{where}: a refusal or notice for an honest call`)
					end
					if c.kind == "function" and result ~= "answer" then
						table.insert(fails, `{where}: the invoke answered {result}`)
					end
					reached += 1
				end
			end
		end
		t.expect(reached).toBe(50) -- every honest example, including both PanelState transitions
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test(
		"SAFE-01-AC2 Guard: corpus, boundaries, nested lists, omitted and extra arguments follow the oracle",
		function()
			local h = setup(t)
			local fails = {}
			local p = standIn(2)
			local values = SecurityCorpus.values()
			local refused, admitted, omitted = 0, 0, 0
			local coverage: { [string]: { refused: number, admitted: number } } = {}
			for name, c in Contracts.REMOTES do
				if c.kind == "s2c" then
					continue
				end
				local domains = D.DOMAINS[name]
				if not domains then
					table.insert(fails, `{name}: no domain table`)
					continue
				end
				local cov = { refused = 0, admitted = 0 }
				coverage[name] = cov
				local base: Args = D.HONEST[name][1]
				type Case = { label: string, args: any, n: number, inst: { [number]: boolean }? }
				local cases: { Case } = {}
				for i, d in domains do
					local list = table.clone(values)
					for _, b in D.boundaries(d) do
						table.insert(list, b)
					end
					for _, v in list do
						local args = table.clone(base) :: any
						args[i] = v.value
						table.insert(cases, {
							label = `arg{i} {v.label}`,
							args = args,
							n = math.max(base.n, i),
							inst = if v.instance then { [i] = true } else nil,
						})
					end
				end
				-- omitted trailing arguments: the call cut after k of them
				for k = 0, #domains - 1 do
					table.insert(cases, { label = `only {k} arguments`, args = base, n = k, inst = nil })
				end
				-- extra arguments: one more than the contract takes, of any value
				for _, v in { { "extra nil", nil }, { "extra 1", 1 }, { "extra table", {} } } :: { { any } } do
					local args = table.clone(base) :: any
					args[#domains + 1] = v[2]
					table.insert(cases, { label = v[1], args = args, n = #domains + 1, inst = nil })
				end
				for _, case in cases do
					freshClock()
					local want, why = D.call(domains, case.args, case.n, case.inst)
					local before, rBefore, lBefore, nBefore = #h.calls[name], #h.refusals, #h.logs, #h.notices
					local counted = h.Guard.stats(name).handled
					local ok, result = send(h, name, p, case.args, case.n)
					local got = #h.calls[name] - before
					-- Guard.stats counts exactly the handler runs (the engine half reads it as its oracle)
					if h.Guard.stats(name).handled - counted ~= got then
						table.insert(
							fails,
							`{name} {case.label}: stats handled +{h.Guard.stats(name).handled - counted}, ran {got}`
						)
					end
					local newRefusals = since(h.refusals, rBefore)
					local newLogs = since(h.logs, lBefore)
					local where = `{name} {case.label}`
					if string.match(case.label, "^only ") then
						omitted += 1
					end
					if not ok then
						table.insert(fails, `{where}: error escaped: {result}`)
					elseif want then
						admitted += 1
						cov.admitted += 1
						if got ~= 1 or #newRefusals ~= 0 then
							local r = newRefusals[1]
							table.insert(fails, `{where}: in the domain but refused ({if r then r.reason else "-"})`)
						elseif c.kind == "function" and result ~= "answer" then
							table.insert(fails, `{where}: admitted but answered {tostring(result)}`)
						end
					else
						refused += 1
						cov.refused += 1
						local one = oneRefusal(
							newRefusals,
							p,
							name,
							"args",
							if name == "VoucherAction" then "forge" else "args"
						)
						local line = `ActionRejected {name} args {why} ({p.Name})`
						if got ~= 0 then
							table.insert(fails, `{where}: outside the domain but reached the handler`)
						elseif one ~= "" then
							table.insert(fails, `{where}: {one}`)
						elseif #newLogs ~= 1 or newLogs[1] ~= line then
							-- the right branch refused it: the oracle's argument and reason (Codex review #7)
							table.insert(fails, `{where}: logged "{newLogs[1]}", want "{line}"`)
						elseif c.kind == "function" and result ~= nil then
							table.insert(fails, `{where}: refused but answered {tostring(result)}`)
						elseif
							#h.notices - nBefore
							~= (if name == "TraceBegin" or name == "HuddleFollow" or name == "HuddleBase" then 1 else 0)
						then
							table.insert(fails, `{where}: {#h.notices - nBefore} client notices`)
						end
					end
					if #fails > 40 then
						break
					end
				end
			end
			-- per-remote coverage: every remote met refused calls, and every remote with arguments admitted ones
			for name, cov in coverage do
				if cov.refused < 3 or (#D.DOMAINS[name] > 0 and cov.admitted < 1) then
					table.insert(fails, `{name}: {cov.refused} refused, {cov.admitted} admitted`)
				end
			end
			t.expect(count(coverage)).toBe(28)
			t.expect(refused > 2000).toBe(true) -- 2,373 at SAFE-01
			t.expect(admitted > 150).toBe(true) -- 227 at SAFE-01
			t.expect(omitted >= 40).toBe(true)
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test("SAFE-01-AC2 Guard: a trace report's samples and meter share follow the protocol (literal cases)", function()
		local h = setup(t)
		local p = standIn(5)
		local fails = {}
		local function report(samples: any, heat: any): (boolean, string?)
			freshClock()
			local before, lBefore = #h.calls.TraceUpdate, #h.logs
			local args = P("b_birch_12", 12, 1, 0.8, samples, nil, 2, heat)
			send(h, "TraceUpdate", p, args, args.n)
			local logs = since(h.logs, lBefore)
			return #h.calls.TraceUpdate == before + 1, logs[1]
		end
		for _, case in D.SAMPLE_CASES do
			-- the oracle itself answers the literal column (it is checked, not trusted)
			if D.samplesOk(case[2]) ~= case[3] then
				table.insert(fails, `oracle: samples {case[1]} {not case[3]}`)
			end
			local reached, line = report(case[2], 0.35)
			if reached ~= case[3] then
				table.insert(fails, `samples {case[1]}: reached {reached}, want {case[3]}`)
			elseif not reached and line ~= `ActionRejected TraceUpdate args arg5:check ({p.Name})` then
				table.insert(fails, `samples {case[1]}: logged {line}`)
			end
		end
		for _, case in
			{
				{ 0, true },
				{ 1.5, true },
				{ 1.50001, false },
				{ -0.0001, false },
				{ 0 / 0, false },
				{ math.huge, false },
				{ "1", false },
			} :: { { any } }
		do
			local reached, line = report({}, case[1])
			if reached ~= case[2] then
				table.insert(fails, `meter share {tostring(case[1])}: reached {reached}, want {case[2]}`)
			elseif not reached and line ~= `ActionRejected TraceUpdate args arg8:check ({p.Name})` then
				table.insert(fails, `meter share {tostring(case[1])}: logged {line}`)
			end
		end
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test("Synergy refusals identify the tapped row without echoing invalid IDs", function()
		local h = setup(t)
		local p = standIn(6)
		for _, name in { "HuddleFollow", "HuddleBase" } do
			h.behaviour[name] = function()
				return false, "slots"
			end
			send(h, name, p, P("pond_pals"), 1)
			t.expect(
				D.diff(h.notices[#h.notices].payload, { remote = name, reason = "slots", huddleId = "pond_pals" }, "p")
			)
				.toBe(nil)
			send(h, name, p, P(string.rep("a", 41)), 1)
			t.expect(D.diff(h.notices[#h.notices].payload, { remote = name, reason = "args", quiet = true }, "p"))
				.toBe(nil)
			send(h, name, p, P("dig_crew"), 1)
			t.expect(
				D.diff(
					h.notices[#h.notices].payload,
					{ remote = name, reason = "rate", quiet = true, huddleId = "dig_crew" },
					"p"
				)
			).toBe(nil)
		end
		h.Guard.flushDrops(p)
	end)

	t.test("SAFE-01-AC2 Guard: a TraceBegin refused for its arguments echoes the block and the focus entry", function()
		local h = setup(t)
		local p = standIn(6)
		local fails = {}
		local function begin(...: any): { [string]: any }?
			local before = #h.notices
			local args = table.pack(...)
			send(h, "TraceBegin", p, args, args.n)
			local new = since(h.notices, before)
			if #new ~= 1 then
				table.insert(fails, `{#new} notices for one refusal`)
				return nil
			end
			return new[1].payload
		end
		-- argument refusals (Codex test review 2026-12-10 #10): face 5, face 2.5, power 9, an extra argument
		for _, case in
			{
				{ "face 5", P("b_birch_12", 5, 7, 2) },
				{ "face 2.5", P("b_birch_12", 2.5, 7, 2) },
				{ "power 9", P("b_birch_12", 2, 7, 9) },
				{ "an extra argument", P("b_birch_12", 2, 7, 2, true) },
			} :: { { any } }
		do
			freshClock()
			local args = case[2]
			local before = #h.notices
			send(h, "TraceBegin", p, args, args.n)
			local new = since(h.notices, before)
			local payload = new[1] and new[1].payload
			local d = D.diff(
				payload,
				{ remote = "TraceBegin", reason = "args", quiet = true, blockId = "b_birch_12", entry = 7 },
				"payload"
			)
			if #new ~= 1 or d then
				table.insert(fails, `{case[1]}: {#new} notices, {d}`)
			elseif not BeamLogic.refusalFor(payload, "b_birch_12", 7) then
				table.insert(fails, `{case[1]}: the client's focus would not end`)
			elseif BeamLogic.refusalFor(payload, "b_birch_12", 8) or BeamLogic.refusalFor(payload, "b_other", 7) then
				table.insert(fails, `{case[1]}: ends another focus`)
			end
		end
		-- an entry the echo cannot trust is left out (the refusal then ends no focus); so is a block id over 48
		freshClock()
		t.expect(
			D.diff(
				begin("b_birch_12", 2, -1, 2),
				{ remote = "TraceBegin", reason = "args", quiet = true, blockId = "b_birch_12" },
				"p"
			)
		).toBe(nil)
		freshClock()
		t.expect(
			D.diff(begin(string.rep("b", 49), 2, 7, 2), { remote = "TraceBegin", reason = "args", quiet = true }, "p")
		)
			.toBe(nil)
		-- a handler refusal and the window's first rate drop echo the same way
		freshClock()
		h.behaviour.TraceBegin = function()
			return false, "face"
		end
		t.expect(
			D.diff(
				begin("b_birch_12", 2, 7, 2),
				{ remote = "TraceBegin", reason = "face", quiet = true, blockId = "b_birch_12", entry = 7 },
				"p"
			)
		).toBe(nil)
		local behaviours: any = h.behaviour
		behaviours.TraceBegin = nil
		freshClock()
		for _ = 1, 10 do -- the burst (literal 10)
			send(h, "TraceBegin", p, P("b_birch_12", 2, 1, 2), 4)
		end
		t.expect(
			D.diff(
				begin("b_birch_12", 2, 9, 2),
				{ remote = "TraceBegin", reason = "rate", quiet = true, blockId = "b_birch_12", entry = 9 },
				"p"
			)
		).toBe(nil)
		h.Guard.flushDrops(p)
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test(
		"SAFE-01-AC2 Guard: sinks bind reliable or unreliable and refuse a client's call as direction (forge)",
		function()
			local h = setup(t)
			local p = standIn(3)
			local fails = {}
			local sinks = 0
			for name, c in Contracts.REMOTES do
				local bound = h.bound[name]
				local want = if c.kind == "function" then "invoke" else D.SERVER_TO_CLIENT[name] or "event"
				if not bound or bound.binding ~= want then
					table.insert(fails, `{name}: bound {bound and bound.binding or "nothing"}, want {want}`)
					continue
				end
				if c.kind ~= "s2c" then
					continue
				end
				sinks += 1
				local shapes: { { any } } = { {}, { "reject", { remote = "x" } }, { 0 / 0, math.huge } }
				for _, args in shapes do
					freshClock()
					local rBefore, nBefore = #h.refusals, #h.notices
					local passed = h.Guard.stats(name).passed
					-- the pipeline the transport was given, as a client's FireServer reaches it
					local ok, err = pcall(bound.pipeline, p, table.unpack(args))
					local one = oneRefusal(since(h.refusals, rBefore), p, name, "direction", "forge")
					if not ok then
						table.insert(fails, `{name}: error {err}`)
					elseif one ~= "" then
						table.insert(fails, `{name}: {one}`)
					elseif #h.notices ~= nBefore then
						table.insert(fails, `{name}: the client was told`)
					elseif h.Guard.stats(name).passed ~= passed + 1 or h.Guard.stats(name).handled ~= 0 then
						table.insert(fails, `{name}: stats {h.Guard.stats(name).passed}/{h.Guard.stats(name).handled}`)
					end
				end
			end
			t.expect(sinks).toBe(9)
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test("SAFE-01-AC2 Guard: handler refusals carry their class; an accepted call emits no refusal", function()
		local h = setup(t)
		local p = standIn(4)
		local fails = {}
		-- one call through `name` with stub behaviour `b`: (new refusals, new notices, answer)
		local function run(name: string, b: (...any) -> ...any, ...: any): ({ Refusal }, number, any)
			freshClock()
			h.behaviour[name] = b
			local before, nBefore = #h.refusals, #h.notices
			local args = table.pack(...)
			local ok, answer = send(h, name, p, args, args.n)
			h.behaviour[name] = nil
			t.expect(ok).toBe(true)
			return since(h.refusals, before), #h.notices - nBefore, answer
		end
		local function check(
			label: string,
			list: { Refusal },
			told: number,
			remote: string,
			reason: string,
			class: string,
			wantTold: number
		)
			local one = oneRefusal(list, p, remote, reason, class)
			if one ~= "" then
				table.insert(fails, `{label}: {one}`)
			elseif told ~= wantTold then
				table.insert(fails, `{label}: {told} notices, want {wantTold}`)
			end
		end
		local list, told = run("TitleEquip", function()
			return false, "unknown title"
		end, "qa")
		check("forge", list, told, "TitleEquip", "unknown title", "forge", 1)
		list, told = run("TradeCancel", function()
			return false, "no trade"
		end)
		check("stale", list, told, "TradeCancel", "no trade", "stale", 1)
		list, told = run("PetFollow", function()
			return false, "stale"
		end, UID, true)
		check("quiet", list, told, "PetFollow", "stale", "stale", 0)
		list, told = run("TitleEquip", function()
			return false, nil
		end, "qa")
		check("no reason", list, told, "TitleEquip", "refused", "error", 1)
		list, told = run("TitleEquip", function()
			error("boom")
		end, "qa")
		check("raise", list, told, "TitleEquip", "error", "error", 1)
		list, told = run("TitleEquip", function()
			return false, "qa-unclassified"
		end, "qa")
		check("unknown reason", list, told, "TitleEquip", "qa-unclassified", "error", 1)
		-- SAFE-05: a kill switch's refusals are class paused (never scored) and the player is told
		list, told = run("TradeInvite", function()
			return false, "starting"
		end, 123456)
		check("kill starting", list, told, "TradeInvite", "starting", "paused", 1)
		list, told = run("PetRename", function()
			return false, "paused"
		end, UID, "Bob")
		check("kill paused", list, told, "PetRename", "paused", "paused", 1)
		t.expect(table.find(h.Guard.unclassified(), "TitleEquip qa-unclassified") ~= nil).toBe(true)
		-- an invoke refusal is heard by the hooks, never told to the client (it gets nil)
		local answer
		list, told, answer = run("GetProfile", function()
			return nil, "busy"
		end)
		check("invoke stale", list, told, "GetProfile", "busy", "stale", 0)
		t.expect(answer).toBe(nil)
		list, told, answer = run("GetBestiary", function()
			error("boom")
		end)
		check("invoke raise", list, told, "GetBestiary", "error", "error", 0)
		t.expect(answer).toBe(nil)
		-- AcceptedHandlerEmitsNoRefusal: an accepted call adds no refusal and no notice at all
		for _, name in { "TitleEquip", "TradeCancel", "PetFollow" } do
			list, told = run(name, function()
				return true
			end, table.unpack(D.HONEST[name][1], 1, D.HONEST[name][1].n))
			if #list ~= 0 or told ~= 0 then
				table.insert(fails, `{name} accepted: {#list} refusals, {told} notices`)
			end
		end
		list, told, answer = run("GetBestiary", function()
			return { 1 }
		end)
		t.expect(`{#list} {told} {type(answer)}`).toBe("0 0 table")
		-- a remote registered twice is an error; a remote without a contract cannot register
		t.expect(pcall(h.Guard.on, "TitleEquip", function()
			return true
		end)).toBe(false)
		t.expect(pcall(h.Guard.on, "QaNoContract", function()
			return true
		end)).toBe(false)
		t.expect(#h.Guard.missing()).toBe(0)
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test(
		"SAFE-01-AC2 Guard: a RemoteFunction in flight makes only that player's next call busy; every end clears it",
		function()
			local h = setup(t)
			local a, b = standIn(40), standIn(41)
			local fails = {}
			local function ask(name: string, who: any): any
				freshClock()
				local ok, answer = send(h, name, who, {}, 0)
				t.expect(ok).toBe(true)
				return answer
			end
			-- holds the next call of `name` inside its handler (as GetProfile waits for the profile load); `finish`
			-- decides how the handler ends when resumed
			local function hold(name: string, who: any, finish: (any) -> any): thread
				h.behaviour[name] = function()
					return finish(coroutine.yield("held"))
				end
				local co = coroutine.create(function()
					return ask(name, who)
				end)
				local ok, held = coroutine.resume(co)
				h.behaviour[name] = nil
				if not ok or held ~= "held" or coroutine.status(co) ~= "suspended" then
					table.insert(fails, `{name}: the handler was not held ({tostring(held)})`)
				end
				return co
			end
			for _, name in { "GetProfile", "GetBestiary" } do
				local co = hold(name, a, function(v: any): any
					return v
				end)
				local calls, rBefore, nBefore = #h.calls[name], #h.refusals, #h.notices
				-- A again while the first runs: nil, one silent busy (stale), the handler not run
				local again = ask(name, a)
				local one = oneRefusal(since(h.refusals, rBefore), a, name, "busy", "stale")
				if again ~= nil or one ~= "" or #h.calls[name] ~= calls or #h.notices ~= nBefore then
					table.insert(fails, `{name} busy: answer {tostring(again)}, {one}, {#h.calls[name] - calls} runs`)
				end
				-- B meanwhile: its own call is answered
				if ask(name, b) ~= "answer" then
					table.insert(fails, `{name}: B was not answered while A's call ran`)
				end
				-- another function of A's is not blocked by this one
				local other = if name == "GetProfile" then "GetBestiary" else "GetProfile"
				if ask(other, a) ~= "answer" then
					table.insert(fails, `{name}: A's {other} was blocked`)
				end
				-- the held call ends: answered with what its handler returns; A is served again
				local okR, late = coroutine.resume(co, "late answer")
				if not okR or late ~= "late answer" then
					table.insert(fails, `{name}: the held call answered {tostring(late)}`)
				end
				if ask(name, a) ~= "answer" then
					table.insert(fails, `{name}: A still busy after its call ended`)
				end
			end
			-- the other ends of a held GetProfile clear it too: nil at its deadline, a raise, the player leaving
			local co = hold("GetProfile", a, function(): any
				return nil -- Sync's load wait gave up
			end)
			t.expect(select(2, coroutine.resume(co))).toBe(nil)
			t.expect(ask("GetProfile", a)).toBe("answer")
			local rBefore = #h.refusals
			co = hold("GetProfile", a, function(): any
				error("boom")
			end)
			t.expect(select(2, coroutine.resume(co))).toBe(nil)
			t.expect(oneRefusal(since(h.refusals, rBefore), a, "GetProfile", "error", "error")).toBe("")
			t.expect(ask("GetProfile", a)).toBe("answer")
			co = hold("GetProfile", a, function(v: any): any
				return v
			end);
			(Players.PlayerRemoving :: any):Fire(a) -- Guard.playerLeft: the departure ends the in-flight entry
			t.expect(ask("GetProfile", a)).toBe("answer")
			coroutine.resume(co, "after leaving") -- the late end re-creates nothing
			t.expect(ask("GetProfile", a)).toBe("answer")
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	-- AC3 (Guard layer) ---------------------------------------------------------------------------------------

	t.test(
		"SAFE-01-AC3 Guard: 500 calls in one second: burst..burst + rate pass, all reach the handler; others served",
		function()
			local h = setup(t)
			local fails = {}
			local flooded = 0
			local id = 100
			for name, c in Contracts.REMOTES do
				id += 2
				local a, b = standIn(id), standIn(id + 1)
				local budget = D.BUDGETS[name]
				local rate, burst = budget[1], budget[2]
				local args: Args = if c.kind == "s2c" then P() else D.HONEST[name][1]
				-- another remote of A's, served in the flooded second (its own bucket)
				local otherName = if name == "TitleEquip" then "StyleEquip" else "TitleEquip"
				local otherArgs: Args = D.HONEST[otherName][1]
				local function callsOf(remote: string, who: any): number
					local n = 0
					for _, call in h.calls[remote] do
						if call.player == who then
							n += 1
						end
					end
					return n
				end
				local stats0 = h.Guard.stats(name)
				local rBefore = #h.refusals
				local t0 = now + 1000
				now = t0
				RateLimit.setClock(function()
					return now
				end)
				local errors = 0
				for i = 0, 499 do
					now = t0 + i / 500 -- 500 calls spread over 0.998 s
					local ok, err = send(h, name, a, args, args.n)
					if not ok then
						errors += 1
						if errors == 1 then
							table.insert(fails, `{name}: call {i}: {err}`)
						end
					end
					if i == 250 then
						local before = callsOf(otherName, a)
						local rOther = #h.refusals
						send(h, otherName, a, otherArgs, otherArgs.n)
						if callsOf(otherName, a) ~= before + 1 or #h.refusals ~= rOther then
							table.insert(fails, `{name}: A's {otherName} was not served during the flood`)
						end
					end
				end
				local passedA = h.Guard.stats(name).passed - stats0.passed
				local handledA = callsOf(name, a)
				-- B's valid calls in the same second: a full bucket of their own, every one handled
				local bPassedBefore = h.Guard.stats(name).passed
				now = t0 + 0.999
				for _ = 1, burst do
					send(h, name, b, args, args.n)
				end
				local passedB = h.Guard.stats(name).passed - bPassedBefore
				h.Guard.flushDrops(a)
				h.Guard.flushDrops(b)
				local dropped, reports, bRate, errorsClassed = 0, 0, 0, 0
				for _, r in since(h.refusals, rBefore) do
					if r.class == "error" then
						errorsClassed += 1
					end
					if r.remote == name and r.reason == "rate" then
						if r.player == a then
							dropped += r.count
							reports += 1
							if r.class ~= "rate" then
								table.insert(fails, `{name}: rate refusal classed {r.class}`)
							end
						elseif r.player == b then
							bRate += r.count
						end
					end
				end
				if errors > 0 or errorsClassed > 0 then
					table.insert(fails, `{name}: {errors} errors escaped, {errorsClassed} refusals of class error`)
				end
				if passedA > burst + rate or passedA < burst then
					table.insert(fails, `{name}: {passedA} passed (literal burst {burst}, rate {rate})`)
				end
				if c.kind ~= "s2c" and handledA ~= passedA then
					table.insert(fails, `{name}: the handler saw {handledA} of {passedA} passed calls`)
				end
				if dropped ~= 500 - passedA then
					table.insert(fails, `{name}: {dropped} drops reported, want {500 - passedA}`)
				end
				if reports < 1 or reports > 2 then
					table.insert(fails, `{name}: {reports} rate reports (aggregated: the first at once, the rest once)`)
				end
				if passedB ~= burst or bRate ~= 0 or (c.kind ~= "s2c" and callsOf(name, b) ~= burst) then
					table.insert(fails, `{name}: the other player passed {passedB} of {burst} ({bRate} dropped)`)
				end
				flooded += 1
			end
			t.expect(flooded).toBe(count(D.BUDGETS))
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test("SAFE-01-AC3 Guard: a drop window reports its first drop at once, the rest when its timer ends", function()
		local h = setup(t)
		local p = standIn(60)
		local timers: { { sec: number, fn: (...any) -> (), args: { [number]: any, n: number } } } = {}
		local shim = task :: any
		local savedDelay = shim.delay
		shim.delay = function(sec: number, fn: (...any) -> (), ...: any)
			table.insert(timers, { sec = sec, fn = fn, args = table.pack(...) })
		end
		local ok, err = pcall(function()
			-- TitleEquip: 2 a second, burst 4 (literal); a fixed clock
			local T = now + 1000
			now = T
			RateLimit.setClock(function()
				return now
			end)
			local stats0 = h.Guard.stats("TitleEquip").passed
			local rBefore = #h.refusals
			local function reports(): string
				local out = {}
				for _, r in since(h.refusals, rBefore) do
					if r.player == p and r.remote == "TitleEquip" then
						t.expect(`{r.reason} {r.class}`).toBe("rate rate")
						table.insert(out, tostring(r.count))
					end
				end
				return table.concat(out, ",")
			end
			for _ = 1, 10 do
				send(h, "TitleEquip", p, { "firstThaw" }, 1)
			end
			-- 4 passed; the first drop reported at once, one timer of the window (1 s)
			t.expect(h.Guard.stats("TitleEquip").passed - stats0).toBe(4)
			t.expect(reports()).toBe("1")
			t.expect(#timers).toBe(1)
			t.expect(timers[1].sec).toBe(1)
			-- 1 s later, before the timer ran: 2 tokens back; the 3rd call opens a new window and carries the 5
			-- drops left in the old one
			now = T + 1
			for _ = 1, 5 do
				send(h, "TitleEquip", p, { "firstThaw" }, 1)
			end
			t.expect(h.Guard.stats("TitleEquip").passed - stats0).toBe(6)
			t.expect(reports()).toBe("1,6")
			t.expect(#timers).toBe(2)
			-- the first timer runs late: it reports what the new window counted since (2); the second finds none
			timers[1].fn(table.unpack(timers[1].args, 1, timers[1].args.n))
			t.expect(reports()).toBe("1,6,2")
			timers[2].fn(table.unpack(timers[2].args, 1, timers[2].args.n))
			t.expect(reports()).toBe("1,6,2")
			-- every drop counted exactly once: 15 calls, 6 passed, 9 reported
		end)
		shim.delay = savedDelay
		if not ok then
			error(err, 0)
		end
	end)

	-- Validate (the new kinds, the identifier policy) ---------------------------------------------------------

	t.test(
		"SAFE-05 kill-switch refusals: each gated remote asks its switch in its sources; every answer is paused",
		function()
			local KillLogic = require(Logic:WaitForChild("KillLogic")) :: any
			local fails = {}
			local seen: { [string]: boolean } = {}
			for _, g in KILL_GATES do
				local c = Contracts.REMOTES[g.remote]
				if not c then
					table.insert(fails, `{g.remote}: no contract`)
					continue
				end
				-- every answer of its switch, read or not, on or off, classes paused for this remote
				for _, known in { false, true } do
					for _, on in { false, true } do
						local reason = KillLogic.refusal(g.id, if on then { [g.id] = true } else {}, known)
						-- GAME_SPEC §4: a fail-closed switch refuses "starting" until a read; an on switch "paused"
						local want = if not known and g.closed then "starting" elseif on then "paused" else nil
						if reason ~= want then
							table.insert(
								fails,
								`{g.id} known {known} on {on}: "{tostring(reason)}", want "{tostring(want)}"`
							)
						elseif reason then
							seen[reason] = true
							if Contracts.classOf(g.remote, reason) ~= "paused" then
								table.insert(
									fails,
									`{g.remote} "{reason}": {tostring(Contracts.classOf(g.remote, reason))}`
								)
							end
						end
					end
				end
			end
			t.expect(seen.paused == true and seen.starting == true).toBe(true)
			-- the gate sits in one of the remote's declared sources (the files its refusals come from)
			local fs = fsModule()
			if fs then
				for _, g in KILL_GATES do
					local found = false
					for _, path in Contracts.REMOTES[g.remote].sources do
						if
							fs.isFile(path)
							and string.find(code(fs.readFile(path)), `KillSwitch.refusal("{g.id}")`, 1, true)
						then
							found = true
						end
					end
					if not found then
						table.insert(fails, `{g.remote}: no KillSwitch.refusal("{g.id}") in its sources`)
					end
				end
			end
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)

	t.test("SAFE-01 Validate returns a consistent (ok, reason) pair for every kind", function()
		local S16 = { kind = "string", maxLength = 16 }
		local FREE = { kind = "string", maxLength = 16, control = true }
		local TBL = { kind = "table", maxItems = 3, validator = "x" }
		local CHK = {
			kind = "check",
			fn = function(v: any): boolean
				if v == "boom" then
					error("boom")
				end
				return v == "ok"
			end,
		}
		local CHKOPT = { kind = "check", fn = CHK.fn, optional = true }
		local ENUM = { kind = "enum", options = { a = true } }
		local INT = { kind = "int", min = 0, max = 10 }
		local USER = { kind = "userId" }
		local BOOL = { kind = "bool" }
		local CASES: { { any } } = {
			{ "a\0b", S16, false, "control" },
			{ "a\nb", S16, false, "control" },
			{ "a\u{85}b", S16, false, "control" },
			{ "a\u{200B}b", S16, false, "control" },
			{ "\u{FEFF}x", S16, false, "control" },
			{ "\255\254", S16, false, "utf8" },
			{ "héllo", S16, true, nil },
			{ "a\tb", FREE, true, nil },
			{ "a\u{200B}b", FREE, true, nil },
			{ "", S16, false, "length" },
			{ string.rep("a", 17), S16, false, "length" },
			{ 5, S16, false, "type" },
			{ { 1, 2, 3 }, TBL, true, nil },
			{ { 1, 2, 3, 4 }, TBL, false, "length" },
			{ "x", TBL, false, "type" },
			{ "ok", CHK, true, nil },
			{ "no", CHK, false, "check" },
			{ "boom", CHK, false, "check" },
			{ 0 / 0, ENUM, false, "option" },
			{ "a", ENUM, true, nil },
			{ true, ENUM, false, "type" },
			{ nil, CHKOPT, true, nil },
			{ nil, S16, false, "type" },
			{ 1.5, INT, false, "integer" },
			{ 0 / 0, INT, false, "nan" },
			{ math.huge, INT, false, "inf" },
			{ 11, INT, false, "range" },
			{ 3, INT, true, nil },
			{ 0, USER, false, "range" },
			{ 2 ^ 53, USER, false, "range" },
			{ -5, USER, true, nil },
			{ 1.5, USER, false, "integer" },
			{ "x", BOOL, false, "type" },
			{ false, BOOL, true, nil },
		}
		local fails = {}
		for k, case in CASES do
			local ok, reason = Validate.check(case[1], case[2])
			local got = `{tostring(ok)} {tostring(reason)}`
			local want = `{tostring(case[3])} {tostring(case[4])}`
			if got ~= want then
				table.insert(fails, `case {k}: {got}, want {want}`)
			end
		end
		local specs: { any } = { S16, INT }
		local argCases: { { any } } = {
			{ { "a", 3 } :: { any }, 2, "true nil" },
			{ { "a", 11 } :: { any }, 2, "false arg2:range" },
			{ { "a", 3, 1 } :: { any }, 3, "false arg3:extra" },
			{ { "a" } :: { any }, 1, "false arg2:type" },
		}
		for _, case in argCases do
			local ok, reason = Validate.args(specs, table.unpack(case[1], 1, case[2]))
			if `{tostring(ok)} {tostring(reason)}` ~= case[3] then
				table.insert(fails, `args: {tostring(ok)} {tostring(reason)}, want {case[3]}`)
			end
		end
		t.expect(table.concat(fails, "\n")).toBe("")
	end)

	t.test(
		"SAFE-01 identifier policy: invisible code points refused in ids and list members; pet names refuse them",
		function()
			local fails = {}
			local S = { kind = "string", maxLength = 16 }
			-- every banned range at both ends, and the code point just outside each (when not banned itself)
			local banned = 0
			for _, r in D.BANNED do
				for _, cp in { r[1], r[2] } do
					banned += 1
					local ok, why = Validate.check(`a{utf8.char(cp)}b`, S)
					if ok or why ~= "control" then
						table.insert(
							fails,
							string.format("U+%04X: %s %s, want false control", cp, tostring(ok), tostring(why))
						)
					end
				end
				for _, cp in { r[1] - 1, r[2] + 1 } do
					if cp >= 0x20 and not D.banned(cp) and not (cp >= 0xD800 and cp <= 0xDFFF) then
						local ok, why = Validate.check(`a{utf8.char(cp)}b`, S)
						if not ok then
							table.insert(fails, string.format("U+%04X (allowed): refused %s", cp, tostring(why)))
						end
					end
				end
			end
			t.expect(banned).toBe(2 * #D.BANNED)
			-- list members follow it too (PetAction's uids, TradeSetOffer's offer)
			t.expect(Contracts.uidOrUids({ UID, "a\u{85}b" })).toBe(false)
			t.expect(Contracts.uidOrUids({ UID, "a\u{200B}b" })).toBe(false)
			t.expect(Contracts.uidList({ "\u{202E}x" })).toBe(false)
			t.expect(Contracts.uidList({ UID, UID2 })).toBe(true)
			-- pet names are free text for the contract (PetRename) and refused by the sanitiser, with its reason
			local rename = Contracts.get("PetRename").args
			for _, name in
				{
					"Fluffy\u{85}",
					"Flu\u{200B}ffy",
					"Flu\u{200D}ffy",
					"\u{202E}Fluffy",
					"\u{FEFF}Fluffy",
					"Flu\u{AD}ffy",
				}
			do
				t.expect((Validate.args(rename, UID, name))).toBe(true)
				local clean, why = PetNameLogic.sanitize(name)
				if clean ~= nil or why ~= "name invalid" then
					table.insert(fails, `pet name {name}: {tostring(clean)} {tostring(why)}`)
				end
			end
			t.expect((PetNameLogic.sanitize("Fluffy \u{1F43E}"))).toBe("Fluffy \u{1F43E}")
			t.expect(table.concat(fails, "\n")).toBe("")
		end
	)
end
