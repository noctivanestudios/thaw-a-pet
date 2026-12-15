--!nocheck
-- Offline. Test the actual source entry points before starting the local Studio QA place.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local function load(path, env)
	return luau.load(fs.readFile("src/client/" .. path .. ".luau"), { environment = env })()
end

local first = {}
local game = { GameId = 0, PlaceId = 0 }
local service = {
	WaitForChild = function()
		return { Config = {}, Logic = {} }
	end,
}
-- the client's muted containers (a fake Instance tree: sounds and their Volume signals)
local roots = {}
function game:GetService(id)
	return if id == "ReplicatedFirst" then first elseif service.client and roots[id] then roots[id] else service
end
function game:IsLoaded()
	return true
end
function service:IsStudio()
	return self.studio
end
function service:IsClient()
	return self.client
end
function first:FindFirstChild(name)
	return name == "ScratchSilence" and self.marker or nil
end
function first:GetAttribute(name)
	return name == "ScratchSilence" and self.ready or nil
end

local cases = 0
for _, studio in { false, true } do
	for _, place in { 0, 1 } do
		for _, universe in { 0, 1 } do
			for _, marker in { false, true } do
				for _, ready in { false, true } do
					service.studio, game.PlaceId, game.GameId = studio, place, universe
					first.marker, first.ready = marker, ready
					local mute = load("Effects/SilentSession", { game = game })
					assert(mute == (studio and place == 0 and universe == 0 and (marker or ready)))
					cases += 1
				end
			end
		end
	end
end

-- Force a verified sound and a playable theme even when ready() would filter them.
local made = 0
local effects = { SilentSession = {} }
local bank = {
	test = { verified = true, id = 1, length = 1, volume = 1 },
	music = {},
	eventMusic = function()
		return "test"
	end,
}
local env = {
	game = game,
	script = { Parent = effects },
	require = function(m)
		return if m == effects.SilentSession then true else bank
	end,
	Instance = {
		new = function()
			made += 1
			error("unexpected playback source")
		end,
	},
	task = {
		spawn = function(fn)
			fn()
		end,
	},
}
local sfx = load("Effects/Sfx", env)
assert(sfx.play("test") == nil)
local audio = load("Effects/FeedbackAudio", env)
audio.preload({ "test" })
assert(audio.play("test") == nil)
env.script.Parent = { Parent = { Effects = effects } }
local music = load("Controllers/FeedbackMusicController", env)
music.setEvent("comet", true)
assert(music.current() == nil)
assert(made == 0, "a playback source was attempted despite silence")

-- QA 2026-12-15: on a silent client every Sound and AudioPlayer is held at Volume 0, the ones there
-- before the guard runs, the ones made later (the default character sounds at 0.65) and any raise.
local function signal()
	local fns = {}
	return {
		Connect = function(_, fn)
			table.insert(fns, fn)
		end,
		fire = function(...)
			for _, fn in fns do
				fn(...)
			end
		end,
	}
end
local function sound(class, volume)
	local changed = signal()
	local obj = { class = class, changed = changed }
	local proxy = setmetatable({}, {
		__index = function(_, k)
			if k == "Volume" then
				return obj.volume
			elseif k == "IsA" then
				return function(_, c)
					return c == obj.class
				end
			elseif k == "GetPropertyChangedSignal" then
				return function()
					return changed
				end
			end
			return nil
		end,
		__newindex = function(_, k, v)
			assert(k == "Volume")
			local old = obj.volume
			obj.volume = v
			if old ~= v then
				changed.fire()
			end
		end,
	})
	obj.volume = volume
	return proxy
end
local early = sound("Sound", 0.5)
local part = { IsA = function()
	return false
end }
local function fill()
	for _, id in { "Workspace", "SoundService", "Players", "ReplicatedStorage", "Lighting" } do
		roots[id] = {
			DescendantAdded = signal(),
			GetDescendants = function()
				return if id == "SoundService" then { early, part } else {}
			end,
		}
	end
	first.DescendantAdded = signal()
	first.GetDescendants = function()
		return {}
	end
end
fill()
service.studio, service.client, game.PlaceId, game.GameId = true, true, 0, 0
first.marker, first.ready = true, false
assert(load("Effects/SilentSession", { game = game }) == true)
assert(early.Volume == 0, "a sound made before the guard kept its volume")
local running = sound("Sound", 0.65)
roots.Workspace.DescendantAdded.fire(running)
local player = sound("AudioPlayer", 1)
roots.SoundService.DescendantAdded.fire(player)
roots.Workspace.DescendantAdded.fire(part)
assert(running.Volume == 0 and player.Volume == 0, "a later source is audible")
running.Volume = 0.65
early.Volume = 0.3
assert(running.Volume == 0 and early.Volume == 0, "a raised volume stayed")
-- the same client in a published place, or without the flag, touches nothing
for _, case in { { place = 1, marker = true }, { place = 0, marker = false } } do
	fill()
	game.PlaceId, first.marker = case.place, case.marker
	local loud = sound("Sound", 0.65)
	assert(load("Effects/SilentSession", { game = game }) == false)
	roots.Workspace.DescendantAdded.fire(loud)
	assert(loud.Volume == 0.65, "a sound was muted outside a silent session")
end
print(cases, "session cases, 0 source creations for SFX, preload, feedback and music; client mute holds")
