--!strict
-- Rare beacons over blocks (GAME_SPEC R35, §8 Rare beacon; RAR-01-AC5) and the comet column (SOC-02).
-- Drawn by every client from replicated block attributes only (Kind, Rarity, Biome, Cracked); the
-- server sends nothing for it and no clock reaches the client.
--
-- * A shared block (Kind "biome" or "comet") whose Rarity is Legendary or rarer carries a soft column
--   of light in its rarity colour, RareWindows.BEACON.height studs over its top; a comet block of a
--   lower tier carries the same column in RareWindows.COMET_COLOR.
-- * Seen by the players in the block's zone (the zone the camera's subject stands in, ZoneLogic.areaAt);
--   at most BEACON.max drawn, the nearest first (RareLogic.nearest). Spec rev 158: and only where the
--   local player's zones and areas reach the block (Logic/EventGate.seesAt: a block in the Heartwood shares
--   the Scar's zone id but stays dark for a player whose Heartwood is closed).
-- * The column is drawn in its true colour (normal blending, Brightness 1) over a darker rim of the
--   same hue, and far off it widens to keep its on-screen width (RareLogic.beaconLook; Studio round 5:
--   additive gold at Brightness 2 read near-white and thin on a phone at 150-188 studs).
-- * Low effects: a static column (no taper, no breathing); otherwise it tapers and breathes slowly.
--   Two beams per beacon either way. No text, timer or HUD element.
-- * Personal blocks never carry one (they have an owner); a shared QA block does, so the
--   RAR-01-AC5 views can stand one up; a cracked block loses it at once.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarities = require(Shared.Config.Rarities)
local RareWindows = require(Shared.Config.RareWindows)
local RareLogic = require(Shared.Logic.RareLogic)
local ZoneLogic = require(Shared.Logic.ZoneLogic)
local EventGate = require(Shared.Logic.EventGate)
local SettingsController = require(script.Parent.SettingsController)
local ProfileController = require(script.Parent.ProfileController)

local RareBeaconController = {}
RareBeaconController.order = 57

local B = RareWindows.BEACON
local PULSE = 0.35 -- breaths per second of the slow brightness swell (full effects only)

type Beacon = { parts: { Instance }, beam: Beam, rim: Beam, low: boolean, color: Color3 }

local player = Players.LocalPlayer
local blocks: { [BasePart]: boolean } = {}
local beacons: { [BasePart]: Beacon } = {}
local lowFx = false
local clock = 0

-- The column colour of a block, or nil when it carries none. `ownerId`: the block's OwnerId (0 shared).
function RareBeaconController.colorOf(kind: any, rarity: any, ownerId: any): Color3?
	local shared = kind == "biome" or kind == "comet" or (kind == "qa" and ownerId == 0)
	if not shared then
		return nil
	end
	if RareLogic.isRare(rarity) then
		return (Rarities.byId[rarity] :: any).color
	end
	if kind == "comet" then
		return RareWindows.COMET_COLOR
	end
	return nil
end

local function removeBeacon(part: BasePart)
	local b = beacons[part]
	if b then
		for _, inst in b.parts do
			inst:Destroy()
		end
		beacons[part] = nil
	end
end

-- The camera's distance to a block (the beacon's width keeps its on-screen size).
local function viewDistance(part: BasePart): number
	local cam = Workspace.CurrentCamera
	return if cam then (cam.CFrame.Position - part.Position).Magnitude else 0
end

local function fit(b: Beacon, part: BasePart)
	local look = RareLogic.beaconLook(b.color, viewDistance(part), b.low)
	b.beam.Width0, b.beam.Width1 = look.width0, look.width1
	b.rim.Width0, b.rim.Width1 = look.rim0, look.rim1
end

local function column(name: string, a0: Attachment, a1: Attachment, color: Color3, low: boolean): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color)
	beam.FaceCamera = true
	beam.LightEmission = 0 -- normal blending: additive gold on a bright sky reads white
	beam.LightInfluence = 0
	beam.Brightness = B.brightness
	beam.Segments = 1
	beam.Transparency = if low
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 0.6),
		})
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.6, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
	return beam
end

local function addBeacon(part: BasePart, color: Color3, low: boolean)
	local top = part.Size.Y / 2
	local base = Instance.new("Attachment")
	base.Name = "RareBeaconBase"
	base.Position = Vector3.new(0, top, 0)
	base.Parent = part
	local tip = Instance.new("Attachment")
	tip.Name = "RareBeaconTop"
	tip.Position = Vector3.new(0, top + B.height, 0)
	tip.Parent = part
	local look = RareLogic.beaconLook(color, viewDistance(part), low)
	local rim = column("RareBeaconRim", base, tip, look.rim, low)
	rim.Parent = part
	local beam = column("RareBeacon", base, tip, look.core, low)
	beam.ZOffset = 0.5 -- in front of its rim
	beam.Parent = part
	local b: Beacon = { parts = { base, tip, rim, beam }, beam = beam, rim = rim, low = low, color = color }
	fit(b, part)
	beacons[part] = b
end

-- The zone the local view stands in (the character, else the camera).
local function hereZone(): (string?, Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local cam = Workspace.CurrentCamera
	local pos = if root and root:IsA("BasePart") then root.Position elseif cam then cam.CFrame.Position else Vector3.zero
	return ZoneLogic.areaAt(pos), pos
end

local function step()
	local now = SettingsController.shown("lowFx") == true
	if now ~= lowFx then
		lowFx = now
		for part in beacons do
			removeBeacon(part) -- rebuilt below in the other style
		end
	end
	local zone, from = hereZone()
	local list: { { key: string, pos: Vector3 } } = {}
	local byKey: { [string]: BasePart } = {}
	local colors: { [BasePart]: Color3 } = {}
	for part in blocks do
		if not part.Parent then
			blocks[part] = nil
			removeBeacon(part)
			continue
		end
		local color = RareBeaconController.colorOf(
			part:GetAttribute("Kind"),
			part:GetAttribute("Rarity"),
			part:GetAttribute("OwnerId")
		)
		if
			color
			and part:GetAttribute("Cracked") ~= true
			and zone ~= nil
			and part:GetAttribute("Biome") == zone
			and EventGate.seesAt(ProfileController.state, part.Position) -- spec rev 158
		then
			local key = part.Name
			byKey[key] = part
			colors[part] = color
			table.insert(list, { key = key, pos = part.Position })
		else
			removeBeacon(part)
		end
	end
	local on = RareLogic.nearest(list, from, B.max)
	for key, part in byKey do
		local b: Beacon? = beacons[part]
		if on[key] then
			if b and b.color ~= colors[part] then
				removeBeacon(part)
			end
			local cur = beacons[part]
			if cur then
				fit(cur, part)
			else
				addBeacon(part, colors[part], lowFx)
			end
		elseif b then
			removeBeacon(part)
		end
	end
end

local function breathe(dt: number)
	if lowFx then
		return
	end
	clock += dt
	local k = 0.5 + 0.5 * math.sin(clock * PULSE * math.pi * 2)
	for _, b in beacons do
		b.beam.Brightness = B.brightness * (0.85 + 0.15 * k) -- never above 1: the hue stays
	end
end

local function track(inst: Instance)
	if inst:IsA("BasePart") then
		blocks[inst] = true
	end
end

local function untrack(inst: Instance)
	if inst:IsA("BasePart") then
		blocks[inst] = nil
		removeBeacon(inst)
	end
end

-- Read-only view for checks: how many beacons are drawn, their block names, whether Low effects draw
-- them, and per block the camera distance and the core's base width (studs).
function RareBeaconController.state(): { [string]: any }
	local names: { string } = {}
	local widths: { [string]: { dist: number, width: number } } = {}
	for part, b in beacons do
		table.insert(names, part.Name)
		widths[part.Name] = { dist = viewDistance(part), width = b.beam.Width0 }
	end
	table.sort(names)
	return { count = #names, blocks = names, low = lowFx, widths = widths }
end

function RareBeaconController.init() end

function RareBeaconController.start(_snapshot: { [string]: any })
	CollectionService:GetInstanceAddedSignal("IceBlock"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("IceBlock"):Connect(untrack)
	for _, inst in CollectionService:GetTagged("IceBlock") do
		track(inst)
	end
	lowFx = SettingsController.shown("lowFx") == true
	local wait = 0
	RunService.RenderStepped:Connect(function(dt: number)
		breathe(dt)
		wait += dt
		if wait >= B.tick then
			wait = 0
			step()
		end
	end)
end

return RareBeaconController
