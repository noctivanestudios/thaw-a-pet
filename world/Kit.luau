--!strict
-- Part helpers for the deterministic world builders. One geometric language (GAME_SPEC §7): massive
-- square forms, stepped silhouettes, clean colour planes, SmoothPlastic by default.

local Kit = {}

export type Props = {
	material: Enum.Material?,
	transparency: number?,
	collide: boolean?,
	query: boolean?,
	touch: boolean?,
	shape: Enum.PartType?,
	reflectance: number?,
	castShadow: boolean?,
}

-- Spec rev 153 (owner 2026-12-08: "no balls, circles or ovals in the models: stepped squares and
-- rectangles, as for the pets"): while `Kit.square` is on, a Cylinder or Ball asked of Kit.part is built
-- as a Block of the same size and turn: a lying cylinder becomes a square beam, a standing one a square
-- post, a flat disc a square plate. The Radiant Scar was built so first; since the map-wide pass
-- (2026-12-09, BUILD_VERSION 33) it is on for the whole world (the hub, every zone, the Heartwood), and
-- the builders that kept a round look of their own build a stepped one instead (patches, ponds, path
-- bends, wheels, slick sheets, the hub's warm circle and court). world/RoundLint fails a build that
-- still has a round part.
Kit.square = true

function Kit.part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, props: Props?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		if props.material then
			p.Material = props.material
		end
		if props.transparency then
			p.Transparency = props.transparency
		end
		if props.collide ~= nil then
			p.CanCollide = props.collide
		end
		if props.query ~= nil then
			p.CanQuery = props.query
		end
		if props.touch ~= nil then
			p.CanTouch = props.touch
		end
		local round = props.shape == Enum.PartType.Cylinder or props.shape == Enum.PartType.Ball
		if props.shape and not (Kit.square and round) then
			p.Shape = props.shape
		end
		if props.reflectance then
			p.Reflectance = props.reflectance
		end
		if props.castShadow ~= nil then
			p.CastShadow = props.castShadow
		end
	end
	p.Parent = parent
	return p
end

-- A wheel in the blocky style (map-wide pass 2026-12-09: no round world parts). The pieces of a wheel of
-- diameter `d` and thickness `thick` in its own frame: the axle along X (as a Roblox cylinder's), the
-- wheel in local Y and Z. `spoked` false: a stepped plank disc (a full-height middle plank and two
-- shorter side planks that butt it) with a hub proud of both faces, for a cart's small wheel. `spoked`
-- true: an octagonal rim of eight planks (alternate thickness, so the planks that cross at a corner
-- never share a face plane), two crossing spokes into the middle of the planks they meet, each thinner
-- than the rim and than the other, and a hub, for a big wheel (a sheave). The first piece's `suffix` is "" so it keeps the wheel's own name.
export type WheelPiece = { suffix: string, size: Vector3, offset: CFrame }
function Kit.wheelPieces(d: number, thick: number, spoked: boolean?): { WheelPiece }
	local out: { WheelPiece } = {}
	if not spoked then
		table.insert(out, { suffix = "", size = Vector3.new(thick, d, 0.6 * d), offset = CFrame.identity })
		for k, side in { -1, 1 } do
			table.insert(out, {
				suffix = `Plank{k}`,
				size = Vector3.new(thick, 0.6 * d, 0.2 * d),
				offset = CFrame.new(0, 0, side * 0.4 * d),
			})
		end
		table.insert(
			out,
			{ suffix = "Hub", size = Vector3.new(thick + 0.16, 0.3 * d, 0.3 * d), offset = CFrame.identity }
		)
		return out
	end
	local band = 0.13 * d -- the rim planks' width (radial)
	local mid = d / 2 * math.cos(math.pi / 8) - band / 2 -- the planks' centre line (inradius)
	local side = 2 * (mid + band / 2) * math.tan(math.pi / 8) -- the octagon's side on the planks' outer face
	for k = 0, 7 do
		local a = k * math.pi / 4
		table.insert(out, {
			suffix = if k == 0 then "" else `Rim{k}`,
			-- alternate planks 0.08 thicker: where they cross, their faces lie 0.04 apart (CoplanarLint.EPS 0.025)
			size = Vector3.new(thick + (if k % 2 == 0 then 0 else 0.08), band, side),
			offset = CFrame.Angles(a, 0, 0) * CFrame.new(0, mid, 0),
		})
	end
	for k, a in { 0, math.pi / 2 } do
		table.insert(out, {
			suffix = `Spoke{k}`,
			-- each spoke 0.08 thinner than the last: faces 0.04 apart from the rim's and each other's
			size = Vector3.new(thick - 0.08 * k, 2 * mid, 0.3 * band + 0.1),
			offset = CFrame.Angles(a, 0, 0),
		})
	end
	table.insert(
		out,
		{ suffix = "Hub", size = Vector3.new(thick + 0.36, 0.24 * d, 0.24 * d), offset = CFrame.identity }
	)
	return out
end

function Kit.wedge(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

function Kit.folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function Kit.model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- A block standing on the ground: `pos` is the centre of its bottom face.
function Kit.onGround(
	parent: Instance,
	name: string,
	size: Vector3,
	pos: Vector3,
	yaw: number,
	color: Color3,
	props: Props?
): Part
	local cf = CFrame.new(pos + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, yaw, 0)
	return Kit.part(parent, name, size, cf, color, props)
end

-- A stepped tower: `steps` blocks shrinking upwards (the stepped silhouette of the art direction).
function Kit.stepped(
	parent: Instance,
	name: string,
	base: Vector3,
	pos: Vector3,
	yaw: number,
	steps: number,
	shrink: number,
	color: Color3,
	color2: Color3
): Model
	local m = Kit.model(parent, name)
	local y = 0
	local size = base
	for i = 1, steps do
		local c = if i % 2 == 0 then color2 else color
		Kit.onGround(m, `Step{i}`, size, pos + Vector3.new(0, y, 0), yaw, c)
		y += size.Y
		size = Vector3.new(size.X * shrink, size.Y, size.Z * shrink)
	end
	return m
end

-- Poisson-disc style scatter in a rectangle (deterministic for a seed). `avoid` returns true for
-- spots that must stay empty. No rows and no grids (owner rule, RLT lessons 7/28).
function Kit.scatter(
	rng: Random,
	center: Vector3,
	halfX: number,
	halfZ: number,
	count: number,
	minGap: number,
	avoid: ((Vector3) -> boolean)?
): { Vector3 }
	local out: { Vector3 } = {}
	local tries = 0
	while #out < count and tries < count * 60 do
		tries += 1
		local p = center + Vector3.new((rng:NextNumber() * 2 - 1) * halfX, 0, (rng:NextNumber() * 2 - 1) * halfZ)
		local ok = not (avoid and avoid(p))
		if ok then
			for _, q in out do
				if (q - p).Magnitude < minGap then
					ok = false
					break
				end
			end
		end
		if ok then
			table.insert(out, p)
		end
	end
	return out
end

-- A sign board with a SurfaceGui on its front face.
function Kit.sign(parent: Instance, name: string, size: Vector3, cf: CFrame, title: string, sub: string?): Part
	local board = Kit.part(parent, name, size, cf, Color3.fromHex("#3A2A20"), { material = Enum.Material.WoodPlanks })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board
	local function label(text: string, y: number, h: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(0.92, h)
		l.Position = UDim2.fromScale(0.04, y)
		l.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
		l.TextScaled = true
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.6
		l.Text = text
		l.Parent = gui
	end
	if sub then
		label(title, 0.06, 0.52, Color3.fromHex("#FFF4DC"))
		label(sub, 0.6, 0.32, Color3.fromHex("#BFE6FF"))
	else
		label(title, 0.15, 0.7, Color3.fromHex("#FFF4DC"))
	end
	return board
end

-- Layout signature of a folder: names, rounded positions, sizes, rotation, material and colour (RLT
-- L9). Positions and sizes count to 0.01 stud: anti-flicker fixes move faces by 0.02 to 0.3, and a
-- whole stud hid them, so a saved world kept the flickering geometry (owner review 2026-12-04).
-- Rotation is the full orientation (pitch, yaw, roll) to 0.01 degree: with yaw alone a tilt or roll
-- edit kept the saved world and skipped its lint (Codex audit 3.6).
local function c(x: number): number
	return math.round(x * 100)
end

-- an angle (radians) in 0.01 degree, 0..35999, so -180 and 180 read alike
local function a(x: number): number
	return c(math.deg(x)) % 36000
end

function Kit.signature(root: Instance): string
	local parts = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local p = d.Position
			local rx, ry, rz = d.CFrame:ToOrientation()
			table.insert(
				parts,
				string.format(
					"%s:%d,%d,%d:%d,%d,%d:%d,%d,%d:%s:%s:%s",
					d.Name,
					c(p.X),
					c(p.Y),
					c(p.Z),
					c(d.Size.X),
					c(d.Size.Y),
					c(d.Size.Z),
					a(rx),
					a(ry),
					a(rz),
					d.Material.Name,
					d.Color:ToHex(),
					d.MaterialVariant
				)
			)
		end
	end
	table.sort(parts)
	local h = 5381
	for _, s in parts do
		for i = 1, #s do
			h = (h * 33 + string.byte(s, i)) % 4294967296
		end
	end
	return string.format("%08x:%d", h, #parts)
end

return Kit
