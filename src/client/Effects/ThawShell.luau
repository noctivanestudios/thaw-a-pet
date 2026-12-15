--!strict
-- A single frost skin on the focused face. Only real melt moves the fracture
-- front. The server's melt snapshot can also restore a predicted flake.
local Logic = game:GetService("ReplicatedStorage").Shared.Logic
local Biomes = require(Logic.Parent.Config.Biomes)
local FocusFrame = require(Logic.FocusFrame)
local TraceLogic = require(Logic.TraceLogic)
local Regions = require(Logic.ThawRegions)
local Cuts = require(Logic.FractureCuts)
local Shell = {}

type Half = { part: WedgePart, offset: CFrame, size: Vector3 }
type Flake = {
	at: Vector3,
	detached: boolean,
	snow: Part?,
	halves: { Half },
	frost: number,
	cold: Color3,
	start: number?,
	velocity: Vector3,
	spin: Vector3,
}
type Edge = { a: Vector3, b: Vector3, left: Flake, right: Flake?, wall: Part?, lip: Part?, side: Part? }
type Palette = { base: Color3, light: Color3, side: Color3, wall: Color3 }
export type State = {
	palette: Palette,
	face: FocusFrame.Face,
	visual: Model?,
	opacity: { [BasePart]: number },
	plates: { Flake },
	edges: { Edge },
	plan: Regions.Plan,
	layout: { { TraceLogic.Seam } },
	closed: number,
	depth: number,
	flying: { [Flake]: boolean },
	skin: Folder?,
	melt: TraceLogic.State?,
	removed: number,
	quiet: boolean,
}

local LIFE = 0.41
local SKIN = 0.025 -- thin resting faces avoid seeing the internal wedge walls through the ice
local CLEAR = { Ice = true, FrostCap = true, ChipA = true, ChipB = true } :: { [string]: boolean }
-- Birch keeps its original frost. Once the body disappears the remaining
-- plates and cut walls must still carry the colour of the local ice.
local palettes: { [string]: Palette } = {}
for _, biome in Biomes.list do
	local ice = biome.ice
	palettes[biome.id] = if biome.id == "birch"
		then {
			base = Color3.fromRGB(120, 207, 250),
			light = Color3.fromRGB(232, 254, 255),
			side = Color3.fromRGB(83, 178, 222),
			wall = Color3.fromRGB(73, 173, 212),
		}
		else {
			base = ice.color,
			light = ice.accent,
			side = ice.color:Lerp(Color3.new(), 0.15),
			wall = ice.color:Lerp(Color3.new(), 0.22),
		}
end

local function palette(visual: Model?): Palette
	local id = visual and visual:GetAttribute("Biome")
	return if type(id) == "string" and palettes[id] then palettes[id] else palettes.birch
end

local function pose(flake: Flake, cf: CFrame, scale: number, alpha: number, color: Color3)
	for _, half in flake.halves do
		half.part.Size = if flake.detached then half.size * scale else Vector3.new(SKIN, half.size.Y, half.size.Z)
		half.part.CFrame = cf * CFrame.new(half.offset.Position * scale) * half.offset.Rotation
		half.part.Transparency = alpha
		half.part.Color = color
	end
end

local function surface(folder: Folder, name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 1
	part.Parent = folder
	return part
end

local function edge(s: State, folder: Folder, a: Vector3, b: Vector3, flake: Flake)
	for _, e in s.edges do
		if (e.a == a and e.b == b) or (e.a == b and e.b == a) then
			e.right = flake
			return
		end
	end
	table.insert(s.edges, { a = a, b = b, left = flake, right = nil, wall = nil, lip = nil, side = nil })
	local face = s.face
	if math.min((a - face.centre):Dot(face.v), (b - face.centre):Dot(face.v)) > face.hh - 0.001 then
		local cap = surface(folder, "SnowLip")
		cap.Material = Enum.Material.Snow
		cap.Size = Vector3.new((a - b).Magnitude, 0.25, face.depth)
		cap.CFrame = CFrame.fromMatrix((a + b) / 2 - face.n * (face.depth / 2 + 0.023), face.u, face.v, face.n)
		flake.snow = cap
	end
end

-- A bright chipped crest and a steep blue plane only where the old face
-- actually meets the recess. Interior triangle seams never get outlines.
local function bevel(s: State, e: Edge)
	local other = e.right
	local cut = other and other.detached ~= e.left.detached
	local outside = not other and not e.left.detached
	-- Extrude only the remaining silhouette. A rectangular inner slab
	-- would still show through the empty corners after the edges peel.
	if s.removed > 0 and (cut or outside) then
		local side = e.side or surface(assert(s.skin, "missing frost folder"), "IceSide")
		e.side = side
		local face = s.face
		local axis = (e.b - e.a).Unit
		local depth = face.depth + 0.023
		side.Size = Vector3.new((e.b - e.a).Magnitude, depth, 0.02)
		side.CFrame = CFrame.fromMatrix((e.a + e.b) / 2 - face.n * (depth / 2), axis, -face.n)
		side.Color = s.palette.side:Lerp(s.palette.base, math.abs(axis:Dot(face.u)))
		side.Transparency = if cut then 0.46 else 0.54
	elseif e.side then
		e.side.Transparency = 1
	end
	if not other or not cut then
		if e.wall then
			e.wall.Transparency = 1
		end
		if e.lip then
			e.lip.Transparency = 1
		end
		return
	end
	local mid = (e.a + e.b) / 2
	local axis = (e.b - e.a).Unit
	local delta = (if other.detached then other else e.left).at - mid
	delta -= s.face.n * delta:Dot(s.face.n)
	local into = (delta - axis * delta:Dot(axis)).Unit
	local reach = s.depth * (0.53 + 0.26 * math.abs(axis:Dot(s.face.u)))
	local slope = into * reach - s.face.n * s.depth
	local length = (e.a - e.b).Magnitude
	local cf = CFrame.fromMatrix(mid, axis, slope.Unit)
	local wall = e.wall or surface(assert(s.skin, "missing frost folder"), "Fracture")
	e.wall = wall
	wall.Size = Vector3.new(length, slope.Magnitude, 0.018)
	wall.CFrame = cf + slope / 2
	wall.Color = s.palette.wall:Lerp(s.palette.base, (1 + into:Dot(s.face.v)) / 2)
	wall.Transparency = 0.32
	local lip = e.lip or surface(assert(s.skin, "missing frost folder"), "Rime")
	e.lip = lip
	lip.Size = Vector3.new(length, slope.Magnitude * 0.25, 0.025)
	lip.CFrame = cf + slope * 0.08 + s.face.n * 0.018
	lip.Color = s.palette.light
	lip.Transparency = 0.14
end

local function wedge(folder: Folder): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = "Frost"
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = folder
	return part
end

local function plate(
	face: FocusFrame.Face,
	colors: Palette,
	depth: number,
	rng: Random,
	folder: Folder,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	pool: { WedgePart }?,
	index: number
): Flake
	-- Split the longest edge at the foot of its altitude. Both right
	-- triangles share the hypotenuse midpoint with their wedge bounds.
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ac > ab and ac >= bc then
		b, c = c, b
	elseif bc > ab then
		a, c = c, a
	end
	local base = (b - a).Unit
	local foot = a + base * (c - a):Dot(base)
	local up = (c - foot).Unit
	local at = (a + b + c) / 3
	local sign = if (at - face.centre):Dot(face.u) > 0 then 1 else -1
	local unit = math.min(face.hw, face.hh)
	local flake: Flake = {
		at = at - face.n * (SKIN / 2),
		detached = false,
		snow = nil,
		halves = {},
		frost = rng:NextNumber(0.59, 0.74),
		cold = colors.base:Lerp(colors.light, rng:NextNumber(0.38, 1)),
		start = nil,
		velocity = (face.u * sign * rng:NextNumber(0.7, 1.6) + face.v * rng:NextNumber(0.35, 0.9) + face.n * 0.68)
			* unit,
		spin = Vector3.new(rng:NextNumber(-3, 3), sign * rng:NextNumber(3, 6), sign * 2),
	}
	for i, tip in { a, b } do
		local back = (foot - tip).Unit
		local part = if pool then pool[index + i] else wedge(folder)
		table.insert(flake.halves, {
			part = part,
			offset = CFrame.fromMatrix((tip + c) / 2 - at, up:Cross(back), up, back),
			size = Vector3.new(depth, (c - foot).Magnitude, (tip - foot).Magnitude),
		})
	end
	pose(flake, CFrame.new(flake.at), 1, flake.frost, flake.cold)
	return flake
end

local function addPlate(s: State, rng: Random, folder: Folder, a: Vector3, b: Vector3, c: Vector3)
	local flake = plate(s.face, s.palette, s.depth, rng, folder, a, b, c, nil, 0)
	table.insert(s.plates, flake)
	edge(s, folder, a, b, flake)
	edge(s, folder, b, c, flake)
	edge(s, folder, c, a, flake)
end

local function frost(s: State, parent: Model, melt: TraceLogic.State)
	local folder = Instance.new("Folder")
	folder.Name = "ThawShell"
	s.skin = folder
	local face = s.face
	local rng = Random.new(917)
	local function world(p: Vector2): Vector3
		return face.centre
			+ face.n * 0.023
			+ face.u * (p.X * face.hw / (2 * melt.sx))
			+ face.v * (p.Y * face.hh / (2 * melt.sy))
	end
	for _, t in s.plan.plates do
		addPlate(s, rng, folder, world(t.a), world(t.b), world(t.c))
	end
	folder.Parent = parent
end

-- Only the nearest slots need the full thaw pattern. Reuse the remaining
-- slots for single-ring faces, growing the pool on spare build frames.
type Rest = {
	skin: Folder,
	pool: { WedgePart },
	visual: Model?,
	face: number?,
	quiet: boolean?,
	chips: { [BasePart]: number },
}
local rests: { Rest } = {}
local detailed = Regions.plates(Vector2.one, false)
local simple = Regions.plates(Vector2.one, true)
-- Cache by cut and quality, never by block or individual seed.
local cutCache: { [boolean]: { [Cuts.Cut]: { Regions.Plate } } } = {
	[true] = { [Cuts.forSeed(0)] = simple },
	[false] = { [Cuts.forSeed(0)] = detailed },
}

local function idleTiles(part: BasePart, quiet: boolean): { Regions.Plate }
	local seed = part:GetAttribute("Seed")
	local cut = Cuts.forSeed(if type(seed) == "number" then seed else 0)
	local cache = cutCache[quiet]
	if not cache[cut] then
		cache[cut] = Regions.plates(Vector2.one, quiet, nil, cut)
	end
	return cache[cut]
end

local distant = Regions.plates(Vector2.one, true, true)
local focused: Model? = nil

function Shell.detailCount(quiet: boolean): number
	return if quiet then 1 else 2
end

function Shell.warm(quiet: boolean, budget: number, count: number): number
	local added = 0
	local detail = Shell.detailCount(quiet)
	for i = 1, math.max(count, detail) do
		if added >= budget then
			break
		end
		if not rests[i] then
			local skin = Instance.new("Folder")
			skin.Name = "IdleFrost"
			rests[i] = { skin = skin, pool = {}, visual = nil, face = nil, quiet = nil, chips = {} }
		end
		local r = rests[i]
		local tiles = if i > detail then distant elseif quiet then simple else detailed
		while #r.pool < 2 * #tiles and added < budget do
			table.insert(r.pool, wedge(r.skin))
			added += 1
		end
	end
	return added
end

local function show(r: Rest, visible: boolean)
	local visual = r.visual
	if visible and visual and visual.Parent then
		for _, child in visual:GetChildren() do
			if child:IsA("BasePart") and (child.Name == "ChipA" or child.Name == "ChipB") then
				r.chips[child] = child.LocalTransparencyModifier
				child.LocalTransparencyModifier = 1
			end
		end
		r.skin.Parent = visual
	else
		r.skin.Parent = nil
		for chip, alpha in r.chips do
			if chip.Parent then
				chip.LocalTransparencyModifier = alpha
			end
		end
		table.clear(r.chips)
	end
end

local function resting(visual: Model): Rest?
	for _, r in rests do
		if r.visual == visual then
			return r
		end
	end
	return nil
end

function Shell.forget(visual: Model)
	local r = resting(visual)
	if r then
		show(r, false)
		r.visual, r.face = nil, nil
	end
end

export type Target = { model: Model, part: BasePart, distance: number }

function Shell.nearby(targets: { Target }, eye: Vector3, quiet: boolean)
	local detail = Shell.detailCount(quiet)
	local tier: { [Model]: boolean } = {}
	for i, target in targets do
		tier[target.model] = i <= detail
	end
	for i, r in rests do
		if r.visual and tier[r.visual] ~= (i <= detail) then
			Shell.forget(r.visual)
		end
	end
	for rank, target in targets do
		local visual, part = target.model, target.part
		local tiles = if rank > detail then distant elseif quiet then simple else detailed
		local r = resting(visual)
		if not r then
			for i, slot in rests do
				if (i <= detail) == (rank <= detail) and not slot.visual and #slot.pool >= 2 * #tiles then
					r = slot
					break
				end
			end
		end
		if not r or #r.pool < 2 * #tiles then
			continue
		end
		local k = FocusFrame.pickFace(part.CFrame, part.Size, eye, r.face, 0.25)
		if r.face == k and r.quiet == quiet then
			continue
		end
		show(r, false)
		r.visual, r.face, r.quiet = visual, k, quiet
		local face = FocusFrame.face(part.CFrame, part.Size, k)
		local colors = palette(visual)
		local rng = Random.new(917)
		local function world(p: Vector2): Vector3
			return face.centre + face.n * 0.023 + face.u * (p.X * face.hw) + face.v * (p.Y * face.hh)
		end
		local facets: { Regions.Plate } = if rank > detail then tiles else idleTiles(part, quiet)
		for i, t in facets do
			plate(face, colors, SKIN, rng, r.skin, world(t.a), world(t.b), world(t.c), r.pool, 2 * (i - 1))
		end
		for i = 2 * #tiles + 1, #r.pool do
			r.pool[i].Transparency = 1
		end
		show(r, visual ~= focused)
	end
end

local function focus(visual: Model?)
	if focused then
		local prev = resting(focused)
		if prev then
			show(prev, true)
		end
	end
	focused = visual
	if visual then
		local r = resting(visual)
		if r then
			show(r, false)
		end
	end
end

local function restore(s: State)
	for part, alpha in s.opacity do
		if part.Parent then
			part.LocalTransparencyModifier = alpha
		end
	end
	table.clear(s.opacity)
end

function Shell.release(s: State?)
	if s then
		restore(s)
		focus(nil)
		if s.skin then
			s.skin:Destroy()
		end
	end
end

local function peel(s: State, m: TraceLogic.State, hand: Vector3?, now: number): boolean
	local changed = false
	-- Keep the last plates in place until the authoritative breakout replaces
	-- them with moving shards. A late sync may still reopen the last seam.
	if TraceLogic.complete(m) then
		return false
	end
	local closed = Regions.closedLength(m)
	if closed == s.closed and s.melt == m then
		return false
	end
	s.melt, s.closed = m, closed
	local share = closed / math.max(1e-9, s.plan.total)
	for i, f in s.plates do
		local t = s.plan.plates[i]
		local gone = Regions.detached(m, t, share, not t.outer or s.plates[t.outer].detached)
		if f.detached == gone then
			continue
		end
		changed = true
		f.detached = gone
		s.removed += if gone then 1 else -1
		if not gone then
			s.flying[f] = nil
			pose(f, CFrame.new(f.at), 1, f.frost, f.cold)
		elseif hand and not s.quiet then
			local start = now + math.min(0.05, (hand - f.at).Magnitude * 0.008)
			local outer = t.outer and s.plates[t.outer]
			if outer and s.flying[outer] and outer.start then
				start = math.max(start, outer.start + 0.022)
			end
			f.start = start
			s.flying[f] = true
		else
			for _, half in f.halves do
				half.part.Transparency = 1
			end
		end
	end
	if changed then
		for _, e in s.edges do
			bevel(s, e)
		end
	end
	return changed
end

local function reveal(s: State)
	local chipped = s.removed > 0
	for _, flake in s.plates do
		if not flake.detached then
			for _, half in flake.halves do
				half.part.Transparency = if chipped then flake.frost - 0.28 else flake.frost
			end
		end
	end
	for part, original in s.opacity do
		local hide = chipped or part.Name == "ChipA" or part.Name == "ChipB"
		part.LocalTransparencyModifier = if hide then 1 else original
		if part.Name == "FrostCap" then
			for _, flake in s.plates do
				local snow = flake.snow
				if snow then
					snow.Color = part.Color
					snow.Size = Vector3.new(snow.Size.X, part.Size.Y, snow.Size.Z)
					snow.Transparency = if chipped and not flake.detached then part.Transparency else 1
				end
			end
		end
	end
end

function Shell.step(
	prev: State?,
	parent: Model,
	face: FocusFrame.Face,
	visual: Model?,
	melt: TraceLogic.State,
	hand: Vector3?,
	quiet: boolean,
	now: number,
	layout: { { TraceLogic.Seam } },
	seed: number
): State
	local s: State
	if not prev or prev.face ~= face or quiet ~= prev.quiet or prev.layout ~= layout or prev.visual ~= visual then
		Shell.release(prev)
		s = {
			palette = palette(visual),
			face = face,
			visual = nil,
			opacity = {},
			plates = {},
			edges = {},
			plan = Regions.plan(melt, layout, seed, quiet, Cuts.forSeed(seed)),
			layout = layout,
			closed = -1,
			depth = math.min(face.hw * 0.23, face.hh * 0.23, face.depth * 0.16),
			flying = {},
			skin = nil,
			melt = nil,
			removed = 0,
			quiet = quiet,
		}
		if visual then
			frost(s, parent, melt)
		end
	else
		s = prev
	end
	-- Wait for the matching biome visual before drawing the first plate.
	if not visual then
		return s
	end
	local sync = s.melt ~= melt
	local changed = (sync or melt.melted > 0 or melt.burst > 0 or next(melt.dirty) ~= nil)
		and peel(s, melt, if sync then nil else hand, now)
	if s.visual ~= visual then
		for _, f in s.plates do
			if f.snow then
				f.snow.Transparency = 1
			end
		end
		restore(s)
		s.visual = visual
		focus(visual)
		if visual then
			for _, part in visual:GetChildren() do
				if part:IsA("BasePart") and CLEAR[part.Name] then
					s.opacity[part] = part.LocalTransparencyModifier
				end
			end
		end
		changed = true
	end
	if changed then
		reveal(s)
	end
	for f in s.flying do
		local age = now - (f.start or now)
		if age < 0 then
			continue
		end
		local t = math.min(1, age / LIFE)
		local pos = f.at
			+ face.n * (s.depth * (t - 0.5) + SKIN / 2)
			+ f.velocity * age
			- face.v * (math.min(face.hw, face.hh) * 0.74 * t * t)
		local spin = f.spin * age
		pose(
			f,
			CFrame.new(pos) * CFrame.Angles(spin.X, spin.Y, spin.Z),
			1 - 0.88 * t,
			0.32 + 0.68 * t,
			s.palette.light:Lerp(s.palette.base, math.min(1, t * 3))
		)
		if t >= 1 then
			s.flying[f] = nil
		end
	end
	return s
end

return Shell
