--!strict
-- Festival banner and boost chips (GAME_SPEC §4 Festival, §8 HUD boost chips; SHP-03).
--
-- * The boost row under the Coins pill shows what is running for this player, each with its real time
--   left from the server: Heat Rush, Income Rush and the server-wide festival, whose chip is the
--   banner naming the buyer ("Festival by Alex 14:59"). Logic/ShopLogic.boostChips builds the texts;
--   the times are the synced end times (state.boosts, state.festivalUntil) against the server clock,
--   so a player who joins during a festival sees it too. No timer is invented: a chip shows only
--   while its end time is in the future. COR-02 (spec rev 147): Core Warmth after a Core Ice reward
--   has its own chip from the synced end (state.coreWarmthUntil). Spec rev 150: active play after the
--   player's own catch has a plain chip ("Active bonus", no timer) from state.activeUntil.
-- * When a festival starts (WorldFx "festival" from Systems/Purchases), every player gets one toast:
--   "<name> started a Festival: x2 Coins for everyone!".
-- * Spec rev 158 (owner 2026-12-09): each chip carries a one-line tip (ShopLogic.boostTip: "Thaw speed x1.2"
--   for Core Warmth) that the HUD shows on hover, tap or gamepad selection; active play's tip reads the
--   factor the server applies now (state.activeMult).
-- * This controller is the only caller of HudController.setBoostChips.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local FestivalController = {}
FestivalController.order = 27

local S = UiText.shop
local NAME_MAX = 16 -- the start toast's name

local shownKey = "" -- the chip texts last drawn (redrawn only on change)

local function context(): ShopLogic.Context
	local s = ProfileController.state
	return {
		now = Workspace:GetServerTimeNow(),
		restricted = true, -- not read by the chips
		boosts = if type(s.boosts) == "table" then s.boosts else nil,
		festivalUntil = if type(s.festivalUntil) == "number" then s.festivalUntil else nil,
		festivalBy = if type(s.festivalBy) == "string" then s.festivalBy else nil,
		-- COR-02: Core Warmth's chip (Systems/CoreIce's sync provider)
		coreWarmthUntil = if type(s.coreWarmthUntil) == "number" then s.coreWarmthUntil else nil,
		-- spec rev 150 (R8): active play's chip (Systems/Activity's sync provider)
		activeUntil = if type(s.activeUntil) == "number" then s.activeUntil else nil,
		-- spec rev 158: active play's factor now (its tip)
		activeMult = if type(s.activeMult) == "number" then s.activeMult else nil,
		-- spec rev 164 (OPS-02): server-wide live-ops boosts (Systems/LiveOps's sync provider)
		liveBoosts = if type(s.liveBoosts) == "table" then s.liveBoosts else nil,
	}
end

local function activeChips(): { ShopLogic.Chip }
	local chips = ShopLogic.boostChips(context())
	local effect = ProfileController.state.serverEffect
	if type(effect) == "table" and type(effect.text) == "string" and type(effect.tip) == "string" then
		table.insert(chips, 1, { id = "ServerEffect", text = effect.text, tip = effect.tip })
	end
	return chips
end

local function refresh()
	local chips = activeChips()
	local parts = {}
	for _, c in chips do
		table.insert(parts, `{c.id}={c.text}/{c.tip or ""}`)
	end
	local key = table.concat(parts, "|")
	if key == shownKey then
		return
	end
	shownKey = key
	HudController.setBoostChips(chips)
end

-- The current chips (Studio checks).
function FestivalController.chips(): { ShopLogic.Chip }
	return activeChips()
end

function FestivalController.init()
	-- spec rev 164 (OPS-02, OPS-04): live-ops toasts (a boost started, an announcement; the server sends
	-- text the admin place filtered for broadcast)
	Net.event("Notify").OnClientEvent:Connect(function(kind: any, payload: any)
		if kind ~= "liveOps" or type(payload) ~= "table" then
			return
		end
		local text = ShopLogic.liveNotice(payload.text)
		if text then
			HudController.toast(text, "info")
		end
	end)
	Net.event("WorldFx").OnClientEvent:Connect(function(kind: any, payload: any)
		if kind ~= "festival" or type(payload) ~= "table" then
			return
		end
		local name = if type(payload.name) == "string" then payload.name else "?"
		HudController.toast(string.format(S.festivalStarted, ShopLogic.shortName(name, NAME_MAX)), "good")
		-- the new end time arrives with the next state sync (Perks.onChanged -> Sync.markAllDirty)
	end)
end

function FestivalController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what == "state" then
			refresh()
		end
	end)
	refresh()
	task.spawn(function()
		while Players.LocalPlayer.Parent do
			task.wait(1)
			refresh()
		end
	end)
end

return FestivalController
