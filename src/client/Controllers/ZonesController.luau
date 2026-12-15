--!strict
-- Frost barriers (GAME_SPEC R13, §4 Zones, ZON-01). Zones unlock only at their barrier (no Zones
-- screen or rail button since 2026-12-04, owner): each locked barrier carries a local
-- ProximityPrompt ("Unlock", "<zone>: <price> Coins", hold to unlock); once the server syncs the zone
-- as unlocked, this client makes that barrier's seal non-colliding and melts its ice for its own
-- player only. Other players keep their own (solid) view, and the server's 1 Hz presence check
-- returns anyone standing in a zone they have not unlocked. The client only sends intent:
-- ZoneAction("unlock", zoneId); a refusal it can foresee (order, Coins) is a local toast.
-- Spec rev 147 (R46, SCAR-04): the Heartwood's gate has no prompt (the server opens it). This client
-- draws a SurfaceGui on the gate with the Heartwood's name and, until it is open for its own player, their
-- count ("67 / 103 species": the replicated album against the gate's server attribute `Need`), and makes
-- the root seal passable and melts its ice for its own player once `areas.inner` arrives (the toast and
-- the zone-unlock effect come with the server's Notify "heartwood").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Net)
local Format = require(ReplicatedStorage.Shared.Format)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local HeartwoodLogic = require(ReplicatedStorage.Shared.Logic.HeartwoodLogic)
local ZoneGateLogic = require(ReplicatedStorage.Shared.Logic.ZoneGateLogic) -- spec rev 150 (R13)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)
local FeedbackController = require(script.Parent.FeedbackController) -- SCAR-04: the zone-unlock effect

local ZonesController = {}
ZonesController.order = 26

local T = UiText.zones

local PENDING_TIMEOUT = 3
local MELT_TIME = 1.2
local PROMPT_DISTANCE = ZoneLogic.PROMPT_DISTANCE
local PROMPT_HOLD = 0.5

local pending: { [string]: number? } = {}
local applied: { [string]: boolean } = {} -- zone -> open state last applied to its barrier
local tracked: { [Instance]: { RBXScriptConnection } } = {}
local baseTransparency: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any
local signText: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any

local function profileView(): { [string]: any }
	return ProfileController.state
end

local function isOpen(zoneId: string): boolean
	local z = ProfileController.state.zones
	return type(z) == "table" and z[zoneId] == true
end

-- Sends ZoneAction("unlock") after the same check the server makes; a refusal is a local toast.
-- One request per zone in flight: the next waits for the server's answer or PENDING_TIMEOUT.
function ZonesController.requestUnlock(zoneId: string): boolean
	local wait = pending[zoneId]
	if wait and os.clock() - wait < PENDING_TIMEOUT then
		return false
	end
	local ok, reason = ZoneLogic.check(profileView() :: any, zoneId)
	if not ok then
		if reason == "species" then
			-- rev 150 (R13): the species gate is short; with the Coins short too, both in one toast
			local card = ZoneLogic.card(profileView() :: any, zoneId)
			local line = card.speciesLine or UiText.reason.species
			HudController.toast(if card.need then `{line} {card.need}.` else line, "bad")
		elseif reason == "not enough coins" then
			local need = ZoneLogic.card(profileView() :: any, zoneId).need
			local text = UiText.reason["not enough coins"]
			HudController.toast(if need then `{text} {need}.` else text, "bad")
		elseif reason ~= "stale" then
			HudController.toast(UiText.reason[reason or ""] or UiText.reason.default, "bad")
		end
		return false
	end
	pending[zoneId] = os.clock()
	Net.event("ZoneAction"):FireServer("unlock", zoneId)
	return true
end

-- Frost barriers ---------------------------------------------------------------------------------------

local function promptOf(seal: Instance): ProximityPrompt?
	local p = seal:FindFirstChild("UnlockPrompt", true)
	return if p and p:IsA("ProximityPrompt") then p else nil
end

-- The local prompt on a barrier's seal (created once per streamed-in seal).
local function ensurePrompt(seal: BasePart, zoneId: string): ProximityPrompt
	local existing = promptOf(seal)
	if existing then
		return existing
	end
	local b = Biomes.get(zoneId)
	local at = Instance.new("Attachment")
	at.Name = "UnlockPromptAt"
	at.Parent = seal
	at.WorldPosition = ZoneLogic.promptPoint(b.index) -- the server measures unlock reach from here
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UnlockPrompt"
	prompt.ActionText = T.promptAction
	prompt.ObjectText = string.format(T.promptObject, b.name, Format.coins(b.unlock))
	prompt.HoldDuration = PROMPT_HOLD
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = at
	prompt.Triggered:Connect(function()
		ZonesController.requestUnlock(zoneId)
	end)
	return prompt
end

local function applySeal(seal: BasePart, zoneId: string)
	local open = isOpen(zoneId)
	seal.CanCollide = not open -- local only: other players keep their own (solid) seal
	ensurePrompt(seal, zoneId).Enabled = not open
end

local function fade(part: BasePart, open: boolean, animate: boolean)
	local base = baseTransparency[part]
	if base == nil then
		base = part.Transparency
		baseTransparency[part] = base
	end
	local goal = if open then 1 else base
	if animate then
		local info = TweenInfo.new(MELT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(part, info, { Transparency = goal }):Play()
	else
		part.Transparency = goal
	end
end

local function barrierZone(m: Instance): string?
	local zone = m:GetAttribute("Zone")
	return if type(zone) == "string" and Biomes.byId[zone] then zone else nil
end

-- The gate sign over a barrier (world/Biome: the zone's name over "Unlock: <price> Coins"): for this
-- player its price line reads "Unlocked" once the zone is open (R13: locked, it shows the price).
local function applySignLabel(l: TextLabel, zoneId: string)
	local original = signText[l]
	if original == nil then
		original = l.Text
		signText[l] = original
	end
	if original ~= string.upper(Biomes.get(zoneId).name) then
		l.Text = if isOpen(zoneId) then T.unlocked else original
	end
end

-- The sibling ExitGate model that carries this barrier's sign, if it has streamed in.
local function gateOf(m: Instance): Instance?
	local parent = m.Parent
	return parent and parent:FindFirstChild("ExitGate")
end

local function isSignLabel(d: Instance, zoneId: string): boolean
	if not d:IsA("TextLabel") then
		return false
	end
	local board = d:FindFirstAncestor("Sign")
	return board ~= nil and board:GetAttribute("Zone") == zoneId
end

-- The host's face that looks most towards +Z: the Scar side of the Heartwood gate, the open side of a frost
-- barrier (where the player reads it from).
local function scarFace(host: BasePart): Enum.NormalId
	local best, bestZ = Enum.NormalId.Back, -math.huge
	for _, id in Enum.NormalId:GetEnumItems() do
		local z = host.CFrame:VectorToWorldSpace(Vector3.FromNormalId(id)).Z
		if z > bestZ then
			best, bestZ = id, z
		end
	end
	return best
end

local function signLabel(gui: SurfaceGui, name: string, y: number, h: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(0.86, h)
	l.Position = UDim2.fromScale(0.07, y)
	l.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.6
	l.Parent = gui
	return l
end

-- Spec rev 150 (R13 species gate): this client's own count on a locked barrier, "found / need species" of
-- the zone before it (clamped at the need once met), in the Heartwood gate's style (FredokaOne, the Count
-- colour), on the ice sheet's face towards the open side (+Z, where the player walks up). Never replicated.
local GATE_SIGN = "SpeciesGate"

local function countHost(m: Instance): BasePart?
	local ice = m:FindFirstChild("Ice")
	local sheet = ice and ice:FindFirstChild("Sheet")
	if sheet and sheet:IsA("BasePart") then
		return sheet
	end
	local seal = m:FindFirstChild("Seal")
	return if seal and seal:IsA("BasePart") then seal else nil
end

local function gateCountText(zoneId: string): string?
	if isOpen(zoneId) then
		return nil
	end
	local gate = ZoneGateLogic.progress(profileView(), zoneId)
	if not gate then
		return nil
	end
	return string.format(T.speciesCount, ZoneGateLogic.shown(gate), gate.need)
end

local function applyCount(m: Instance)
	local zoneId = barrierZone(m)
	local host = countHost(m)
	if not zoneId or not host then
		return
	end
	local text = gateCountText(zoneId)
	local gui = host:FindFirstChild(GATE_SIGN)
	if text == nil then
		if gui then
			gui:Destroy()
		end
		return
	end
	if not (gui and gui:IsA("SurfaceGui")) then
		local g = Instance.new("SurfaceGui")
		g.Name = GATE_SIGN
		g.Face = scarFace(host)
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 20
		g.LightInfluence = 0
		-- ZON-10-AC3 (G2 judge 2026-12-10, image 24; B68 D6): a dark plate always backs the count, so the
		-- cream count reads on the pale ice sheet and on the invisible seal alike (ZoneGateLogic.contrast)
		local pr, cr = ZoneGateLogic.PLATE_RECT, ZoneGateLogic.COUNT_RECT
		local backing = Instance.new("Frame")
		backing.Name = "CountPlate"
		backing.Position = UDim2.fromScale(pr.x, pr.y)
		backing.Size = UDim2.fromScale(pr.w, pr.h)
		backing.BackgroundColor3 = ZoneGateLogic.PLATE_COLOR
		backing.BackgroundTransparency = 0
		backing.BorderSizePixel = 0
		backing.ZIndex = 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.12, 0)
		corner.Parent = backing
		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromHex("#EAF2FB")
		rim.Thickness = 3
		rim.Parent = backing
		backing.Parent = g
		local l = signLabel(g, "Count", cr.y, cr.h, ZoneGateLogic.COUNT_COLOR)
		l.Position = UDim2.fromScale(cr.x, cr.y)
		l.Size = UDim2.fromScale(cr.w, cr.h)
		l.ZIndex = 2
		l.TextStrokeColor3 = ZoneGateLogic.PLATE_COLOR
		l.TextStrokeTransparency = 0.15
		g.Parent = host
		gui = g
	end
	local count = (gui :: Instance):FindFirstChild("Count")
	if count and count:IsA("TextLabel") and count.Text ~= text then
		count.Text = text
	end
end

-- After a state sync: every barrier's count follows the album (a find, a trade) and goes when it opens.
local function refreshCounts()
	for _, m in CollectionService:GetTagged("FrostBarrier") do
		applyCount(m)
	end
end

local function applyBarrier(m: Instance, animate: boolean)
	local zoneId = barrierZone(m)
	if not zoneId then
		return
	end
	local open = isOpen(zoneId)
	applyCount(m)
	local seal = m:FindFirstChild("Seal")
	if seal and seal:IsA("BasePart") then
		applySeal(seal, zoneId)
	end
	local ice = m:FindFirstChild("Ice")
	if ice then
		for _, d in ice:GetDescendants() do
			if d:IsA("BasePart") then
				fade(d, open, animate)
			end
		end
	end
	local gate = gateOf(m)
	if gate then
		for _, d in gate:GetDescendants() do
			if isSignLabel(d, zoneId) then
				applySignLabel(d :: TextLabel, zoneId)
			end
		end
	end
end

-- Streaming: parts of a barrier and its sign can arrive later (and again after streaming out); each
-- one gets this player's state as it arrives.
local function track(m: Instance)
	local zoneId = barrierZone(m)
	if tracked[m] or not zoneId then
		return
	end
	local conns = {}
	table.insert(
		conns,
		m.DescendantAdded:Connect(function(d)
			if not d:IsA("BasePart") then
				return
			end
			if d.Name == "Seal" and d.Parent == m then
				applySeal(d, zoneId)
				applyCount(m) -- rev 150: the seal hosts the count until the sheet streams in
			else
				local ice = m:FindFirstChild("Ice")
				if ice and d:IsDescendantOf(ice) then
					fade(d, isOpen(zoneId), false)
					if d.Name == "Sheet" then
						local seal = m:FindFirstChild("Seal")
						local old = seal and seal:FindFirstChild(GATE_SIGN)
						if old then
							old:Destroy()
						end
						applyCount(m)
					end
				end
			end
		end)
	)
	-- the sheet streaming out takes its count with it: the seal hosts it again, on its ice backing
	table.insert(
		conns,
		m.DescendantRemoving:Connect(function(d)
			if d.Name == "Sheet" and d:IsA("BasePart") then
				task.defer(function()
					if m.Parent then
						applyCount(m)
					end
				end)
			end
		end)
	)
	local gate = gateOf(m)
	if gate then
		table.insert(
			conns,
			gate.DescendantAdded:Connect(function(d)
				if isSignLabel(d, zoneId) then
					applySignLabel(d :: TextLabel, zoneId)
				end
			end)
		)
	end
	tracked[m] = conns
	applyBarrier(m, false)
	applied[zoneId] = isOpen(zoneId)
end

local function untrack(m: Instance)
	local conns = tracked[m]
	if conns then
		for _, c in conns do
			c:Disconnect()
		end
		tracked[m] = nil
	end
end

-- After a state sync: melt a barrier that just opened (animated), restore one that was locked again.
local function refreshBarriers()
	for _, m in CollectionService:GetTagged("FrostBarrier") do
		local zoneId = barrierZone(m)
		if zoneId then
			local open = isOpen(zoneId)
			if applied[zoneId] ~= open then
				applyBarrier(m, open and applied[zoneId] == false)
				applied[zoneId] = open
			end
		end
	end
end

local function findBarrier(zoneId: string): Instance?
	for _, m in CollectionService:GetTagged("FrostBarrier") do
		if m:GetAttribute("Zone") == zoneId then
			return m
		end
	end
	return nil
end

-- For checks (Studio): this client's view of a zone's barrier.
function ZonesController.barrier(zoneId: string): { [string]: any }?
	local m = findBarrier(zoneId)
	if not m then
		return nil
	end
	local seal = m:FindFirstChild("Seal")
	local ice = m:FindFirstChild("Ice")
	local sheet = ice and ice:FindFirstChild("Sheet")
	local prompt = seal and promptOf(seal)
	local signLine: string? = nil
	local host = countHost(m)
	local countGui = host and host:FindFirstChild(GATE_SIGN)
	local countLabel = countGui and countGui:FindFirstChild("Count")
	local gate = gateOf(m)
	if gate then
		for _, d in gate:GetDescendants() do
			if isSignLabel(d, zoneId) and (d :: TextLabel).Text ~= string.upper(Biomes.get(zoneId).name) then
				signLine = (d :: TextLabel).Text
			end
		end
	end
	return {
		sign = signLine,
		count = if countLabel and countLabel:IsA("TextLabel") then countLabel.Text else nil, -- rev 150
		countHost = if host then host.Name else nil,
		-- G2 judge 2026-12-10, B68 D6: the dark plate behind the count (on every host)
		countBacked = if countGui
			then (function(): boolean
				local f = countGui:FindFirstChild("CountPlate")
				return f ~= nil and f:IsA("Frame") and f.Visible
			end)()
			else nil,
		collide = if seal and seal:IsA("BasePart") then seal.CanCollide else nil,
		sheetTransparency = if sheet and sheet:IsA("BasePart") then sheet.Transparency else nil,
		prompt = if prompt
			then {
				enabled = prompt.Enabled,
				action = prompt.ActionText,
				object = prompt.ObjectText,
				distance = prompt.MaxActivationDistance,
				hold = prompt.HoldDuration,
			}
			else nil,
	}
end

-- The Heartwood gate (spec rev 147, R46, SCAR-04) -----------------------------------------------------

local TH = UiText.heartwood
local overworld: { [string]: boolean }? = nil -- the Overworld set (the catalogue is fixed per session)
local gateOpenApplied: boolean? = nil -- the open state last applied to the gate (nil: none yet)
local gateTracked: { [Instance]: { RBXScriptConnection } } = {}

local function heartwoodOpen(): boolean
	return HeartwoodLogic.isOpen(ProfileController.state.areas)
end

local function overworldSet(): { [string]: boolean }
	if not overworld then
		overworld = HeartwoodLogic.set()
	end
	return overworld :: { [string]: boolean }
end

-- Where the gate's sign hangs: a part named "Sign" in the gate (the arch, SCAR-05), else the seal.
local function signHost(gate: Instance): BasePart?
	for _, name in { "Sign", "Seal" } do
		local p = gate:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return nil
end

-- This client's own sign on the gate (never replicated: each player sees their own count).
local function ensureSign(host: BasePart): SurfaceGui
	local existing = host:FindFirstChild("HeartwoodSign")
	if existing and existing:IsA("SurfaceGui") then
		return existing
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "HeartwoodSign"
	gui.Face = scarFace(host)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	signLabel(gui, "Title", 0.4, 0.15, Color3.fromHex("#FFF4DC")).Text = string.upper(TH.name)
	signLabel(gui, "Count", 0.57, 0.12, Color3.fromHex("#FFE7A0"))
	gui.Parent = host
	return gui
end

-- The count line: "found / need species" while closed (need: the gate's server attribute), else hidden.
local function countText(gate: Instance): string?
	local need = gate:GetAttribute("Need")
	if heartwoodOpen() or type(need) ~= "number" or need <= 0 then
		return nil
	end
	local found = HeartwoodLogic.found(ProfileController.state.album, overworldSet())
	return string.format(TH.count, found, need)
end

local function applySign(gate: Instance)
	local host = signHost(gate)
	if not host then
		return
	end
	local count = ensureSign(host):FindFirstChild("Count")
	if count and count:IsA("TextLabel") then
		local text = countText(gate)
		count.Text = text or ""
		count.Visible = text ~= nil
	end
end

local function applyGate(gate: Instance, animate: boolean)
	local open = heartwoodOpen()
	local seal = gate:FindFirstChild("Seal")
	if seal and seal:IsA("BasePart") then
		seal.CanCollide = not open -- local only: everyone else keeps their own (solid) seal
	end
	local ice = gate:FindFirstChild("Ice")
	if ice then
		for _, d in ice:GetDescendants() do
			if d:IsA("BasePart") then
				fade(d, open, animate)
			end
		end
	end
	applySign(gate)
end

-- Streaming: the gate's parts can arrive later (and again after streaming out).
local function trackGate(gate: Instance)
	if gateTracked[gate] then
		return
	end
	gateTracked[gate] = {
		gate.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then
				local ice = gate:FindFirstChild("Ice")
				if d.Name == "Seal" and d.Parent == gate then
					d.CanCollide = not heartwoodOpen()
					applySign(gate)
				elseif d.Name == "Sign" and d.Parent == gate then
					applySign(gate)
				elseif ice and d:IsDescendantOf(ice) then
					fade(d, heartwoodOpen(), false)
				end
			end
		end),
		gate:GetAttributeChangedSignal("Need"):Connect(function()
			applySign(gate)
		end),
	}
	applyGate(gate, false)
end

local function untrackGate(gate: Instance)
	local conns = gateTracked[gate]
	if conns then
		for _, c in conns do
			c:Disconnect()
		end
		gateTracked[gate] = nil
	end
end

-- After a state sync: the count follows the album; the seal opens (melting, with the barrier-melt effect)
-- the moment `areas.inner` arrives.
local function refreshGate()
	local open = heartwoodOpen()
	local opening = open and gateOpenApplied == false
	for _, gate in CollectionService:GetTagged(HeartwoodLayout.GATE_TAG) do
		applyGate(gate, opening)
		local seal = gate:FindFirstChild("Seal")
		if opening and seal and seal:IsA("BasePart") then
			local at = seal.Position
			FeedbackController.fire("barrier_melt", { at = at, ground = Vector3.new(at.X, 0, at.Z) })
		end
	end
	gateOpenApplied = open
end

-- For checks (Studio): this client's view of the Heartwood gate.
function ZonesController.heartwoodGate(): { [string]: any }?
	local gate = CollectionService:GetTagged(HeartwoodLayout.GATE_TAG)[1]
	if not gate then
		return nil
	end
	local seal = gate:FindFirstChild("Seal")
	local host = signHost(gate)
	local gui = host and host:FindFirstChild("HeartwoodSign")
	local count = gui and gui:FindFirstChild("Count")
	local title = gui and gui:FindFirstChild("Title")
	return {
		open = heartwoodOpen(),
		need = gate:GetAttribute("Need"),
		collide = if seal and seal:IsA("BasePart") then seal.CanCollide else nil,
		title = if title and title:IsA("TextLabel") then title.Text else nil,
		count = if count and count:IsA("TextLabel") and count.Visible then count.Text else nil,
	}
end

-- Lifecycle -----------------------------------------------------------------------------------------

function ZonesController.init()
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if type(payload) ~= "table" then
			return
		end
		if kind == "zone" and type(payload.id) == "string" and Biomes.byId[payload.id] then
			pending[payload.id] = nil
			HudController.toast(string.format(T.unlockedToast, Biomes.byId[payload.id].name), "good")
		elseif kind == "zoneReturn" then
			HudController.toast(T.returned, "bad")
		elseif kind == "heartwood" then
			-- rev 147 (R46): the one toast; the seal melts when `areas.inner` arrives (refreshGate)
			HudController.toast(UiText.heartwood.opened, "good")
			FeedbackController.fire("zone_unlock")
		elseif kind == "reject" and payload.remote == "ZoneAction" then
			table.clear(pending)
		end
	end)
	if RunService:IsStudio() then
		-- Studio-only hook: execute_luau on the client runs in its own Lua state (LESSONS CORE-08)
		local qa = Instance.new("BindableFunction")
		qa.Name = "ZonesQA"
		qa.OnInvoke = function(cmd: string, a: any): any
			if cmd == "card" then
				-- what the prompt path checks: state, price and the shortfall toast text
				return ZoneLogic.card(profileView() :: any, a)
			elseif cmd == "unlock" then
				return ZonesController.requestUnlock(a)
			elseif cmd == "barrier" then
				return ZonesController.barrier(a)
			elseif cmd == "heartwood" then
				return ZonesController.heartwoodGate()
			elseif cmd == "prompt" then
				-- the real prompt path: hold the barrier's prompt as a player would
				local m = findBarrier(a)
				local seal = m and m:FindFirstChild("Seal")
				local prompt = seal and promptOf(seal)
				if not prompt or not prompt.Enabled then
					return false
				end
				prompt:InputHoldBegin()
				task.wait(prompt.HoldDuration + 0.15)
				prompt:InputHoldEnd()
				return true
			end
			return nil
		end
		qa.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	end
end

function ZonesController.start(_snapshot: { [string]: any })
	for _, m in CollectionService:GetTagged("FrostBarrier") do
		track(m)
	end
	CollectionService:GetInstanceAddedSignal("FrostBarrier"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("FrostBarrier"):Connect(untrack)
	-- a seal that streams in on its own (its model already tracked) is handled by DescendantAdded;
	-- this covers a seal whose model arrives without it being tagged yet
	CollectionService:GetInstanceAddedSignal("FrostBarrierSeal"):Connect(function(seal)
		local zoneId = barrierZone(seal)
		if zoneId and seal:IsA("BasePart") then
			applySeal(seal, zoneId)
		end
	end)
	-- rev 147 (R46): the Heartwood gate
	for _, gate in CollectionService:GetTagged(HeartwoodLayout.GATE_TAG) do
		trackGate(gate)
	end
	CollectionService:GetInstanceAddedSignal(HeartwoodLayout.GATE_TAG):Connect(trackGate)
	CollectionService:GetInstanceRemovedSignal(HeartwoodLayout.GATE_TAG):Connect(untrackGate)
	ProfileController.onChanged(function(what)
		if what == "state" then
			refreshBarriers()
			refreshCounts()
			refreshGate()
		end
	end)
	refreshBarriers()
	refreshCounts()
	refreshGate()
end

return ZonesController
