--!strict
-- Ice blocks (GAME_SPEC §4 Ice, R1–R6). The server owns every block: its pet (rolled when the
-- block spawns), its seam layout (deterministic from a seed), the reservation, its trace face and the
-- melt (rev 69: the server replays the beam samples a player reports, Logic/TraceLogic).
-- A block replicates as one anchored hitbox part tagged "IceBlock" with attributes; clients build
-- the ice, the pet inside and the cracks locally from those attributes. Each zone keeps 30 slot
-- blocks: a refilled slot rolls its class (per-spawn weights and caps) and its pet, then takes a
-- random valid place in the class's depth band (spec rev 20, Logic/IceSpawnLogic); no fixed spawn
-- points. No starter blocks at the pens (spec rev 19).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local IceSpawnLogic = require(ReplicatedStorage.Shared.Logic.IceSpawnLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local IceClasses = require(ReplicatedStorage.Shared.Config.IceClasses)
local TraceLogic = require(ReplicatedStorage.Shared.Logic.TraceLogic)
local ThawAssist = require(ReplicatedStorage.Shared.Logic.ThawAssist)
local FocusFrame = require(ReplicatedStorage.Shared.Logic.FocusFrame)
local Trace = require(ReplicatedStorage.Shared.Config.Trace)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local Validate = require(script.Parent.Parent.Net.Validate)
local Guard = require(script.Parent.Parent.Net.Guard)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the thaw remotes' contracts
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local Rewards = require(script.Parent.Rewards)
local Movement = require(script.Parent.Movement)
local Heat = require(script.Parent.Heat)
local Analytics = require(script.Parent.Parent.Analytics)
local BeamRelay = require(script.Parent.BeamRelay) -- AUD-01: other players see and hear this beam
local CoThawLogic = require(ReplicatedStorage.Shared.Logic.CoThawLogic)
local CometLogic = require(ReplicatedStorage.Shared.Logic.CometLogic)
-- SCAR-06 (R47): a shared event block is Core Ice or the Great Ice (EventIceLogic.isEventKind)
local EventIceLogic = require(ReplicatedStorage.Shared.Logic.EventIceLogic)
local EventPace = require(ReplicatedStorage.Shared.Logic.EventPace)
-- Spawns agent (2026-12-05): WTH-02 weather effects, RAR-01 rare rest and the shared roll, the speed
-- snapshot (Sync provider)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Weather = require(script.Parent.Weather)
local Effects = require(script.Parent.Parent.Data.CompanionEffects)
local RareRest = require(script.Parent.RareRest)
local Sync = require(script.Parent.Sync)
local SlickLogic = require(ReplicatedStorage.Shared.Logic.SlickLogic)
local Vents = require(script.Parent.Vents) -- ZON-06: warm vents (speed flag, `Warm` at placement)
local Power = require(script.Parent.Power) -- OVH-02: power modes (beam time per mode, ThawModes)
-- OVH-01 / OVH-04 / OVH-05 (rev 106, rev 114): the meter's tool, cooldowns, notices
local Overheat = require(script.Parent.Overheat)
local OverheatLogic = require(ReplicatedStorage.Shared.Logic.OverheatLogic)
local PowerLogic = require(ReplicatedStorage.Shared.Logic.PowerLogic)
-- ICE-06 (R5, rev 138): the reservation's rules (refusal, clocks, release verdict)
local ReserveLogic = require(ReplicatedStorage.Shared.Logic.ReserveLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout) -- SCAR-05: the Heartwood's field

local Ice = {}

-- a zone slot refills this long after its block was removed (the Core class waits longer)
Ice.RESPAWN = 6
Ice.CORE_RESPAWN = 60
-- R5: seconds without progress or a focus report before a reservation ends (ReserveLogic.TIMEOUT; this
-- literal and HOLD_MAX are read by tools/sim/trace_sim.luau). ICE-06 (rev 138): leaving, death, a
-- respawn or leaving the block's zone end it at the next 1 s sweep (Ice.sweep).
Ice.RESERVE_TIMEOUT = 8
-- 2026-12-04 owner: Thaw focus does not close by itself. Every report from the player in focus (the
-- client sends an empty one every 2 s while idle) renews the reservation, for up to HOLD_MAX seconds
-- without progress, so a block cannot be held forever by someone who never heats it.
Ice.HOLD_MAX = 120
-- Thaw reach from the block's surface (IceLogic.REACH / REACH_KEEP, owner 2026-12-04), plus
-- IceLogic.REACH_SLACK for latency: begin within 10 studs, keep tracing within 18.
Ice.CRACK_LINGER = 2.5

-- One participant's trace of a block (R4: face, thaw, melt, bank, report number, focus entry). The
-- reserver's cursor is the block itself (its fields below); a co-thaw helper or a Core Ice tracer has its
-- own (rev 93, R31, R12).
export type Cursor = {
	face: number,
	thaw: IceLogic.Thaw?,
	melt: TraceLogic.State?,
	bank: number,
	reportAt: number,
	seq: number,
	entry: number?,
	-- the participant's character when they joined (a helper's or Core Ice tracer's respawn drops them,
	-- as it releases a holder; review 2026-12-08 low 4). nil on the reserver's cursor (the block's `body`).
	body: Model?,
	-- spec rev 160b: when the server last saw the participant's character move since its last TraceBegin
	-- (nil: not yet), and whether it has seen it standing before the face since (FocusFrame.updateLag)
	movedAt: number?,
	settled: boolean?,
}

export type Block = {
	id: string,
	biome: string,
	kind: string, -- "biome" (a zone slot) | "refrozen" | "core" | "great" (SCAR-06) | "comet" | "qa" (rev 151: no "ember")
	cls: string, -- block class (Config/IceClasses)
	heat: number, -- heat needed to thaw it (R18)
	roll: IceLogic.Roll,
	seed: number,
	-- rev 69: the layout, every layer's seams in face units (what every client draws on its trace face)
	layout: { { IceLogic.Seam } },
	-- the current reservation's trace face (FocusFrame.face k, 0: none), its thaw (ThawAssist, width,
	-- seconds per spot; Ice.thawFor) and melt (TraceLogic.State); reset with the reservation
	face: number,
	thaw: IceLogic.Thaw?,
	melt: TraceLogic.State?,
	bank: number, -- seconds of contact the server holds for the reserver (Trace.BANK_MAX)
	reportAt: number, -- when the bank last filled
	seq: number, -- the last TraceUpdate sequence number taken (traceSync tells the client)
	-- the entry number of the TraceBegin taken last (echoed on every traceSync; Codex audit 2026-12-05c
	-- #4: the client ignores a sync from an earlier visit); nil from a client that sends none
	entry: number?,
	-- spec rev 160b: the reserver's lag state for the update face check (Cursor.movedAt, Cursor.settled)
	movedAt: number?,
	settled: boolean?,
	-- line of sight per player (audit A4: keyed by player and character, reset with the reservation)
	sight: { [Player]: { at: number, ok: boolean, char: Model? } },
	-- spec rev 125: the reason the holder's crack was last refused (told once per reservation)
	refused: string?,
	owner: Player?,
	reservedBy: Player?,
	-- ICE-06 (rev 138): the holder's character when the reservation was taken (a respawn releases it)
	body: Model?,
	lastProgress: number, -- the reservation's timeout clock (progress, or a hold within HOLD_MAX)
	heatAt: number, -- last melt (or when the reservation began)
	part: BasePart,
	spawnKey: string,
	cracked: boolean,
	cometClaimName: string?, -- server-only snapshot after release succeeds, until the claim announcement
	prize: Rewards.Prize?, -- a re-frozen block keeps its prize (R20)
	thawFactor: number, -- thaw speed factor (re-frozen blocks thaw twice as fast, R19)
	expires: number?, -- os.clock() deadline for refrozen or actively melting event ice
	eventPace: EventPace.State?,
	idleUntil: number?,
	cometLandedAt: number?, -- measured at impact. An active reservation can outlast the fade.
	-- Co-thaw and Core Ice (R31, R12; spec rev 93; ZON-07, COR-01): every participant besides the
	-- reserver (a co-thaw block's helpers, at most CoThawLogic.MAX_HELPERS; everyone tracing a Core Ice
	-- block, which has no reserver), each with its own cursor on the shared melt, and the share (line
	-- locks, who did what; Logic/CoThawLogic). A co-thaw block drops both with its reservation (R5, R31:
	-- the progress resets for everyone).
	coThaw: boolean, -- the block takes helpers (CoThawLogic.eligible)
	helpers: { [Player]: Cursor },
	share: CoThawLogic.Share?,
	shell: boolean, -- ZON-05 (R29): a shell block (attribute Shell; IceLogic.stages)
}

-- A block field: a zone's (keyed by its id) or, SCAR-05, a part of one (the Heartwood's, keyed by
-- HeartwoodLayout.PART), whose blocks belong to the zone `biome` (its heat, tables, rests and unlock) and
-- whose slots are keyed `{key}#{n}`. `slots`: a fixed slot count (none: PER_ZONE plus crowd slots);
-- `area`: the part named in the roll's context (R25 area).
type Zone = { field: IceSpawnLogic.Field, params: OverlapParams, biome: string, slots: number?, area: string? }

local blocks: { [string]: Block } = {}
local occupied: { [string]: boolean } = {} -- spawnKey -> taken
local respawnAt: { [string]: number } = {} -- spawnKey -> os.clock() when the slot may refill
-- zone id -> its rolls still waiting for a place (IceSpawnLogic.refill)
local refills: { [string]: IceSpawnLogic.Refill } = {}
local zones: { [string]: Zone } = {}
local zoneOrder: { string } = {} -- the fields' keys in refill order (the chain, then the Heartwood)
local serverRng = Random.new()
-- Spark grades draw from their own stream (R26): one integer per prize, nothing else enters it
local sparkRng = Random.new()
-- ZON-05 shell flags draw from their own stream too, so placement draws stay as they were
local shellRng = Random.new()
local folder: Folder
local crackedHooks: { (Player, Block, any, boolean) -> () } = {}
local firstTrace: { [Player]: boolean } = {}
-- rev 93 (R31, R12): after a shared block cracks (its share is on it; the holder is nil for Core Ice),
-- and when a player joins a block as a helper or Core Ice tracer (Systems/CoThaw, Systems/CoreIce)
local shareCrackedHooks: { (Block, Player?) -> () } = {}
local joinedHooks: { (Player, Block) -> () } = {}
-- COR-02 (R12 rev 147): after a report melted something on a shared block (its share and every melt
-- already updated), so event hooks can start the clock and record bursts
local shareProgressHooks: { (Block) -> () } = {}
-- Systems/Trade (Codex audit 2026-12-05 N2): the refusal reason while a player is in a trade, or nil.
local tradeCheck: ((Player) -> string?)? = nil
function Ice.setTradeCheck(fn: (Player) -> string?)
	tradeCheck = fn
end

function Ice.onCracked(callback: (Player, Block, any, boolean) -> ())
	table.insert(crackedHooks, callback)
end

-- rev 93: a block with a share (co-thaw helpers, Core Ice) cracked; `holder` is its reserver (nil for
-- Core Ice). The share (who did what) is still on the block.
function Ice.onShareCracked(callback: (Block, Player?) -> ())
	table.insert(shareCrackedHooks, callback)
end

-- rev 93: a player joined a block as a helper or a Core Ice tracer (not on a re-entry).
function Ice.onJoined(callback: (Player, Block) -> ())
	table.insert(joinedHooks, callback)
end

-- COR-02 (R12 rev 147): a report melted something on a block with a share (Core Ice, co-thaw). Runs
-- inside the TraceUpdate handler, protected: keep it short (no yields).
function Ice.onShareProgress(callback: (Block) -> ())
	table.insert(shareProgressHooks, callback)
end

-- EXP-01 Living Field (Systems/Experiments): a player took a new reservation. Runs in onBegin after the
-- attempt's tool and mode are set (startAttempt) and before its first traceSync, so a hook's change to
-- the melt `state` reaches the client in that sync. Protected; must not yield. Returns the removal. The
-- pillars register only while the flag is on (Experiments.whileOn): with it off the list is empty.
local attemptHooks: { (Player, Block, TraceLogic.State) -> () } = {}
function Ice.onAttempt(callback: (Player, Block, TraceLogic.State) -> ()): () -> ()
	table.insert(attemptHooks, callback)
	return function()
		local i = table.find(attemptHooks, callback)
		if i then
			table.remove(attemptHooks, i)
		end
	end
end

function Ice.get(id: string): Block?
	return blocks[id]
end

function Ice.all(): { [string]: Block }
	return blocks
end

-- Whether `player` is in Thaw focus on the server: they hold a block's reservation, or trace one as a
-- co-thaw helper or a Core Ice tracer (a cursor in `block.helpers`, rev 93). Systems/Trade refuses a
-- trade to a player in focus (audit L5); a helper counts like the reserver (integration decision
-- 2026-12-05, design/DECISIONS.md).
function Ice.inFocus(player: Player): boolean
	for _, block in blocks do
		if block.reservedBy == player or block.helpers[player] ~= nil then
			return true
		end
	end
	return false
end

-- TraceUpdate refusals per player and reason this session (rev 66; Studio QA `traceState`, TRC-01-AC5).
-- Reasons are a fixed set of strings, and PlayerRemoving drops the entry.
local traceRejects: { [Player]: { [string]: number } } = {}

-- Spec rev 160b: players with a TraceUpdate refused before the handler took it (Ice.UNTAKEN: the rate
-- limit, a handler error, bad arguments). Their client melted that report's samples, which the server
-- never replayed, so the next report the server takes sends its melt back (traceSync with that report's
-- seq: the client drops the refused report's melt, as after a `face` refusal). PlayerRemoving drops it.
local owedSync: { [Player]: boolean } = {}
Ice.UNTAKEN = { rate = true, error = true, args = true } :: { [string]: boolean }

function Ice.traceRejects(player: Player): { [string]: number }
	return table.clone(traceRejects[player] or {})
end

-- Whether the player's next taken report owes a re-sync (owedSync; tests/SecurityFuzz.spec reads it).
function Ice.owesSync(player: Player): boolean
	return owedSync[player] == true
end

local function newId(): string
	return string.sub(HttpService:GenerateGUID(false), 1, 13)
end

-- Longest block id a client may send (trace begin/update/end). Shared blocks use newId() (13);
-- personal blocks are "<kind><UserId>#<newId>" (refrozen, QA kinds): at most 8 + 20 + 1 + 13 = 42.
-- The old cap of 20 refused every personal block, so a re-frozen pet could never be thawed (Codex
-- audit 2026-12-04, High).
Ice.MAX_BLOCK_ID = Contracts.BLOCK_ID_MAX -- 48
function Ice.personalId(kind: string, userId: number): string
	return `{kind}{userId}#{newId()}`
end

local function setReservation(block: Block, player: Player?)
	if block.reservedBy ~= player then
		table.clear(block.sight)
		block.refused = nil -- rev 125: a new holder hears a refused crack again
		block.body = if player then player.Character else nil
	end
	block.reservedBy = player
	-- ICE-06: the name first, so a client reacting to ReservedBy already has the name for the ring
	block.part:SetAttribute("ReservedName", if player then player.DisplayName else "")
	block.part:SetAttribute("ReservedBy", if player then player.UserId else 0)
end

-- ICE-06 (rev 138): reservations released this session by reason (ReserveLogic.verdict reasons, plus
-- "moved" for a server correction); QA `traceState` reads them.
local releaseCounts: { [string]: number } = {}

function Ice.releases(): { [string]: number }
	return table.clone(releaseCounts)
end

-- The helpers on the block as attributes (rev 93, R31: their names on the reservation ring; their ids
-- let a helper's client know it is in): `HelperIds` ",id,id," and `HelperNames` "Ann, Bo".
local function publishHelpers(block: Block)
	local list: { Player } = {}
	for p in block.helpers do
		table.insert(list, p)
	end
	table.sort(list, function(a: Player, b: Player): boolean
		return a.UserId < b.UserId
	end)
	local ids, names = {}, {}
	for _, p in list do
		table.insert(ids, tostring(p.UserId))
		table.insert(names, p.DisplayName)
	end
	block.part:SetAttribute("HelperIds", if #ids > 0 then `,{table.concat(ids, ",")},` else "")
	block.part:SetAttribute("HelperNames", table.concat(names, ", "))
end

-- Integration (ZON-09 x ZON-07): relights a rite block's lines after its helper count changed; defined
-- below sendSync.
local relightRite: (block: Block, skip: Player?) -> ()

-- A helper or Core Ice tracer leaves the block: its cursor goes; what it did stays in the share (the
-- R31 reward and the R12 contributor rule read it at the crack).
local function dropHelper(block: Block, player: Player)
	if block.helpers[player] == nil then
		return
	end
	block.helpers[player] = nil
	block.sight[player] = nil
	local share = block.share
	if share then
		CoThawLogic.detach(share, player)
		local pace = block.eventPace
		if pace then
			pace.credit[player] = nil
			local own = share.work[player]
			pace.baseline[player] = if own then own.length else 0
		end
	end
	publishHelpers(block)
	relightRite(block)
end
Ice.dropHelper = dropHelper

-- Drops the reservation's face, thaw and melt (R5: a released reservation loses its progress).
local function resetProgress(block: Block)
	-- rev 93 (R31): a co-thaw block's helpers and their progress go with it
	if not EventIceLogic.isEventKind(block.kind) and (next(block.helpers) ~= nil or block.share ~= nil) then
		table.clear(block.helpers)
		block.share = nil
		publishHelpers(block)
	end
	block.face = 0
	block.thaw = nil
	block.melt = nil
	block.bank = 0
	block.seq = 0
	block.part:SetAttribute("Progress", 0)
	block.part:SetAttribute("TraceFace", 0)
	block.part:SetAttribute("Layer", 0)
end

-- ICE-06 (R5): ends the block's reservation for `why` (counted for QA) and resets its progress.
local function release(block: Block, why: string)
	setReservation(block, nil)
	resetProgress(block)
	releaseCounts[why] = (releaseCounts[why] or 0) + 1
end

local function totalProgress(block: Block): number
	local m = block.melt
	return if m then TraceLogic.progress(m) else 0
end

-- Creates a block at a CFrame (centre of its bottom face) with a given roll. Every block passes here,
-- so this is the last guard of the minimum block class (rev 38, owner 2026-12-04: "a small block can't
-- hold a huge pet"): a roll whose class is below its species' minimum is raised to it (the zone roll,
-- QA and re-frozen blocks already ask for a class that fits; any later source such as Comets or Core
-- Ice events is held to it here too).
function Ice.spawnBlock(
	biomeId: string,
	kind: string,
	roll: IceLogic.Roll,
	cframe: CFrame,
	spawnKey: string,
	owner: Player?
): Block
	local id = newId()
	local seed = serverRng:NextInteger(1, 2 ^ 30)
	local cls = IceLogic.fitClass(roll.cls, roll.sp)
	if roll.cls ~= cls then
		if roll.cls ~= nil then
			warn(`[ice] {kind} block of {roll.sp} asked for class {roll.cls}; raised to {cls}`)
		end
		roll = table.clone(roll)
		roll.cls = cls
	end
	-- Spark (R26): a roll without a grade gets its one free draw here, with the species, size and
	-- variant already fixed (zone slots, Core Ice, QA). A roll that has one keeps it: a
	-- re-frozen block carries its prize's roll (R20), so no path rerolls a grade.
	if not SparkLogic.isGrade(roll.sk) then
		roll = table.clone(roll)
		roll.sk = SparkLogic.roll(sparkRng)
	end
	-- ZON-05 (R29): a zone slot's shell flag is drawn once with its class and kept by the prize; other
	-- kinds keep the roll's (QA may ask for one; a re-frozen block's roll has none, spawnRefrozen)
	if kind == "biome" and roll.sh == nil then
		roll = table.clone(roll)
		roll.sh = IceLogic.rollShell(biomeId, cls, shellRng)
	end
	local shell = roll.sh == true
	local heat = IceLogic.requiredHeat(biomeId, cls)
	local size = IceLogic.blockFor(biomeId, roll)
	local part = Instance.new("Part")
	part.Name = "Ice_" .. id
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe * CFrame.new(0, size.Y / 2, 0)
	part.Transparency = 1
	-- The hitbox is solid now that every client draws the ice around it (IceController, ICE-01).
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = false
	part:SetAttribute("BlockId", id)
	part:SetAttribute("Biome", biomeId)
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Class", cls)
	part:SetAttribute("Heat", heat)
	part:SetAttribute("Species", roll.sp)
	part:SetAttribute("Rarity", roll.rarity)
	part:SetAttribute("Size", roll.sz)
	part:SetAttribute("Variant", roll.va)
	-- display only (R2, R26): the server reads block.roll. Config/SparkDisplay.SHOW_ON_BLOCK (the
	-- recommended default, not yet confirmed by the owner) decides whether it replicates at all.
	if SparkDisplay.SHOW_ON_BLOCK then
		part:SetAttribute("Spark", roll.sk)
	end
	part:SetAttribute("Seed", seed)
	part:SetAttribute("OwnerId", if owner then owner.UserId else 0)
	part:SetAttribute("ReservedBy", 0)
	part:SetAttribute("ReservedName", "")
	part:SetAttribute("Progress", 0)
	part:SetAttribute("Cracked", false)
	part:SetAttribute("ThawFactor", 1)
	part:SetAttribute("TraceFace", 0)
	part:SetAttribute("Layer", 0)
	if shell then
		part:SetAttribute("Shell", true) -- ZON-05: the chip and the client's staged layout read it
	end
	Vents.placed(id, biomeId, part) -- ZON-06 (R30): `Warm` near a vent of its zone, decided once here
	local layout = IceLogic.layout(roll.rarity, seed, cls, biomeId)
	local block: Block = {
		id = id,
		biome = biomeId,
		kind = kind,
		cls = cls,
		heat = heat,
		roll = roll,
		seed = seed,
		layout = layout,
		face = 0,
		thaw = nil,
		melt = nil,
		bank = 0,
		reportAt = 0,
		seq = 0,
		sight = {},
		owner = owner,
		reservedBy = nil,
		body = nil,
		lastProgress = 0,
		heatAt = 0,
		part = part,
		spawnKey = spawnKey,
		cracked = false,
		prize = nil,
		thawFactor = 1,
		expires = nil,
		coThaw = CoThawLogic.eligible(biomeId, cls, kind == "biome" and owner == nil),
		helpers = {},
		share = nil,
		shell = shell,
	}
	part:SetAttribute("CoThaw", block.coThaw)
	part:SetAttribute("HelperIds", "")
	part:SetAttribute("HelperNames", "")
	blocks[id] = block
	occupied[spawnKey] = true
	CollectionService:AddTag(part, "IceBlock")
	part.Parent = folder
	return block
end

local function slotKey(key: string, index: number): string
	return `{key}#{index}`
end

-- The field a slot block belongs to (its slot key's prefix: a zone id or, SCAR-05, the Heartwood's part).
local function fieldOf(block: Block): string
	return string.match(block.spawnKey, "^([^#]+)#") or block.biome
end

-- A field's slot blocks per class, on view or rolled and waiting for a place (the per-zone caps
-- count both, IceSpawnLogic.classWeights; SCAR-05: the Heartwood's field counts its own).
local function classCounts(key: string): { [string]: number }
	local counts: { [string]: number } = {}
	for _, block in blocks do
		if block.kind == "biome" and fieldOf(block) == key and not block.cracked then
			counts[block.cls] = (counts[block.cls] or 0) + 1
		end
	end
	local refill = refills[key]
	if refill then
		for _, roll in IceSpawnLogic.waiting(refill) do
			local cls = roll.cls or "small"
			counts[cls] = (counts[cls] or 0) + 1
		end
	end
	return counts
end

-- Every block standing in a zone (any kind), for the class gap.
-- Rev 110 (SOC-02): the place of a falling comet, held from the fall's start until its block spawns at
-- the impact (Ice.holdComet / Ice.spawnComet), so no refill takes it meanwhile.
local cometHold: { biome: string, pos: Vector3, cls: string }? = nil

local function othersIn(biomeId: string): { IceSpawnLogic.Other }
	local out: { IceSpawnLogic.Other } = {}
	for _, block in blocks do
		if block.biome == biomeId and not block.cracked then
			table.insert(out, { pos = block.part.Position, gap = IceSpawnLogic.band(block.cls).gap })
		end
	end
	local hold = cometHold
	if hold and hold.biome == biomeId then
		table.insert(out, { pos = hold.pos, gap = IceSpawnLogic.band(hold.cls).gap })
	end
	return out
end

local function characterSpots(): { Vector3 }
	local out: { Vector3 } = {}
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(out, root.Position)
		end
	end
	return out
end

-- Crowd slots (spec rev 112, R1; 16 players per server): a zone with more than
-- IceSpawnLogic.CROWD_FROM characters in it keeps one more slot per character above that, at most
-- CROWD_EXTRA more. The characters are counted per zone at most once a second. When the crowd thins,
-- an extra slot's block stays until it cracks and the slot is not refilled.
local crowd: { [string]: number } = {}
local crowdAt = -math.huge
local function slotsIn(biomeId: string): number
	local now = os.clock()
	if now - crowdAt >= 1 then
		crowdAt = now
		table.clear(crowd)
		for _, pos in characterSpots() do
			local area = Movement.areaAt(pos)
			if area then
				crowd[area] = (crowd[area] or 0) + 1
			end
		end
	end
	return IceSpawnLogic.slotsFor(crowd[biomeId] or 0)
end

-- Fills every free slot of a zone whose respawn time has passed (R1, R20, rev 20): the slot rolls
-- its class (per-spawn weights, per-zone caps) and its pet once, then looks for a valid place over
-- the whole zone depth, the candidate with the most room from the other blocks first (rev 28,
-- IceSpawnLogic.find; the engine query rejects props and walls). A roll that finds no place tries
-- again next second; after PENDING_TRIES failed seconds its slot hands it back and rolls again, so a
-- class that cannot fit (e.g. a Large band crowded by players) never keeps its slot empty and its cap
-- taken forever (Codex review 2026-12-04), and the handed-back roll goes first into the next free slot
-- it fits, so hard-to-place classes keep their share of the spawns (Codex audit 2026-12-04, 2.6;
-- IceSpawnLogic.refill).
-- `budget`: at most this many slots are tried in this call (Codex audit A10: the refill loop spreads
-- its work over frames, Ice.REFILL_BUDGET per frame); returns how many it tried. `first`: the zone's
-- first fill at server start (RAR-01, R35: no Legendary-or-rarer block in it).
-- SCAR-05: `key` is a field's key (a zone id, or the Heartwood's part with its fixed slot count).
local function fillBiome(key: string, budget: number?, first: boolean?): number
	local zone = zones[key]
	if not zone then
		return 0
	end
	local biomeId = zone.biome
	local now = os.clock()
	local cap = budget or math.huge
	local free: { number } = {}
	for i = 1, zone.slots or slotsIn(biomeId) do -- PER_ZONE, more in a crowded zone (rev 112)
		local slot = slotKey(key, i)
		if #free < cap and not occupied[slot] and (respawnAt[slot] or 0) <= now then
			table.insert(free, i)
		end
	end
	if #free == 0 then
		return 0
	end
	local refill = refills[key] or IceSpawnLogic.newRefill()
	refills[key] = refill
	local others: { IceSpawnLogic.Other }? = nil
	local players: { Vector3 }? = nil
	local function blocked(boxCf: CFrame, boxSize: Vector3): boolean
		return #Workspace:GetPartBoundsInBox(boxCf, boxSize, zone.params) > 0
	end
	local function draw(): IceLogic.Roll
		local cls = IceSpawnLogic.pickClass(biomeId, classCounts(key), serverRng)
		-- R25, R33 (ZON-04): night and Aurora Night species only when their conditions hold now; R35
		-- (RAR-01): resting rare tiers weigh 0 and a rare roll starts the zone's rests; R22 (WTH-02): the
		-- weather's variant chance. The roll happens once per block; the prize stays after dawn or a
		-- weather change (R2, R20). Systems/RareRest.roll.
		return RareRest.roll(biomeId, cls, serverRng, first, nil, zone.area)
	end
	local function place(r: IceLogic.Roll, slot: number): boolean
		local classId = if r.cls and IceClasses.byId[r.cls] then r.cls else "small"
		local near = others or othersIn(biomeId)
		others = near
		local spots = players or characterSpots()
		players = spots
		local size = IceLogic.blockFor(biomeId, r)
		local cf = IceSpawnLogic.find(zone.field, classId, size, near, spots, serverRng, blocked)
		if not cf then
			return false
		end
		local block = Ice.spawnBlock(biomeId, "biome", r, cf, slotKey(key, slot), nil)
		table.insert(near, { pos = block.part.Position, gap = IceSpawnLogic.band(block.cls).gap })
		RareRest.spawned(biomeId, block.roll.rarity, block.cls) -- analytics RareSpawn (rare tiers only)
		return true
	end
	IceSpawnLogic.refill(refill, free, draw, place)
	return #free
end

-- Slots the refill loop tries per frame across all zones (Codex audit A10: a burst of due slots, a
-- server start or many cracks at once, no longer runs every placement query in one scheduler turn).
Ice.REFILL_BUDGET = 4

-- WTH-02 (R22): seconds from a zone block's crack until its slot refills: the weather's respawn
-- (Snowfall 4.5 s) or RESPAWN (6 s); the Core class CORE_RESPAWN in every weather.
function Ice.respawnSeconds(cls: string): number
	if cls == "core" then
		return Ice.CORE_RESPAWN
	end
	return Weather.effects().respawnSeconds or Ice.RESPAWN
end

-- Refills every field, at most REFILL_BUDGET slots per frame, yielding a frame between batches.
local function refillAll()
	local left = Ice.REFILL_BUDGET
	for _, key in zoneOrder do
		while true do
			local tried = fillBiome(key, left)
			left -= tried
			if left > 0 then
				break -- this zone had fewer due slots than the budget: next zone
			end
			task.wait()
			left = Ice.REFILL_BUDGET
		end
	end
end

local function removeBlock(block: Block)
	blocks[block.id] = nil
	occupied[block.spawnKey] = nil
	Overheat.dropBlock(block.id) -- R42: no cooldown outlives its block
	block.part:Destroy()
end

Ice.remove = removeBlock

-- Class of a re-frozen block: max(Small, the species' minimum class) (rev 38).
function Ice.refrozenClass(speciesId: string): string
	return IceLogic.fitClass("small", speciesId)
end

-- A pet that got away re-freezes into a personal block on the spot (R19): the smallest class that
-- may hold it (Small, or its minimum class since rev 38: a huge pet re-freezes into a Titan block),
-- same prize, only its owner can thaw it, twice as fast (EconomyData refreeze.thawFactor), for its
-- window; then the prize is discarded (R20). Review 2026-12-08 (medium 2, spec rev 139): the window
-- grows with the block's expected thaw time (EconomyLogic.refreezeSeconds: at least 90 s, a Divine in
-- a Titan block 270 s), so a no-kit owner at the zone's full-speed Heat can finish it (was 90 s for all).
function Ice.spawnRefrozen(player: Player, prize: Rewards.Prize, cframe: CFrame, biomeId: string): Block?
	if player.Parent ~= Players then
		return nil
	end
	local roll = table.clone(prize.roll)
	roll.cls = Ice.refrozenClass(roll.sp)
	roll.sh = false -- R29: a re-frozen block is plain (the prize keeps its own flag)
	local block = Ice.spawnBlock(biomeId, "refrozen", roll, cframe, Ice.personalId("refrozen", player.UserId), player)
	local factor = EconomyLogic.REFREEZE_FACTOR
	local window = EconomyLogic.refreezeSeconds(block.cls, block.roll.rarity, factor)
	block.prize = prize
	block.thawFactor = factor
	block.expires = os.clock() + window
	block.part:SetAttribute("ThawFactor", factor)
	block.part:SetAttribute("Expires", os.time() + window)
	return block
end

-- A re-frozen block whose window ran out is gone for every rule at once (Codex checkpoint 2, finding 4):
-- no begin, no progress, no crack, even before the 1 s sweep removes it and discards its prize.
local function expired(block: Block, now: number?): boolean
	if block.cometLandedAt then
		return CometLogic.fades(block.cometLandedAt, now or os.clock(), block.cracked, block.reservedBy ~= nil)
	end
	local deadline = block.expires or block.idleUntil
	return deadline ~= nil and (now or os.clock()) >= deadline
end
Ice.expired = expired

-- Seconds until a re-frozen block's window ends (0 when it has; nil for a block without one). Systems/
-- Catch sets the owner's countdown (ExpiresAt, server time) from it.
function Ice.timeLeft(block: Block): number?
	local at = block.expires
	return if at then math.max(0, at - os.clock()) else nil
end

-- Spawns a personal block with a fixed roll at the player's base (QA).
function Ice.spawnPersonal(player: Player, roll: IceLogic.Roll, kind: string): Block?
	local baseIndex = Exhibit.baseIndex(player)
	if not baseIndex then
		return nil
	end
	local L = HubLayout.base(baseIndex)
	local cf = L.cframe * CFrame.new(-4, 0, -32) * CFrame.Angles(0, math.pi, 0)
	local sp = PetsConfig.byId[roll.sp]
	return Ice.spawnBlock(
		if sp then sp.biome else Biomes.starter.id,
		kind,
		roll,
		cf,
		Ice.personalId(kind, player.UserId),
		player
	)
end

local function releaseFor(player: Player, why: string?)
	for _, block in blocks do
		-- a cracked block keeps its holder until it goes (the crack, not a release, ends it; as leaveOthers
		-- and PlayerRemoving; review 2026-12-08 low 2)
		if block.reservedBy == player and not block.cracked then
			release(block, why or "released")
		end
		-- rev 93: a helper or Core Ice tracer moved by the server leaves the block too (R5)
		if block.helpers[player] then
			dropHelper(block, player)
		end
	end
end
Ice.releaseFor = releaseFor

-- QA (ICE-05 playtests, QA freshJoin): the player's own blocks go (their prizes are discarded, R20),
-- their reservation is released and the first-trace funnel step can log again, as for a new join.
function Ice.resetForQA(player: Player)
	for _, block in blocks do
		if block.owner == player then
			if block.prize then
				Rewards.discard(block.prize, "qa reset")
			end
			removeBlock(block)
		end
	end
	releaseFor(player)
	firstTrace[player] = nil
end

-- How far (studs) the player's character may really stand from where the server sees it: the server
-- sees a walking character behind its client (measured in Studio 2026-12-09: 0.22-0.25 s, 9 studs at
-- walk 39), so the slack grows with the walk speed (IceLogic.slackFor). The reach and, spec rev 160, the
-- trace face of a TraceBegin both allow it (rev 160b: the face check of a TraceUpdate too, while the
-- server sees the character move: IceLogic.lagFor in beforeFace).
local function walkOf(player: Player): number?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.WalkSpeed else nil
end

local function lagOf(player: Player): number
	return IceLogic.slackFor(walkOf(player))
end

-- `started`: a running thaw (TraceUpdate) keeps going within REACH_KEEP of the block's surface; a
-- new one (TraceBegin) needs REACH. Both with IceLogic.slackFor(walk speed) for the client's position lag.
local function inRange(player: Player, block: Block, started: boolean): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	return IceLogic.inReach(block.part.CFrame, block.part.Size, root.Position, started, lagOf(player))
end

-- 2026-12-04 (Codex review): no heat through walls. Progress needs a clear line from the player's head
-- to the block (its trace face's centre, or its top) past solid world geometry; ice blocks (clear ice,
-- pets inside), characters and non-colliding parts (followers, effects) do not block it. Checked at
-- TraceBegin and then at most every SIGHT_EVERY seconds per player and block; the cache is per player
-- and character and is dropped when the reservation changes (Codex audit A4).
Ice.SIGHT_EVERY = 0.5
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true
sightParams.IgnoreWater = true

local function canSee(player: Player, block: Block, face: number, fresh: boolean?): boolean
	local now = os.clock()
	local character = player.Character
	local cached = block.sight[player]
	if not fresh and cached and cached.char == character and now - cached.at < Ice.SIGHT_EVERY then
		return cached.ok
	end
	local eye = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	local ok = false
	if eye and eye:IsA("BasePart") then
		local exclude: { Instance } = { block.part }
		if folder then
			table.insert(exclude, folder)
		end
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(exclude, other.Character)
			end
		end
		sightParams.FilterDescendantsInstances = exclude
		local cf, size = block.part.CFrame, block.part.Size
		local f = FocusFrame.face(cf, size, if face > 0 then face else 1)
		for _, target in { f.centre + f.n * 0.25, cf.Position + cf.UpVector * math.max(0, size.Y / 2 - 0.25) } do
			local d = target - eye.Position
			if d.Magnitude < 1e-3 or not Workspace:Raycast(eye.Position, d, sightParams) then
				ok = true
				break
			end
		end
	end
	-- a call processed after the player left must not re-create their entry (PlayerRemoving cleared it;
	-- review 2026-12-08 low 3)
	if player.Parent == Players then
		block.sight[player] = { at = now, ok = ok, char = character }
	end
	return ok
end

-- The player's R14 speed factor (passes and boosts, capped at 40; rev 69: Beam Width narrows the lines
-- instead). The state snapshot sends the same number as `speed` (Systems/Sync) without `block`.
-- ZON-06 (R30): the one multiplier hook. The block's warm vent x1.2 is a Config/Modifiers entry in the
-- flags, so StatLogic applies it inside Economy.SPEED_CAP (x40); WTH-02's weather factor multiplies the
-- result, and the product keeps the same cap. OVH-02 (R43): the power mode is not in here; the trace
-- replay applies each report's mode on top (Logic/PowerLogic.meltSpeed / scaleNeed, inside the cap).
function Ice.speedFor(player: Player, block: Block?): number
	local flags = Vents.flags(Perks.get(player) :: any, if block then block.part else nil)
	return math.min(
		Economy.SPEED_CAP,
		EconomyLogic.speedFactor(flags :: any) * Weather.effects().thawSpeed * Effects.get().thaw
	)
end

-- The player's line width multiplier (rev 69: Beam Width, Wide Beam, pet synergies and skills through
-- Config/Modifiers `lineWidth`); the snapshot sends it as `width`.
function Ice.widthFor(player: Player): number
	local profile = PlayerData.get(player)
	if not profile then
		return 1
	end
	return EconomyLogic.lineWidth(profile.beam, Perks.get(player))
end

-- The player's thaw assistance stats (rev 66, Logic/ThawAssist); the P ease and weak ice apply per
-- block in IceLogic.thaw. The snapshot sends the same as `trace`.
function Ice.assistFor(player: Player): ThawAssist.Assist
	return ThawAssist.player(Perks.get(player))
end

-- The heat `block` needs for `player`'s thaw (R18): its own; a Core Ice block waives it (§4 CoreIce,
-- rev 93), so it needs at most the player's Heat (IceLogic.reachHeat) and thaws in its class time.
function Ice.needFor(player: Player, block: Block): number
	if EventIceLogic.isEventKind(block.kind) then
		return IceLogic.reachHeat(block.cls, IceLogic.requiredHeat(Biomes.starter.id, block.cls), Heat.of(player))
	end
	return block.heat
end

-- What a thaw of `block` on trace face `face` is for `player` (R3, R14 rev 69: the layout as traced,
-- the line width and the seconds one spot needs). The client computes the same from the block's
-- attributes and its snapshot (tests/Thaw.spec checks both agree).
function Ice.thawFor(player: Player, block: Block, face: number): IceLogic.Thaw?
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	return IceLogic.thaw({
		rarity = block.roll.rarity,
		seed = block.seed,
		cls = block.cls,
		biome = block.biome,
		need = Ice.needFor(player, block),
		heater = if block.kind == "biome" then profile.heater else nil,
		heat = Heat.of(player),
		speed = Ice.speedFor(player, block),
		width = Ice.widthFor(player),
		factor = block.thawFactor,
		assist = Ice.assistFor(player),
		face = IceLogic.faceSize(block.part.Size, face),
		layout = block.layout,
		shell = block.shell,
	})
end

-- Logs an FTUE funnel step once per profile and, for ICE-05, its time from PlayerAdded (JoinAt)
-- and from the spawn hand-off (HandoffAt): console line + player attribute FtueT_<step> (seconds
-- after hand-off), read by playtests and QA state.
local function ftue(player: Player, step: string)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	if Analytics.funnel(player, step, profile.ftue) then
		local now = Workspace:GetServerTimeNow()
		local join = player:GetAttribute("JoinAt")
		local hand = player:GetAttribute("HandoffAt")
		local fromJoin = if type(join) == "number" then now - join else -1
		local fromHand = if type(hand) == "number" then now - hand else -1
		player:SetAttribute(`FtueT_{step}`, math.floor(fromHand * 10 + 0.5) / 10)
		print(
			string.format(
				"[ftue] %s %s at +%.1f s from join, +%.1f s from handoff",
				player.Name,
				step,
				fromJoin,
				fromHand
			)
		)
	end
end
Ice.ftue = ftue

-- Sleepy pets skip the chase (R6: Core Ice; QA blocks too); every other prize runs.
function Ice.releaseModeFor(block: Block): string
	if EventIceLogic.isEventKind(block.kind) or block.kind == "qa" then
		return "instant"
	end
	return if Rewards.hasMode("catch") then "catch" else "instant"
end

-- Completes a block for a player: ends the block, creates its prize and hands it to a release mode
-- (Systems/Rewards; `instant` unless `mode` names another). Returns false (with a reason) when the
-- collection is full, before anything is consumed. Spec rev 128: no purchase cracks a block (the Thaw
-- Charge path and its `bound` argument are gone).
function Ice.crack(player: Player, block: Block, src: string?, mode: string?): (boolean, string?, Rewards.Prize?)
	-- rev 93 (R12): a Core Ice block cracks only through its shared melt (crackShared), for no one player
	if block.cracked or expired(block) or EventIceLogic.isEventKind(block.kind) then
		return false, "stale", nil
	end
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale", nil
	end
	if not Pets.hasRoom(player) then
		return false, "Collection full", nil
	end
	local modeName = mode or Ice.releaseModeFor(block)
	if not Rewards.hasMode(modeName) then
		return false, "mode", nil
	end
	block.cracked = true
	local reused = block.prize
	local prize = reused
		or Rewards.create(player, block.roll, src or (if block.kind == "comet" then block.kind else "thaw"))
	if reused then
		Rewards.setState(reused, "reserved")
	end
	prize.at = block.part.Position - Vector3.new(0, block.part.Size.Y / 2, 0)
	prize.biome = block.biome
	prize.blockId = block.id
	prize.cls = block.cls -- rev 162b: the runner breaks out for this class's break (Config/Breakout)
	local ok, reason, outcome = Rewards.release(prize, modeName)
	if not ok then
		block.cracked = false
		if not reused then
			Rewards.discard(prize, reason or "release refused")
		end
		return false, reason, nil
	end
	if block.kind == "comet" then
		block.cometClaimName = player.DisplayName
	end
	local record = outcome and outcome.record
	local coins = if outcome and outcome.coins then outcome.coins else 0
	local isNew = outcome ~= nil and outcome.isNew == true
	ftue(player, "TraceCompleted")
	if outcome and outcome.granted then
		ftue(player, "FirstPet")
	end
	setReservation(block, player)
	block.part:SetAttribute("Progress", 1)
	-- Clients drop the ice visual as soon as the block cracks; a hitbox lingering for CRACK_LINGER
	-- would be an invisible wall right where the runner flees from (CAT-02 finding 1), a floor the
	-- runner's ground ray could lift it onto, and a target the pointer could pick over a visible
	-- block behind it (Codex checkpoint 3).
	block.part.CanCollide = false
	block.part.CanQuery = false
	block.part:SetAttribute("Cracked", true)
	block.part:SetAttribute("CrackedBy", player.UserId)
	Overheat.dropBlock(block.id) -- R42: clear cooldowns when the block cracks
	if record then
		Net.event("BlockCracked"):FireClient(player, block.id, record, coins, isNew, Rewards.reveal(outcome))
		-- the rare-find banner (Mythic+ or Spark S+) is sent by Systems/RareFind on every grant (JUI-01)
	end
	if record then
		for _, hook in crackedHooks do
			task.spawn(hook, player, block, record, isNew)
		end
	end
	-- rev 93 (R31): the helpers' rewards (Systems/CoThaw reads the share); they leave the block now
	if block.share then
		for _, hook in shareCrackedHooks do
			task.spawn(hook, block, player)
		end
	end
	if next(block.helpers) ~= nil then
		table.clear(block.helpers)
		publishHelpers(block)
	end
	if block.kind == "biome" then
		-- R20: the slot may roll again (a new class, pet and place) once its block is gone and its
		-- respawn time has passed. WTH-02 (R22): the time counts from the crack, in the weather of the
		-- crack, and a refill runs at that moment (the 1 s refill loop stays the fallback).
		local wait = Ice.respawnSeconds(block.cls)
		respawnAt[block.spawnKey] = os.clock() + wait
		task.delay(math.max(wait, Ice.CRACK_LINGER) + 0.02, function()
			fillBiome(fieldOf(block), Ice.REFILL_BUDGET)
		end)
	end
	task.delay(Ice.CRACK_LINGER, function()
		if blocks[block.id] == block then
			removeBlock(block)
		end
	end)
	return true, nil, prize
end

-- A Core Ice block melted out (R12, rev 93): it cracks for nobody in particular; Systems/CoreIce
-- rewards every contributor from the share. Its hitbox goes after CRACK_LINGER.
local function crackShared(block: Block)
	if block.cracked then
		return
	end
	block.cracked = true
	block.part.CanCollide = false
	block.part.CanQuery = false
	block.part:SetAttribute("Progress", 1)
	block.part:SetAttribute("Cracked", true)
	for _, hook in shareCrackedHooks do
		task.spawn(hook, block, nil)
	end
	table.clear(block.helpers)
	publishHelpers(block)
	task.delay(Ice.CRACK_LINGER, function()
		if blocks[block.id] == block then
			removeBlock(block)
		end
	end)
end

-- Cracks the block once every layer is melted (R6). A refused crack (a full collection)
-- leaves the melt as it is, and every later report from the reserving player, even an idle
-- keep-alive, tries again (Codex audit A6), so freeing room needs no more heating.
-- Rev 93 (R31): a helper's melt cracks a co-thaw block for its reserver (the pet runs from them); a
-- Core Ice block cracks for everyone (crackShared).
local function checkComplete(_player: Player, block: Block)
	local m = block.melt
	if not m or not TraceLogic.complete(m) or block.cracked then
		return
	end
	if EventIceLogic.isEventKind(block.kind) then
		crackShared(block)
		return
	end
	local holder = block.reservedBy
	if not holder then
		return
	end
	local ok, reason = Ice.crack(holder, block)
	if ok then
		-- OVH-01 ThawHeat (the attempt's peak meter) and OVH-02 the Forge achievement (last layer burst in
		-- Overdrive, Power.burst)
		Overheat.cracked(holder, block.id, block.biome, block.cls, m)
	elseif reason and block.refused ~= reason then
		-- spec rev 125: a refused crack (a full collection) is tried again on every report (audit A6) but
		-- told once per reservation: rev 124 toasted the same blocker every 0.5 s while the player waited
		block.refused = reason
		Guard.reject(holder, "TraceUpdate", reason)
	end
end

-- `helping` (rev 93): the player joins as a helper or Core Ice tracer; another player's reservation is
-- checked by the co-thaw rules instead (beginShared).
local function canTrace(player: Player, block: Block, helping: boolean?): (boolean, string?)
	if block.cracked or expired(block) then
		return false, "stale"
	end
	if block.owner and block.owner ~= player then
		return false, "not yours"
	end
	-- audit N2: no trace begins in a trade window (an accept processed first left no reservation to refuse)
	local trading = if tradeCheck then tradeCheck(player) else nil
	if trading then
		return false, trading
	end
	-- R18 (rev 90): the player's Heat, heater x (1 + pet and research bonus); paid boosts never count
	local profile = PlayerData.get(player)
	if not profile or Heat.of(player) < block.heat then
		return false, "heat"
	end
	-- shared zone blocks only in zones the player has unlocked (R21 covers standing in one)
	-- (a Core Ice block stands in the lobby, open to everyone)
	local lobby = EventIceLogic.isEventKind(block.kind)
	if not lobby and block.owner == nil and profile.zones[block.biome] ~= true then
		return false, "locked zone"
	end
	local held = ReserveLogic.refusal(block, player, helping) -- R5: another player's block ("reserved")
	if held then
		return false, held
	end
	if not inRange(player, block, false) then
		return false, "too far"
	end
	return true
end

-- The server's melt for the client (`traceSync`): at a new reservation (so the client traces exactly
-- the server's layers, seconds per spot and contact), after a refused, shortened or drifting report,
-- and on re-entering a block with progress. `seq`: the last report taken; the client restores the
-- melt and replays its reports after it and its unsent samples (BeamController).
-- `cur` (rev 93): a helper's or Core Ice tracer's cursor (default: the reserver's, the block).
local function sendSync(player: Player, block: Block, cur: Cursor?)
	local c: Cursor = cur or block
	local m, thaw = c.melt, c.thaw
	if not m or not thaw then
		return
	end
	-- the whole melt snapshot (layer, every sample's melt, the last point and the contact warm-up with
	-- the contact it holds), so the client goes on exactly as the server (Codex audit 2026-12-04 #4)
	Net.event("Notify"):FireClient(
		player,
		"traceSync",
		TraceLogic.syncPayload(m, {
			blockId = block.id,
			seq = c.seq,
			entry = c.entry,
			face = c.face,
			counts = ThawAssist.counts(thaw.layers),
			complexity = thaw.complexity,
			-- OVH-01: seconds per spot in Normal (the snapshot's `base`; the mode's are derived from it)
			need = m.base,
			thick = thaw.thick,
			-- spec rev 161b (F-g): on a shared block, the lines of this layer another player holds and for
			-- how long ({ k, seconds, ... }; CoThawLogic.heldLines): the client skips and dims them
			held = if block.share then CoThawLogic.heldLines(block.share, player, m.layer, os.clock()) else nil,
		})
	)
end

-- rev 93 (R31, R12): after `from` melted on a shared block, the other participants' clients take the
-- shared melt (the usual traceSync; the client replays its own reports after the cursor's seq), at most
-- every SHARE_PUSH seconds each; between pushes the drift check on their next report catches up.
Ice.SHARE_PUSH = 0.5
local pushedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local function pushShared(block: Block, from: Player, now: number)
	local share = block.share
	if not share then
		return
	end
	for who in share.states do
		if who == from or typeof(who) ~= "Instance" then
			continue
		end
		local p = who :: Player
		local cur: Cursor? = if block.reservedBy == p then block else block.helpers[p]
		if cur and now - (pushedAt[p] or -math.huge) >= Ice.SHARE_PUSH then
			pushedAt[p] = now
			sendSync(p, block, cur)
		end
	end
end

-- OVH-01: the block and melt of the player's attempt (the reservation, or a helper's or Core Ice
-- tracer's cursor), for QA and the engine specs.
function Ice.attemptOf(player: Player?): (Block?, TraceLogic.State?)
	if not player then
		return nil, nil
	end
	for _, block in blocks do
		if block.reservedBy == player and not block.cracked then
			return block, block.melt
		end
		local cur = block.helpers[player]
		if cur then
			return block, cur.melt
		end
	end
	return nil, nil
end

-- OVH-01 QA: sends the player's attempt its melt and meter again (after QA changed the meter).
function Ice.resync(player: Player)
	for _, block in blocks do
		if block.reservedBy == player and not block.cracked then
			sendSync(player, block)
			return
		end
		local cur = block.helpers[player]
		if cur then
			sendSync(player, block, cur)
			return
		end
	end
end

-- OVH-02 (R43): the power mode of a trace remote's `power` (nil: the player's saved mode, an older
-- client), or the refusal ("args" for a malformed value, "power" for a mode the player has not opened).
local function modeOf(player: Player, power: any): (string?, string?)
	if power ~= nil and not Validate.isIntegerInRange(power, 1, PowerLogic.MAX_WIRE) then
		return nil, "args"
	end
	local mode: string = if power == nil then Power.get(player) else (PowerLogic.fromWire(power) or PowerLogic.DEFAULT)
	local ok, why = Power.allowed(player, mode)
	if not ok then
		return nil, why
	end
	return mode, nil
end

-- OVH-01 (R42, R44, R45): a new attempt's tool on `state`, fixed now: the block zone's capacity, the band
-- of the thaw's power ratio (Core Ice: no meter, never brittle), the player's stats and whether the melt
-- is shared; at the R14 speed the thaw was computed at, in power mode `mode`.
local function startAttempt(
	player: Player,
	block: Block,
	state: TraceLogic.State,
	thaw: IceLogic.Thaw,
	shared: boolean,
	mode: string
)
	-- SCAR-06: every shared event block traces with Core Ice's tool (no meter, never brittle; R12)
	local kind = if EventIceLogic.isEventKind(block.kind) then "core" else block.kind
	local tool = Overheat.toolFor(player, block.biome, kind, thaw.ratio, shared)
	-- spec rev 156 (R12, R47): at the reference pace (Core Ice and the Great Ice) the state's speed is the
	-- reference's (1), so every tracer melts alike (EventIceLogic.tracerSpeed); spec rev 157: in Normal,
	-- whatever the chosen mode (no-fail ice, OverheatLogic.modeFor inside TraceLogic.setMode)
	TraceLogic.setTool(state, tool, EventIceLogic.tracerSpeed(block.kind, Ice.speedFor(player, block)))
	TraceLogic.setMode(state, mode)
end

-- OVH-05 (R43): a co-thaw block's melt became shared (its first helper): the reserver's Overdrive layers
-- now need every line; the reserver's client takes it with the next sync.
local function markShared(block: Block)
	local m = block.melt
	local tool = m and m.tool
	if m and tool and not tool.shared then
		tool.shared = true
		TraceLogic.setMode(m, m.mode)
		local holder = block.reservedBy
		if holder then
			sendSync(holder, block)
		end
	end
end

-- SAFE-03 (Detection): `fn(player, reason, excess)` for every counted TraceUpdate refusal or correction
-- (`scaled` carries the beam seconds the report claimed past the bank; 0 otherwise). Systems/Suspicion
-- keeps only the replay corrections (Config/Security REPLAY_REASONS); Guard's refusals are filtered there.
local correctionListeners: { (Player, string, number) -> () } = {}
function Ice.onCorrection(fn: (Player, string, number) -> ())
	table.insert(correctionListeners, fn)
end

-- TraceUpdate refusals and shortened reports per player (QA `traceState`).
local function countReject(player: Player, reason: string, excess: number?)
	if player:IsDescendantOf(Players) then
		local counts = traceRejects[player] or {}
		traceRejects[player] = counts
		counts[reason] = (counts[reason] or 0) + 1
		for _, fn in correctionListeners do
			task.spawn(fn, player, reason, excess or 0)
		end
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Spec rev 160b: whether the server sees the player's character move (horizontal speed of its root at
-- least Trace.FACE_LAG_STILL).
local function movingSeen(root: BasePart?): boolean
	if not root then
		return false
	end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude >= Trace.FACE_LAG_STILL
end

-- A TraceBegin taken for `cur` (a new reservation, a re-entry, a helper's or Core Ice tracer's join):
-- the update face check's lag state starts over (rev 160b).
local function lagStart(player: Player, cur: Cursor, now: number)
	cur.movedAt = if movingSeen(rootOf(player)) then now else nil
	cur.settled = false
end

-- R3 rev 69: the player stays in front of the cursor's face's plane while tracing it (rev 93: a Core
-- Ice tracer's own face; the reservation's for its holder and helpers). Spec rev 160b (Studio batch
-- 2026-12-09 F-a): plus the walk speed's lag while the server sees the character move, falling to 0
-- after it stopped and off once it stood before the face (FocusFrame.updateLag); the rev 160 begin check
-- allowed that lag, the updates did not, so after a running press past a corner they dropped their melt.
local function beforeFace(player: Player, block: Block, cur: Cursor, now: number): boolean
	local root = rootOf(player)
	local k = cur.face
	if not root or k <= 0 then
		return false
	end
	return FocusFrame.updateFaceOk(
		cur,
		FocusFrame.faceOffset(block.part.CFrame, block.part.Size, root.Position, k),
		movingSeen(root),
		now,
		IceLogic.lagFor(walkOf(player)),
		Trace.FACE_BEHIND,
		Trace.FACE_LAG_HOLD
	)
end

-- The reserver's Settings -> Helpers on my blocks (R31; default on).
local function helpersOn(owner: Player?): boolean
	local profile = owner and PlayerData.get(owner)
	return profile ~= nil and profile.settings.helpers ~= false
end

local function helperCount(block: Block): number
	local n = 0
	for _ in block.helpers do
		n += 1
	end
	return n
end

-- Integration (ZON-09 x ZON-07; R34 with R31): a rite block lights one line per working beam and each
-- co-thaw helper is one more (IceLogic.riteLit: the reserver's Twin Beam counts 2). When a helper joins
-- or leaves, every participant's melt lights the same count and their clients take it (traceSync carries
-- `lit`). `skip`: a joining helper whose own sync follows. Not a rite block, or no melt yet: nothing.
relightRite = function(block: Block, skip: Player?)
	local thaw, m = block.thaw, block.melt
	if not thaw or not thaw.rite or not m then
		return
	end
	local holder = block.reservedBy
	local twin = holder ~= nil and Perks.hasAbility(holder, "twinBeam")
	local n = IceLogic.riteLit(twin, helperCount(block))
	TraceLogic.setLit(m, n)
	for _, cur in block.helpers do
		if cur.melt then
			TraceLogic.setLit(cur.melt :: TraceLogic.State, n)
		end
	end
	if holder and holder ~= skip then
		sendSync(holder, block)
	end
	for p, cur in block.helpers do
		if p ~= skip then
			sendSync(p, block, cur)
		end
	end
end
Ice.relightRite = relightRite

-- One block per player (R5): taking or joining `block` drops the player's reservation and helping
-- anywhere else.
local function leaveOthers(player: Player, block: Block)
	for _, other in blocks do
		if other ~= block then
			if other.reservedBy == player and not other.cracked then
				release(other, "switched")
			end
			if other.helpers[player] then
				dropHelper(other, player)
			end
		end
	end
end

-- TraceBegin on a block someone else holds, or on a Core Ice block (rev 93; R31, R12): the player joins
-- as a helper (a co-thaw block: at most CoThawLogic.MAX_HELPERS, the reserver's Helpers setting on) or a
-- Core Ice tracer (any number). The usual reach, heat (R18), zone, sight and trade rules hold; the
-- movement check runs on every report. A helper traces the reserver's face and layers; a Core Ice tracer
-- the face it stands before (the block is square, so every face holds the same samples). Each gets its
-- own cursor: its seconds per spot (its own speed, R4), contact, bank and report numbers.
local function beginShared(player: Player, block: Block, face: any, entry: any, mode: string): (boolean, string?)
	local ok, reason = canTrace(player, block, true)
	if not ok then
		return false, reason
	end
	local core = EventIceLogic.isEventKind(block.kind)
	local cur = block.helpers[player]
	if not core then
		local why = CoThawLogic.joinRefusal({
			eligible = block.coThaw,
			helpersOn = helpersOn(block.reservedBy),
			count = helperCount(block),
			already = cur ~= nil,
		})
		if why then
			return false, why
		end
	end
	local canon, canonThaw = block.melt, block.thaw
	if not canon or not canonThaw then
		return false, if core then "stale" else "reserved"
	end
	local k = if cur then cur.face elseif core then (if type(face) == "number" then face else 1) else block.face
	-- spec rev 125 (owner 2026-12-06: "the camera changes the view"): a Core Ice tracer re-entering from
	-- another side traces the face it stands before (the client's pick, when allowed from where it
	-- stands), not its last cursor's: the server took the old face and the client's adopt switched faces
	-- and reframed after its camera had settled. Every Core face traces the same canon layers, so the
	-- cursor's melt carries over unchanged. A co-thaw helper keeps the reserver's face (block.face).
	if cur and core and type(face) == "number" and face ~= cur.face then
		local root = rootOf(player)
		if
			root
			and FocusFrame.faceAllowed(
				block.part.CFrame,
				block.part.Size,
				root.Position,
				face,
				Trace.FACE_SLACK,
				lagOf(player)
			)
		then
			k = face
		end
	end
	if not cur then
		local root = rootOf(player)
		if
			not root
			or not FocusFrame.faceAllowed(
				block.part.CFrame,
				block.part.Size,
				root.Position,
				k,
				Trace.FACE_SLACK,
				lagOf(player)
			)
		then
			return false, "face"
		end
	end
	if not canSee(player, block, k, true) then
		return false, "sight"
	end
	leaveOthers(player, block)
	if cur then
		-- re-entering: the client starts from the server's melt (as a reserver's re-entry)
		cur.face = k
		cur.entry = entry
		lagStart(player, cur, os.clock())
		if cur.melt then
			TraceLogic.setMode(cur.melt :: TraceLogic.State, mode)
		end
		sendSync(player, block, cur)
		return true
	end
	local own = Ice.thawFor(player, block, k)
	if not own or own.need == math.huge then
		return false, "heat"
	end
	-- the shared layers (the reserver's, or the Core's), at this player's own seconds per spot; spec rev
	-- 156 (R12, R47): on Core Ice and the Great Ice at the canon's (the reference pace: the player's own R14
	-- rate divided out, EventIceLogic.tracerPace), so every participant spends the same beam time whatever
	-- their Heat. Twin Beam stays the player's own (owner 2026-12-09): the state's `twin` below spills
	-- the same share onto the next open line nobody else holds
	local pace = EventIceLogic.tracerPace(block.kind, own, canonThaw)
	-- The event canon stays neutral. Every participant gets the same local boost.
	if EventIceLogic.referencePace(block.kind) then
		pace.need /= Effects.get().thaw
		pace.melt *= Effects.get().thaw
	end
	local thaw = table.clone(canonThaw)
	thaw.need = pace.need
	thaw.melt = pace.melt
	thaw.width = pace.width
	thaw.instant = false
	local state = TraceLogic.state(
		canonThaw.layers,
		canonThaw.scale,
		pace.need,
		TraceLogic.serverContact(canonThaw.thick, canonThaw.zone),
		Perks.hasAbility(player, "twinBeam"),
		0
	)
	-- OVH-05 (R42, R43): the helper's own meter at the zone's capacity and its own stats (Core Ice: none);
	-- a shared melt never bursts early
	startAttempt(player, block, state, own, true, mode)
	local share = block.share or CoThawLogic.newShare(canon, block.reservedBy or "core")
	block.share = share
	markShared(block)
	CoThawLogic.attach(share, player, state)
	local now = os.clock()
	local c: Cursor = {
		face = k,
		thaw = thaw,
		melt = state,
		bank = 0,
		reportAt = now,
		seq = 0,
		entry = entry,
		body = player.Character,
	}
	lagStart(player, c, now)
	block.helpers[player] = c
	publishHelpers(block)
	relightRite(block, player) -- ZON-09 x ZON-07: one more lit line for the new helper's beam
	sendSync(player, block, c)
	for _, hook in joinedHooks do
		task.spawn(hook, player, block)
	end
	ftue(player, "IceTargeted")
	return true
end

-- A Core Ice block (rev 93, COR-01): its shared melt over the Core class layout at default assistance
-- (every tracer traces the same lines; each at its own seconds per spot), with no reserver.
function Ice.openShared(block: Block, idleLimit: number?)
	local size = block.part.Size
	local nominal = IceLogic.requiredHeat(Biomes.starter.id, block.cls)
	local thaw = IceLogic.thaw({
		rarity = block.roll.rarity,
		seed = block.seed,
		cls = block.cls,
		biome = block.biome,
		need = nominal,
		heat = nominal,
		speed = 1,
		width = 1,
		factor = 1,
		assist = ThawAssist.player(nil),
		face = IceLogic.faceSize(size, 1),
		layout = block.layout,
	})
	block.thaw = thaw
	block.melt = TraceLogic.state(
		thaw.layers,
		thaw.scale,
		thaw.need,
		TraceLogic.serverContact(thaw.thick, thaw.zone),
		false,
		thaw.initial
	)
	-- R12 x R42: the Core's own melt has no meter and is shared (no early burst)
	TraceLogic.setTool(block.melt :: TraceLogic.State, OverheatLogic.tool({ kind = "core" }), 1)
	block.share = CoThawLogic.newShare(block.melt :: TraceLogic.State, "core")
	block.eventPace = EventPace.new()
	block.idleUntil = if idleLimit then os.clock() + idleLimit else nil
	local now = os.clock()
	block.heatAt = now
	block.lastProgress = now
end

-- Shared by Core and Great. Called only from the server's accepted, positive-melt path.
-- Reuse expires so even a late last stroke before the cleanup sweep is rejected.
function Ice.startEventClock(block: Block, seconds: number)
	local pace = block.eventPace
	if not pace or block.expires or expired(block) then
		return
	end
	local at = EventPace.start(pace, os.clock(), seconds)
	if at then
		block.expires = at
		block.idleUntil = nil
		block.part:SetAttribute("ThawEndsAt", Workspace:GetServerTimeNow() + seconds)
	end
end

function Ice.eventWorkers(block: Block, workSeconds: number, now: number): number?
	local pace, share = block.eventPace, block.share
	local melt = block.melt
	if not pace or not share or not melt or not pace.since or now - pace.since < EventPace.WINDOW then
		return nil
	end
	local open = 0
	local lines: { TraceLogic.Line } = melt.layers[melt.layer] or {}
	for _, line in lines do
		if not TraceLogic.lineClosed(line) then
			open += 1
		end
	end
	return EventPace.sample(pace, now, share.total, workSeconds, share.work, function(who)
		return block.helpers[who] ~= nil and who.Parent == Players
	end, open, melt.layer)
end

-- COR-02 (R12, Logic/EventIceLogic): strength changes at the rise and on recent work samples.
-- `factor` is its new melt factor (x the melt speed, as R19's thaw factor; under 1 is slower):
-- from now on every participant's seconds per spot (and the shared canon's) are scaled by old / new,
-- a player who joins later gets it through Ice.thawFor, and each participant's client takes it with a
-- traceSync (the Normal seconds per spot, `base`). The attribute ThawFactor keeps the clients'
-- predicted thaw (IceLogic.thawFromAttributes) level with the server's.
function Ice.setThawFactor(block: Block, factor: number)
	if not (factor > 0 and factor < math.huge) or block.cracked then
		return
	end
	local old = block.thawFactor
	if not (old > 0 and old < math.huge) then
		old = 1
	end
	block.thawFactor = factor
	block.part:SetAttribute("ThawFactor", factor)
	local k = old / factor
	if math.abs(k - 1) < 1e-9 then
		return
	end
	local function rescale(cur: Cursor)
		local m = cur.melt
		if m then
			TraceLogic.rescaleEvent(m, k)
		end
		local t = cur.thaw
		if t then
			t.need *= k
			t.melt /= k
		end
	end
	rescale(block)
	local holder = block.reservedBy
	if holder then
		sendSync(holder, block)
	end
	for p, cur in block.helpers do
		rescale(cur)
		sendSync(p, block, cur)
	end
end

local function onBegin(player: Player, blockId: any, face: any, entry: any, power: any): (boolean, string?)
	if not Validate.isStringMax(blockId, Ice.MAX_BLOCK_ID) then
		return false, "args"
	end
	-- OVH-02 (R43): the power mode (an older client sends none: the saved mode)
	if power ~= nil and not Validate.isIntegerInRange(power, 1, PowerLogic.MAX_WIRE) then
		return false, "args"
	end
	-- rev 69: the trace face the client chose (FocusFrame.pickFace); 1 when an old client sends none
	if face ~= nil and not Validate.isIntegerInRange(face, 1, 4) then
		return false, "args"
	end
	-- the client's focus entry number (audit 05c #4), echoed on this reservation's traceSyncs only
	if entry ~= nil and not Validate.isIntegerInRange(entry, 0, 2 ^ 31) then
		return false, "args"
	end
	local block = blocks[blockId]
	if not block or expired(block) then
		return false, "stale"
	end
	local mode, refused = modeOf(player, power)
	if not mode then
		return false, refused
	end
	-- R42: the player waits on a block their tool overheated on (that block only)
	if Overheat.cooling(player, block.id) then
		return false, OverheatLogic.REASON
	end
	-- rev 93 (R31, R12): someone else's co-thaw block, or a Core Ice block, takes the player as a helper
	if EventIceLogic.isEventKind(block.kind) or (block.reservedBy ~= nil and block.reservedBy ~= player) then
		-- ICE-06 (R5, rev 138): a held block that takes no helpers is refused "reserved" before the reach
		-- and heat checks (B learns the block is taken, not that it stands too far or needs more Heat)
		local held = ReserveLogic.refusal(block, player, EventIceLogic.isEventKind(block.kind) or block.coThaw)
		if held then
			return false, held
		end
		return beginShared(player, block, face, entry, mode)
	end
	local ok, reason = canTrace(player, block)
	if not ok then
		return false, reason
	end
	local k = if type(face) == "number" then face else 1
	if block.reservedBy == player and block.face > 0 then
		-- re-entering a reservation the player still holds (R5): its face stays; the client takes it
		k = block.face
	else
		-- the face the player stands before (with the corner hysteresis and position lag, Config/Trace)
		local root = rootOf(player)
		if
			not root
			or not FocusFrame.faceAllowed(
				block.part.CFrame,
				block.part.Size,
				root.Position,
				k,
				Trace.FACE_SLACK,
				lagOf(player)
			)
		then
			return false, "face"
		end
	end
	-- no reservation through a wall (Codex audit A4): sight is checked before the block is taken
	if not canSee(player, block, k, true) then
		return false, "sight"
	end
	-- one reservation per player: drop any other block they held (rev 93: or helped on)
	leaveOthers(player, block)
	-- acquiring the reservation starts its timeout; after that, melting and the focused client's
	-- reports renew it (onUpdate), a repeated begin does not
	if block.reservedBy ~= player then
		local thaw = Ice.thawFor(player, block, k)
		if not thaw or thaw.need == math.huge then
			return false, "heat"
		end
		setReservation(block, player)
		local now = os.clock()
		block.face = k
		block.thaw = thaw
		local twin = Perks.hasAbility(player, "twinBeam") -- Config/Abilities effect "seamSpill": a second spot
		block.melt = TraceLogic.state(
			thaw.layers,
			thaw.scale,
			thaw.need,
			TraceLogic.serverContact(thaw.thick, thaw.zone),
			twin,
			thaw.initial
		)
		if thaw.rite then
			-- ZON-09 (R34): one line lit per working beam (co-thaw helpers: relightRite on join and leave)
			TraceLogic.setLit(block.melt :: TraceLogic.State, IceLogic.riteLit(twin))
		end
		-- OVH-01 (R42, R44, R45): the attempt's meter, stats and band, fixed now; the mode of this begin
		local state = block.melt :: TraceLogic.State
		startAttempt(player, block, state, thaw, false, mode)
		block.bank = 0
		block.seq = 0
		block.entry = entry
		block.reportAt = now
		lagStart(player, block, now)
		ReserveLogic.start(block, now) -- R5: the timeout runs from here
		block.part:SetAttribute("TraceFace", k)
		block.part:SetAttribute("Layer", 1)
		if thaw.instant then
			-- weak ice that cracks at once (Trace.WEAK_ICE mode "instant"; off)
			for _, lines in (block.melt :: TraceLogic.State).layers do
				for _, l in lines do
					table.clear(l.melt)
					for j = 1, math.max(1, math.floor(l.length / l.h + 0.5)) do
						l.melt[j] = 1
					end
					l.open = 0
				end
			end
			TraceLogic.settle(block.melt :: TraceLogic.State)
			checkComplete(player, block)
			return true
		end
		-- EXP-01: the experiment's attempt hooks (Ice.onAttempt; none while the flag is off)
		if #attemptHooks > 0 then
			for _, hook in table.clone(attemptHooks) do
				local hooked, err = pcall(function(): any
					hook(player, block, state)
					return nil
				end)
				if not hooked then
					warn(`[Ice] attempt hook failed: {err}`)
				end
			end
		end
		-- the client predicts with its own snapshot; this makes its layers and numbers the server's
		sendSync(player, block)
	elseif block.reservedBy == player then
		-- re-entering: the client starts from the server's melt and face, not from an empty block; from
		-- here on its syncs carry the new entry, so one sent during the last visit is ignored (05c #4)
		block.entry = entry
		lagStart(player, block, os.clock())
		if block.melt then
			TraceLogic.setMode(block.melt :: TraceLogic.State, mode)
		end
		sendSync(player, block)
	end
	ftue(player, "IceTargeted")
	return true
end

-- TraceUpdate(blockId, seq, layer, contact, samples, progress) (R4 rev 69): `samples` are the beam
-- samples since the last report (u, v, dt triples; dt = Trace.START where the beam landed), `seq` the
-- report's number (rising), `contact` the client's contact half-width (clamped to the widest honest
-- one), `layer` the layer the samples start on, `progress` the client's melted share after them. The
-- server replays the samples on its own melt (TraceLogic.replay) within the seconds it has counted
-- for the player (the bank), so no report melts more than the time that passed or anywhere but on a
-- line; when its share differs from the client's (a report refused or shortened), it sends its melt
-- back (traceSync).
-- OVH-01 / OVH-05 (R42): the server's replay overheated `player`'s tool on `block` (cursor `cur`). The
-- attempt ends at once; only its progress is lost (never Coins, the pet or the block). The reserver's
-- overheat restores the ice for everyone and releases the reservation (anyone may take the block; a
-- personal block stays its owner's with its clock running); a helper's ends only the helper's part.
-- The failing player waits Overheat.COOLDOWN s on this block only with no retained melt.
local function overheated(player: Player, block: Block, cur: Cursor)
	local m = cur.melt :: TraceLogic.State
	local helper = cur ~= block
	Overheat.fail(player, {
		blockId = block.id,
		zone = block.biome,
		cls = block.cls,
		mode = m.mode,
		progress = totalProgress(block),
		part = block.part,
		restores = not helper,
	})
	if helper then
		dropHelper(block, player)
	else
		-- counted with the other releases (Ice.releases, QA traceState; review 2026-12-08 low 1)
		release(block, "overheat")
	end
end

-- Rev 124 (owner 2026-12-06: "there was no overheat, I was just thrown out"): per attempt (its melt
-- state; weak keys, so the entry goes with the melt) the meter share the client's bar last showed (every
-- report carries it) and when the attempt's overheat hold began (OverheatLogic.hold).
type Shown = { seen: number?, heldAt: number? }
local shownOf: { [TraceLogic.State]: Shown } = setmetatable({} :: any, { __mode = "k" })

-- Rev 124: a report refused after it was taken (range, face, movement) moves nothing here, but the
-- client's melt and meter took its samples; when it had any, the client re-syncs, so its bar shows the
-- server's meter again (before, it waited for the next taken report's drift check). Rev 160b: also when
-- an earlier report was refused untaken (`owed`, Ice.UNTAKEN), so its melt leaves the client too.
local function droppedSync(player: Player, block: Block, cur: Cursor, samples: any, owed: boolean)
	if owed or (type(samples) == "table" and #samples > 0) then
		sendSync(player, block, cur)
	end
end

local function onUpdate(
	player: Player,
	blockId: any,
	seq: any,
	layer: any,
	contact: any,
	samples: any,
	progress: any,
	power: any,
	heat: any
): (boolean, string?)
	if not Validate.isStringMax(blockId, Ice.MAX_BLOCK_ID) then
		return false, "args"
	end
	local block = blocks[blockId]
	if not block or block.cracked or expired(block) then
		return false, "stale"
	end
	-- rev 93: the reserver's cursor is the block; a co-thaw helper or a Core Ice tracer has its own
	local cur: Cursor? = if block.reservedBy == player then block else block.helpers[player]
	if not cur then
		return false, if block.reservedBy then "reserved" else "quiet"
	end
	local m = cur.melt
	local thaw = cur.thaw
	if not m or not thaw then
		return false, "quiet"
	end
	-- validate the whole report before changing anything: a refused update moves nothing
	if
		not Validate.isIntegerInRange(seq, cur.seq + 1, 2 ^ 31)
		or not Validate.isIntegerInRange(layer, 1, #m.layers)
		or not Validate.isFiniteNumber(contact)
		or contact < 0
		or (samples ~= nil and not TraceLogic.samplesOk(samples))
		or (progress ~= nil and not Validate.inRange(progress, 0, 1))
		-- OVH-01 / OVH-02: the report's power mode (1..3) and the client's meter share (0..1.5)
		or (power ~= nil and not Validate.isIntegerInRange(power, 1, PowerLogic.MAX_WIRE))
		or not OverheatLogic.wireOk(heat)
	then
		return false, "args"
	end
	-- the report is taken from here on, applied or not (traceSync tells the client the last one)
	cur.seq = seq
	-- rev 160b: a report refused before it was taken (Ice.UNTAKEN) left melt on the client only; this
	-- report's sync (any path below sends one) carries a later seq, so the client drops it
	local owed = owedSync[player] == true
	owedSync[player] = nil
	local now = os.clock()
	-- rev 124: the meter share the client's bar shows (OverheatLogic.hold)
	local shown = shownOf[m]
	if not shown then
		shown = {}
		shownOf[m] = shown
	end
	if type(heat) == "number" then
		shown.seen = heat
	end
	-- R43: the report's samples replay in its mode; a mode the player has not opened moves nothing (on
	-- every ice: spec rev 157 keeps the unlock check where the melt itself is Normal)
	local mode, refused = modeOf(player, power)
	if not mode then
		sendSync(player, block, cur)
		return false, refused
	end
	if not inRange(player, block, true) then
		droppedSync(player, block, cur, samples, owed)
		return false, "too far"
	end
	if not beforeFace(player, block, cur, now) then
		droppedSync(player, block, cur, samples, owed)
		return false, "face"
	end
	-- R21: a teleport or a position in a locked zone skips this update
	if not Movement.check(player) then
		droppedSync(player, block, cur, samples, owed)
		return false, "moved"
	end
	-- the player is in focus and in range: the reservation stays, unless nothing melted for HOLD_MAX s
	-- (rev 93: a helper's idle report keeps only the helper; its melt below keeps the reservation)
	if cur == block then
		ReserveLogic.renew(block, now, Ice.HOLD_MAX)
	end
	-- the bank: real time since the last report, at most BANK_MAX (unused time expires; audit A2)
	cur.bank = math.min(Trace.BANK_MAX, cur.bank + math.max(0, now - cur.reportAt))
	cur.reportAt = now
	local list = if type(samples) == "table" then samples else {}
	local synced = false
	local unlit = false
	if #list > 0 then
		if layer ~= m.layer then
			sendSync(player, block, cur)
			-- ZON-05 (R29): progress on the inner lines while the shell stands
			return false, if layer > m.layer and m.layer <= thaw.shell then "shell" else "layer"
		end
		if not canSee(player, block, cur.face) then
			sendSync(player, block, cur)
			return false, "sight"
		end
		-- R43: the mode's seconds per spot, overheat factor and burst share; the contact bound x its corridor.
		-- Spec rev 157: Normal on no-fail ice (zone 1, Core Ice, brittle, shatter; OverheatLogic.modeFor)
		TraceLogic.setMode(m, mode)
		m.contact = math.min(contact :: number, TraceLogic.serverCorridor(thaw.thick, thaw.zone, m.cmult))
		m.melted = 0
		-- rev 93 (R31, R12): on a shared block a line another player advanced in the last 2 s melts
		-- nothing for this one, and what this one melts reaches everyone's melt
		local share = block.share
		local onHeld = false
		if share then
			CoThawLogic.lock(share, player, m, now)
			-- spec rev 161b (F-g): the beam on a line another player holds melts nothing there; this player
			-- is told below (the holds ride on a traceSync), not left tracing a line that never moves
			onHeld = TraceLogic.onBlocked(m, list)
		end
		-- ZON-09 (R34): a report only on unlit lines of a rite block (refused below; the replay melts
		-- nothing there either way, so client and server stay level)
		unlit = TraceLogic.unlitOnly(m, list)
		local used, scaled, claimed = TraceLogic.replay(m, list, cur.bank)
		if share then
			CoThawLogic.spread(share, player, m, now)
		end
		cur.bank = math.max(0, cur.bank - used)
		-- OVH-02: ThawModes seconds in the mode the samples melted in (rev 157: Normal on no-fail ice)
		Power.beamTime(player, used, m.mode :: PowerLogic.Mode)
		BeamRelay.publish(player, blockId, list, m.melted > 0) -- AUD-01 (Systems/BeamRelay)
		if m.meter and m.meter.over then
			-- rev 124: no overheat without a visibly full bar. While the client's bar showed less than
			-- OverheatLogic.SHOWN_MIN, the meter holds just under capacity (once per attempt, HOLD_TIME s)
			-- and the client re-syncs, so the bar shows it nearly full first
			local first = shown.heldAt == nil
			if OverheatLogic.hold(m.meter, shown.seen, shown.heldAt, now) then
				if first then
					shown.heldAt = now
					countReject(player, "hold")
					sendSync(player, block, cur)
					synced = true
				end
			else
				-- R42: the tool overheated on a replayed sample; the attempt ends here
				overheated(player, block, cur)
				return true
			end
		end
		if scaled and not synced then
			-- more beam time than has passed: melted only what the bank held, and the client re-syncs
			countReject(player, "scaled", math.max(0, claimed - used))
			sendSync(player, block, cur)
			synced = true
		end
		if onHeld then
			-- spec rev 161b (F-g): the beam was on a line another player holds. The holds go to this client
			-- now (at most every SHARE_PUSH, the shared pushes' own pace), so its prediction stops melting
			-- the line and draws it faint; QA reads the count (traceState rejects "held")
			countReject(player, "held")
			if not synced and now - (pushedAt[player] or -math.huge) >= Ice.SHARE_PUSH then
				pushedAt[player] = now
				sendSync(player, block, cur)
				synced = true
			end
		end
		if m.melted > 0 then
			ReserveLogic.progress(block, now) -- R5, R31: anyone's melt keeps the reservation
			pushShared(block, player, now)
			if not firstTrace[player] then
				firstTrace[player] = true
				ftue(player, "TraceStarted")
			end
			block.part:SetAttribute("Progress", math.floor(totalProgress(block) * 100) / 100)
			block.part:SetAttribute("Layer", m.layer)
			-- Event hooks start the clock and publish phase changes. Strength is sampled separately.
			if share then
				for _, hook in shareProgressHooks do
					xpcall(hook, function(err: any)
						warn(`[ice] share progress hook: {err}`)
					end, block)
				end
			end
		end
	end
	-- the client's melt differs from the server's (a report refused or lost, or the client counts the
	-- block finished while the server does not): it takes the server's
	-- (round 6 S5: an honest client sends nothing after TraceBegin until this melt has reached it, so a
	-- re-entry drifts no more; BeamLogic.reservation)
	if owed and not synced then
		-- rev 160b: an untaken report's melt (Ice.UNTAKEN) leaves the client, however small
		countReject(player, "owed")
		sendSync(player, block, cur)
		synced = true
	end
	if not synced and type(progress) == "number" then
		if TraceLogic.drifted(m, progress) then
			-- (rev 93: on a shared block other players' melt is not this client's drift)
			if not block.share then
				countReject(player, "drift")
			end
			sendSync(player, block, cur)
		elseif OverheatLogic.drifted(m.meter, heat) then
			-- OVH-01 (R42): the client's meter is more than 2 % of capacity off; the server's wins (a lower
			-- client value never lowers it)
			countReject(player, "meter")
			sendSync(player, block, cur)
		end
	end
	-- a crack refused earlier (a full collection) is tried again on every report (audit A6)
	checkComplete(player, block)
	if unlit and m.melted == 0 then
		return false, "rite"
	end
	return true
end

local function onEnd(_player: Player, blockId: any): (boolean, string?)
	if not Validate.isStringMax(blockId, Ice.MAX_BLOCK_ID) then
		return false, "args"
	end
	-- the reservation stays until the timeout so a short pause does not lose progress (R5)
	return true
end

-- ICE-06 (R5, rev 138): participant `who` of `block` as the sweep sees them (ReserveLogic.presence and
-- verdict); `body` is the character they joined with (nil: any). nil for one that is not a Player (an
-- engine test's stand-in), which only the timeout ends.
local function seenFor(who: unknown, block: Block, body: Model?): ReserveLogic.Seen?
	if typeof(who) ~= "Instance" or not (who :: Instance):IsA("Player") then
		return nil
	end
	local p = who :: Player
	local character = p.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(p)
	local away = false
	if root then
		away = ReserveLogic.away(
			ZoneLogic.areaAt(block.part.Position),
			ZoneLogic.areaAt(root.Position),
			ZoneLogic.inLobby(root.Position),
			inRange(p, block, true)
		)
	end
	return {
		present = p.Parent == Players,
		alive = root ~= nil and humanoid ~= nil and humanoid.Health > 0,
		sameBody = body == nil or character == body,
		away = away,
	}
end

-- Helpers and Core Ice tracers dropped by the sweep, by reason (review 2026-12-08 low 4; QA traceState
-- reads them with the releases).
local helperDrops: { [string]: number } = {}

function Ice.helperDrops(): { [string]: number }
	return table.clone(helperDrops)
end

-- One block's part of a sweep (Ice.sweep runs it under pcall per block).
local function sweepBlock(block: Block, t: number, out: { [string]: string })
	local why = ReserveLogic.verdict(block, t, seenFor(block.reservedBy, block, block.body), Ice.RESERVE_TIMEOUT)
	if why then
		release(block, why)
		out[block.id] = why
	end
	-- rev 93: a helper or Core Ice tracer with no report for RESERVE_TIMEOUT leaves the block; review
	-- 2026-12-08 low 4: as the holder, also one who left, died, respawned or is out of the block's zone
	local gone: { [Player]: string } = {}
	for p, c in block.helpers do
		local seen = seenFor(p, block, c.body)
		local reason = if seen then ReserveLogic.presence(seen) else nil
		if not reason and t - c.reportAt > Ice.RESERVE_TIMEOUT then
			reason = "idle"
		end
		if reason then
			gone[p] = reason
		end
	end
	for p, reason in gone do
		dropHelper(block, p)
		helperDrops[reason] = (helperDrops[reason] or 0) + 1
	end
	-- Event owners remove their own expired ice and send the end announcement once.
	if not block.cracked and not block.eventPace and not block.cometLandedAt and expired(block) then
		if block.prize then
			Rewards.discard(block.prize, "expired")
		end
		removeBlock(block)
	end
end

-- One sweep of the reservations (the 1 s loop; engine specs call it): a reservation ends when its
-- holder left, died, respawned, is out of the block's zone or sent nothing for RESERVE_TIMEOUT (R5,
-- ReserveLogic.verdict); a helper or Core Ice tracer leaves the block for the same reasons (rev 93,
-- review 2026-12-08 low 4); an expired re-frozen block goes. Returns the reservations it released by
-- block id. Review 2026-12-08 (medium 1): each block runs under its own pcall, so one block's error
-- (warned) never stops the others' releases.
function Ice.sweep(now: number?): { [string]: string }
	local t = now or os.clock()
	local out: { [string]: string } = {}
	local list: { Block } = {}
	for _, block in blocks do
		table.insert(list, block)
	end
	for _, block in list do
		if blocks[block.id] ~= block then
			continue -- removed by an earlier block's step
		end
		local ok, err = pcall(function()
			sweepBlock(block, t, out)
		end)
		if not ok then
			warn(`[Ice] sweep of block {block.id} failed: {err}`)
		end
	end
	return out
end

-- What a player leaving the server ends (PlayerRemoving; engine specs call it for a leave mid-trace):
-- their personal blocks go, a reservation they hold is released ("left"), they leave every block they
-- helped on, the work they did on a share earns them nothing (R12, R31), and no block keeps their line
-- of sight entry (review 2026-12-08 low 3).
function Ice.playerLeft(player: Player)
	firstTrace[player] = nil
	traceRejects[player] = nil
	owedSync[player] = nil
	local list: { Block } = {}
	for _, block in blocks do
		table.insert(list, block)
	end
	for _, block in list do
		if block.owner == player then
			removeBlock(block)
		elseif block.reservedBy == player and not block.cracked then
			release(block, "left")
		end
		if block.helpers[player] then
			dropHelper(block, player)
		end
		block.sight[player] = nil
		-- rev 93: what a player who left did earns them nothing (R12, R31)
		local share = block.share
		if share then
			share.work[player] = nil
			if block.eventPace then
				block.eventPace.baseline[player] = nil
				block.eventPace.credit[player] = nil
			end
		end
	end
end

-- The remote handlers, for the engine tests (ICE-02): the same functions Guard calls.
Ice.handlers = {
	begin = function(player: Player, blockId: any, face: any, entry: any, power: any): (boolean, string?)
		return onBegin(player, blockId, face, entry, power)
	end,
	update = function(
		player: Player,
		blockId: any,
		seq: any,
		layer: any,
		contact: any,
		samples: any,
		progress: any,
		power: any,
		heat: any
	): (boolean, string?)
		return onUpdate(player, blockId, seq, layer, contact, samples, progress, power, heat)
	end,
}

-- Change only time per sample on a live beam. Keep the current coverage,
-- partial contact, meter, and contributor accounting across summon and store.
local function refreshPace()
	local function update(player: Player, block: Block, cursor: Cursor)
		local m, t = cursor.melt, cursor.thaw
		if not m or not t or player.Parent ~= Players then
			return
		end
		local ref = EventIceLogic.referencePace(block.kind)
		local fresh = if ref then block.thaw else Ice.thawFor(player, block, cursor.face)
		if not fresh or fresh.need == math.huge then
			return
		end
		local scale = if ref then Effects.get().thaw else 1
		local need = fresh.need / scale
		m.speed = EventIceLogic.tracerSpeed(block.kind, Ice.speedFor(player, block))
		TraceLogic.rescaleEvent(m, need / m.base)
		t.need = need
		t.melt = fresh.melt * scale
		sendSync(player, block, cursor)
	end
	for _, block in blocks do
		if block.cracked then
			continue
		end
		if block.reservedBy then
			update(block.reservedBy, block, block)
		end
		for player, helper in block.helpers do
			update(player, block, helper)
		end
	end
end

function Ice.start()
	Effects.onChanged(refreshPace)
	local world = Workspace:WaitForChild("World")
	folder = Instance.new("Folder")
	folder.Name = "Ice"
	folder.Parent = world
	-- each zone's field (path, landmark) from the world builder, and the engine query that keeps
	-- blocks out of props and walls: everything but the zone's ground, its path and the ice blocks
	for _, inst in CollectionService:GetTagged("IceField") do
		local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
		local area = inst.Parent
		if field and area and Biomes.byId[field.biome] then
			local exclude: { Instance } = { folder }
			for _, name in { "Ground", "Path" } do
				local f = area:FindFirstChild(name)
				if f then
					table.insert(exclude, f)
				end
			end
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = exclude
			params.MaxParts = 1
			-- ZON-08 (R32): no block stands on a slick sheet the world has built (Logic/SlickLogic; only once
			-- the zone's `Slick` folder holds the sheets: no invisible ice)
			local built = area:FindFirstChild(SlickLogic.FOLDER)
			if built and #built:GetChildren() > 0 then
				local sheets = SlickLogic.forZone(field)
				field.onSheet = function(p: Vector3, radius: number): boolean
					return SlickLogic.blocks(sheets, p, radius)
				end
			end
			zones[field.biome] = { field = field, params = params, biome = field.biome }
		else
			warn(`[Ice] {inst:GetFullName()}: incomplete IceField attributes, no blocks spawn there`)
		end
	end
	for _, b in Biomes.list do
		if zones[b.id] then
			table.insert(zoneOrder, b.id)
		else
			warn(`[Ice] zone {b.id} has no IceField (rebuild the world)`)
		end
	end
	-- SCAR-05 (R46): the Heartwood's field, a part of the Radiant Scar: FIELD_BLOCKS slots `inner#n` in its
	-- clearings (never the court or the roots: HeartwoodLayout.fieldSpot), rolled from the Scar's tables
	-- with the part in the context and sharing the Scar's rests
	for _, inst in CollectionService:GetTagged(HeartwoodLayout.FIELD_TAG) do
		local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
		local area = inst.Parent
		if field and area and field.biome == HeartwoodLayout.ZONE and not zones[HeartwoodLayout.PART] then
			local exclude: { Instance } = { folder }
			for _, name in { "Ground", "Path" } do
				local f = area:FindFirstChild(name)
				if f then
					table.insert(exclude, f)
				end
			end
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = exclude
			params.MaxParts = 1
			field.keepOut = function(p: Vector3, radius: number): boolean
				return not HeartwoodLayout.fieldSpot(p, radius)
			end
			zones[HeartwoodLayout.PART] = {
				field = field,
				params = params,
				biome = field.biome,
				slots = HeartwoodLayout.FIELD_BLOCKS,
				area = HeartwoodLayout.PART,
			}
			table.insert(zoneOrder, HeartwoodLayout.PART)
		else
			warn(`[Ice] {inst:GetFullName()}: not a usable Heartwood field, no blocks spawn there`)
		end
	end
	-- ZON-06 (R30): the Forge's warm vents are known before the first block is placed
	Vents.loadVents()
	-- the first fill at server start (before any player joins) runs at once (RAR-01: no rare tier)
	for _, key in zoneOrder do
		fillBiome(key, nil, true)
	end
	-- WTH-02: the state snapshot's `speed` is Ice.speedFor (with the weather), refreshed on a change
	Sync.addProvider(function(player: Player, state: { [string]: any })
		state.speed = Ice.speedFor(player)
	end)
	Weather.onChanged(function()
		Sync.markAllDirty()
	end)

	-- review 2026-12-08 low 7, spec rev 160: every refusal names the block and the focus entry it refuses
	-- (BeamLogic.refusalFor) and a quiet one (`face`, `cooldown`, `rate`, `args`, ...) reaches the client
	-- too, so its focus ends at once: TraceBegin's contract carries that echo and `notifyQuiet` (SAFE-01)
	-- Net/Contracts: TraceBegin 6/s burst 10, TraceUpdate Config/Trace REPORT_RATE / REPORT_BURST (GAME_SPEC §4:
	-- <= 15/s; rev 105: a burst of 35), TraceEnd 6/s burst 10; the argument specs mirror the handlers' checks
	Guard.on("TraceBegin", onBegin)
	-- rev 69: reliable (ordered, never lost), so the server replays exactly the samples the client melted
	Guard.on("TraceUpdate", onUpdate)
	Guard.on("TraceEnd", onEnd)
	Guard.onReject(function(player: Player, remote: string, reason: string)
		-- a call processed after the player left must not re-create their entry (countReject)
		if remote == "TraceUpdate" then
			countReject(player, reason)
			-- rev 160b: refused before the handler took it; the next taken report re-syncs the client
			if Ice.UNTAKEN[reason] and player:IsDescendantOf(Players) then
				owedSync[player] = true
			end
		end
	end)
	-- R5: being moved by a server correction (R13 locked zone, R21 return) releases the player's
	-- reservation and resets its progress
	Movement.onReturned(function(player: Player, _why: string)
		releaseFor(player, "moved")
	end)

	Players.PlayerRemoving:Connect(Ice.playerLeft)
	-- reservation releases (ICE-06: timeout, leaving, death, respawn, out of the zone) and biome refill.
	-- Review 2026-12-08 (medium 1): each runs under its own pcall, so an error in one (warned) stops
	-- neither the other nor the loop.
	task.spawn(function()
		while true do
			task.wait(1)
			local okSweep, errSweep = pcall(Ice.sweep)
			if not okSweep then
				warn(`[Ice] sweep failed: {errSweep}`)
			end
			local okFill, errFill = pcall(function()
				refillAll()
			end)
			if not okFill then
				warn(`[Ice] refill failed: {errFill}`)
			end
		end
	end)
end

-- SOC-02 (§11): a comet block in zone `biomeId`, a shared block (no owner, no slot: it never refills)
-- of class `cls`. Its place follows the zone's rules for that class at the class's largest size; only
-- then is the prize rolled like a zone refill (RareRest.roll: R35, so a comet obeys and starts the
-- zone's rests; R22; R25), so a comet that finds no place uses no rare window. Nil when no place is free.
-- Rev 110: two steps around the fall. `holdComet` finds the place (the ground point `cf`), rolls the
-- comet's prize (RareRest.roll with the comet odds; `opts.starfall` for QA) and holds the place so no
-- refill takes it; `spawnComet` makes the block at the impact and frees the hold. One hold at a time
-- (Systems/Comets keeps one comet out); `releaseComet` frees it without a block.
export type CometHold = { biome: string, cls: string, cf: CFrame, roll: IceLogic.Roll }

function Ice.holdComet(biomeId: string, cls: string, opts: { starfall: boolean? }?): CometHold?
	local zone = zones[biomeId]
	local class = IceClasses.byId[cls]
	if not zone or not class then
		return nil
	end
	local cf = IceSpawnLogic.find(
		zone.field,
		cls,
		IceLogic.blockSize(biomeId, class.size[2]),
		othersIn(biomeId),
		characterSpots(),
		serverRng,
		function(boxCf: CFrame, boxSize: Vector3): boolean
			return #Workspace:GetPartBoundsInBox(boxCf, boxSize, zone.params) > 0
		end
	)
	if not cf then
		return nil
	end
	local roll = RareRest.roll(biomeId, cls, serverRng, nil, { starfall = opts and opts.starfall })
	cometHold = { biome = biomeId, pos = cf.Position, cls = cls }
	return { biome = biomeId, cls = cls, cf = cf, roll = roll }
end

function Ice.spawnComet(hold: CometHold): Block?
	cometHold = nil
	if not zones[hold.biome] then
		return nil
	end
	local block = Ice.spawnBlock(hold.biome, "comet", hold.roll, hold.cf, Ice.personalId("comet", 0), nil)
	block.cometLandedAt = os.clock()
	RareRest.spawned(hold.biome, block.roll.rarity, block.cls)
	return block
end

function Ice.releaseComet()
	cometHold = nil
end

return Ice
