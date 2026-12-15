--!strict
-- The world builds deterministically with zero placement-lint failures in the lobby and every zone
-- (owner rule: no rows, mirrors, even arcs, grids, bare blocks or floating decor), and the zones
-- form one connected chain (GAME_SPEC R13, §7 rev 3): no portals, a frost barrier at every zone
-- exit but the last, and every zone carries the ice field its blocks spawn in (§3 placement; rev 20:
-- no fixed places; rev 28: every class over the whole depth, bigger ones leaning deeper).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local World = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("World")) :: any
local PlacementLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("PlacementLint")) :: any
local ConnectLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("ConnectLint")) :: any
local CoplanarLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("CoplanarLint")) :: any
local LogicLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("LogicLint")) :: any
local Bounds = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Bounds")) :: any
local Kit = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Kit")) :: any
local LakeIce = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("LakeIce")) :: any
local Landmarks = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Landmarks")) :: any
local PineHouse = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("PineHouse")) :: any
local Heartwood = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Heartwood")) :: any
local Scenery = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Scenery")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared:WaitForChild("Config"):WaitForChild("Biomes"))
local HubLayout = require(Shared.HubLayout) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local SlickLogic = require(Shared.Logic.SlickLogic) :: any
local SecretLogic = require(Shared.Logic.SecretLogic) :: any
local SecretProps = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Secrets")) :: any
local Ejecta = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Ejecta")) :: any
local SecretCatalogue = require(
	game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Secrets"):WaitForChild("Catalogue")
) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local WorldLimits = require(Shared.Logic.WorldLimits) :: any
local HeartwoodLayout = require(Shared.HeartwoodLayout) :: any -- SCAR-04
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any -- SCAR-04

local CLASS_ORDER = { "small", "medium", "large", "titan", "core" }
-- More than a zone's 30 blocks: every capped class at its cap and Small and Medium well above their
-- expected counts (19.5 and 7.8 fresh, IceSpawnLogic.classCounts), so an unlucky run of rolls still
-- finds places.
local FULL_ZONE = { core = 1, titan = 1, large = 3, medium = 12, small = 25 }

-- Closed boundary (owner playtest 2026-12-04: "why can I get through here?") ------------------------

-- the boundary must reach this far above the highest top a player can stand on near a wall
local CLEAR_ABOVE = 40
local NEAR_EDGE = 30 -- "near a wall": within this many studs inside the wall face

type Box = { part: BasePart, lo: Vector3, hi: Vector3, boundary: boolean, wallTop: boolean }

-- A part of the wall structure a player could walk along once on top: wall bodies, snow lips, crests
-- (not the ledges at their feet) and the bridges over the gate passages.
local function isWallTop(p: BasePart): boolean
	local node: Instance? = p.Parent
	while node do
		if node:IsA("Folder") and (node.Name == "Walls" or node.Name == "Bounds") then
			return not string.find(p.Name, "Ledge")
		end
		if node:IsA("Model") and (node.Name == "ExitGate" or node.Name == "ZoneGate") then
			return p.Name == "Bridge" or p.Name == "BridgeSnow"
		end
		node = node.Parent
	end
	return false
end

local function isBoundary(p: BasePart): boolean
	local node: Instance? = p
	while node do
		if Bounds.isBoundary(node) then
			return true
		end
		node = node.Parent
	end
	return false
end

-- Every collidable part of the world as a world-space box (tops at or below 0.6 are floor).
local function collidable(root: Instance): { Box }
	local out: { Box } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			local lo, hi = Bounds.aabb(d)
			table.insert(out, { part = d, lo = lo, hi = hi, boundary = isBoundary(d), wallTop = isWallTop(d) })
		end
	end
	return out
end

local function gapXZ(a: Box, b: Box): number
	local gx = math.max(0, b.lo.X - a.hi.X, a.lo.X - b.hi.X)
	local gz = math.max(0, b.lo.Z - a.hi.Z, a.lo.Z - b.hi.Z)
	return math.sqrt(gx * gx + gz * gz)
end

-- Spatial hash over XZ (cell 8 studs) for neighbour queries within `reach`.
local CELL = 8
local function hashOf(list: { Box }, reach: number): { [string]: { Box } }
	local h: { [string]: { Box } } = {}
	for _, b in list do
		for cx = math.floor((b.lo.X - reach) / CELL), math.floor((b.hi.X + reach) / CELL) do
			for cz = math.floor((b.lo.Z - reach) / CELL), math.floor((b.hi.Z + reach) / CELL) do
				local k = `{cx},{cz}`
				local bucket = h[k]
				if not bucket then
					bucket = {}
					h[k] = bucket
				end
				table.insert(bucket, b)
			end
		end
	end
	return h
end

local function near(h: { [string]: { Box } }, b: Box): { Box }
	local seen: { [Box]: boolean } = {}
	local out: { Box } = {}
	for cx = math.floor(b.lo.X / CELL), math.floor(b.hi.X / CELL) do
		for cz = math.floor(b.lo.Z / CELL), math.floor(b.hi.Z / CELL) do
			local bucket = h[`{cx},{cz}`]
			if bucket then
				for _, o in bucket do
					if not seen[o] then
						seen[o] = true
						table.insert(out, o)
					end
				end
			end
		end
	end
	return out
end

-- Y intervals covered by collidable blocks (turned about Y only) at the point (x, z), merged.
local function coverAt(list: { Box }, x: number, z: number): { { number } }
	local spans: { { number } } = {}
	for _, b in list do
		if x >= b.lo.X and x <= b.hi.X and z >= b.lo.Z and z <= b.hi.Z then
			local p = b.part
			local upright = p.CFrame.UpVector.Y > 0.999
			local block = not p:IsA("Part") or (p :: Part).Shape == Enum.PartType.Block
			if upright and block then
				local l = p.CFrame:PointToObjectSpace(Vector3.new(x, p.CFrame.Position.Y, z))
				if math.abs(l.X) <= p.Size.X / 2 + 1e-3 and math.abs(l.Z) <= p.Size.Z / 2 + 1e-3 then
					table.insert(spans, { b.lo.Y, b.hi.Y })
				end
			end
		end
	end
	table.sort(spans, function(a, c)
		return a[1] < c[1]
	end)
	local merged: { { number } } = {}
	for _, s in spans do
		local last = merged[#merged]
		if last and s[1] <= last[2] + 1e-3 then
			last[2] = math.max(last[2], s[2])
		else
			table.insert(merged, { s[1], s[2] })
		end
	end
	return merged
end

local function covers(spans: { { number } }, y0: number, y1: number): boolean
	for _, s in spans do
		if s[1] <= y0 + 1e-3 and s[2] >= y1 - 1e-3 then
			return true
		end
	end
	return false
end

local function blocksAny(spans: { { number } }, y0: number, y1: number): boolean
	for _, s in spans do
		if s[1] < y1 and s[2] > y0 then
			return true
		end
	end
	return false
end

return function(t: any)
	local root, sig = World.buildDetached()
	local lint = World.lint(root)

	t.test("the lobby and all eight zones are built", function()
		local n = 0
		for area in lint do
			if area ~= "hub" and area ~= "heartwood" then
				n += 1
			end
		end
		t.expect(n).toBe(8)
		t.expect(lint.hub ~= nil).toBe(true)
		t.expect(lint.heartwood ~= nil).toBe(true) -- SCAR-05: the Heartwood is linted as an area too
	end)

	t.test("zone scatter clears adjacent models, including logs in different clusters", function()
		local audit = require(ServerStorage.WorldBuilders.SpatialAudit)
		for _, zone in (root:FindFirstChild("Biomes") :: Instance):GetChildren() do
			local dressing = zone:FindFirstChild("Dressing") :: Instance
			local report = audit.report(dressing, { top = 300 })
			local pairsSeen = 0
			for a, b in report:gmatch("(%S+) <%-> (%S+)") do
				pairsSeen += 1
				-- The Grotto's secret cover and cave roof intentionally meet their backdrops.
				assert(b, "expected two models in a clipping pair")
				local left, right = if a < b then a else b, if a < b then b else a
				local joined = zone.Name == "Biome_grotto"
					and (
						(left == "Cover" and right == "MushroomToad")
						or (left == "CaveGrotto" and right == "HideoutCrag")
					)
				assert(joined, `{zone.Name}: {a} intersects {b}`)
			end
			local count = report:match("%[clipping%] (%d+)")
			assert(count and tonumber(count) == pairsSeen, `{zone.Name}: unparsed SpatialAudit clipping results`)
		end
	end)

	t.test("pine crowns clear wall ledges and fallen logs clear landmark steps", function()
		local audit = require(ServerStorage.WorldBuilders.SpatialAudit)
		for _, zone in (root:FindFirstChild("Biomes") :: Instance):GetChildren() do
			local walls = zone:FindFirstChild("Walls") :: Instance
			local landmark = zone:FindFirstChild("Landmark") :: Instance
			local blockers = {}
			for _, group in { walls, landmark } do
				for _, part in group:GetDescendants() do
					if part:IsA("BasePart") and part.Transparency < 0.95 then
						local lo, hi = Bounds.aabb(part)
						table.insert(blockers, { part = part, lo = lo, hi = hi })
					end
				end
			end
			for _, model in (zone:FindFirstChild("Dressing") :: Instance):GetDescendants() do
				local kind = model:GetAttribute("PropKind")
				if kind ~= "Pine" and kind ~= "SnowPine" and kind ~= "Log" then
					continue
				end
				for _, p in model:GetDescendants() do
					if not p:IsA("BasePart") or p.Transparency >= 0.95 then
						continue
					end
					local lo, hi = Bounds.aabb(p)
					for _, q in blockers do
						if
							lo.X < q.hi.X
							and hi.X > q.lo.X
							and lo.Z < q.hi.Z
							and hi.Z > q.lo.Z
							and lo.Y < q.hi.Y
							and hi.Y > q.lo.Y
						then
							assert(
								audit.penetration(p.CFrame, p.Size, q.part.CFrame, q.part.Size) <= 0.6,
								`{p:GetFullName()} intersects {q.part:GetFullName()}`
							)
						end
					end
				end
			end
		end
	end)

	t.test("lobby and zones pass placement lint", function()
		local bad = {}
		for area, result in lint do
			if #result.fails > 0 then
				table.insert(bad, `{area}: {PlacementLint.format(result, 3)}`)
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- LogicLint is advisory (docs/notes/LOGIC-LINT.md): its findings are reported, not failed on. This
	-- checks that it runs over every area and that each finding is well formed.
	t.test("logic lint runs over the whole world and reports well-formed findings (advisory)", function()
		local findings, waived, report = World.logicLint(root)
		local known = {}
		for _, r in LogicLint.RULES do
			known[r] = true
		end
		for _, list in { findings, waived } do
			for _, f in list do
				t.expect(known[f.rule]).toBe(true)
				t.expect(f.severity == "error" or f.severity == "warn").toBe(true)
				t.expect(type(f.zone) == "string" and f.zone ~= "").toBe(true)
				t.expect(type(f.path) == "string" and f.path ~= "").toBe(true)
				t.expect(typeof(f.position)).toBe("Vector3")
				t.expect(type(f.message) == "string" and f.message ~= "").toBe(true)
			end
		end
		t.expect(string.find(report, "logic lint:", 1, true) ~= nil).toBe(true)
	end)

	-- Owner 2026-12-09 ("You call it a secret. It stood in literally the most visible place in the zone. If
	-- you make secrets — hide them properly"): LogicLint's hidden rule is an error for every secret anchor
	-- (the walk and roam tests), and none may be left. The one waiver allowed is the shrine bell's
	-- (LogicLint.SECRET_OK) while the heartwood-buttress branch moves it.
	t.test("every secret is hidden for real: no LogicLint hidden error (owner 2026-12-09)", function()
		local findings, waived = LogicLint.check(root, { rules = { hidden = true } })
		local bad = {}
		for _, f in findings do
			if f.severity == "error" then
				table.insert(bad, `{f.zone} {f.path}: {f.message}`)
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
		for _, f in waived do
			t.expect(`{f.message}:{string.find(f.message, "sec.shrineBell", 1, true) ~= nil}`).toBe(`{f.message}:true`)
		end
	end)

	-- ConnectLint casts rays, so it needs the world in the Workspace. Offline (tools/sim --dom) nothing
	-- installs Workspace.World (this spec only builds detached), so the check used to stop at
	-- `live ~= nil` without looking at a single prop (Codex audit 2026-12-04 row 10): there it checks
	-- this build in the emulated Workspace instead (part-only rays, every shape as its box).
	t.test("every prop and landmark is one connected piece: nothing floats (ConnectLint)", function()
		local live = Workspace:FindFirstChild("World")
		local islands
		if live then
			islands = ConnectLint.check(live)
		elseif Workspace:GetAttribute("OfflineDom") == true then
			root.Parent = Workspace
			local ok, result = pcall(ConnectLint.check, root)
			root.Parent = nil
			if not ok then
				error(result, 0)
			end
			islands = result
		else
			error(
				"Workspace.World is not installed: ConnectLint needs the installed world (start Play or run tools/studio/rebuild-edit-world.luau)"
			)
		end
		if #islands > 0 then
			error(ConnectLint.format(islands, 30))
		end
	end)

	-- Studio B69 (World.spec in Edit): Biome_amber.Dressing.Cluster13.rock2's Frost floated (lift 2.74), and
	-- offline with LUNE_RANDOM_SALT=1 Biome_grotto.Dressing.Cluster30.rock2's did (lift 4.3): two rocks of one
	-- scale in a clump had their stones' tops and their caps' undersides in one plane, and the build's
	-- CoplanarLint.resolveDecor pulled the cap's underside up and the stone's top down, 0.07 apart. A pulled
	-- or shifted face now keeps every piece of its prop that it touched.
	t.test("B69: pulling coplanar decor faces apart never lifts a frost cap off its stone (ConnectLint)", function()
		local Props = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Props")) :: any
		local probe = Instance.new("Model")
		probe.Name = "CoplanarCapProbe"
		Kit.part(probe, "Floor", Vector3.new(80, 1, 80), CFrame.new(0, -0.5, 0), Color3.new(0.9, 0.9, 0.9))
		local dressing = Instance.new("Folder")
		dressing.Name = "Dressing"
		dressing.Parent = probe
		-- the salt-1 clump's scale; the second rock overlaps the first, turned
		local s = 1.946
		Props.rock(dressing, "rock1", Vector3.new(0, 0, 0), 0, s)
		Props.rock(dressing, "rock2", Vector3.new(2.5, 0, 1.2), 0.9, s)
		Scenery.frostCaps(dressing, Color3.new(1, 1, 1))
		local found = CoplanarLint.check(probe, CoplanarLint.skipBuried)
		local caps = 0
		for _, f in found do
			local function capOrStone(p: BasePart): boolean
				return p.Name == "Frost" or p.Name == "Stone"
			end
			if capOrStone(f.a) and capOrStone(f.b) then
				caps += 1
			end
		end
		-- the case: the stones' tops (or the caps' undersides) meet in one plane before the pass
		t.expect(caps > 0).toBe(true)
		CoplanarLint.resolveDecor(probe)
		local left = CoplanarLint.check(probe, CoplanarLint.skipBuried)
		probe.Parent = Workspace
		local ok, islands = pcall(ConnectLint.check, probe)
		probe:Destroy()
		if not ok then
			error(islands, 0)
		end
		if #islands > 0 then
			error(ConnectLint.format(islands, 10))
		end
		if #left > 0 then
			error(CoplanarLint.format(left, 10))
		end
	end)

	-- Owner review 2026-12-03: "it flickers when you walk". Overlapping faces in one plane z-fight.
	-- The world's structure (ground patches, paths, walks, plazas, walls, gates, pens, landmarks)
	-- must have none: it is fixed in the builders. Decor is placed at random; the build pulls its
	-- faces apart (CoplanarLint.resolveDecor), so it must have none left either (owner review
	-- 2026-12-04: the gate flickered from below; raised down faces count now).
	t.test("no coplanar overlaps in the world's structure (CoplanarLint: nothing flickers)", function()
		local structural = {}
		for _, f in CoplanarLint.check(root, CoplanarLint.skipBuried) do
			if not CoplanarLint.decorOf(f.a, root) and not CoplanarLint.decorOf(f.b, root) then
				table.insert(structural, f)
			end
		end
		if #structural > 0 then
			error(CoplanarLint.format(structural, 20, root))
		end
	end)

	t.test("no coplanar overlaps left in decor after the build (CoplanarLint.resolveDecor)", function()
		local found = CoplanarLint.check(root, CoplanarLint.skipBuried)
		if #found > 0 then
			error(CoplanarLint.format(found, 20, root))
		end
	end)

	t.test("a scattered lantern never stands near another lantern (owner review: three lamps by a pen)", function()
		local bad = {}
		for _, area in root:GetChildren() do
			local lamps: { Model } = {}
			for _, d in area:GetDescendants() do
				if d:IsA("Model") and d:GetAttribute("PropKind") == "Lamp" then
					table.insert(lamps, d)
				end
			end
			for i = 1, #lamps - 1 do
				for j = i + 1, #lamps do
					local a, b = lamps[i], lamps[j]
					local scattered = a:FindFirstAncestor("Dressing") ~= nil or b:FindFirstAncestor("Dressing") ~= nil
					local pa, pb = a:GetPivot().Position, b:GetPivot().Position
					local gap = Vector3.new(pa.X - pb.X, 0, pa.Z - pb.Z).Magnitude
					if scattered and gap < 20 then
						table.insert(bad, `{a:GetFullName()} - {b.Name}: {math.floor(gap)} studs`)
					end
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- Owner 2026-12-08: "the lanterns look sunk into the rock" (the exit gates' lamp posts stood inside the
	-- end walls' foot ledges and their snow). No part of a lantern post above its plinth runs into any
	-- other visible part: oriented boxes (separating axes), each shrunk by 0.02 so touching faces pass.
	t.test("no lantern stands inside a wall, ledge, rock or snow cap (owner: lanterns sunk into the rock)", function()
		local function obb(p: BasePart, shrink: number)
			local cf = p.CFrame
			return {
				c = cf.Position,
				ax = { cf.RightVector, cf.UpVector, cf.LookVector },
				h = { p.Size.X / 2 - shrink, p.Size.Y / 2 - shrink, p.Size.Z / 2 - shrink },
			}
		end
		local function overlaps(a: any, b: any): boolean
			local axes = { a.ax[1], a.ax[2], a.ax[3], b.ax[1], b.ax[2], b.ax[3] }
			for i = 1, 3 do
				for j = 1, 3 do
					local c = a.ax[i]:Cross(b.ax[j])
					if c.Magnitude > 1e-4 then
						table.insert(axes, c.Unit)
					end
				end
			end
			local dc = b.c - a.c
			for _, l in axes do
				local ra = a.h[1] * math.abs(a.ax[1]:Dot(l))
					+ a.h[2] * math.abs(a.ax[2]:Dot(l))
					+ a.h[3] * math.abs(a.ax[3]:Dot(l))
				local rb = b.h[1] * math.abs(b.ax[1]:Dot(l))
					+ b.h[2] * math.abs(b.ax[2]:Dot(l))
					+ b.h[3] * math.abs(b.ax[3]:Dot(l))
				if math.abs(dc:Dot(l)) > ra + rb then
					return false
				end
			end
			return true
		end
		local lamps: { Model } = {}
		local others: { BasePart } = {}
		for _, d in root:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") == "Lamp" then
				table.insert(lamps, d)
			elseif d:IsA("BasePart") and d.Transparency < 0.95 then
				table.insert(others, d)
			end
		end
		t.expect(#lamps > 20).toBe(true)
		local bad: { string } = {}
		for _, lamp in lamps do
			local lcf, lsize = lamp:GetBoundingBox()
			local reach = lsize.Magnitude / 2 + 1
			local close: { BasePart } = {}
			for _, o in others do
				if
					not o:IsDescendantOf(lamp)
					and (o.Position - lcf.Position).Magnitude < reach + o.Size.Magnitude / 2
				then
					table.insert(close, o)
				end
			end
			for _, part in lamp:GetDescendants() do
				if part:IsA("BasePart") and part.Name ~= "Plinth" then
					local a = obb(part, 0.02)
					for _, o in close do
						if overlaps(a, obb(o, 0.02)) then
							table.insert(bad, `{lamp:GetFullName()}.{part.Name} runs into {o:GetFullName()}`)
							break
						end
					end
				end
			end
		end
		if #bad > 0 then
			error(`{#bad} lantern part(s) inside other parts:\n{table.concat(bad, "\n", 1, math.min(#bad, 20))}`)
		end
	end)

	-- Owner 2026-12-04: "the benches and lamps in the lobby are placed illogically" (they were cluster
	-- companions in open snow). Lamps and benches in an area's decor are path furniture now: in its
	-- Dressing.Furniture, Architectural, beside a walkway (PlacementLint reach, facing, tilt, touch).
	t.test("lamps and benches in the decor are path furniture beside the walks", function()
		local bad = {}
		local hubLamps, hubBenches = 0, 0
		for _, d in root:GetDescendants() do
			local kind = d:GetAttribute("PropKind")
			if d:IsA("Model") and (kind == "Lamp" or kind == "Bench") and d:FindFirstAncestor("Dressing") then
				local furniture = d.Parent ~= nil and d.Parent.Name == "Furniture"
				if not furniture or d:GetAttribute("Architectural") == nil then
					table.insert(bad, `{d:GetFullName()} is scattered decor`)
				end
				if d:FindFirstAncestor("Hub") then
					if kind == "Lamp" then
						hubLamps += 1
					else
						hubBenches += 1
					end
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
		t.expect(hubLamps >= 12).toBe(true)
		t.expect(hubBenches >= 4).toBe(true)
	end)

	-- Studio B68-2 (CatchEngine CAT-04-AC3, D3): a fleeing pet ran into Biome_birch's Cluster22.flowers1.Bloom3,
	-- a CanCollide bloom 1.4-2.2 studs up on a 0.18-stud stem: a runner's knee-high eyes (Systems/Catch) never
	-- see such a part, and a player snags on it. Flowers are walked through: no stem or bloom collides (in
	-- every zone), the leaf pad at their foot stays solid (ice blocks keep off the cluster).
	t.test("B68-2: flower clusters' stems and blooms are walked through, their leaf pad is solid", function()
		local clusters, bad = 0, {}
		for _, m in root:GetDescendants() do
			if m:IsA("Model") and m:GetAttribute("PropKind") == "Flowers" then
				clusters += 1
				for _, d in m:GetChildren() do
					if d:IsA("BasePart") then
						local thin = string.find(d.Name, "^Stem") ~= nil or string.find(d.Name, "^Bloom") ~= nil
						if (thin and d.CanCollide) or (d.Name == "Leaves" and not d.CanCollide) then
							table.insert(bad, `{d:GetFullName()} CanCollide {d.CanCollide}`)
						end
					end
				end
			end
		end
		t.expect(clusters > 0).toBe(true)
		if #bad > 0 then
			error(table.concat(bad, "\n", 1, math.min(#bad, 10)))
		end
	end)

	-- Owner 2026-12-04: a snow drift lay on the Birch path as three stacked slabs ("??"). Studio review
	-- 2026-12-09 (V45): the pitched wedges read as flat paper zig-zags; a drift is a stepped mound of snow
	-- blocks (base, middle and crest layers, each set back towards the lee), every top its own height.
	t.test("a snow drift is a low stepped mound of snow layers", function()
		local n = 0
		for _, d in root:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") == "Drift" then
				n += 1
				local parts = 0
				local tops: { number } = {}
				for _, q in d:GetDescendants() do
					if q:IsA("BasePart") then
						parts += 1
						if
							not (q:IsA("Part") and q.Shape == Enum.PartType.Block)
							or q.Material ~= Enum.Material.Snow
						then
							error(`{q:GetFullName()}: a drift is built of snow blocks`)
						end
						local top = q.Position.Y + q.Size.Y / 2
						for _, o in tops do
							if math.abs(o - top) < 0.03 then
								error(`{q:GetFullName()}: two drift layers share a top ({top})`)
							end
						end
						table.insert(tops, top)
					end
				end
				for _, name in { "Base", "Middle", "Crest" } do
					if d:FindFirstChild(name) == nil then
						error(`{d:GetFullName()}: no {name} layer`)
					end
				end
				local cf, size = d:GetBoundingBox()
				local top = cf.Position.Y + size.Y / 2
				if parts > 6 or top > 2.2 or size.X < 2 * size.Y then
					error(`{d:GetFullName()}: {parts} parts, top {top}, {size}: not a low mound`)
				end
			end
		end
		t.expect(n > 0).toBe(true)
	end)

	-- Owner 2026-12-08 ("why only the stem in ice, not the cap, not the whole mushroom?") and 2026-12-09
	-- ("a proper little pond"), with the blocky rule (no round shapes in world models): the Grotto's
	-- frozen mushrooms come in three ice forms in about equal numbers, each holding what it freezes;
	-- its mushrooms, thaw patches and pond are built of blocks; the pond's water lies under its bank.
	t.test("the Grotto: three mushroom ice forms, square stems, patches and pond, water under the bank", function()
		local zone = (root:FindFirstChild("Biomes") :: Instance):FindFirstChild("Biome_grotto") :: Instance
		-- every corner of p lies in one of the stacked ice blocks
		local function inside(p: BasePart, boxes: { BasePart }): boolean
			local h = p.Size / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local w = p.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
						local held = false
						for _, box in boxes do
							local q = box.CFrame:PointToObjectSpace(w)
							local e = box.Size / 2 + Vector3.new(1e-3, 1e-3, 1e-3)
							held = held or (math.abs(q.X) <= e.X and math.abs(q.Y) <= e.Y and math.abs(q.Z) <= e.Z)
						end
						if not held then
							return false
						end
					end
				end
			end
			return true
		end
		local forms: { [string]: number } = { stem = 0, cap = 0, whole = 0 }
		for _, m in zone:GetDescendants() do
			local kind = m:GetAttribute("PropKind")
			if m:IsA("Model") and (kind == "Mushroom" or kind == "MushroomSmall") then
				for _, p in m:GetChildren() do
					if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
						error(`{p:GetFullName()}: a round part in a mushroom`)
					end
				end
				local form = m:GetAttribute("IceForm")
				if type(form) == "string" then
					forms[form] += 1
					local shell = m:FindFirstChild("IceShell") :: BasePart?
					local cap = m:FindFirstChild("IceCap") :: BasePart?
					local wantShell, wantCap = form ~= "cap", form ~= "stem"
					t.expect(`{m:GetFullName()} {form}: shell {shell ~= nil}, cap {cap ~= nil}`)
						.toBe(`{m:GetFullName()} {form}: shell {wantShell}, cap {wantCap}`)
					if cap then
						-- the ice holds the whole cap with its spots (whole: and the stem), stepped
						-- like the cap: the gills and cap in one block, the cap's top and spots in one over it
						t.expect(m:FindFirstChild("Frost") == nil).toBe(true)
						local capTop = m:FindFirstChild("IceCapTop") :: BasePart?
						assert(capTop, `{m:GetFullName()}: no IceCapTop`)
						local boxes = { cap, capTop }
						if shell then
							table.insert(boxes, shell)
						end
						for _, p in m:GetChildren() do
							local held = p.Name == "Gills"
								or string.find(p.Name, "^Cap") ~= nil
								or string.find(p.Name, "^Spot") ~= nil
								or (form == "whole" and p.Name == "Stem")
							if p:IsA("BasePart") and held then
								t.expect(`{p:GetFullName()} in the ice: {inside(p, boxes)}`)
									.toBe(`{p:GetFullName()} in the ice: true`)
							end
						end
					end
				end
			end
		end
		local lo, hi = math.huge, 0
		for _, n in forms do
			lo, hi = math.min(lo, n), math.max(hi, n)
		end
		-- the least dealt form goes first; only mushrooms whose cap or whole ice would cut into a neighbour
		-- keep the stem shell, so the stem form may lead by a few
		t.expect(`forms {forms.stem}/{forms.cap}/{forms.whole}: {lo >= 3 and lo >= hi * 0.6}`)
			.toBe(`forms {forms.stem}/{forms.cap}/{forms.whole}: true`)
		for _, p in ((zone:FindFirstChild("Ground") :: Instance):FindFirstChild("Patches") :: Instance):GetChildren() do
			if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
				error(`{p:GetFullName()}: a round thaw patch`)
			end
		end
		-- owner 2026-12-09 ("Remove the small ponds, except the hub ... as decorations"): the zone builds no
		-- pond; its builder still takes the pond slots' draws (Scenery.skip), so one built off the world
		-- keeps its shape checked
		for _, d in zone:GetDescendants() do
			t.expect(d:GetAttribute("PropKind") == "GrottoPond").toBe(false)
		end
		local holder = Instance.new("Folder")
		local b = Biomes.byId.grotto
		Scenery.place("grottoPond", holder, "Pond", Vector3.new(0, 0, 0), 0.4, 1, b, Random.new(11))
		local ponds = 0
		for _, pond in holder:GetChildren() do
			if pond:GetAttribute("PropKind") == "GrottoPond" then
				ponds += 1
				local water = pond:FindFirstChild("Water") :: BasePart
				local waterTop = water.Position.Y + water.Size.Y / 2
				t.expect(water.CanCollide).toBe(false)
				t.expect(water.Transparency > 0 and water.Transparency < 0.5).toBe(true)
				for _, p in pond:GetChildren() do
					if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
						error(`{p:GetFullName()}: a round part in the pond`)
					end
					if p:IsA("BasePart") and string.find(p.Name, "^Bank") then
						t.expect(p.Position.Y + p.Size.Y / 2 > waterTop + 0.1).toBe(true)
					end
				end
				local bed = pond:FindFirstChild("Bed") :: BasePart
				t.expect(bed.Position.Y + bed.Size.Y / 2 < waterTop - 0.2).toBe(true)
			end
		end
		t.expect(ponds).toBe(1)
		holder:Destroy()
	end)

	-- owner 2026-12-09: "Remove the small ponds, except the hub, from the game entirely as decorations. If
	-- you make them, they must be fairly large." No zone keeps a decor pond (the scatter's slots and the
	-- Scar's pockets); each freed spot carries the zone's own decor; the landmarks' water stays. (The
	-- Heartwood's pocket pond is another branch's area: it sets no `noPonds` yet.)
	t.test("2026-12-09: no small decor ponds in the zones, freed spots dressed, landmark water kept", function()
		local biomes = root:FindFirstChild("Biomes") :: Instance
		-- (a spot's props meet the zone's later rules like any cluster's, so the count is over all spots)
		local spots, props = 0, 0
		for _, zone in biomes:GetChildren() do
			for _, d in zone:GetDescendants() do
				local kind = d:GetAttribute("PropKind")
				t.expect(`{zone.Name} {kind == "FrozenPond" or kind == "GrottoPond"}`).toBe(`{zone.Name} false`)
			end
			local held = zone:FindFirstChild("PondSpots", true)
			if held then
				for _, spot in held:GetChildren() do
					spots += 1
					for _, m in spot:GetDescendants() do
						if m:IsA("Model") and m:GetAttribute("PropKind") ~= nil then
							props += 1
						end
					end
				end
			end
		end
		t.expect(`spots {spots > 0}, props {props >= spots}`).toBe("spots true, props true")
		local function landmark(id: string): Instance
			return (biomes:FindFirstChild(`Biome_{id}`) :: Instance):FindFirstChild("Landmark", true) :: Instance
		end
		t.expect(landmark("birch"):FindFirstChild("Lake", true) ~= nil).toBe(true)
		t.expect(landmark("coral"):FindFirstChild("Pool1", true) ~= nil).toBe(true)
		t.expect(landmark("grotto"):FindFirstChild("Spring", true) ~= nil).toBe(true)
	end)

	-- QA 2026-12-04: a snow drift (Dressing.Cluster25.drift2) lay on Base8's paved floor inside the
	-- stall, partly sunk, and two drifts near x -179 reached the pens' back kerbs. Every pen's kerb
	-- (floor and stall) is a keep-out floor: lint "keepout", cleared by Walkways.tidy.
	t.test("decor keeps off the pens: every base kerb is a keep-out floor, nothing within the clearance", function()
		local hub = root:FindFirstChild("Hub") :: Instance
		local bases = (hub:FindFirstChild("Bases") :: Instance):GetChildren()
		local keep = PlacementLint.keepOutsOf(hub)
		t.expect(#bases).toBe(16) -- spec rev 112 (was 10)
		t.expect(#keep).toBe(#bases)
		for _, b in bases do
			local kerb = b:FindFirstChild("Kerb")
			t.expect(`{b.Name} {kerb ~= nil and kerb:GetAttribute("KeepOut") ~= nil}`).toBe(`{b.Name} true`)
		end
		local bad = {}
		for _, e in PlacementLint.collect(hub) do
			local foot = e.foot
			if foot and (e.decor or e.hasKind) and (not e.arch or PlacementLint.FURNITURE[e.kind]) then
				local g, w = PlacementLint.nearestWalk(foot, keep)
				if w and g < PlacementLint.WALK_CLEARANCE then
					local who = if e.inst then e.inst:GetFullName() else e.name
					table.insert(bad, string.format("%s %.2f studs from %s", who, g, w.name))
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
		t.expect((lint.hub.fails :: { any })[1]).toBe(nil)
		t.expect(World.BUILD_VERSION >= 14).toBe(true) -- the saved world rebuilds with the rule
	end)

	-- Spec rev 146 (owner 2026-12-08 on the stepped mound under the adit: "the cave's style doesn't match
	-- the pyramid's style ... it's the location's calling card"): one natural rock hill cut into quarry
	-- benches, amber in nodules (no neon strips), timber stairs a character climbs, quarry dressing
	t.test("rev 146: the Amber Quarry is a rock hill cut into benches with timber stairs and a quarry yard", function()
		local zone = root:FindFirstChild("Biome_amber", true)
		assert(zone, "Biome_amber")
		local lm = zone:FindFirstChild("Landmark") :: Instance
		for _, name in { "Hill", "Cut", "Timberwork", "Mine" } do
			local part = lm:FindFirstChild(name)
			t.expect(`{name} {part ~= nil and part:GetAttribute("Architectural") ~= nil}`).toBe(`{name} true`)
		end
		for _, gone in { "Tier1", "Tier4", "Stairs", "Scaffold", "OreHeap" } do
			t.expect(`{gone} {lm:FindFirstChild(gone) ~= nil}`).toBe(`{gone} false`)
		end
		-- amber glows in a few small pieces (nodule cores, chunks), never in long strips; the faces hold
		-- clusters of nodules
		local glowing, nodules = 0, 0
		for _, d in lm:GetDescendants() do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
				local s = d.Size
				t.expect(`{d.Name} {math.max(s.X, s.Y, s.Z) <= 4}`).toBe(`{d.Name} true`)
				glowing += 1
			end
			if d:IsA("BasePart") and d.Parent and d.Parent.Name == "Cut" and string.match(d.Name, "^Amber%d+_%d+$") then
				nodules += 1
			end
		end
		t.expect(nodules >= 12).toBe(true)
		t.expect(glowing >= 4 and glowing <= 24).toBe(true)
		-- the quarry's dressing: each a prop with its kind
		for _, name in { "Derrick", "CutBlocks", "AmberCrate", "Wheelbarrow", "SortingBench", "ToolRack", "RawAmber" } do
			local prop = lm:FindFirstChild(name)
			t.expect(`{name} {prop ~= nil and prop:GetAttribute("PropKind") ~= nil}`).toBe(`{name} true`)
		end
		-- four timber flights; every tread rises under a stud above the one below
		local timber = lm:FindFirstChild("Timberwork") :: Instance
		for f = 1, 4 do
			local tops: { number } = {}
			for _, d in timber:GetChildren() do
				local prefix = `Flight{f}Tread`
				local k = if string.sub(d.Name, 1, #prefix) == prefix
					then tonumber(string.sub(d.Name, #prefix + 1))
					else nil
				if k and d:IsA("BasePart") then
					tops[k] = d.Position.Y + d.Size.Y / 2
				end
			end
			t.expect(#tops >= 6).toBe(true)
			for k = 2, #tops do
				local rise = tops[k] - tops[k - 1]
				t.expect(`Flight{f} {k} {rise > 0 and rise <= 1}`).toBe(`Flight{f} {k} true`)
			end
		end
		-- the Top Terrace cairn stands on the summit the last flight reaches
		local summit = (lm:FindFirstChild("Hill") :: Instance):FindFirstChild("Summit") :: BasePart
		t.expect(math.abs(summit.Position.Y + summit.Size.Y / 2 - Landmarks.AMBER_CAIRN.Y) < 0.01).toBe(true)
		-- the adit is the summit's main feature (owner 2026-12-08 "let's make this bigger"): the mouth stands
		-- over two avatars high and wider than one and a half, the rock round it rises well over the portal,
		-- and a deck lies in front of it
		local adit = lm:FindFirstChild("Mine") :: Model
		local postA = adit:FindFirstChild("Post-1") :: BasePart
		local postB = adit:FindFirstChild("Post1") :: BasePart
		local lintel = adit:FindFirstChild("Lintel") :: BasePart
		local floor = adit:FindFirstChild("Floor") :: BasePart
		local clear = (lintel.Position.Y - lintel.Size.Y / 2) - (floor.Position.Y + floor.Size.Y / 2)
		t.expect(clear >= 10).toBe(true)
		t.expect((postA.Position - postB.Position).Magnitude - postA.Size.X >= 8).toBe(true)
		local _, massSize = adit:GetBoundingBox()
		t.expect(massSize.Y >= 1.6 * clear).toBe(true)
		t.expect(timber:FindFirstChild("Landing1") ~= nil and timber:FindFirstChild("Landing3") ~= nil).toBe(true)
	end)

	-- Spec rev 134 (owner 2026-12-08): "remove the railway in Amber and add it in the Forge; it must lead
	-- to a large abandoned, collapsed mine; organic; the smelter and the smithy beside the railway".
	t.test("the railway runs through the Forge yard past the smelter and smithy to a collapsed mine", function()
		local function zoneOf(id: string): Instance
			local zone = root:FindFirstChild(`Biome_{id}`, true)
			t.expect(zone ~= nil).toBe(true)
			return zone :: Instance
		end
		-- Amber keeps its quarry but no railway, crossing, wall tunnel or cart
		local amberLm = zoneOf("amber"):FindFirstChild("Landmark") :: Instance
		for _, gone in { "Track", "Tunnel", "Cart" } do
			t.expect(`{gone} {amberLm:FindFirstChild(gone) ~= nil}`).toBe(`{gone} false`)
		end
		-- spec rev 140 (owner 2026-12-08, "fix this asset"): the quarry's mine is an adit with depth, not a
		-- black panel on a box: a lined tunnel 8+ studs deep with timber sets inside and a seal
		local adit = amberLm:FindFirstChild("Mine") :: Model
		for _, name in { "Floor", "Lining-1", "Lining1", "Ceiling", "DarkBack", "Seal", "Lintel" } do
			t.expect(`{name} {adit:FindFirstChild(name) ~= nil}`).toBe(`{name} true`)
		end
		t.expect(adit:FindFirstChild("Mouth") == nil and adit:FindFirstChild("Cap") == nil).toBe(true)
		t.expect((adit:FindFirstChild("Floor") :: BasePart).Size.Z >= 8).toBe(true)
		local sets = 0
		for _, part in adit:GetChildren() do
			if part.Name:match("^Set%dCap$") then
				sets += 1
			end
		end
		t.expect(sets >= 3).toBe(true)
		local zone = zoneOf("forge")
		local field = IceSpawnLogic.fromAttributes((zone:FindFirstChild("IceField") :: Instance):GetAttributes())
		t.expect(field ~= nil).toBe(true)
		local f = field :: any
		local landmark = zone:FindFirstChild("Landmark") :: Instance
		for _, name in { "Crag", "Mine", "Track", "Smelter", "Smithy", "Cart" } do
			local part = landmark:FindFirstChild(name)
			t.expect(`{name} {part ~= nil and part:GetAttribute("Architectural") ~= nil}`).toBe(`{name} true`)
		end
		-- spec rev 140 (owner 2026-12-08: "the cave must be in the side wall"): the crag and the mine stand
		-- against the zone's side wall on the landmark's side (their backs inside the wall, the mine's dark
		-- back within 2 studs of the wall face) and keep decor off (KeepClear); the yard (every other piece
		-- but the track and the headframe on the crag) stays inside the footprint the ice field keeps clear
		-- (the ice slabs round its foot are the zone's, world/Biome)
		local b = Biomes.byId.forge
		local away = if f.landmark.X < b.origin.X then -1 else 1 -- the landmark's side
		local wallFace = b.origin.X + away * b.size.X / 2
		for _, name in { "Crag", "Mine" } do
			local model = landmark:FindFirstChild(name) :: Model
			t.expect(`{name} keeps clear {model:GetAttribute("KeepClear") == true}`).toBe(`{name} keeps clear true`)
		end
		local dark = (landmark:FindFirstChild("Mine") :: Model):FindFirstChild("Dark") :: BasePart
		t.expect(math.abs(dark.Position.X - wallFace) < 2).toBe(true)
		local cheek = (landmark:FindFirstChild("Crag") :: Model):FindFirstChild("CheekL") :: BasePart
		t.expect((cheek.Position.X + away * cheek.Size.Z / 2 - wallFace) * away > 0).toBe(true)
		for _, d in landmark:GetDescendants() do
			local outside = d:FindFirstAncestor("Encased")
				or d:FindFirstAncestor("Crag")
				or d:FindFirstAncestor("Mine")
				or d:FindFirstAncestor("Headframe")
				or d:FindFirstAncestor("Track")
			if d:IsA("BasePart") and outside == nil then
				local flat = Vector3.new(d.Position.X - f.landmark.X, 0, d.Position.Z - f.landmark.Z)
				if flat.Magnitude > f.landmarkRadius then
					error(`{d:GetFullName()} {flat.Magnitude} studs out (radius {f.landmarkRadius})`)
				end
			end
		end
		-- the walk from the zone path to the mine's scree is clear at body height (3.1-8 studs, above the
		-- rails, sleepers and rubble's foot): no building, cart, stack, spire, decor or ice slab across it
		local from = landmark:GetAttribute("ApproachFrom") :: Vector3
		local dir = landmark:GetAttribute("Approach") :: Vector3
		t.expect(typeof(from) == "Vector3" and typeof(dir) == "Vector3").toBe(true)
		local function onPath(v: Vector3): boolean
			for i = 1, #f.path - 1 do
				local a, c = f.path[i], f.path[i + 1]
				local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
				local ap = Vector3.new(v.X - a.X, 0, v.Z - a.Z)
				local s = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
				if (ap - ab * s).Magnitude < f.pathWidth / 2 then
					return true
				end
			end
			return false
		end
		local blockers: { BasePart } = {}
		for _, d in zone:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide and d.Transparency < 0.95 then
				table.insert(blockers, d)
			end
		end
		local walked = 0
		while walked < 400 and not onPath(from + dir * walked) do
			for _, side in { -3, -1.5, 0, 1.5, 3 } do
				for _, y in { 3.1, 4.5, 6, 8 } do
					local v = from + dir * walked + dir:Cross(Vector3.yAxis) * side + Vector3.new(0, y, 0)
					for _, bl in blockers do
						local q = bl.CFrame:PointToObjectSpace(v)
						if
							math.abs(q.X) < bl.Size.X / 2
							and math.abs(q.Y) < bl.Size.Y / 2
							and math.abs(q.Z) < bl.Size.Z / 2
						then
							error(`the walk to the mine is blocked by {bl:GetFullName()} {walked} studs from the scree`)
						end
					end
				end
			end
			walked += 1
		end
		t.expect(walked > 60 and walked < 400).toBe(true)
		-- the rails: walkways at one height, clear of the zone path, curving (an S, not a straight run)
		local track = landmark:FindFirstChild("Track") :: Instance
		local rails: { BasePart } = {}
		for _, p in track:GetChildren() do
			if p:IsA("BasePart") and p.Name:match("^Rail%-1_") then
				table.insert(rails, p)
			end
		end
		t.expect(#rails >= 12).toBe(true)
		table.sort(rails, function(a, c)
			return (tonumber(a.Name:match("_(%d+)$")) :: number) < (tonumber(c.Name:match("_(%d+)$")) :: number)
		end)
		local minTurn, maxTurn = 0, 0
		local h0 = rails[1].CFrame.LookVector
		for _, r in rails do
			t.expect(r:GetAttribute("Walkway") ~= nil).toBe(true)
			t.expect(math.abs(r.Position.Y - r.Size.Y / 2 - Landmarks.SLEEPER_TOP) < 0.01).toBe(true)
			local turn = math.atan2(h0:Cross(r.CFrame.LookVector).Y, h0:Dot(r.CFrame.LookVector))
			minTurn, maxTurn = math.min(minTurn, turn), math.max(maxTurn, turn)
			for i = 1, #f.path - 1 do
				local a, c = f.path[i], f.path[i + 1]
				local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
				local ap = Vector3.new(r.Position.X - a.X, 0, r.Position.Z - a.Z)
				local s = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
				t.expect((ap - ab * s).Magnitude > f.pathWidth / 2 + 10).toBe(true)
			end
		end
		t.expect(maxTurn - minTurn > math.rad(20)).toBe(true)
		-- one end stops at the mine's scree, the other ends at a buffer stop; rev 144 (rev 140 review: "the
		-- rails end under the rubble"): both rails end a stud or more short of every rubble lump, at a timber
		-- stop (every piece of it half a stud or more off the rubble)
		local mine = landmark:FindFirstChild("Mine") :: Model
		local mcf, msize = mine:GetBoundingBox()
		local first = (rails[1].CFrame * CFrame.new(0, 0, rails[1].Size.Z / 2)).Position
		local inMine = mcf:PointToObjectSpace(first)
		t.expect(math.abs(inMine.X) < msize.X / 2 and math.abs(inMine.Z) < msize.Z / 2).toBe(true)
		local function outside(bl: BasePart, v: Vector3): number -- how far `v` lies outside the box (one axis)
			local q = bl.CFrame:PointToObjectSpace(v)
			return math.max(math.abs(q.X) - bl.Size.X / 2, math.abs(q.Y) - bl.Size.Y / 2, math.abs(q.Z) - bl.Size.Z / 2)
		end
		t.expect(track:FindFirstChild("MineStopBeam") ~= nil).toBe(true)
		local stopBeam = track:FindFirstChild("MineStopBeam") :: BasePart
		for _, name in { rails[1].Name, (rails[1].Name:gsub("^Rail%-1_", "Rail1_")) } do
			local r = track:FindFirstChild(name) :: BasePart
			local tip = (r.CFrame * CFrame.new(0, 0, r.Size.Z / 2)).Position
			t.expect(Vector3.new(stopBeam.Position.X - tip.X, 0, stopBeam.Position.Z - tip.Z).Magnitude < 3).toBe(true)
			for _, rub in mine:GetChildren() do
				if rub:IsA("BasePart") and rub.Name:match("^Rubble") then
					t.expect(`{name} off {rub.Name} {outside(rub, tip) > 1}`).toBe(`{name} off {rub.Name} true`)
				end
			end
		end
		for _, part in track:GetChildren() do
			if part:IsA("BasePart") and part.Name:match("^MineStop") then
				for _, rub in mine:GetChildren() do
					if rub:IsA("BasePart") and rub.Name:match("^Rubble") then
						-- the stop's eight corners all lie 0.5+ outside the lump's box
						local closest = math.huge
						for _, c in
							{
								Vector3.new(-1, -1, -1),
								Vector3.new(-1, -1, 1),
								Vector3.new(-1, 1, -1),
								Vector3.new(-1, 1, 1),
								Vector3.new(1, -1, -1),
								Vector3.new(1, -1, 1),
								Vector3.new(1, 1, -1),
								Vector3.new(1, 1, 1),
							}
						do
							closest =
								math.min(closest, outside(rub, (part.CFrame * CFrame.new(c * part.Size / 2)).Position))
						end
						t.expect(`{part.Name} off {rub.Name} {closest > 0.5}`).toBe(`{part.Name} off {rub.Name} true`)
					end
				end
			end
		end
		local last = rails[#rails]
		local railEnd = (last.CFrame * CFrame.new(0, 0, -last.Size.Z / 2)).Position
		local buffer = track:FindFirstChild("Buffer") :: BasePart
		t.expect((Vector3.new(buffer.Position.X - railEnd.X, 0, buffer.Position.Z - railEnd.Z)).Magnitude < 3)
			.toBe(true)
		-- the mine is closed: rubble up to the boards, an invisible seal over the whole opening
		local seal = mine:FindFirstChild("Seal") :: BasePart
		t.expect(seal.CanCollide and seal.Transparency == 1 and seal.Size.X >= 14 and seal.Size.Y >= 13).toBe(true)
		local rubble = 0
		for _, p in mine:GetChildren() do
			if p.Name:match("^Rubble") then
				rubble += 1
			end
		end
		t.expect(rubble >= 12).toBe(true)
		-- the smelter and the smithy stand beside the line, each with smoke; the furnaces glow
		for _, name in { "Smelter", "Smithy" } do
			local cf = (landmark:FindFirstChild(name) :: Model):GetBoundingBox()
			local gap = math.huge
			for _, r in rails do
				gap = math.min(gap, (Vector3.new(r.Position.X - cf.X, 0, r.Position.Z - cf.Z)).Magnitude)
			end
			t.expect(`{name} {gap < 16}`).toBe(`{name} true`)
		end
		local smoke, lights = 0, 0
		for _, d in landmark:GetDescendants() do
			if d:IsA("ParticleEmitter") and d.Name == "Smoke" then
				smoke += 1
			elseif d:IsA("PointLight") then
				lights += 1
			end
		end
		-- the flue, the chimney and (rev 144, moved from the brazier) the mine shaft under the headframe
		t.expect(smoke).toBe(3)
		t.expect(lights >= 2).toBe(true)
		local headframe = landmark:FindFirstChild("Headframe") :: Model
		t.expect(headframe:FindFirstChild("Shaft") ~= nil).toBe(true)
		t.expect((headframe:FindFirstChild("Shaft") :: Instance):FindFirstChild("Smoke") ~= nil).toBe(true)
		-- rev 144 (owner 2026-12-08: "make the ingots prettier, some shading"): the cast ingots are shaded
		-- metal bars bevelled by two wedges, not Neon; a stack and one apart; one fresh ingot glows in its
		-- mould under crust; the runner is a glowing core between darker crust banks, not a flat Neon bar
		local smelter = landmark:FindFirstChild("Smelter") :: Model
		local bars = 0
		for _, p in smelter:GetChildren() do
			if p:IsA("BasePart") and p.Name:match("^Ingot%d$") then
				bars += 1
				t.expect(`{p.Name} {p.Material ~= Enum.Material.Neon and p.Reflectance > 0}`).toBe(`{p.Name} true`)
				for _, side in { "SideL", "SideR" } do
					local w = smelter:FindFirstChild(`{p.Name}{side}`)
					t.expect(`{p.Name}{side} {w ~= nil and w:IsA("WedgePart")}`).toBe(`{p.Name}{side} true`)
				end
			end
		end
		t.expect(bars >= 4).toBe(true)
		for _, name in { "Mould", "Molten", "MouldCrust1", "RunnerCore", "RunnerCrust-1", "RunnerCrust1" } do
			t.expect(`{name} {smelter:FindFirstChild(name) ~= nil}`).toBe(`{name} true`)
		end
		t.expect((smelter:FindFirstChild("Runner") :: BasePart).Material ~= Enum.Material.Neon).toBe(true)
		-- the brazier: dark coals with a few glowing embers between them, sparks flying up
		local coals, embers, sparksUp = 0, 0, false
		for _, p in mine:GetChildren() do
			if p:IsA("BasePart") and p.Name:match("^BrazierCoal") then
				coals += 1
				t.expect(p.Material ~= Enum.Material.Neon).toBe(true)
			elseif p:IsA("BasePart") and p.Name:match("^BrazierEmber") then
				embers += 1
				local e = p:FindFirstChildOfClass("ParticleEmitter")
				sparksUp = sparksUp or (e ~= nil and e.EmissionDirection == Enum.NormalId.Top)
			end
		end
		t.expect(coals >= 5 and embers >= 2 and embers < coals and sparksUp).toBe(true)
	end)

	-- Spec rev 137 (owner 2026-12-08: the Sanctum "like the first zone, with other decorations, but infected
	-- with divinity ... and here and there pieces of the normal biome are left"; world/Hallow)
	t.test("rev 137: the Sanctuary is a woodland in a bloom spreading from its landmark, with wild pockets", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local heart = zone:GetAttribute("HallowHeart")
		t.expect(typeof(heart)).toBe("Vector3")
		local h = heart :: Vector3
		local function flatDist(a: Vector3, c: Vector3): number
			return Vector2.new(a.X - c.X, a.Z - c.Z).Magnitude
		end
		-- the props by stage: the bloom dominates, the woodland survives, a front of half-turned props
		local wild: { Model }, turning: { Model }, hallowed: { Model } = {}, {}, {}
		local kinds: { [string]: boolean } = {}
		for _, d in zone:GetDescendants() do
			local stage = d:GetAttribute("Bloom")
			if d:IsA("Model") and type(stage) == "string" then
				local list = if stage == "wild" then wild elseif stage == "turning" then turning else hallowed
				table.insert(list, d)
			end
			local kind = d:GetAttribute("PropKind")
			if d:IsA("Model") and type(kind) == "string" then
				kinds[kind] = true
			end
		end
		-- rev 143: the pockets are dense woodland (many small props: shrubs, stumps, logs, snowdrops), so the
		-- bloom's dominance is measured by ground, not by prop count: the pockets cover under a third of the
		-- zone (below), and the bloom still holds plenty of props
		t.expect(#hallowed >= 60).toBe(true)
		t.expect(#wild >= 15).toBe(true)
		t.expect(#turning >= 10).toBe(true)
		-- its own species, not zone 1's birches; the old courtyard props are gone
		for _, k in { "Willow", "Rowan", "Juniper", "Boulder", "CrystalBloom", "WillowHallowed", "RowanTurning" } do
			t.expect(`{k} {kinds[k] == true}`).toBe(`{k} true`)
		end
		for _, k in { "Birch", "GoldTree", "Pillar", "Urn" } do
			t.expect(`{k} {kinds[k] == true}`).toBe(`{k} false`)
		end
		-- near the heart everything is transformed
		for _, m in wild do
			local at = (m :: Model):GetPivot().Position
			if flatDist(at, h) < 70 then
				error(`{m:GetFullName()} is wild {flatDist(at, h)} studs from the heart`)
			end
		end
		-- 2-3 pockets, each holding wild woodland and nothing transformed
		local pockets = 0
		while zone:GetAttribute(`HallowPocket{pockets + 1}`) ~= nil do
			pockets += 1
			local c = zone:GetAttribute(`HallowPocket{pockets}`) :: Vector3
			local r = zone:GetAttribute(`HallowPocketR{pockets}`) :: number
			local inside = 0
			for _, m in wild do
				if flatDist((m :: Model):GetPivot().Position, c) < r * 0.8 then
					inside += 1
				end
			end
			t.expect(`pocket {pockets} wild {inside >= 2}`).toBe(`pocket {pockets} wild true`)
			for _, m in hallowed do
				if flatDist((m :: Model):GetPivot().Position, c) < r * 0.6 then
					error(`{m:GetFullName()} is transformed inside pocket {pockets}`)
				end
			end
		end
		t.expect(pockets >= 2 and pockets <= 4).toBe(true) -- rev 143: up to 4 (were 2-3)
		local pocketArea = 0
		for k = 1, pockets do
			pocketArea += math.pi * (zone:GetAttribute(`HallowPocketR{k}`) :: number) ^ 2
		end
		local sanctum = Biomes.byId.sanctum
		t.expect(pocketArea < sanctum.size.X * sanctum.size.Y / 3).toBe(true)
		-- a half-turned tree or shrub is gold on the side that faces the heart
		local skins = 0
		for _, m in turning do
			local skin = m:FindFirstChild("BloomSkin")
			local covered = skin and m:FindFirstChild(tostring(skin:GetAttribute("Covers")))
			if skin and skin:IsA("BasePart") and covered and covered:IsA("BasePart") then
				skins += 1
				t.expect(flatDist(skin.Position, h) < flatDist(covered.Position, h)).toBe(true)
			end
		end
		t.expect(skins >= 5).toBe(true)
		-- a transformed prop is warm: no frost cap and no ice shell
		for _, m in hallowed do
			if m:FindFirstChild("Frost") or m:FindFirstChild("IceShell") then
				error(`{m:GetFullName()} is transformed but frozen`)
			end
		end
		-- Scar ground polish (owner 2026-12-09, "what are these yellow lines? Remove."): no veins on the snow
		local groundFolder = zone:FindFirstChild("Ground") :: Instance
		t.expect(groundFolder:FindFirstChild("Veins")).toBe(nil)
		for _, d in groundFolder:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "Base" and d.Name ~= "Outer" then
				local narrow = math.min(d.Size.X, d.Size.Z)
				if narrow < 1 and math.max(d.Size.X, d.Size.Z) > 3 and d.Size.Y < 0.5 then
					error(`{d:GetFullName()} is a thin strip on the ground ({d.Size})`)
				end
			end
		end
		-- the ground patches lie flush (top PATCH_TOP over the snow, a step per level, no shadow) in at
		-- least two tones per stage (owner: "need darker and lighter variations")
		local Biome = require(ServerStorage.WorldBuilders.Biome) :: any
		local tones: { [string]: { [string]: boolean } } = {}
		for _, d in (groundFolder:FindFirstChild("Patches") :: Instance):GetChildren() do
			if d:IsA("BasePart") then
				local top = d.Position.Y + d.Size.Y / 2
				t.expect(top >= Biome.PATCH_TOP - 1e-3 and top <= Biome.PATCH_TOP + 7 * Biome.PATCH_STEP + 1e-3)
					.toBe(true)
				t.expect(d.CastShadow).toBe(false)
				t.expect(not d:IsA("Part") or (d :: Part).Shape == Enum.PartType.Block).toBe(true)
				local kind = d:GetAttribute("Ground") :: string
				t.expect(kind ~= nil).toBe(true)
				tones[kind] = tones[kind] or {}
				tones[kind][d.Color:ToHex()] = true
			end
		end
		for kind, set in tones do
			local n = 0
			for _ in set do
				n += 1
			end
			if n < 2 then
				error(`the {kind} patches come in one tone`)
			end
		end
		-- cheap: a few emitters and lights, Neon used sparingly
		local emitters, lights, neon = 0, 0, 0
		for _, d in zone:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				emitters += 1
			elseif d:IsA("PointLight") then
				lights += 1
			elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
				neon += 1
			end
		end
		-- rev 143: the source's motes, its core light and the light column (were 8 emitters, 4 lights, 80 Neon)
		t.expect(emitters >= 3 and emitters <= 10).toBe(true)
		t.expect(lights >= 1 and lights <= 6).toBe(true)
		t.expect(neon <= 110).toBe(true)
		-- review round 3: the landmark's own props stand clear of its stone (rev 147: the crater's rim, its
		-- berm and the star-core, owner 2026-12-09 its thrown blocks; the furrow is gone; were the source
		-- hill, its steps and crystals, before them the terraces): their parts at ground level never reach
		-- into the footprint of a mass that stands on the ground
		local landmark = zone:FindFirstChild("Landmark") :: Instance
		local blocks: { { lo: Vector3, hi: Vector3, name: string } } = {}
		for _, name in { "Rim", "Berm", "StarCore", "Thrown" } do
			local arch = landmark:FindFirstChild(name, true)
			t.expect(arch ~= nil).toBe(true)
			for _, d in (arch :: Instance):GetDescendants() do
				if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 1 then
					local lo, hi = Bounds.aabb(d)
					table.insert(blocks, { lo = lo, hi = hi, name = d.Name })
				end
			end
		end
		for _, prop in landmark:GetChildren() do
			if prop:IsA("Model") and prop:GetAttribute("PropKind") ~= nil and prop:GetAttribute("Elevated") == nil then
				for _, d in prop:GetDescendants() do
					if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 3.9 then
						local lo, hi = Bounds.aabb(d)
						for _, k in blocks do
							if lo.X < k.hi.X and hi.X > k.lo.X and lo.Z < k.hi.Z and hi.Z > k.lo.Z then
								error(`{d:GetFullName()} reaches into {k.name}`)
							end
						end
					end
				end
			end
		end
		-- review round 3: no gold ground beside the path (it read as spilled paint): a disc in the bloom's
		-- gold keeps Hallow.GOLD_PATH_GAP from the path's edge (less a little for the blob spread)
		local Hallow = require(ServerStorage.WorldBuilders.Hallow) :: any
		local fa = (zone:FindFirstChild("IceField") :: Instance):GetAttributes()
		local pts: { Vector3 } = {}
		for k = 1, fa.PathCount :: number do
			table.insert(pts, fa[`Path{k}`] :: Vector3)
		end
		local function toPath(q: Vector3): number
			local best = math.huge
			for k = 1, #pts - 1 do
				local a, c = pts[k], pts[k + 1]
				local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
				local tt = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
				best = math.min(best, flatDist(q, a + ab * tt))
			end
			return best
		end
		-- (2026-12-09: the gold ground is the crater's spread, world/Ejecta, flush rectangles of cells: every
		-- point of a rectangle's outline keeps the gap)
		local golds = 0
		for _, d in (zone:FindFirstChild("Ground") :: Instance):GetDescendants() do
			if
				d:IsA("BasePart")
				and d.Parent
				and d.Parent.Name == "Patches"
				and d:GetAttribute("Ground") == "hallowed"
			then
				golds += 1
				local edge = toPath(d.Position) - d.Size.Z / 2 - (fa.PathWidth :: number) / 2
				if edge < Hallow.GOLD_PATH_GAP - 0.5 then
					error(`{d:GetFullName()} is gold {edge} studs from the path`)
				end
			elseif d:IsA("BasePart") and d.Parent and d.Parent.Name == Ejecta.SPREAD_FOLDER then
				golds += 1
				local hx, hz = d.Size.X / 2, d.Size.Z / 2
				local edge = math.huge
				for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local steps = math.ceil(2 * (if side[1] ~= 0 then hz else hx) / 1.5)
					for k = 0, steps do
						local s = -1 + 2 * k / steps
						local x = if side[1] ~= 0 then side[1] * hx else s * hx
						local z = if side[1] ~= 0 then s * hz else side[2] * hz
						local q = d.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
						edge = math.min(edge, toPath(q) - (fa.PathWidth :: number) / 2)
					end
				end
				if edge < Hallow.GOLD_PATH_GAP - 0.5 then
					error(`{d:GetFullName()} is gold {edge} studs from the path`)
				end
			end
		end
		t.expect(golds >= 3).toBe(true)
		-- review round 3: the shared flower on a leaf plate (read as a stool) gives way to snowdrops in the
		-- wild and turning ground and to light lilies in the bloom
		local snowdrops = 0
		for _, d in zone:GetDescendants() do
			if d:IsA("Model") then
				t.expect(d:GetAttribute("PropKind") == "Flowers").toBe(false)
				if d:GetAttribute("PropKind") == "Snowdrop" then
					snowdrops += 1
				end
			end
		end
		t.expect(snowdrops >= 1).toBe(true)
		-- no other zone has the bloom
		for _, other in (zone.Parent :: Instance):GetChildren() do
			if other ~= zone then
				for _, d in other:GetDescendants() do
					if d:GetAttribute("Bloom") ~= nil then
						error(`{d:GetFullName()} carries the Sanctuary's bloom`)
					end
				end
			end
		end
	end)

	-- Spec rev 147 (SCAR-02; owner 2026-12-08: "remove the monument in part 1; in its place a crater of
	-- something that started the spread of divinity in this land; the floating shards of earth and of that
	-- thing stay; the tree is already a consequence"; was the rev 143 hill with the Sun Gate)
	t.test("rev 147: the Radiant Scar's part 1 is the star-core's crater under 8 hanging star shards", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local landmark = zone:FindFirstChild("Landmark") :: Instance
		local S = (Landmarks :: any).SANCTUM
		-- the monument, its hill, the cleft crystals and the heart tree are gone: the zone's one giant tree
		-- belongs to part 2
		for _, name in { "SunGate", "Hill", "Steps", "Source", "Terraces", "Stairs" } do
			t.expect(`{name} {landmark:FindFirstChild(name, true) == nil}`).toBe(`{name} true`)
		end
		for _, d in zone:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") == "HeartTree" then
				error(`{d:GetFullName()} is a giant tree in part 1`)
			end
		end
		-- the crater: a rim thrown up 6-10 studs on the far side and low broken lips on the others
		local crater = landmark:FindFirstChild("Crater") :: Instance
		t.expect(crater:GetAttribute("Architectural") ~= nil).toBe(true)
		local tops: { number } = {}
		for _, d in (crater:FindFirstChild("Rim") :: Instance):GetChildren() do
			if d:IsA("BasePart") and string.match(d.Name, "^Mass%d+$") then
				local _, hi = Bounds.aabb(d)
				table.insert(tops, hi.Y)
			end
		end
		table.sort(tops)
		t.expect(#tops >= 15).toBe(true)
		t.expect(tops[#tops] >= 6 and tops[#tops] <= 11).toBe(true)
		local low = 0
		for _, y in tops do
			if y <= 3.6 then
				low += 1
			end
		end
		t.expect(low >= 8).toBe(true)
		-- review round 1 (the floor read as a raised plaza): a berm of heaved ground rings the bowl. Spec rev
		-- 153 (owner: no circles or ovals, stepped square forms): its rim line is a stepped outline square to
		-- the crater frame, one crest all round but the low uprange lip, every corner filled by a corner
		-- wedge and the mouth's ends by hips (no end of a slope shows); the far rim's height is its slabs'
		local crests: { number } = {}
		local corners, hips = 0, 0
		for _, d in (crater:FindFirstChild("Berm") :: Instance):GetChildren() do
			if d:IsA("BasePart") and string.match(d.Name, "^Berm%d+In$") then
				local _, hi = Bounds.aabb(d)
				table.insert(crests, hi.Y)
			elseif d:IsA("CornerWedgePart") then
				if string.match(d.Name, "^Corner") then
					corners += 1
				elseif string.match(d.Name, "^Hip") then
					hips += 1
				end
			end
		end
		table.sort(crests)
		t.expect(#crests >= 12).toBe(true)
		t.expect(math.abs(crests[#crests] - crests[2]) < 0.01 and crests[1] < crests[2] - 1).toBe(true)
		t.expect(corners >= 12 and corners % 2 == 0).toBe(true)
		t.expect(hips).toBe(4)
		-- spec rev 153: a real pit. The bank lies at SHORE_TOP round one stepped pool of molten gold whose
		-- surface is a step lower; the pool is one hazard box tagged for Systems/Hazards, under the bank's
		-- top; the zone's ground opens under the crater (Landmarks.groundCut) and no base piece is left over
		-- a cut above BASE_CUT
		t.expect(crater:FindFirstChild("Floor")).toBe(nil)
		local pit = crater:FindFirstChild("Pit") :: Instance
		local banks = 0
		for _, d in pit:GetChildren() do
			if d:IsA("BasePart") and string.match(d.Name, "^Bank") then
				banks += 1
				local lo, hi = Bounds.aabb(d)
				t.expect(math.abs(hi.Y - S.SHORE_TOP) < 0.01 and math.abs(lo.Y - S.PIT) < 0.01).toBe(true)
			end
		end
		t.expect(banks >= 8).toBe(true)
		local pool = crater:FindFirstChild("Pool") :: Instance
		local skin = pool:FindFirstChild("Skin") :: BasePart
		local melt = pool:FindFirstChild("Melt") :: BasePart
		local _, skinTop = Bounds.aabb(skin)
		t.expect(math.abs(skinTop.Y - S.POOL_TOP) < 0.01 and S.POOL_TOP < S.SHORE_TOP).toBe(true)
		t.expect(melt.Material).toBe(Enum.Material.Neon)
		t.expect(melt.CanCollide or skin.CanCollide).toBe(false)
		local HazardLogic = require(Shared.Logic.HazardLogic) :: any
		local boxes = 0
		for _, d in pool:GetChildren() do
			if CollectionService:HasTag(d, HazardLogic.TAG) then
				boxes += 1
				local part = d :: BasePart
				t.expect(part.Transparency).toBe(1)
				t.expect(part.CanCollide or part.CanQuery or part.CanTouch).toBe(false)
				local lo, hi = Bounds.aabb(part)
				t.expect(hi.Y < S.SHORE_TOP and hi.Y > S.POOL_TOP and lo.Y < S.POOL_BED).toBe(true)
			end
		end
		t.expect(boxes).toBe(1)
		local cuts = Landmarks.groundCut("sanctum")
		t.expect(#cuts > 0).toBe(true)
		for _, d in (zone:FindFirstChild("Ground") :: Instance):GetChildren() do
			if d:IsA("BasePart") and (d.Name == "Base" or d.Name == "Outer") then
				local lo, hi = Bounds.aabb(d)
				for _, c in cuts do
					local over = lo.X < c.x1 - 1e-3 and hi.X > c.x0 + 1e-3 and lo.Z < c.z1 - 1e-3 and hi.Z > c.z0 + 1e-3
					t.expect(over and hi.Y > S.BASE_CUT + 1e-3).toBe(false)
				end
			end
		end
		-- spec rev 153 (owner: "no balls, circles or ovals"): nothing round in the Radiant Scar's zone
		for _, d in zone:GetDescendants() do
			if d:IsA("Part") and (d.Shape == Enum.PartType.Cylinder or d.Shape == Enum.PartType.Ball) then
				error(`{d:GetFullName()} is round in the Radiant Scar`)
			end
		end
		-- owner 2026-12-09 ("asteroids don't really have" a tail; an impact at a very sharp angle): no
		-- furrow; the core came in from uprange, the zone path's side (the ejecta's Travel runs downrange)
		t.expect(crater:FindFirstChild("Furrow")).toBe(nil)
		local star = crater:FindFirstChild("StarCore") :: Instance
		local coreAt = (star:FindFirstChild("Crack1") :: BasePart).Position
		local ejecta = (zone:FindFirstChild("Ground") :: Instance):FindFirstChild(Ejecta.FOLDER) :: Instance
		local travel = ejecta:GetAttribute("Travel") :: Vector3
		local centre = ejecta:GetAttribute("Centre") :: Vector3
		local head = centre - travel * 70 -- uprange, where the furrow's head was
		-- SCAR-07: the reflex corners must meet above the dark bank at the mouth. Probe the
		-- actual sloping faces, since the corner wedges' bounding boxes hid a 0.4-stud slit.
		local across = ejecta:GetAttribute("Across") :: Vector3
		local berm = (crater:FindFirstChild("Berm") :: Instance):GetChildren()
		local function covered(q: Vector3): boolean
			for _, d in berm do
				if d:IsA("CornerWedgePart") then
					local f = d.CFrame:PointToObjectSpace(q) / d.Size + Vector3.one * 0.5
					if f.Y >= 0 and f.X <= 1 and f.Z >= 0 and f.Y <= math.min(f.X, 1 - f.Z) then
						return true
					end
				end
			end
			return false
		end
		for u = -30, -27 do
			for i = -35, -25 do
				local q = centre + travel * u + across * (i / 10) + Vector3.yAxis * (S.SHORE_TOP + 0.05)
				t.expect(covered(q)).toBe(true)
			end
		end
		local fa = (zone:FindFirstChild("IceField") :: Instance):GetAttributes()
		local function toPath(q: Vector3): number
			local best = math.huge
			for k = 1, fa.PathCount :: number do
				local pt = fa[`Path{k}`] :: Vector3
				best = math.min(best, Vector2.new(q.X - pt.X, q.Z - pt.Z).Magnitude)
			end
			return best
		end
		t.expect(toPath(head) < toPath(coreAt)).toBe(true)
		-- the star-core: half sunk in the pool, standing about 12 studs out of the ground, two glowing cracks,
		-- one warm light
		local coreTop, neon, lights = -math.huge, 0, 0
		for _, d in star:GetDescendants() do
			if d:IsA("BasePart") then
				local _, hi = Bounds.aabb(d)
				coreTop = math.max(coreTop, hi.Y)
				if d.Material == Enum.Material.Neon then
					neon += 1
				end
			elseif d:IsA("PointLight") then
				lights += 1
			end
		end
		t.expect(coreTop >= 9 and coreTop <= 17).toBe(true)
		-- two cracks through the core (and their seams on into the floor), Neon used sparingly
		for _, name in { "Crack1", "Crack2" } do
			t.expect(`{name} {(star:FindFirstChild(name) :: BasePart).Material.Name}`).toBe(`{name} Neon`)
		end
		t.expect(neon <= 6).toBe(true)
		t.expect(lights).toBe(1)
		-- the light column rises out of the core: tall, glowing, nothing to stand on or hit; rev 153 (owner:
		-- "the beam does not reach all the way down"): its foot inside the core's body, its glow from there
		local column = (landmark:FindFirstChild("LightColumn") :: Instance):FindFirstChild("Column") :: BasePart
		t.expect(column.Size.X >= 600).toBe(true)
		t.expect(column.Position.Y - column.Size.X / 2 <= 2).toBe(true)
		local foot = column:FindFirstChild("Foot") :: Attachment
		local footY = column.CFrame:PointToWorldSpace(foot.Position).Y
		t.expect(math.abs(footY - (column.Position.Y - column.Size.X / 2)) < 0.01).toBe(true)
		t.expect(column.CanCollide or column.CanQuery or column.CanTouch).toBe(false)
		t.expect(column:FindFirstChildOfClass("Beam") ~= nil).toBe(true)
		t.expect(column.Position.Y - column.Size.X / 2 <= coreTop).toBe(true)
		t.expect(Vector2.new(column.Position.X - coreAt.X, column.Position.Z - coreAt.Z).Magnitude < 4).toBe(true)
		-- everything over the crater hangs on purpose: marked, never solid, tagged for the client bob
		local function hangs(name: string): number
			local model = landmark:FindFirstChild(name) :: Instance
			t.expect(model:GetAttribute("Floating") ~= nil).toBe(true)
			local pieces = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					pieces += 1
					t.expect(d.CanCollide or d.CanQuery or d.CanTouch).toBe(false)
					t.expect(CollectionService:HasTag(d, (Landmarks :: any).FLOAT_TAG)).toBe(true)
					t.expect(type(d:GetAttribute("FloatPeriod"))).toBe("number")
					t.expect(d.Position.Y > 25).toBe(true)
				end
			end
			return pieces
		end
		t.expect(hangs("Floaters") >= (Landmarks :: any).SANCTUM_FLOATERS * 2).toBe(true)
		t.expect(hangs("StarShards") >= (Landmarks :: any).SANCTUM_SHARDS * 2).toBe(true)
		t.expect(hangs("Chunks") >= (Landmarks :: any).SANCTUM_CHUNKS * 3).toBe(true)
		-- rev 153 (owner: "more chunks and shards higher up along the beam"): debris above 95 studs too, and
		-- every bob 0.6-1.4 studs over 4-8 s
		local high = 0
		for _, name in { "Chunks", "Floaters" } do
			for _, d in (landmark:FindFirstChild(name) :: Instance):GetDescendants() do
				if d:IsA("BasePart") then
					local amp, period = d:GetAttribute("FloatAmp") :: number, d:GetAttribute("FloatPeriod") :: number
					t.expect(amp >= 0.6 and amp <= 1.4 and period >= 4 and period <= 8).toBe(true)
					local body = string.match(d.Name, "Earth$") ~= nil or string.match(d.Name, "^Shard%d+$") ~= nil
					if body and d.Position.Y > 95 then
						high += 1
					end
				end
			end
		end
		t.expect(high >= 6).toBe(true)
		-- the earth chunks: earth on a rock underside with a snow cap (rev 153: no roots, which read as rods)
		local chunks = landmark:FindFirstChild("Chunks") :: Instance
		for i = 1, (Landmarks :: any).SANCTUM_CHUNKS do
			local whole = chunks:FindFirstChild(`Chunk{i}Earth`) ~= nil
				and chunks:FindFirstChild(`Chunk{i}Rock`) ~= nil
				and chunks:FindFirstChild(`Chunk{i}Snow`) ~= nil
				and chunks:FindFirstChild(`Chunk{i}Root1`) == nil
			t.expect(`Chunk{i} {whole}`).toBe(`Chunk{i} true`)
		end
		-- R34: the 8 star shards, one per biome, built dim, hanging 40-90 studs up at uneven heights
		local SunGateLogic = require(Shared.Logic.SunGateLogic) :: any
		local shards: { BasePart } = {}
		for _, d in root:GetDescendants() do
			if
				d:IsA("BasePart")
				and (CollectionService:HasTag(d, SunGateLogic.TAG) or d:GetAttribute("SunRay") ~= nil)
			then
				table.insert(shards, d)
			end
		end
		t.expect(#shards).toBe(SunGateLogic.RAYS)
		local seen: { [number]: boolean } = {}
		local heights: { number } = {}
		for _, d in shards do
			t.expect(d:IsDescendantOf(landmark:FindFirstChild("StarShards") :: Instance)).toBe(true)
			t.expect(CollectionService:HasTag(d, SunGateLogic.TAG)).toBe(true)
			local k = d:GetAttribute("SunRay") :: number
			t.expect(type(k) == "number" and k >= 1 and k <= SunGateLogic.RAYS and not seen[k]).toBe(true)
			seen[k] = true
			t.expect(d.Color).toBe(SunGateLogic.DIM_COLOR)
			t.expect(d.Position.Y >= S.SHARD_Y[1] - 1 and d.Position.Y <= S.SHARD_Y[2] + 1).toBe(true)
			table.insert(heights, d.Position.Y)
		end
		table.sort(heights)
		local minGap, maxGap = math.huge, 0
		for i = 2, #heights do
			minGap = math.min(minGap, heights[i] - heights[i - 1])
			maxGap = math.max(maxGap, heights[i] - heights[i - 1])
		end
		t.expect(heights[#heights] - heights[1] >= 35).toBe(true)
		t.expect(minGap >= 2 and maxGap - minGap >= 2).toBe(true) -- apart, and not evenly stepped
		-- SCAR-02-AC2: with 0, 3 and 8 complete Bestiaries the controller's rule (ray k lit when biome k is
		-- complete, Controllers/SunGateController.paint) lights exactly that many shards
		local Pets = require(Shared.Config.Pets) :: any
		for _, complete in { {}, { 1, 4, 7 }, { 1, 2, 3, 4, 5, 6, 7, 8 } } do
			local album = {}
			for k, b in Biomes.list do
				if table.find(complete, k) then
					for _, pet in Pets.byBiome[b.id] or {} do
						album[pet.id] = { d = true, v = { base = true } }
					end
				end
			end
			local lit = SunGateLogic.lit(album)
			local on = 0
			for _, d in shards do
				if lit[d:GetAttribute("SunRay") :: number] == true then
					on += 1
				end
			end
			t.expect(`{#complete}: {on}`).toBe(`{#complete}: {#complete}`)
		end
		-- SCAR-02-AC3: no more parts than the rev 143 landmark (313 parts: hill, steps, Sun Gate, source,
		-- column, floaters, heart tree and props, Studio 2026-12-08)
		local parts = 0
		for _, d in landmark:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
			end
		end
		t.expect(parts <= 313).toBe(true)
		-- the secrets: Lantern 4 uprange of the crater, in its ejecta's forbidden zone (where the furrow's
		-- head was). Owner 2026-12-09: the Hidden Shrine on the far rim is removed (its secret moves to the
		-- Heartwood's keeper shrine, Secrets.UNHOSTED)
		local function pivotOf(kind: string): Vector3?
			for _, d in zone:GetDescendants() do
				if d:IsA("Model") and d:GetAttribute("PropKind") == kind then
					return d:GetPivot().Position
				end
			end
			return nil
		end
		t.expect(pivotOf("Shrine")).toBe(nil)
		local lantern = pivotOf("StoneLantern")
		t.expect(lantern ~= nil).toBe(SecretProps.ENABLED)
		if lantern then
			t.expect(Vector2.new(lantern.X - head.X, lantern.Z - head.Z).Magnitude <= 16).toBe(true)
		end
		-- dense pockets: each holds a real piece of woodland; at least one has a frozen pond; firs grow
		local kinds: { [string]: number } = {}
		local wild: { Model } = {}
		for _, d in zone:GetDescendants() do
			if d:IsA("Model") then
				local kind = d:GetAttribute("PropKind")
				if type(kind) == "string" then
					kinds[kind] = (kinds[kind] or 0) + 1
				end
				if d:GetAttribute("Bloom") == "wild" then
					table.insert(wild, d)
				end
			end
		end
		for _, k in { "Fir", "Stump", "Log", "Boulder" } do
			t.expect(`{k} {(kinds[k] or 0) > 0}`).toBe(`{k} true`)
		end
		-- owner 2026-12-09: no small ponds outside the hub (the pockets' pond spots are dressed instead)
		t.expect(`FrozenPond {kinds.FrozenPond or 0}`).toBe("FrozenPond 0")
		local k = 1
		while zone:GetAttribute(`HallowPocket{k}`) ~= nil do
			local c = zone:GetAttribute(`HallowPocket{k}`) :: Vector3
			local r = zone:GetAttribute(`HallowPocketR{k}`) :: number
			local inside = 0
			for _, m in wild do
				local at = m:GetPivot().Position
				if Vector2.new(at.X - c.X, at.Z - c.Z).Magnitude < r then
					inside += 1
				end
			end
			t.expect(`pocket {k} dense {inside >= 10}`).toBe(`pocket {k} dense true`)
			k += 1
		end
		-- no clouds over the Radiant Scar: its backdrop is crags, not puffy cloud props
		for _, d in (zone:FindFirstChild("Backdrop") :: Instance):GetDescendants() do
			if d:IsA("BasePart") and string.match(d.Name, "^Puff") then
				error(`{d:GetFullName()} is a cloud prop over the Sanctuary`)
			end
		end
	end)

	-- Studio G4 D1 (2026-12-10): a sparrow that ran into the Radiant Scar's crater stood on the zone base's
	-- low layer under the cut (y -4.6), the only Ground there, 2.4-6.5 studs under the bank and slopes the
	-- crater lays over it, so its owner on the rim was out of CatchLogic.HEIGHT_TOL at 4.4 studs and the
	-- ring decayed (2 of 5 chases). The low layer is marked UnderCut and Systems/Catch reads no runner floor
	-- where a ray down meets it first: the pit is a hole runners go round. Rays here are cast as
	-- Systems/Catch casts them (Include: the zone's Ground, Path and Slick). Before the fix no part carried
	-- the mark, so every ray inside the cut found a floor at -4.6. The player's way down stays: the inner
	-- slopes are at most 24 degrees and the crest has open stretches between the rim's slabs.
	t.test("G4 D1: the Radiant Scar's pit is no runner floor; a player walks down its berm", function()
		local CatchLogic = require(Shared.Logic.CatchLogic) :: any
		local S = (Landmarks :: any).SANCTUM
		local marked: { BasePart } = {}
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute(CatchLogic.UNDER_CUT) ~= nil then
				table.insert(marked, d)
			end
		end
		t.expect(#marked).toBe(1)
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local ground = zone:FindFirstChild("Ground") :: Instance
		local low = marked[1]
		local _, lowTop = Bounds.aabb(low)
		t.expect(low.Parent == ground and math.abs(lowTop.Y - S.BASE_CUT) < 0.01).toBe(true)
		local cuts = Landmarks.groundCut("sanctum")
		t.expect(#cuts > 0).toBe(true)
		local function inCut(x: number, z: number): boolean
			for _, c in cuts do
				if x > c.x0 and x < c.x1 and z > c.z0 and z < c.z1 then
					return true
				end
			end
			return false
		end
		-- the rays: on the installed world in Studio, on this build in the emulated Workspace offline
		local live = Workspace:FindFirstChild("World")
		local world: Instance = root
		if live then
			world = live
		elseif Workspace:GetAttribute("OfflineDom") == true then
			root.Parent = Workspace
		else
			t.skip("needs the installed world (Play) for raycasts")
		end
		local ok, err = pcall(function()
			local area = world:FindFirstChild("Biome_sanctum", true) :: Instance
			local include: { Instance } = {}
			for _, name in { "Ground", "Path", SlickLogic.FOLDER } do
				local f = area:FindFirstChild(name)
				if f then
					table.insert(include, f)
				end
			end
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = include
			rp.RespectCanCollide = true
			local function firstHit(x: number, z: number): RaycastResult?
				return Workspace:Raycast(Vector3.new(x, 20, z), Vector3.new(0, -60, 0), rp)
			end
			local inside, outside = 0, 0
			for _, c in cuts do
				for x = c.x0 + 0.5, c.x1 - 0.5, 2 do
					for z = c.z0 + 0.5, c.z1 - 0.5, 2 do
						local hit = firstHit(x, z)
						inside += 1
						if not hit or hit.Instance:GetAttribute(CatchLogic.UNDER_CUT) ~= true then
							error(`({x}, {z}) in the pit: a runner floor at {if hit then hit.Position.Y else "none"}`)
						end
					end
				end
				-- the 1-stud cell beside each side of the cut (cuts lie on a 1-stud grid; where no other cut
				-- is): the snow is floor again
				for _, q in
					{
						Vector2.new(c.x0 - 0.5, (c.z0 + c.z1) / 2),
						Vector2.new(c.x1 + 0.5, (c.z0 + c.z1) / 2),
						Vector2.new((c.x0 + c.x1) / 2, c.z0 - 0.5),
						Vector2.new((c.x0 + c.x1) / 2, c.z1 + 0.5),
					}
				do
					if not inCut(q.X, q.Y) then
						local hit = firstHit(q.X, q.Y)
						outside += 1
						t.expect(hit ~= nil and hit.Instance:GetAttribute(CatchLogic.UNDER_CUT) == nil).toBe(true)
						t.expect((hit :: RaycastResult).Position.Y > -0.5).toBe(true)
					end
				end
			end
			t.expect(inside > 100 and outside > 0).toBe(true)
		end)
		if root.Parent == Workspace then
			root.Parent = nil
		end
		if not ok then
			error(err, 0)
		end
		-- the berm a player walks down: every inner slope at most 24 degrees (rise over run 0.45), and open
		-- crest (no rim slab or thrown block within a stud of a body 1.5-3 studs over it) in stretches of
		-- 6 studs or more on at least six of its sides
		local crater = (zone:FindFirstChild("Landmark") :: Instance):FindFirstChild("Crater") :: Instance
		local blockers: { BasePart } = {}
		for _, name in { "Rim", "Thrown" } do
			for _, d in (crater:FindFirstChild(name) :: Instance):GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(blockers, d)
				end
			end
		end
		local function blocked(p: Vector3): boolean
			for _, b in blockers do
				local l = b.CFrame:PointToObjectSpace(p)
				local h = b.Size / 2
				if math.abs(l.X) <= h.X + 1 and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z + 1 then
					return true
				end
			end
			return false
		end
		local slopes, open = 0, 0
		for _, d in (crater:FindFirstChild("Berm") :: Instance):GetChildren() do
			if d:IsA("WedgePart") and string.match(d.Name, "^Berm%d+In$") then
				slopes += 1
				if d.Size.Y / d.Size.Z > 0.45 then
					error(`{d.Name}: an inner slope of {d.Size.Y / d.Size.Z} rise over run`)
				end
				-- the crest is the wedge's top back edge (its +Z faces out of the bowl)
				local h = d.Size / 2
				local run, best = 0, 0
				for a = -h.X, h.X, 0.5 do
					local q = d.CFrame:PointToWorldSpace(Vector3.new(a, h.Y, h.Z))
					if blocked(q + Vector3.new(0, 1.5, 0)) or blocked(q + Vector3.new(0, 3, 0)) then
						run = 0
					else
						run += 0.5
						best = math.max(best, run)
					end
				end
				if best >= 6 then
					open += 1
				end
			end
		end
		t.expect(slopes >= 12).toBe(true)
		t.expect(open >= 6).toBe(true)
	end)

	-- Spec rev 147 (SCAR-03) and the Scar ground polish (owner 2026-12-09: "remove the beige square
	-- stickers ... asymmetric segments in the Radiant Scar wall's colours, as if it's slightly infected", part
	-- of the wall, not on top of it)
	t.test("2026-12-09: the Polar face round the Scar's gate is infected in the wall itself", function()
		local WallCreep = require(ServerStorage.WorldBuilders.WallCreep) :: any
		local zone = root:FindFirstChild(`Biome_{WallCreep.ZONE}`, true) :: Instance
		local walls = zone:FindFirstChild("Walls") :: Instance
		local folder = walls:FindFirstChild(WallCreep.FOLDER) :: Instance
		t.expect(folder:IsA("Folder")).toBe(true)
		local w = WallCreep.wallOf(zone)
		t.expect(w ~= nil).toBe(true)
		local wallTop = 0
		local uncovered = 0
		for _, body in w.body do
			local lo, hi = Bounds.aabb(body)
			uncovered += (hi.X - lo.X) * (hi.Y - lo.Y)
			wallTop = math.max(wallTop, hi.Y)
		end
		-- the face layer: blocks FACE deep, their outer faces all on the face plane, from the foot to the
		-- wall's top, inside the runs, never in the gate; no light, emitter, decal, texture or Neon; solid
		-- like the wall
		local parts = 0
		local infected: { { x0: number, x1: number, y0: number, y1: number, d: number } } = {}
		local tones: { [string]: boolean } = {}
		local gold = { 0, 0 }
		local topmost = 0
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				local lo, hi = Bounds.aabb(d)
				uncovered -= (hi.X - lo.X) * (hi.Y - lo.Y)
				t.expect(math.abs(hi.Z - w.faceZ) < 1e-3).toBe(true)
				t.expect(math.abs(hi.Z - lo.Z - WallCreep.FACE) < 1e-3).toBe(true)
				t.expect(lo.Y >= -1e-3 and hi.Y <= wallTop + 1e-3).toBe(true)
				t.expect(math.abs((lo.X + hi.X) / 2 - w.gateX) - (hi.X - lo.X) / 2 >= w.gateHalf - 1e-3).toBe(true)
				t.expect(d.Material ~= Enum.Material.Neon and d.CanCollide).toBe(true)
				if d:GetAttribute("Infected") then
					t.expect(d.Material).toBe(Enum.Material.Sandstone)
					if d.Color == Color3.fromHex("#E6B24A") then
						local side = if lo.X < w.gateX then 1 else 2
						gold[side] += 1
					else
						tones[d.Color:ToHex()] = true
					end
					table.insert(infected, {
						x0 = lo.X,
						x1 = hi.X,
						y0 = lo.Y,
						y1 = hi.Y,
						d = d:GetAttribute("FromGate") :: number,
					})
					topmost = math.max(topmost, hi.Y)
				else
					t.expect(d.Material).toBe(Enum.Material.Glacier)
				end
			elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Decal") or d:IsA("Texture") then
				error(`{d:GetFullName()} is a {d.ClassName} in the wall's infected face`)
			end
		end
		t.expect(parts <= WallCreep.MAX_PARTS).toBe(true)
		t.expect(#infected >= 12).toBe(true)
		-- Keep a few gold accents on each run in addition to the three sandstone tones.
		for _, count in gold do
			assert(count > 0 and count <= WallCreep.GOLD_MAX, `unexpected Scar gold count on gate run: {count}`)
		end
		local n = 0
		for _ in tones do
			n += 1
		end
		t.expect(n >= 3).toBe(true)
		-- the core sits behind the face layer: no visible wall part reaches past the face in front of it
		for _, body in w.body do
			local _, hi = Bounds.aabb(body)
			t.expect(math.abs(hi.Z - (w.faceZ - WallCreep.FACE)) < 1e-3).toBe(true)
		end
		-- from the foot up to the wall's top
		t.expect(topmost >= w.height - 1).toBe(true)
		-- no two face blocks overlap (they butt)
		local all: { { Vector3 } } = {}
		for _, d in folder:GetChildren() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				table.insert(all, { lo, hi })
			end
		end
		for i = 1, #all do
			for j = i + 1, #all do
				local a, c = all[i], all[j]
				local e = 1e-3
				local over = a[1].X < c[2].X - e and c[1].X < a[2].X - e and a[1].Y < c[2].Y - e and c[1].Y < a[2].Y - e
				t.expect(over).toBe(false)
			end
		end
		-- dense by the gate, thinning out: the infected area within 25 studs is over twice the area beyond 50
		local nearArea, farArea = 0, 0
		for _, r in infected do
			local area = (r.x1 - r.x0) * (r.y1 - r.y0)
			if r.d < 25 then
				nearArea += area
			elseif r.d > 50 then
				farArea += area
			end
		end
		t.expect(nearArea > 2 * farArea and farArea > 0).toBe(true)
		-- uneven: one side reaches farther along the wall than the other
		local reach = { 0, 0 }
		for _, r in infected do
			local side = if (r.x0 + r.x1) / 2 < w.gateX then 1 else 2
			reach[side] = math.max(reach[side], r.d)
		end
		t.expect(math.abs(reach[1] - reach[2]) >= 8).toBe(true)
		-- no stickers left: nothing thin stands proud of the face
		for _, d in zone:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 and not string.find(d.Name, "Icicle") then
				local lo, hi = Bounds.aabb(d)
				if lo.Z < w.faceZ + 0.6 and hi.Z > w.faceZ + 0.01 and hi.Z - lo.Z < 0.7 and hi.Y > 1 then
					local x = (lo.X + hi.X) / 2
					if math.abs(x - w.gateX) > w.gateHalf + 8 and math.abs(x - w.gateX) < w.gateHalf + 85 then
						error(`{d:GetFullName()} is a plate on the wall face`)
					end
				end
			end
		end
		-- A full-depth crest can belong to Polar and still show sandstone on the Scar side.
		for _, d in walls:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Infected") then
				local lo = Bounds.aabb(d)
				assert(
					lo.Z >= w.faceZ - WallCreep.FACE - 1e-3,
					`{d:GetFullName()} exposes infection beyond the Polar face`
				)
			end
		end
		assert(math.abs(uncovered) < 0.05, `{uncovered} square studs missing from Polar face`)
		-- Sandstone must branch out from the gate through shared edges, not isolated rectangles.
		local reached: { [number]: boolean } = {}
		for i, r in infected do
			reached[i] = r.d == 0
		end
		local changed
		repeat
			changed = false
			for i, a in infected do
				if reached[i] then
					continue
				end
				for j, b in infected do
					if not reached[j] then
						continue
					end
					local x = math.min(a.x1, b.x1) - math.max(a.x0, b.x0)
					local y = math.min(a.y1, b.y1) - math.max(a.y0, b.y0)
					if math.min(x, y) >= -1e-3 and math.max(x, y) > 1e-3 then
						reached[i] = true
						changed = true
						break
					end
				end
			end
		until not changed
		for i, r in infected do
			assert(reached[i], `detached sandstone at {r.x0}, {r.y0}`)
			-- Each outward step shares one substantial edge with its parent.
			-- Two parents would close a rectangular loop around a patch of ice.
			if r.d > 0 then
				local parents = 0
				for _, b in infected do
					local x = math.min(r.x1, b.x1) - math.max(r.x0, b.x0)
					local y = math.min(r.y1, b.y1) - math.max(r.y0, b.y0)
					if b.d < r.d and math.abs(x) < 1e-3 and y > 1e-3 then
						assert(y >= 1, `pinched branch at {r.x0}, {r.y0}`)
						parents += 1
					end
				end
				assert(parents == 1, `unexpected branch join at {r.x0}, {r.y0}`)
			end
		end
		-- nothing on the Radiant Scar's side of the wall
		for _, d in (root:FindFirstChild("Biome_sanctum", true) :: Instance):GetDescendants() do
			t.expect(d.Name == WallCreep.FOLDER).toBe(false)
		end
	end)

	-- Scar ground polish (owner 2026-12-09): the Scar's ponds and icicles; the crater's tail is gone (the
	-- ejecta has its own test)
	t.test("2026-12-09: the Scar's crater has no tail; its ponds and icicles read as what they are", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		t.expect(zone:FindFirstChild("Furrow", true)).toBe(nil)
		-- a square zone's frozen pond: ice flush with the ground, a broken rim, reeds with heads. Owner
		-- 2026-12-09 ("Remove the small ponds, except the hub ... as decorations"): the Scar builds none; its
		-- builder still takes the pond slots' draws (Scenery.skip), so one built off the world is checked
		for _, m in zone:GetDescendants() do
			t.expect(m:GetAttribute("PropKind") == "FrozenPond").toBe(false)
		end
		local holder = Instance.new("Folder")
		Scenery.place("frozenPond", holder, "Pond", Vector3.new(0, 0, 0), 0.4, 1, Biomes.byId.sanctum, Random.new(5))
		local ponds = 0
		for _, m in holder:GetDescendants() do
			if m:IsA("Model") and m:GetAttribute("PropKind") == "FrozenPond" then
				ponds += 1
				local ice, rim, reeds, heads = 0, 0, 0, 0
				for _, d in m:GetChildren() do
					if d:IsA("BasePart") then
						if string.find(d.Name, "^Ice") then
							ice += 1
							local top = d.Position.Y + d.Size.Y / 2 - m:GetPivot().Position.Y
							t.expect(top > 0.025 and top < 0.2).toBe(true)
						elseif string.find(d.Name, "^Rim") then
							rim += 1
						elseif string.find(d.Name, "^Reed%d") then
							reeds += 1
						elseif string.find(d.Name, "^Cattail") then
							heads += 1
						end
					end
				end
				t.expect(ice >= 3 and rim >= 6 and reeds >= 6 and heads == 2).toBe(true)
			end
		end
		t.expect(ponds).toBe(1)
		holder:Destroy()
		-- the wall icicles are gold-tinted ice, not the ice texture on gold (it renders green)
		for _, d in (zone:FindFirstChild("Walls") :: Instance):GetChildren() do
			if d:IsA("BasePart") and string.find(d.Name, "Icicle") then
				t.expect(d.Material ~= Enum.Material.Glacier).toBe(true)
			end
		end
	end)

	-- Owner 2026-12-09 ("near the crater make it yellow ... it's really the start of the infection"; an
	-- impact at a very sharp angle: "the crater would look elongated, the ejecta should resemble butterfly
	-- wings"; rays "don't make thin little worms"): world/Ejecta
	-- Round 2 (Studio check 2026-12-09: a square apron from a high three-quarter view, brown dirt cells, a
	-- five-tone checker, only a thin band at eye level): two dominant wings with bare snow uprange (a wide V)
	-- and downrange (one narrow tongue), every tone gold, tones in clumps, a low walkable relief
	t.test("2026-12-09: the Scar crater's ejecta is butterfly wings of gold cells in low steps", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local found = (zone:FindFirstChild("Ground") :: Instance):FindFirstChild(Ejecta.FOLDER)
		t.expect(found ~= nil).toBe(true)
		local folder = found :: Instance
		local centre = folder:GetAttribute("Centre") :: Vector3
		local travel = folder:GetAttribute("Travel") :: Vector3
		local across = folder:GetAttribute("Across") :: Vector3
		local cs = Ejecta.CELL
		local parts = folder:GetChildren()
		t.expect(#parts >= 120 and #parts <= Ejecta.MAX_CELL_PARTS).toBe(true)
		-- every part a level slab of whole cells, flush or a few low steps up: snow bound to TP_Snow (no
		-- lift), no shadow, a tone in the zone's gold family (no brown: hue 36-52 degrees, value 0.9+)
		local tones: { [number]: boolean } = {}
		local cells: { [string]: { tone: number, level: number } } = {}
		local area = { plus = 0, minus = 0, tongue = 0, notch = 0, vee = 0, total = 0 }
		local raised = 0
		for _, d in parts do
			t.expect(d.ClassName).toBe("Part")
			local p = d :: BasePart
			local level = p:GetAttribute("Level") :: number
			t.expect(level >= 0 and level <= Ejecta.LEVELS and level == math.floor(level)).toBe(true)
			t.expect(math.abs(p.CFrame.UpVector.Y - 1) < 1e-4).toBe(true)
			t.expect(math.abs(p.Position.Y + p.Size.Y / 2 - (Ejecta.TOP + level * Ejecta.STEP)) < 1e-3).toBe(true)
			t.expect(math.abs(p.Size.Y - (Ejecta.THICK + level * Ejecta.STEP)) < 1e-3).toBe(true)
			t.expect(p.Material).toBe(Enum.Material.Snow)
			t.expect(p.MaterialVariant).toBe("TP_Snow")
			t.expect(p.CastShadow).toBe(false)
			t.expect(p:GetAttribute("Ground")).toBe("ejecta")
			local hue, _, value = p.Color:ToHSV()
			t.expect(`{p.Name} {hue * 360 >= 36 and hue * 360 <= 52 and value >= 0.9}`).toBe(`{p.Name} true`)
			local tone = p:GetAttribute("Tone") :: number
			tones[tone] = true
			local nx, nz = math.round(p.Size.X / cs), math.round(p.Size.Z / cs)
			t.expect(math.abs(p.Size.X - nx * cs) < 1e-3 and math.abs(p.Size.Z - nz * cs) < 1e-3).toBe(true)
			for a = 1, nx do
				for b = 1, nz do
					local q = p.CFrame:PointToWorldSpace(
						Vector3.new((a - 0.5) * cs - p.Size.X / 2, 0, (b - 0.5) * cs - p.Size.Z / 2)
					)
					local rel = Vector3.new(q.X - centre.X, 0, q.Z - centre.Z)
					local u, v = rel:Dot(travel), rel:Dot(across)
					cells[`{math.floor(u / cs)},{math.floor(v / cs)}`] = { tone = tone, level = level }
					if level > 0 then
						raised += 1
					end
					local phi = math.abs(math.deg(math.atan2(v, u)))
					area.total += cs * cs
					if phi >= Ejecta.FORBID[2] then
						area.vee += cs * cs
					elseif phi <= 14 then
						area.tongue += cs * cs
					elseif phi < 40 then
						area.notch += cs * cs
					elseif v > 0 then
						area.plus += cs * cs
					else
						area.minus += cs * cs
					end
				end
			end
		end
		-- darker and lighter golds
		local nTones = 0
		for _ in tones do
			nTones += 1
		end
		t.expect(nTones >= 4).toBe(true)
		-- two broad wings across the travel; bare snow uprange (the V) and in the downrange notches; the
		-- tongue small
		t.expect(area.plus >= 2000 and area.minus >= 2000).toBe(true)
		t.expect(area.vee).toBe(0)
		t.expect(area.notch).toBe(0)
		t.expect(area.tongue < math.min(area.plus, area.minus) / 4).toBe(true)
		-- nothing a single cell wide (every cell in a full 2 x 2 square: broad bands, no worms); tones in
		-- clumps (hardly a cell unlike all its neighbours); the step rule: two neighbours at most one level
		-- apart, a cell beside bare snow at most one level up (beside the berm it may be higher)
		local thin, lone, steep, total = 0, 0, 0, 0
		for name, c in cells do
			total += 1
			local i, j = string.match(name, "^(-?%d+),(-?%d+)$")
			local ci, cj = tonumber(i) :: number, tonumber(j) :: number
			local ok = false
			for _, o in { { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 } } do
				local a, b = ci + o[1], cj + o[2]
				if cells[`{a},{b}`] and cells[`{a + 1},{b}`] and cells[`{a},{b + 1}`] and cells[`{a + 1},{b + 1}`] then
					ok = true
					break
				end
			end
			if not ok then
				thin += 1
			end
			local same, nb = false, 0
			for dj = -1, 1 do
				for di = -1, 1 do
					if di ~= 0 or dj ~= 0 then
						local o = cells[`{ci + di},{cj + dj}`]
						if o then
							nb += 1
							same = same or o.tone == c.tone
							if math.abs(o.level - c.level) > 1 then
								steep += 1
							end
						elseif c.level > 1 then
							local nu, nv = (ci + di + 0.5) * cs, (cj + dj + 0.5) * cs
							if Ejecta.rimGap(Landmarks.SANCTUM_BOWL, nu, nv) >= Ejecta.INNER then
								steep += 1
							end
						end
					end
				end
			end
			if nb > 0 and not same then
				lone += 1
			end
		end
		t.expect(thin).toBe(0)
		t.expect(lone <= total * 0.01).toBe(true)
		t.expect(steep).toBe(0)
		t.expect(raised >= 100).toBe(true)
		-- thrown blocks: a dozen or so, multi-part where large, in the landmark (its cap holds), standing on the
		-- ground or a step
		local thrown = (
				(zone:FindFirstChild("Landmark") :: Instance):FindFirstChild("Crater") :: Instance
			):FindFirstChild(Ejecta.THROWN) :: Instance
		local nThrown = 0
		for _, d in thrown:GetDescendants() do
			if d:IsA("BasePart") then
				nThrown += 1
				t.expect(d.Position.Y - d.Size.Y / 2 < 0.4 + Ejecta.LEVELS * Ejecta.STEP).toBe(true)
			end
		end
		t.expect(nThrown >= 10 and nThrown <= Ejecta.MAX_THROWN_PARTS).toBe(true)
		-- glowing cracks in the bank nearest the pool: Neon, flush, nothing to bump into
		local glow = 0
		for _, d in (zone:FindFirstChild("Crater", true) :: Instance):GetDescendants() do
			if d:IsA("BasePart") and string.find(d.Name, "^Glow%d") then
				glow += 1
				t.expect(d.Material).toBe(Enum.Material.Neon)
				t.expect(d.CanCollide).toBe(false)
			end
		end
		t.expect(glow >= 3).toBe(true)
		-- the cameras for the Studio review come from the built crater
		local views = Ejecta.views(root)
		t.expect(#views).toBe(6)
	end)

	-- owner 2026-12-09 (the Scar from above: "Good, but more yellow in this zone — like a cluster that
	-- stretches toward the centre, into the crater"): one gold cluster whose source is the crater
	-- Round 4 (owner 2026-12-09 on `32-scar-edges.png`: "no yellow patches near the zone edges at all"): it
	-- thins out but reaches every wall; the gates stay clear (the outer band: the next test)
	t.test("2026-12-09: the Scar's gold ground spreads from the crater and thins out towards the walls", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local ground = zone:FindFirstChild("Ground") :: Instance
		local ej = ground:FindFirstChild(Ejecta.FOLDER) :: Instance
		local found = ground:FindFirstChild(Ejecta.SPREAD_FOLDER)
		t.expect(found ~= nil).toBe(true)
		local sf = found :: Instance
		local centre = ej:GetAttribute("Centre") :: Vector3
		local cs = Ejecta.CELL
		local parts = sf:GetChildren()
		t.expect(#parts >= 60 and #parts <= Ejecta.SPREAD.MAX_PARTS).toBe(true)
		local fa = (zone:FindFirstChild("IceField") :: Instance):GetAttributes()
		local entry = fa.Path1 :: Vector3
		local exit = fa[`Path{fa.PathCount}`] :: Vector3
		local function flat(a: Vector3, b: Vector3): number
			return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
		end
		-- gold area (the spread and the ejecta) by 60-stud ring round the crater, and how near the two gates
		local ring: { number } = {}
		local nearEntry, nearExit = math.huge, math.huge
		local function addCells(p: BasePart)
			local nx, nz = math.round(p.Size.X / cs), math.round(p.Size.Z / cs)
			for a = 1, nx do
				for b = 1, nz do
					local q = p.CFrame:PointToWorldSpace(
						Vector3.new((a - 0.5) * cs - p.Size.X / 2, 0, (b - 0.5) * cs - p.Size.Z / 2)
					)
					local k = math.floor(flat(q, centre) / 60) + 1
					ring[k] = (ring[k] or 0) + cs * cs
					nearEntry = math.min(nearEntry, flat(q, entry))
					nearExit = math.min(nearExit, flat(q, exit))
				end
			end
		end
		-- flush slabs of whole cells (no steps: the relief is the ejecta's), snow bound to TP_Snow, no shadow,
		-- nothing thinner than a cell, the zone's golds
		local tones: { [number]: boolean } = {}
		for _, d in parts do
			t.expect(d.ClassName).toBe("Part")
			local p = d :: BasePart
			t.expect(math.abs(p.Position.Y + p.Size.Y / 2 - Ejecta.TOP) < 1e-3).toBe(true)
			t.expect(math.abs(p.Size.Y - Ejecta.THICK) < 1e-3).toBe(true)
			t.expect(p.Material).toBe(Enum.Material.Snow)
			t.expect(p.MaterialVariant).toBe("TP_Snow")
			t.expect(p.CastShadow).toBe(false)
			t.expect(p:GetAttribute("Ground")).toBe("spread")
			t.expect(math.min(p.Size.X, p.Size.Z) >= cs - 1e-3).toBe(true)
			local hue, sat, value = p.Color:ToHSV()
			t.expect(`{p.Name} {hue * 360 >= 36 and hue * 360 <= 52 and value >= 0.9}`).toBe(`{p.Name} true`)
			-- round 4 (Studio build 54: the spread read khaki): saturated golds
			t.expect(`{p.Name} saturation {sat >= 0.5}`).toBe(`{p.Name} saturation true`)
			tones[p:GetAttribute("Tone") :: number] = true
			addCells(p)
		end
		local nTones = 0
		for _ in tones do
			nTones += 1
		end
		t.expect(nTones >= 3).toBe(true)
		-- round 4 (Studio build 54: the wings merged into the spread from above): every ejecta cell is darker
		-- than every spread part (relative luminance), so the butterfly reads as a step out of the spread
		local function lum(c: Color3): number
			return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
		end
		local spreadMin, ejectaMax = math.huge, -math.huge
		for _, d in parts do
			spreadMin = math.min(spreadMin, lum((d :: BasePart).Color))
		end
		for _, d in ej:GetChildren() do
			ejectaMax = math.max(ejectaMax, lum((d :: BasePart).Color))
			addCells(d :: BasePart)
		end
		t.expect(`step {ejectaMax <= spreadMin - 0.03}`).toBe("step true")
		-- densest by the crater, thinning out ring by ring (a ring's share of its whole area)
		local function share(k: number): number
			return (ring[k] or 0) / (math.pi * ((k * 60) ^ 2 - ((k - 1) * 60) ^ 2))
		end
		t.expect(`rings {share(2) >= 0.3 and share(2) > share(3) and share(3) > share(4)}`).toBe("rings true")
		-- the gates stay clear (IceSpawnLogic's gate zones, 30 studs either side of the path's ends)
		t.expect(`entry {nearEntry >= 30} exit {nearExit >= 30}`).toBe("entry true exit true")
		-- it replaces the zone's patches: only the pockets' moss is left (the woodland floor)
		for _, d in (ground:FindFirstChild("Patches") :: Instance):GetChildren() do
			t.expect(`{d.Name} {d:GetAttribute("Ground")}`).toBe(`{d.Name} moss`)
		end
		-- the decor follows the same field: transformed (gold leaves, warm bark) by the crater, frosted far off
		local inner, innerGold, outer, outerGold = 0, 0, 0, 0
		for _, m in zone:GetDescendants() do
			local stage = m:GetAttribute("Bloom")
			if m:IsA("Model") and stage then
				local r = flat(m:GetPivot().Position, centre)
				if r <= 120 then
					inner += 1
					innerGold += if stage == "hallowed" then 1 else 0
				elseif r >= 180 then
					outer += 1
					outerGold += if stage == "hallowed" then 1 else 0
				end
			end
		end
		t.expect(`decor {innerGold >= inner * 0.5 and outerGold <= outer * 0.25}`).toBe("decor true")
	end)

	-- Round 4 (owner 2026-12-09 on `32-scar-edges.png`: "no yellow patches near the zone edges at all"): the
	-- spread covers the floor up to the walls: in the outer band (within 40 studs of a wall's face) at least
	-- 15 % gold, every quadrant's share of it gold patches, every corner (60 x 60 studs) several, patches
	-- meeting the walls' feet and a few stains climbing the side walls' lower faces
	t.test("2026-12-09: the Scar's gold reaches every wall and corner, and climbs the side walls as stains", function()
		local zone = root:FindFirstChild("Biome_sanctum", true) :: Instance
		local ground = zone:FindFirstChild("Ground") :: Instance
		local sf = ground:FindFirstChild(Ejecta.SPREAD_FOLDER) :: Instance
		local ej = ground:FindFirstChild(Ejecta.FOLDER) :: Instance
		local walls = zone:FindFirstChild("Walls") :: Instance
		-- the zone's centre (Studio B66 / B68-2: this was `Ground:FindFirstChild("Base")`, but the crater's
		-- ground cut splits the base into 29 pieces named Base; offline the first is the centre's under-cut
		-- layer, in Studio it was the north piece 125.5 studs off, so the quadrants, faces and corners were
		-- measured round the wrong point: the north corners fell outside the zone and read as no gold, the
		-- numbers Studio reported. tools/sim/scar_gold_probe.luau --base -3536.5 reproduces them offline)
		local o = Biomes.byId.sanctum.origin
		-- the walls' inner faces (the side walls' bodies, 18 thick, and the exit walls')
		local w = walls:FindFirstChild("W") :: BasePart
		local faceX = math.abs(w.Position.X - o.X) - w.Size.X / 2
		local nw = walls:FindFirstChild("NW") :: BasePart
		local faceZ = math.abs(nw.Position.Z - o.Z) - nw.Size.X / 2
		t.expect(faceX > 50 and faceZ > 100).toBe(true)
		local fa = (zone:FindFirstChild("IceField") :: Instance):GetAttributes()
		local pts: { Vector3 } = {}
		for k = 1, fa.PathCount :: number do
			table.insert(pts, fa[`Path{k}`] :: Vector3)
		end
		local function toPath(q: Vector3): number
			local best = math.huge
			for k = 1, #pts - 1 do
				local a, c = pts[k], pts[k + 1]
				local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
				local tt = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
				local p = a + ab * tt
				best = math.min(best, Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude)
			end
			return best
		end
		local function quadrant(x: number, z: number): string
			return `{if x < o.X then "W" else "E"}{if z < o.Z then "S" else "N"}`
		end
		-- the band's floor (the path's strip aside) by quadrant, on a 3-stud grid
		local area: { [string]: number } = {}
		for x = o.X - faceX + 1.5, o.X + faceX, 3 do
			for z = o.Z - faceZ + 1.5, o.Z + faceZ, 3 do
				local ex, ez = faceX - math.abs(x - o.X), faceZ - math.abs(z - o.Z)
				if math.min(ex, ez) < 40 and toPath(Vector3.new(x, 0, z)) > (fa.PathWidth :: number) / 2 then
					local k = quadrant(x, z)
					area[k] = (area[k] or 0) + 9
				end
			end
		end
		-- the gold there: the spread's and the ejecta's cells
		local cs = Ejecta.CELL
		local gold: { [string]: number } = {}
		local bandParts: { [string]: { [Instance]: boolean } } = {}
		local cornerParts: { [string]: { [Instance]: boolean } } = {}
		local touching = 0
		local function addCells(p: BasePart)
			local hit = false
			local nx, nz = math.round(p.Size.X / cs), math.round(p.Size.Z / cs)
			for a = 1, nx do
				for b = 1, nz do
					local q = p.CFrame:PointToWorldSpace(
						Vector3.new((a - 0.5) * cs - p.Size.X / 2, 0, (b - 0.5) * cs - p.Size.Z / 2)
					)
					local ex, ez = faceX - math.abs(q.X - o.X), faceZ - math.abs(q.Z - o.Z)
					local k = quadrant(q.X, q.Z)
					if math.min(ex, ez) < 40 then
						gold[k] = (gold[k] or 0) + cs * cs
						bandParts[k] = bandParts[k] or {}
						bandParts[k][p] = true
					end
					if ex < 60 and ez < 60 then
						cornerParts[k] = cornerParts[k] or {}
						cornerParts[k][p] = true
					end
					hit = hit or math.min(ex, ez) < 3
				end
			end
			if hit then
				touching += 1
			end
		end
		for _, d in sf:GetChildren() do
			addCells(d :: BasePart)
		end
		for _, d in ej:GetChildren() do
			addCells(d :: BasePart)
		end
		local total, totalArea = 0, 0
		local report = {}
		for _, k in { "WN", "EN", "WS", "ES" } do
			local n, nc = 0, 0
			local inBand: { [Instance]: boolean } = bandParts[k] or {}
			local inCorner: { [Instance]: boolean } = cornerParts[k] or {}
			for _ in inBand do
				n += 1
			end
			for _ in inCorner do
				nc += 1
			end
			total += gold[k] or 0
			totalArea += area[k]
			local share = (gold[k] or 0) / area[k]
			table.insert(report, `{k} {share >= 0.08 and n >= 4 and nc >= 3}`)
		end
		t.expect(table.concat(report, " ")).toBe("WN true EN true WS true ES true")
		t.expect(`band {total / totalArea >= 0.15}`).toBe("band true")
		t.expect(`touching {touching >= 12}`).toBe("touching true")
		-- the stains: on the side walls' faces, standing in the gold at their feet; part of the wall (its
		-- material), the spread's gold, no collision, no Neon, low on the face
		local found = ground:FindFirstChild(Ejecta.STAINS.FOLDER)
		t.expect(found ~= nil).toBe(true)
		local stains = found :: Instance
		local bands = 0
		for _, d in stains:GetChildren() do
			local p = d :: BasePart
			t.expect(p:GetAttribute("Ground")).toBe("stain")
			t.expect(p.CanCollide or p.CanQuery or p.CastShadow).toBe(false)
			t.expect(p.Material).toBe(w.Material)
			local lo, hi = Bounds.aabb(p)
			local inX, outX = math.abs(lo.X - o.X), math.abs(hi.X - o.X)
			-- set into the face, standing off it under a quarter stud
			t.expect(`{p.Name} {math.min(inX, outX) >= faceX - 0.25 and math.max(inX, outX) > faceX}`)
				.toBe(`{p.Name} true`)
			t.expect(hi.Y <= 8).toBe(true)
			local hue, _, value = p.Color:ToHSV()
			t.expect(`{p.Name} {hue * 360 >= 36 and hue * 360 <= 52 and value >= 0.9}`).toBe(`{p.Name} true`)
			if string.find(p.Name, "Band$") then
				bands += 1
				t.expect(lo.Y < 0).toBe(true)
			end
		end
		t.expect(`stains {bands >= 2 and bands <= 2 * Ejecta.STAINS.PER_SIDE}`).toBe("stains true")
		t.expect(sf:GetAttribute("Stains")).toBe(bands)
	end)

	-- Spec rev 135 (owner 2026-12-08: "a real, full building at normal scale, with an interior inside")
	t.test(
		"rev 135: the Polar Observatory is a walk-in hall: door, headroom, slit, furnished, a clear walk in",
		function()
			local zone = root:FindFirstChild("Biome_polar", true) :: Instance
			local f = IceSpawnLogic.fromAttributes((zone:FindFirstChild("IceField") :: Instance):GetAttributes()) :: any
			local landmark = zone:FindFirstChild("Landmark") :: Instance
			local O = Landmarks.OBS
			t.expect(landmark:FindFirstChild("Colonnade") == nil).toBe(true)
			for _, name in { "Observatory", "Gallery", "Porch", "Approach", "Wing" } do
				local m = landmark:FindFirstChild(name)
				t.expect(`{name} {m ~= nil and m:GetAttribute("Architectural") ~= nil}`).toBe(`{name} true`)
			end
			local hall = landmark:FindFirstChild("Observatory") :: Model
			local F = hall.WorldPivot
			-- every piece inside the footprint the ice field keeps clear (radius unchanged: 50)
			for _, d in landmark:GetDescendants() do
				if d:IsA("BasePart") and d:FindFirstAncestor("Encased") == nil then
					local flat = Vector3.new(d.Position.X - f.landmark.X, 0, d.Position.Z - f.landmark.Z)
					if flat.Magnitude > f.landmarkRadius then
						error(`{d:GetFullName()} {flat.Magnitude} studs out (radius {f.landmarkRadius})`)
					end
				end
			end
			-- player scale (avatar 5 studs): the door 6+ wide and 8+ tall, the walls 12+ over the floor
			local function part(m: Instance, name: string): BasePart
				local p = m:FindFirstChild(name)
				t.expect(`{name} {p ~= nil}`).toBe(`{name} true`)
				return p :: BasePart
			end
			local jl, jr = part(hall, "DoorJambL"), part(hall, "DoorJambR")
			local head, sill = part(hall, "DoorHead"), part(hall, "Threshold")
			local doorW = (F:PointToObjectSpace(jr.Position).X - jr.Size.X / 2)
				- (F:PointToObjectSpace(jl.Position).X + jl.Size.X / 2)
			local doorH = (F:PointToObjectSpace(head.Position).Y - head.Size.Y / 2)
				- (F:PointToObjectSpace(sill.Position).Y + sill.Size.Y / 2)
			t.expect(`door {doorW >= 6 and doorH >= 8}`).toBe("door true")
			t.expect(O.WALL_TOP - O.FLOOR_TOP >= 12).toBe(true)
			-- indoors (no falling snow in the hall, WeatherController): the tag and a cylinder over the hall
			t.expect(hall:HasTag(Landmarks.INDOOR_TAG)).toBe(true)
			t.expect(hall:GetAttribute("IndoorRadius") :: number >= O.A_OUT - O.WALL_T).toBe(true)
			t.expect(hall:GetAttribute("IndoorTop") :: number >= O.WALL_TOP).toBe(true)
			-- the dome is open along the telescope's slit, and the tube passes out through it into the sky
			for _, d in hall:GetChildren() do
				t.expect(d.Name:match(`^Dome{O.SLIT}_`) == nil).toBe(true)
			end
			local scope = landmark:FindFirstChild("Telescope") :: Model?
			assert(scope, "the telescope")
			t.expect(scope:GetAttribute("PropKind")).toBe("Telescope")
			local lens = part(scope, "Lens")
			local domeC = (F * CFrame.new(0, O.DOME_Y, 0)).Position
			t.expect((lens.Position - domeC).Magnitude > O.DOME_R + 2).toBe(true)
			local tube = part(scope, "Tube")
			local tubeR = tube.Size.Y / 2
			for _, d in hall:GetChildren() do
				if d:IsA("BasePart") and d.Name:match("^Dome") then
					for s = -0.5, 0.5, 0.025 do
						local q =
							d.CFrame:PointToObjectSpace((tube.CFrame * CFrame.new(s * tube.Size.X, 0, 0)).Position)
						local hit = math.abs(q.X) < d.Size.X / 2 + tubeR
							and math.abs(q.Y) < d.Size.Y / 2 + tubeR
							and math.abs(q.Z) < d.Size.Z / 2 + tubeR
						if hit then
							error(`the telescope runs through {d.Name}`)
						end
					end
				end
			end
			-- furnished: every piece a multi-part prop standing on the hall's floor (or the bridge's deck),
			-- wholly inside the walls (the stove's flue runs into the wall on purpose); warm lights inside
			local function insideHall(v: Vector3, slack: number): boolean
				local q = F:PointToObjectSpace(v)
				for i = 0, 11 do
					local a = i * math.pi / 6
					if q.X * math.sin(a) - q.Z * math.cos(a) > O.A_OUT - O.WALL_T + slack then
						return false
					end
				end
				return true
			end
			local kinds: { [string]: number } = {}
			for _, kind in
				{
					"Desk",
					"Chair",
					"Bookshelf",
					"MapCabinet",
					"Globe",
					"MapTable",
					"Stove",
					"WoodBox",
					"Armchair",
					"FloorLamp",
					"Clock",
				}
			do
				kinds[kind] = O.FLOOR_TOP
			end
			kinds.Rug = O.FLOOR_TOP
			kinds.ObserverChair = O.DECK_TOP
			local found: { [string]: number } = {}
			for _, m in landmark:GetChildren() do
				local kind = m:GetAttribute("PropKind")
				if m:IsA("Model") and type(kind) == "string" and kinds[kind] then
					found[kind] = (found[kind] or 0) + 1
					t.expect(`{m.Name} indoor {m:GetAttribute("Indoor")}`).toBe(`{m.Name} indoor true`)
					t.expect(math.abs(m.WorldPivot.Position.Y - (F.Position.Y + kinds[kind])) < 0.02).toBe(true)
					local n = 0
					for _, p in m:GetDescendants() do
						if p:IsA("BasePart") then
							n += 1
							if p.Name ~= "Flue" then
								for _, cx in { -0.5, 0.5 } do
									for _, cz in { -0.5, 0.5 } do
										local corner = (p.CFrame * CFrame.new(cx * p.Size.X, 0, cz * p.Size.Z)).Position
										if not insideHall(corner, 0.06) then
											error(`{m.Name}.{p.Name} pokes into the wall`)
										end
									end
								end
							end
						end
					end
					t.expect(n >= 3).toBe(true)
				end
			end
			for kind in kinds do
				t.expect(`{kind} {found[kind] ~= nil}`).toBe(`{kind} true`)
			end
			t.expect(found.Rug).toBe(2)
			for _, chart in { "StarChart", "WallMap", "PlanetChart" } do
				local c = hall:FindFirstChild(chart)
				t.expect(`{chart} {c ~= nil and c:GetAttribute("PropKind") ~= nil}`).toBe(`{chart} true`)
			end
			local inside = 0
			for _, d in landmark:GetDescendants() do
				if d:IsA("PointLight") and insideHall((d.Parent :: BasePart).Position, 0) then
					inside += 1
				end
			end
			t.expect(inside >= 3).toBe(true)
			-- a clear walk from the door to the zone path: no zone decor in the corridor (world/Biome `Approach`)
			local doorAttr = landmark:GetAttribute("Approach")
			t.expect(typeof(doorAttr)).toBe("Vector3")
			local door = doorAttr :: Vector3
			local function pathGap(q: Vector3): number
				local best = math.huge
				for i = 1, #f.path - 1 do
					local a, c = f.path[i], f.path[i + 1]
					local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
					local aq = Vector3.new(q.X - a.X, 0, q.Z - a.Z)
					local u = math.clamp(aq:Dot(ab) / ab:Dot(ab), 0, 1)
					best = math.min(best, (aq - ab * u).Magnitude)
				end
				return best
			end
			local reach = f.landmarkRadius
			while reach < f.landmarkRadius + 80 and pathGap(f.landmark + door * reach) > f.pathWidth / 2 do
				reach += 2
			end
			t.expect(reach < f.landmarkRadius + 80).toBe(true)
			for _, d in zone:GetDescendants() do
				if d:IsA("Model") and d:GetAttribute("PropKind") and not d:IsDescendantOf(landmark) then
					local rel = Vector3.new(d:GetPivot().X - f.landmark.X, 0, d:GetPivot().Z - f.landmark.Z)
					local along = rel:Dot(door)
					if along > 0 and along < reach and (rel - door * along).Magnitude < 5 then
						error(`{d:GetFullName()} stands on the walk from the observatory to the path`)
					end
				end
			end
			-- no zone decor inside the building
			for _, d in zone:GetDescendants() do
				local owner = d:FindFirstAncestorWhichIsA("Model")
				if
					d:IsA("BasePart")
					and not d:IsDescendantOf(landmark)
					and owner
					and owner:GetAttribute("PropKind")
				then
					local q = F:PointToObjectSpace(d.Position)
					t.expect(Vector2.new(q.X, q.Z).Magnitude > O.FOUND_R).toBe(true)
				end
			end
			-- a clear walk at head height (3.1-8 studs up, above every step and floor) from the snow up the
			-- walk, through the door and across the hall to the stair's foot, then up the stair onto the deck
			local blockers: { BasePart } = {}
			for _, d in landmark:GetDescendants() do
				if d:IsA("BasePart") and d.CanCollide and d:FindFirstAncestor("Encased") == nil then
					table.insert(blockers, d)
				end
			end
			local function clearAt(v: Vector3): BasePart?
				for _, b in blockers do
					local q = b.CFrame:PointToObjectSpace(v)
					if
						math.abs(q.X) < b.Size.X / 2
						and math.abs(q.Y) < b.Size.Y / 2
						and math.abs(q.Z) < b.Size.Z / 2
					then
						return b
					end
				end
				return nil
			end
			local T = F * CFrame.Angles(0, -O.SLIT * math.pi / 6, 0)
			local ST, Bd = O.STAIR, O.BRIDGE
			local stairX = (ST.x0 + ST.x1) / 2
			local rise = (O.DECK_TOP - O.FLOOR_TOP) / ST.risers
			local footZ = Bd.z0 - (ST.risers - 1) * ST.run -- the first tread's front edge
			local foot = F:PointToObjectSpace((T * CFrame.new(stairX, 0, footZ - 1.5)).Position)
			local route = {
				Vector3.new(0, 0, -44),
				Vector3.new(0, 0, -20),
				Vector3.new(0, 0, -14),
				Vector3.new(foot.X, 0, foot.Z),
			}
			for i = 1, #route - 1 do
				local a, c = route[i], route[i + 1]
				local across = (c - a).Unit:Cross(Vector3.yAxis)
				local steps = math.ceil((c - a).Magnitude / 0.5)
				for s = 0, steps do
					for _, side in { -1.2, 0, 1.2 } do
						for _, y in { 3.1, 4.5, 6, 8 } do
							local v = a:Lerp(c, s / steps) + across * side + Vector3.new(0, y, 0)
							local b = clearAt((F * CFrame.new(v)).Position)
							if b then
								error(`the walk in is blocked by {b:GetFullName()} at {v}`)
							end
						end
					end
				end
			end
			-- the stair: five treads, then the deck (heights over each tread: 1.1-5.5 studs), on to the
			-- deck's middle past the stair's head
			for z = footZ - 1.2, Bd.z0 + 2.4, 0.4 do
				local floor = if z < footZ
					then O.FLOOR_TOP
					elseif z >= Bd.z0 then O.DECK_TOP
					else O.FLOOR_TOP + rise * (math.floor((z - footZ) / ST.run) + 1)
				for _, x in { ST.x0 + 0.6, stairX, ST.x1 - 0.6 } do
					for _, dy in { 1.1, 3, 5.5 } do
						local b = clearAt((T * CFrame.new(x, floor + dy, z)).Position)
						if b then
							error(`the stair is blocked by {b:GetFullName()} at {x}, {floor + dy}, {z}`)
						end
					end
				end
			end
			-- owner 2026-12-08 ("a more normal little bridge to the telescope"): a walkable stair (rise under
			-- 1 stud, 3+ wide, handrails both sides), the deck under the eyepiece at an observer's eye below
			-- it, the chair on the deck facing the eyepiece, no round parts in the bridge or the chair
			t.expect(rise < 1 and ST.x1 - ST.x0 >= 3).toBe(true)
			local gallery = landmark:FindFirstChild("Gallery") :: Model
			for _, name in { "Handrail1", "Handrail2", "Newel1", "Newel2", "Deck" } do
				part(gallery, name)
			end
			local deck = part(gallery, "Deck")
			local eye = (T:PointToObjectSpace(part(scope, "Eyepiece").Position))
			local deckTop = T:PointToObjectSpace(deck.Position).Y + deck.Size.Y / 2
			t.expect(math.abs(deckTop - O.DECK_TOP) < 0.01).toBe(true)
			t.expect(`eye over deck {eye.Y - deckTop >= 4.2 and eye.Y - deckTop <= 5.4}`).toBe("eye over deck true")
			t.expect(eye.X > Bd.x0 + 1 and eye.X < Bd.x1 and eye.Z > Bd.z0 and eye.Z < Bd.z1).toBe(true)
			local chair = landmark:FindFirstChild("ObserverChair") :: Model
			assert(chair, "the observer's chair")
			local seat = part(chair, "Seat")
			local seatTop = T:PointToObjectSpace(seat.Position).Y + seat.Size.Y / 2
			t.expect(math.abs(seatTop + 2.5 - eye.Y) < 1).toBe(true)
			local toEye = T:VectorToObjectSpace(chair.WorldPivot.LookVector)
			t.expect(toEye.Z < -0.9).toBe(true) -- faces the eyepiece (along -Z of the telescope's frame)
			for _, m in { gallery, chair } do
				for _, d in m:GetDescendants() do
					if d:IsA("Part") then
						t.expect(`{d.Name} {d.Shape.Name}`).toBe(`{d.Name} Block`)
					end
				end
			end
		end
	)

	-- Owner 2026-12-08 (design/owner-input/2026-12-08-houses-scale.md: "if we make houses, then at a normal
	-- scale"; 2026-12-09: "the house at normal scale ... the one in Japanese style"): every house-like
	-- building at player scale. The Pine Gorge house is walk-in and furnished; the igloos' doors are taller
	-- than an avatar and set back in a passage; no round parts in either.
	t.test("houses at player scale: the Pine Gorge house is walk-in, igloos have avatar-size doors", function()
		local AVATAR = LogicLint.AVATAR
		local zone = root:FindFirstChild("Biome_pine", true) :: Instance
		local f = IceSpawnLogic.fromAttributes((zone:FindFirstChild("IceField") :: Instance):GetAttributes()) :: any
		local landmark = zone:FindFirstChild("Landmark") :: Instance
		t.expect(landmark:FindFirstChild("Cabin") == nil).toBe(true)
		local house = landmark:FindFirstChild("House") :: Model
		assert(house, "the Pine Gorge house")
		t.expect(house:GetAttribute("Architectural") ~= nil).toBe(true)
		local H = house.WorldPivot
		local function part(name: string): BasePart
			local p = house:FindFirstChild(name)
			assert(p and p:IsA("BasePart"), name)
			return p
		end
		local function lo(p: BasePart): Vector3
			return H:PointToObjectSpace(p.Position) - p.Size / 2
		end
		local function hi(p: BasePart): Vector3
			return H:PointToObjectSpace(p.Position) + p.Size / 2
		end
		-- the doorway: 1.3+ avatars tall and 4+ wide over the floor; walls and eaves over the avatar
		local floorTop = hi(part("Floor")).Y
		t.expect(math.abs(floorTop - PineHouse.FLOOR_TOP) < 0.01).toBe(true)
		local doorW = lo(part("DoorJambR")).X - hi(part("DoorJambL")).X
		local doorH = lo(part("DoorHead")).Y - floorTop
		t.expect(`door {string.format("%.1f x %.1f", doorW, doorH)} {doorW >= 4 and doorH >= 1.3 * AVATAR}`)
			.toBe(`door {string.format("%.1f x %.1f", doorW, doorH)} true`)
		t.expect(PineHouse.WALL_TOP - floorTop >= 1.8 * AVATAR).toBe(true)
		for _, d in house:GetChildren() do
			if d:IsA("BasePart") and d.Name:match("^Roof") then
				-- a roof plane's lowest edge (its underside at either end) over the floor
				local box = d.CFrame:PointToWorldSpace(Vector3.new(0, -d.Size.Y / 2, -d.Size.Z / 2))
				local box2 = d.CFrame:PointToWorldSpace(Vector3.new(0, -d.Size.Y / 2, d.Size.Z / 2))
				local eaves = math.min(box.Y, box2.Y) - H.Y - floorTop
				t.expect(`{d.Name} eaves {eaves >= AVATAR + 1}`).toBe(`{d.Name} eaves true`)
			end
		end
		-- indoors: tagged, the cylinder over the room
		t.expect(house:HasTag(Landmarks.INDOOR_TAG)).toBe(true)
		t.expect(house:GetAttribute("IndoorRadius") :: number >= PineHouse.HALF_D).toBe(true)
		-- furnished: each piece a multi-part prop marked Indoor, standing on the floor inside the walls
		local inner = Vector2.new(PineHouse.HALF_W - PineHouse.WALL, PineHouse.HALF_D - PineHouse.WALL)
		for _, kind in { "Irori", "Zabuton", "StepChest", "Tokonoma", "Andon", "Chabudai" } do
			local m: Model? = nil
			for _, c in landmark:GetChildren() do
				if c:IsA("Model") and c:GetAttribute("PropKind") == kind then
					m = c
				end
			end
			assert(m, kind)
			t.expect(`{kind} indoor {m:GetAttribute("Indoor")}`).toBe(`{kind} indoor true`)
			t.expect(math.abs(H:PointToObjectSpace(m.WorldPivot.Position).Y - floorTop) < 0.01).toBe(true)
			local n = 0
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					n += 1
					local a, b = lo(p), hi(p)
					local inside = a.X >= -inner.X - 0.01 and b.X <= inner.X + 0.01 and a.Z >= -inner.Y - 0.01
					inside = inside and b.Z <= inner.Y + 0.01 and a.Y >= floorTop - 0.01
					t.expect(`{kind}.{p.Name} inside {inside}`).toBe(`{kind}.{p.Name} inside true`)
				end
			end
			t.expect(n >= 3).toBe(true)
		end
		local lights = 0
		for _, d in landmark:GetDescendants() do
			if d:IsA("PointLight") then
				local q = H:PointToObjectSpace((d.Parent :: BasePart).Position)
				if math.abs(q.X) < inner.X and math.abs(q.Z) < inner.Y then
					lights += 1
				end
			end
		end
		t.expect(lights >= 2).toBe(true)
		-- a clear walk at head height from in front of the step stone, through the doorway, to the room's
		-- middle (colliding parts of the landmark only; the curtain and the kettle do not collide)
		local blockers: { BasePart } = {}
		for _, d in landmark:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide then
				table.insert(blockers, d)
			end
		end
		local doorX = (PineHouse.DOOR.x0 + PineHouse.DOOR.x1) / 2
		local route = {
			Vector3.new(doorX, 0, PineHouse.VERANDA + 4),
			Vector3.new(doorX, 0, PineHouse.HALF_D),
			Vector3.new(doorX, 0, 1.5),
			Vector3.new(0, 0, 3.5),
		}
		for i = 1, #route - 1 do
			local a, c = route[i], route[i + 1]
			local steps = math.ceil((c - a).Magnitude / 0.5)
			for s = 0, steps do
				local q = a:Lerp(c, s / steps)
				local base = if q.Z > PineHouse.VERANDA then 0.6 else floorTop
				for _, side in { -1.2, 0, 1.2 } do
					for _, dy in { 1.1, 3, 5.5 } do
						local v = (H * CFrame.new(q.X + side, base + dy, q.Z)).Position
						for _, b in blockers do
							local o = b.CFrame:PointToObjectSpace(v)
							if
								math.abs(o.X) < b.Size.X / 2
								and math.abs(o.Y) < b.Size.Y / 2
								and math.abs(o.Z) < b.Size.Z / 2
							then
								error(`the walk into the house is blocked by {b:GetFullName()} at {q} +{dy}`)
							end
						end
					end
				end
			end
		end
		-- inside the footprint the ice field keeps clear
		for _, d in landmark:GetDescendants() do
			if d:IsA("BasePart") and d:FindFirstAncestor("Encased") == nil then
				local flat = Vector3.new(d.Position.X - f.landmark.X, 0, d.Position.Z - f.landmark.Z)
				t.expect(`{d.Name} {flat.Magnitude <= f.landmarkRadius}`).toBe(`{d.Name} true`)
			end
		end
		-- no round parts in the house, its furniture or the gate (owner 2026-12-08)
		for _, d in house:GetDescendants() do
			if d:IsA("Part") then
				t.expect(`{d.Name} {d.Shape.Name}`).toBe(`{d.Name} Block`)
			end
		end
		-- the gate's own posts, beams, roofs and sign (its lamps are the zone's lamp props)
		for _, d in (landmark:FindFirstChild("TimberGate") :: Instance):GetChildren() do
			if d:IsA("Part") then
				t.expect(`{d.Name} {d.Shape.Name}`).toBe(`{d.Name} Block`)
			end
		end
		for _, c in landmark:GetChildren() do
			if c:IsA("Model") and c:GetAttribute("Indoor") then
				for _, d in c:GetDescendants() do
					if d:IsA("Part") then
						t.expect(`{d.Name} {d.Shape.Name}`).toBe(`{d.Name} Block`)
					end
				end
			end
		end
		-- igloos (Polar heroes): the door 1.3+ avatars tall and 3+ wide, at the back of a passage 3+ deep
		local igloos = 0
		local polar = root:FindFirstChild("Biome_polar", true) :: Instance
		for _, m in polar:GetDescendants() do
			if m:IsA("Model") and m:GetAttribute("PropKind") == "Igloo" then
				igloos += 1
				local pv = m.WorldPivot
				local door = m:FindFirstChild("Door") :: BasePart
				local cheek = m:FindFirstChild("Tunnel1") :: BasePart
				assert(door and cheek, m:GetFullName())
				local dq, cq = pv:PointToObjectSpace(door.Position), pv:PointToObjectSpace(cheek.Position)
				local depth = -(cq.Z - cheek.Size.Z / 2) - -(dq.Z - door.Size.Z / 2)
				local ok = door.Size.Y >= 1.3 * AVATAR and door.Size.X >= 3 and depth >= 3
				t.expect(`{m:GetFullName()} {ok}`).toBe(`{m:GetFullName()} true`)
				for _, d in m:GetDescendants() do
					if d:IsA("Part") then
						t.expect(d.Shape).toBe(Enum.PartType.Block)
					end
				end
			end
		end
		t.expect(igloos > 0).toBe(true)
	end)

	t.test("zones are connected directly: no portals, a frost barrier on every exit but the last", function()
		local portals, barriers, seals = 0, {}, 0
		for _, d in root:GetDescendants() do
			if string.find(string.lower(d.Name), "portal") or d:HasTag("Portal") then
				portals += 1
			end
			if d:HasTag("FrostBarrier") then
				table.insert(barriers, d)
			end
			if d:HasTag("FrostBarrierSeal") then
				seals += 1
				t.expect((d :: BasePart).CanCollide).toBe(true)
			end
		end
		t.expect(portals).toBe(0)
		t.expect(#barriers).toBe(#Biomes.list - 1)
		t.expect(seals).toBe(#Biomes.list - 1)
		-- each barrier locks the next zone in the chain and stands in the border between the two zones
		for _, m in barriers do
			local zone = Biomes.get(m:GetAttribute("Zone") :: string)
			t.expect(zone.index > 1).toBe(true)
			local prev = Biomes.list[zone.index - 1]
			local seal = (m :: Instance):FindFirstChild("Seal") :: BasePart
			t.expect(seal.Position.Z < Biomes.exitZ(prev) and seal.Position.Z > Biomes.entryZ(zone)).toBe(true)
			t.expect(math.abs(Biomes.exitZ(prev) - Biomes.entryZ(zone)) - Biomes.BORDER < 0.01).toBe(true)
		end
	end)

	-- SRV-01-AC2 (spec rev 112, 16 players): the six rev 112 pens are complete pens like the ten
	-- rev 7 ones, every pen has its own awning colour, and the south promenade joins both column
	-- walks and the main walk (one network) under the south row's fronts and spawns.
	t.test("SRV-01-AC2 the 16-pen hub: south pens complete, own colours, the promenade joins the walks", function()
		local hub = root:FindFirstChild("Hub") :: Instance
		local bases = hub:FindFirstChild("Bases") :: Instance
		local colours = {}
		for i = 1, HubLayout.BASE_COUNT do
			local found = bases:FindFirstChild(`Base{i}`)
			t.expect(`Base{i} {found ~= nil}`).toBe(`Base{i} true`)
			local m = found :: Instance
			t.expect(m:GetAttribute("Architectural")).toBe("base")
			local slots = 0
			for _, p in (m:FindFirstChild("Pedestals") :: Instance):GetChildren() do
				if p:GetAttribute("Slot") ~= nil then
					slots += 1
				end
			end
			t.expect(`Base{i} slots {slots}`).toBe(`Base{i} slots 14`)
			for _, name in { "Collector", "Sign", "Awning", "Flag", "Kerb" } do
				t.expect(`Base{i}.{name} {m:FindFirstChild(name) ~= nil}`).toBe(`Base{i}.{name} true`)
			end
			local hexColour = ((m:FindFirstChild("Flag") :: BasePart).Color):ToHex()
			t.expect(`Base{i} colour taken {colours[hexColour] ~= nil}`).toBe(`Base{i} colour taken false`)
			colours[hexColour] = i
		end
		local ground = hub:FindFirstChild("Ground") :: Instance
		local function rect(name: string): (BasePart, number, number, number, number)
			local found = ground:FindFirstChild(name)
			t.expect(`{name} {found ~= nil and found:GetAttribute("Walkway") ~= nil}`).toBe(`{name} true`)
			local p = found :: BasePart
			local c, s = p.Position, p.Size
			return p, c.X - s.X / 2, c.X + s.X / 2, c.Z - s.Z / 2, c.Z + s.Z / 2
		end
		local prom, px0, px1, pz0, pz1 = rect("SouthWalk")
		for _, name in { "MainWalk", "Walk-1", "Walk1" } do
			local w, x0, x1, z0, z1 = rect(name)
			-- owner 2026-12-09 (no seams): the walks meet the promenade edge to edge at its top, along at
			-- least 8 studs, and never lie over or under it
			local ox, oz = math.min(x1, px1) - math.max(x0, px0), math.min(z1, pz1) - math.max(z0, pz0)
			local joins = (math.abs(ox) < 0.01 and oz > 8) or (math.abs(oz) < 0.01 and ox > 8)
			t.expect(`{name} joins the promenade {joins}`).toBe(`{name} joins the promenade true`)
			t.expect(math.abs(w.Position.Y - prom.Position.Y) < 0.001).toBe(true)
		end
		-- rev 142: the south row (12-15) opens onto the promenade, the columns' sixth pens (11, 16) onto
		-- their column walk
		for i = 11, HubLayout.BASE_COUNT do
			local s = HubLayout.base(i).spawn.Position
			local walk = if i == 11 then "Walk-1" elseif i == 16 then "Walk1" else "SouthWalk"
			local _, x0, x1, z0, z1 = rect(walk)
			local on = s.X > x0 and s.X < x1 and s.Z > z0 and s.Z < z1
			t.expect(`Base{i} spawn on {walk} {on}`).toBe(`Base{i} spawn on {walk} true`)
		end
		-- the main walk no longer runs between the south pens
		local _, _, _, _, mz1 = rect("MainWalk")
		t.expect(mz1 <= pz1).toBe(true)
		-- path lamps stand on the promenade's north edge (at least 3 of the 4 planned spots fit)
		local furniture = (hub:FindFirstChild("Dressing") :: Instance):FindFirstChild("Furniture")
		local pieces: { Instance } = if furniture then furniture:GetChildren() else {}
		local lamps = 0
		for _, m in pieces do
			if m:IsA("Model") and m:GetAttribute("Architectural") == "path lamps" then
				local p = m:GetPivot().Position
				if p.Z < pz0 and p.Z > pz0 - 6 and math.abs(p.X) < 104 then
					lamps += 1
				end
			end
		end
		t.expect(`promenade lamps {lamps >= 3}`).toBe("promenade lamps true")
	end)

	-- Spec rev 142 (owner 2026-12-08: "the side pen slightly overlaps the free space of the central one"):
	-- tests/HubPens.spec keeps HubLayout's pen plates and aprons apart; here every built pen must lie
	-- inside its plate, and every pen covers the same ground (one footprint, turned to face its walk).
	t.test("rev 142: every built pen lies inside its HubLayout plate, all pens one footprint", function()
		local bases = ((root:FindFirstChild("Hub") :: Instance):FindFirstChild("Bases") :: Instance):GetChildren()
		local EPS = 0.05
		local bad: { string } = {}
		local first: { lo: Vector2, hi: Vector2 }? = nil
		local pens = 0
		for _, base in bases do
			local index = base:GetAttribute("BaseIndex")
			if base:IsA("Model") and type(index) == "number" then
				pens += 1
				local cf = HubLayout.base(index).cframe
				local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
				for _, d in base:GetDescendants() do
					if d:IsA("BasePart") then
						local h = d.Size / 2
						for _, x in { -1, 1 } do
							for _, y in { -1, 1 } do
								for _, z in { -1, 1 } do
									local c = cf:PointToObjectSpace(d.CFrame * Vector3.new(x * h.X, y * h.Y, z * h.Z))
									lo, hi = lo:Min(Vector2.new(c.X, c.Z)), hi:Max(Vector2.new(c.X, c.Z))
								end
							end
						end
					end
				end
				local half = HubLayout.PLATE_HALF_X
				if
					lo.X < -half - EPS
					or hi.X > half + EPS
					or lo.Y < HubLayout.PLATE_FRONT - EPS
					or hi.Y > HubLayout.PLATE_BACK + EPS
				then
					table.insert(bad, `{base.Name} outside its plate: x {lo.X}..{hi.X}, z {lo.Y}..{hi.Y}`)
				end
				if first == nil then
					first = { lo = lo, hi = hi }
				else
					local f = first :: { lo: Vector2, hi: Vector2 }
					if (lo - f.lo).Magnitude > EPS or (hi - f.hi).Magnitude > EPS then
						table.insert(bad, `{base.Name} footprint differs: x {lo.X}..{hi.X}, z {lo.Y}..{hi.Y}`)
					end
				end
			end
		end
		t.expect(pens).toBe(HubLayout.BASE_COUNT)
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	-- CORE-06-AC1: the lobby holds 10 bases, the trade pavilion, the Core Ice crater and the open
	-- gate whose passage meets zone 1's entry (no barrier before zone 1)
	t.test("the lobby has its bases, crater and an open gate to zone 1 (no trade building, rev 11)", function()
		local hub = root:FindFirstChild("Hub") :: Model
		local bases = hub:FindFirstChild("Bases") :: Folder
		local n = 0
		for _, m in bases:GetChildren() do
			if m:IsA("Model") then
				n += 1
				t.expect(m:GetAttribute("BaseIndex") ~= nil).toBe(true)
			end
		end
		t.expect(n).toBe(16) -- spec rev 112 (was 10)
		-- spec rev 19 (owner 2026-12-04: "DO NOT PUT ICE IN FRONT OF THE BASE"): no starter spots at
		-- any pen
		for _, d in bases:GetDescendants() do
			if d.Name == "Starters" then
				error(`starter spots left at a pen: {d:GetFullName()}`)
			end
		end
		-- spec rev 11: no trade building, trades start face to face
		t.expect(hub:FindFirstChild("TradePavilion")).toBe(nil)
		t.expect(hub:FindFirstChild("CoreCrater") ~= nil).toBe(true)
		local gateInst = hub:FindFirstChild("ZoneGate")
		t.expect(gateInst ~= nil).toBe(true)
		local gate = gateInst :: Model
		local first = Biomes.list[1]
		-- the lobby's north edge and zone 1's entry are one border apart, and nothing seals it
		t.expect(math.abs(Biomes.LOBBY_EDGE_Z - Biomes.entryZ(first)) - Biomes.BORDER < 0.01).toBe(true)
		-- the gate (arch, floor, bridge) spans the whole border: from inside the lobby to zone 1's entry
		local gcf, gsize = gate:GetBoundingBox()
		t.expect(gcf.Position.Z + gsize.Z / 2 > Biomes.LOBBY_EDGE_Z).toBe(true)
		t.expect(math.abs((gcf.Position.Z - gsize.Z / 2) - Biomes.entryZ(first)) < 1).toBe(true)
		for _, d in root:GetDescendants() do
			if d:HasTag("FrostBarrier") then
				t.expect(d:GetAttribute("Zone") ~= first.id).toBe(true)
			end
		end
	end)

	t.test("Warm Front has icicles to drip from: under every pen awning and in every zone", function()
		local hub = root:FindFirstChild("Hub") :: Model
		for _, base in (hub:FindFirstChild("Bases") :: Folder):GetChildren() do
			if base:IsA("Model") then
				local n = 0
				for _, d in base:GetDescendants() do
					if d:HasTag("Icicle") then
						n += 1
						t.expect(d:IsA("BasePart") and d.Transparency < 0.5).toBe(true)
					end
				end
				t.expect(n >= 3).toBe(true)
			end
		end
		local biomes = root:FindFirstChild("Biomes") :: Folder
		for _, b in Biomes.list do
			local area = biomes:FindFirstChild(`Biome_{b.id}`)
			t.expect(area ~= nil).toBe(true)
			local n = 0
			for _, d in (area :: Instance):GetDescendants() do
				if d:HasTag("Icicle") then
					n += 1
				end
			end
			t.expect(n >= 10).toBe(true)
		end
	end)

	-- Spec rev 130 (owner 2026-12-06: exhibit pets at their real relative size): a pet on show may be as
	-- big as its slot's room (ExhibitLogic.slotRoom), so every room, bob included, is clear of every part
	-- of every built pen: the steps, the pedestals, the back wall, the fences, the awning and its icicles
	-- (rooms against each other and the tags: tests/ExhibitSize.spec).
	t.test(
		"EXH rev 130: every pet's room on the pen is clear of the built pen (awning, icicles, steps, walls)",
		function()
			local hub = root:FindFirstChild("Hub") :: Instance
			local bases = (hub:FindFirstChild("Bases") :: Instance):GetChildren()
			local EPS = 0.02
			local bad: { string } = {}
			local checked = 0
			for _, base in bases do
				local index = base:GetAttribute("BaseIndex")
				if base:IsA("Model") and type(index) == "number" then
					local cf = HubLayout.base(index).cframe
					-- every part of this pen as a box in the pen's frame (corners: rotated parts are covered)
					local boxes: { { name: string, lo: Vector3, hi: Vector3 } } = {}
					for _, d in base:GetDescendants() do
						if d:IsA("BasePart") then
							local h = d.Size / 2
							local lo = Vector3.new(math.huge, math.huge, math.huge)
							local hi = -lo
							for _, x in { -1, 1 } do
								for _, y in { -1, 1 } do
									for _, z in { -1, 1 } do
										local c =
											cf:PointToObjectSpace(d.CFrame * Vector3.new(x * h.X, y * h.Y, z * h.Z))
										lo, hi = lo:Min(c), hi:Max(c)
									end
								end
							end
							table.insert(boxes, { name = d.Name, lo = lo, hi = hi })
						end
					end
					for slot, o in HubLayout.PEDESTAL_OFFSETS do
						local r = ExhibitLogic.slotRoom(slot)
						local rlo = Vector3.new(o.X - r.halfWidth, o.Y, o.Z - r.halfLength)
						local rhi =
							Vector3.new(o.X + r.halfWidth, o.Y + r.height + ExhibitLogic.HEADROOM, o.Z + r.halfLength)
						for _, b in boxes do
							checked += 1
							if
								b.lo.X < rhi.X - EPS
								and b.hi.X > rlo.X + EPS
								and b.lo.Y < rhi.Y - EPS
								and b.hi.Y > rlo.Y + EPS
								and b.lo.Z < rhi.Z - EPS
								and b.hi.Z > rlo.Z + EPS
							then
								table.insert(bad, `{base.Name} slot {slot}: {b.name}`)
							end
						end
					end
				end
				if #bad > 20 then
					break
				end
			end
			t.expect(table.concat(bad, "; ")).toBe("")
			t.expect(checked > 0).toBe(true)
		end
	)

	-- Spec rev 20 (owner 2026-12-04: "they must not have fixed places", "remove the frozen pets in
	-- front of my base"): no spawn markers and no starter spots; each zone's IceField carries its path
	-- and landmark, the class bands still rise with depth (§3), and every zone has room for more
	-- than a full zone of blocks at their largest size under the position rules.
	t.test("ice field: one per zone, no fixed places, bands rise with depth, room for a full zone", function()
		for _, d in root:GetDescendants() do
			if d:HasTag("IceSpawn") or d.Name == "IceSpawns" or d.Name == "Starters" then
				error(`fixed block place left in the world: {d:GetFullName()}`)
			end
		end
		local last = 0
		for _, class in CLASS_ORDER do
			local band = IceSpawnLogic.band(class)
			if band.t0 ~= IceSpawnLogic.DEPTH_T0 or band.t1 ~= IceSpawnLogic.DEPTH_T1 then
				error(`{class} range ({band.t0}-{band.t1}) is not the whole zone depth`)
			end
			if band.bias <= last then
				error(`{class} depth bias {band.bias} does not lean deeper than the previous class`)
			end
			last = band.bias
		end
		local biomes = root:FindFirstChild("Biomes") :: Instance
		for _, b in Biomes.list do
			local area = biomes:FindFirstChild(`Biome_{b.id}`) :: Instance
			local folder = area:FindFirstChild("IceField")
			if not folder or not folder:HasTag("IceField") then
				error(`{b.id}: no tagged IceField`)
			end
			local field = IceSpawnLogic.fromAttributes((folder :: Instance):GetAttributes())
			if not field then
				error(`{b.id}: IceField attributes incomplete`)
			end
			t.expect(field.biome).toBe(b.id)
			t.expect(#field.path >= 2).toBe(true)
			t.expect(field.landmarkRadius > 0).toBe(true)
			local placed = {}
			local rng = Random.new(b.index)
			for _, class in { "core", "titan", "large", "medium", "small" } do
				local size = IceLogic.blockSize(b.id, IceClasses.get(class).size[2])
				local radius = IceSpawnLogic.footprint(size)
				local want, got = FULL_ZONE[class], 0
				for _ = 1, want * 300 do
					if got >= want then
						break
					end
					local p = IceSpawnLogic.candidate(field, class, rng)
					if IceSpawnLogic.reject(field, class, p, radius, placed, {}) == nil then
						table.insert(placed, { pos = p, gap = IceSpawnLogic.band(class).gap })
						got += 1
					end
				end
				if got < want then
					error(`{b.id}: only {got}/{want} {class} blocks fit the position rules`)
				end
			end
		end
	end)

	t.test("Hub crater and Birch lake share the polished finish with decorative white rims and glint pairs", function()
		local crater = (root:FindFirstChild("Hub") :: Instance):FindFirstChild("CoreCrater") :: Instance
		local birch = (root:FindFirstChild("Biomes") :: Instance):FindFirstChild("Biome_birch") :: Instance
		local lake = (birch:FindFirstChild("Landmark") :: Instance):FindFirstChild("Lake") :: Instance
		for _, choice in
			{
				{ parent = crater, prefix = "Floor", name = "IceFrost" },
				{ parent = lake, prefix = "Ice", name = "Frost" },
			}
		do
			local parent, prefix = choice.parent, choice.prefix
			local highlights = parent:FindFirstChild(choice.name) :: Model
			local slabs, glints, rim = 0, 0, 0
			for _, part in parent:GetChildren() do
				if part:IsA("BasePart") and string.sub(part.Name, 1, #prefix) == prefix then
					t.expect(part.Material).toBe(LakeIce.MATERIAL)
					t.expect(part.MaterialVariant).toBe("")
					t.expect(part.Color).toBe(LakeIce.COLOR)
					t.expect(math.abs(part.Reflectance - 0.3) < 1e-6).toBe(true)
					slabs += 1
				end
			end
			for _, part in highlights:GetChildren() do
				if part:IsA("BasePart") then
					t.expect(not part.CanCollide and not part.CanQuery and not part.CanTouch).toBe(true)
					t.expect(part.MaterialVariant).toBe("")
					if string.sub(part.Name, 1, 5) == "Glint" then
						t.expect(part.Color).toBe(LakeIce.GLINT)
						glints += 1
					else
						t.expect(part.Color).toBe(LakeIce.FROST)
						rim += 1
					end
				end
			end
			t.expect(slabs > 0 and glints >= 2 and glints % 2 == 0 and rim > 0).toBe(true)
		end
		t.expect(SlickLogic.hasSheets("hub")).toBe(false)
		t.expect(SlickLogic.hasSheets("birch")).toBe(false)
	end)

	-- ZON-08-AC1 (R32): Polar's two slick lakes are built from its IceField (the layout the server and
	-- clients use), 84-124 studs across, inside the field, linted as decor (the lint test above covers
	-- the `Slick` folder); decor keeps off them; the Ice placement validator never puts a block on one
	t.test("ZON-08-AC1 two large Polar lakes keep off decor and block spawns", function()
		local biomes = root:FindFirstChild("Biomes") :: Instance
		for _, b in Biomes.list do
			local area = biomes:FindFirstChild(`Biome_{b.id}`) :: Instance
			local folder = area:FindFirstChild(SlickLogic.FOLDER)
			local field = IceSpawnLogic.fromAttributes((area:FindFirstChild("IceField") :: Instance):GetAttributes())
			if not SlickLogic.hasSheets(b.id) then
				t.expect(folder == nil).toBe(true)
				continue
			end
			t.expect(folder ~= nil and field ~= nil).toBe(true)
			local ground = area:FindFirstChild("Ground") :: Instance
			local patches = ground:FindFirstChild("Patches") :: Instance
			local secondary = 0
			for _, part in patches:GetChildren() do
				if part:IsA("BasePart") and string.sub(part.Name, 1, 5) == "Patch" then
					t.expect(part.Material).toBe(Enum.Material.Snow)
					t.expect(part.MaterialVariant).toBe("TP_Snow")
					secondary += 1
				end
			end
			t.expect(secondary > 0).toBe(true)
			local sheets = SlickLogic.forZone(field)
			local models = (folder :: Instance):GetChildren()
			t.expect(#models).toBe(#sheets)
			t.expect(#sheets).toBe(2)
			for i, sheet in sheets do
				t.expect(sheet.across >= SlickLogic.MIN_ACROSS and sheet.across <= SlickLogic.MAX_ACROSS).toBe(true)
				local found = (folder :: Instance):FindFirstChild(`SlickIce{i}`)
				t.expect(found ~= nil and found:IsA("Model")).toBe(true)
				local m = found :: Model
				t.expect(m:GetAttribute("PropKind")).toBe("SlickIce")
				-- the map-wide pass (2026-12-09): the sheet is SlickLogic.parts' stepped rows, one part each
				local rows = 0
				for _, part in m:GetChildren() do
					if part:IsA("BasePart") then
						rows += 1
						-- every row on the ground, inside the zone's field, collidable (players walk on it), a
						-- block, within a row's depth of the slick lobes it holds
						local p = part.Position
						t.expect(math.abs(p.X - field.origin.X) <= field.halfX).toBe(true)
						t.expect(math.abs(p.Z - field.origin.Z) <= field.halfZ).toBe(true)
						t.expect(part.CanCollide and part.Anchored).toBe(true)
						t.expect(part.Material).toBe(LakeIce.MATERIAL)
						t.expect(part.Color).toBe(LakeIce.COLOR)
						t.expect(math.abs(part.Reflectance - 0.3) < 1e-6).toBe(true)
						t.expect(part:IsA("Part") and (part :: Part).Shape == Enum.PartType.Block).toBe(true)
						t.expect(SlickLogic.on(sheets, p.X, p.Z, SlickLogic.ROW)).toBe(true)
					end
				end
				t.expect(rows).toBe(#SlickLogic.parts(sheet))
			end
			-- Studio round 5: the engine turned each sheet's pivot like its lobes (90 degrees about Z) and
			-- the lint read the turned box as "sunk 13.9-20.0 studs". With that pivot the sheets are
			-- grounded; pushed 2 studs down every one fails as sunk.
			local function groundFails(): { [string]: string }
				local mine = {}
				for _, e in PlacementLint.collect(area) do
					if e.kind == "SlickIce" then
						table.insert(mine, e)
					end
				end
				t.expect(#mine).toBe(#sheets)
				local out = {}
				for _, f in PlacementLint.analyze(mine).fails do
					if f.check == "ground" then
						out[f.members[1]] = f.detail
					end
				end
				return out
			end
			for _, m in (folder :: Instance):GetChildren() do
				(m :: Model).WorldPivot = (m:FindFirstChild("Sheet1") :: BasePart).CFrame
			end
			t.expect(next(groundFails())).toBe(nil)
			for _, m in (folder :: Instance):GetChildren() do
				(m :: Model):PivotTo((m :: Model):GetPivot() - Vector3.new(0, 2, 0))
			end
			local sunk = groundFails()
			for _, m in (folder :: Instance):GetChildren() do
				(m :: Model):PivotTo((m :: Model):GetPivot() + Vector3.new(0, 2, 0))
				t.expect(string.find(sunk[m.Name] or "", "sunk", 1, true) ~= nil).toBe(true)
			end
			-- Every part of the dressing, including the corners of leaning trunks and wide canopies,
			-- keeps clear of the visible lake.
			local dressing = area:FindFirstChild("Dressing")
			if dressing then
				for _, part in dressing:GetDescendants() do
					if part:IsA("BasePart") and SlickLogic.overlaps(sheets, Bounds.aabb(part)) then
						error(`{b.id}: decor {part:GetFullName()} intersects a slick lake`)
					end
				end
			end
			-- the placement validator (IceSpawnLogic.reject with the field's sheets, as Systems/Ice sets
			-- it): a full zone of blocks, none touching a sheet, and a spot on a sheet refused as "slick"
			field.onSheet = function(p: Vector3, radius: number): boolean
				return SlickLogic.blocks(sheets, p, radius)
			end
			local centre = sheets[1].lobes[1]
			t.expect(IceSpawnLogic.reject(field, "small", Vector3.new(centre.x, 0, centre.z), 2, {}, {})).toBe("slick")
			local placed = {}
			local rng = Random.new(b.index + 100)
			for _, class in { "core", "titan", "large", "medium", "small" } do
				local size = IceLogic.blockSize(b.id, IceClasses.get(class).size[2])
				local radius = IceSpawnLogic.footprint(size)
				local want, got = FULL_ZONE[class], 0
				for _ = 1, want * 300 do
					if got >= want then
						break
					end
					local p = IceSpawnLogic.candidate(field, class, rng)
					if IceSpawnLogic.reject(field, class, p, radius, placed, {}) == nil then
						t.expect(SlickLogic.blocks(sheets, p, radius)).toBe(false)
						table.insert(placed, { pos = p, gap = IceSpawnLogic.band(class).gap })
						got += 1
					end
				end
				if got < want then
					error(`{b.id}: only {got}/{want} {class} blocks fit beside the slick sheets`)
				end
			end
		end
	end)

	-- CORE-06-AC2: decor and landmark pieces in the live world neither float nor sink (raycasts need
	-- the world in Workspace, so this runs in a playtest; Edit-mode runs skip it)
	t.test("decor is grounded: SpatialAudit floating = 0, sunk = 0 in every area", function()
		local live = Workspace:FindFirstChild("World")
		if not live then
			return
		end
		local SpatialAudit = require(ServerStorage.WorldBuilders.SpatialAudit) :: any
		local areas: { Instance } = { live:FindFirstChild("Hub") :: Instance }
		for _, b in (live:FindFirstChild("Biomes") :: Instance):GetChildren() do
			table.insert(areas, b)
		end
		local bad = {}
		for _, area in areas do
			local ground = {}
			for _, g in { "Ground", "Path" } do
				local f = area:FindFirstChild(g)
				if f then
					table.insert(ground, f)
				end
			end
			for _, sub in { "Dressing", "Landmark" } do
				local r = area:FindFirstChild(sub)
				if r then
					local report: string = SpatialAudit.report(r, { ground = ground })
					local floating = tonumber(string.match(report, "%[floating%] (%d+)")) or -1
					local sunk = tonumber(string.match(report, "%[sunk%] (%d+)")) or -1
					if floating ~= 0 or sunk ~= 0 then
						table.insert(bad, `{area.Name}/{sub}: floating {floating}, sunk {sunk}`)
					end
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- Owner playtest 2026-12-04 ("why can I get through here?"): a backdrop hill reached through a
	-- zone wall as a non-colliding slab, and decor next to the walls let a player climb onto a wall top
	-- and walk out of the zone past its barrier. Bounds closes every area.
	t.test("boundary walls are invisible blockers round the lobby and every zone", function()
		local containers: { Instance } = { root:FindFirstChild("Hub") :: Instance }
		for _, b in Biomes.list do
			table.insert(
				containers,
				(root:FindFirstChild("Biomes") :: Instance):FindFirstChild(`Biome_{b.id}`) :: Instance
			)
		end
		for _, c in containers do
			local f = c:FindFirstChild("Boundary")
			if not f then
				error(`{c.Name}: no Boundary folder`)
			end
			local n = 0
			for _, p in (f :: Instance):GetChildren() do
				if p:IsA("BasePart") then
					n += 1
					t.expect(p.Transparency).toBe(1)
					t.expect(p.CanCollide).toBe(true)
					t.expect(p.CanTouch).toBe(false)
					t.expect(p.CastShadow).toBe(false)
					t.expect(p.Anchored).toBe(true)
					t.expect(p:GetAttribute("Architectural")).toBe(Bounds.REASON)
					t.expect(p.Position.Y + p.Size.Y / 2 >= Bounds.TOP - 1e-3).toBe(true)
				end
			end
			-- two long sides, two ends (an end with a gate is three pieces)
			t.expect(n >= 4).toBe(true)
		end
	end)

	t.test("every area is closed: a wall rises 40+ studs over the highest top near each wall face", function()
		local all = collidable(root)
		local solid: { Box } = {}
		for _, b in all do
			if not b.boundary then
				table.insert(solid, b)
			end
		end
		local bad: { string } = {}
		-- SCAR-04 (rev 147): the Scar's boundary opens its far wall's Heartwood gate, but the visible far wall
		-- (world/Biome) and its foot ledges stay until SCAR-05 cuts the opening and builds the gate's arch
		-- (a part `Sign` in World.Heartwood.Gate). Until then that opening only has to be closed above the
		-- lid (below it the root seal collides and R13 guards the passage); after, it must be open as well.
		local hwModel = root:FindFirstChild("Heartwood")
		local hwGate = if hwModel then hwModel:FindFirstChild("Gate") else nil
		local heartwoodPending = hwGate == nil or hwGate:FindFirstChild("Sign") == nil
		for _, a in Bounds.areas() do
			local r = a.inner
			local sides = {
				{ name = "north", alongX = true, at = r.minZ, inward = 1, gate = a.gates.north },
				{ name = "south", alongX = true, at = r.maxZ, inward = -1, gate = a.gates.south },
				{ name = "west", alongX = false, at = r.minX, inward = 1, gate = false },
				{ name = "east", alongX = false, at = r.maxX, inward = -1, gate = false },
			}
			for _, s in sides do
				local from = if s.alongX then r.minX else r.minZ
				local to = if s.alongX then r.maxX else r.maxZ
				local function across(b: Box): (number, number)
					return if s.alongX then b.lo.Z else b.lo.X, if s.alongX then b.hi.Z else b.hi.X
				end
				local function along(b: Box): (number, number)
					return if s.alongX then b.lo.X else b.lo.Z, if s.alongX then b.hi.X else b.hi.Z
				end
				-- the highest top within NEAR_EDGE inside this wall face
				local band0 = math.min(s.at, s.at + s.inward * NEAR_EDGE)
				local band1 = math.max(s.at, s.at + s.inward * NEAR_EDGE)
				local highest = 0
				for _, b in solid do
					local c0, c1 = across(b)
					local l0, l1 = along(b)
					if c1 > band0 and c0 < band1 and l1 > from and l0 < to then
						highest = math.max(highest, b.hi.Y)
					end
				end
				local need = highest + CLEAR_ABOVE
				-- sample a line 0.25 inside the wall face, every 1.5 studs
				local line = s.at + s.inward * 0.25
				local cand: { Box } = {}
				for _, b in all do
					local c0, c1 = across(b)
					if c0 <= line and c1 >= line then
						table.insert(cand, b)
					end
				end
				local gaps = 0
				local first: string? = nil
				local u = from + 0.75
				while u < to do
					local x = if s.alongX then u else line
					local z = if s.alongX then line else u
					local spans = coverAt(cand, x, z)
					local dx = math.abs(x - a.centreX)
					local ok
					if s.gate and dx < Bounds.GATE_HALF then
						-- the gate passage stays open up to GATE_TOP and is closed above it
						local open = dx > Bounds.GATE_HALF - 2 or not blocksAny(spans, 1, Bounds.GATE_TOP - 1)
						local pending = heartwoodPending and a.id == HeartwoodLayout.ZONE and s.name == "north"
						ok = (open or pending) and covers(spans, Bounds.GATE_TOP, need)
					else
						ok = covers(spans, 0.5, need)
					end
					if not ok then
						gaps += 1
						first = first or `({math.floor(x)}, {math.floor(z)})`
					end
					u += 1.5
				end
				if gaps > 0 then
					table.insert(
						bad,
						`{a.id} {s.name}: {gaps} open sample(s) below {math.ceil(need)}, first at {first}`
					)
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	t.test("nothing a player can climb to from the ground is within a jump of a wall top", function()
		local nodes: { Box } = {}
		local tops: { Box } = {}
		local boxes = collidable(root)
		-- a block of a wall's rebuilt face (WallCreep) under another face block is inside the wall: its top
		-- is a joint, not a surface (the face blocks tile the face up to the wall's top)
		local faceTop: { [Instance]: { Box } } = {}
		for _, b in boxes do
			local parent = b.part.Parent
			if parent and parent.Name == "WallCreep" then
				faceTop[parent] = faceTop[parent] or {}
				table.insert(faceTop[parent], b)
			end
		end
		local covered: { [BasePart]: boolean } = {}
		for _, list in faceTop do
			for _, b in list do
				for _, c in list do
					if
						c ~= b
						and math.abs(c.lo.Y - b.hi.Y) < 1e-3
						and c.lo.X < b.hi.X - 1e-3
						and b.lo.X < c.hi.X - 1e-3
					then
						covered[b.part] = true
						break
					end
				end
			end
		end
		for _, b in boxes do
			if not b.boundary and not covered[b.part] then
				if b.wallTop then
					table.insert(tops, b)
				elseif b.hi.Y > 0.6 then
					table.insert(nodes, b)
				end
			end
		end
		local up, across = Bounds.REACH_UP, Bounds.REACH_ACROSS
		-- surfaces reachable from the ground by jumps of at most `up` and gaps of at most `across`
		local hash = hashOf(nodes, across)
		local reached: { [Box]: boolean } = {}
		local queue: { Box } = {}
		for _, b in nodes do
			if b.hi.Y <= up then
				reached[b] = true
				table.insert(queue, b)
			end
		end
		local head = 1
		while head <= #queue do
			local a = queue[head]
			head += 1
			for _, b in near(hash, a) do
				if not reached[b] and b.hi.Y <= a.hi.Y + up and gapXZ(a, b) <= across then
					reached[b] = true
					table.insert(queue, b)
				end
			end
		end
		local topHash = hashOf(tops, across)
		local bad: { string } = {}
		for _, a in queue do
			for _, w in near(topHash, a) do
				if w.hi.Y <= a.hi.Y + up and gapXZ(a, w) <= across then
					table.insert(
						bad,
						string.format(
							"%s (top %.1f) -> %s (top %.1f)",
							a.part:GetFullName(),
							a.hi.Y,
							w.part:GetFullName(),
							w.hi.Y
						)
					)
					break
				end
			end
		end
		if #bad > 0 then
			table.sort(bad)
			error(`{#bad} climbable surface(s) next to a wall top:\n{table.concat(bad, "\n", 1, math.min(#bad, 25))}`)
		end
	end)

	t.test("the backdrop stays outside every wall: no ghost slab inside a walled area", function()
		local rects = Bounds.footprints(0)
		local bad: { string } = {}
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d:FindFirstAncestor("Backdrop") then
				local lo, hi = Bounds.aabb(d)
				if hi.Y > 0 then
					for _, r in rects do
						if lo.X < r.maxX and hi.X > r.minX and lo.Z < r.maxZ and hi.Z > r.minZ then
							table.insert(bad, d:GetFullName())
							break
						end
					end
				end
			end
		end
		if #bad > 0 then
			error(`{#bad} backdrop part(s) inside the walls:\n{table.concat(bad, "\n", 1, math.min(#bad, 25))}`)
		end
	end)

	-- SEC-02-AC1 (spec rev 111 / 119): the secret props ---------------------------------------------------

	-- The area model of an anchor's Area ("hub" or a zone id).
	local function areaRoot(area: string): Instance?
		if area == "hub" then
			return root:FindFirstChild("Hub")
		end
		local biomes = root:FindFirstChild("Biomes")
		return biomes and biomes:FindFirstChild(`Biome_{area}`)
	end
	-- An anchor's area model: the Heartwood for an anchor inside it (owner 2026-12-09: the Hidden Shrine's
	-- bell hangs in its keeper's shrine; the Heartwood is part of the sanctum zone)
	local function anchorRoot(c: Instance): Instance?
		local at = c:GetAttribute("At") :: Vector3
		if
			c:GetAttribute("Area") == HeartwoodLayout.ZONE and HeartwoodLayout.inRect(HeartwoodLayout.RECT, at.X, at.Z)
		then
			return root:FindFirstChild("Heartwood")
		end
		return areaRoot(c:GetAttribute("Area") :: string)
	end

	-- The prop model of an anchor: the decor model of its Kind in its area nearest to its point.
	local function propOf(c: Instance): Model?
		local area = anchorRoot(c)
		local at = c:GetAttribute("At") :: Vector3
		local best, bestD = nil, math.huge
		if not area then
			return nil
		end
		for _, d in area:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") == c:GetAttribute("Kind") then
				local d2 = (d:GetPivot().Position - at).Magnitude
				if d2 < bestD then
					best, bestD = d, d2
				end
			end
		end
		return if bestD <= 20 then best else nil
	end

	local function partCount(m: Instance): number
		local n = 0
		for _, d in m:GetDescendants() do
			n += if d:IsA("BasePart") then 1 else 0
		end
		return n
	end

	t.test(
		"SEC-02-AC1 a secret prop per hosted catalogue step (17), in their areas, multi-part, at most 30 parts",
		function()
			local folder = root:FindFirstChild(SecretProps.FOLDER)
			if not SecretProps.ENABLED then
				t.expect(folder == nil).toBe(true)
				return
			end
			t.expect(folder ~= nil).toBe(true)
			local want: { [string]: any } = {}
			local n, unhosted = 0, 0
			for _, s in SecretCatalogue.list do
				local steps = SecretCatalogue.places[s.id]
				for k, step in steps do
					n += 1
					-- owner 2026-12-09: a secret whose prop moves to another branch's area (Secrets.UNHOSTED)
					if SecretProps.UNHOSTED[s.id] then
						unhosted += 1
					else
						want[SecretLogic.anchorName(s.id, if s.steps then k else nil)] = step
					end
				end
			end
			t.expect(n).toBe(19)
			t.expect(#(folder :: Instance):GetChildren()).toBe(n - unhosted)
			local kinds: { [string]: number } = {}
			for _, c in (folder :: Instance):GetChildren() do
				local step = want[c.Name]
				t.expect(`{c.Name}:{step ~= nil}`).toBe(`{c.Name}:true`)
				t.expect(`{c.Name}:{c:GetAttribute("Area")}`).toBe(`{c.Name}:{step.zone or "hub"}`)
				t.expect(`{c.Name}:{c:GetAttribute("Prompt") == true}`).toBe(`{c.Name}:{step.trigger.kind == "prompt"}`)
				t.expect(typeof(c:GetAttribute("At"))).toBe("Vector3")
				local prop = propOf(c)
				t.expect(`{c.Name}:{prop ~= nil}`).toBe(`{c.Name}:true`)
				local parts = partCount(prop :: Model)
				-- (the keeper's shrine is a finished ruin hosting the bell: Heartwood.SHRINE_PARTS)
				local cap = if c.Name == Heartwood.SHRINE_SECRET then Heartwood.SHRINE_PARTS else SecretProps.MAX_PARTS
				t.expect(`{c.Name}:{parts >= 3 and parts <= cap}`).toBe(`{c.Name}:true`)
				local kind = c:GetAttribute("Kind") :: string
				kinds[kind] = (kinds[kind] or 0) + 1
			end
			-- each prop exists once: a kind is shared only by the chain's own steps
			for kind, count in kinds do
				local expected = if kind == "StoneLantern" then 4 elseif kind == "StarStone" then 3 else 1
				t.expect(`{kind}:{count}`).toBe(`{kind}:{expected}`)
				local inWorld = 0
				for _, d in root:GetDescendants() do
					if d:IsA("Model") and d:GetAttribute("PropKind") == kind then
						inWorld += 1
					end
				end
				t.expect(`{kind} in the world:{inWorld}`).toBe(`{kind} in the world:{expected}`)
			end
			for _, area in { "hub", "birch", "amber", "coral", "pine", "forge", "grotto", "polar", "sanctum" } do
				t.expect(`{area} missing:{(folder :: Instance):GetAttribute(`Missing_{area}`)}`)
					.toBe(`{area} missing:0`)
			end
		end
	)

	t.test("SEC-02-AC1 each secret prop stands in a clump: other decor or a landmark within 18 studs", function()
		if not SecretProps.ENABLED then
			t.skip("location secrets disabled")
		end
		for _, c in (root:FindFirstChild(SecretProps.FOLDER) :: Instance):GetChildren() do
			local prop = propOf(c) :: Model
			local area = anchorRoot(c) :: Instance
			local plo, phi =
				Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
			for _, d in prop:GetDescendants() do
				if d:IsA("BasePart") then
					local lo, hi = Bounds.aabb(d)
					plo, phi = plo:Min(lo), phi:Max(hi)
				end
			end
			local inClump = false
			for _, d in area:GetDescendants() do
				if d:IsA("BasePart") and not d:IsDescendantOf(prop) and d.Transparency < 0.95 then
					local top = d:FindFirstAncestorWhichIsA("Model")
					local inDecor = top ~= nil and top ~= area and top:GetAttribute("PropKind") ~= nil
						or d:FindFirstAncestor("Landmark") ~= nil
					if inDecor then
						local lo, hi = Bounds.aabb(d)
						local dx = math.max(lo.X - phi.X, plo.X - hi.X, 0)
						local dz = math.max(lo.Z - phi.Z, plo.Z - hi.Z, 0)
						if math.sqrt(dx * dx + dz * dz) <= SecretProps.NEAR then
							inClump = true
							break
						end
					end
				end
			end
			t.expect(`{c.Name}:{inClump}`).toBe(`{c.Name}:true`)
		end
	end)

	t.test("SEC-02-AC1 prompts: one per prompt prop, its one verb, no object text, 8 studs, line of sight", function()
		if not SecretProps.ENABLED then
			t.expect(root:FindFirstChildWhichIsA("ProximityPrompt", true) == nil).toBe(true)
			return
		end
		local anchors = root:FindFirstChild(SecretProps.FOLDER) :: Instance
		local prompts: { ProximityPrompt } = {}
		for _, d in root:GetDescendants() do
			if d:IsA("ProximityPrompt") and not d:IsDescendantOf(anchors) then
				table.insert(prompts, d)
			end
		end
		local wanted = 0
		for _, c in anchors:GetChildren() do
			if c:GetAttribute("Prompt") == true then
				wanted += 1
				local id, k = string.match(c.Name, "^([^#]+)#?(%d*)$")
				local step = SecretCatalogue.places[id :: string][if k and k ~= "" then tonumber(k) :: number else 1]
				local prop = propOf(c) :: Model
				local mine: { ProximityPrompt } = {}
				for _, d in prop:GetDescendants() do
					if d:IsA("ProximityPrompt") then
						table.insert(mine, d)
					end
				end
				t.expect(`{c.Name}:{#mine}`).toBe(`{c.Name}:1`)
				local pr = mine[1]
				t.expect(`{c.Name}:{pr.ActionText}`).toBe(`{c.Name}:{step.trigger.verb}`)
				t.expect(`{c.Name}:{pr.HoldDuration}`).toBe(`{c.Name}:{step.trigger.hold or 0}`)
				t.expect(`{c.Name}:'{pr.ObjectText}'`).toBe(`{c.Name}:''`)
				t.expect(pr.MaxActivationDistance).toBe(8)
				t.expect(pr.RequiresLineOfSight).toBe(true)
				local holder = pr.Parent :: BasePart
				local d = (holder.Position - (c:GetAttribute("At") :: Vector3)).Magnitude
				t.expect(`{c.Name}:{d <= 0.75}`).toBe(`{c.Name}:true`)
			end
		end
		-- 8 prompt steps in the catalogue (the well, the bell, the toad, the shrine and 4 lanterns); owner
		-- 2026-12-09: a step in Secrets.UNHOSTED (the shrine, moving to the Heartwood) is built elsewhere
		local hosted = 0
		for id, steps in SecretCatalogue.places do
			for _, step in steps do
				if step.trigger.kind == "prompt" and not SecretProps.UNHOSTED[id] then
					hosted += 1
				end
			end
		end
		t.expect(hosted >= 7).toBe(true)
		t.expect(wanted).toBe(hosted)
		t.expect(#prompts).toBe(hosted)
	end)

	t.test("SEC-02 hideouts are walk-in: 6.9+ studs of headroom over each hideout's spot (rev 119)", function()
		if not SecretProps.ENABLED then
			t.skip("location secrets disabled")
		end
		local anchors = root:FindFirstChild(SecretProps.FOLDER) :: Instance
		-- (owner 2026-12-09: the Forge's lava fall nook and the Birch hollow log are removed, Secrets.UNHOSTED)
		for _, name in { "sec.owlHollow", "sec.echoCave" } do
			local c = anchors:FindFirstChild(name) :: Instance
			local at = c:GetAttribute("At") :: Vector3
			local area = areaRoot(c:GetAttribute("Area") :: string) :: Instance
			local ceiling = math.huge
			for _, d in area:GetDescendants() do
				if d:IsA("BasePart") and d.CanCollide then
					local lo, hi = Bounds.aabb(d)
					if lo.X <= at.X and hi.X >= at.X and lo.Z <= at.Z and hi.Z >= at.Z and lo.Y > at.Y + 1 then
						ceiling = math.min(ceiling, lo.Y)
					end
				end
			end
			t.expect(`{name}:{ceiling - at.Y >= 6.9}`).toBe(`{name}:true`)
			-- and a roof: the spot is inside (a player on top is not "in" it)
			t.expect(`{name} roofed:{ceiling < at.Y + 12}`).toBe(`{name} roofed:true`)
		end
	end)

	t.test("SEC-01/02-AC no secret marker in the world: anchors leave it on install, props carry none", function()
		local anchors = root:FindFirstChild(SecretProps.FOLDER)
		for _, d in root:GetDescendants() do
			if not anchors or (not d:IsDescendantOf(anchors) and d ~= anchors) then
				t.expect(`{d.Name}:{string.find(string.lower(d.Name), "secret") ~= nil}`).toBe(`{d.Name}:false`)
				for key, v in d:GetAttributes() do
					local text = if type(v) == "string" then string.lower(v) else ""
					local bad = string.find(string.lower(key), "secret") ~= nil or string.sub(text, 1, 4) == "sec."
					t.expect(`{d.Name}.{key}:{bad}`).toBe(`{d.Name}.{key}:false`)
				end
			end
		end
		-- install: the anchors go to the store (ServerStorage live; the scratch parent here), the
		-- installed world has none
		local fake = Instance.new("Model")
		fake.Name = "World"
		local f = Instance.new("Folder")
		f.Name = SecretProps.FOLDER
		f.Parent = fake
		local c = Instance.new("Configuration")
		c.Name = "sec.test"
		c.Parent = f
		local scratch = Instance.new("Folder")
		local installed = World.install(fake, "sig-test", { parent = scratch, report = function() end })
		t.expect(installed:FindFirstChild(SecretProps.FOLDER) == nil).toBe(true)
		local stored = scratch:FindFirstChild(SecretProps.FOLDER)
		t.expect(stored ~= nil and stored:FindFirstChild("sec.test") ~= nil).toBe(true)
		if not SecretProps.ENABLED then
			World.install(Instance.new("Model"), "no-secrets", { parent = scratch, report = function() end })
			t.expect(scratch:FindFirstChild(SecretProps.FOLDER) == nil).toBe(true)
		end
		scratch:Destroy()
	end)

	-- R13 rev 141 (out of the world): the built world against Logic/WorldLimits ---------------------------
	-- The presence check returns a character whose root is outside these boxes; nothing a player can
	-- legitimately reach may lie outside them.

	local ROOT = 3 -- a standing character's root above what it stands on

	-- The containers of the lobby and each zone (Hub, Biome_<id>), with their world rect, in chain order.
	local function areaContainers(): { { id: string, node: Instance, rect: any } }
		local out = { { id = "hub", node = root:FindFirstChild("Hub") :: Instance, rect = WorldLimits.hubRect() } }
		for _, b in Biomes.list do
			local node = (root:FindFirstChild("Biomes") :: Instance):FindFirstChild(`Biome_{b.id}`) :: Instance
			table.insert(out, { id = b.id, node = node, rect = WorldLimits.zoneRect(b) })
		end
		return out
	end

	t.test("R13 rev 141 the boundary walls stand on the shared world limits and leave each passage open", function()
		local bad: { string } = {}
		local function close(label: string, got: number, want: number)
			if math.abs(got - want) > 1e-3 then
				table.insert(bad, `{label}: {got}, want {want}`)
			end
		end
		for i, a in Bounds.areas() do
			-- SCAR-05: the Heartwood is the last area (its own rect, WorldLimits.heartwoodRect)
			local want = if i == 1
				then WorldLimits.hubRect()
				elseif a.id == HeartwoodLayout.PART then WorldLimits.heartwoodRect()
				else WorldLimits.zoneRect(Biomes.list[i - 1])
			for _, k in { "minX", "maxX", "minZ", "maxZ" } do
				close(`{a.id} inner.{k}`, (a.inner :: any)[k], want[k])
			end
		end
		for i, c in areaContainers() do
			local f = c.node:FindFirstChild("Boundary") :: Instance
			local function box(name: string): (Vector3, Vector3)
				local p = f:FindFirstChild(name) :: BasePart
				if not p then
					error(`{c.id}: no Boundary.{name}`)
				end
				return Bounds.aabb(p)
			end
			local r = c.rect
			local _, wHi = box("West")
			local eLo = box("East")
			close(`{c.id} West face`, wHi.X, r.minX + Bounds.PROUD)
			close(`{c.id} East face`, eLo.X, r.maxX - Bounds.PROUD)
			-- the entry end (towards the lobby) of zone i opens into passage i, the exit end into i + 1; rev
			-- 147 (SCAR-04): the last zone's exit end opens into the Heartwood's gate passage
			local ends: { { name: string, passage: any?, face: number } } = {
				{
					name = "North",
					passage = if i <= #Biomes.list then WorldLimits.passage(i) else WorldLimits.heartwoodPassage(),
					face = r.minZ + Bounds.PROUD,
				},
				{
					name = "South",
					passage = if i > 1 then WorldLimits.passage(i - 1) else nil,
					face = r.maxZ - Bounds.PROUD,
				},
			}
			for _, e in ends do
				if e.passage then
					local p = e.passage
					local _, gwHi = box(`{e.name}W`)
					local geLo = box(`{e.name}E`)
					local lidLo, lidHi = box(`{e.name}Lid`)
					close(`{c.id} {e.name} gate west edge`, gwHi.X, p.minX)
					close(`{c.id} {e.name} gate east edge`, geLo.X, p.maxX)
					close(`{c.id} {e.name} lid underside`, lidLo.Y, WorldLimits.GATE_TOP)
					close(`{c.id} {e.name} lid face`, if e.name == "North" then lidHi.Z else lidLo.Z, e.face)
				else
					local lo, hi = box(e.name)
					close(`{c.id} {e.name} face`, if e.name == "North" then hi.Z else lo.Z, e.face)
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- SCAR-04 (spec rev 147, R46): the Heartwood behind the Radiant Scar. Its invisible boundary stands on
	-- WorldLimits.heartwoodRect with its one gate on the Scar side, the passage from the Scar into it is
	-- clear of boundary walls below the lid, and the placeholder root seal closes the passage mouth on the
	-- Scar side for everyone (the client makes it passable for an open player). Its visible walls, the
	-- gate art and the cut through the Scar's visible far wall are SCAR-05's.
	t.test(
		"Studio QA V38/V41 (2026-12-09): the crater's side is fixed; Polar's far camera stands in clear air",
		function()
			local scar = root:FindFirstChild(`Biome_{HeartwoodLayout.ZONE}`, true) :: Instance
			t.expect(scar:GetAttribute("LandmarkSide")).toBe(HeartwoodLayout.CRATER_SIDE)
			local column = (scar:FindFirstChild("LightColumn", true) :: Instance):FindFirstChild("Column") :: BasePart
			t.expect(if column.Position.X < HeartwoodLayout.GATE_X then -1 else 1).toBe(HeartwoodLayout.CRATER_SIDE)
			-- the Polar camera is chosen from the built geometry: off every visible part, the crown mostly in
			-- view (V41: the fixed spot stood inside an ice block in Studio's layout)
			local ctx = Heartwood.viewContext(root)
			local found = false
			for _, c in Heartwood.cameras(root) do
				if c.name == "polar_far_end" then
					found = true
					local v = Heartwood.farView(ctx, c.cframe)
					t.expect(`eye gap {v.eyeGap}: {v.eyeGap >= Heartwood.EYE_CLEAR}`).toBe(`eye gap {v.eyeGap}: true`)
					t.expect(`hidden {v.hidden}/{v.samples}: {v.hidden <= v.samples * 0.25}`)
						.toBe(`hidden {v.hidden}/{v.samples}: true`)
				end
			end
			t.expect(found).toBe(true)
		end
	)

	t.test("SCAR-04 the Heartwood's boundary stands on its world limits; the seal closes the passage", function()
		local bad: { string } = {}
		local function close(label: string, got: number, want: number)
			if math.abs(got - want) > 1e-3 then
				table.insert(bad, `{label}: {got}, want {want}`)
			end
		end
		local hw = root:FindFirstChild("Heartwood")
		if not hw then
			error("no Heartwood model in the world")
		end
		t.expect(hw:GetAttribute("Part")).toBe(HeartwoodLayout.PART)
		local f = hw:FindFirstChild("Boundary")
		if not f then
			error("Heartwood: no Boundary folder")
		end
		local n = 0
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") then
				n += 1
				t.expect(p.Transparency).toBe(1)
				t.expect(p.CanCollide).toBe(true)
				t.expect(p.CanTouch).toBe(false)
				t.expect(p:GetAttribute("Architectural")).toBe(Bounds.REASON)
				t.expect(p.Position.Y + p.Size.Y / 2 >= Bounds.TOP - 1e-3).toBe(true)
			end
		end
		t.expect(n).toBe(6) -- two sides, the far end, the gate end in three pieces
		local function box(name: string): (Vector3, Vector3)
			local p = f:FindFirstChild(name)
			if not p or not p:IsA("BasePart") then
				error(`Heartwood: no Boundary.{name}`)
			end
			return Bounds.aabb(p)
		end
		local r = WorldLimits.heartwoodRect()
		local pass = WorldLimits.heartwoodPassage()
		local _, wHi = box("West")
		local eLo = box("East")
		local _, nHi = box("North")
		close("Heartwood West face", wHi.X, r.minX + Bounds.PROUD)
		close("Heartwood East face", eLo.X, r.maxX - Bounds.PROUD)
		close("Heartwood far (North) face", nHi.Z, r.minZ + Bounds.PROUD)
		local _, gwHi = box("SouthW")
		local geLo = box("SouthE")
		local lidLo = box("SouthLid")
		close("Heartwood gate west edge", gwHi.X, pass.minX)
		close("Heartwood gate east edge", geLo.X, pass.maxX)
		close("Heartwood gate lid underside", lidLo.Y, WorldLimits.GATE_TOP)
		close("Heartwood gate lid face", lidLo.Z, r.maxZ - Bounds.PROUD)
		-- the walk from the Scar through the passage into the Heartwood: no boundary wall in the way
		local scarBounds = (
				(root:FindFirstChild("Biomes") :: Instance):FindFirstChild("Biome_sanctum") :: Instance
			):FindFirstChild("Boundary") :: Instance
		local walls: { BasePart } = {}
		for _, folder in { f, scarBounds } do
			for _, p in folder:GetChildren() do
				if p:IsA("BasePart") then
					table.insert(walls, p)
				end
			end
		end
		local scarFace = WorldLimits.zoneRect(Biomes.byId.sanctum).minZ
		for z = scarFace + 6, r.maxZ - 6, -1 do
			for _, x in { pass.minX + 1, 0, pass.maxX - 1 } do
				for _, y in { 1, ROOT, WorldLimits.GATE_TOP - 1 } do
					for _, p in walls do
						local lo, hi = Bounds.aabb(p)
						if x > lo.X and x < hi.X and y > lo.Y and y < hi.Y and z > lo.Z and z < hi.Z then
							table.insert(bad, `boundary {p:GetFullName()} blocks the Heartwood gate at ({x}, {y}, {z})`)
						end
					end
				end
			end
		end
		-- the gate and its placeholder seal (tags checked on the instances: the test world is detached)
		local gate = hw:FindFirstChild("Gate")
		if not gate then
			error("Heartwood: no Gate")
		end
		t.expect(CollectionService:HasTag(gate, HeartwoodLayout.GATE_TAG)).toBe(true)
		t.expect(gate:GetAttribute("Architectural")).toBe("barrier")
		local seal = gate:FindFirstChild("Seal")
		if not seal or not seal:IsA("BasePart") then
			error("Heartwood gate: no Seal part")
		end
		t.expect(CollectionService:HasTag(seal, HeartwoodLayout.SEAL_TAG)).toBe(true)
		t.expect(seal.CanCollide).toBe(true)
		t.expect(seal.CanQuery).toBe(false)
		t.expect(seal.CanTouch).toBe(false)
		t.expect(seal.Anchored).toBe(true)
		local sLo, sHi = Bounds.aabb(seal)
		close("seal west edge", sLo.X, pass.minX)
		close("seal east edge", sHi.X, pass.maxX)
		close("seal foot", sLo.Y, 0)
		t.expect(sHi.Y > WorldLimits.GATE_TOP).toBe(true) -- it reaches into the lid: no gap over it
		close("seal face (Scar side)", sHi.Z, pass.maxZ + HeartwoodLayout.SEAL_PROUD)
		t.expect(sLo.Z > pass.minZ).toBe(true) -- inside the passage
		-- the seal stands only in the passage mouth: a closed player at the seal is still in the Scar
		t.expect(ZoneLogic.partAt(Vector3.new(0, ROOT, sHi.Z + 0.5))).toBe(nil)
		t.expect(ZoneLogic.partAt(Vector3.new(0, ROOT, sLo.Z - 0.5))).toBe(HeartwoodLayout.PART)
		if #bad > 0 then
			error(`{#bad} problem(s):\n{table.concat(bad, "\n", 1, math.min(#bad, 25))}`)
		end
	end)

	-- Points on a part's top face (its corners and centre, 0.5 inside the edges; a round part's rim
	-- points), raised by `up`.
	local function topPoints(p: BasePart, up: number): { Vector3 }
		local _, hi = Bounds.aabb(p)
		local cf, size = p.CFrame, p.Size
		local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
		local half = { size.X / 2, size.Y / 2, size.Z / 2 }
		local upAxis = 1
		for k = 2, 3 do
			if math.abs(axes[k].Y) > math.abs(axes[upAxis].Y) then
				upAxis = k
			end
		end
		local flat: { number } = {}
		for k = 1, 3 do
			if k ~= upAxis then
				table.insert(flat, k)
			end
		end
		local a, b = flat[1], flat[2]
		local ha, hb = math.max(0, half[a] - 0.5), math.max(0, half[b] - 0.5)
		local round = p:IsA("Part") and (p :: Part).Shape ~= Enum.PartType.Block
		local offsets: { { number } } = if round
			then { { 0, 0 }, { ha, 0 }, { -ha, 0 }, { 0, hb }, { 0, -hb } }
			else { { 0, 0 }, { ha, hb }, { ha, -hb }, { -ha, hb }, { -ha, -hb } }
		local out: { Vector3 } = {}
		for _, o in offsets do
			local q = cf.Position + axes[a] * o[1] + axes[b] * o[2]
			table.insert(out, Vector3.new(q.X, hi.Y + up, q.Z))
		end
		return out
	end

	t.test("R13 rev 141 every walkway, gate floor, spawn pad, secret and landmark is inside the world", function()
		local bad: { string } = {}
		local walks = 0
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Walkway") ~= nil then
				walks += 1
				for _, q in topPoints(d, ROOT) do
					if not WorldLimits.inWorld(q) then
						table.insert(bad, `walkway {d:GetFullName()} ({d:GetAttribute("Walkway")}) at {q}`)
						break
					end
				end
			end
		end
		t.expect(walks > 50).toBe(true)
		local spawn = (root:FindFirstChild("Hub") :: Instance):FindFirstChild("LobbySpawn")
		if not spawn or not spawn:IsA("BasePart") then
			table.insert(bad, "no lobby spawn pad")
		elseif not WorldLimits.inWorld(spawn.Position + Vector3.new(0, ROOT, 0)) then
			table.insert(bad, `lobby spawn at {spawn.Position}`)
		end
		local folder = root:FindFirstChild(SecretProps.FOLDER)
		local anchors = if folder then folder:GetChildren() else {}
		local unhosted = 0
		for _ in SecretProps.UNHOSTED do
			unhosted += 1
		end
		t.expect(#anchors).toBe(if SecretProps.ENABLED then 19 - unhosted else 0)
		for _, c in anchors do
			local at = c:GetAttribute("At") :: Vector3
			for _, q in { at, at + Vector3.new(0, ROOT, 0) } do
				if not WorldLimits.inWorld(q) then
					table.insert(bad, `secret {c.Name} at {q}`)
					break
				end
			end
			-- and the anchor's area is the box it stands in (a zone's secret never in a passage)
			local box = WorldLimits.boxAt(at + Vector3.new(0, ROOT, 0))
			-- (the Heartwood's box is its own part of the sanctum zone)
			local inHeartwood = c:GetAttribute("Area") == HeartwoodLayout.ZONE and box == HeartwoodLayout.PART
			if box ~= c:GetAttribute("Area") and not inHeartwood then
				table.insert(bad, `secret {c.Name} in box {box}, area {c:GetAttribute("Area")}`)
			end
		end
		-- every landmark part (the walk-in observatory, the Forge yard and mine, ...) stands inside
		local pieces = 0
		for _, c in areaContainers() do
			local lm = c.node:FindFirstChild("Landmark")
			if lm then
				for _, d in lm:GetDescendants() do
					if d:IsA("BasePart") then
						pieces += 1
						local lo, hi = Bounds.aabb(d)
						local q = Vector3.new((lo.X + hi.X) / 2, ROOT, (lo.Z + hi.Z) / 2)
						if not WorldLimits.inWorld(q) then
							table.insert(bad, `landmark part {d:GetFullName()} at {q}`)
						end
					end
				end
			end
		end
		t.expect(pieces > 100).toBe(true)
		if #bad > 0 then
			error(`{#bad} outside the world:\n{table.concat(bad, "\n", 1, math.min(#bad, 25))}`)
		end
	end)

	t.test("R13 rev 141 the world's height band holds everything a player can stand on", function()
		-- the highest and lowest collidable tops inside the walls (not the boundary walls themselves)
		local rects = {}
		for _, c in areaContainers() do
			table.insert(rects, c.rect)
		end
		local highest, highName = -math.huge, ""
		local lowest, lowName = math.huge, ""
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide and not isBoundary(d) then
				local lo, hi = Bounds.aabb(d)
				local cx, cz = (lo.X + hi.X) / 2, (lo.Z + hi.Z) / 2
				for _, r in rects do
					if cx >= r.minX and cx <= r.maxX and cz >= r.minZ and cz <= r.maxZ then
						if hi.Y > highest then
							highest, highName = hi.Y, d:GetFullName()
						end
						if hi.Y < lowest then
							lowest, lowName = hi.Y, d:GetFullName()
						end
						break
					end
				end
			end
		end
		-- a root standing on the highest top and jumping stays below the boundary walls' top (and so
		-- far below CEILING); nothing to stand on lies under FLOOR
		local reach = highest + ROOT + Bounds.REACH_UP
		t.expect(`highest top {highest} ({highName}): {reach < WorldLimits.WALL_TOP}`)
			.toBe(`highest top {highest} ({highName}): true`)
		t.expect(`lowest top {lowest} ({lowName}): {lowest + ROOT >= WorldLimits.FLOOR}`)
			.toBe(`lowest top {lowest} ({lowName}): true`)
		t.expect(Bounds.TOP).toBe(WorldLimits.WALL_TOP)
		t.expect(WorldLimits.CEILING >= Bounds.TOP).toBe(true)
	end)

	t.test("build is deterministic", function()
		local again, sig2 = World.buildDetached()
		again:Destroy()
		t.expect(sig2).toBe(sig)
	end)

	-- Codex audit 3.6: the installed world is the one that passed lint. World.ensure lints every
	-- build (a matching saved world no longer skips it) and keeps the count on Workspace.World.
	-- Offline (tools/sim --dom) nothing is installed, and the test used to stop at `live ~= nil`
	-- (Codex audit 2026-12-04 row 10): there it checks the count World.install would keep for this
	-- build (World.lintFailures, the function install calls).
	t.test("the installed world passed placement lint (World.ensure keeps LintFails = 0)", function()
		local live = Workspace:FindFirstChild("World")
		if not live then
			if Workspace:GetAttribute("OfflineDom") ~= true then
				error("Workspace.World is not installed (start Play or run tools/studio/rebuild-edit-world.luau)")
			end
			local fails, report = World.lintFailures(root)
			if fails ~= 0 then
				error(`this build would install with LintFails = {fails}:\n{report}`)
			end
			return
		end
		local fails = live:GetAttribute("LintFails")
		if fails == nil then
			error(
				"Workspace.World has no LintFails: installed before the lint gate (start Play or run tools/studio/rebuild-edit-world.luau)"
			)
		end
		if fails ~= 0 then
			local _, report = World.lintFailures(live)
			error(`Workspace.World has LintFails = {fails}:\n{report}`)
		end
	end)

	t.test("the signature sees pitch and roll, not only yaw", function()
		local folder = Instance.new("Folder")
		local p = Instance.new("Part")
		p.Size = Vector3.new(4, 1, 2)
		local at = CFrame.new(1, 2, 3) * CFrame.Angles(0, math.rad(30), 0)
		p.CFrame = at
		p.Parent = folder
		local base = Kit.signature(folder)
		p.CFrame = at * CFrame.Angles(math.rad(1), 0, 0)
		t.expect(Kit.signature(folder) ~= base).toBe(true)
		p.CFrame = at * CFrame.Angles(0, 0, math.rad(1))
		t.expect(Kit.signature(folder) ~= base).toBe(true)
		p.CFrame = at
		t.expect(Kit.signature(folder)).toBe(base)
		-- a half turn reads the same whichever way round it was written
		p.CFrame = CFrame.new(1, 2, 3) * CFrame.Angles(0, math.pi, 0)
		local half = Kit.signature(folder)
		p.CFrame = CFrame.new(1, 2, 3) * CFrame.Angles(0, -math.pi, 0)
		t.expect(Kit.signature(folder)).toBe(half)
		folder:Destroy()
	end)

	t.test("a world that fails lint is a build error (strict) and reported at runtime", function()
		-- one bare block as decor: PlacementLint "bare" (decor must be a multi-part prop)
		local function failing(): Model
			local m = Instance.new("Model")
			m.Name = "World"
			local hub = Instance.new("Folder")
			hub.Name = "Hub"
			hub.Parent = m
			local dressing = Instance.new("Folder")
			dressing.Name = "Dressing"
			dressing.Parent = hub
			local p = Instance.new("Part")
			p.Name = "Crate"
			p.Anchored = true
			p.Size = Vector3.new(2, 2, 2)
			p.CFrame = CFrame.new(0, 1, 0)
			p.Parent = dressing
			return m
		end
		local n = World.lintFailures(failing())
		t.expect(n > 0).toBe(true)
		local scratch = Instance.new("Folder")
		-- strict: error, nothing installed
		local ok, err = pcall(World.install, failing(), "sig-a", { strict = true, parent = scratch })
		t.expect(ok).toBe(false)
		t.expect(string.find(tostring(err), "bare", 1, true) ~= nil).toBe(true)
		t.expect(scratch:FindFirstChild("World")).toBe(nil)
		-- runtime: installed (the game stays playable) and reported
		local reports = {}
		local function capture(message: string)
			table.insert(reports, message)
		end
		local installed = World.install(failing(), "sig-a", { parent = scratch, report = capture })
		t.expect(installed.Parent).toBe(scratch)
		t.expect(installed:GetAttribute("LintFails")).toBe(n)
		t.expect(#reports).toBe(1)
		-- a saved world with the same signature is kept, but the fresh build is still linted
		installed:SetAttribute("Signature", "sig-a")
		installed:SetAttribute("BuildComplete", true)
		installed:SetAttribute("LintFails", 0)
		local kept = World.install(failing(), "sig-a", { parent = scratch, report = capture })
		t.expect(kept).toBe(installed)
		t.expect(#reports).toBe(2)
		t.expect(kept:GetAttribute("LintFails")).toBe(n)
		scratch:Destroy()
	end)

	root:Destroy()
end
