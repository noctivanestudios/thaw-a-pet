--!strict
-- Rare-find banner and rare-chase beacon on the client (JUI-01; GAME_SPEC §11 Social, §8, §13; spec
-- rev 45). The server decides (Systems/RareFind); this only draws what it announces.
--
-- * Banner: WorldFx "rareFind" (a Mythic+ or Spark S+ pet granted) and "rareChase" (a Mythic+ runner
--   out) queue a banner (Logic/RareFindLogic: one at a time, 4 s, deduped, at most 3 waiting). It
--   reads "RARE FIND!" over "Ana found a Mythic Moon Owl!" with the pet in the rarity colour, never
--   the Spark grade. It sits under the HUD's top band (Coins, boost chips, the FTUE chip) on the
--   HUD's safe frame and scale, inside the top-centre column (clear of the rail, chat, player list
--   and touch controls), and reserves its height so toasts stack below it. It waits while a reveal
--   card is open, in Thaw focus or with a panel open. The chaser gets no chase banner.
-- * Beacon: a runner the server marked RareChase carries a column of light in its rarity colour
--   (one Beam; plus a few rising sparks without Low effects) on its drawn pet while it runs. Gone
--   when it is caught (the part goes), gets away (State "freezing") or vanishes (Phantom). At most
--   3 drawn, the nearest; 1 with Low effects.
-- * Spec rev 158 (owner 2026-12-09: no info about events from zones the player has not unlocked): the
--   server sends the banners only to players who have the prize's zone (Systems/RareFind); the runner is a
--   world part every client gets, so its column is drawn only where the local player's zones and areas
--   reach (Logic/EventGate.seesAt on the runner's position).

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local Rarities = require(Shared.Config.Rarities)
local RareFindLogic = require(Shared.Logic.RareFindLogic)
local EventGate = require(Shared.Logic.EventGate)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)
local RevealController = require(script.Parent.RevealController)
local SettingsController = require(script.Parent.SettingsController)
local CatchController = require(script.Parent.CatchController)
local ProfileController = require(script.Parent.ProfileController)

local RareFindController = {}
RareFindController.order = 55

local player = Players.LocalPlayer
local RESERVE_KEY = "rareFind"
local LINE_FONT = Enum.Font.BuilderSansBold -- Theme.font.bodyBold, for GetTextSize
local FILL = RareFindLogic.FILL -- near black: every rarity colour reads on it (>= 4.5:1, Jui01.spec)
local FILL_ALPHA = 0.08
local SLIDE = 12 -- px the banner slides down as it fades in
local BEACON_TICK = 0.25

local gui: ScreenGui = nil :: any
local root: Frame = nil :: any
local rootScale: UIScale = nil :: any
local queue = RareFindLogic.newQueue()
local clock = 0

type Shown = {
	item: RareFindLogic.Item,
	frame: Frame,
	labels: { TextLabel },
	strokes: { UIStroke },
	layout: any, -- the HUD layout it was built for
	top: number,
	y: number,
	h: number,
}
local shown: Shown? = nil

type Beacon = { body: BasePart, parts: { Instance }, beam: Beam, low: boolean }
local runners: { [BasePart]: boolean } = {}
local beacons: { [BasePart]: Beacon } = {}
local lowFx = false

-- Banner ------------------------------------------------------------------------------------------

local function clearBanner()
	local s = shown
	if s then
		s.frame:Destroy()
		shown = nil
	end
	HudController.setTopReserve(0, RESERVE_KEY)
end

-- Logical y of the banner's top: 12 px under the Coins pill and boost chips, and under any other
-- top-centre element (the FTUE chip reserves its height too).
local function topFor(l: any): number
	local s = l.scale
	local band = HudController.topBandBottom()
	local top = if band > 0 then (band - root.AbsolutePosition.Y) / s + RareFindLogic.GAP_PX else l.chipsTop
	return top + HudController.topReserveExcept(RESERVE_KEY) / s
end

local function buildBanner(item: RareFindLogic.Item, l: any, top: number): Shown
	local text = RareFindLogic.text(item, player.UserId)
	-- rows the line wraps to at a size (GetTextSize: one row is about the text size tall)
	local function measure(size: number, width: number): number
		local measured = TextService:GetTextSize(text.plain, size, LINE_FONT, Vector2.new(width, 1e5))
		return math.max(1, math.floor(measured.Y / size + 0.5))
	end
	local B = RareFindLogic.layout(l, top, measure)
	local r = B.rect
	local f = Kit.new("Frame", {
		Name = "RareFindBanner",
		Position = UDim2.fromOffset(r.x, r.y),
		Size = UDim2.fromOffset(r.w, r.h),
		BackgroundColor3 = FILL,
		BackgroundTransparency = 1,
		Parent = root,
	})
	Kit.corner(f, UDim.new(0, 14))
	local rim = Kit.stroke(f, text.color, 3)
	local labels: { TextLabel } = {}
	if B.header then
		table.insert(
			labels,
			Kit.label({
				Name = "Header",
				Position = UDim2.fromOffset(B.padX, B.padY),
				Size = UDim2.fromOffset(r.w - 2 * B.padX, B.headerH),
				FontFace = Theme.font.display,
				TextSize = B.headerSize,
				TextColor3 = text.color,
				TextXAlignment = Enum.TextXAlignment.Center,
				Text = text.header,
				TextTransparency = 1,
				Parent = f,
			})
		)
	end
	local line = Kit.label({
		Name = "Line",
		Position = UDim2.fromOffset(B.padX, B.padY + (if B.header then B.headerH + 2 else 0)),
		Size = UDim2.fromOffset(r.w - 2 * B.padX, B.lines * B.lineH),
		TextSize = B.lineSize,
		TextColor3 = RareFindLogic.TEXT,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		RichText = true,
		TextTruncate = if B.truncated then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		Text = text.rich,
		TextTransparency = 1,
		Parent = f,
	})
	table.insert(labels, line)
	local strokes = { rim }
	for _, label in labels do
		local s = label:FindFirstChildOfClass("UIStroke")
		if s then
			table.insert(strokes, s)
		end
	end
	return {
		item = item,
		frame = f,
		labels = labels,
		strokes = strokes,
		layout = l,
		top = top,
		y = r.y,
		h = r.h,
	}
end

-- Fade in, hold, fade out over RareFindLogic.SHOW (`t` seconds shown).
local function drawBanner(s: Shown, t: number)
	local fadeIn = math.clamp(t / RareFindLogic.FADE, 0, 1)
	local fadeOut = math.clamp((RareFindLogic.SHOW - t) / RareFindLogic.FADE, 0, 1)
	local a = math.min(fadeIn, fadeOut)
	s.frame.BackgroundTransparency = 1 - (1 - FILL_ALPHA) * a
	for _, l in s.labels do
		l.TextTransparency = 1 - a
	end
	for _, st in s.strokes do
		st.Transparency = 1 - a
	end
	local slide = if GuiService.ReducedMotionEnabled then 0 else (1 - fadeIn) * SLIDE
	s.frame.Position = UDim2.fromOffset(s.frame.Position.X.Offset, s.y - slide)
end

-- Waits while a reveal card is open or still sliding away (Studio round 4: the banner faded in behind
-- the closing card for about 0.2 s on the phone), in Thaw focus or with a panel open.
local function paused(): boolean
	return RevealController.drawn() or HudController.mode() == "focus" or HudController.isOpen() ~= nil
end

local function stepBanner(dt: number)
	clock += dt
	local hold = paused()
	local item, t = RareFindLogic.step(queue, dt, hold, clock)
	local l = HudController.currentLayout()
	if not item or not l then
		clearBanner()
		return
	end
	local current = shown
	if current and current.item ~= item then
		clearBanner()
		current = nil
	end
	if hold then
		if current then
			current.frame.Visible = false
		end
		HudController.setTopReserve(0, RESERVE_KEY)
		return
	end
	rootScale.Scale = l.scale
	root.Size = UDim2.fromScale(1 / l.scale, 1 / l.scale)
	local top = topFor(l)
	if current and (current.layout ~= l or math.abs(current.top - top) > 0.5) then
		-- the screen or the band above it changed: rebuild in place
		clearBanner()
		current = nil
	end
	if not current then
		current = buildBanner(item, l, top)
		shown = current
	end
	local s = current :: Shown
	s.frame.Visible = true
	drawBanner(s, t)
	HudController.setTopReserve((s.h + RareFindLogic.GAP_PX) * l.scale, RESERVE_KEY)
end

local function onWorldFx(kind: any, payload: any)
	local item = RareFindLogic.parse(kind, payload, clock)
	if item and RareFindLogic.wants(item, player.UserId) then
		RareFindLogic.push(queue, item, clock)
	end
end

-- Beacons ----------------------------------------------------------------------------------------

local function removeBeacon(part: BasePart)
	local b = beacons[part]
	if b then
		beacons[part] = nil
		for _, inst in b.parts do
			inst:Destroy()
		end
	end
end

local function bodyOf(model: Model): BasePart?
	local body = model:FindFirstChild("Body")
	if body and body:IsA("BasePart") then
		return body
	end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function addBeacon(part: BasePart, low: boolean)
	local model = CatchController.modelOf(part)
	local body = model and bodyOf(model)
	if not model or not body or math.abs(model:GetScale() - 1) > 1e-5 then
		return -- wait for full height so the remaining thaw cannot stretch the beam attachments
	end
	local rarity = Rarities.byId[part:GetAttribute("Rarity") :: any] or Rarities.list[1]
	local color = rarity.color
	local height = tonumber(model:GetAttribute("Height")) or 2.5
	local above = height - (body.Position.Y - model:GetPivot().Position.Y) + 0.5
	local base = Instance.new("Attachment")
	base.Name = "BeaconBase"
	base.Position = Vector3.new(0, above, 0)
	base.Parent = body
	local tip = Instance.new("Attachment")
	tip.Name = "BeaconTop"
	tip.Position = Vector3.new(0, above + RareFindLogic.BEACON_HEIGHT, 0)
	tip.Parent = body
	local beam = Instance.new("Beam")
	beam.Name = "RareBeacon"
	beam.Attachment0 = base
	beam.Attachment1 = tip
	beam.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.45))
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Width0 = 1.6
	beam.Width1 = 0.6
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 2
	beam.Segments = 1
	beam.Parent = body
	local parts: { Instance } = { base, tip, beam }
	if not low then
		-- a few sparks rising up the column (about 14 alive at a time)
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "BeaconSparks"
		pe.Rate = 8
		pe.Lifetime = NumberRange.new(1.2, 1.8)
		pe.Speed = NumberRange.new(6, 9)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.SpreadAngle = Vector2.new(6, 6)
		pe.Size = NumberSequence.new(0.35, 0)
		pe.Transparency = NumberSequence.new(0.2, 1)
		pe.Color = ColorSequence.new(color)
		pe.LightEmission = 1
		pe.LightInfluence = 0
		pe.Parent = base
		table.insert(parts, pe)
	end
	beacons[part] = { body = body, parts = parts, beam = beam, low = low }
end

local function stepBeacons()
	local now = SettingsController.shown("lowFx") == true
	if now ~= lowFx then
		lowFx = now
		for part in beacons do
			removeBeacon(part) -- rebuilt below with or without sparks
		end
	end
	local list: { RareFindLogic.BeaconCandidate } = {}
	local byKey: { [string]: BasePart } = {}
	for part in runners do
		if not part.Parent then
			runners[part] = nil
			removeBeacon(part)
			continue
		end
		if
			part:GetAttribute("RareChase") == true
			and part:GetAttribute("State") ~= "freezing"
			and EventGate.seesAt(ProfileController.state, part.Position) -- spec rev 158
		then
			local key = part.Name
			byKey[key] = part
			table.insert(list, { key = key, pos = part.Position })
		else
			removeBeacon(part)
		end
	end
	local cam = Workspace.CurrentCamera
	local from = if cam then cam.CFrame.Position else Vector3.zero
	local on = RareFindLogic.beacons(list, from, lowFx)
	for key, part in byKey do
		local old = beacons[part]
		if old and (not old.body.Parent or old.low ~= lowFx) then
			removeBeacon(part)
		end
		local b: Beacon? = beacons[part]
		if on[key] then
			if not b then
				addBeacon(part, lowFx)
				b = beacons[part]
			end
			if b then
				b.beam.Enabled = part:GetAttribute("State") ~= "vanished"
			end
		elseif b then
			removeBeacon(part)
		end
	end
end

local function track(inst: Instance)
	if inst:IsA("BasePart") then
		runners[inst] = true
	end
end

local function untrack(inst: Instance)
	if inst:IsA("BasePart") then
		runners[inst] = nil
		removeBeacon(inst)
	end
end

-- Read-only view for checks: the banner on screen, the queue length and the beacons drawn.
function RareFindController.state(): { [string]: any }
	local s = shown
	local n = 0
	for _ in beacons do
		n += 1
	end
	return {
		banner = if s then s.item.key else nil,
		text = if s then s.labels[#s.labels].Text else nil,
		header = if s then #s.labels > 1 else nil,
		queued = #queue.items,
		beacons = n,
	}
end

function RareFindController.init()
	gui = Kit.new("ScreenGui", {
		Name = "RareFind",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, -- the HUD's safe frame
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		DisplayOrder = 6, -- over the HUD (5), under the panel dim (9) and the reveal card (20)
		Parent = player:WaitForChild("PlayerGui"),
	})
	root = Kit.new("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	rootScale = Kit.new("UIScale", { Parent = root })
end

function RareFindController.start(_snapshot: { [string]: any })
	Net.event("WorldFx").OnClientEvent:Connect(onWorldFx)
	CollectionService:GetInstanceAddedSignal("PetRunner"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("PetRunner"):Connect(untrack)
	for _, inst in CollectionService:GetTagged("PetRunner") do
		track(inst)
	end
	lowFx = SettingsController.shown("lowFx") == true
	local wait = 0
	RunService.RenderStepped:Connect(function(dt: number)
		stepBanner(dt)
		wait += dt
		if wait >= BEACON_TICK then
			wait = 0
			stepBeacons()
		end
	end)

	-- Studio-only hook for the banner checks (execute_luau runs in another Lua state): push a banner
	-- as if the server announced it, or read the state. Cosmetic and local: the server is not involved.
	if RunService:IsStudio() then
		local qa = Instance.new("BindableFunction")
		qa.Name = "RareFindQA"
		qa.OnInvoke = function(cmd: string, a: any, b: any): any
			if cmd == "push" then
				onWorldFx(a, b)
			end
			return RareFindController.state()
		end
		qa.Parent = gui
	end
end

return RareFindController
