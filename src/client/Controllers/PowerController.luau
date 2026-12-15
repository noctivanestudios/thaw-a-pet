--!strict
-- Thaw focus tool cluster (GAME_SPEC §8 Overheat and power, R43; OVH-02; replaces the ZON-06
-- OverdriveController). Spec rev 128 removed the Thaw Charge button and confirm card.
--
-- Tool cluster (Logic/PowerLayout; spec rev 121: centred at the bottom in Thaw focus):
-- * Mode control: one 56 px icon button per open mode, 12 px apart, the current one lit with a rim,
--   locked modes not drawn, no captions; shown once two modes are open (Logic/PowerLogic.showsControl).
--   Spec rev 157: the icons differ by shape (Config/PowerIcons: Low a low pale flame bed, Normal the
--   yellow-orange Heat flame with side licks, Overdrive a wide spiky red fire with a lightning bolt; rev
--   106 to 156 drew one flame at three sizes, Overdrive with speed marks). Tap or click a button; keyboard
--   1 / 2 / 3 and gamepad L1 / R1 through InputController's Power context, on only while the control
--   shows. Corner glyphs: L1 / R1 while the gamepad was the last input (rev 121: no 1 2 3 numbers for the
--   keyboard; rev 120: the pad's own art through UI/PadGlyph).
-- * Spec rev 157 (owner 2026-12-09: "why is there power when there is no Overheat mechanic yet"): the
--   whole cluster (the mode control and the overheat bar) shows only while the focused block can
--   overheat (BeamController.canOverheat; PowerLogic.controlModes), never on no-fail ice (zone 1, Core
--   Ice, brittle and shatter blocks), where the melt is always Normal (OverheatLogic.modeFor) and the
--   mode keys do nothing. The saved choice is kept for the next ice that can overheat. The focus camera
--   keeps the cluster's room on every block (`updateKeep`), so the framing never changes with the ice.
-- * A choice applies at once on this client (`mode()`, the mode the trace reports carry, OVH-01) and is
--   saved through PowerSet(power) (Systems/Power), sent only on a change and at most once per SEND_GAP
--   (the last choice always goes out). The server's `settings.power` (every state snapshot) wins once no
--   send is pending.
-- * Overheat bar: as wide as the mode control, 16 px, a thermometer at its left end, cut per serious
--   error of the capacity (none above 12), filling pale yellow -> orange -> red, pulsing from 75 % (only
--   deepening with Reduced Motion); no number, no label. It shows only while the trace has a meter: the
--   overheat part (OVH-01) calls `setMeter(heat, capacity)` from its traceSync / prediction and
--   `setMeter(nil)` for no meter (zone 1, Core Ice, brittle and shatter blocks). Notify "overheat"
--   flashes it full (rev 124; before it emptied it) and shows the single toast "Overheated".
-- * Rev 121: on phones the bottom toast line stacks up from over the centred cluster while it shows
--   (HudController.setToastFloor). Only the portrait corner fallback takes the jump button's corner: the
--   jump button is hidden while it shows there (the local Humanoid's Jumping state is off in focus; the
--   PlayerModule hides its touch button then).
-- * The focus camera keeps the cluster clear (UI/FocusKeep -> Logic/FocusFrame.margin `bottom`, `right`
--   for the corner fallback).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local UiText = require(Shared.Config.UiText)
local InputMap = require(Shared.Config.InputMap)
local PowerLogic = require(Shared.Logic.PowerLogic)
local PowerLayout = require(Shared.Logic.PowerLayout)
local PowerIcons = require(Shared.Config.PowerIcons)
local PadHints = require(Shared.Logic.PadHints)

local Kit = require(script.Parent.Parent.UI.Kit)
local Dialog = require(script.Parent.Parent.UI.Dialog)
local PadGlyph = require(script.Parent.Parent.UI.PadGlyph)
local FocusKeep = require(script.Parent.Parent.UI.FocusKeep)
local HudController = require(script.Parent.HudController)
local BeamController = require(script.Parent.BeamController)
local InputController = require(script.Parent.InputController)
local ProfileController = require(script.Parent.ProfileController)

local PowerController = {}
PowerController.order = 45 -- after the HUD (5) and the beam (40)

local P = Theme.palette
local player = Players.LocalPlayer

local SEND_GAP = 0.25 -- s between two PowerSet sends (Guard: 4/s)
local CONFIRM_WAIT = 2 -- s after the last send the server's saved mode wins even if it differs (a quiet refusal)
local FLASH = 0.35 -- s the bar flashes on an overheat
-- the bar's fill: pale yellow at 0, orange at half, red when full (§8)
local FILL_LOW = Color3.fromHex("#FFE08A")
local FILL_MID = Color3.fromHex("#FF9A2E")
local FILL_HIGH = Color3.fromHex("#E8432E")
local FILL_DEEP = Color3.fromHex("#B8241A") -- Reduced Motion from 75 %: deeper, no pulse
local RIM = Theme.ICE_WHITE

local host: Dialog.Host = nil :: any
local modeButtons: { [string]: TextButton } = {}
local barFrame: Frame = nil :: any
local barFill: Frame = nil :: any
local barCuts: Frame = nil :: any
local glyphLayer: Frame = nil :: any
local ticker: RBXScriptConnection? = nil
local placed: PowerLayout.Placed = { modes = {}, jumpHidden = false }

local current: PowerLogic.Mode = "normal"
local pending: PowerLogic.Mode? = nil -- chosen here, not yet confirmed by a state snapshot
local sentAt = -math.huge
local sendQueued = false
local meter: { heat: number, capacity: number }? = nil
local flashUntil = 0
local jumpOff: Humanoid? = nil
local meterIce = false -- rev 157: the focused block could overheat at the last refresh

local function zones(): any
	return ProfileController.state.zones
end

local function focused(): boolean
	return HudController.mode() == "focus" and BeamController.current() ~= nil
end

-- The mode the trace reports carry now (OVH-01: TraceBegin / TraceUpdate `power`, as a wire number
-- through PowerLogic.toWire). Always an open mode.
function PowerController.mode(): PowerLogic.Mode
	return PowerLogic.sanitize(current, zones())
end

-- ---------------------------------------------------------------------------------------------- send

local function send()
	sendQueued = false
	sentAt = os.clock()
	Net.event("PowerSet"):FireServer(PowerLogic.toWire(current))
end

local function queueSend()
	if sendQueued then
		return
	end
	local wait = SEND_GAP - (os.clock() - sentAt)
	if wait <= 0 then
		send()
	else
		sendQueued = true
		task.delay(wait, send)
	end
end

-- ---------------------------------------------------------------------------------------------- draw

-- The glyph input (Logic/PadHints.input: "gamepad" only while the pad was the last input).
local function inputKind(): string
	return PadHints.input(UserInputService.PreferredInput.Name)
end

local function drawModes()
	for id, b in modeButtons do
		local on = id == current
		b.BackgroundColor3 = if on then P.buttonWarm else P.panelLight
		local stroke = b:FindFirstChild("Rim") :: UIStroke?
		if stroke then
			stroke.Enabled = on
		end
	end
end

-- PowerLayout.glyphs' gamepad texts -> the buttons they stand for
local PAD_KEYS: { [string]: Enum.KeyCode } = { L1 = Enum.KeyCode.ButtonL1, R1 = Enum.KeyCode.ButtonR1 }

-- Rev 120 (PAD-02): the pad's own L1 / R1 art (Xbox LB / RB, PlayStation L1 / R1; UI/PadGlyph) at the
-- outer ends of the end buttons; rev 121: no glyphs for any other input (PowerLayout.glyphs).
local function drawGlyphs()
	glyphLayer:ClearAllChildren()
	if #placed.modes < 2 or not focused() then
		return
	end
	local ids: { number } = {}
	for _, id in PowerLogic.available(zones()) do
		table.insert(ids, PowerLogic.toWire(id))
	end
	for _, g in PowerLayout.glyphs(placed, ids, inputKind()) do
		local key = PAD_KEYS[g.text]
		if key then
			local plate = PadGlyph.new(key, `Glyph{g.text}`)
			local r = PadHints.fit(g.rect, PadGlyph.width(plate), g.text == "R1")
			plate.Position = UDim2.fromOffset(r.x, r.y)
			plate.Parent = glyphLayer
		end
	end
end

local function fillColor(tint: number, deep: boolean): Color3
	if deep then
		return FILL_DEEP
	end
	if tint < 0.5 then
		return FILL_LOW:Lerp(FILL_MID, tint / 0.5)
	end
	return FILL_MID:Lerp(FILL_HIGH, (tint - 0.5) / 0.5)
end

local function drawBar()
	local now = os.clock()
	local flashing = now < flashUntil
	local view = if meter then PowerLogic.bar(meter.heat, meter.capacity, GuiService.ReducedMotionEnabled) else nil
	local show = placed.bar ~= nil and focused() and (view ~= nil or flashing)
	barFrame.Visible = show
	if not show then
		return
	end
	if flashing then
		-- rev 124: the overheat flashes the bar full (before: empty, so the player never saw it full)
		local flip = math.floor(now * 12) % 2 == 0
		barFill.Size = UDim2.fromScale(1, 1)
		barFill.BackgroundColor3 = if flip then P.bad else fillColor(1, true)
		barFill.BackgroundTransparency = 0
		barFrame.BackgroundColor3 = if flip then P.panel else P.bad
		return
	end
	barFrame.BackgroundColor3 = P.panel
	local v = view :: PowerLogic.Bar
	barFill.Size = UDim2.fromScale(v.fill, 1)
	barFill.BackgroundColor3 = fillColor(v.tint, v.deep)
	barFill.BackgroundTransparency = if v.pulse then 0.25 + 0.25 * math.sin(now * 8) else 0
	-- the cuts: one per serious error (redrawn only when their count changes)
	if barCuts:GetAttribute("Count") ~= #v.cuts then
		barCuts:ClearAllChildren()
		for _, at in v.cuts do
			Kit.new("Frame", {
				Name = "Cut",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(at, 0),
				Size = UDim2.new(0, 2, 1, 0),
				BackgroundColor3 = P.stroke,
				BorderSizePixel = 0,
				ZIndex = 5,
				Parent = barCuts,
			})
		end
		barCuts:SetAttribute("Count", #v.cuts)
	end
end

local function place(button: GuiObject, r: PowerLayout.Rect?)
	button.Visible = r ~= nil
	if r then
		button.Position = UDim2.fromOffset(r.x, r.y)
		button.Size = UDim2.fromOffset(r.w, r.h)
	end
end

-- The touch jump button is hidden while the cluster takes its corner (§8). Restored on leaving focus.
local function setJump(off: boolean)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if off and humanoid then
		if jumpOff ~= humanoid then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
			jumpOff = humanoid
		end
	elseif jumpOff then
		if jumpOff.Parent then
			jumpOff:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		jumpOff = nil
	end
end

-- The focus camera's keep (screen px from the viewport's right edge) for the cluster as it would sit
-- in focus, set also outside focus so a focus starts with it.
local function updateKeep(layout: any)
	local cam = Workspace.CurrentCamera
	if not layout or not cam or not PowerLogic.showsControl(zones()) then
		FocusKeep.set(0, 0)
		return
	end
	local would = PowerLayout.place(layout, { modes = #PowerLogic.available(zones()) })
	local right, bottom = PowerLayout.keep(layout, would)
	local root = host.root
	local safeRight = root.AbsolutePosition.X + root.AbsoluteSize.X
	-- the bottom safe inset is left out (0 on most phones; the keep carries a 12 px gap)
	FocusKeep.set(math.max(0, cam.ViewportSize.X - safeRight) + right * layout.scale, bottom * layout.scale)
end

-- Places the controls for the current state and frame.
local function refresh()
	if not host then
		return
	end
	local list = PowerLogic.available(zones())
	current = PowerLogic.sanitize(current, zones())
	local inFocus = focused()
	local layout = HudController.currentLayout()
	Dialog.fit(host, layout)
	-- rev 157: no cluster on no-fail ice
	meterIce = inFocus and BeamController.canOverheat()
	if layout and inFocus then
		placed = PowerLayout.place(layout, { modes = PowerLogic.controlModes(zones(), meterIce) })
	else
		placed = { modes = {}, jumpHidden = false }
	end
	updateKeep(layout)
	-- the mode buttons, lowest first, in the slots of the open modes
	for _, id in PowerLogic.ORDER do
		local b = modeButtons[id]
		local i = table.find(list, id)
		place(b, if i then placed.modes[i] else nil)
	end
	place(barFrame, placed.bar)
	-- rev 121: the phone toasts stack up from over the centred cluster while it shows
	HudController.setToastFloor(if layout and inFocus then PowerLayout.toastFloor(layout, placed) else nil)
	InputController.setPower(#placed.modes >= 2)
	setJump(inFocus and placed.jumpHidden and layout ~= nil and layout.touchCapable)
	drawModes()
	drawGlyphs()
	drawBar()
	local live = placed.bar ~= nil
	if live and not ticker then
		local acc = 0
		ticker = RunService.Heartbeat:Connect(function(dt)
			acc += dt
			if acc >= 1 / 30 then
				acc = 0
				drawBar()
			end
		end)
	elseif not live and ticker then
		ticker:Disconnect()
		ticker = nil
	end
end

-- ---------------------------------------------------------------------------------------------- input

local function choose(mode: string?)
	if not mode or not PowerLogic.unlocked(mode, zones()) or mode == current then
		return
	end
	current = PowerLogic.sanitize(mode, zones())
	pending = current
	drawModes()
	queueSend()
end

-- The overheat part (OVH-01) sets the meter of the current attempt: heat in serious errors and the
-- capacity (zone capacity x (1 + Overheat Limit)); nil hides the bar (no meter on this block). Rev 157:
-- called every focus frame, it also re-lays the cluster when the focused block's tool changes between
-- one that can overheat and one that cannot (the server's traceSync after the predicted tool).
function PowerController.setMeter(heat: number?, capacity: number?)
	if focused() and BeamController.canOverheat() ~= meterIce then
		task.defer(refresh)
	end
	if type(heat) == "number" and type(capacity) == "number" and capacity > 0 then
		local mt = meter -- called every focus frame (BeamController): the table is reused
		if mt then
			mt.heat, mt.capacity = heat, capacity
		else
			meter = { heat = heat, capacity = capacity }
		end
	else
		meter = nil
	end
end

-- ---------------------------------------------------------------------------------------------- build

-- Spec rev 157: the mode's own icon (Config/PowerIcons), told apart by shape: Low a low pale flame bed,
-- Normal the yellow-orange Heat flame with side licks, Overdrive a wide spiky red fire with a lightning
-- bolt (rev 106 to 156: one flame at three sizes, Overdrive with three speed marks).
local function decorate(button: TextButton, id: string)
	local icon = button:FindFirstChild("Icon") :: Frame?
	if not icon then
		return
	end
	icon.Size = UDim2.fromScale(PowerIcons.BOX, PowerIcons.BOX)
	Kit.drawParts(icon, PowerIcons.parts(id))
	local rim = Kit.stroke(button, RIM, 3)
	rim.Name = "Rim"
	rim.Enabled = false
end

local function buildBar(): Frame
	local bar = Kit.new("Frame", {
		Name = "OverheatBar",
		BackgroundColor3 = P.panel,
		BorderSizePixel = 0,
		Visible = false,
		Parent = host.root,
	})
	Kit.corner(bar, UDim.new(0.5, 0))
	Kit.frost(bar)
	-- a small thermometer at the left end: a bulb and a stem
	local therm = Kit.new("Frame", {
		Name = "Thermometer",
		Size = UDim2.new(0, PowerLayout.BAR_H, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = bar,
	})
	local bulb = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromScale(0.55, 0.55),
		BackgroundColor3 = FILL_HIGH,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = therm,
	})
	Kit.corner(bulb, UDim.new(0.5, 0))
	local stem = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromScale(0.25, 0.5),
		BackgroundColor3 = P.text,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = therm,
	})
	Kit.corner(stem, UDim.new(0.5, 0))
	-- the track right of the thermometer
	local track = Kit.new("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(PowerLayout.BAR_H + 2, 3),
		Size = UDim2.new(1, -(PowerLayout.BAR_H + 6), 1, -6),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = bar,
	})
	barFill = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = FILL_LOW,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = track,
	})
	Kit.corner(barFill, UDim.new(0.5, 0))
	barCuts = Kit.new("Frame", {
		Name = "Cuts",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = track,
	})
	return bar
end

function PowerController.init()
	-- OVH-01: the trace samples melt in this client's mode; the focus feeds the overheat bar
	BeamController.setPowerHooks(PowerController.mode, PowerController.setMeter)
	host = Dialog.host("FocusActions", 7) -- over the HUD (5) and the beam (5), under the FTUE prompt (8)
	for _, id in PowerLogic.ORDER do
		local b = Kit.iconButton(`Power_{id}`, PowerLayout.BUTTON, "", P.panelLight) -- the icon: decorate
		b.Visible = false
		decorate(b, id)
		b:SetAttribute("Mode", id)
		b.Parent = host.root
		b.Activated:Connect(function()
			choose(id)
		end)
		modeButtons[id] = b
	end
	barFrame = buildBar()
	glyphLayer = Kit.new("Frame", {
		Name = "Glyphs",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = host.root,
	})
	for name, n in InputMap.MODE_KEY do
		InputController.on(name, function()
			choose(PowerLogic.forKey(n, zones()))
		end)
	end
	for name, dir in InputMap.MODE_STEP do
		InputController.on(name, function()
			choose(PowerLogic.step(current, dir, zones()))
		end)
	end
end

function PowerController.start(snapshot: { [string]: any })
	local state = snapshot and snapshot.state
	local saved = if type(state) == "table" and type(state.settings) == "table" then state.settings.power else nil
	current = PowerLogic.sanitize(saved, zones())
	HudController.onMode(function()
		refresh()
	end)
	ProfileController.onChanged(function()
		-- the server's saved mode wins once our last choice is confirmed (or was refused)
		local settings = ProfileController.state.settings
		local server = if type(settings) == "table" then settings.power else nil
		if pending and (server == pending or (not sendQueued and os.clock() - sentAt > CONFIRM_WAIT)) then
			pending = nil
		end
		if not pending and not sendQueued and PowerLogic.isMode(server) then
			current = PowerLogic.sanitize(server, zones())
		end
		refresh()
	end)
	host.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(refresh) -- after the HUD has relaid out
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(drawGlyphs)
	UserInputService.GamepadConnected:Connect(drawGlyphs) -- rev 120: another pad's art
	player.CharacterAdded:Connect(function()
		jumpOff = nil -- a new Humanoid starts with Jumping on
		task.defer(refresh)
	end)
	Net.event("Notify").OnClientEvent:Connect(function(kind)
		if kind == "overheat" then
			-- OVH-01: the tool overheated (the server ends the attempt; the single text is this toast);
			-- rev 124: the bar stays, full (BeamController shows the full meter until focus ends)
			flashUntil = os.clock() + FLASH
			HudController.toast(UiText.power.overheated, "bad")
		end
	end)
	refresh()
	task.delay(0.5, refresh) -- the HUD's first layout
end

return PowerController
