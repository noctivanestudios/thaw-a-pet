--!strict
-- Polar slick ice (GAME_SPEC R32, ZON-08, spec rev 73). Unit: the sheet layout (Logic/SlickLogic)
-- from a Polar IceField gives two irregular lakes 84-124 studs across, organically placed (uneven
-- sizes, clearings, no rows), clear of the path, the landmark, the gates and the long sides, the
-- same on every machine; other zones have none. The player's drift changes velocity by at most
-- 20 studs/s² and never exceeds the walk speed, so five minutes of drifting with turns, stops and
-- 50-350 ms jitter never overdraws the R21 movement budget (Logic/MoveLogic).
-- Engine checks of the built sheets (World.spec, PlacementLint) come with the world builder hook.
-- Offline: lune run tools/sim/run_specs.luau Slick.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SlickLogic = require(Shared.Logic.SlickLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local MoveLogic = require(Shared.Logic.MoveLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local Economy = require(Shared.Config.Economy) :: any
local Biomes = require(Shared.Config.Biomes) :: any

-- A field like world/Biome.luau builds for a zone: its winding path (entry, a bend, past the
-- landmark on the open side, a bend, exit), the landmark on one side at depth 0.52 (`side`, `lmR`,
-- `rng` vary what the builder rolls).
local function zoneField(biomeId: string, side: number, lmR: number, rng: Random): any
	local b = Biomes.byId[biomeId]
	local o = b.origin
	local hx, hz = b.size.X / 2, b.size.Y / 2
	local function depthZ(k: number): number
		return o.Z + hz - k * 2 * hz
	end
	local lm = Vector3.new(o.X + side * 18, 0, depthZ(0.52))
	local sideX = -side * math.min(18 + lmR + 16, hx - 18)
	local path = {
		Vector3.new(o.X, 0, o.Z + hz + 1),
		Vector3.new(o.X - side * (22 + rng:NextNumber() * 16), 0, depthZ(0.24)),
		Vector3.new(o.X + sideX, 0, lm.Z + 10),
		Vector3.new(o.X + sideX * 0.85, 0, lm.Z - lmR * 0.7),
		Vector3.new(o.X - side * (12 + rng:NextNumber() * 14), 0, depthZ(0.86)),
		Vector3.new(o.X, 0, o.Z - hz - 1),
	}
	return {
		biome = biomeId,
		origin = Vector3.new(o.X, 0, o.Z),
		halfX = hx,
		halfZ = hz,
		path = path,
		pathWidth = 10,
		landmark = lm,
		landmarkRadius = lmR,
	}
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

return function(t: any)
	t.test("ZON-08-AC1 layout: two lakes 84-124 across, clear of path, landmark, gates and sides", function()
		t.expect(SlickLogic.hasSheets("polar")).toBe(true)
		local polar = Biomes.byId.polar
		local rng = Random.new(73)
		for i = 1, 200 do
			local side = if i % 2 == 0 then 1 else -1
			local field = zoneField("polar", side, rng:NextNumber(45, 55), rng)
			-- the built zone uses the biome's seed; other seeds stress the placement
			local seed = if i == 1 then polar.seed else polar.seed + i * 7919
			local sheets = SlickLogic.layout(field, seed)
			t.expect(#sheets).toBe(2)
			t.expect(sheets[1].z > field.origin.Z and sheets[2].z < field.origin.Z).toBe(true)
			local sizes = {}
			for si, s in sheets do
				t.expect(s.across >= SlickLogic.MIN_ACROSS and s.across <= SlickLogic.MAX_ACROSS).toBe(true)
				t.expect(#s.lobes >= 3).toBe(true) -- an irregular blob, not a disc
				table.insert(sizes, s.across)
				for _, l in s.lobes do
					local p = Vector3.new(l.x, 0, l.z)
					t.expect(math.abs(l.x - field.origin.X) <= field.halfX - SlickLogic.SIDE - l.r + 1e-6).toBe(true)
					t.expect(math.abs(l.z - field.origin.Z) <= field.halfZ - SlickLogic.SIDE - l.r + 1e-6).toBe(true)
					t.expect(IceSpawnLogic.inGate(field, p, l.r)).toBe(false)
					local pathGap = IceSpawnLogic.pathDistance(field, p) - field.pathWidth / 2 - l.r
					t.expect(pathGap >= SlickLogic.PATH_CLEAR - 1e-6).toBe(true)
					local lmGap = dist(l.x, l.z, field.landmark.X, field.landmark.Z) - field.landmarkRadius - l.r
					t.expect(lmGap >= SlickLogic.LANDMARK_CLEAR - 1e-6).toBe(true)
					-- clearings between sheets
					for sj, other in sheets do
						if sj ~= si then
							for _, m in other.lobes do
								t.expect(dist(l.x, l.z, m.x, m.z) - l.r - m.r >= SlickLogic.GAP - 1e-6).toBe(true)
							end
						end
					end
				end
			end
			table.sort(sizes)
			t.expect(sizes[2] - sizes[1] > SlickLogic.SIZE_SPREAD).toBe(true)
			-- deterministic: the server, every client and the world builder get the same sheets
			local again = SlickLogic.layout(field, seed)
			t.expect(#again).toBe(#sheets)
			for k, s in sheets do
				t.expect(again[k].x).toBe(s.x)
				t.expect(again[k].z).toBe(s.z)
				t.expect(#again[k].lobes).toBe(#s.lobes)
			end
		end
		-- other zones have no slick ice
		for _, b in Biomes.list do
			local field = zoneField(b.id, 1, 20, Random.new(1))
			local n = #SlickLogic.forZone(field)
			t.expect(n > 0).toBe(b.id == "polar")
		end
	end)

	-- Studio G4 D3 (2026-12-10, ZON-08-AC4: the sheets read as water): a white frost rim runs along the whole
	-- stepped outline and pairs of slanted white glint bars lie on the ice clear of it. The rim's strips sit
	-- on the ice inside its outline, butt without overlapping, cover every outer edge and leave the inside
	-- open; the glints are thin bars in parallel pairs at 35-55 degrees, on the ice with room to the rim and
	-- apart from each other. Before G4 D3 a sheet had no rim and no glints (SlickLogic.rim/glints were new).
	t.test("ZON-08-AC4 G4 D3 a sheet's frost rim follows its outline; its glints lie clear on the ice", function()
		local StepRows = require(Shared.Logic.StepRows) :: any
		local rng = Random.new(91)
		local top = 0.3
		local W = SlickLogic.RIM
		local sheetsSeen, glintPairs = 0, 0
		for i = 1, 12 do
			local field = zoneField("polar", if i % 2 == 0 then 1 else -1, rng:NextNumber(45, 55), rng)
			local sheets = SlickLogic.layout(field, Biomes.byId.polar.seed + i * 131)
			for si, sheet in sheets do
				sheetsSeen += 1
				local rows = SlickLogic.rows(sheet)
				t.expect(#rows).toBe(#SlickLogic.parts(sheet, top))
				local rim = SlickLogic.rim(rows, top)
				t.expect(#rim > 0).toBe(true)
				local boxes: { { number } } = {}
				for _, sp in rim do
					local c, h = sp.cframe.Position, sp.size / 2
					-- on the ice: its underside SINK into it, its top RIM_UP over it, a flat block
					t.expect(math.abs(c.Y - h.Y - (top - SlickLogic.SINK)) < 1e-5).toBe(true)
					t.expect(math.abs(c.Y + h.Y - (top + SlickLogic.RIM_UP)) < 1e-5).toBe(true)
					t.expect(math.abs(sp.cframe.UpVector.Y - 1) < 1e-6).toBe(true)
					local b = { c.X - h.X, c.X + h.X, c.Z - h.Z, c.Z + h.Z }
					-- inside the outline (every corner over a row)
					for _, q in { { b[1], b[3] }, { b[1], b[4] }, { b[2], b[3] }, { b[2], b[4] } } do
						t.expect(StepRows.inside(rows, q[1], q[2])).toBe(true)
					end
					table.insert(boxes, b)
				end
				-- no two strips overlap (they butt; positions are single precision)
				for a = 1, #boxes do
					for b = a + 1, #boxes do
						local p, q = boxes[a], boxes[b]
						local ox = math.min(p[2], q[2]) - math.max(p[1], q[1])
						local oz = math.min(p[4], q[4]) - math.max(p[3], q[3])
						if ox > 1e-4 and oz > 1e-4 then
							error(`sheet {si}: rim strips {a} and {b} overlap ({ox} x {oz})`)
						end
					end
				end
				local function inRim(x: number, z: number): boolean
					for _, b in boxes do
						if x >= b[1] - 1e-6 and x <= b[2] + 1e-6 and z >= b[3] - 1e-6 and z <= b[4] + 1e-6 then
							return true
						end
					end
					return false
				end
				for _, r in rows do
					-- every outer edge is rim: a point just inside an edge with no ice past it
					for x = r.x0 + 0.1, r.x1 - 0.1, 0.5 do
						if not StepRows.inside(rows, x, r.z0 - 0.05) then
							assert(
								inRim(x, r.z0 + 0.1),
								`lake {i}/{si}: rim missing at {x}, {r.z0 + 0.1} within {r.x0}..{r.x1}, top edge`
							)
						end
						if not StepRows.inside(rows, x, r.z1 + 0.05) then
							assert(
								inRim(x, r.z1 - 0.1),
								`lake {i}/{si}: rim missing at {x}, {r.z1 - 0.1} within {r.x0}..{r.x1}, bottom edge`
							)
						end
					end
					for z = r.z0 + 0.1, r.z1 - 0.1, 0.5 do
						t.expect(inRim(r.x0 + 0.1, z) and inRim(r.x1 - 0.1, z)).toBe(true)
					end
					-- the inside stays open: a point with ice a rim and a bit all round is no rim
					for x = r.x0 + W + 0.2, r.x1 - W - 0.2, 1.5 do
						local z = (r.z0 + r.z1) / 2
						local open = true
						for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
							if not StepRows.inside(rows, x + o[1] * (W + 0.1), z + o[2] * (W + 0.1)) then
								open = false
							end
						end
						if open then
							t.expect(inRim(x, z)).toBe(false)
						end
					end
				end
				-- the glints: pairs of thin slanted bars on the ice, clear of the rim and of each other
				local count = 2 + math.floor(sheet.across / 25)
				local glints = SlickLogic.glints(sheet.lobes, rows, top, count, Random.new(si * 7 + i))
				t.expect(#glints % 2).toBe(0)
				t.expect(#glints >= 4 and #glints <= 2 * count).toBe(true)
				glintPairs += #glints / 2
				local keep = W + SlickLogic.GLINT_KEEP - 1e-6
				for g = 1, #glints, 2 do
					local long, short = glints[g], glints[g + 1]
					t.expect(math.abs(long.cframe.LookVector:Dot(short.cframe.LookVector) - 1) < 1e-5).toBe(true)
					t.expect(short.size.Z < long.size.Z).toBe(true)
					local look = long.cframe.LookVector
					local slant = math.deg(math.atan2(math.abs(look.Z), math.abs(look.X)))
					t.expect(slant >= SlickLogic.GLINT_YAW[1] - 1e-6 and slant <= SlickLogic.GLINT_YAW[2] + 1e-6)
						.toBe(true)
					for _, bar in { long, short } do
						t.expect(math.abs(bar.size.X - SlickLogic.GLINT_W) < 1e-5).toBe(true)
						local c, h = bar.cframe.Position, bar.size / 2
						t.expect(math.abs(c.Y + h.Y - (top + SlickLogic.GLINT_UP)) < 1e-5).toBe(true)
						t.expect(SlickLogic.GLINT_UP < SlickLogic.RIM_UP).toBe(true)
						for _, a in { -1, 1 } do
							for _, b in { -1, 1 } do
								local q = bar.cframe:PointToWorldSpace(Vector3.new(a * h.X, 0, b * h.Z))
								for _, o in { { keep, 0 }, { -keep, 0 }, { 0, keep }, { 0, -keep } } do
									t.expect(StepRows.inside(rows, q.X + o[1], q.Z + o[2])).toBe(true)
								end
								t.expect(inRim(q.X, q.Z)).toBe(false)
							end
						end
					end
					-- a later pair keeps its own long bar's length and 4 studs from this one
					for g2 = g + 2, #glints, 2 do
						local d = glints[g2].cframe.Position - long.cframe.Position
						t.expect(Vector2.new(d.X, d.Z).Magnitude >= glints[g2].size.Z + 4 - 1e-4).toBe(true)
					end
				end
			end
		end
		t.expect(sheetsSeen == 24 and glintPairs >= 2 * sheetsSeen).toBe(true)
	end)

	t.test(
		"ZON-08-AC1 hooks: on() covers every slab including stepped corners, blocks() keeps block footprints off sheets",
		function()
			local field = zoneField("polar", 1, 50, Random.new(3))
			local sheets = SlickLogic.forZone(field)
			t.expect(#sheets).toBe(2)
			for _, s in sheets do
				for _, l in s.lobes do
					t.expect(SlickLogic.on(sheets, l.x, l.z)).toBe(true)
					t.expect(SlickLogic.on(sheets, l.x + l.r * 0.99, l.z)).toBe(true)
				end
				-- half a stud off a lobe's edge: off the ice, but a block footprint of 1 stud reaches it
				for _, l in s.lobes do
					for k = 0, 7 do
						local a = k * math.pi / 4
						local x, z = l.x + math.cos(a) * (l.r + 0.5), l.z + math.sin(a) * (l.r + 0.5)
						if not SlickLogic.on(sheets, x, z) then
							t.expect(SlickLogic.blocks(sheets, Vector3.new(x, 0, z), 1)).toBe(true)
						end
					end
				end
			end
			-- the part specs (2026-12-09, no round world parts): stepped rows of flat blocks at one top that butt
			-- (no overlap, so no coplanar flicker), hold every lobe whole and reach at most ROW past a lobe
			for _, sheet in sheets do
				local specs = SlickLogic.parts(sheet)
				t.expect(#specs >= #sheet.lobes).toBe(true)
				local rects = {}
				for _, sp in specs do
					local p, sz = sp.cframe.Position, sp.size
					t.expect(math.abs(p.Y + sz.Y / 2 - SlickLogic.TOP) < 1e-6).toBe(true)
					t.expect(sp.cframe.UpVector.Y > 0.999).toBe(true)
					table.insert(
						rects,
						{ x0 = p.X - sz.X / 2, x1 = p.X + sz.X / 2, z0 = p.Z - sz.Z / 2, z1 = p.Z + sz.Z / 2 }
					)
				end
				for i, a in rects do
					for j = i + 1, #rects do
						local b = rects[j]
						local over = math.min(a.x1, b.x1) - math.max(a.x0, b.x0) > 1e-6
							and math.min(a.z1, b.z1) - math.max(a.z0, b.z0) > 1e-6
						t.expect(over).toBe(false)
					end
				end
				local function covered(x: number, z: number): boolean
					for _, r in rects do
						if x >= r.x0 - 1e-6 and x <= r.x1 + 1e-6 and z >= r.z0 - 1e-6 and z <= r.z1 + 1e-6 then
							return true
						end
					end
					return false
				end
				for _, l in sheet.lobes do
					for k = 0, 15 do
						local a = k * math.pi / 8
						for _, f in { 0, 0.5, 0.99 } do
							t.expect(covered(l.x + math.cos(a) * l.r * f, l.z + math.sin(a) * l.r * f)).toBe(true)
						end
					end
				end
				for _, r in rects do
					for _, c in { { r.x0, r.z0 }, { r.x1, r.z0 }, { r.x0, r.z1 }, { r.x1, r.z1 } } do
						t.expect(
							SlickLogic.on(
								{ sheet },
								c[1] + ((r.x0 + r.x1) / 2 - c[1]) * 0.001,
								c[2] + ((r.z0 + r.z1) / 2 - c[2]) * 0.001
							)
						).toBe(true)
						local near = math.huge
						for _, l in sheet.lobes do
							near = math.min(near, math.sqrt((c[1] - l.x) ^ 2 + (c[2] - l.z) ^ 2) - l.r)
						end
						t.expect(near <= SlickLogic.ROW + 1e-6).toBe(true)
					end
				end
			end
		end
	)

	t.test("ZON-08-AC3 drift: velocity changes at most 20 studs/s2 and never exceeds walk", function()
		local walk = EconomyLogic.walkSpeed(Economy.BOOTS_MAX)
		local rng = Random.new(5)
		local v = Vector3.zero
		local dt = 1 / 60
		local want = Vector3.new(0, 0, walk)
		for i = 1, 60 * 60 do
			if i % 37 == 0 then
				local a = rng:NextNumber(0, 2 * math.pi)
				local k = if rng:NextNumber() < 0.2 then 0 else 1
				want = Vector3.new(math.cos(a), 0, math.sin(a)) * walk * k
			end
			local nextV = SlickLogic.drift(v, want, walk, dt)
			-- (Vector3 holds 32-bit floats: a thousandth of tolerance)
			t.expect((nextV - v).Magnitude / dt <= SlickLogic.ACCEL * 1.001).toBe(true)
			t.expect(nextV.Magnitude <= walk * 1.0001).toBe(true)
			t.expect(nextV.Y).toBe(0)
			v = nextV
		end
		-- it keeps momentum: a full turn-around takes walk x 2 / ACCEL seconds
		local back = Vector3.new(0, 0, walk)
		local frames = 0
		while back.Z > -walk * 0.9999 and frames < 1000 do
			back = SlickLogic.drift(back, Vector3.new(0, 0, -walk), walk, dt)
			frames += 1
		end
		t.expect(math.abs(frames * dt - 2 * walk / SlickLogic.ACCEL) <= dt + 1e-6).toBe(true)
		-- a request faster than the walk is held to it
		t.expect(SlickLogic.drift(Vector3.zero, Vector3.new(0, 0, 500), walk, 10).Magnitude <= walk * 1.0001).toBe(true)
	end)

	t.test("ZON-08-AC3 + R21: five minutes of drifting never overdraws the movement budget", function()
		for _, boots in { 0, Economy.BOOTS_MAX } do
			local walk = EconomyLogic.walkSpeed(boots)
			local rng = Random.new(11 + boots)
			local dt = 1 / 60
			local seconds = 300
			-- the true path at 60 Hz
			local path: { Vector3 } = { Vector3.zero }
			local v, pos = Vector3.zero, Vector3.zero
			local want = Vector3.zero
			for i = 1, seconds * 60 do
				if i % 23 == 0 then
					local a = rng:NextNumber(0, 2 * math.pi)
					local k = if rng:NextNumber() < 0.15 then 0 else 1
					want = Vector3.new(math.cos(a), 0, math.sin(a)) * walk * k
				end
				v = SlickLogic.drift(v, want, walk, dt)
				pos += v * dt
				path[i + 1] = pos
			end
			local function seen(time: number): Vector3
				return path[math.clamp(math.floor(time / dt) + 1, 1, #path)]
			end
			-- the server samples every 0.2 s +- 0.05 and sees each position 50-350 ms late
			local budget = MoveLogic.cap(walk)
			local lastT, lastPos = 0, seen(0)
			local time = 0
			while time < seconds - 1 do
				time += 0.2 + rng:NextNumber(-0.05, 0.05)
				local p = seen(math.max(0, time - rng:NextNumber(0.05, 0.35)))
				local move = Vector2.new(p.X - lastPos.X, p.Z - lastPos.Z).Magnitude
				budget = MoveLogic.spend(budget, walk, time - lastT, move)
				t.expect(MoveLogic.ok(budget)).toBe(true)
				lastT, lastPos = time, p
			end
		end
	end)
end
