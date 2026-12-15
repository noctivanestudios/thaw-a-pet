--!strict
-- Remote contracts (spec rev 166, R49, §4 Security Prevention; SAFE-01). Every remote in Shared/Net is
-- declared here once: who may call it, its token bucket (rate per second, burst), one Validate.Spec per
-- argument (nothing more is accepted) and the modules its handler's refusal reasons come from. Guard reads
-- this table for every registration (Guard.on, Guard.onInvoke) and refuses server-to-client remotes a client
-- fires ("direction"). Pure: no services, no Instances (tests/SecurityContract.spec loads it offline).
--
-- Refusal classes (SAFE-03 consumes them through Guard.onReject; nothing scores yet):
--   stale  an honest client can hit it (lag, a closed window, a pet that just moved, a cooldown)
--   forge  impossible from the official client (an unowned uid, an unknown title or look, a level past max)
--   args   the argument shape (Guard's specs, or a handler's own shape check)
--   rate   Guard's token bucket (aggregated drops)
--   paused a kill switch (SAFE-05)
--   error  our bug: a handler error, a refusal with no reason, a reason not classified here
-- Only forge, args and floods may feed Detection; stale and error never score a player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = Shared:WaitForChild("Logic")
local Validate = require(script.Parent.Validate)
local TraceConfig = require(Shared:WaitForChild("Config"):WaitForChild("Trace"))
local TitlesConfig = require(Shared.Config:WaitForChild("Titles"))
local TraceLogic = require(Logic:WaitForChild("TraceLogic"))
local OverheatLogic = require(Logic:WaitForChild("OverheatLogic"))
local PowerLogic = require(Logic:WaitForChild("PowerLogic"))
local PetLogic = require(Logic:WaitForChild("PetLogic"))
local ExhibitLogic = require(Logic:WaitForChild("ExhibitLogic"))
local LoadoutLogic = require(Logic:WaitForChild("LoadoutLogic"))
local PetNameLogic = require(Logic:WaitForChild("PetNameLogic"))
local TradeLogic = require(Logic:WaitForChild("TradeLogic"))
local StyleLogic = require(Logic:WaitForChild("StyleLogic"))

local Contracts = {}

export type Class = "stale" | "forge" | "args" | "rate" | "paused" | "error"
export type Kind = "event" | "function" | "s2c"

export type Contract = {
	kind: Kind, -- event: client fires; function: client invokes; s2c: server-to-client only (refused)
	rate: number, -- tokens per second per player
	burst: number, -- bucket size
	args: { Validate.Spec }, -- one per argument; extra arguments are refused
	sources: { string }, -- files whose refusal reasons the handler returns (static check, SecurityContract.spec)
	classes: { [string]: Class }?, -- this remote's own class for a reason (over REASONS)
	unreliable: boolean?, -- an UnreliableRemoteEvent (s2c only today)
	-- fields every refusal of a call adds to the client's `reject` payload, from its arguments (Guard.on's
	-- Echo: arguments, handler, the window's first rate drop); nil when the call names nothing usable
	echo: ((...any) -> { [string]: any }?)?,
	notifyQuiet: boolean?, -- quiet refusals reach the client too (`quiet = true`: no toast, no sound)
}

Contracts.CLASSES = { "stale", "forge", "args", "rate", "paused", "error" } :: { Class }

-- Reasons Guard itself gives (before or around a handler).
Contracts.GUARD_REASONS = {
	rate = "rate", -- token bucket
	args = "args", -- Validate.args refused the arguments (or a handler's own shape check)
	error = "error", -- the handler raised
	refused = "error", -- the handler returned false without a reason
	paused = "paused", -- a kill switch is on (SAFE-05; the handlers ask Systems/KillSwitch.refusal)
	starting = "paused", -- a fail-closed kill switch (trade) whose state this server has not read yet (SAFE-05)
	direction = "forge", -- a client fired a server-to-client remote
} :: { [string]: Class }

-- Every refusal reason a handler of a remote below can return, with its class. One meaning per word across
-- the game; a remote whose word means something else names it in its own `classes`.
Contracts.REASONS = {
	-- stale: an honest client meets these (lag, races with its own UI, state it has not seen yet)
	stale = "stale",
	quiet = "stale",
	moved = "stale", -- R21 movement check
	cooldown = "stale", -- a handler's own pacing (PetFollow, PetRename, release, evolve) or OVH-01 cooling
	busy = "stale",
	face = "stale",
	sight = "stale",
	heat = "stale",
	["too far"] = "stale",
	reserved = "stale",
	helpers = "stale",
	rite = "stale",
	shell = "stale",
	layer = "stale",
	power = "stale", -- a power mode not open yet (the client never offers one; a reset can race)
	["not yours"] = "stale", -- another player's personal block
	["Collection full"] = "stale",
	["collection full"] = "stale",
	["partner full"] = "stale",
	["owner left"] = "stale",
	["not enough coins"] = "stale",
	["nothing to release"] = "stale",
	["in trade"] = "stale",
	trade = "stale",
	locked = "stale",
	bound = "stale",
	exhibit = "stale",
	follower = "stale",
	follow = "stale",
	show = "stale",
	stored = "stale",
	slots = "stale",
	swap = "stale",
	hidden = "stale",
	members = "stale",
	place = "stale",
	empty = "stale",
	["build none"] = "stale",
	["build empty"] = "stale",
	renaming = "stale",
	["name filter"] = "stale",
	["name long"] = "stale",
	["name invalid"] = "stale",
	["name blank"] = "stale",
	["vip claimed"] = "stale",
	["in progress"] = "stale",
	["not vip"] = "stale",
	restricted = "stale",
	unavailable = "stale",
	["Trade in progress"] = "stale",
	["Under review"] = "stale",
	["Not available for your account"] = "stale",
	["Already yours"] = "stale",
	["Boost full (4 h max)"] = "stale",
	["Amount changed"] = "stale",
	["Coins full"] = "stale",
	["Festival full"] = "stale",

	["boost full"] = "stale",
	["vouchers full"] = "stale",
	["grant waiting"] = "stale",
	["no trade"] = "stale",
	["invite gone"] = "stale",
	["invite expired"] = "stale",
	absent = "stale",
	["trade off"] = "stale",
	["your trade off"] = "stale",
	["trade policy"] = "stale",
	["voucher policy"] = "stale",
	["not enough vouchers"] = "stale",
	["their vouchers full"] = "stale",
	["trade far"] = "stale",
	trading = "stale",
	["you trading"] = "stale",
	["invite pending"] = "stale",
	["invite limit"] = "stale",
	["invite cooldown"] = "stale",
	["trade closing"] = "stale",
	["trade cooldown"] = "stale",
	["trade limit"] = "stale",
	["partner cooldown"] = "stale",
	["trade focus"] = "stale",
	["you focus"] = "stale",
	["trade bound"] = "stale",
	shelved = "stale",
	changed = "stale",
	["not ready"] = "stale",
	range = "stale", -- ZoneAction away from the barrier
	order = "stale", -- the zone before is still locked
	species = "stale", -- a zone gate's species (the client foresees it)
	zone = "stale", -- a follow slot whose zone is locked (UpgradeLogic)
	profile = "stale",
	-- forge: the official client never sends these
	["not owned"] = "forge",
	owned = "forge", -- PetFollow / PlaceLogic: the uid is not this player's pet
	["locked zone"] = "forge", -- a block of a zone the player has not unlocked
	["max level"] = "forge",
	["max stars"] = "forge",
	["no match"] = "forge",
	duplicate = "forge",
	["too many"] = "forge",
	["invite not yours"] = "forge",
	self = "forge",
	["offer full"] = "forge",
	["unknown voucher"] = "forge",
	["voucher count"] = "forge",
	["not earned"] = "forge",
	["unknown title"] = "forge",
	unknown = "forge", -- StyleEquip: no such look or decor item
	unowned = "forge", -- StyleEquip: a look the player does not own
	["slot locked"] = "forge",
	-- args: a shape a handler checks itself
	option = "args",
	type = "args",
	length = "args",
	kind = "args",
	["no travel"] = "args",
	-- error: ours
	mode = "error", -- no such release mode (Ice.crack)
	["release error"] = "error",
	["invalid state"] = "error",
} :: { [string]: Class }

-- Named validators (`validator` on a spec): pure predicates Guard runs before the handler.

local UID_SPEC: Validate.Spec = { kind = "string", maxLength = PetLogic.UID_MAX }

-- A plain array (keys exactly 1..n) of `min`..`max` entries, each passing `member`. Counts at most max + 1
-- entries: a huge table costs no more than a small one.
local function listOf(value: any, min: number, max: number, member: (any) -> boolean): boolean
	if type(value) ~= "table" then
		return false
	end
	local n = 0
	for k in next, value do
		n += 1
		if n > max or type(k) ~= "number" then
			return false
		end
	end
	if n < min then
		return false
	end
	-- n entries with keys 1..n all present: the keys are exactly 1..n
	for i = 1, n do
		local v = rawget(value, i)
		if v == nil or not member(v) then
			return false
		end
	end
	return true
end

local function isUid(value: any): boolean
	return (Validate.check(value, UID_SPEC))
end

-- PetAction's second argument: one pet uid ("lock") or a list of 1..PET_LIST_MAX uids ("evolve",
-- "release"; the handler's PetLogic.planEvolve / planRelease check the count, repeats and ownership).
-- Every uid, alone or in a list, follows the identifier policy (Validate: UTF-8, no control or invisible
-- formatting code point; Codex test review 2026-12-10 #14).
function Contracts.uidOrUids(value: any): boolean
	if type(value) == "string" then
		return isUid(value)
	end
	return listOf(value, 1, Contracts.PET_LIST_MAX, isUid)
end
Contracts.PET_LIST_MAX = 128 -- above PetLogic's 100-pet release cap: the handler says "too many" below it

-- TradeSetOffer's argument: a list of 0..OFFER_LIST_MAX uids ({} clears the offer); TradeLogic.parseOffer
-- (the handler) then refuses more than MAX_PETS ("offer full") and repeats ("duplicate").
function Contracts.uidList(value: any): boolean
	return listOf(value, 0, Contracts.OFFER_LIST_MAX, isUid)
end
Contracts.OFFER_LIST_MAX = 64

-- The shape is checked before forwarding. Trade owns catalogue, quantity, escrow and policy.
function Contracts.voucherMap(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local size = 0
	for key, units in next, value do
		size += 1
		if
			size > 64
			or type(key) ~= "string"
			or #key > 32
			or not string.match(key, "^[%w_]+$")
			or not Validate.isFiniteNumber(units)
		then
			return false
		end
	end
	return true
end

-- SettingSet's value: a volume (a finite number; Settings.apply checks 0..1 per key) or a toggle.
function Contracts.staffArgs(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for k, v in value do
		if k ~= "value" or not Validate.check(v, { kind = "string", maxLength = 64 }) then
			return false
		end
	end
	return true
end
function Contracts.settingValue(value: any): boolean
	return type(value) == "boolean" or Validate.isFiniteNumber(value)
end

local function str(maxLength: number, extra: { [string]: any }?): Validate.Spec
	local spec: { [string]: any } = { kind = "string", maxLength = maxLength }
	if extra then
		for k, v in extra do
			spec[k] = v
		end
	end
	return spec :: any
end

local function int(min: number, max: number, optional: boolean?): Validate.Spec
	return { kind = "int", min = min, max = max, optional = optional }
end

local BLOCK_ID_MAX = 48 -- Systems/Ice.MAX_BLOCK_ID
local WIRE_MAX = 2 ^ 31
Contracts.BLOCK_ID_MAX = BLOCK_ID_MAX

local ICE = "src/server/Systems/Ice.luau"
local TRADE = { "src/server/Systems/Trade.luau", "src/shared/Logic/TradeLogic.luau" }

local function event(rate: number, burst: number, args: { Validate.Spec }, sources: { string }): Contract
	return { kind = "event", rate = rate, burst = burst, args = args, sources = sources }
end

local function func(rate: number, burst: number, sources: { string }): Contract
	return { kind = "function", rate = rate, burst = burst, args = {}, sources = sources }
end

-- A server-to-client remote: any client call is refused as "direction" (forge), quietly.
local function s2c(unreliable: boolean?): Contract
	return { kind = "s2c", rate = 1, burst = 2, args = {}, sources = {}, unreliable = unreliable }
end

Contracts.REMOTES = {
	-- server to client
	StateSync = s2c(),
	PetsSync = s2c(),
	Notify = s2c(),
	BlockCracked = s2c(),
	WorldFx = s2c(),
	TradeSync = s2c(),
	KeenNose = s2c(),
	BeamSync = s2c(true),
	BlockProgress = s2c(true),

	-- thaw (Systems/Ice): (blockId, face 1..4?, focus entry?, power wire?)
	TraceBegin = event(6, 10, {
		str(BLOCK_ID_MAX),
		int(1, 4, true),
		int(0, 2 ^ 31, true),
		int(1, PowerLogic.MAX_WIRE, true),
	}, {
		ICE,
		"src/server/Systems/Power.luau",
		"src/shared/Logic/PowerLogic.luau",
		"src/shared/Logic/ReserveLogic.luau",
		"src/shared/Logic/CoThawLogic.luau",
	}),
	-- (blockId, seq, layer, contact, samples, progress?, power?, heat?); the handler checks seq and layer
	-- against the reservation (rising seq, a layer of this block)
	TraceUpdate = event(TraceConfig.REPORT_RATE, TraceConfig.REPORT_BURST, {
		str(BLOCK_ID_MAX),
		int(0, WIRE_MAX),
		int(1, WIRE_MAX),
		{ kind = "number", min = 0 },
		{ kind = "check", fn = TraceLogic.samplesOk, validator = "TraceLogic.samplesOk", optional = true },
		{ kind = "number", min = 0, max = 1, optional = true },
		int(1, PowerLogic.MAX_WIRE, true),
		{ kind = "check", fn = OverheatLogic.wireOk, validator = "OverheatLogic.wireOk", optional = true },
	}, {
		ICE,
		"src/server/Systems/Power.luau",
		"src/server/Systems/Rewards.luau",
		"src/shared/Logic/PowerLogic.luau",
	}),
	TraceEnd = event(6, 10, { str(BLOCK_ID_MAX) }, { ICE }),

	-- pets (Systems/Pets, Systems/PetNames, Systems/Loadouts, Systems/Exhibit)
	PetAction = event(6, 10, {
		{ kind = "enum", options = { lock = true, evolve = true, release = true } },
		{ kind = "check", fn = Contracts.uidOrUids, validator = "Contracts.uidOrUids" },
		{ kind = "bool", optional = true },
	}, { "src/server/Systems/Pets.luau", "src/shared/Logic/PetLogic.luau" }),
	PetFollow = event(4, 8, {
		str(PetLogic.UID_MAX),
		{ kind = "bool" },
		str(PetLogic.UID_MAX, { optional = true }), -- rev 126 quick follow: the follower to swap out
	}, {
		"src/server/Systems/Pets.luau",
		"src/shared/Logic/PlaceLogic.luau",
		"src/shared/Logic/PetLogic.luau",
	}),
	PetRename = event(PetNameLogic.LIMITS.remoteRate, PetNameLogic.LIMITS.remoteBurst, {
		str(ExhibitLogic.UID_MAX),
		-- free text: PetNameLogic normalises spaces and control code points (Systems/PetNames filters it)
		str(PetNameLogic.MAX_BYTES, { allowEmpty = true, control = true }),
	}, { "src/server/Systems/PetNames.luau", "src/shared/Logic/PetNameLogic.luau" }),
	PetLoadout = event(1, 2, LoadoutLogic.ARG_SPECS :: { any }, {
		"src/server/Systems/Loadouts.luau",
		"src/shared/Logic/LoadoutLogic.luau",
	}),
	ExhibitAction = event(6, 10, ExhibitLogic.ARG_SPECS :: { any }, {
		"src/server/Systems/Exhibit.luau",
		"src/shared/Logic/ExhibitLogic.luau",
		"src/shared/Logic/PlaceLogic.luau",
		"src/server/Systems/Upgrades.luau",
		"src/shared/Logic/UpgradeLogic.luau",
		"src/server/Systems/Wallet.luau",
	}),
	BuyUpgrade = event(4, 6, {
		str(16),
		int(1, 100), -- above every track's max (Boots 48, rev 100)
	}, {
		"src/server/Systems/Upgrades.luau",
		"src/shared/Logic/UpgradeLogic.luau",
		"src/server/Systems/Wallet.luau",
	}),
	-- (action, zone id); ZoneLogic.request refuses "travel" with its own reason (rev 12)
	ZoneAction = event(1, 2, { str(16), str(32) }, {
		"src/server/Systems/Zones.luau",
		"src/shared/Logic/ZoneLogic.luau",
		"src/server/Systems/Wallet.luau",
	}),

	-- trading (Systems/Trade; rules in Logic/TradeLogic)
	StaffCommand = event(1, 3, {
		str(24),
		{ kind = "userId" },
		{ kind = "check", fn = Contracts.staffArgs, validator = "Contracts.staffArgs" },
		str(200, { allowEmpty = true }),
	}, { "src/server/Systems/AdminAgent.luau" }),
	TradeInvite = event(1, 2, { { kind = "userId" } }, TRADE),
	TradeRespond = event(2, 4, { str(TradeLogic.ID_MAX), { kind = "bool" } }, TRADE),
	TradeSetOffer = event(4, 8, {
		{ kind = "check", fn = Contracts.uidList, validator = "Contracts.uidList" },
		{ kind = "check", fn = Contracts.voucherMap, validator = "Contracts.voucherMap", optional = true },
	}, TRADE),
	-- (on, the offer version the window showed: an older one is refused "changed")
	PanelState = event(4, 4, { { kind = "bool" } }, { "src/server/Systems/Catch.luau" }),
	TradeReady = event(3, 6, { { kind = "bool" }, int(0, 1e9) }, TRADE),
	TradeConfirm = event(2, 4, { int(0, 1e9) }, TRADE),
	TradeCancel = event(2, 4, {}, TRADE),

	-- shop, settings, titles, looks, huddles, power
	VoucherAction = event(2, 4, {
		{ kind = "enum", options = { use = true } },
		str(32),
		int(0, 9007199254740991, true),
	}, { "src/server/Systems/Vouchers.luau" }),
	ShopAction = event(1, 3, {
		{ kind = "enum", options = { buy = true, vipDaily = true } },
		str(48, { optional = true }), -- a Products key (the longest is 11)
	}, {
		"src/server/Systems/Purchases.luau",
		"src/server/Systems/VipDaily.luau",
	}),
	SettingSet = event(8, 12, {
		str(24),
		{ kind = "check", fn = Contracts.settingValue, validator = "Contracts.settingValue" },
	}, { "src/server/Systems/Settings.luau" }),
	TitleEquip = event(2, 4, { str(TitlesConfig.MAX_ID, { allowEmpty = true }) }, {
		"src/server/Systems/Titles.luau",
		"src/shared/Logic/TitleLogic.luau",
	}),
	StyleEquip = event(2, 4, {
		str(StyleLogic.MAX_KIND),
		str(StyleLogic.MAX_ID, { allowEmpty = true }),
		{ kind = "bool", optional = true },
	}, { "src/server/Systems/Style.luau", "src/shared/Logic/StyleLogic.luau" }),
	HuddleFollow = event(1, 2, { str(40) }, {
		"src/server/Systems/Bonuses.luau",
		"src/shared/Logic/HuddleLogic.luau",
		"src/shared/Logic/PlaceLogic.luau",
	}),
	HuddleBase = event(1, 2, { str(40) }, {
		"src/server/Systems/Bonuses.luau",
		"src/shared/Logic/HuddleLogic.luau",
		"src/shared/Logic/PlaceLogic.luau",
	}),
	PowerSet = event(4, 6, { int(1, PowerLogic.MAX_WIRE) }, {
		"src/server/Systems/Power.luau",
		"src/shared/Logic/PowerLogic.luau",
	}),

	-- functions: no arguments; the answer is built from the server's own state
	GetProfile = func(1, 3, { "src/server/Systems/Sync.luau" }),
	GetBestiary = func(2, 4, { "src/server/Systems/Album.luau" }),
} :: { [string]: Contract }

-- ShopAction "owned": the pass or one-time offer is owned already (an honest second tap), not a pet uid
Contracts.REMOTES.StaffCommand.classes = {
	["player left"] = "stale",
	loading = "stale",
	["review failed"] = "stale",
	command = "args",
} :: { [string]: Class }
Contracts.REMOTES.TradeSetOffer.classes = { bound = "forge" :: Class }
Contracts.REMOTES.VoucherAction.classes = { args = "forge" :: Class }
Contracts.REMOTES.ShopAction.classes = { owned = "stale" :: Class }

-- Match each refusal to the row that requested it, including quiet throttles.
for _, key in { "HuddleFollow", "HuddleBase" } do
	Contracts.REMOTES[key].notifyQuiet = true
	Contracts.REMOTES[key].echo = function(id: any): { [string]: any }?
		return if Validate.isStringMax(id, 40) then { huddleId = id } else nil
	end
end

-- TraceBegin: every refusal names the block and the focus entry it refuses (BeamLogic.refusalFor), and a
-- quiet one (`face`, `cooldown`, `rate`, `args`, ...) reaches the client too, so its focus ends at once
-- (review 2026-12-08 low 7, spec rev 160). An argument refusal echoes too (Codex test review 2026-12-10 #10:
-- the SAFE-01 move of the argument checks into Guard had dropped it).
Contracts.REMOTES.TraceBegin.notifyQuiet = true
Contracts.REMOTES.TraceBegin.echo = function(blockId: any, _face: any, entry: any): { [string]: any }?
	if not Validate.isStringMax(blockId, BLOCK_ID_MAX) then
		return nil
	end
	return {
		blockId = blockId,
		entry = if Validate.isIntegerInRange(entry, 0, WIRE_MAX) then entry else nil,
	}
end

function Contracts.get(name: string): Contract
	local contract = Contracts.REMOTES[name]
	assert(contract, `no contract for remote {name}`)
	return contract
end

-- The class of refusal `reason` on remote `name`, or nil when nothing classifies it (Guard treats that as
-- "error" and lists it: Guard.unclassified).
function Contracts.classOf(name: string, reason: string): Class?
	local contract = Contracts.REMOTES[name]
	local own = if contract and contract.classes then contract.classes[reason] else nil
	if own ~= nil then
		return own :: Class
	end
	return Contracts.GUARD_REASONS[reason] or Contracts.REASONS[reason]
end

return Contracts
