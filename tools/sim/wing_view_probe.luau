--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Wing view probe (moth polish 2026-12-09, Studio QA: the Starlight Moth's wing seen edge on read as a
-- stick across its body). For each winged species and each wing (rig group WingL / WingR), the share
-- of the wing's panel area that faces a camera: sum(area x |normal . view|) / sum(area), over views from
-- every azimuth (5 degree steps) at the elevations players see a pet from (10..60 degrees), at rest and
-- at flap angles (the rig's own turn about the pet's long axis). A flat wing seen exactly edge on scores
-- 0; the worst view per wing and the views under STICK are printed.
--
--   lune run tools/sim/wing_view_probe.luau [id,id,...]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Shared = env.game:GetService("ReplicatedStorage").Shared
local PetBuilder = env.require(Shared.PetBuilder)

local STICK = 0.15 -- face share under which a wing reads as a stick
local FLAPS = { -10, 0, 12, 30 } -- degrees: rest, the down-stroke, the idle shuffle, a happy flutter
local ids = {}
for id in string.gmatch(process.args[1] or "night_moth,starlight_moth", "[^,]+") do
	table.insert(ids, id)
end

-- the thin axis of a part is its panel normal; area of the other two (a wedge is half a box)
local function panel(part)
	local s = part.Size
	local cf = part.CFrame
	local axes = { { s.X, cf.XVector, s.Y * s.Z }, { s.Y, cf.YVector, s.X * s.Z }, { s.Z, cf.ZVector, s.X * s.Y } }
	table.sort(axes, function(a, b)
		return a[1] < b[1]
	end)
	local area = axes[1][3]
	if part.ClassName == "WedgePart" then
		area *= 0.5
	end
	return axes[1][2], area
end

for _, id in ids do
	local model = PetBuilder.build(id, "normal", { sparkle = false })
	local pp = model.PrimaryPart
	local pivot = pp.CFrame * pp.PivotOffset
	print(string.format("%s (pet faces -Z; view = direction from the pet to the camera)", id))
	for _, group in { "WingL", "WingR" } do
		local side = if group == "WingR" then 1 else -1
		local panels = {}
		for _, part in model:GetDescendants() do
			-- the panels only (markings ride on them)
			local mark = string.find(part.Name, "^WingStar") or string.find(part.Name, "^WingEyeSpot")
			if part:IsA("BasePart") and part:GetAttribute("Rig") == group and not mark then
				local n, area = panel(part)
				table.insert(panels, { n = pivot:VectorToObjectSpace(n), area = area, name = part.Name })
			end
		end
		local worst, worstAt, sticks = math.huge, "", 0
		local total = 0
		for _, flap in FLAPS do
			local turn = CFrame.Angles(0, 0, math.rad(side * flap))
			for el = 10, 60, 10 do
				for az = 0, 355, 5 do
					local e, a = math.rad(el), math.rad(az)
					-- az 0 = in front of the pet (-Z), 90 = its right (+X)
					local v = Vector3.new(math.cos(e) * math.sin(a), math.sin(e), -math.cos(e) * math.cos(a))
					local sum, area = 0, 0
					for _, p in panels do
						sum += p.area * math.abs((turn * p.n):Dot(v))
						area += p.area
					end
					local f = sum / area
					total += 1
					if f < STICK then
						sticks += 1
					end
					if f < worst then
						worst, worstAt = f, string.format("az %d el %d flap %d", az, el, flap)
					end
				end
			end
		end
		print(
			string.format(
				"  %s: %d panels; worst face share %.3f (%s); views under %.2f: %d of %d",
				group,
				#panels,
				worst,
				worstAt,
				STICK,
				sticks,
				total
			)
		)
	end
	model:Destroy()
end
