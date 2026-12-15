--!strict
-- Sfx (rev 66 thaw feel): plays a sound by role from Config/SoundBank, in the SoundService.SFX group
-- (the player's Sound effects volume). Cosmetic only: every entry point is pcall-isolated and fails
-- inert, so a missing or unloadable sound never stops the thaw. Templates are built once; one-shots
-- are clones removed after their length.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundBank = require(ReplicatedStorage:WaitForChild("Shared").Config.SoundBank)

local silentSession = require(script.Parent.SilentSession)

local Sfx = {}

local TAIL = 0.5 -- seconds after a one-shot's length before its clone goes
local templates: { [string]: Sound } = {}

local function group(): SoundGroup?
	local g = SoundService:FindFirstChild("SFX")
	return if g and g:IsA("SoundGroup") then g else nil
end

local function template(role: string): Sound?
	if silentSession then
		return nil
	end
	local existing = templates[role]
	if existing then
		return existing
	end
	local entry = SoundBank[role]
	-- an id not proven in Studio (`verified` false: IsLoaded and a measured TimeLength) never plays
	if not entry or entry.verified ~= true then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "Sfx_" .. role
	sound.SoundId = `rbxassetid://{entry.id}`
	sound.Volume = entry.volume
	sound.Looped = entry.looped
	sound.SoundGroup = group()
	templates[role] = sound
	return sound
end

-- A new Sound for `role` under `parent` (a part for 3D sound; nil: SoundService, flat), not playing.
-- `pitchVary` is a half-range (0.1: 0.9x..1.1x).
function Sfx.make(role: string, parent: Instance?, pitchVary: number?): Sound?
	local ok, result = pcall(function(): Sound?
		local source = template(role)
		if not source then
			return nil
		end
		local clone = source:Clone()
		if pitchVary and pitchVary > 0 then
			clone.PlaybackSpeed = 1 + (math.random() * 2 - 1) * pitchVary
		end
		clone.Parent = parent or SoundService
		return clone
	end)
	return if ok then result else nil
end

-- Plays `role` once (or starts a loop: the caller stops it with Sfx.stop). Returns the Sound or nil.
function Sfx.play(role: string, parent: Instance?, pitchVary: number?, volumeScale: number?): Sound?
	local sound = Sfx.make(role, parent, pitchVary)
	if not sound then
		return nil
	end
	local ok = pcall(function()
		local entry = SoundBank[role]
		if volumeScale then
			sound.Volume = entry.volume * volumeScale
		end
		local start = entry.start or 0
		if start > 0 then
			sound.TimePosition = start -- Play starts from the last scripted TimePosition
		end
		sound:Play()
		if not entry.looped then
			Debris:AddItem(sound, math.max(entry.length - start, 0) / math.max(sound.PlaybackSpeed, 0.01) + TAIL)
		end
	end)
	if not ok then
		pcall(function()
			sound:Destroy()
		end)
		return nil
	end
	return sound
end

function Sfx.stop(sound: Sound?)
	if sound then
		pcall(function()
			sound:Stop()
			sound:Destroy()
		end)
	end
end

-- The bank's base volume for `role` (0 for an unknown role).
function Sfx.volume(role: string): number
	local entry = SoundBank[role]
	return if entry then entry.volume else 0
end

return Sfx
