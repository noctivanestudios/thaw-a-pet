--!strict
-- Style on the server (STY-01; GAME_SPEC R28, §3 Achievements, secrets and style, §4 Achievements
-- "Style", §5 `style`; spec rev 111). Catalogue Config/Style; rules in Logic/StyleLogic; the owned ids
-- are written only by achievement rewards (Systems/Achievements -> StyleLogic.grant).
-- * StyleEquip(kind: string <= 8, id: string <= 32, on: boolean?): rate 2/s, burst 4. kind "beam":
--   wears an owned look ("" = the heater's own colour; on = false takes the worn look off); kind
--   "decor": on (default) shows an owned item in its home slot (hiding its slot-mate), on = false hides
--   it. Unknown kinds or ids, unowned ids, wrong types, oversize strings, extra arguments and spam are
--   rejected with a logged reason (Guard prints the refused and "args" ones, this system the rate and
--   stale ones) and change nothing.
-- * The worn look is published as the Player attribute `BeamLook` (its id, nil for the heater's own),
--   which every client reads (BeamController, OtherBeamsController: Logic/BeamLogic.withLook). A look is
--   cosmetic only: no server system reads the attribute or `style` for Heat, speed, a line's width, the
--   corridor, income or any roll.
-- * Pen decor: `onDecor` listeners hear every change of the shown items (equip, a grant that showed an
--   item, a load) to place the models in the player's pen (world/PenDecor, STY-01 part B).
-- * The owner's state carries `style` (Systems/Achievements' provider, StyleLogic.snapshot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StyleConfig = require(ReplicatedStorage.Shared.Config.Style)
local StyleLogic = require(ReplicatedStorage.Shared.Logic.StyleLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Sync = require(script.Parent.Sync)
local Achievements = require(script.Parent.Achievements)
local QA = require(script.Parent.QA)

local Style = {}

Style.REMOTE = "StyleEquip"
Style.RATE = Contracts.get(Style.REMOTE).rate -- 2 a second
Style.BURST = Contracts.get(Style.REMOTE).burst -- 4
Style.ATTRIBUTE = "BeamLook"
Style.LOG_SIZE = 20 -- rejections kept per player (QA, engine tests)

-- StyleEquip's arguments (§4): kind <= 8 bytes, id <= 32 bytes ("" allowed: the heater's own look),
-- on an optional boolean. The handler then checks the kind, the id and ownership (StyleLogic.equip).
Style.SPECS = Contracts.get(Style.REMOTE).args :: { Validate.Spec }

local rejections: { [Player]: { string } } = {}
local decorHooks: { (Player, { [string]: string }) -> () } = {}

-- Reasons Guard does not print (its quiet set); this system prints them for StyleEquip.
local UNPRINTED: { [string]: boolean } = { rate = true, stale = true, quiet = true }

-- Listeners for the shown decor of a player (slot id -> item id), after every change and on load.
function Style.onDecor(callback: (Player, { [string]: string }) -> ())
	table.insert(decorHooks, callback)
end

local function fireDecor(player: Player, profile: any)
	local shown = StyleLogic.snapshot(profile).shown
	for _, hook in decorHooks do
		local ok, err = pcall(function()
			hook(player, table.clone(shown))
		end)
		if not ok then
			warn(`[style] decor hook failed for {player.Name}: {err}`)
		end
	end
end

-- The Player attribute every client reads for the drawn beam.
local function publish(player: Player, profile: any)
	local beam = StyleLogic.snapshot(profile).beam
	player:SetAttribute(Style.ATTRIBUTE, if beam ~= "" and StyleConfig.lookById[beam] then beam else nil)
end

-- StyleEquip's handler (after Guard's rate limit and argument specs). (true) or (false, reason).
function Style.equip(player: Player, kind: any, id: any, on: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	local ok, reason, changed = StyleLogic.equip(profile, kind, id, on)
	if not ok then
		return false, reason
	end
	if changed then
		Sync.markDirty(player)
		if kind == "decor" then
			fireDecor(player, profile)
		end
	end
	publish(player, profile)
	return true
end

-- The last StyleEquip rejection reasons of a player (oldest first).
function Style.rejections(player: Player): { string }
	return table.clone(rejections[player] or {})
end

local function onReject(player: Player, remote: string, reason: string, count: number?)
	if remote ~= Style.REMOTE or not player:IsDescendantOf(Players) then
		return
	end
	local n = math.max(1, count or 1)
	local list = rejections[player] or {}
	rejections[player] = list
	for _ = 1, math.min(n, Style.LOG_SIZE) do
		table.insert(list, reason)
	end
	while #list > Style.LOG_SIZE do
		table.remove(list, 1)
	end
	-- Guard aggregates rate drops (at most two hook calls a window), so one line per call is bounded
	if UNPRINTED[reason] then
		print(`ActionRejected {Style.REMOTE} {reason} ({player.Name}){if n > 1 then ` x{n}` else ""}`)
	end
end

function Style.start()
	Guard.on("StyleEquip", Style.equip)
	Guard.onReject(onReject)
	PlayerData.onLoaded(function(player, profile)
		publish(player, profile)
		fireDecor(player, profile)
	end)
	-- an achievement may wear a first look or show an item in an empty slot (StyleLogic.grant)
	Achievements.onGranted(function(player, items)
		local beam, decor = false, false
		for _, item in items do
			local k = item.reward and item.reward.kind
			beam = beam or k == "beam"
			decor = decor or k == "decor"
		end
		local profile = PlayerData.get(player)
		if not profile or not (beam or decor) then
			return
		end
		publish(player, profile)
		if decor then
			fireDecor(player, profile)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		rejections[player] = nil
	end)

	-- QA (Studio + allowlist): state, a direct grant for screenshots, and StyleEquip through the remote's
	-- own pipeline (STY-01-AC2 without an exploit client)
	local function qaPlayer(userId: unknown): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	local function state(p: Player): { [string]: any }?
		local profile = PlayerData.get(p)
		if not profile then
			return nil
		end
		return {
			style = StyleLogic.snapshot(profile),
			attribute = p:GetAttribute(Style.ATTRIBUTE),
			rejections = Style.rejections(p),
		}
	end
	QA.register(
		"style",
		"style(userId) owned looks and items, worn look, shown decor, BeamLook, rejections (STY-01)",
		function(userId)
			local p = qaPlayer(userId)
			return if p then state(p) else nil
		end
	)
	QA.register(
		"styleGrant",
		"styleGrant(userId, kind, id|'all') own a look or item as an achievement would (QA profile, Studio only)",
		function(userId, kind, id)
			local p = qaPlayer(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile or (kind ~= "beam" and kind ~= "decor") then
				return nil
			end
			PlayerData.markQA(p)
			local ids: { string } = {}
			if id == "all" then
				for _, entry in (if kind == "beam" then StyleConfig.looks else StyleConfig.items) :: { any } do
					table.insert(ids, entry.id)
				end
			elseif type(id) == "string" then
				table.insert(ids, id)
			end
			for _, one in ids do
				StyleLogic.grant(profile, kind, one)
			end
			Sync.markDirty(p)
			publish(p, profile)
			fireDecor(p, profile)
			return state(p)
		end
	)
	QA.register(
		"styleEquip",
		"styleEquip(userId, kind, id, on?) send StyleEquip through its Guard pipeline (STY-01-AC2)",
		function(userId, ...)
			local p = qaPlayer(userId)
			if not p then
				return nil
			end
			Guard.dispatch(Style.REMOTE, p, ...)
			Guard.flushDrops(p)
			return state(p)
		end
	)
end

return Style
