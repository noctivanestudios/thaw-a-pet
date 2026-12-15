--!strict
-- Audio groups (GAME_SPEC §4 Audio, CORE-11): SoundService.Music / SFX / UI SoundGroups (declared in
-- default.project.json) take their volume from the player's saved settings. Volumes are local to
-- this client; the server only stores the numbers. `preview` applies a value at once while the
-- player changes it, before the server confirms.

local SoundService = game:GetService("SoundService")

local ProfileController = require(script.Parent.ProfileController)

local AudioController = {}
AudioController.order = 3

local GROUPS: { [string]: string } = { music = "Music", sfx = "SFX", ui = "UI" }

function AudioController.group(key: string): SoundGroup?
	local name = GROUPS[key]
	if not name then
		return nil
	end
	return SoundService:FindFirstChild(name) :: SoundGroup?
end

function AudioController.preview(key: string, volume: number)
	local g = AudioController.group(key)
	if g then
		g.Volume = math.clamp(volume, 0, 1)
	end
end

local function apply()
	local settings = ProfileController.state.settings
	if type(settings) ~= "table" then
		return
	end
	for key in GROUPS do
		local v = settings[key]
		if type(v) == "number" then
			AudioController.preview(key, v)
		end
	end
end

function AudioController.init()
	for _, name in GROUPS do
		SoundService:WaitForChild(name, 10)
	end
end

function AudioController.start(_snapshot: { [string]: any })
	apply()
	ProfileController.onChanged(function(what)
		if what == "state" then
			apply()
		end
	end)
end

return AudioController
