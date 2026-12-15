--!strict
-- Client bootstrap (GAME_SPEC §4). Controllers are ModuleScripts in Controllers/ with an optional
-- `order` (lower first), `init()` (before the first profile snapshot: connect listeners) and
-- `start(snapshot)` (after it). The client never decides outcomes; it shows server state and sends
-- intent. It also raises the join readiness signal (the LocalPlayer's `JoinReady` attribute, spec
-- rev 131) that lifts the join cover from ReplicatedFirst.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local JoinRules = require(ReplicatedFirst:WaitForChild("JoinRules"))

local player = Players.LocalPlayer

-- Join readiness (GAME_SPEC §8 Join cover, spec rev 131, JOIN-01): the one client signal the join
-- cover (ReplicatedFirst/JoinCover) waits for. The LocalPlayer's `JoinReady` attribute
-- (JoinRules.ATTRIBUTE) turns true once, when every JoinRules.CONDITIONS entry holds: `snapshot` (the
-- first profile snapshot arrived and every controller started), `character` (spawned, with its root
-- part), `streamed` (game:IsLoaded(), and with StreamingEnabled the area around the spawn requested
-- with Player:RequestStreamAroundAsync, which returns when it has streamed in or after
-- JoinRules.STREAM_TIMEOUT) and `hud` (HudController laid out for the real frame and still for
-- JoinRules.SETTLE, its images preloaded or JoinRules.PRELOAD_CAP passed). The cover lifts on it or
-- after JoinRules.TIMEOUT. A client attribute: it does not replicate and decides nothing.
local join = JoinRules.newConditions()
local joinStarted = os.clock()

-- The cover starts before Shared or any controller is guaranteed to exist.
-- Its actual lift reason is the only deadline. A later bootstrap clock can
-- miss a timeout when readiness lands just after the cover has disappeared.
local function onLift()
	if player:GetAttribute(JoinRules.LIFTED_ATTRIBUTE) == "timeout" then
		local missing = JoinRules.missing(join)
		local waiting = if #missing > 0 then table.concat(missing, ", ") else JoinRules.ATTRIBUTE
		warn(`[client] join cover timed out waiting on: {waiting}`)
	end
end
if player:GetAttribute(JoinRules.LIFTED_ATTRIBUTE) ~= nil then
	onLift()
else
	player:GetAttributeChangedSignal(JoinRules.LIFTED_ATTRIBUTE):Once(onLift)
end

-- the character and the world around it, while the snapshot is fetched
task.spawn(function()
	local character = player.Character or player.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", JoinRules.TIMEOUT)
	join.character = root ~= nil
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if root and root:IsA("BasePart") and Workspace.StreamingEnabled then
		local ok, err = pcall(function()
			player:RequestStreamAroundAsync(root.Position, JoinRules.STREAM_TIMEOUT)
		end)
		if not ok then
			warn(`[client] join: RequestStreamAroundAsync failed: {err}`)
		end
	end
	join.streamed = true
end)

-- Local QA silence before any controller (Effects/SilentSession: an opted-in Studio file place holds
-- every sound at Volume 0 from here on; anywhere else it does nothing).
require(script:WaitForChild("Effects"):WaitForChild("SilentSession"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local BootRetry = require(Shared:WaitForChild("Logic"):WaitForChild("BootRetry"))
local UiText = require(Shared:WaitForChild("Config"):WaitForChild("UiText"))

type Controller = {
	order: number?,
	init: (() -> ())?,
	start: ((snapshot: { [string]: any }) -> ())?,
}

-- One controller that fails to load, init or start must not stop the others (2026-12-08: a controller
-- that did not compile stopped the whole client: no HUD, no weather). Each step runs protected; a
-- failure warns with the controller's name and a traceback, and that controller sits out the later steps.
local function attempt(name: string, step: string, fn: (...any) -> ...any, ...: any): (boolean, any)
	local ok, result = xpcall(fn, function(err)
		return debug.traceback(tostring(err), 2)
	end, ...)
	if not ok then
		warn(`[client] {name} failed to {step}: {result}`)
	end
	return ok, result
end

local controllers: { { name: string, mod: Controller } } = {}
for _, m in script:WaitForChild("Controllers"):GetChildren() do
	if m:IsA("ModuleScript") then
		local ok, mod = attempt(m.Name, "load", require, m)
		if ok then
			table.insert(controllers, { name = m.Name, mod = mod :: any })
		end
	end
end
table.sort(controllers, function(a, b)
	local oa, ob = a.mod.order or 100, b.mod.order or 100
	if oa ~= ob then
		return oa < ob
	end
	return a.name < b.name
end)

local failedInit: { [string]: boolean } = {}
for _, c in controllers do
	if c.mod.init and not attempt(c.name, "init", c.mod.init) then
		failedInit[c.name] = true
	end
end

local hudImages = false -- the HUD's images are preloaded (or the cap passed)

local function controller(name: string): any
	for _, c in controllers do
		if c.name == name then
			return c.mod
		end
	end
	return nil
end

-- the HUD's images (the pad's glyph art and the like) once every controller has started, capped
local function preloadHud()
	task.delay(JoinRules.PRELOAD_CAP, function()
		hudImages = true
	end)
	local list: { Instance } = {}
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, name in { "Hud", "HudTop" } do
		local g = if playerGui then playerGui:FindFirstChild(name) else nil
		if g then
			for _, d in g:GetDescendants() do
				if d:IsA("ImageLabel") or d:IsA("ImageButton") then
					table.insert(list, d)
				end
			end
		end
	end
	if #list > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end
	hudImages = true
end

task.spawn(function()
	local hud = controller("HudController")
	while true do
		if hud and type(hud.layoutState) == "function" then
			local real, since = hud.layoutState()
			join.hud = hudImages and JoinRules.hudSettled(real, since)
		else
			join.hud = hudImages -- no HUD controller: nothing to wait for
		end
		if JoinRules.ready(join) then
			player:SetAttribute(JoinRules.ATTRIBUTE, true)
			print(`[client] join ready after {string.format("%.2f", os.clock() - joinStarted)} s`)
			return
		end
		task.wait(JoinRules.POLL)
	end
end)

-- The small "Reconnecting" chip in the HUD's top strip (HudController.setChip; nil hides it).
local function setReconnecting(on: boolean)
	for _, c in controllers do
		local hud = c.mod :: any
		if c.name == "HudController" and type(hud.setChip) == "function" then
			pcall(hud.setChip, "reconnect", if on then UiText.reconnecting else nil, nil, "Snow")
		end
	end
end

-- The first snapshot: the server answers once the profile is loaded (a failed load kicks). Codex audit
-- 2026-12-04 P3: never give up; a bounded backoff (Logic/BootRetry) and one quiet chip while it fails.
local snapshot: { [string]: any }
local failures = 0
while true do
	local ok, result = pcall(function()
		return Net.func("GetProfile"):InvokeServer()
	end)
	if ok and type(result) == "table" then
		snapshot = result
		break
	end
	failures += 1
	if BootRetry.log(failures) then
		warn(`[client] no profile snapshot yet ({failures} tries): {if ok then "no answer" else tostring(result)}`)
	end
	if BootRetry.showChip(failures) then
		setReconnecting(true)
	end
	task.wait(BootRetry.delay(failures, math.random()))
end
if failures > 0 then
	setReconnecting(false)
end

local failed = 0
for _, c in controllers do
	local skip = failedInit[c.name] == true -- a controller whose init failed does not start
	if skip or (c.mod.start and not attempt(c.name, "start", c.mod.start, snapshot)) then
		failed += 1
	end
end
join.snapshot = true
task.spawn(preloadHud)
if failed > 0 then
	warn(`[client] ready with {failed} of {#controllers} controllers failed (see the warnings above)`)
else
	print(`[client] ready ({#controllers} controllers)`)
end
