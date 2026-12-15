--!strict
-- Comet announcements on the client (GAME_SPEC §11 comet blocks, SOC-02). Systems/Comets sends WorldFx
-- "comet" once per state; each becomes one plain toast (HudController.toast, the
-- weather's and festival's banner): "A comet landed in <zone>!", "<name> claimed the comet!",
-- "The comet faded". The comet block itself carries a light column (RareBeaconController).
-- Rev 110: { state = "falling", from, to, at } plays the comet's fall and impact (Effects/CometFall)
-- from the server's clock, so every client sees it land at the same moment; the "landed" toast comes
-- with the impact. Low effects (Settings) draws the light version.
-- Spec rev 158 (owner 2026-12-09): the server sends every comet state only to players who have the comet's
-- zone (Systems/Comets, Logic/EventGate), so a player without it sees no fall and gets no toast.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local HudController = require(script.Parent.HudController)
local SettingsController = require(script.Parent.SettingsController)
local CometFall = require(script.Parent.Parent.Effects.CometFall)

local CometController = {}
CometController.order = 28

local T = UiText.comet
local NAME_MAX = 16

-- The toast text for one announcement (nil = not a comet announcement it knows) and whether it is the
-- good news (the landing).
function CometController.text(payload: any): (string?, boolean)
	if type(payload) ~= "table" then
		return nil, false
	end
	if payload.state == "landed" then
		local b = Biomes.byId[payload.zone :: any]
		if not b then
			return nil, false
		end
		return string.format(T.landed, b.name), true
	elseif payload.state == "claimed" then
		if type(payload.name) ~= "string" or payload.name == "" then
			return nil, false
		end
		return string.format(T.claimed, ShopLogic.shortName(payload.name, NAME_MAX)), false
	elseif payload.state == "faded" then
		return T.faded, false
	end
	return nil, false
end

-- The fall of a "falling" announcement: sky point, impact point and the impact's server time (nil when
-- the payload is not a valid fall).
function CometController.fall(payload: any): (Vector3?, Vector3?, number?)
	if type(payload) ~= "table" or payload.state ~= "falling" then
		return nil, nil, nil
	end
	local from, to, at = payload.from, payload.to, payload.at
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" or type(at) ~= "number" or at ~= at then
		return nil, nil, nil
	end
	return from, to, at
end

function CometController.init()
	Net.event("WorldFx").OnClientEvent:Connect(function(kind: any, payload: any)
		if kind ~= "comet" then
			return
		end
		local from, to, at = CometController.fall(payload)
		if from and to and at then
			-- Low effects and the Camera shake setting (rev 110: the shake follows it, as the beam's does)
			CometFall.play(
				from,
				to,
				at,
				SettingsController.shown("lowFx") == true,
				SettingsController.shown("cameraShake") ~= false
			)
			return
		end
		local text, good = CometController.text(payload)
		if text then
			HudController.toast(text, if good then "good" else "info")
		end
	end)
end

function CometController.start(_snapshot: { [string]: any }) end

return CometController
