--!strict
-- Remote registry. The server creates every remote under ReplicatedStorage.Remotes at startup;
-- clients wait for them by name. C->S remotes carry intent only; the server validates everything.
-- Spec rev 166 (SAFE-01): every name here has one contract in ServerScriptService.Server.Net.Contracts
-- (rate, burst, argument specs, refusal classes) and one Guard registration; a server-to-client remote a
-- client fires is refused. `FtueStep` was removed: no client fired it and no server handled it (the FTUE
-- beats are server-observed, Ice.ftue).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

Net.EVENTS = {
	-- S->C
	"StateSync", -- (state table) small profile fields, throttled
	"PetsSync", -- (op: "full" | "add" | "remove" | "update" | "names" | "bonus", payload); names: { [uid]: filtered name | false } (rev 50); bonus: { [uid]: BonusLogic.Line | false } (rev 55)
	"Notify", -- (kind: string, payload: table) toasts and rejections
	"BlockCracked", -- (blockId, pet record, coins, isNew, reveal table { best?, n = catch ordinal, personal?, chased? })
	-- (kind, payload) cosmetic: the festival to every client; spec rev 158: comets, rare finds and chases and
	-- the Great Ice view ("greatIceView") only to players who have the event's zone (Logic/EventGate)
	"WorldFx",
	"TradeSync", -- (kind, payload) TRD-01: invite, inviteGone, sent, declined, session, closed, done (Systems/Trade)
	-- (blockId: string <= 64 bytes, "" clears) SKL-01-AC5: the Keen nose target, fired to its owner only
	-- on change (Systems/Bonuses); was the player attribute `Sense`, which replicated to every client
	"KeenNose",
	-- C->S
	"TraceBegin", -- (blockId: string, face: int 1..4) rev 69: the trace face the player stands before
	-- rev 69: reliable (ordered, never lost) so the server replays exactly what the client melted
	"TraceUpdate", -- (blockId: string, seq: int rising, layer: int, contact: number, samples: {u, v, dt, ...}? <= 24 samples, progress: number 0..1)
	"TraceEnd", -- (blockId: string)
	"PetAction", -- (action: "lock" | "evolve" | "release", petId: string | {string}, value: any)
	"PetFollow", -- (uid: string, on: boolean, replace: string?) rev 60, R40: Follow (true) or Store (false); rev 126: swap out `replace`
	"PetRename", -- (petId: string, name: string; "" clears) rev 50: the server filters it (Systems/PetNames)
	-- (action: "save" | "apply", kind: "follow" | "base", index: int 1..3) spec rev 133 pet builds: Save
	-- copies the server's followers / pets on show, Apply puts the build in place (Systems/Loadouts, 2/s burst 4)
	"PetLoadout",
	"ExhibitAction", -- (action: "place" | "remove" | "auto" | "collect" | "buySlot", petId: string?, slot: number?; buySlot: slot = the slot level bought)
	"BuyUpgrade", -- (kind: "heater" | "beam" | "boots" | "net" | "slot" | "bestiary", level: number?) UPG-01, ALB-01
	"ZoneAction", -- (action: "unlock", target: string); no travel (rev 12)
	-- TRD-01 trading (Systems/Trade; Guard specs and rate limits there, rules in Logic/TradeLogic)
	"StaffCommand", -- staff panel requests and private replies
	"TradeInvite", -- (userId: number) the Trade prompt on a player within 10 studs (server: <= 12)
	"TradeRespond", -- (inviteId: string, accept: boolean)
	"TradeSetOffer", -- (uids: { string } <= 6) the whole offer each time
	"TradeReady", -- (on: boolean)
	"TradeConfirm", -- ()
	"TradeCancel", -- ()
	"VoucherAction", -- use, type, seen? No origin or quantity.
	"ShopAction", -- (action: "buy", key: Products key) SHP-01: the server checks, then prompts; ("vipDaily") SHP-03 claim (rev 128: the Thaw Charge actions are gone)
	"SettingSet", -- (key: string, value: number | boolean)
	"TitleEquip", -- (id: string <= 40, "" clears) TTL-01: must be an owned title (rate 2/s, burst 4)
	-- (kind: string <= 8, id: string <= 32, on: boolean?) STY-01: wear an owned beam look ("" the heater's
	-- own) or show / hide an owned pen decor item (rate 2/s, burst 4; Systems/Style)
	"StyleEquip",
	-- Pet meta (rev 55/60, R37; HDL-01, Systems/Bonuses)
	"HuddleFollow", -- (huddleId: string <= 40) Follow them: one pet of every member species follows (1/s, burst 2)
	-- (huddleId: string <= 40) spec rev 129, Put on base: one pet of every member species of a base huddle
	-- goes on show (1/s, burst 2; Systems/Bonuses.base)
	"HuddleBase",
	-- OVH-02 (R43, spec rev 106/109; replaces ZON-06's Overdrive()): (power: int 1..3 = low, normal,
	-- overdrive) saves the tool's power mode, any time; a locked mode is refused "power" (Systems/Power,
	-- <= 4/s burst 6). The trace reports carry their own mode as well (OVH-01).
	"PowerSet",
	"PanelState", -- (open: boolean) holds the catch ring, and prevents a wild runner stun
}

Net.UNRELIABLE = {
	-- S->C AUD-01 other players' beams at <= 10 Hz (Systems/BeamRelay): one flat array of at most 4 beams
	-- (userId, blockId or "" off, u, v, hot 1/0) each (Logic/BeamSyncLogic)
	"BeamSync",
	"BlockProgress", -- S->C (blockId, fraction 0..1) for spectators
}

Net.FUNCTIONS = {
	"GetProfile", -- C->S () -> initial snapshot (state + pets); server never invokes clients
	"GetBestiary", -- C->S () -> the Bestiary view (ALB-01; research is BuyUpgrade "bestiary")
}

local FOLDER_NAME = "Remotes"

local function folder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local f = Instance.new("Folder")
		f.Name = FOLDER_NAME
		f.Parent = ReplicatedStorage
		return f
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

-- Server: create all remotes once (idempotent).
function Net.setup()
	assert(RunService:IsServer(), "Net.setup is server-only")
	local f = folder()
	local function make(name: string, className: string)
		if not f:FindFirstChild(name) then
			local remote = Instance.new(className)
			remote.Name = name
			remote.Parent = f
		end
	end
	for _, name in Net.EVENTS do
		make(name, "RemoteEvent")
	end
	for _, name in Net.UNRELIABLE do
		make(name, "UnreliableRemoteEvent")
	end
	for _, name in Net.FUNCTIONS do
		make(name, "RemoteFunction")
	end
end

local cache: { [string]: Instance } = {}

local function find(name: string, className: string): Instance
	local cached = cache[name]
	if cached then
		return cached
	end
	local f = folder()
	local remote = if RunService:IsServer() then f:FindFirstChild(name) else f:WaitForChild(name, 30)
	assert(remote and remote.ClassName == className, `unknown {className} {name}`)
	cache[name] = remote
	return remote
end

function Net.event(name: string): RemoteEvent
	return find(name, "RemoteEvent") :: RemoteEvent
end

function Net.unreliable(name: string): UnreliableRemoteEvent
	return find(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

function Net.func(name: string): RemoteFunction
	return find(name, "RemoteFunction") :: RemoteFunction
end

return Net
