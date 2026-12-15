--!strict
-- "While you were away" card (EXH-01-AC3). Shown when the server publishes AwayAt (a return after
-- >= 10 min with Coins in the collector): the stored amount and the cap. Owner 2026-12-04 removed
-- the "Walk to collector" button. A close button dismisses it; collecting hides it. No purchase
-- prompt. The store comes from the player attribute CollectorStored (Systems/Exhibit).
--
-- Spec rev 53 (owner: "this little window is quite small"): a `popup` tier window (UI/Dialog,
-- Logic/UiSizes) on the HUD's safe frame and scale, like the reveal card: 420 logical px
-- wide (300 screen px before), the shared title size, body and caption lines, a 48 px close button
-- 8 px from the corner. A resize rebuilds an open card for the new frame.
--
-- Studio full-matrix QA 2026-12-05 (P3): the card swallowed the next tap on a block. It is a notice
-- (Logic/FocusGate): the card takes no world input (only its close button takes its own taps) and it
-- hides in Thaw focus.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared.Theme)
local Format = require(Shared.Format)
local FocusGate = require(Shared.Logic.FocusGate)
local Dialog = require(script.Parent.Parent.UI.Dialog)
local HudController = require(script.Parent.HudController)

local AwayController = {}
AwayController.order = 60

local player = Players.LocalPlayer
local host: Dialog.Host
local card: Frame? = nil

local function close()
	if card then
		card:Destroy()
		card = nil
	end
end

-- Whether the card is on screen (HDL-02: the huddle card waits for it).
function AwayController.isOpen(): boolean
	return card ~= nil
end

function AwayController.show()
	local stored = player:GetAttribute("AwayStored")
	local cap = player:GetAttribute("AwayCap")
	local seconds = player:GetAttribute("AwaySeconds")
	if type(stored) ~= "number" or stored < 1 then
		return
	end
	close()
	local hours = if type(seconds) == "number" then seconds / 3600 else 0
	local awayText = if hours >= 1 then `{math.floor(hours)} h` else `{math.floor(hours * 60)} min`
	local layout = HudController.currentLayout()
	if not layout then
		-- before the HUD's first layout: drawn at scale 1 now, redrawn on the HUD's frame shortly
		task.delay(0.5, function()
			if card then
				AwayController.show()
			end
		end)
	end
	card = Dialog.message(host, layout, "AwayCard", "popup", "While you were away", {
		{
			name = "Amount",
			text = `{Format.coins(stored)} Coins in your collector`,
			role = "body",
			color = Theme.palette.coins,
		},
		{
			name = "Cap",
			text = `Holds up to {Format.coins(if type(cap) == "number" then cap else stored)} (away {awayText})`,
			role = "caption",
		},
	}, close)
end

function AwayController.init()
	host = Dialog.host("Away", 12)
	-- a notice (Logic/FocusGate, QA 2026-12-05 P3): hidden over a live trace, back after it
	host.gui.Enabled = FocusGate.noticeShown(HudController.mode() :: FocusGate.Mode)
	HudController.onMode(function(m)
		host.gui.Enabled = FocusGate.noticeShown(m :: FocusGate.Mode)
	end)
	-- a resize or rotation rebuilds an open card for the new frame (after the HUD has relaid out)
	host.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if card then
			task.defer(function()
				if card then
					AwayController.show()
				end
			end)
		end
	end)
end

function AwayController.start(_snapshot: { [string]: any })
	player:GetAttributeChangedSignal("AwayAt"):Connect(AwayController.show)
	if player:GetAttribute("AwayAt") ~= nil then
		AwayController.show()
	end
	-- collecting empties the collector: the card has done its job
	player:GetAttributeChangedSignal("CollectorStored"):Connect(function()
		if card and player:GetAttribute("CollectorStored") == 0 then
			close()
		end
	end)
end

return AwayController
