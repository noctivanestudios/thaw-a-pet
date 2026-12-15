-- Run on one idle, muted, unpublished mock client after the HUD has loaded.
-- Use a disposable LocalScript in PlayerScripts so requires share the running
-- controller cache. A command bar require can have its own cache.
-- Drive real attribute callbacks and observe the chip and toast sinks. All
-- overrides are client local and restored even when an assertion fails.
assert(game:GetService("RunService"):IsStudio() and game.PlaceId == 0 and game.GameId == 0)
assert(not workspace:GetAttribute("CoreIceLive") and not workspace:GetAttribute("CoreIceSoon"))
local controllers = game.Players.LocalPlayer.PlayerScripts.Client.Controllers
local hud = require(controllers.HudController)
local beam = require(controllers.BeamController)
local ui = require(game.ReplicatedStorage.Shared.Config.UiText)
local clock = require(game.ReplicatedStorage.Shared.Logic.CoreIceLogic)
local toast, chip, focus = hud.toast, hud.setChip, beam.focusPart
local original = workspace:GetAttribute("CoreIceNext")
assert(original and original - workspace:GetServerTimeNow() > 30 and not focus())
local part = Instance.new("Part")
local count, clocks, wrong = 0, 0, 0
local ok, err = pcall(function()
	local at = workspace:GetServerTimeNow()
	part:SetAttribute("Kind", "great")
	part:SetAttribute("ThawEndsAt", at + 213)
	beam.focusPart = function()
		return part
	end
	hud.toast = function(text, ...)
		if text == ui.coreIceSoon then
			count += 1
		else
			toast(text, ...)
		end
	end
	hud.setChip = function(id, text, sub, ...)
		if id == "coreIce" then
			clocks += 1
			local expected = clock.countdown(at + 213 - workspace:GetServerTimeNow())
			if sub ~= ui.greatIce.name or text ~= expected then
				wrong += 1
			end
		else
			chip(id, text, sub, ...)
		end
	end
	workspace:SetAttribute("CoreIceNext", nil)
	workspace:SetAttribute("CoreIceSoon", at + 20)
	task.wait(1.3)
	assert(count == 1 and clocks >= 2 and wrong == 0, "lost announcement or focused countdown")
	workspace:SetAttribute("CoreIceNext", at + 20)
	workspace:SetAttribute("CoreIceSoon", nil)
	task.wait(0.1)
	workspace:SetAttribute("CoreIceSoon", at + 21)
	task.wait(0.7)
	assert(count == 2 and wrong == 0, "duplicate or missed new event")
end)
beam.focusPart, hud.toast, hud.setChip = focus, toast, chip
workspace:SetAttribute("CoreIceSoon", nil)
workspace:SetAttribute("CoreIceNext", original)
part:Destroy()
assert(ok, err)
return { toasts = count, clocks = clocks, wrong = wrong }
