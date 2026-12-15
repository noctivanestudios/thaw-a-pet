--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Houses at player scale (owner 2026-12-08, design/owner-input/2026-12-08-houses-scale.md): builds the
-- world offline (world_env.luau) and prints, for every house-like model LogicLint knows
-- (LogicLint.DWELLINGS) plus the Forge smithy and the hub pens' galleries, its size, its door (height,
-- width, door height over the R15 avatar), its floor, the eaves over the floor and the clear height
-- over the middle of its floor (the lowest part over the floor's centre column, walls left out), and
-- each zone's and landmark's part count. The Polar observatory's eyepiece and observing bridge get
-- their own line (eyepiece over the platform it stands on, stair rise / run / width).
--
--   lune run tools/sim/houses_probe.luau                    pine and polar (and forge) only (fast)
--   lune run tools/sim/houses_probe.luau --all              the whole world (hub and every zone)

local process = require("@lune/process")
local Vector3 = require("@lune/roblox").Vector3
local env = require("./lune_env")
require("./world_env").install(env)

local all = false
for _, a in process.args do
	if a == "--all" then
		all = true
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local LogicLint = env.require(WB.LogicLint)

local AVATAR = 5.2 -- R15 default height (LogicLint keeps a margin: 5.5)

local root
if all then
	root = env.require(WB.World).buildDetached()
else
	local Kit = env.require(WB.Kit)
	local Biome = env.require(WB.Biome)
	local Materials = env.require(WB.Materials)
	root = env.globals.Instance.new("Model")
	root.Name = "World"
	local folder = Kit.folder(root, "Biomes")
	for _, id in { "pine", "polar", "forge" } do
		Materials.apply(Biome.build(folder, id), id)
	end
end

local function partsOf(m)
	local out = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- world-axis box of a part (rotated parts by their corners)
local function boxOf(p)
	local h = p.Size / 2
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local c = p.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
				lo = lo:Min(c)
				hi = hi:Max(c)
			end
		end
	end
	return lo, hi
end

local function boundsOf(list)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in list do
		local a, b = boxOf(p)
		lo, hi = lo:Min(a), hi:Max(b)
	end
	return lo, hi
end

local function f1(n)
	return if n == nil or n ~= n or math.abs(n) == math.huge then "-" else string.format("%.1f", n)
end

local function labelOf(m)
	return string.lower(
		m.Name
			.. " "
			.. tostring(m:GetAttribute("PropKind") or "")
			.. " "
			.. tostring(m:GetAttribute("Architectural") or "")
	)
end

local function isHouse(m)
	local label = labelOf(m)
	if string.find(label, "lamp") then
		return false
	end
	for _, w in LogicLint.DWELLINGS do
		if string.find(label, w, 1, true) then
			return true
		end
	end
	return string.find(label, "smithy", 1, true) ~= nil
end

local rows = {}
local function report(zone, m)
	local list = partsOf(m)
	if #list == 0 then
		return
	end
	local lo, hi = boundsOf(list)
	local floorTop = lo.Y
	local floor = nil
	for _, p in list do
		if string.match(p.Name, "^Floor") then
			local _, b = boxOf(p)
			if b.Y > floorTop or not floor then
				floorTop, floor = b.Y, p
			end
		end
	end
	-- the door: a part named Door / *Door, or the opening between DoorJambL / DoorJambR under DoorHead
	local doorH, doorW = nil, nil
	local jl, jr, head
	for _, p in list do
		local n = p.Name
		if n == "DoorJambL" then
			jl = p
		elseif n == "DoorJambR" then
			jr = p
		elseif n == "DoorHead" then
			head = p
		elseif (string.match(n, "^Door%d*$") or string.match(n, "Door$")) and p.Transparency < 0.95 then
			local a, b = boxOf(p)
			local h = b.Y - a.Y
			local w = math.max(math.min(p.Size.X, p.Size.Z), math.max(p.Size.X, p.Size.Z))
			if not doorH or h > doorH then
				doorH, doorW = h, w
			end
		end
	end
	if jl and jr and head then
		local _, ha = boxOf(head)
		local la = boxOf(jl)
		doorH = (head.CFrame.Position.Y - head.Size.Y / 2) - math.max(floorTop, la.Y)
		local a, b = jl.CFrame.Position, jr.CFrame.Position
		doorW = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude - (jl.Size.X + jr.Size.X) / 2
		local _ = ha
	end
	-- eaves: the lowest Roof part
	local eaves = math.huge
	for _, p in list do
		if string.match(p.Name, "^Roof") and p.Transparency < 0.95 then
			local a = boxOf(p)
			eaves = math.min(eaves, a.Y)
		end
	end
	-- clear height inside: the lowest overhead part of the house (a beam, the roof; not a wall or post
	-- standing on the floor, nor furniture, which is not in the model) over the middle 70 % of its floor
	local clear = nil
	if floor then
		local fa, fb = boxOf(floor)
		local c, h = (fa + fb) / 2, (fb - fa) * 0.35
		local best = math.huge
		for _, p in list do
			-- roof planes are measured by the eaves (a sloped plane's box reads lower than its underside)
			-- (a hanging kettle or a curtain that does not collide is no ceiling)
			if p ~= floor and p.CanCollide and not string.match(p.Name, "^Roof") then
				local a, b = boxOf(p)
				if
					a.Y > floorTop + 2.5
					and a.X < c.X + h.X
					and b.X > c.X - h.X
					and a.Z < c.Z + h.Z
					and b.Z > c.Z - h.Z
				then
					best = math.min(best, a.Y)
				end
			end
		end
		if best < math.huge then
			clear = best - floorTop
		end
	end
	table.insert(rows, {
		zone = zone,
		name = if m:GetAttribute("PropKind") then `{m.Name} ({m:GetAttribute("PropKind")})` else m.Name,
		size = hi - lo,
		parts = #list,
		doorH = doorH,
		doorW = doorW,
		floorTop = floorTop - lo.Y,
		eaves = if eaves < math.huge then eaves - floorTop else nil,
		clear = clear,
	})
end

local areas = {}
if root:FindFirstChild("Hub") then
	table.insert(areas, { id = "hub", root = root.Hub })
end
for _, b in root.Biomes:GetChildren() do
	table.insert(areas, { id = string.gsub(b.Name, "^Biome_", ""), root = b })
end
table.sort(areas, function(a, b)
	return a.id < b.id
end)

print("zone parts (area / landmark):")
for _, a in areas do
	local lm = a.root:FindFirstChild("Landmark")
	print(string.format("  %-8s %6d / %s", a.id, #partsOf(a.root), if lm then tostring(#partsOf(lm)) else "-"))
	local seen = {}
	for _, d in a.root:GetDescendants() do
		if d:IsA("Model") and isHouse(d) and not d:GetAttribute("Indoor") and d.Name ~= "Approach" then
			-- the outermost house-like model only (a wing inside an observatory model is its own row)
			local up, inner = d.Parent, false
			while up and up ~= a.root do
				if seen[up] then
					inner = true
				end
				up = up.Parent
			end
			seen[d] = true
			if not inner or d.Name == "Wing" then
				report(a.id, d)
			end
		end
	end
end

print("")
print("house rows (studs; avatar R15 " .. AVATAR .. "):")
print("zone\tmodel\tsize (x y z)\tparts\tdoor h x w\tdoor/avatar\tfloor\teaves over floor\tclear over floor centre")
for _, r in rows do
	print(
		string.format(
			"%s\t%s\t%s x %s x %s\t%d\t%s x %s\t%s\t%s\t%s\t%s",
			r.zone,
			r.name,
			f1(r.size.X),
			f1(r.size.Y),
			f1(r.size.Z),
			r.parts,
			f1(r.doorH),
			f1(r.doorW),
			if r.doorH then string.format("%.2f", r.doorH / AVATAR) else "-",
			f1(r.floorTop),
			f1(r.eaves),
			f1(r.clear)
		)
	)
end

-- the observatory's eyepiece and the platform under it
local polar = root.Biomes:FindFirstChild("Biome_polar")
local lm = polar and polar:FindFirstChild("Landmark")
local scope = lm and lm:FindFirstChild("Telescope", true)
if scope then
	local eye = scope:FindFirstChild("Eyepiece", true)
	local ep = eye.CFrame.Position
	local best, bestPart = -math.huge, nil
	for _, p in partsOf(lm) do
		if not p:IsDescendantOf(scope) and p.CanCollide and p.Transparency < 0.95 then
			local a, b = boxOf(p)
			local up = p.CFrame.UpVector
			if
				math.abs(up.Y) > 0.9
				and b.Y <= ep.Y - 1
				and a.X < ep.X + 2.5
				and b.X > ep.X - 2.5
				and a.Z < ep.Z + 2.5
				and b.Z > ep.Z - 2.5
				and math.min(p.Size.X, p.Size.Z) >= 2
			then
				if b.Y > best then
					best, bestPart = b.Y, p
				end
			end
		end
	end
	print("")
	print(
		string.format(
			"observatory eyepiece at y %.2f; highest standable floor within 2.5 studs: %s (%s) -> eyepiece %.2f over it (LogicLint %.1f-%.1f)",
			ep.Y,
			f1(best),
			if bestPart then bestPart:GetFullName() else "-",
			ep.Y - best,
			LogicLint.EYEPIECE.lo,
			LogicLint.EYEPIECE.hi
		)
	)
	local chair = lm:FindFirstChild("ObserverChair", true)
	if chair then
		local seat = chair:FindFirstChild("Seat")
		if seat then
			local _, sb = boxOf(seat)
			local flat = Vector3.new(ep.X - seat.CFrame.Position.X, 0, ep.Z - seat.CFrame.Position.Z).Magnitude
			print(
				string.format(
					"observer's chair seat top %.2f: a seated eye (seat + 2.6) %.2f vs the eyepiece %.2f; %.1f studs from it across",
					sb.Y,
					sb.Y + 2.6,
					ep.Y,
					flat
				)
			)
		end
	end
	local survey = LogicLint.survey(root, { zone = nil })
	for zone, list in survey do
		for _, f in list.flights do
			if string.find(f, "Bridge") or string.find(f, "Gallery") or string.find(f, "Cabin") then
				print(`  flight {zone}: {f}`)
			end
		end
		for _, d in list.doors do
			if not string.find(d, "Cluster") then
				print(`  door {zone}: {d}`)
			end
		end
	end
end
