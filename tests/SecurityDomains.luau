--!strict
-- SAFE-01 (spec rev 166): the independent oracle of the remote security specs (a helper, not a spec). What
-- each remote's arguments may be (DOMAINS, `verdict`), its token bucket (BUDGETS), the official client's
-- call shapes (HONEST), the server-to-client remotes and the identifier policy. Written from Shared/Net's
-- comments, the client's FireServer / InvokeServer calls, the pre-SAFE-01 registrations (b8d87df: every
-- Guard.on rate and burst), the trace protocol (Config/Trace: MAX_REPORT 24, MAX_COORD 2.6, START -1,
-- LIFT -2, MAX_DT 0.25; EconomyData overheat wireMax 1.5) and docs/notes/ANTICHEAT-RBAC-166.md section 3.
-- Nothing here reads Net/Contracts or Net/Validate (Codex test review 2026-12-10 #6: an oracle that calls the
-- code under test shares its blind spots). tests/SecurityContract.spec (offline) and tests/SecurityFuzz.spec
-- (engine) both use it.

local SecurityDomains = {}

-- Server-to-client remotes, from Shared/Net's "S->C" comments; BeamSync and BlockProgress are unreliable.
SecurityDomains.SERVER_TO_CLIENT = {
	StateSync = "event",
	PetsSync = "event",
	Notify = "event",
	BlockCracked = "event",
	WorldFx = "event",
	TradeSync = "event",
	KeenNose = "event",
	BeamSync = "unreliable",
	BlockProgress = "unreliable",
} :: { [string]: string }

-- Token buckets {rate per second, burst}: the pre-SAFE-01 registrations (b8d87df) for every
-- client-to-server remote, 1/2 for the server-to-client sinks (new in SAFE-01).
SecurityDomains.BUDGETS = {
	TraceBegin = { 6, 10 },
	TraceUpdate = { 15, 35 }, -- Config/Trace REPORT_RATE / REPORT_BURST (GAME_SPEC §4, rev 105)
	TraceEnd = { 6, 10 },
	PetAction = { 6, 10 },
	PetFollow = { 4, 8 },
	PetRename = { 2, 4 },
	PetLoadout = { 1, 2 },
	ExhibitAction = { 6, 10 },
	BuyUpgrade = { 4, 6 },
	ZoneAction = { 1, 2 },
	StaffCommand = { 1, 3 },
	TradeInvite = { 1, 2 },
	TradeRespond = { 2, 4 },
	TradeSetOffer = { 4, 8 },
	PanelState = { 4, 4 },
	TradeReady = { 3, 6 },
	TradeConfirm = { 2, 4 },
	TradeCancel = { 2, 4 },
	VoucherAction = { 2, 4 },
	ShopAction = { 1, 3 },
	SettingSet = { 8, 12 },
	TitleEquip = { 2, 4 },
	StyleEquip = { 2, 4 },
	HuddleFollow = { 1, 2 },
	HuddleBase = { 1, 2 },
	PowerSet = { 4, 6 },
	GetProfile = { 1, 3 },
	GetBestiary = { 2, 4 },
	StateSync = { 1, 2 },
	PetsSync = { 1, 2 },
	Notify = { 1, 2 },
	BlockCracked = { 1, 2 },
	WorldFx = { 1, 2 },
	TradeSync = { 1, 2 },
	KeenNose = { 1, 2 },
	BeamSync = { 1, 2 },
	BlockProgress = { 1, 2 },
} :: { [string]: { number } }

-- The identifier policy (docs/notes/ANTICHEAT-RBAC-166.md section 3): code points no identifier carries.
-- C0 controls and DEL, C1 controls, soft hyphen, Arabic letter mark, Hangul fillers, Mongolian vowel
-- separator, zero-width and direction marks, line / paragraph separators and bidi embeddings / overrides,
-- word joiner, invisible operators and bidi isolates, BOM, interlinear annotation, tag characters.
SecurityDomains.BANNED = {
	{ 0x0000, 0x001F },
	{ 0x007F, 0x009F },
	{ 0x00AD, 0x00AD },
	{ 0x061C, 0x061C },
	{ 0x115F, 0x1160 },
	{ 0x180E, 0x180E },
	{ 0x200B, 0x200F },
	{ 0x2028, 0x202E },
	{ 0x2060, 0x206F },
	{ 0x3164, 0x3164 },
	{ 0xFEFF, 0xFEFF },
	{ 0xFFA0, 0xFFA0 },
	{ 0xFFF9, 0xFFFB },
	{ 0xE0000, 0xE007F },
} :: { { number } }

local function banned(cp: number): boolean
	for _, r in SecurityDomains.BANNED do
		if cp >= r[1] and cp <= r[2] then
			return true
		end
	end
	return false
end
SecurityDomains.banned = banned

-- Argument domains ----------------------------------------------------------------------------------------

export type Domain = {
	t: string, -- string | int | number | userId | bool | enum | list | union | samples | heat
	min: number?,
	max: number?,
	empty: boolean?,
	free: boolean?, -- free text: control and invisible code points reach the handler (pet names)
	opt: boolean?,
	set: { [string]: boolean }?,
	member: Domain?, -- list: each entry
	any: { Domain }?,
}

local function S(max: number, o: { empty: boolean?, free: boolean?, opt: boolean? }?): Domain
	local opts: any = o or {}
	return { t = "string", max = max, empty = opts.empty, free = opts.free, opt = opts.opt }
end
local function I(min: number, max: number, opt: boolean?): Domain
	return { t = "int", min = min, max = max, opt = opt }
end
local function N(min: number?, max: number?, opt: boolean?): Domain
	return { t = "number", min = min, max = max, opt = opt }
end
local function B(opt: boolean?): Domain
	return { t = "bool", opt = opt }
end
local function E(list: { string }): Domain
	local set = {}
	for _, v in list do
		set[v] = true
	end
	return { t = "enum", set = set }
end
local function L(member: Domain, min: number, max: number): Domain
	return { t = "list", member = member, min = min, max = max }
end
local function U(...: Domain): Domain
	return { t = "union", any = { ... } }
end

local UID = S(64)
local BLOCK = S(48)

-- One domain per argument, in order (nothing past the last is accepted).
SecurityDomains.DOMAINS = {
	-- (blockId <= 48 bytes, face 1..4, focus entry 0..2^31, power wire 1..3)
	TraceBegin = { BLOCK, I(1, 4, true), I(0, 2 ^ 31, true), I(1, 3, true) },
	-- (blockId, seq 0..2^31, layer 1..2^31, contact >= 0, samples, progress 0..1, power 1..3, meter share)
	TraceUpdate = {
		BLOCK,
		I(0, 2 ^ 31),
		I(1, 2 ^ 31),
		N(0, nil),
		{ t = "samples", opt = true },
		N(0, 1, true),
		I(1, 3, true),
		{ t = "heat", opt = true },
	},
	TraceEnd = { BLOCK },
	-- (action, a uid or a list of 1..128 uids, lock value)
	PetAction = { E({ "lock", "evolve", "release" }), U(UID, L(UID, 1, 128)), B(true) },
	PetFollow = { UID, B(), S(64, { opt = true }) },
	-- the name is free text: PetNameLogic.sanitize refuses invisible code points itself ("name invalid")
	PetRename = { UID, S(200, { empty = true, free = true }) },
	PetLoadout = { E({ "save", "apply", "clear" }), E({ "follow", "base" }), I(1, 3) },
	ExhibitAction = { E({ "place", "remove", "auto", "collect", "buySlot" }), S(64, { opt = true }), I(1, 14, true) },
	BuyUpgrade = { S(16), I(1, 100) },
	ZoneAction = { S(16), S(32) },
	StaffCommand = { S(24), { t = "userId" }, { t = "staffArgs" }, S(200, { empty = true }) },
	TradeInvite = { { t = "userId" } },
	TradeRespond = { S(64), B() },
	TradeSetOffer = { L(UID, 0, 64), { t = "voucherMap", opt = true } },
	PanelState = { B() },
	TradeReady = { B(), I(0, 1e9) },
	TradeConfirm = { I(0, 1e9) },
	TradeCancel = {},
	VoucherAction = { E({ "use" }), S(32), I(0, 9007199254740991, true) },
	ShopAction = { E({ "buy", "vipDaily" }), S(48, { opt = true }) },
	SettingSet = { S(24), U(B(), N()) },
	TitleEquip = { S(40, { empty = true }) },
	StyleEquip = { S(8), S(32, { empty = true }), B(true) },
	HuddleFollow = { S(40) },
	HuddleBase = { S(40) },
	PowerSet = { I(1, 3) },
	GetProfile = {},
	GetBestiary = {},
} :: { [string]: { Domain } }

-- How the contract carries a domain (the sub-reason a refusal reports): a list, a union and the trace
-- protocol shapes are named validators ("check"); the rest are plain specs.
local CHECKED = { staffArgs = true, voucherMap = true, list = true, union = true, samples = true, heat = true }

local function finite(v: number): boolean
	return v == v and v ~= math.huge and v ~= -math.huge
end

-- Trace report samples: a flat array of (u, v, dt) triples, at most 24 of them; |u|, |v| <= 2.6; dt is
-- START (-1), LIFT (-2) or 0..0.25 seconds.
local function samplesOk(v: any): boolean
	if type(v) ~= "table" then
		return false
	end
	local n = 0
	for k, x in next, v do
		n += 1
		if n > 72 or type(k) ~= "number" or type(x) ~= "number" or not finite(x) then
			return false
		end
	end
	if n % 3 ~= 0 then
		return false
	end
	for i = 1, n do
		local x = rawget(v, i)
		if x == nil then
			return false
		end
		local slot = (i - 1) % 3
		if slot < 2 then
			if math.abs(x) > 2.6 then
				return false
			end
		elseif x ~= -1 and x ~= -2 and (x < 0 or x > 0.25 + 1e-6) then
			return false
		end
	end
	return true
end
SecurityDomains.samplesOk = samplesOk

-- (accepted, reason): what Guard's argument check must answer for `v` in domain `d`. `instance`: the value
-- is an Instance (offline they are emulated as tables; a real one is userdata), never a table or a string.
local function verdict(d: Domain, v: any, instance: boolean?): (boolean, string?)
	if v == nil then
		if d.opt then
			return true, nil
		end
		return false, "type" -- a missing argument, whatever its kind
	end
	local t = d.t
	local ty = if instance then "Instance" else type(v)
	if CHECKED[t] then
		local ok = false
		if instance then
			ok = false
		elseif t == "staffArgs" then
			ok = ty == "table"
			if ok then
				for k, item in next, v do
					if k ~= "value" or not verdict(S(64), item) then
						ok = false
						break
					end
				end
			end
		elseif t == "voucherMap" then
			ok = ty == "table"
			if ok then
				local n = 0
				for k, x in next, v do
					n += 1
					if
						n > 64
						or type(k) ~= "string"
						or #k < 1
						or #k > 32
						or string.find(k, "[^0-9a-zA-Z_]")
						or type(x) ~= "number"
						or not finite(x)
					then
						ok = false
						break
					end
				end
			end
		elseif t == "list" then
			ok = ty == "table"
			if ok then
				local n = 0
				for k in next, v do
					n += 1
					if n > (d.max :: number) or type(k) ~= "number" then
						ok = false
						break
					end
				end
				if ok then
					ok = n >= (d.min :: number)
					for i = 1, n do
						local m = rawget(v, i)
						if not ok then
							break
						end
						ok = m ~= nil and (verdict(d.member :: Domain, m))
					end
				end
			end
		elseif t == "union" then
			for _, inner in d.any :: { Domain } do
				local fits = verdict(inner, v)
				if fits then
					ok = true
				end
			end
		elseif t == "samples" then
			ok = samplesOk(v)
		elseif t == "heat" then
			ok = ty == "number" and v == v and v >= 0 and v <= 1.5
		end
		return ok, if ok then nil else "check"
	end
	if t == "string" then
		if ty ~= "string" then
			return false, "type"
		end
		if #v == 0 and not d.empty then
			return false, "length"
		end
		if #v > (d.max :: number) then
			return false, "length"
		end
		if utf8.len(v) == nil then
			return false, "utf8"
		end
		if not d.free then
			for _, cp in utf8.codes(v) do
				if banned(cp) then
					return false, "control"
				end
			end
		end
		return true, nil
	elseif t == "int" or t == "number" or t == "userId" then
		if ty ~= "number" then
			return false, "type"
		end
		if v ~= v then
			return false, "nan"
		end
		if v == math.huge or v == -math.huge then
			return false, "inf"
		end
		if t ~= "number" and v % 1 ~= 0 then
			return false, "integer"
		end
		if t == "userId" then
			return v ~= 0 and math.abs(v) < 2 ^ 53, if v ~= 0 and math.abs(v) < 2 ^ 53 then nil else "range"
		end
		if (d.min ~= nil and v < d.min) or (d.max ~= nil and v > d.max) then
			return false, "range"
		end
		return true, nil
	elseif t == "bool" then
		return ty == "boolean", if ty == "boolean" then nil else "type"
	elseif t == "enum" then
		if ty ~= "string" and ty ~= "number" then
			return false, "type"
		end
		if ty == "string" and (d.set :: { [string]: boolean })[v] then
			return true, nil
		end
		return false, "option"
	end
	error(`unknown domain {t}`)
end
SecurityDomains.verdict = verdict

-- (accepted, reason) for a whole call: the first refused argument's `arg<i>:<reason>`, or `arg<k>:extra`
-- for one argument past the last domain. `instances`: the argument positions holding an Instance.
function SecurityDomains.call(
	domains: { Domain },
	args: { [number]: any },
	n: number,
	instances: { [number]: boolean }?
): (boolean, string?)
	if n > #domains then
		return false, `arg{#domains + 1}:extra`
	end
	for i, d in domains do
		-- an argument past `n` was not sent (the client cut the call short)
		local ok, why = verdict(d, if i <= n then args[i] else nil, instances and instances[i])
		if not ok then
			return false, `arg{i}:{why}`
		end
	end
	return true, nil
end

-- Boundary values of a domain: just inside and just outside its limits.
function SecurityDomains.boundaries(d: Domain): { { label: string, value: any } }
	local out: { { label: string, value: any } } = {}
	if d.t == "string" then
		local max = d.max :: number
		table.insert(out, { label = `{max} bytes`, value = string.rep("a", max) })
		table.insert(out, { label = `{max + 1} bytes`, value = string.rep("a", max + 1) })
		-- the identifier policy at the edges of its ranges: U+0085 (C1), U+200B, U+202E, U+FEFF, U+2028
		for _, cp in { 0x85, 0x9F, 0xA0, 0x200B, 0x202E, 0x2066, 0xFEFF, 0x2028, 0xE0041 } do
			table.insert(out, { label = string.format("a U+%04X b", cp), value = `a{utf8.char(cp)}b` })
		end
	elseif d.t == "int" or d.t == "number" then
		if d.min and finite(d.min) then
			table.insert(out, { label = "min", value = d.min })
			table.insert(out, { label = "min - 1", value = d.min - 1 })
			table.insert(out, { label = "min - 0.001", value = d.min - 0.001 })
		end
		if d.max and finite(d.max) then
			table.insert(out, { label = "max", value = d.max })
			table.insert(out, { label = "max + 1", value = d.max + 1 })
			table.insert(out, { label = "max + 0.5", value = d.max + 0.5 })
		end
	elseif d.t == "staffArgs" then
		for i, a in
			{
				{},
				{ value = "1" },
				{ value = string.rep("A", 64) },
				{ value = string.rep("A", 65) },
				{ extra = true } :: any,
				{
					value = {} :: any,
				},
			} :: any
		do
			table.insert(out, { label = tostring(i), value = a })
		end
	elseif d.t == "voucherMap" then
		local samples: { any } = {
			{},
			{ vip = 1 },
			{ vip = { n = 1 } },
			{ incomeRush = "1" },
			{ [""] = 1 },
			{ ["bad key"] = 1 },
			{ coinsS = math.huge },
			{ vip = 0 / 0 },
			{ 1 },
			{ [string.rep("v", 33)] = 1 },
		}
		local large: { [string]: number } = {}
		for i = 1, 65 do
			large["v" .. i] = 1
		end
		table.insert(samples, large)
		for i, v in samples do
			table.insert(out, { label = "count map " .. i, value = v })
		end
	elseif d.t == "list" then
		local member = d.member :: Domain
		local good: any = if member.t == "string" then "0f8fad5b-d9cb-469f-a165-70867728950e" else 7
		local function list(n: number, at: number?, bad: any?): { any }
			local out2: { any } = {}
			for i = 1, n do
				out2[i] = if member.t == "string" then `{good}{i}` else i
			end
			if at then
				out2[at] = bad
			end
			return out2
		end
		local max = d.max :: number
		table.insert(out, { label = `{max} entries`, value = list(max) })
		table.insert(out, { label = `{max + 1} entries`, value = list(max + 1) })
		if (d.min :: number) > 0 then
			table.insert(out, { label = "no entries", value = {} })
		end
		-- malformed members, one at a time in a list of three (nested lists per protocol)
		local bads: { { any } } = {
			{ "a number member", 5 },
			{ "a string member", "x" },
			{ "a table member", {} },
			{ "a NaN member", 0 / 0 },
			{ "a fraction member", 2.5 },
			{ "a 65-byte member", string.rep("u", 65) },
			{ "an empty member", "" },
			{ "a control-byte member", "a\0b" },
			{ "a U+200B member", "a\u{200B}b" },
			{ "an invalid UTF-8 member", "\255" },
		}
		for _, bad in bads do
			table.insert(out, { label = `list with {tostring(bad[1])}`, value = list(3, 2, bad[2]) })
		end
		local holey = list(3)
		holey[5] = holey[1]
		table.insert(out, { label = "list with a hole", value = holey })
		local keyed: { [any]: any } = list(2)
		keyed.x = good
		table.insert(out, { label = "list with a string key", value = keyed })
	elseif d.t == "union" then
		for _, inner in d.any :: { Domain } do
			for _, b in SecurityDomains.boundaries(inner) do
				table.insert(out, b)
			end
		end
	elseif d.t == "samples" then
		for _, c in SecurityDomains.SAMPLE_CASES do
			table.insert(out, { label = `samples {c[1]}`, value = c[2] })
		end
	elseif d.t == "heat" then
		for _, v in { 0, 1.5, 1.5000001, -0.0001, 2 } do
			table.insert(out, { label = `heat {v}`, value = v })
		end
	end
	return out
end

-- Literal trace-report sample lists with the protocol's answer (TraceReportShapeMatchesProtocol).
local function triples(n: number, dt: number): { number }
	local out = {}
	for i = 1, n do
		table.insert(out, 0.1 * (i % 5))
		table.insert(out, -0.2)
		table.insert(out, dt)
	end
	return out
end
SecurityDomains.SAMPLE_CASES = {
	{ "empty", {}, true },
	{ "one triple", { 0.1, -0.2, 0.016 }, true },
	{ "START and LIFT dt", { 0, 0, -1, 2.6, -2.6, -2 }, true },
	{ "24 triples", triples(24, 0.016), true },
	{ "25 triples", triples(25, 0.016), false },
	{ "two numbers", { 0.1, 0.2 }, false },
	{ "u 2.61", { 2.61, 0, 0.016 }, false },
	{ "v -2.61", { 0, -2.61, 0.016 }, false },
	{ "dt 0.25", { 0, 0, 0.25 }, true },
	{ "dt 0.2501", { 0, 0, 0.2501 }, false },
	{ "dt -0.5", { 0, 0, -0.5 }, false },
	{ "dt -3", { 0, 0, -3 }, false },
	{ "NaN u", { 0 / 0, 0, 0.016 }, false },
	{ "inf dt", { 0, 0, math.huge }, false },
	{ "a string", { "0", 0, 0.016 } :: { any }, false },
	{
		"a string key",
		(function(): any
			local v: { [any]: any } = { 0, 0, 0.016 }
			v.x = 1
			return v
		end)(),
		false,
	},
	{ "a hole", (function(): any
		local v: { [any]: any } = { 0, 0 }
		v[4] = 0.016
		return v
	end)(), false },
} :: { { any } }

-- The official client's call shapes (src/client FireServer / InvokeServer), each must reach the handler
-- unchanged. One call's arguments with their count (trailing and middle nils kept, as the client sends them).
export type Args = { [number]: any, n: number }
local function P(...: any): Args
	return table.pack(...) :: any
end
SecurityDomains.P = P

local UID1 = "0f8fad5b-d9cb-469f-a165-70867728950e"
local UID2 = "7c9e6679-7425-40de-944b-e07fc1f90ae7"
local UID3 = "16fd2706-8baf-433b-82eb-8c7fada847da"
SecurityDomains.UID = UID1

SecurityDomains.HONEST = {
	TraceBegin = { P("b_birch_12", 2, 7, 2) },
	TraceUpdate = {
		P("b_birch_12", 12, 1, 0.8, { 0.1, -0.2, 0.016, 0.2, 0.3, 0.017 }, nil, 2, 0.35),
		P("b_birch_12", 13, 2, 0, {}, 0.42, 3, 0),
	},
	TraceEnd = { P("b_birch_12") },
	PetAction = { P("evolve", { UID1, UID2, UID3 }), P("release", { UID1 }), P("lock", UID1, true) },
	PetFollow = { P(UID1, false), P(UID1, true), P(UID1, true, UID2) },
	PetRename = { P(UID1, "Sir Fluff"), P(UID1, "") },
	PetLoadout = { P("apply", "follow", 1), P("save", "base", 3) },
	ExhibitAction = { P("place", UID1, 2), P("remove", nil, 3), P("auto"), P("buySlot", nil, 5), P("collect") },
	BuyUpgrade = { P("heater", 2) },
	ZoneAction = { P("unlock", "amber") },
	StaffCommand = { P("kick", 123456, {}, "reason"), P("shortBan", 123456, { value = "30" }, "approved") },
	TradeInvite = { P(123456) },
	TradeRespond = { P(UID1, true) },
	TradeSetOffer = { P({ UID1, UID2 }), P({}), P({}, { vip = 1 }), P({ UID1 }, { coinsL = 99 }) },
	PanelState = { P(true), P(false) },
	TradeReady = { P(true, 3) },
	TradeConfirm = { P(3) },
	TradeCancel = { P() },
	VoucherAction = { P("use", "incomeRush10"), P("use", "coinsS", 400) },
	ShopAction = { P("vipDaily"), P("buy", "coinsS") },
	SettingSet = { P("pinActive", true), P("music", 0.4) },
	TitleEquip = { P(""), P("firstThaw") },
	StyleEquip = { P("beam", "ember"), P("decor", "lantern", false), P("beam", "") },
	HuddleFollow = { P("tidePool") },
	HuddleBase = { P("tidePool") },
	PowerSet = { P(3) },
	GetProfile = { P() },
	GetBestiary = { P() },
} :: { [string]: { Args } }

-- A deep copy (cycles kept as cycles): the honest-call test compares what arrived with what was sent.
function SecurityDomains.copy(v: any, seen: { [any]: any }?): any
	if type(v) ~= "table" then
		return v
	end
	local map = seen or {}
	if map[v] then
		return map[v]
	end
	local out = {}
	map[v] = out
	for k, x in next, v do
		out[SecurityDomains.copy(k, map)] = SecurityDomains.copy(x, map)
	end
	return out
end

-- The first difference between two values (nil: equal; NaN equals NaN; cycles followed once).
function SecurityDomains.diff(a: any, b: any, path: string, seen: { [any]: boolean }?): string?
	if type(a) ~= "table" or type(b) ~= "table" then
		if a == b or (a ~= a and b ~= b) then
			return nil
		end
		return `{path}: {tostring(a)} vs {tostring(b)}`
	end
	local s = seen or {}
	if s[a] then
		return nil
	end
	s[a] = true
	for k, v in next, a do
		local d = SecurityDomains.diff(v, rawget(b, k), `{path}.{tostring(k)}`, s)
		if d then
			return d
		end
	end
	for k in next, b do
		if rawget(a, k) == nil then
			return `{path}.{tostring(k)}: added`
		end
	end
	return nil
end

return SecurityDomains
