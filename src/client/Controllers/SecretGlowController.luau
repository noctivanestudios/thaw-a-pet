--!strict
-- Chain clues in the local player's own view (GAME_SPEC R28, design/ACHIEVEMENTS.md spoiler section;
-- SEC-02). The server lists in the state snapshot's `secretLit` only what this player has lit: per chain
-- step done, the frame of its lit look (a stone lantern's window, a star stone's carved star) and, while
-- the chain is open, the frame and the zone of the next step's emblem (Systems/Secrets.litFor). Nothing
-- of a step not yet done reaches the client. The look is drawn here with local parts, so other players
-- see their own: a warm window with a PointLight (lanterns only, at most MAX_LIGHTS), a Neon star on a
-- star stone, and the next zone's emblem in that zone's colour (2-3 small Neon parts, no text). Redrawn
-- only when the list changes.

local Workspace = game:GetService("Workspace")
local SecretLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.SecretLogic)

local ProfileController = require(script.Parent.ProfileController)

local SecretGlowController = {}
SecretGlowController.order = 72

SecretGlowController.MAX_LIGHTS = 4
SecretGlowController.WARM = Color3.fromHex("#FFC86A")
SecretGlowController.STAR = Color3.fromHex("#CFE6FF")

-- A zone's emblem: small blocks in the emblem plane (local X right, Y up; the face is local -Z).
type Glyph = { x: number, y: number, w: number, h: number, r: number? }
local EMBLEMS: { [string]: { color: Color3, parts: { Glyph } } } = {
	coral = { -- a wave of three crests
		color = Color3.fromHex("#FF7F6E"),
		parts = {
			{ x = -0.17, y = -0.06, w = 0.15, h = 0.12 },
			{ x = 0, y = 0.02, w = 0.15, h = 0.12 },
			{ x = 0.17, y = -0.06, w = 0.15, h = 0.12 },
		},
	},
	grotto = { -- a mushroom
		color = Color3.fromHex("#E86FB3"),
		parts = { { x = 0, y = 0.08, w = 0.42, h = 0.14 }, { x = 0, y = -0.09, w = 0.1, h = 0.2 } },
	},
	sanctum = { -- a sun
		color = Color3.fromHex("#E8B33A"),
		parts = {
			{ x = 0, y = 0, w = 0.2, h = 0.2, r = math.rad(45) },
			{ x = 0, y = 0, w = 0.44, h = 0.05 },
			{ x = 0, y = 0, w = 0.05, h = 0.4 },
		},
	},
	pine = { -- a fir
		color = Color3.fromHex("#3FBF8A"),
		parts = {
			{ x = 0, y = -0.02, w = 0.4, h = 0.16 },
			{ x = 0, y = 0.12, w = 0.22, h = 0.14 },
			{ x = 0, y = -0.17, w = 0.08, h = 0.12 },
		},
	},
	polar = { -- a snow star
		color = Color3.fromHex("#6FA8FF"),
		parts = {
			{ x = 0, y = 0, w = 0.46, h = 0.06 },
			{ x = 0, y = 0, w = 0.06, h = 0.42 },
			{ x = 0, y = 0, w = 0.16, h = 0.16, r = math.rad(45) },
		},
	},
}
SecretGlowController.EMBLEMS = EMBLEMS

export type Lit = { kind: string, glow: CFrame, emblem: CFrame?, next: string? }

local folder: Folder? = nil
local drawnKey = ""

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function drawEmblem(parent: Instance, at: CFrame, zone: string)
	local e = EMBLEMS[zone]
	if not e then
		return
	end
	for k, g in e.parts do
		local cf = at * CFrame.new(g.x, g.y, -0.03) * CFrame.Angles(0, 0, g.r or 0)
		part(parent, `Emblem{k}`, Vector3.new(g.w, g.h, 0.06), cf, e.color)
	end
end

-- The lit star covers the carved one (world/Secrets.starStone: centre 1.0, points 0.45 x 1.1 at 0.85):
-- a little larger every way, so no side of it lies in the plane of a carved side (no flicker).
local function drawStar(parent: Instance, at: CFrame)
	part(
		parent,
		"Star",
		Vector3.new(1.08, 0.1, 1.08),
		at * CFrame.Angles(0, math.rad(45), 0),
		SecretGlowController.STAR
	)
	for k = 0, 4 do
		local a = math.rad(90 + 72 * k)
		local cf = at * CFrame.new(math.cos(a) * 0.85, 0, -math.sin(a) * 0.85) * CFrame.Angles(0, a - math.pi / 2, 0)
		part(parent, `Point{k + 1}`, Vector3.new(0.52, 0.1, 1.2), cf, SecretGlowController.STAR)
	end
end

local function valid(e: any): boolean
	return type(e) == "table"
		and typeof(e.glow) == "CFrame"
		and (e.kind == "lantern" or e.kind == "star")
		and (e.emblem == nil or typeof(e.emblem) == "CFrame")
		and (e.next == nil or type(e.next) == "string")
end

local function keyOf(list: { any }): string
	local parts = {}
	for _, e in list do
		if valid(e) then
			local p = (e.glow :: CFrame).Position
			table.insert(parts, string.format("%s%.1f,%.1f,%.1f>%s", e.kind, p.X, p.Y, p.Z, e.next or ""))
		end
	end
	return table.concat(parts, ";")
end

-- Draws `list` (the state's secretLit); returns how many lights it made.
function SecretGlowController.draw(list: { any }): number
	if folder then
		folder:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "ChainGlow"
	local lights = 0
	for i, e in list do
		if valid(e) then
			local lit = e :: Lit
			local group = Instance.new("Model")
			group.Name = `Lit{i}`
			group.Parent = f
			if lit.kind == "lantern" then
				local window = part(group, "Window", Vector3.new(0.72, 0.62, 0.06), lit.glow, SecretGlowController.WARM)
				if lights < SecretGlowController.MAX_LIGHTS then
					local light = Instance.new("PointLight")
					light.Color = SecretGlowController.WARM
					light.Range = 10
					light.Brightness = 1.2
					light.Shadows = false
					light.Parent = window
					lights += 1
				end
			else
				drawStar(group, lit.glow)
			end
			if lit.emblem and lit.next then
				drawEmblem(group, lit.emblem, lit.next)
			end
		end
	end
	f.Parent = Workspace
	folder = f
	return lights
end

local function refresh()
	local list = ProfileController.state.secretLit
	if type(list) ~= "table" then
		list = {}
	end
	local key = keyOf(list)
	if key ~= drawnKey or folder == nil then
		drawnKey = key
		SecretGlowController.draw(list)
	end
end

-- What is drawn now (QA, engine checks): lit groups and lights.
function SecretGlowController.drawn(): (number, number)
	if not folder then
		return 0, 0
	end
	local groups, lights = 0, 0
	for _, g in folder:GetChildren() do
		groups += 1
		for _, d in g:GetDescendants() do
			if d:IsA("PointLight") then
				lights += 1
			end
		end
	end
	return groups, lights
end

function SecretGlowController.init()
	if not SecretLogic.ENABLED then
		return
	end
	ProfileController.onChanged(function(what)
		if what == "state" then
			refresh()
		end
	end)
end

function SecretGlowController.start(_snapshot: { [string]: any })
	if SecretLogic.ENABLED then
		refresh()
	end
end

return SecretGlowController
