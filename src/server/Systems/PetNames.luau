--!strict
-- Pet nicknames (GAME_SPEC rev 50, owner playtest 2026-12-04: "add the ability to rename pets").
--
-- Remote PetRename(uid, name): Guard checks both arguments are strings (uid <= 64 bytes, name <= 200
-- bytes, "" allowed) at 2 requests/s, burst 4; then here: at most 1 accepted request a second per
-- player (burst 3, "cooldown"), one in flight at a time ("renaming"), the name through
-- PetNameLogic.sanitize ("name long" / "name invalid" / "name blank"), the pet owned ("not owned") and
-- not offered in a trade ("in trade"). "" clears the name. Every refusal is logged with its reason
-- (Guard prints them; the quiet ones are printed here) and changes nothing.
--
-- Filtering (Roblox text filtering guide: stored text such as pet names is filtered when it is
-- retrieved; FilterStringAsync needs its author online on this server, which the owner always is
-- while the pet is shown): the profile keeps the owner's sanitized text (`PetRecord.nk`); each session
-- the server filters it with TextService:FilterStringAsync (PublicChat context) and
-- TextFilterResult:GetNonChatStringForBroadcastAsync, because the follower and pen tags show it to
-- every player. Only that filtered string ever leaves the server for display: to the owner's client
-- (PetsSync "names") and to everyone as the player attributes ExhibitNames / FollowerNames (published by
-- Systems/Exhibit through `setNameLookup`). A rename is filtered before it is saved; if the filter
-- errors the request is refused with "name filter" and nothing changes. A stored name whose filter
-- fails at load stays hidden (the species name shows) for that session: fail closed, never the raw
-- text. The filter has its own retries (docs: do not retry it), so a failed load pass is tried again
-- at most twice, a minute apart.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Net = require(ReplicatedStorage.Shared.Net)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local Guard = require(script.Parent.Parent.Net.Guard)
local RateLimit = require(script.Parent.Parent.Net.RateLimit)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Exhibit = require(script.Parent.Exhibit)
local Pets = require(script.Parent.Pets)
local Sync = require(script.Parent.Sync)
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): the `rename` switch

local PetNames = {}

-- the rate limits (PetNameLogic.LIMITS): Guard's coarse cap and this handler's, each its own bucket (M6)
PetNames.REMOTE = PetNameLogic.LIMITS.remote
PetNames.REMOTE_RATE = PetNameLogic.LIMITS.remoteRate -- the remote's coarse cap (Guard): above it requests are dropped
PetNames.REMOTE_BURST = PetNameLogic.LIMITS.remoteBurst
PetNames.ACCEPT_KEY = PetNameLogic.LIMITS.accept
PetNames.RATE = PetNameLogic.LIMITS.rate -- requests a second that reach the name checks ...
PetNames.BURST = PetNameLogic.LIMITS.burst -- ... with this burst
PetNames.LOAD_FAILS = 3 -- consecutive filter failures that end a load pass
PetNames.LOAD_RETRIES = 2 -- further load passes after a failed one ...
PetNames.LOAD_RETRY_SECONDS = 60 -- ... this far apart
PetNames.LOG_EVERY = 10 -- s: at most one log line per player for dropped (rate) requests

-- The remote's argument specs (Net/Contracts: a uid of at most ExhibitLogic.UID_MAX bytes, a name of at
-- most PetNameLogic.MAX_BYTES, "" allowed; Guard refuses others quietly as "args" and logs them).
PetNames.SPECS = Contracts.get(PetNames.REMOTE).args :: { Validate.Spec }

type Session = {
	profile: any, -- the profile table these names belong to (a QA reload replaces it)
	shown: { [string]: string }, -- pet uid -> filtered nickname shown this session
	cache: { [string]: string }, -- the owner's sanitized text -> its filtered string (texts records hold)
	busy: boolean, -- a rename is waiting for the filter
	loads: number, -- load passes run
	loggedAt: number, -- os.clock() of the last rate-drop log line
	dropped: number, -- rate drops since that line
}

local sessions: { [Player]: Session } = {}

-- The filter (yields). Studio engine tests may swap it (`setFilterForTests`); never from a client.
type Filter = (player: Player, text: string) -> string

local function engineFilter(player: Player, text: string): string
	local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
	return result:GetNonChatStringForBroadcastAsync()
end

local filterFn: Filter = engineFilter

function PetNames.setFilterForTests(fn: Filter?)
	assert(RunService:IsStudio(), "PetNames.setFilterForTests is Studio-only")
	filterFn = fn or engineFilter
end

-- The broadcast-filtered text, or nil and "name filter" (logged; the text itself is never logged).
function PetNames.filter(player: Player, text: string): (string?, string?)
	local ok, out = pcall(filterFn, player, text)
	if not ok or type(out) ~= "string" then
		warn(`[PetNames] filter failed for {player.Name}: {if ok then "no string" else tostring(out)}`)
		return nil, "name filter"
	end
	return out, nil
end

-- This player's session for the current profile (a new one after a QA reload); nil before a load.
local function sessionFor(player: Player): Session?
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	local s = sessions[player]
	if s and s.profile == profile then
		return s
	end
	local made: Session =
		{ profile = profile, shown = {}, cache = {}, busy = false, loads = 0, loggedAt = 0, dropped = 0 }
	sessions[player] = made
	return made
end

-- The filtered text for the owner's `text`: this session's earlier answer, else a filter call.
local function filtered(player: Player, s: Session, text: string): string?
	local known = s.cache[text]
	if known ~= nil then
		return known
	end
	local out = PetNames.filter(player, text)
	if out ~= nil then
		s.cache[text] = out
	end
	return out
end

-- Keeps only the filtered strings of texts a current record holds as its nickname (Codex audit A11:
-- every distinct rename stayed cached until the player left). Runs after each rename (at most one a
-- second per player) and at the end of a load pass; a cached text that a record still holds keeps its
-- entry, so evolution and reloads still find it without a filter call.
local function pruneCache(s: Session)
	local used: { [string]: boolean } = {}
	local pets = s.profile.pets
	if type(pets) == "table" then
		for _, rec in pets do
			if type(rec) == "table" and type(rec.nk) == "string" then
				used[rec.nk] = true
			end
		end
	end
	for text in s.cache do
		if not used[text] then
			s.cache[text] = nil
		end
	end
end

-- Entries in this player's filter cache (engine tests: audit A11).
function PetNames.cacheSize(player: Player): number
	local s = sessions[player]
	local n = 0
	if s then
		for _ in s.cache do
			n += 1
		end
	end
	return n
end

-- The filtered nickname of a pet this session, or nil (none, not filtered yet, or the filter failed).
function PetNames.shown(player: Player, uid: string): string?
	local s = sessions[player]
	if not s or s.profile ~= PlayerData.get(player) then
		return nil
	end
	return s.shown[uid]
end

-- Tells the owner's client and every client (pen and follower tags) about changed names.
local function publish(player: Player, changed: { [string]: string | boolean })
	if next(changed) ~= nil then
		Net.event("PetsSync"):FireClient(player, "names", changed)
	end
	Exhibit.refresh(player)
end

-- Filters the stored nicknames of a loaded profile: the follower and the pets on show first (their
-- names are published as soon as they are known), then the rest, sequentially (one call per distinct
-- text). Stops when the player leaves or the profile is replaced, and after LOAD_FAILS failures in a
-- row (tried again later, LOAD_RETRIES times).
local function loadNames(player: Player)
	local s = sessionFor(player)
	if not s then
		return
	end
	local profile = s.profile
	s.loads += 1
	local first: { string } = {}
	local seen: { [string]: boolean } = {}
	local function want(id: any)
		local rec = if type(id) == "string" then profile.pets[id] else nil
		if type(rec) == "table" and type(rec.nk) == "string" and rec.nk ~= "" and not seen[id] then
			seen[id] = true
			table.insert(first, id)
		end
	end
	for _, id in profile.followers do -- rev 60: every follower's tag
		want(id)
	end
	for slot = 1, ExhibitLogic.MAX_SLOTS do
		want(profile.exhibit[tostring(slot)])
	end
	local priority = #first
	local rest: { string } = {}
	for id in profile.pets do
		if not seen[id] then
			table.insert(rest, id)
		end
	end
	table.sort(rest)
	for _, id in rest do
		want(id)
	end
	local batch: { [string]: string | boolean } = {}
	local fails = 0
	local unfinished = false
	for i, id in first do
		if sessions[player] ~= s or PlayerData.get(player) ~= profile then
			return
		end
		local rec = profile.pets[id]
		local text = if type(rec) == "table" then rec.nk else nil
		if type(text) == "string" and text ~= "" and s.shown[id] == nil then
			local out = filtered(player, s, text)
			fails = if out then 0 else fails + 1
			unfinished = unfinished or out == nil -- this name stays hidden until a later pass
			-- a rename or release while the filter ran wins
			if out and profile.pets[id] == rec and rec.nk == text and s.shown[id] == nil then
				s.shown[id] = out
				batch[id] = out
			end
			if fails >= PetNames.LOAD_FAILS then
				break
			end
		end
		if i == priority then
			publish(player, batch)
			batch = {}
		end
	end
	if sessions[player] ~= s then
		return
	end
	pruneCache(s)
	publish(player, batch)
	if unfinished and s.loads <= PetNames.LOAD_RETRIES then
		warn(`[PetNames] {player.Name}: some names stay hidden (filter failed); trying again later`)
		task.delay(PetNames.LOAD_RETRY_SECONDS, function()
			if sessions[player] == s then
				loadNames(player)
			end
		end)
	end
end

-- A refusal with a reason Guard keeps quiet (no toast, no log line there): logged here.
local function quiet(player: Player, reason: string): (boolean, string)
	print(`ActionRejected {PetNames.REMOTE} {reason} ({player.Name})`)
	return false, reason
end

-- A rename request (also called directly by the engine tests). Returns (ok, reason?).
function PetNames.rename(player: Player, uid: any, name: any): (boolean, string?)
	local s = sessionFor(player)
	if not s then
		return quiet(player, "stale")
	end
	local paused = KillSwitch.refusal("rename")
	if paused then
		return false, paused
	end
	if not RateLimit.allow(player, PetNames.ACCEPT_KEY, PetNames.RATE, PetNames.BURST) then
		return false, "cooldown"
	end
	if not ExhibitLogic.isUid(uid) then
		return false, "not owned"
	end
	local clean, why = PetNameLogic.sanitize(name)
	if clean == nil then
		return false, why or PetNameLogic.INVALID
	end
	local profile = s.profile
	local rec = profile.pets[uid]
	if type(rec) ~= "table" then
		return false, "not owned"
	end
	if Pets.isTradeLocked(player, uid) then
		return false, "in trade"
	end
	if s.busy then
		return false, "renaming"
	end
	local current = if type(rec.nk) == "string" then rec.nk else ""
	if clean == current and (clean == "" or s.shown[uid] ~= nil) then
		Net.event("Notify"):FireClient(player, "petRename", { id = uid, name = s.shown[uid] or "" })
		return true -- nothing to change (no filter call)
	end
	local out = ""
	if clean ~= "" then
		s.busy = true
		local answer, reason = PetNames.filter(player, clean) -- a new request is always filtered
		s.busy = false
		if answer == nil then
			return false, reason
		end
		-- the filter yielded: the player, the profile and the pet must still be the same
		if sessions[player] ~= s or PlayerData.get(player) ~= profile then
			return quiet(player, "stale")
		end
		if profile.pets[uid] ~= rec then
			return false, "not owned"
		end
		if Pets.isTradeLocked(player, uid) then
			return false, "in trade"
		end
		s.cache[clean] = answer
		out = answer
	end
	if clean == "" then
		rec.nk = nil
		s.shown[uid] = nil
	else
		rec.nk = clean
		s.shown[uid] = out
	end
	pruneCache(s) -- the old name goes unless another pet still holds it (audit A11)
	Sync.petUpdated(player, rec)
	publish(player, { [uid] = if clean == "" then false else out })
	Net.event("Notify"):FireClient(player, "petRename", { id = uid, name = out })
	return true
end

-- An evolution result carries an input's nickname (Pets.evolve, PetNameLogic.evolvedName): show it.
-- The cache hit returns before Pets.evolve republishes the pen (hooks start synchronously).
local function onGranted(player: Player, record: any)
	local text = if type(record) == "table" then record.nk else nil
	if type(text) ~= "string" or text == "" then
		return
	end
	local s = sessionFor(player)
	if not s then
		return
	end
	local out = filtered(player, s, text)
	if out == nil or sessions[player] ~= s then
		return
	end
	if s.profile.pets[record.id] == record and record.nk == text then
		s.shown[record.id] = out
		publish(player, { [record.id] = out })
	end
end

function PetNames.start()
	Exhibit.setNameLookup(PetNames.shown)
	Guard.on("PetRename", function(player, uid, name)
		return PetNames.rename(player, uid, name)
	end)
	-- the coarse cap's drops are quiet in Guard: one line per player every LOG_EVERY seconds
	Guard.onReject(function(player: Player, remote: string, reason: string, count: number)
		if remote ~= PetNames.REMOTE or reason ~= "rate" then
			return
		end
		local s = sessions[player]
		if not s then
			return
		end
		s.dropped += count -- Guard aggregates rate drops (audit A9)
		local now = os.clock()
		if now - s.loggedAt >= PetNames.LOG_EVERY then
			print(`ActionRejected {PetNames.REMOTE} rate x{s.dropped} ({player.Name})`)
			s.loggedAt = now
			s.dropped = 0
		end
	end)
	PlayerData.onLoaded(function(player: Player)
		loadNames(player)
	end)
	Pets.onGranted(function(player: Player, record: any)
		onGranted(player, record)
	end)
	Pets.onRemoved(function(player: Player, uid: string)
		local s = sessions[player]
		if s then
			s.shown[uid] = nil
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
end

return PetNames
