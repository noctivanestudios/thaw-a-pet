--!strict
-- Player settings (GAME_SPEC §4 Audio, §8): Music, SFX and UI volume (0..1), Low effects,
-- Trade requests (rev 11), Camera shake (the thaw shake, 2026-12-04), Helpers on my blocks (R31,
-- ZON-07) and the Pets panel's Active on top (spec rev 133), stored in the profile so they persist between
-- sessions (CORE-11).

local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Validate = require(script.Parent.Parent.Net.Validate)
local Guard = require(script.Parent.Parent.Net.Guard)
local Sync = require(script.Parent.Sync)

local Settings = {}

local VOLUME_KEYS = { music = true, sfx = true, ui = true }
local TOGGLE_KEYS: { [string]: boolean } = { lowFx = true, tradeRequests = true, cameraShake = true }
-- ZON-07 (R31, rev 39): Settings -> Helpers on my blocks (co-thaw helpers; Systems/Ice reads it)
TOGGLE_KEYS.helpers = true
-- spec rev 133 (FOL-06): the Pets panel's Active on top (its Builds step sets it; the grid order only)
TOGGLE_KEYS.pinActive = true

local changed: { (Player, string, any) -> () } = {}

-- Systems that react to a setting (the trade system cancels pending invites when requests go Off).
function Settings.onChanged(fn: (Player, string, any) -> ())
	table.insert(changed, fn)
end

function Settings.apply(profile: any, key: any, value: any): (boolean, string?)
	if VOLUME_KEYS[key] then
		if not Validate.inRange(value, 0, 1) then
			return false, "args"
		end
		profile.settings[key] = math.round(value * 100) / 100
		return true
	elseif type(key) == "string" and TOGGLE_KEYS[key] then
		if not Validate.isBoolean(value) then
			return false, "args"
		end
		profile.settings[key] = value
		return true
	end
	return false, "args"
end

function Settings.start()
	-- Net/Contracts: 8 a second, burst 12; (key: a string of at most 24, value: a boolean or a finite number)
	Guard.on("SettingSet", function(player, key, value)
		local profile = PlayerData.get(player)
		if not profile then
			return false, "stale"
		end
		local ok, reason = Settings.apply(profile, key, value)
		if ok then
			Sync.markDirty(player)
			for _, fn in changed do
				task.spawn(fn, player, key, profile.settings[key])
			end
		end
		return ok, reason
	end)
end

return Settings
