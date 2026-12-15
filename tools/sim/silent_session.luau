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
function game:GetService(id)
	return if id == "ReplicatedFirst" then first else service
end
function service:IsStudio()
	return self.studio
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
print(cases, "session cases, 0 source creations for SFX, preload, feedback and music")
