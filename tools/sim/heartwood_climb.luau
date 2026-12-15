--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Studio QA of build 60 (A5): can a player climb a buttress? Builds the world offline and runs
-- Heartwood.climb on the Heartwood: walking only, with base-speed jumps (CLIMB.hop cells) and with long
-- jumps (`--hop <cells>`, default 30). A jump's reach across is its run speed times its air time (0.54 s at
-- JumpHeight 7.2): hop 9 is the base 16 studs a second, hop 13 Speed level 8 (24), hop 30 level 40 (56).
-- Prints, per group (each buttress, the tree, the roots'
-- other pieces, the dressing ...), its standing spots and how many are reached, and the highest reached
-- spots. With `--section` it also prints each buttress's cross-section (its top across the fin) at a few
-- distances from the trunk's face. From the repository root:
--
--   lune run tools/sim/heartwood_climb.luau [--hop 30] [--section]
local env = require("./lune_env")
require("./world_env").install(env)
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Shared = env.game:GetService("ReplicatedStorage").Shared
local World = env.require(WB.World)
local Heartwood = env.require(WB.Heartwood)
local HL = env.require(Shared.HeartwoodLayout)

local longHop, section = 30, false
for i, v in process.args do
	if v == "--hop" then
		longHop = tonumber(process.args[i + 1]) or longHop
	elseif v == "--section" then
		section = true
	end
end

local t0 = os.clock()
local root = World.buildDetached()
local hw = root:FindFirstChild("Heartwood")
print(string.format("world built in %.1f s", os.clock() - t0))

local function report(label, c)
	print(string.format("%s: %d of %d standing spots reached", label, c.reached, c.spots))
	local names = {}
	for g in c.groups do
		table.insert(names, g)
	end
	table.sort(names)
	for _, g in names do
		local grp = c.groups[g]
		if grp.reached > 0 or string.match(g, "^Buttress") then
			print(
				string.format(
					"  %-16s spots %6d  reached %6d  highest %s",
					g,
					grp.spots,
					grp.reached,
					if grp.reached > 0 then string.format("%.1f", grp.highest) else "-"
				)
			)
			if grp.entry and string.match(g, "^Buttress") then
				print("      in: " .. grp.entry)
			end
		end
	end
	print("  the way up to the highest (from it back down):")
	for q, w in c.way do
		if q > 40 then
			break
		end
		print(string.format("    %6.1f  %s  (%.0f, %.0f)", w.y, w.name, w.at.X, w.at.Z))
	end
	print("  highest reached:")
	for _, t in c.top do
		print(string.format("    %6.1f  %s  (%.0f, %.0f)", t.y, t.name, t.at.X, t.at.Z))
	end
end

for _, run in
	{ { "walk", false, nil }, { "jumps (base speed)", true, nil }, { `jumps (hop {longHop})`, true, longHop } }
do
	local t1 = os.clock()
	local c = Heartwood.climb(hw, run[2], run[3])
	report(string.format("%s [%.1f s]", run[1], os.clock() - t1), c)
end

if section then
	-- the top across each fin (the highest collidable part on a vertical line) every 1.5 studs
	local roots = hw:FindFirstChild(Heartwood.ROOTS_NAME, true)
	local bearings = Heartwood.buttressBearings()
	for i, az in bearings do
		local bm = roots:FindFirstChild("Buttress" .. i)
		local d = Vector3.new(math.cos(az), 0, math.sin(az))
		local side = Vector3.new(-d.Z, 0, d.X)
		local ps = {}
		for _, p in bm:GetDescendants() do
			if p:IsA("BasePart") and p.CanCollide then
				table.insert(ps, p)
			end
		end
		print(`Buttress{i}: Flare {bm:GetAttribute("Flare")} Top {bm:GetAttribute("Top")}`)
		for _, r in { 46, 52, 60, 70, 82, 96 } do
			local row = {}
			for q = -16, 16 do
				local at = HL.TREE + d * r + side * (q * 1.5)
				local top = -1
				for _, p in ps do
					local o = p.CFrame:PointToObjectSpace(Vector3.new(at.X, p.Position.Y, at.Z))
					local u = p.CFrame:VectorToObjectSpace(Vector3.yAxis)
					-- coarse: sample the line every 0.5 stud from the part's top bound down
					local h = p.Size / 2
					for y = 70, 0, -0.5 do
						local l = o + u * (y - p.Position.Y)
						if math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z then
							local inside = true
							if p:IsA("WedgePart") then
								inside = l.Y * h.Z - l.Z * h.Y <= 0
							end
							if inside then
								if y > top then
									top = y
								end
								break
							end
						end
					end
				end
				table.insert(row, if top < 0 then "  ." else string.format("%3d", math.round(top)))
			end
			print(string.format("  r %3d %s", r, table.concat(row, "")))
		end
	end
end
