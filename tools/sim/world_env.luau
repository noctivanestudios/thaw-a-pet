--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Offline instance tree for the world builders (world/) and their lints, on top of lune_env. Not the
-- Roblox engine: plain Lua objects with the members the builders use (Instance.new, Parent, Name,
-- properties with engine defaults, children, attributes, tags, IsA, GetDescendants, Destroy, Clone,
-- Model GetPivot / PivotTo / GetBoundingBox / ScaleTo, BasePart Position) and the datatypes and enums
-- of Lune's @lune/roblox. No physics and no rendering. `Workspace:Raycast` hits parts only (no
-- terrain). Spheres and circular cylinders use their actual shape. Other parts use their oriented
-- box. A ray that starts inside a part does not hit it. Supports `RaycastParams` filters and
-- CanQuery for ConnectLint's short downward rays on a detached build. The Workspace carries
-- the attribute `OfflineDom` = true so a spec can tell this stand-in from Studio. The offline
-- `Random` is lune_env's xorshift stream, not Roblox's: a world built here has the generator's rules
-- and shapes, not the Studio layout.
--
--   local env = require("./lune_env")
--   require("./world_env").install(env)
--   local World = env.require(env.game:GetService("ServerStorage").WorldBuilders.World)

local roblox = require("@lune/roblox")

local Vector3, CFrame, Color3, Enum = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local WorldEnv = {}

-- class -> superclass (anything not listed derives from Instance)
local SUPER: { [string]: string } = {
	PVInstance = "Instance",
	BasePart = "PVInstance",
	FormFactorPart = "BasePart",
	Part = "FormFactorPart",
	WedgePart = "FormFactorPart",
	CornerWedgePart = "BasePart",
	SpawnLocation = "Part",
	Model = "PVInstance",
	Folder = "Instance",
	PointLight = "Light",
	SpotLight = "Light",
	SurfaceLight = "Light",
	Frame = "GuiObject",
	ViewportFrame = "GuiObject",
	TextLabel = "GuiObject",
	ImageLabel = "GuiObject",
	TextButton = "GuiButton",
	ImageButton = "GuiButton",
	GuiButton = "GuiObject",
	ScrollingFrame = "GuiObject",
}

local function isA(className: string, want: string): boolean
	local c: string? = className
	while c do
		if c == want then
			return true
		end
		c = SUPER[c] or (if c ~= "Instance" then "Instance" else nil)
	end
	return false
end

local function defaults(className: string): { [string]: any }
	if isA(className, "GuiObject") then
		local gui = { ZIndex = 1, Visible = true, BackgroundTransparency = 0 }
		if className == "TextLabel" or className == "TextButton" then
			gui.TextTransparency = 0
		end
		return gui
	end
	if isA(className, "BasePart") then
		local d = {
			Anchored = false,
			Size = Vector3.new(4, 1, 2),
			CFrame = CFrame.new(),
			PivotOffset = CFrame.new(),
			Color = Color3.fromRGB(163, 162, 165),
			Material = Enum.Material.Plastic,
			MaterialVariant = "",
			Transparency = 0,
			Reflectance = 0,
			CanCollide = true,
			CanQuery = true,
			CanTouch = true,
			CastShadow = true,
			Locked = false,
			Massless = false,
			TopSurface = Enum.SurfaceType.Smooth,
			BottomSurface = Enum.SurfaceType.Smooth,
		}
		if isA(className, "Part") then
			d.Shape = Enum.PartType.Block
		end
		if className == "SpawnLocation" then
			d.Neutral = true
			d.Duration = 10
			d.Enabled = true
		end
		return d
	end
	return {}
end

-- classes whose unknown property reads are errors (an emulator gap shows up instead of a nil)
local STRICT = { BasePart = true, Model = true, Folder = true }
local function strictOf(className: string): boolean
	for k in STRICT do
		if isA(className, k) then
			return true
		end
	end
	return false
end

local Inst = {}
local methods = {}

local function new(className: string)
	local o = {
		_class = className,
		_name = className,
		_p = defaults(className),
		_children = {},
		_parent = nil,
		_attrs = {},
		_tags = {},
		_pivot = nil, -- Model.WorldPivot once set
		_scale = 1,
		_part = isA(className, "BasePart"),
		_strict = strictOf(className),
	}
	return setmetatable(o, Inst)
end

-- bumped whenever the tree or a part's box changes: the raycast index is rebuilt after that
local geomVersion = 0

local function setParent(self, parent)
	local old = rawget(self, "_parent")
	if old == parent then
		return
	end
	geomVersion += 1
	if rawget(self, "_destroyed") then
		error(`The Parent property of {rawget(self, "_name")} is locked`, 3)
	end
	if old then
		local list = rawget(old, "_children")
		local i = table.find(list, self)
		if i then
			table.remove(list, i)
		end
	end
	rawset(self, "_parent", parent)
	if parent then
		table.insert(rawget(parent, "_children"), self)
	end
end

Inst.__index = function(self, k)
	local m = methods[k]
	if m then
		return m
	end
	if k == "ClassName" then
		return rawget(self, "_class")
	elseif k == "Name" then
		return rawget(self, "_name")
	elseif k == "Parent" then
		return rawget(self, "_parent")
	elseif k == "Position" and rawget(self, "_part") then
		return rawget(self, "_p").CFrame.Position
	elseif k == "Orientation" and rawget(self, "_part") then
		local rx, ry, rz = rawget(self, "_p").CFrame:ToOrientation()
		return Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
	elseif k == "WorldPivot" and rawget(self, "_class") == "Model" then
		return self:GetPivot()
	elseif k == "PrimaryPart" and rawget(self, "_class") == "Model" then
		return rawget(self, "_p").PrimaryPart
	end
	local v = rawget(self, "_p")[k]
	if v ~= nil then
		return v
	end
	for _, c in rawget(self, "_children") do
		if rawget(c, "_name") == k then
			return c
		end
	end
	if rawget(self, "_strict") then
		error(`{k} is not a valid member of {rawget(self, "_class")} "{rawget(self, "_name")}" (offline)`, 2)
	end
	return nil
end

Inst.__newindex = function(self, k, v)
	if k == "CFrame" or k == "Size" or k == "Position" then
		geomVersion += 1
	end
	if k == "Parent" then
		setParent(self, v)
	elseif k == "Name" then
		rawset(self, "_name", tostring(v))
	elseif k == "Position" and rawget(self, "_part") then
		local p = rawget(self, "_p")
		p.CFrame = p.CFrame.Rotation + v
	elseif k == "WorldPivot" then
		rawset(self, "_pivot", v)
	elseif k == "ClassName" then
		error("ClassName is read-only", 2)
	else
		rawget(self, "_p")[k] = v
	end
end

Inst.__tostring = function(self)
	return rawget(self, "_name")
end

function methods.IsA(self, className: string): boolean
	return isA(rawget(self, "_class"), className)
end

function methods.GetChildren(self)
	return table.clone(rawget(self, "_children"))
end

function methods.GetDescendants(self)
	local out = {}
	local function walk(n)
		for _, c in rawget(n, "_children") do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end

function methods.FindFirstChild(self, name: string, recursive: boolean?)
	for _, c in rawget(self, "_children") do
		if rawget(c, "_name") == name then
			return c
		end
	end
	if recursive then
		for _, c in rawget(self, "_children") do
			local f = c:FindFirstChild(name, true)
			if f then
				return f
			end
		end
	end
	return nil
end

function methods.WaitForChild(self, name: string)
	local c = self:FindFirstChild(name)
	assert(c, `WaitForChild: {name} not in {rawget(self, "_name")} (offline: nothing will add it)`)
	return c
end

function methods.FindFirstChildOfClass(self, className: string)
	for _, c in rawget(self, "_children") do
		if rawget(c, "_class") == className then
			return c
		end
	end
	return nil
end

function methods.FindFirstChildWhichIsA(self, className: string)
	for _, c in rawget(self, "_children") do
		if c:IsA(className) then
			return c
		end
	end
	return nil
end

function methods.FindFirstAncestor(self, name: string)
	local a = rawget(self, "_parent")
	while a do
		if rawget(a, "_name") == name then
			return a
		end
		a = rawget(a, "_parent")
	end
	return nil
end

function methods.FindFirstAncestorWhichIsA(self, className: string)
	local a = rawget(self, "_parent")
	while a do
		if a:IsA(className) then
			return a
		end
		a = rawget(a, "_parent")
	end
	return nil
end

function methods.IsDescendantOf(self, ancestor): boolean
	local a = rawget(self, "_parent")
	while a do
		if a == ancestor then
			return true
		end
		a = rawget(a, "_parent")
	end
	return false
end

function methods.IsAncestorOf(self, descendant): boolean
	return descendant:IsDescendantOf(self)
end

function methods.GetFullName(self): string
	local parts = {}
	local n = self
	while n do
		table.insert(parts, 1, rawget(n, "_name"))
		n = rawget(n, "_parent")
	end
	return table.concat(parts, ".")
end

function methods.Destroy(self)
	for _, c in table.clone(rawget(self, "_children")) do
		c:Destroy()
	end
	setParent(self, nil)
	rawset(self, "_destroyed", true)
end

function methods.ClearAllChildren(self)
	for _, c in table.clone(rawget(self, "_children")) do
		c:Destroy()
	end
end

local function cloneTree(self, copies)
	local o = new(rawget(self, "_class"))
	copies[self] = o
	rawset(o, "_name", rawget(self, "_name"))
	rawset(o, "_p", table.clone(rawget(self, "_p")))
	rawset(o, "_attrs", table.clone(rawget(self, "_attrs")))
	rawset(o, "_tags", table.clone(rawget(self, "_tags")))
	rawset(o, "_pivot", rawget(self, "_pivot"))
	rawset(o, "_scale", rawget(self, "_scale"))
	for _, c in rawget(self, "_children") do
		cloneTree(c, copies).Parent = o
	end
	return o
end

function methods.Clone(self)
	local copies = {}
	local root = cloneTree(self, copies)
	-- Rebind internal references (PrimaryPart, trail attachments) after all children exist.
	for _, copy in copies do
		local props = rawget(copy, "_p")
		for key, value in props do
			if type(value) == "table" and copies[value] then
				props[key] = copies[value]
			end
		end
	end
	return root
end

function methods.SetAttribute(self, name: string, value: any)
	rawget(self, "_attrs")[name] = value
end

function methods.GetAttribute(self, name: string): any
	return rawget(self, "_attrs")[name]
end

function methods.GetAttributes(self)
	return table.clone(rawget(self, "_attrs"))
end

function methods.AddTag(self, tag: string)
	rawget(self, "_tags")[tag] = true
end

function methods.RemoveTag(self, tag: string)
	rawget(self, "_tags")[tag] = nil
end

function methods.HasTag(self, tag: string): boolean
	return rawget(self, "_tags")[tag] == true
end

function methods.GetTags(self)
	local out = {}
	for t in rawget(self, "_tags") do
		table.insert(out, t)
	end
	table.sort(out)
	return out
end

-- geometry -------------------------------------------------------------------------------------------

local function partsUnder(self)
	local out = {}
	for _, d in self:GetDescendants() do
		if rawget(d, "_part") then
			table.insert(out, d)
		end
	end
	return out
end

-- Box of `parts` in the frame `rot` (rotation only): centre (world) and size.
local function boxIn(parts, rot)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in parts do
		local cf, s = rawget(p, "_p").CFrame, rawget(p, "_p").Size
		local rel = rot:ToObjectSpace(cf)
		local c = rel.Position
		local h = s / 2
		local e = Vector3.new(
			math.abs(rel.RightVector.X) * h.X + math.abs(rel.UpVector.X) * h.Y + math.abs(rel.LookVector.X) * h.Z,
			math.abs(rel.RightVector.Y) * h.X + math.abs(rel.UpVector.Y) * h.Y + math.abs(rel.LookVector.Y) * h.Z,
			math.abs(rel.RightVector.Z) * h.X + math.abs(rel.UpVector.Z) * h.Y + math.abs(rel.LookVector.Z) * h.Z
		)
		lo = lo:Min(c - e)
		hi = hi:Max(c + e)
	end
	if lo.X == math.huge then
		return rot, Vector3.zero
	end
	return rot * CFrame.new((lo + hi) / 2), hi - lo
end

function methods.GetPivot(self)
	if rawget(self, "_part") then
		return rawget(self, "_p").CFrame
	end
	local pivot = rawget(self, "_pivot")
	if pivot then
		return pivot
	end
	-- a model whose pivot was never set: the centre of its bounding box (world axes)
	local cf = boxIn(partsUnder(self), CFrame.new())
	return cf
end

function methods.PivotTo(self, target)
	geomVersion += 1
	if rawget(self, "_part") then
		rawget(self, "_p").CFrame = target
		return
	end
	local delta = target * self:GetPivot():Inverse()
	for _, d in self:GetDescendants() do
		if rawget(d, "_part") then
			local p = rawget(d, "_p")
			p.CFrame = delta * p.CFrame
		elseif rawget(d, "_class") == "Model" and rawget(d, "_pivot") then
			rawset(d, "_pivot", delta * rawget(d, "_pivot"))
		end
	end
	rawset(self, "_pivot", target)
end

function methods.GetBoundingBox(self)
	return boxIn(partsUnder(self), self:GetPivot().Rotation)
end

function methods.GetExtentsSize(self)
	local _, size = self:GetBoundingBox()
	return size
end

function methods.GetScale(self)
	return rawget(self, "_scale")
end

function methods.ScaleTo(self, scale: number)
	geomVersion += 1
	local f = scale / rawget(self, "_scale")
	local pivot = self:GetPivot()
	for _, d in self:GetDescendants() do
		if rawget(d, "_part") then
			local p = rawget(d, "_p")
			local rel = pivot:ToObjectSpace(p.CFrame)
			p.CFrame = pivot * (rel.Rotation + rel.Position * f)
			p.Size = p.Size * f
		end
	end
	rawset(self, "_scale", scale)
end

-- raycasts -------------------------------------------------------------------------------------------

local CELL = 16 -- X/Z grid of the raycast index

local RaycastParams = {
	new = function()
		return {
			FilterType = Enum.RaycastFilterType.Exclude,
			FilterDescendantsInstances = {},
			IgnoreWater = false,
			RespectCanCollide = false,
			CollisionGroup = "Default",
		}
	end,
}

local function cellKey(cx: number, cz: number): number
	return cx * 100000 + cz
end

-- grid cell -> parts under `ws` whose world box covers it (rebuilt when geomVersion moved on)
local function rayIndex(ws)
	local cache = rawget(ws, "_rayIndex")
	if cache and cache.version == geomVersion then
		return cache.cells
	end
	local cells = {}
	for _, p in partsUnder(ws) do
		local _, size = boxIn({ p }, CFrame.new())
		local c = rawget(p, "_p").CFrame.Position
		local lo, hi = c - size / 2, c + size / 2
		for cx = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
			for cz = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
				local k = cellKey(cx, cz)
				local list = cells[k]
				if not list then
					list = {}
					cells[k] = list
				end
				table.insert(list, p)
			end
		end
	end
	rawset(ws, "_rayIndex", { version = geomVersion, cells = cells })
	return cells
end

local function under(p, list): boolean
	for _, a in list do
		if p == a or p:IsDescendantOf(a) then
			return true
		end
	end
	return false
end

-- Sphere or finite circular cylinder along local X. The near cap is the
-- only possible flat entry. For the cylinder wall, project onto the YZ plane.
local function enterRound(cf, o, d, h, cylinder: boolean)
	local radius2 = h.Y * h.Y
	if cylinder and math.abs(o.X) > h.X and o.X * d.X < 0 then
		local sign = if o.X > 0 then 1 else -1
		local t = (sign * h.X - o.X) / d.X
		if t <= 1 and (o.Y + t * d.Y) ^ 2 + (o.Z + t * d.Z) ^ 2 <= radius2 then
			return t, cf:VectorToWorldSpace(Vector3.new(sign, 0, 0))
		end
	end
	-- First root of |o + t*d|^2 = radius^2. Using the cross
	-- product avoids subtracting two large squares for a distant origin.
	local x = if cylinder then 0 else o.X
	local dx = if cylinder then 0 else d.X
	local a = dx * dx + d.Y * d.Y + d.Z * d.Z
	local dot = x * dx + o.Y * d.Y + o.Z * d.Z
	if a == 0 or dot >= 0 or x * x + o.Y * o.Y + o.Z * o.Z <= radius2 then
		return nil
	end
	local cross2 = (o.Y * d.Z - o.Z * d.Y) ^ 2 + (o.Z * dx - x * d.Z) ^ 2 + (x * d.Y - o.Y * dx) ^ 2
	local disc = a * radius2 - cross2
	if disc < 0 then
		return nil
	end
	local t = (-dot - math.sqrt(disc)) / a
	if t <= 0 or t > 1 or (cylinder and math.abs(o.X + t * d.X) > h.X) then
		return nil
	end
	local normal = Vector3.new(x + t * dx, o.Y + t * d.Y, o.Z + t * d.Z).Unit
	return t, cf:VectorToWorldSpace(normal)
end

-- Where the segment origin..origin + dir enters `p` (fraction 0..1 and world normal), nil
-- when it misses or starts inside.
local function enter(p, origin, dir)
	local props = rawget(p, "_p")
	local cf, size = props.CFrame, props.Size
	local o, d, h = cf:PointToObjectSpace(origin), cf:VectorToObjectSpace(dir), size / 2
	if props.Shape == Enum.PartType.Cylinder and size.Y == size.Z then
		return enterRound(cf, o, d, h, true)
	elseif props.Shape == Enum.PartType.Ball and size.X == size.Y and size.Y == size.Z then
		return enterRound(cf, o, d, h, false)
	end
	if math.abs(o.X) < h.X and math.abs(o.Y) < h.Y and math.abs(o.Z) < h.Z then
		return nil
	end
	local t0, t1, axis, sign = 0, 1, 0, 0
	for i, k in { "X", "Y", "Z" } do
		local oi, di, hi = o[k], d[k], h[k]
		if math.abs(di) < 1e-9 then
			if math.abs(oi) > hi then
				return nil
			end
		else
			local a, b = (-hi - oi) / di, (hi - oi) / di
			local s = -1
			if a > b then
				a, b = b, a
				s = 1
			end
			if a > t0 then
				t0, axis, sign = a, i, s
			end
			t1 = math.min(t1, b)
			if t0 > t1 then
				return nil
			end
		end
	end
	if axis == 0 then
		return nil
	end
	local n = Vector3.new(if axis == 1 then sign else 0, if axis == 2 then sign else 0, if axis == 3 then sign else 0)
	return t0, cf:VectorToWorldSpace(n)
end

local function raycast(ws, origin, dir, params)
	params = params or RaycastParams.new()
	local cells = rayIndex(ws)
	local lo, hi = origin:Min(origin + dir), origin:Max(origin + dir)
	local best, bestT, bestN = nil, math.huge, nil
	local seen = {}
	for cx = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
		for cz = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
			for _, p in cells[cellKey(cx, cz)] or {} do
				if seen[p] then
					continue
				end
				seen[p] = true
				local props = rawget(p, "_p")
				if not props.CanQuery or (params.RespectCanCollide and not props.CanCollide) then
					continue
				end
				local inList = under(p, params.FilterDescendantsInstances)
				if (params.FilterType == Enum.RaycastFilterType.Exclude) == inList then
					continue
				end
				local t, n = enter(p, origin, dir)
				if t and t < bestT then
					best, bestT, bestN = p, t, n
				end
			end
		end
	end
	if not best then
		return nil
	end
	return {
		Instance = best,
		Position = origin + dir * bestT,
		Normal = bestN,
		Distance = dir.Magnitude * bestT,
		Material = rawget(best, "_p").Material,
	}
end

-- services and globals --------------------------------------------------------------------------------

local Instance = {
	new = function(className: string, parent: any?)
		local o = new(className)
		if parent then
			o.Parent = parent
		end
		return o
	end,
}
WorldEnv.Instance = Instance

local function service(name: string)
	local s = new("Folder")
	rawset(s, "_class", name)
	rawset(s, "_name", name)
	rawset(s, "_strict", false)
	return s
end

-- Installs the instance tree into lune_env: the Instance global and the datatypes and enums every
-- module loaded afterwards sees, plus CollectionService and a Workspace (a plain container).
function WorldEnv.install(env)
	local g = env.globals
	g.Instance = Instance
	g.Enum = Enum
	for _, k in
		{
			"Font",
			"UDim",
			"UDim2",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"NumberRange",
			"ColorSequence",
			"ColorSequenceKeypoint",
			"BrickColor",
			"Rect",
			"PhysicalProperties",
		}
	do
		g[k] = roblox[k]
	end
	g.task = {
		wait = function()
			return 0
		end,
		spawn = function(f, ...)
			f(...)
		end,
		defer = function(f, ...)
			f(...)
		end,
		-- no scheduler offline: delayed work never runs (SAFE-01: Guard's aggregated rate report; the specs
		-- flush it themselves with Guard.flushDrops)
		delay = function() end,
	}
	g.RaycastParams = RaycastParams
	local workspace = service("Workspace")
	rawset(workspace, "Raycast", raycast)
	workspace:SetAttribute("OfflineDom", true)
	local terrain = service("Terrain")
	terrain.Parent = workspace
	env.services.Workspace = workspace
	g.workspace = workspace
	env.services.CollectionService = {
		AddTag = function(_, inst, tag)
			inst:AddTag(tag)
		end,
		RemoveTag = function(_, inst, tag)
			inst:RemoveTag(tag)
		end,
		HasTag = function(_, inst, tag)
			return inst:HasTag(tag)
		end,
		GetTagged = function(_, tag)
			local out = {}
			for _, d in workspace:GetDescendants() do
				if d:HasTag(tag) then
					table.insert(out, d)
				end
			end
			return out
		end,
	}
	return env
end

return WorldEnv
