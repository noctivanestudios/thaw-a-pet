--!strict
-- Area music (AUD-01; GAME_SPEC §4 Audio): a calm, cold, ambient loop per area (the lobby hub and each
-- biome, Config/FeedbackBank.music), chosen from ZoneLookController.area() once the camera has stayed
-- in an area for `settle` seconds, crossfaded with an equal-power curve (Logic/FeedbackLogic), and
-- ducked under big moments (FeedbackMusicController.duck). A live server event's theme
-- (FeedbackMusicController.setEvent; Core Ice, comets) replaces the area track where it plays. Every track plays in SoundService.Music, so
-- the Settings Music slider scales it; at 0 the track pauses. An unproven track (SoundBank `verified`
-- false) falls back to the hub's; with neither, the area is silent. Local and cosmetic only.
--
-- Each area keeps its own looped Sound (made on first use): leaving pauses it after the fade, coming
-- back resumes where it was. Per-frame work runs only while a fade or duck moves.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeedbackBank = require(Shared.Config.FeedbackBank)
local FeedbackLogic = require(Shared.Logic.FeedbackLogic)
local SoundBank = require(Shared.Config.SoundBank)

local FeedbackAudio = require(script.Parent.Parent.Effects.FeedbackAudio)
local ZoneLookController = require(script.Parent.ZoneLookController)

local silentSession = require(script.Parent.Parent.Effects.SilentSession)

local FeedbackMusicController = {}
FeedbackMusicController.order = 92

local M = FeedbackBank.music

type Track = { role: string, sound: Sound, base: number }

local tracks: { [string]: Track } = {}
local current: Track? = nil
local outgoing: Track? = nil
local fadeT = 0
local duckLevel = 1
local duckTarget = 1
local duckUntil = 0
local stepper: RBXScriptConnection? = nil
local pendingArea: string? = nil
local pendingToken = 0

local function track(role: string): Track?
	if silentSession then
		return nil
	end
	local existing = tracks[role]
	if existing then
		return existing
	end
	local entry = SoundBank[role]
	if not entry or not entry.verified then
		return nil
	end
	local ok, made = pcall(function(): Track
		local s = Instance.new("Sound")
		s.Name = "Music_" .. role
		s.SoundId = `rbxassetid://{entry.id}`
		s.Looped = true
		s.Volume = 0
		s.SoundGroup = FeedbackAudio.group("Music")
		s.Parent = SoundService
		return { role = role, sound = s, base = entry.volume }
	end)
	if not ok then
		return nil
	end
	tracks[role] = made
	return made
end

local function muted(): boolean
	local g = FeedbackAudio.group("Music")
	return g ~= nil and g.Volume < 0.01
end

local function step(dt: number)
	local busy = false
	-- duck toward its target (a short fade either way)
	local now = os.clock()
	if duckTarget < 1 and now >= duckUntil then
		duckTarget = 1
	end
	if duckLevel ~= duckTarget then
		local rate = dt / math.max(M.duckFade, 0.05)
		if duckLevel < duckTarget then
			duckLevel = math.min(duckTarget, duckLevel + rate)
		else
			duckLevel = math.max(duckTarget, duckLevel - rate)
		end
		busy = true
	end
	if duckTarget < 1 then
		busy = true -- hold until the duck ends
	end
	-- the crossfade (also a fade in from silence and a fade out to silence)
	local o, i = 0, 1
	if fadeT < M.fade then
		fadeT = math.min(fadeT + dt, M.fade)
		o, i = FeedbackLogic.crossfade(fadeT, M.fade)
		busy = fadeT < M.fade or busy
	end
	if outgoing then
		local out = outgoing :: Track
		if fadeT >= M.fade then
			pcall(function()
				out.sound:Pause()
				out.sound.Volume = 0
			end)
			outgoing = nil
		else
			out.sound.Volume = out.base * o * duckLevel
		end
	end
	if current then
		local cur = current :: Track
		cur.sound.Volume = cur.base * i * duckLevel
	end
	if not busy and stepper then
		stepper:Disconnect()
		stepper = nil
	end
end

local function run()
	if not stepper then
		stepper = RunService.Heartbeat:Connect(step)
	end
end

-- Switches to `role` (nil: silence) with a crossfade.
local function switchTo(role: string?)
	local nextTrack = if role then track(role) else nil
	if nextTrack == current then
		return
	end
	if outgoing then
		-- a fade in progress: the old outgoing stops now
		local out = outgoing :: Track
		pcall(function()
			out.sound:Pause()
			out.sound.Volume = 0
		end)
	end
	outgoing = current
	current = nextTrack
	fadeT = 0
	if current then
		local cur = current :: Track
		pcall(function()
			cur.sound.Volume = 0
			if cur.sound.IsPaused then
				cur.sound:Resume()
			elseif not cur.sound.IsPlaying and not muted() then
				cur.sound:Play()
			end
		end)
	end
	run()
end

-- AUD-01 event theme (Hooks agent): kind -> true (everywhere) or the area id where it plays
local live: { [string]: string | boolean } = {}
local settled: string? = nil -- the area the music last settled on

local function apply(area: string?)
	settled = area
	local role = FeedbackLogic.eventMusic(M.events, M.eventOrder, live, area, FeedbackAudio.ready)
		or FeedbackLogic.musicFor(M.tracks, M.fallback, area, FeedbackAudio.ready)
	switchTo(role)
end

-- The camera entered `area`: switch after it stays `settle` seconds (no flicker along a border).
local function onArea(area: string)
	pendingArea = area
	pendingToken += 1
	local token = pendingToken
	task.delay(M.settle, function()
		if token == pendingToken and pendingArea == area then
			apply(area)
		end
	end)
end

-- Lowers the music to FeedbackBank.music.duck for `seconds` (a big reveal, a festival), then back.
function FeedbackMusicController.duck(seconds: number)
	duckTarget = M.duck
	duckUntil = math.max(duckUntil, os.clock() + math.max(seconds, 0))
	run()
end

-- AUD-01 event theme: a server event of `kind` (FeedbackBank.music.events: "coreIce", "comet") is live
-- (`on`) or over. `area` limits its theme to one area ("hub" or a biome id, as ZoneLookController.area()
-- names them); nil plays it everywhere. The switch uses the same crossfade; an unproven track changes
-- nothing. Called by the event's client driver (COR-01 Core Ice chip driver, SOC-02 comet announcement).
function FeedbackMusicController.setEvent(kind: string, on: boolean, area: string?)
	if on then
		live[kind] = if area then area else true
	else
		live[kind] = nil
	end
	apply(settled)
end

-- The playing track's role (nil: silence), for tests and QA.
function FeedbackMusicController.current(): string?
	return if current then current.role else nil
end

function FeedbackMusicController.start(_snapshot: { [string]: any })
	apply(ZoneLookController.area())
	ZoneLookController.onChanged(onArea)
	-- the Music slider at 0 pauses the track (no streaming for nothing); back above 0 resumes it
	task.spawn(function()
		while true do
			task.wait(2)
			local cur = current
			if cur then
				pcall(function()
					if muted() and cur.sound.IsPlaying then
						cur.sound:Pause()
					elseif not muted() and not cur.sound.IsPlaying then
						if cur.sound.IsPaused then
							cur.sound:Resume()
						else
							cur.sound:Play()
						end
						run()
					end
				end)
			end
		end
	end)
end

return FeedbackMusicController
