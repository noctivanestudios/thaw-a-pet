--!strict
-- Loads, migrates and saves player profiles with ProfileStore (session-locked). Ported from RLT
-- (Systems/PlayerData) with its audit fixes:
-- * a failed load kicks; defaults are never used in place of real data (GAME_SPEC R17);
-- * the load deadline (100 s) stays above ProfileStore's session steal (~45 s) (RLT SRV-1);
-- * stored data is migrated on a copy, then reconciled, then sanitised (RLT SRV-6);
-- * Studio QA changes are rolled back to the tester's own data at the end of the session.
-- `forceSave` saves now and waits for the write, used by the trade commit (GAME_SPEC §4 Trade).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local Template = require(script.Parent.Template)
local Migrate = require(script.Parent.Migrate)
local Stores = require(script.Parent.Stores)

export type Profile = Template.Profile

local NAMES, IS_STUDIO, CHANNEL = Stores.current()
local LOAD_DEADLINE = 100
local QA_KEY = "_qaBackup"

local PlayerData = {}
PlayerData.BUSY_MESSAGE = "Your save is busy. Please rejoin in a minute."

-- Studio plays on ProfileStore.Mock (in-memory for the server's lifetime) unless the Workspace
-- attribute LiveDevData is true; then it uses the dev store, but only once ProfileStore has
-- confirmed DataStore access (Stores.mode; Codex audit 1.5): without access ProfileStore would
-- quietly keep the data in memory, so the first load says so loudly and switches to the explicit
-- mock instead. Live servers always use the store. A failed load still kicks (never a new profile).
local LIVE_DEV_DATA = IS_STUDIO and game:GetService("Workspace"):GetAttribute("LiveDevData") == true
local ACCESS_WAIT = 15 -- s the first Studio load waits for ProfileStore's DataStore access check
local USE_MOCK = Stores.mode(IS_STUDIO, LIVE_DEV_DATA, nil) == "mock"
local liveStore: any = ProfileStore.New(NAMES.profiles, Template)
local store: any = if USE_MOCK then liveStore.Mock else liveStore
local storeSettled = not (IS_STUDIO and LIVE_DEV_DATA) -- live servers and plain Studio know at once

-- The store sessions start on. Studio with LiveDevData waits (once, up to ACCESS_WAIT) for
-- ProfileStore's access check and admits live-data sessions only with access.
local function sessionStore(): any
	if storeSettled then
		return store
	end
	local deadline = os.clock() + ACCESS_WAIT
	while Stores.mode(true, true, ProfileStore.DataStoreState) == "wait" and os.clock() < deadline do
		task.wait(0.1)
	end
	if storeSettled then
		return store -- another load settled it while this one waited
	end
	storeSettled = true
	local state = ProfileStore.DataStoreState
	if Stores.mode(true, true, state) == "live" then
		print(`[PlayerData] LiveDevData: DataStore access confirmed, sessions use "{NAMES.profiles}"`)
	else
		USE_MOCK = true
		PlayerData.USE_MOCK = true
		store = liveStore.Mock
		warn(
			`[PlayerData] LiveDevData is on but this Studio session has no DataStore access (ProfileStore.DataStoreState = {tostring(
				state
			)}). NOTHING WILL BE SAVED: sessions use ProfileStore.Mock. Enable Studio API access (Game Settings > Security) or turn LiveDevData off.`
		)
	end
	return store
end

local profiles: { [Player]: any } = {}
-- Session-only delivery information. A retried initial snapshot sees the same summary.
local recoveredAtLoad: { [Player]: { keys: { string }, ids: { string } } } = {}
function PlayerData.recoveredVouchers(player: Player): { string }?
	local rows = recoveredAtLoad[player]
	return if rows then rows.keys else nil
end
function PlayerData.recoveredPurchaseIds(player: Player): { string }?
	local rows = recoveredAtLoad[player]
	return if rows then rows.ids else nil
end

local loadedCallbacks: { (Player, Profile) -> () } = {}
local releasingCallbacks: { (Player, Profile) -> () } = {}
local failNextLoad: { [number]: boolean } = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end
PlayerData.deepCopy = deepCopy

-- Only trusted, server-created review messages. Mock sessions never use the live port.
function PlayerData.sendReview(userId: number, message: any): boolean
	if
		type(message.act) ~= "table"
		or message.act.k ~= "freeze"
		or message.act.on ~= true
		or message.ch ~= PlayerData.CHANNEL
	then
		return false
	end
	for attempt = 1, 4 do
		local ok, delivered = pcall(function()
			return sessionStore():MessageAsync(Stores.profileKey(userId), message)
		end)
		if ok and delivered then
			return true
		end
		if attempt < 4 then
			task.wait(2 ^ (attempt - 1))
		end
	end
	warn("[PlayerData] review delivery failed", message.id)
	return false
end

function PlayerData.get(player: Player): Profile?
	local profile = profiles[player]
	return if profile then profile.Data :: Profile else nil
end

function PlayerData.sessionLoadCount(player: Player): number?
	local profile = profiles[player]
	return if profile and profile:IsActive() then profile.SessionLoadCount else nil
end

function PlayerData.isLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function PlayerData.onLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile.Data)
	end
end

function PlayerData.onReleasing(callback: (Player, Profile) -> ())
	table.insert(releasingCallbacks, callback)
end

-- Steps that settle a loaded profile before any system sees it (TRD-02: a pendingTrade is resolved
-- from the trade ledger). A step may yield; it returns (true) or (false, detail). A failed or erroring
-- step ends the session with the busy message (R17: never play on a save that is not settled).
export type ReadyStep = (Player, any) -> (boolean, string?)
local readySteps: { ReadyStep } = {}

-- Spec rev 164 (ADM-02): ProfileStore messages (ProfileStore:MessageAsync from the admin place) reach the
-- server that holds the session; Systems/AdminInbox applies them. The handler gets the player, the live
-- profile data, the message and `processed` (ProfileStore drops the message with the next save, in the
-- same write as the change, so a change is never applied twice).
export type MessageHandler = (Player, any, any, () -> ()) -> ()
local messageHandler: MessageHandler? = nil

function PlayerData.setMessageHandler(fn: MessageHandler)
	messageHandler = fn
end

function PlayerData.addReadyStep(step: ReadyStep)
	table.insert(readySteps, step)
end

local function runReleasing(player: Player, profile: any)
	for _, callback in releasingCallbacks do
		local ok, err = pcall(function()
			callback(player, profile.Data)
		end)
		if not ok then
			warn(`[PlayerData] releasing callback failed: {err}`)
		end
	end
end

local function restoreQA(player: Player, profile: any)
	local backup = profile.Data[QA_KEY]
	if type(backup) == "table" then
		profile.Data = backup
		print(`[PlayerData] {player.Name}: QA changes dropped, the progress from before QA is saved`)
	end
end

local function release(player: Player, keepQA: boolean?)
	local profile = profiles[player]
	if not profile then
		return
	end
	runReleasing(player, profile)
	profiles[player] = nil
	recoveredAtLoad[player] = nil
	if not keepQA then
		restoreQA(player, profile)
	end
	profile.Data.lastSeen = os.time()
	profile:EndSession()
end

local function reject(player: Player, profile: any, message: string, detail: string)
	warn(`[PlayerData] {player.Name} ({player.UserId}): {detail}`)
	profile:EndSession()
	if player.Parent == Players then
		player:Kick(message)
	end
end

local function loadPlayer(player: Player, keepQA: boolean?)
	local started = os.clock()
	local timedOut = false
	local forcedFail = failNextLoad[player.UserId] == true
	failNextLoad[player.UserId] = nil
	-- ProfileStore 1.0.3's Mock drops `params` (no Cancel), so the QA failure is applied here: the
	-- session is never started, exactly as when the real store gives up.
	local profile = if forcedFail
		then nil
		else sessionStore():StartSessionAsync(Stores.profileKey(player.UserId), {
			Cancel = function()
				if player.Parent ~= Players then
					return true
				end
				if os.clock() - started > LOAD_DEADLINE then
					timedOut = true
					return true
				end
				return false
			end,
		})
	if profile == nil then
		if player.Parent == Players then
			if timedOut then
				warn(`[PlayerData] load timed out after {LOAD_DEADLINE}s for {player.Name}`)
			end
			if forcedFail then
				warn(`[PlayerData] QA forced a failed load for {player.Name}`)
			end
			warn(`[PlayerData] kick {player.Name}: {PlayerData.BUSY_MESSAGE}`)
			player:Kick(PlayerData.BUSY_MESSAGE)
		end
		return
	end
	profile:AddUserId(player.UserId)

	local backup = (profile.Data :: any)[QA_KEY]
	if type(backup) == "table" and not keepQA then
		profile.Data = backup :: any
		warn(`[PlayerData] {player.Name}: QA changes left by an earlier session were dropped`)
	end

	local supported, reason = Migrate.supported(profile.Data)
	if not supported then
		reject(player, profile, "This server is out of date. Please rejoin.", reason or "unsupported profile")
		return
	end
	-- Migrate and sanitise a copy; the stored data is replaced only when both succeed, so a failure
	-- never saves a half-migrated profile when the session ends.
	local recovered: { string } = {}
	local purchaseIds: { string } = {}
	local ok, err = pcall(function()
		local migrated = deepCopy(profile.Data)
		Migrate.run(migrated)
		local repaired = Migrate.sanitize(migrated, recovered, purchaseIds)
		profile.Data = migrated
		profile:Reconcile()
		if #repaired > 0 then
			warn(`[PlayerData] repaired fields for {player.Name}: {table.concat(repaired, ", ")}`)
		end
	end)
	if not ok then
		reject(player, profile, "Your save could not be prepared. Please rejoin.", `migration failed: {err}`)
		return
	end
	for _, step in readySteps do
		local stepOk, passed, detail = pcall(step, player, profile.Data)
		if not stepOk or passed ~= true then
			reject(player, profile, PlayerData.BUSY_MESSAGE, `ready step failed: {if stepOk then detail else passed}`)
			return
		end
	end
	if not profile:IsActive() then
		reject(player, profile, PlayerData.BUSY_MESSAGE, "session ended while the save was settled")
		return
	end

	profile.OnSessionEnd:Connect(function()
		if profiles[player] ~= profile then
			return
		end
		runReleasing(player, profile)
		profiles[player] = nil
		recoveredAtLoad[player] = nil
		if player.Parent == Players then
			player:Kick(
				if ProfileStore.IsClosing
					then "The server is restarting. Please rejoin."
					else "Your save session ended (joined from another server?). Please rejoin."
			)
		end
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	profiles[player] = profile
	if #recovered > 0 then
		recoveredAtLoad[player] = { keys = table.freeze(recovered), ids = table.freeze(purchaseIds) }
	end
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
	-- spec rev 164: messages are handled after every loaded callback ran (the systems know the player)
	task.defer(function()
		local handler = messageHandler
		if handler and profiles[player] == profile and profile:IsActive() then
			profile:MessageHandler(function(message: any, processed: () -> ())
				if profiles[player] == profile and profile:IsActive() then
					handler(player, profile.Data, message, processed)
				end
			end)
		end
	end)
end

local function onPlayerAdded(player: Player, keepQA: boolean?)
	local ok, err = xpcall(function()
		loadPlayer(player, keepQA)
	end, debug.traceback)
	if not ok then
		warn(`[PlayerData] loading {player.Name} failed: {err}`)
		local profile = profiles[player]
		profiles[player] = nil
		recoveredAtLoad[player] = nil
		if profile then
			profile:EndSession()
		end
		if player.Parent == Players then
			player:Kick("Your save could not be loaded. Please rejoin in a moment.")
		end
	end
end

-- Asks ProfileStore to save now without waiting (one UpdateAsync, queued per key by ProfileStore).
-- For player actions that change many records at once (bulk release, PET-01-AC3); callers rate
-- limit it. `saveRequests` counts the calls per session so engine tests can assert "saves once".
local saveRequests: { [Player]: number } = {}

function PlayerData.save(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	saveRequests[player] = (saveRequests[player] or 0) + 1
	profile:Save()
	return true
end

function PlayerData.saveRequests(player: Player): number
	return saveRequests[player] or 0
end

-- Saves the profile now and waits until the write finished. Returns false on timeout or when the
-- session is gone. ProfileStore fires OnAfterSave after each successful DataStore write.
function PlayerData.forceSave(player: Player, timeout: number): boolean
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	local done = false
	local conn = profile.OnAfterSave:Connect(function()
		done = true
	end)
	local ok = pcall(function()
		profile:Save()
	end)
	if not ok then
		conn:Disconnect()
		return false
	end
	local deadline = os.clock() + timeout
	while not done and os.clock() < deadline and profile:IsActive() do
		task.wait(0.05)
	end
	conn:Disconnect()
	return done
end

-- SHP-01: saves now and waits for a finished write whose stored data passes `confirm` (OnAfterSave
-- hands over the data that was written). Unlike forceSave, an auto-save that was already running
-- when the caller changed the profile cannot confirm it. False on timeout, when the session ended
-- or when Studio QA made this save fail (failNextSaveForQA).
local failNextSave: { [number]: boolean } = {}

function PlayerData.saveConfirmed(player: Player, timeout: number, confirm: (saved: any) -> boolean): boolean
	if failNextSave[player.UserId] then
		failNextSave[player.UserId] = nil
		warn(`[PlayerData] QA failed this save for {player.Name}`)
		return false
	end
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	local done = false
	local conn = profile.OnAfterSave:Connect(function(saved: any)
		if done then
			return
		end
		local ok, passed = pcall(confirm, saved)
		if ok and passed == true then
			done = true
		end
	end)
	local ok = pcall(function()
		profile:Save()
	end)
	if not ok then
		conn:Disconnect()
		return false
	end
	local deadline = os.clock() + timeout
	while not done and os.clock() < deadline and profile:IsActive() do
		task.wait(0.05)
	end
	conn:Disconnect()
	return done
end

function PlayerData.init()
	print(
		`[PlayerData] store "{NAMES.profiles}" channel={CHANNEL}{if IS_STUDIO then " (Studio)" else ""}{if USE_MOCK
			then " mock"
			elseif not storeSettled then " LiveDevData (live only with DataStore access)"
			else ""}`
	)
	ProfileStore.OnError:Connect(function(message: string, storeName: string, key: string)
		warn(`[PlayerData] DataStore error in {storeName}/{key}: {message}`)
	end)
	ProfileStore.OnOverwrite:Connect(function(storeName: string, key: string)
		warn(`[PlayerData] unreadable profile was overwritten: {storeName}/{key}`)
	end)
end

function PlayerData.start()
	if not Stores.isKnown(game.PlaceId, IS_STUDIO) then
		warn(`[PlayerData] place {game.PlaceId} is not listed in Data/Stores: players are turned away`)
		local function turnAway(player: Player)
			player:Kick("This server is not set up yet. Please try again later.")
		end
		for _, player in Players:GetPlayers() do
			turnAway(player)
		end
		Players.PlayerAdded:Connect(turnAway)
		return
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(function(player: Player)
		onPlayerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		release(player)
		saveRequests[player] = nil
	end)
	if IS_STUDIO then
		game:BindToClose(function()
			for player, profile in profiles do
				restoreQA(player, profile)
			end
		end)
	end
end

-- Studio QA helpers ---------------------------------------------------------------------------

function PlayerData.markQA(player: Player)
	assert(RunService:IsStudio(), "QA only")
	local profile = profiles[player]
	if profile and profile.Data[QA_KEY] == nil then
		profile.Data[QA_KEY] = deepCopy(profile.Data)
	end
end

function PlayerData.resetForQA(player: Player)
	assert(RunService:IsStudio(), "QA only")
	local profile = profiles[player]
	if not profile then
		return
	end
	local backup = profile.Data[QA_KEY]
	profile.Data = deepCopy(Template)
	profile.Data[QA_KEY] = backup
end

function PlayerData.reloadForQA(player: Player): Profile?
	assert(RunService:IsStudio(), "QA only")
	release(player, true)
	onPlayerAdded(player, true)
	return PlayerData.get(player)
end

-- Makes this user's next saveConfirmed fail without writing (Studio only), to prove that a receipt
-- whose save fails grants nothing (SHP-01).
function PlayerData.failNextSaveForQA(userId: number)
	assert(RunService:IsStudio(), "QA only")
	failNextSave[userId] = true
end

-- Makes the next load of this user fail (Studio only), to prove the kick path.
function PlayerData.failNextLoadForQA(userId: number)
	assert(RunService:IsStudio(), "QA only")
	failNextLoad[userId] = true
end

PlayerData.NAMES = NAMES
PlayerData.CHANNEL = CHANNEL
PlayerData.IS_STUDIO = IS_STUDIO
PlayerData.USE_MOCK = USE_MOCK

return PlayerData
