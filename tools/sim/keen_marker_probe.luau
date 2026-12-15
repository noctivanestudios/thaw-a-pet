--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- The Keen nose marker (spec rev 89) on a 667 x 375 phone at the default follow camera (12.5 studs
-- behind the head, 15 degrees down, FOV 70; the SkillFx.spec projection): for blocks 3, 5 and 8 studs
-- tall straight ahead at 20-200 studs, the marker's height in studs and px, its top and bottom row,
-- the block's top row and the rarity chip's top row (shown within 70 studs of the camera). With
-- `--dump <file>` it also writes the marker's pieces (size, CFrame, colour, material) at the near size
-- as JSON for an offline render. From the repository root:
--
--   lune run tools/sim/keen_marker_probe.luau [--dump <file.json>]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local env = require("./lune_env")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local L = env.require(env.game:GetService("ReplicatedStorage").Shared.Logic.SkillFxLogic)

local PHONE_W, PHONE_H, FOV = 667, 375, 70
local function project(cam, p)
	local l = cam:PointToObjectSpace(p)
	local depth = -l.Z
	local k = PHONE_H / (2 * math.tan(math.rad(FOV) / 2) * depth)
	return PHONE_W / 2 + l.X * k, PHONE_H / 2 - l.Y * k
end
local HEAD = Vector3.new(0, 4.5, 0)
local a = math.rad(15)
local cam = CFrame.lookAt(HEAD + Vector3.new(0, 12.5 * math.sin(a), 12.5 * math.cos(a)), HEAD)
local chip = { lift = 0.8, px = 70, range = 70 }

print("block  dist  H(studs) band  px    top  bottom  blockTop  chipTop")
for _, bh in { 3, 5, 8 } do
	for _, d in { 20, 35, 50, 70, 75, 90, 120, 150, 200 } do
		local st = L.newKeenMarker()
		local block = CFrame.new(0, bh / 2, -d)
		L.keenMarkerFrame(st, block, Vector3.new(bh, bh, bh), cam, PHONE_H, FOV, 0, true, chip)
		local base = st.cframes[1] * st.offsets[1]:Inverse()
		local _, bottom = project(cam, base.Position)
		local _, top = project(cam, (base * CFrame.new(0, st.height, 0)).Position)
		local _, blockTop = project(cam, Vector3.new(0, bh, -d))
		local _, anchor = project(cam, Vector3.new(0, bh + chip.lift, -d))
		local camDist = (cam.Position - Vector3.new(0, bh, -d)).Magnitude
		local chipTop = if camDist <= chip.range then string.format("%7.1f", anchor - chip.px) else "      -"
		print(
			string.format(
				"%5d %5d %8.2f %5d %5.1f %6.1f %7.1f %9.1f %s",
				bh,
				d,
				st.height,
				st.band,
				bottom - top,
				top,
				bottom,
				blockTop,
				chipTop
			)
		)
	end
end

local args = process.args
for i, v in args do
	if v == "--dump" and args[i + 1] then
		local sizes, offsets = L.keenLayout(L.KEEN_H[1])
		local out = { height = L.KEEN_H[1], pieces = {} }
		for j, piece in L.KEEN_PIECES do
			local c = if piece.rim then L.KEEN_RIM else L.KEEN_COLOR
			table.insert(out.pieces, {
				name = piece.name,
				rim = piece.rim,
				size = { sizes[j].X, sizes[j].Y, sizes[j].Z },
				cframe = { offsets[j]:GetComponents() }, -- x y z, then the rotation matrix by rows
				color = { c.R, c.G, c.B },
			})
		end
		-- phone scenes: a 5-stud block straight ahead (10 degrees off) on the default camera, the marker
		-- as keenMarkerFrame places it (mid-sway)
		out.scenes = {}
		for _, d in { 90, 150 } do
			local st = L.newKeenMarker()
			local s = math.rad(10)
			local block = CFrame.new(d * math.sin(s), 2.5, -d * math.cos(s))
			L.keenMarkerFrame(st, block, Vector3.new(5, 5, 5), cam, PHONE_H, FOV, 0.4, false, chip)
			local scene = {
				dist = d,
				height = st.height,
				block = { cframe = { block:GetComponents() }, size = { 5, 5, 5 } },
				camera = { cam:GetComponents() },
				pieces = {},
			}
			for j, cf in st.cframes do
				table.insert(scene.pieces, {
					size = { st.sizes[j].X, st.sizes[j].Y, st.sizes[j].Z },
					cframe = { cf:GetComponents() },
				})
			end
			table.insert(out.scenes, scene)
		end
		fs.writeFile(args[i + 1], serde.encode("json", out, true))
		print(`wrote {args[i + 1]}`)
	end
end
