--!strict
-- 2026-12-04 owner: "while thawing my own character model is not visible". Logic/FocusFrame: the
-- character walks to a thaw spot beside the front face and a calm third-person camera frames the
-- whole face nearly square on plus the character beside it (Studio check 2026-12-04: the
-- over-the-shoulder shot read as a botched first-person view). Amended the same day (Studio check on a
-- phone: a Small face at 15 % of the screen had seams a few millimetres long): the face's shorter side
-- is at least 30 % of the view's height for every block, so on a phone every seam (at least
-- Trace.MIN_SEAM long, rev 69) spans Trace.MIN_SEAM_PX or more on any side face; the character may then be larger and cropped at the
-- knees or the waist, but its head, torso and heater hand stay in view, its centre in the outer
-- third, never over the face. Checked over every real block size (each zone's shape x each class's
-- smallest and largest scale), block yaws, both sides, phone to desktop aspect ratios, with and
-- without touch-control margins.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local BeamLogic = require(Shared.Logic.BeamLogic) :: any
local SeamShapes = require(Shared.Logic.SeamShapes) :: any
local HeaterModels = require(Shared.HeaterModels) :: any
local Breath = require(script.Parent:WaitForChild("Breath")) :: any

local FOV = 70
-- every block size the game spawns: each zone's ice shape at each class's smallest and largest scale
type Case = { size: Vector3, cls: string, biome: string }
local SIZES: { Case } = {}
for _, biome in Biomes.list do
	for _, cls in IceClasses.list do
		for _, sz in cls.size do
			table.insert(SIZES, { size = IceLogic.blockSize(biome.id, sz), cls = cls.id, biome = biome.id })
		end
	end
end
local ASPECTS = { 16 / 9, 4 / 3, 2.17 }
local YAWS = { 0, 0.45, -0.45, 2.1 }
-- the Studio iPhone 14 landscape preset: 749 x 388 px, the HUD band down to 0.61 of the half view
local PHONE_W, PHONE_H = 749, 388
local WAIST = 0.6 -- studs below the root: the deepest crop (FocusFrame.CROPS)

-- every block on flat ground at y = 0, the character's root 3 studs up
local function cases(fn: (cf: CFrame, case: Case, side: number, aspect: number) -> ())
	for _, case in SIZES do
		for _, yaw in YAWS do
			local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
			for _, side in { -1, 1 } do
				for _, aspect in ASPECTS do
					fn(cf, case, side, aspect)
				end
			end
		end
	end
end

local function corners(face: any): { Vector3 }
	local out = {}
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			table.insert(out, face.centre + face.u * a * face.hw + face.v * b * face.hh)
		end
	end
	return out
end

-- The shared framing checks on `cam` with margin `m` (e: the face pad and perspective round the box).
local function framed(t: any, cam: CFrame, aspect: number, face: any, root: Vector3, side: number, m: any)
	local e = 0.02
	local flo, fhi = FocusFrame.rect(cam, FOV, aspect, corners(face))
	local blo, bhi = FocusFrame.rect(cam, FOV, aspect, FocusFrame.bodyPoints(face, root))
	local wlo, whi = FocusFrame.rect(cam, FOV, aspect, FocusFrame.bodyPoints(face, root, WAIST))
	t.expect(flo ~= nil and blo ~= nil and wlo ~= nil).toBe(true)
	local fl, fh, bl, bh = flo :: Vector2, fhi :: Vector2, blo :: Vector2, bhi :: Vector2
	local wl, wh = wlo :: Vector2, whi :: Vector2
	-- the whole face inside the margins (the top band free for the HUD)
	t.expect(fl.X >= -1 + m.left - e and fh.X <= 1 - m.right + e).toBe(true)
	t.expect(fl.Y >= -1 + m.bottom - e and fh.Y <= 1 - m.top + e).toBe(true)
	-- the face's shorter side at least 30 % of the view's height (FACE_MIN less its tolerance); a side
	-- face narrower than it is tall (rev 69: any side face may be the trace face) is framed by its
	-- height, its width cannot reach that share under the HUD band
	local h, w = FocusFrame.faceSize(cam, FOV, aspect, face)
	if face.hw >= face.hh then
		t.expect(math.min(h, w) >= 0.3).toBe(true)
	else
		t.expect(h >= 0.3).toBe(true)
	end
	t.expect(math.abs(FocusFrame.faceShare(cam, FOV, aspect, face) - math.min(h, w)) < 1e-9).toBe(true)
	-- the character from the waist up (head, torso, the heater hand) inside the margins; below the
	-- waist it may leave the view (cropped at the knees or the waist)
	t.expect(wl.X >= -1 + m.left - e and wh.X <= 1 - m.right + e).toBe(true)
	t.expect(wl.Y >= -1 + m.bottom - e and wh.Y <= 1 - m.top + e).toBe(true)
	-- recognisable: at least a fifth of the view's height, in the lower part of it
	t.expect((bh.Y - bl.Y) / 2 >= 0.2).toBe(true)
	t.expect(bl.Y <= -0.6).toBe(true)
	-- beside the face on its own side, never over the seams, its centre in the outer third
	if side > 0 then
		t.expect(bl.X >= fh.X).toBe(true)
	else
		t.expect(bh.X <= fl.X).toBe(true)
	end
	t.expect(side * (bl.X + bh.X) / 2 >= 1 / 3).toBe(true)
	-- the face in the centre or on the far side of it (a little towards the character when a tall Core
	-- face leaves the character small and close to it on a phone, so the character stays out there)
	t.expect(side * (fl.X + fh.X) / 2 <= 0.1).toBe(true)
	-- a big face needs no close camera: the character then stays small (whole, CHAR_MAX + perspective)
	if math.min(h, w) >= FocusFrame.FACE_MIN + 0.05 then
		t.expect((bh.Y - bl.Y) / 2 <= FocusFrame.CHAR_MAX + 0.05).toBe(true)
		t.expect(bl.Y >= -1 + m.bottom - e).toBe(true)
	end
end

local function flatN(face: any): Vector3
	return (face.n * Vector3.new(1, 0, 1)).Unit
end

return function(runner: any)
	-- each test starts with a breath, and the long loops take one too (tests/Breath)
	local t = Breath.tests(runner)
	t.test("THAW focus frame: third person, the face at least 30 % of the view, the character beside it", function()
		t.expect(FocusFrame.FACE_MIN >= 0.3).toBe(true)
		local n = 0
		cases(function(cf, case, side, aspect)
			local face = FocusFrame.face(cf, case.size)
			local root = FocusFrame.spot(face, side, 3)
			local cam = FocusFrame.camera(face, side, root, FOV, aspect)
			framed(t, cam, aspect, face, root, side, FocusFrame.MARGIN)
			n += 1
		end)
		t.expect(n).toBe(#SIZES * #YAWS * 2 * #ASPECTS)
	end)

	t.test(
		"THAW focus frame: on a phone, clear of the HUD band and the touch controls, seams a fingertip long",
		function()
			local m = FocusFrame.margin(0.61, true)
			t.expect(m.top).toBe(0.61)
			t.expect(FocusFrame.margin(2, false).top).toBe(FocusFrame.TOP_MAX)
			t.expect(FocusFrame.margin(0, false).top).toBe(FocusFrame.MARGIN.top)
			local n, shortest, broadScale = 0, math.huge, math.huge
			local shapes, shapePx, shapeSpan = 0, math.huge, math.huge
			for ci, case in SIZES do
				-- the seams of a few blocks of this class in this zone (rev 69: every layer; doubled
				-- lines, MIN_SEAM 1.0 face units)
				local cls = IceClasses.get(case.cls)
				local layouts = {}
				for ri, r in Rarities.list do
					Breath.take()
					if (cls.weights[ri] or 0) > 0 then
						for seed = 1, 2 do
							table.insert(
								layouts,
								IceLogic.layout(r.id, ci * 7919 + seed * 31 + ri, case.cls, case.biome)
							)
						end
					end
				end
				-- rev 161d: a cluster of each kind (small stars too), forced, so the smallest shapes are
				-- measured on every block size
				for _, kind in SeamShapes.KINDS do
					SeamShapes.force.regime, SeamShapes.force.kind = "cluster", kind
					local ok, lay = pcall(IceLogic.layout, "rare", ci * 104729 + #kind, case.cls, case.biome)
					SeamShapes.force.regime, SeamShapes.force.kind = nil, nil
					if not ok then
						error(lay, 0)
					end
					table.insert(layouts, lay)
				end
				for _, yaw in YAWS do
					Breath.take()
					local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
					-- rev 69: any side face may be the trace face; faces 3 and 4 have the shapes of 1 and 2
					for _, k in { 1, 2 } do
						local face = FocusFrame.face(cf, case.size, k)
						-- spec rev 161: the seams as drawn for this face (its closed shapes, IceLogic.fit)
						local scale = TraceLogic.faceScale(face.hw, face.hh)
						local seams = {}
						for _, layout in layouts do
							for _, seam in IceLogic.flat(IceLogic.fit(layout, scale)) do
								table.insert(seams, seam)
							end
						end
						for _, side in { -1, 1 } do
							for _, aspect in { 2.17, PHONE_W / PHONE_H } do
								local root = FocusFrame.spot(face, side, 3)
								local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, m)
								framed(t, cam, aspect, face, root, side, m)
								-- a broad face: at least 30 px per face unit both ways on the 388 px tall phone view
								local h, w = FocusFrame.faceSize(cam, FOV, aspect, face)
								local broad = face.hw >= face.hh
								local function screen(p: Vector2): Vector2
									local q =
										FocusFrame.project(cam, FOV, aspect, FocusFrame.toWorld(face, p)) :: Vector2
									return Vector2.new(q.X * aspect * PHONE_H / 2, q.Y * PHONE_H / 2)
								end
								if broad then
									t.expect(math.min(h, w) * PHONE_H / 4 >= 30).toBe(true)
									-- the fewest px per face unit anywhere on the face, in any direction: any
									-- seam of MIN_SEAM face units spans at least this x MIN_SEAM, whatever
									-- the draw
									for gx = -2, 2, 0.5 do
										for gy = -2, 2, 0.5 do
											for a = 0, 11 do
												local d = Vector2.new(
													math.cos(a * math.pi / 12),
													math.sin(a * math.pi / 12)
												) * 0.02
												local p = Vector2.new(gx, gy)
												local s = (screen(p + d) - screen(p - d)).Magnitude / 0.04
												broadScale = math.min(broadScale, s)
											end
										end
									end
								end
								-- every drawn seam spans at least MIN_SEAM_PX on that phone
								for _, seam in seams do
									local px, last = 0, nil :: Vector2?
									local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
									for _, p in seam.points do
										local sp = screen(p)
										if last then
											px += (sp - last).Magnitude
										end
										last = sp
										x0, y0 = math.min(x0, sp.X), math.min(y0, sp.Y)
										x1, y1 = math.max(x1, sp.X), math.max(y1, sp.Y)
									end
									shortest = math.min(shortest, px)
									if seam.shape then
										-- rev 161: a closed shape's path counts as one seam; its smaller extent
										-- on screen is reported (the phone pass is deferred, owner 2026-12-08)
										shapes += 1
										shapePx = math.min(shapePx, px)
										shapeSpan = math.min(shapeSpan, math.min(x1 - x0, y1 - y0))
									end
								end
								n += 1
							end
						end
					end
				end
			end
			t.expect(n).toBe(#SIZES * #YAWS * 2 * 2 * 2)
			t.expect(shapes > 0).toBe(true)
			print(
				string.format(
					"  rev 161 shapes on the phone: %d drawn, shortest path %.1f px, smallest extent %.1f px",
					shapes,
					shapePx,
					shapeSpan
				)
			)
			-- rev 161d: the smallest shape (a forced cluster of each kind, small stars too) spans at least
			-- MIN_SEAM_PX across on that phone
			if shapeSpan < Trace.MIN_SEAM_PX then
				error(string.format("smallest shape extent %.1f px (want >= %d)", shapeSpan, Trace.MIN_SEAM_PX))
			end
			-- rev 69: Trace.MIN_SEAM 1.0 face units (was 1.5, about 45 px, before the lines were doubled).
			-- On a broad face any seam spans at least MIN_SEAM_PX whatever the draw: the fewest px per
			-- face unit (a far corner, the foreshortened direction) is 23.1 (Studio 2026-12-04, Birch
			-- Small). The narrow side faces of Coral, Polar and Birch blocks are squeezed: the drawn seams
			-- measured 21.0 (Lune) and 20.8 (Studio), so the check there is on the seams drawn; a 1.0-unit
			-- seam in the worst spot and direction would be 15.5 px (open: a per-face layout).
			if shortest < Trace.MIN_SEAM_PX or broadScale * Trace.MIN_SEAM < Trace.MIN_SEAM_PX then
				error(
					string.format(
						"shortest seam %.1f px (want >= %d), any seam on a broad face %.1f px (want >= %d)",
						shortest,
						Trace.MIN_SEAM_PX,
						broadScale * Trace.MIN_SEAM,
						Trace.MIN_SEAM_PX
					)
				)
			end
		end
	)

	t.test("TRACE face (rev 69): the side nearest the player, hysteresis at corners, a face behind refused", function()
		local cf = CFrame.new(0, 2, 0) * CFrame.Angles(0, 0.3, 0)
		local size = Vector3.new(6, 4, 4)
		local function at(x: number, z: number): Vector3
			return cf * Vector3.new(x, 1, z)
		end
		-- straight before each face (LookVector is -Z in object space)
		t.expect(FocusFrame.pickFace(cf, size, at(0, -10))).toBe(1)
		t.expect(FocusFrame.pickFace(cf, size, at(10, 0))).toBe(2)
		t.expect(FocusFrame.pickFace(cf, size, at(0, 10))).toBe(3)
		t.expect(FocusFrame.pickFace(cf, size, at(-10, 0))).toBe(4)
		-- near the front-right corner: the front scores 2.1, the right 2.0
		local corner = at(6, -4.2)
		t.expect(FocusFrame.pickFace(cf, size, corner)).toBe(1)
		t.expect(FocusFrame.pickFace(cf, size, corner, 2, Trace.FACE_KEEP)).toBe(2) -- kept
		t.expect(FocusFrame.pickFace(cf, size, at(6, -6), 2, Trace.FACE_KEEP)).toBe(1) -- clearly the front
		-- the server: the face in front and one within the slack pass; the far side never does
		t.expect(FocusFrame.faceAllowed(cf, size, at(0, -10), 1, Trace.FACE_SLACK)).toBe(true)
		t.expect(FocusFrame.faceAllowed(cf, size, at(0, -10), 3, Trace.FACE_SLACK)).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, at(0, -10), 2, Trace.FACE_SLACK)).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, corner, 2, Trace.FACE_SLACK)).toBe(true)
		t.expect(FocusFrame.faceAllowed(cf, size, corner, 1.5, Trace.FACE_SLACK)).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, corner, 0, Trace.FACE_SLACK)).toBe(false)
		-- every face's frame: on the block's surface, u to the right of a viewer looking at it, v up
		for k = 1, 4 do
			local f = FocusFrame.face(cf, size, k)
			t.expect(math.abs(f.n.Magnitude - 1) < 1e-6).toBe(true)
			t.expect(math.abs(f.u:Dot(f.n)) < 1e-6 and math.abs(f.v:Dot(f.n)) < 1e-6).toBe(true)
			local depth = if k % 2 == 1 then size.Z / 2 else size.X / 2
			t.expect(math.abs((f.centre - cf.Position):Dot(f.n) - depth) < 1e-5).toBe(true)
			t.expect(math.abs(f.hw - (if k % 2 == 1 then size.X else size.Z) / 2) < 1e-6).toBe(true)
			-- a viewer before the face looking at it has u on its right
			local look = -f.n
			t.expect(look:Cross(f.v):Dot(f.u) > 0.99).toBe(true)
			-- the face's own direction picks it
			t.expect(FocusFrame.pickFace(cf, size, f.centre + f.n * 6)).toBe(k)
			t.expect(IceLogic.faceSize(size, k)).toBe(Vector2.new(f.hw * 2, f.hh * 2))
		end
	end)

	-- Spec rev 160 (fix/thaw-face-desync, owner 2026-12-09 in Coral: "all cracks were melted, but the ice
	-- did not thaw", "it threw me out after 2 seconds"). Measured in Studio: the server sees a running
	-- character 0.22-0.25 s behind its client (9 studs at walk 39), so a press while running past a
	-- block's corner sent the face the client stood before and the server, checking it at the old
	-- position with the fixed 0.45 slack, refused it (`face`, quiet).
	local OWNER_BLOCK = Vector3.new(9.63, 7.13, 3.56) -- the Coral Large of the report (bubble_jelly)
	local LAG_S = 0.25

	t.test("TRACE face lag (rev 160): a running press is taken with the reach's walk-speed slack", function()
		local sizes: { Vector3 } = { OWNER_BLOCK }
		for _, case in SIZES do
			table.insert(sizes, case.size)
		end
		local runs, presses, oldRefused = 0, 0, 0
		for _, size in sizes do
			local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			local half = size / 2
			for _, walk in { 16, 28, 39, 60 } do
				Breath.take()
				for a = 0, 15 do
					local ang = a * math.pi / 8 + 0.1
					local from = cf * Vector3.new(math.cos(ang) * 22, 0, math.sin(ang) * 22)
					for k = 1, 4 do
						for _, side in { -1, 1 } do
							local to = FocusFrame.spot(FocusFrame.face(cf, size, k), side, from.Y)
							if FocusFrame.segmentHitsBox(from, to, cf, half + Vector3.new(0.5, 0, 0.5)) then
								continue -- a real walk goes round the block
							end
							runs += 1
							local len = (to - from).Magnitude
							local dir = (to - from).Unit
							local lagStuds = walk * LAG_S
							for d = 0, len, 0.25 do
								local client = from + dir * d
								if IceLogic.surfaceDistance(cf, size, client) > IceLogic.REACH then
									continue
								end
								local server = from + dir * math.max(0, d - lagStuds)
								local pick = FocusFrame.pickFace(cf, size, client)
								presses += 1
								if not FocusFrame.faceAllowed(cf, size, server, pick, Trace.FACE_SLACK) then
									oldRefused += 1
								end
								local ok = FocusFrame.faceAllowed(
									cf,
									size,
									server,
									pick,
									Trace.FACE_SLACK,
									IceLogic.slackFor(walk)
								)
								if not ok then
									t.expect(`refused: size {size} walk {walk} face {pick} at {d}`).toBe("")
									return
								end
							end
						end
					end
				end
			end
		end
		-- the old rule (no lag) refused a share of those presses: the owner's bug, kept visible here
		t.expect(runs > 100 and presses > 1000).toBe(true)
		t.expect(oldRefused > 0).toBe(true)
		-- with no lag the rule is the rev 69 one exactly
		local cf = CFrame.new(0, 2, 0) * CFrame.Angles(0, 0.3, 0)
		local rng = Random.new(159)
		for _ = 1, 2000 do
			Breath.take()
			local size = Vector3.new(rng:NextNumber(2, 10), 4, rng:NextNumber(2, 10))
			local pos = cf * Vector3.new(rng:NextNumber(-15, 15), 1, rng:NextNumber(-15, 15))
			local k = rng:NextInteger(1, 4)
			local scores = FocusFrame.faceScores(cf, size, pos)
			local best = math.max(scores[1], scores[2], scores[3], scores[4])
			local old = scores[k] >= best - Trace.FACE_SLACK and scores[k] > 0
			t.expect(FocusFrame.faceAllowed(cf, size, pos, k, Trace.FACE_SLACK, 0)).toBe(old)
			t.expect(FocusFrame.faceAllowed(cf, size, pos, k, Trace.FACE_SLACK)).toBe(old)
		end
	end)

	t.test("TRACE face lag (rev 160): the allowance is exact and never takes a face beyond it", function()
		local cf = CFrame.new(0, 2, 0) * CFrame.Angles(0, -0.7, 0)
		local rng = Random.new(1590)
		for _ = 1, 1500 do
			Breath.take()
			local size = Vector3.new(rng:NextNumber(2, 10), 4, rng:NextNumber(2, 10))
			local pos = cf * Vector3.new(rng:NextNumber(-14, 14), 1, rng:NextNumber(-14, 14))
			local k = rng:NextInteger(1, 4)
			local lag = rng:NextNumber(0.5, 8)
			local got = FocusFrame.faceAllowed(cf, size, pos, k, Trace.FACE_SLACK, lag)
			-- brute force: some point of a fine disc grid within `lag` takes face k without lag
			local found = false
			local n = 24
			for i = -n, n do
				for j = -n, n do
					local dx, dz = i / n * lag, j / n * lag
					if dx * dx + dz * dz <= lag * lag then
						local q = pos + cf.RightVector * dx + cf.LookVector * dz
						if FocusFrame.faceAllowed(cf, size, q, k, Trace.FACE_SLACK) then
							found = true
							break
						end
					end
				end
				if found then
					break
				end
			end
			if found and not got then
				t.expect(`missed: size {size} k {k} lag {lag}`).toBe("")
				return
			end
			if got and not found then
				-- allowed only through a sliver thinner than the grid: a point just past `lag` takes it
				local wider = false
				for i = -n, n do
					for j = -n, n do
						local r = lag + 2 * lag / n
						local dx, dz = i / n * r, j / n * r
						if dx * dx + dz * dz <= r * r then
							local q = pos + cf.RightVector * dx + cf.LookVector * dz
							if FocusFrame.faceAllowed(cf, size, q, k, Trace.FACE_SLACK) then
								wider = true
							end
						end
					end
				end
				t.expect(wider).toBe(true)
			end
		end
		-- a face behind the block from a standing player (the least slack, REACH_SLACK) stays refused
		local size = Vector3.new(6, 4, 4)
		local before = cf * Vector3.new(0, 1, -10) -- 10 studs before face 1
		t.expect(FocusFrame.faceAllowed(cf, size, before, 3, Trace.FACE_SLACK, IceLogic.slackFor(0))).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, before, 3, Trace.FACE_SLACK, IceLogic.slackFor(16))).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, before, 1, Trace.FACE_SLACK, IceLogic.slackFor(0))).toBe(true)
		t.expect(FocusFrame.faceAllowed(cf, size, before, 0, Trace.FACE_SLACK, 50)).toBe(false)
		t.expect(FocusFrame.faceAllowed(cf, size, before, 3, Trace.FACE_SLACK, 0 / 0)).toBe(false)
	end)

	t.test(
		"TRACE face keep (rev 160): from its own thaw spot the traced face stays, and the server takes it",
		function()
			local sizes: { Vector3 } = { OWNER_BLOCK, Vector3.new(4, 4, 4) }
			for _, case in SIZES do
				table.insert(sizes, case.size)
			end
			local rng = Random.new(15901)
			local kept, oldKept = 0, 0
			for _, size in sizes do
				for _, yaw in YAWS do
					Breath.take()
					local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
					for k = 1, 4 do
						local face = FocusFrame.face(cf, size, k)
						for _, side in { -1, 1 } do
							local spot = FocusFrame.spot(face, side, 3)
							-- at the spot and a little off it (the keeper's turns, a step back)
							for i = 0, 4 do
								local off = if i == 0
									then Vector3.zero
									else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit
										* rng:NextNumber(0, FocusFrame.KEEP_SPOT * 0.5)
								local at = spot + off
								local keep =
									FocusFrame.keptAtSpot(cf, size, at, k, Trace.FACE_SLACK, IceLogic.REACH_SLACK)
								if i == 0 and not keep then
									t.expect(`face {k} side {side} of {size}: not kept at its own spot`).toBe("")
									return
								end
								if keep then
									kept += 1
									-- the server, seeing a standing player there, takes it (the least slack it allows)
									t.expect(
										FocusFrame.faceAllowed(cf, size, at, k, Trace.FACE_SLACK, IceLogic.slackFor(0))
									)
										.toBe(true)
								end
								if FocusFrame.pickFace(cf, size, at, k, Trace.FACE_KEEP) == k then
									oldKept += 1
								end
							end
						end
						-- squarely before another face, or before this face's far side, the old face never sticks
						for j = 1, 4 do
							if j ~= k then
								local g = FocusFrame.face(cf, size, j)
								for _, out in { 2, 4, 6 } do
									local pos = g.centre + g.n * out
									t.expect(
										FocusFrame.keptAtSpot(cf, size, pos, k, Trace.FACE_SLACK, IceLogic.REACH_SLACK)
									)
										.toBe(false)
								end
							end
						end
					end
				end
			end
			-- the rev 69 hysteresis alone turned away from many of those spots (the owner's block among them)
			t.expect(oldKept < kept).toBe(true)
			local cf = CFrame.new(0, OWNER_BLOCK.Y / 2, 0)
			local spot = FocusFrame.spot(FocusFrame.face(cf, OWNER_BLOCK, 2), 1, 3)
			t.expect(FocusFrame.pickFace(cf, OWNER_BLOCK, spot, 2, Trace.FACE_KEEP) ~= 2).toBe(true)
			t.expect(FocusFrame.keptAtSpot(cf, OWNER_BLOCK, spot, 2, Trace.FACE_SLACK, IceLogic.REACH_SLACK)).toBe(true)
			-- no face, a forged one, or another block's: nothing is kept
			t.expect(FocusFrame.keptAtSpot(cf, OWNER_BLOCK, spot, nil, Trace.FACE_SLACK, IceLogic.REACH_SLACK))
				.toBe(false)
			t.expect(FocusFrame.keptAtSpot(cf, OWNER_BLOCK, spot, 5, Trace.FACE_SLACK, IceLogic.REACH_SLACK))
				.toBe(false)
		end
	)

	-- Spec rev 160b (Studio batch 2026-12-09 F-a): rev 160 let a TraceBegin's face check allow the walk
	-- speed's lag, but every TraceUpdate still needed the player within FACE_BEHIND (2 studs) of the face's
	-- plane where the server sees it, so 40-60 % of running presses at walk 39 past a corner had updates
	-- refused `face` while the server caught up (their melt dropped, the client rolled back). Model: the
	-- client runs at its walk speed from 22 studs out toward a thaw spot and presses anywhere within reach
	-- (it picks the face it stands before), then stands there or walks to either thaw spot of that face;
	-- the server sees it LAG s late (0.12-0.25 s measured) and takes reports 15 a second from the press.
	t.test("TRACE update lag (rev 160b): a running press's updates are taken while the server catches up", function()
		local sizes: { Vector3 } = { OWNER_BLOCK }
		for i, case in SIZES do
			if i % 3 == 1 then
				table.insert(sizes, case.size)
			end
		end
		local presses, reports, oldRefused = 0, 0, 0
		for _, size in sizes do
			local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			local half = size / 2
			for _, walk in { 16, 28, 39, 60 } do
				Breath.take()
				local lagStuds = IceLogic.lagFor(walk)
				for a = 0, 7 do
					local ang = a * math.pi / 4 + 0.1
					local from = cf * Vector3.new(math.cos(ang) * 22, 0, math.sin(ang) * 22)
					for k = 1, 4 do
						for _, side in { -1, 1 } do
							local to = FocusFrame.spot(FocusFrame.face(cf, size, k), side, from.Y)
							if FocusFrame.segmentHitsBox(from, to, cf, half + Vector3.new(0.5, 0, 0.5)) then
								continue -- a real walk goes round the block
							end
							local len = (to - from).Magnitude
							local dir = (to - from).Unit
							for d = 0, len, 0.5 do
								local press = from + dir * d
								if IceLogic.surfaceDistance(cf, size, press) > IceLogic.REACH then
									continue
								end
								presses += 1
								local pick = FocusFrame.pickFace(cf, size, press)
								local face = FocusFrame.face(cf, size, pick)
								-- after the press: stand there (ThawFeel.standHere), or walk to either thaw spot
								for _, goal in { 0, -1, 1 } do
									local target = if goal == 0 then press else FocusFrame.spot(face, goal, press.Y)
									local leg = target - press
									local legTime = leg.Magnitude / walk
									-- the client at time `s` after the press (before it: the run) and its speed
									local function client(s: number): (Vector3, number)
										if s <= 0 then
											return from + dir * (d + walk * s), walk
										elseif s < legTime then
											return press + leg.Unit * (walk * s), walk
										end
										return target, 0
									end
									for _, lag in { 0.12, LAG_S } do
										local _, speed0 = client(-lag)
										local state = { movedAt = if speed0 >= Trace.FACE_LAG_STILL then 0 else nil }
										local e = 1 / 60
										while e <= lag + legTime + 0.15 do
											local seen, speed = client(e - lag)
											local out = (seen - face.centre):Dot(face.n)
											reports += 1
											if out < -Trace.FACE_BEHIND then
												oldRefused += 1
											end
											local ok = FocusFrame.updateFaceOk(
												state,
												out,
												speed >= Trace.FACE_LAG_STILL,
												e,
												lagStuds,
												Trace.FACE_BEHIND,
												Trace.FACE_LAG_HOLD
											)
											if not ok then
												t.expect(
													`refused: size {size} walk {walk} face {pick} at {d} goal {goal} lag {lag} t {e}`
												).toBe("")
												return
											end
											e += 1 / 15
										end
									end
								end
							end
						end
					end
				end
			end
		end
		-- the rev 160 update rule (FACE_BEHIND alone) refused a share of those reports: F-a, kept visible
		t.expect(presses > 1000 and reports > 10000).toBe(true)
		t.expect(oldRefused > 0).toBe(true)
	end)

	t.test("TRACE update lag (rev 160b): a forged far face melts nothing; the lag ends with the motion", function()
		local lag39 = IceLogic.lagFor(39)
		t.expect(lag39).toBe(39 * IceLogic.LAG_ALLOW)
		t.expect(IceLogic.slackFor(39)).toBe(IceLogic.REACH_SLACK + lag39)
		t.expect(IceLogic.lagFor(1000)).toBe(IceLogic.WALK_CAP * IceLogic.LAG_ALLOW)
		t.expect(IceLogic.lagFor(0 / 0)).toBe(0)
		local hold = Trace.FACE_LAG_HOLD
		-- the allowance: the walk speed's lag while moving, falling to 0 over `hold`, none when settled,
		-- never seen moving, or for a broken input
		t.expect(FocusFrame.updateLag(lag39, 0, hold, false)).toBe(lag39)
		t.expect(math.abs(FocusFrame.updateLag(lag39, hold / 2, hold, false) - lag39 / 2) < 1e-9).toBe(true)
		t.expect(FocusFrame.updateLag(lag39, hold, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, 5, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, nil, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, 0, hold, true)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, 0 / 0, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, -1, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, math.huge, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(0 / 0, 0, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(-4, 0, hold, false)).toBe(0)
		t.expect(FocusFrame.updateLag(lag39, 0, 0, false)).toBe(0)
		local last = math.huge
		for i = 0, 20 do
			local v = FocusFrame.updateLag(lag39, i * hold / 20, hold, false)
			t.expect(v <= last and v <= lag39).toBe(true)
			last = v
		end

		local function check(state: any, out: number, moving: boolean, now: number, walk: number): boolean
			return FocusFrame.updateFaceOk(
				state,
				out,
				moving,
				now,
				IceLogic.lagFor(walk),
				Trace.FACE_BEHIND,
				Trace.FACE_LAG_HOLD
			)
		end
		for _, size in { OWNER_BLOCK, Vector3.new(4, 4, 4), Vector3.new(12, 9, 10) } do
			local cf = CFrame.new(0, size.Y / 2, 0) * CFrame.Angles(0, 0.3, 0)
			for out1 = 1, 8 do
				-- a player standing `out1` studs before face 1 traces another face it stands behind
				local pos = FocusFrame.face(cf, size, 1).centre + FocusFrame.face(cf, size, 1).n * out1
				for j = 2, 4 do
					local out = FocusFrame.faceOffset(cf, size, pos, j)
					if out >= -Trace.FACE_BEHIND then
						continue -- beside the face's plane: the rev 69 slack takes it, lag or not
					end
					-- standing (never seen moving since the begin): no report of 2 s melts, at any walk speed
					local still = {}
					for i = 0, 30 do
						t.expect(check(still, out, false, i / 15, IceLogic.WALK_CAP)).toBe(false)
					end
					-- moving: only within the walk speed's lag of the plane, never further
					for _, walk in { 16, 39, 60 } do
						local moving = {}
						local within = out >= -(Trace.FACE_BEHIND + IceLogic.lagFor(walk))
						t.expect(check(moving, out, true, 0, walk)).toBe(within)
						t.expect(check({}, -(Trace.FACE_BEHIND + IceLogic.lagFor(walk)) - 0.01, true, 0, walk))
							.toBe(false)
						-- stopped: the allowance falls and is gone after the hold
						t.expect(check(moving, out, false, Trace.FACE_LAG_HOLD + 0.01, walk)).toBe(false)
					end
				end
				-- the face it stands before is always taken, standing or moving
				local out = FocusFrame.faceOffset(cf, size, pos, 1)
				t.expect(math.abs(out - out1) < 1e-6).toBe(true)
				t.expect(check({}, out, false, 0, 16)).toBe(true)
				t.expect(check({}, out, true, 0, 16)).toBe(true)
			end
		end
		-- settled: once seen standing before the face, walking behind its plane melts nothing (the begin
		-- that starts a new attempt starts the state over; Systems/Ice lagStart)
		local state: any = {}
		t.expect(check(state, 1.9, true, 0, 39)).toBe(true) -- walking to the thaw spot
		t.expect(state.settled).toBe(nil)
		t.expect(check(state, 1.9, false, 0.3, 39)).toBe(true) -- standing at the spot
		t.expect(state.settled).toBe(true)
		t.expect(check(state, -3, true, 0.4, 39)).toBe(false)
		t.expect(check(state, -1.5, true, 0.5, 39)).toBe(true) -- the rev 69 slack stays
		-- a moving player keeps the allowance only while the server sees it move
		local mover = {}
		t.expect(check(mover, -6, true, 0, 39)).toBe(true)
		t.expect(check(mover, -6, true, 1, 39)).toBe(true)
		t.expect(check(mover, -6, false, 1 + Trace.FACE_LAG_HOLD * 0.9, 39)).toBe(false) -- 2 + 0.98 < 6
		t.expect(check(mover, -2.5, false, 1 + Trace.FACE_LAG_HOLD * 0.9, 39)).toBe(true)
		t.expect(check(mover, -2.5, false, 1 + Trace.FACE_LAG_HOLD + 0.01, 39)).toBe(false)
	end)

	t.test("THAW focus frame: nearly square on to the face, from in front and a little above", function()
		cases(function(cf, case, side, aspect)
			local size = case.size
			local face = FocusFrame.face(cf, size)
			local root = FocusFrame.spot(face, side, 3)
			local cam = FocusFrame.camera(face, side, root, FOV, aspect)
			local pos = cam.Position
			t.expect((pos - face.centre):Dot(face.n) > 4).toBe(true) -- in front of the face
			t.expect(cam.LookVector.Y < 0).toBe(true) -- slightly from above
			-- the view's yaw off the face normal at most 20 degrees, its pitch at most 15
			local look = cam.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z).Unit
			local yaw = math.deg(math.acos(math.clamp(flatLook:Dot(-face.n), -1, 1)))
			t.expect(yaw <= 20).toBe(true)
			t.expect(math.deg(math.asin(-look.Y)) <= 15).toBe(true)
			t.expect(IceLogic.surfaceDistance(cf, size, pos) > 3).toBe(true) -- well clear of the block
			-- well clear of the character (third person, not over its head)
			local d = Vector3.new(pos.X - root.X, 0, pos.Z - root.Z).Magnitude
			t.expect(d > 6).toBe(true)
		end)
	end)

	t.test("THAW focus spot: beside the face, within reach, reached without walking through the block", function()
		for _, case in SIZES do
			local size = case.size
			for _, yaw in YAWS do
				Breath.take()
				local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
				local face = FocusFrame.face(cf, size)
				for _, side in { -1, 1 } do
					local spot, lookAt = FocusFrame.spot(face, side, 3)
					local d = IceLogic.surfaceDistance(cf, size, spot)
					t.expect(d >= 1.5 and d <= IceLogic.REACH).toBe(true)
					-- outside the face's horizontal span, in front of it, on its side
					local rel = spot - face.centre
					t.expect(math.abs(rel:Dot(face.u)) > face.hw + 1).toBe(true)
					t.expect(rel:Dot(face.n) >= 1.5).toBe(true)
					t.expect(FocusFrame.side(face, spot)).toBe(side)
					t.expect(math.abs(lookAt.Y - 3) < 1e-6).toBe(true)
				end
				-- from all round the block (in front, beside, behind): every leg stays clear of it and the
				-- walk ends at the spot on the side nearest to the start
				for k = 0, 15 do
					local a = k / 16 * 2 * math.pi
					local r = math.max(size.X, size.Z) / 2 + 4
					local from = Vector3.new(cf.Position.X + math.cos(a) * r, 3, cf.Position.Z + math.sin(a) * r)
					if IceLogic.surfaceDistance(cf, size, from) < 1 then
						continue
					end
					local side = FocusFrame.side(face, from)
					local path = FocusFrame.path(face, side, from)
					local at = from
					for _, goal in path do
						for i = 1, 20 do
							local p = at:Lerp(goal, i / 20)
							local flat = Vector3.new(p.X, cf.Position.Y, p.Z)
							t.expect(IceLogic.surfaceDistance(cf, size, flat) > 0.5).toBe(true)
						end
						at = goal
					end
					t.expect((path[#path] - FocusFrame.spot(face, side, 3)).Magnitude < 1e-6).toBe(true)
				end
			end
		end
	end)

	t.test("THAW owner 2026-12-04: the beam never starts inside the ice (nozzle clears the face)", function()
		-- "the beam comes out of the middle of the ice although I stand at the side": on the face's right
		-- side the heater hand is toward the ice, and every heater's nozzle was inside the block there.
		-- Owner 2026-12-04 later: the muzzle still touched a Medium face (Studio QA: 0.447 studs out at
		-- tier 12), so NOZZLE_CLEAR is 1.5. Every real heater (its Tip), every block size, yaw, trace
		-- face and approach direction.
		local reaches: { Vector2 } = { FocusFrame.reach(nil) }
		for tier = 1, #HeaterModels.recipes do
			local tip = HeaterModels.build(tier, Instance.new("Folder")):FindFirstChild("Tip")
			t.expect(tip ~= nil and tip:IsA("Attachment")).toBe(true)
			table.insert(reaches, FocusFrame.reach((tip :: Attachment).Position))
		end
		local checked, far = 0, 0
		for _, case in SIZES do
			local size = case.size
			for _, yaw in YAWS do
				Breath.take()
				local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
				for k = 1, 4 do
					local face = FocusFrame.face(cf, size, k)
					for _, reach in reaches do
						for j = 0, 11 do
							local a = j / 12 * 2 * math.pi
							local r = math.max(size.X, size.Z) / 2 + 4
							local from =
								Vector3.new(cf.Position.X + math.cos(a) * r, 3, cf.Position.Z + math.sin(a) * r)
							if IceLogic.surfaceDistance(cf, size, from) < 1 then
								continue
							end
							local side = FocusFrame.pickSide(face, from, reach)
							local spot, centre = FocusFrame.spot(face, side, 3)
							-- from the chosen side the nozzle clears the face by NOZZLE_CLEAR, facing the face
							-- centre or turned out from it by a few degrees at most
							local look = FocusFrame.aim(face, spot, reach)
							t.expect(FocusFrame.nozzleOut(face, spot, look, reach) >= FocusFrame.NOZZLE_CLEAR - 1e-3)
								.toBe(true)
							local a0 = (centre - spot) * Vector3.new(1, 0, 1)
							local a1 = (look - spot) * Vector3.new(1, 0, 1)
							t.expect(a0.Unit:Dot(a1.Unit) >= math.cos(math.rad(FocusFrame.TURN_MAX))).toBe(true)
							if side ~= FocusFrame.side(face, from) then
								far += 1
							end
							-- every leg of the walk stays clear of the block and ends at the spot
							local path = FocusFrame.path(face, side, from)
							local at = from
							for _, goal in path do
								for i = 1, 20 do
									local p = at:Lerp(goal, i / 20)
									local flatP = Vector3.new(p.X, cf.Position.Y, p.Z)
									t.expect(IceLogic.surfaceDistance(cf, size, flatP) > 0.5).toBe(true)
								end
								at = goal
							end
							t.expect((path[#path] - spot).Magnitude < 1e-3).toBe(true)
							checked += 1
						end
						-- a walk that ended on the other side: the turn, else the step back that
						-- BeamController takes (audit #5), keeps the nozzle out by LIVE_CLEAR
						for _, side in { -1, 1 } do
							local plain = FocusFrame.spot(face, side, 3)
							local out = FocusFrame.nozzleOut(face, plain, FocusFrame.aim(face, plain, reach), reach)
							if out < FocusFrame.LIVE_CLEAR then
								local back = plain + flatN(face) * (FocusFrame.NOZZLE_CLEAR - out + 0.3)
								out = FocusFrame.nozzleOut(face, back, FocusFrame.aim(face, back, reach), reach)
							end
							t.expect(out >= FocusFrame.LIVE_CLEAR).toBe(true)
						end
					end
				end
			end
		end
		t.expect(checked > 0).toBe(true)
		-- the hand side really is one side: about half of the approaches walk to the other one
		t.expect(far > 0 and far < checked).toBe(true)
		-- without a heater the nearest side, as before
		local face = FocusFrame.face(CFrame.new(0, 2, 0), Vector3.new(8, 4, 6))
		t.expect(FocusFrame.pickSide(face, face.centre + face.u * 3 + face.n * 4, nil)).toBe(1)
		t.expect(FocusFrame.pickSide(face, face.centre - face.u * 3 + face.n * 4, nil)).toBe(-1)
	end)

	t.test("audit #5 the live nozzle: measured in front of the face; blocked short, the stance recovers", function()
		-- Codex audit 2026-12-04 #5: a prop that stops the walk short left the estimated aim to place the
		-- nozzle, and the beam was drawn from the live Tip even when it sat in the ice. BeamController now
		-- measures the live Tip (tipOut, reachOf): no beam under TIP_MIN, a turn with the measured
		-- nozzle, then a step back from the face.
		local cf = CFrame.new(5, 2, -8) * CFrame.Angles(0, 0.6, 0)
		local size = Vector3.new(6, 4, 5)
		local face = FocusFrame.face(cf, size, 1)
		local n = face.n * Vector3.new(1, 0, 1)
		-- tipOut: studs in front of the face plane, level
		t.expect(math.abs(FocusFrame.tipOut(face, face.centre + n.Unit * 0.7 + Vector3.new(0, 3, 0)) - 0.7) < 1e-4)
			.toBe(true)
		t.expect(FocusFrame.tipOut(face, face.centre - n.Unit * 0.3) < FocusFrame.TIP_MIN).toBe(true)
		-- reachOf undoes reach: the nozzle placed from a measured offset is where it was measured
		for _, yaw in { 0, 0.9, -2.2 } do
			local root = CFrame.new(face.centre + n.Unit * 1.1 + face.u * 2) * CFrame.Angles(0, yaw, 0)
			local tipWorld = root * Vector3.new(1.4, 0.5, -2.1)
			local reach = FocusFrame.reachOf(root, tipWorld)
			local look = root.Position + root.LookVector * 10
			local est = FocusFrame.nozzleOut(face, root.Position, look, reach)
			t.expect(math.abs(est - FocusFrame.tipOut(face, tipWorld)) < 1e-4).toBe(true)
		end
		-- blocked 1.1 studs from the face on the hand side (the spot is FRONT 1.8): facing the centre the
		-- nozzle is in the ice; the turn with the measured nozzle, else the step back that settle takes,
		-- puts it out
		local reach = FocusFrame.reach(Vector3.new(0, 0, -1.2))
		for _, side in { -1, 1 } do
			local short = face.centre + n.Unit * 1.1 + face.u * side * (face.hw + 0.4)
			local out = FocusFrame.nozzleOut(face, short, FocusFrame.aim(face, short, reach), reach)
			if out < FocusFrame.NOZZLE_CLEAR * 0.5 then
				local back = short + n.Unit * (FocusFrame.NOZZLE_CLEAR - out + 0.3)
				out = FocusFrame.nozzleOut(face, back, FocusFrame.aim(face, back, reach), reach)
			end
			t.expect(out >= FocusFrame.TIP_MIN).toBe(true)
		end
	end)

	t.test("QA 2026-12-05 the nozzle stays LIVE_CLEAR out through a swaying trace, turning out smoothly", function()
		-- Studio full-matrix QA: during a trace the live nozzle came to 0.76 studs (Rare Small) and 0.92
		-- (Epic Medium) against LIVE_CLEAR 1.2; the stance had checked it once, after the turn. The pose
		-- here sways the held heater (a twist of the arm round the root, in and out along it, side to
		-- side) and lets the root drift towards the face; FocusFrame.keep runs every frame as
		-- BeamController's settle does.
		local reaches: { Vector2 } = { FocusFrame.reach(nil) }
		for _, tier in { 1, 6, #HeaterModels.recipes } do
			local tip = HeaterModels.build(tier, Instance.new("Folder")):FindFirstChild("Tip") :: Attachment
			table.insert(reaches, FocusFrame.reach(tip.Position))
		end
		local dt = 1 / 60
		local worstWith, worstWithout, runs, turnedMax = math.huge, math.huge, 0, 0
		for _, case in SIZES do
			if case.cls ~= "small" and case.cls ~= "medium" and case.cls ~= "large" then
				continue
			end
			local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			for _, k in { 1, 2 } do
				Breath.take()
				local face = FocusFrame.face(cf, case.size, k)
				local n = flatN(face)
				for _, side in { -1, 1 } do
					local spot = FocusFrame.spot(face, side, 3)
					for _, reach in reaches do
						-- the planned stance (pickSide/aim give NOZZLE_CLEAR for the still pose)
						local function pose(time: number): Vector2
							local a = math.rad(14) * math.sin(time * 2.5)
							local r = reach + Vector2.new(0.4 * math.sin(time * 1.9 + 1), 0.25 * math.sin(time * 3.1))
							return Vector2.new(
								r.X * math.cos(a) - r.Y * math.sin(a),
								r.X * math.sin(a) + r.Y * math.cos(a)
							)
						end
						local function run(keep: boolean): (number, number)
							local root = CFrame.lookAt(spot, FocusFrame.aim(face, spot, reach))
							local keeper = FocusFrame.keeper()
							local low, lastTurn, lastSpeed, turned = math.huge, 0, 0, 0
							for frame = 1, 480 do
								local time = frame * dt
								-- the root drifts 0.25 studs towards the face over the first 3 s
								local drift = -n * 0.25 * math.min(1, time / 3)
								local r = pose(time)
								local at = CFrame.new(spot + drift) * root.Rotation
								local tip = at.Position + at.LookVector * r.X + at.RightVector * r.Y
								low = math.min(low, FocusFrame.tipOut(face, tip))
								if keep then
									local turn, back = FocusFrame.keep(keeper, face, at, tip, dt)
									t.expect(back).toBe(0) -- the turn is enough for every heater here
									-- outwards only, never faster than KEEP_RATE, the speed eased
									t.expect(turn * keeper.sign >= 0).toBe(true)
									t.expect(math.abs(turn) <= FocusFrame.KEEP_RATE * dt + 1e-9).toBe(true)
									local speed = math.abs(turn) / dt
									t.expect(speed - lastSpeed <= FocusFrame.KEEP_ACCEL * dt + 1e-6).toBe(true)
									lastSpeed, lastTurn = speed, turn
									turned += math.abs(turn)
									root = CFrame.new(root.Position) * CFrame.Angles(0, turn, 0) * root.Rotation
								end
							end
							local _ = lastTurn
							return low, turned
						end
						local without = run(false)
						local with, turned = run(true)
						worstWithout = math.min(worstWithout, without)
						worstWith = math.min(worstWith, with)
						turnedMax = math.max(turnedMax, turned)
						t.expect(turned <= FocusFrame.KEEP_MAX + 1e-6).toBe(true)
						runs += 1
					end
				end
			end
		end
		t.expect(runs > 0).toBe(true)
		-- the pose reproduces the QA defect without the keeper; with it the nozzle never comes nearer
		-- than LIVE_CLEAR
		t.expect(worstWithout < 1).toBe(true)
		t.expect(worstWith >= FocusFrame.LIVE_CLEAR).toBe(true)
		print(
			string.format(
				"[keep] %d stances, sway + drift: nearest nozzle %.2f studs without the keeper, %.2f with it; most turned out %.1f deg",
				runs,
				worstWithout,
				worstWith,
				math.deg(turnedMax)
			)
		)
		-- a still pose that is already clear: no turn at all
		local face = FocusFrame.face(CFrame.new(0, 2, 0), Vector3.new(6, 4, 6))
		local spot = FocusFrame.spot(face, -1, 3)
		local reach = FocusFrame.reach(nil)
		local root = CFrame.lookAt(spot, FocusFrame.aim(face, spot, reach))
		local tip = root.Position + root.LookVector * reach.X + root.RightVector * reach.Y
		t.expect(FocusFrame.tipOut(face, tip) >= FocusFrame.KEEP_WANT).toBe(true)
		local keeper = FocusFrame.keeper()
		for _ = 1, 120 do
			local turn, back = FocusFrame.keep(keeper, face, root, tip, dt)
			t.expect(turn).toBe(0)
			t.expect(back).toBe(0)
		end
		-- a pose that no turn can clear (pushed against the face, facing into it): one step back, once
		local front = face.centre + flatN(face) * 0.3 + face.u * (face.hw - 1)
		local pushed = CFrame.lookAt(front, front - flatN(face))
		local deep = pushed.Position + pushed.LookVector * 3 + pushed.RightVector * 1.4
		keeper = FocusFrame.keeper()
		local asked = 0
		for _ = 1, 60 do
			local _, back = FocusFrame.keep(keeper, face, pushed, deep, dt)
			if back > 0 then
				asked += 1
			end
		end
		t.expect(asked).toBe(1)
	end)

	t.test("QA 2026-12-05 P3 the heater and arm over the traced line are found; lines beyond them are not", function()
		-- Studio full-matrix QA: on a wide face the heater and the arm covered the leftmost line. The
		-- stance cannot move them clear (FRONT / SIDE break the framing above), so BeamController fades
		-- them while they cover the beam's point or the line under it (FocusFrame.covers)
		t.expect(FocusFrame.HELD_FADE >= 0.5 and FocusFrame.HELD_FADE <= 0.85).toBe(true) -- a ghost, not gone
		local reaches: { Vector2 } = { FocusFrame.reach(nil) }
		for _, tier in { 1, 6, #HeaterModels.recipes } do
			local tip = HeaterModels.build(tier, Instance.new("Folder")):FindFirstChild("Tip") :: Attachment
			table.insert(reaches, FocusFrame.reach(tip.Position))
		end
		local views = {
			{ aspect = 16 / 9, margin = FocusFrame.MARGIN },
			{ aspect = PHONE_W / PHONE_H, margin = FocusFrame.TOUCH_MARGIN },
		}
		local stances, nearCovered, farChecked = 0, 0, 0
		for _, case in SIZES do
			local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			for k = 1, 2 do
				Breath.take()
				local face = FocusFrame.face(cf, case.size, k)
				for _, side in { -1, 1 } do
					for _, view in views do
						for _, reach in reaches do
							local spot = FocusFrame.spot(face, side, 3)
							local aim = FocusFrame.aim(face, spot, reach)
							local root = CFrame.lookAt(spot, Vector3.new(aim.X, spot.Y, aim.Z))
							local cam = FocusFrame.camera(face, side, spot, FOV, view.aspect, nil, nil, view.margin)
							-- the R15 tool-hold pose: shoulder, the hand on the Handle, the nozzle
							local shoulder = root.Position + root.RightVector + Vector3.yAxis * 0.6
							local hand = root.Position
								+ root.LookVector * FocusFrame.HAND_FORWARD
								+ root.RightVector * FocusFrame.HAND_RIGHT
							local tip = root.Position + root.LookVector * reach.X + root.RightVector * reach.Y
							local segs = { { shoulder, hand }, { hand, tip } }
							local function line(inset: number): { Vector3 }
								local pts = {}
								for j = -6, 6 do
									local at = face.u * side * (face.hw - inset) + face.v * (j / 6) * face.hh * 0.9
									table.insert(pts, face.centre + at + face.n * 0.085)
								end
								return pts
							end
							stances += 1
							-- a line along the near edge (the leftmost on the left side)
							if FocusFrame.covers(cam, FOV, segs, FocusFrame.HELD_RADIUS, line(0.3)) then
								nearCovered += 1
							end
							-- a wide face: its far half is never under them (no fade while tracing there)
							if face.hw >= 4 then
								farChecked += 1
								t.expect(FocusFrame.covers(cam, FOV, segs, FocusFrame.HELD_RADIUS, line(face.hw * 1.1)))
									.toBe(false)
							end
							-- the same segments behind the line (pushed through the face) cover nothing
							local behind = {}
							for i, s in segs do
								behind[i] = { s[1] - face.n * 12, s[2] - face.n * 12 }
							end
							t.expect(FocusFrame.covers(cam, FOV, behind, FocusFrame.HELD_RADIUS, line(0.3))).toBe(false)
						end
					end
				end
			end
		end
		print(
			string.format(
				"[held] %d stances: the near-edge line under the heater or arm in %d; far half of %d wide-face stances clear",
				stances,
				nearCovered,
				farChecked
			)
		)
		t.expect(nearCovered > 0).toBe(true) -- the QA defect is reproduced, so the fade engages
		t.expect(farChecked > 0).toBe(true)
		-- a point right under the middle of the heater on screen is covered; one beside it is not
		local cam = CFrame.lookAt(Vector3.new(0, 0, 10), Vector3.zero)
		local seg = { { Vector3.new(-1, 0, 2), Vector3.new(1, 0, 2) } }
		t.expect(FocusFrame.covers(cam, FOV, seg, 0.35, { Vector3.new(0, 0, 0) })).toBe(true)
		t.expect(FocusFrame.covers(cam, FOV, seg, 0.35, { Vector3.new(0, 3, 0) })).toBe(false)
	end)

	t.test("THAW reach: from the block's surface; start within REACH, keep within REACH_KEEP", function()
		local cf = CFrame.new(0, 2, 0) * CFrame.Angles(0, 0.7, 0)
		local size = Vector3.new(16, 4, 6) -- a wide block: its centre is far from its ends
		t.expect(IceLogic.surfaceDistance(cf, size, cf.Position)).toBe(0)
		t.expect(IceLogic.surfaceDistance(cf, size, cf * Vector3.new(0, 0, 3 + 5)) - 5 < 1e-9).toBe(true)
		t.expect(math.abs(IceLogic.surfaceDistance(cf, size, cf * Vector3.new(8 + 3, 2 + 4, 0)) - 5) < 1e-9).toBe(true)
		-- beside the end of a wide block: near its surface though 15 studs from its centre
		local nearEnd = cf * Vector3.new(8 + 7, 0, 0)
		t.expect(IceLogic.inReach(cf, size, nearEnd, false)).toBe(true)
		-- in front of the middle at 12 studs from the surface: not to start, still to keep going
		local front = cf * Vector3.new(0, 0, 3 + 12)
		t.expect(IceLogic.inReach(cf, size, front, false)).toBe(false)
		t.expect(IceLogic.inReach(cf, size, front, true)).toBe(true)
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 17), true)).toBe(false)
		-- the server's slack
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 9.5), false, IceLogic.REACH_SLACK)).toBe(true)
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 10.5), false, IceLogic.REACH_SLACK)).toBe(false)
		-- the old centre reach (40 + half the diagonal) let a player thaw from 40+ studs away
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 40), true, IceLogic.REACH_SLACK)).toBe(false)
		-- 2026-12-06: the slack grows with the walk speed (a click on arrival at walk 28 is not "too far")
		t.expect(IceLogic.slackFor(nil)).toBe(IceLogic.REACH_SLACK)
		t.expect(IceLogic.slackFor(0 / 0)).toBe(IceLogic.REACH_SLACK)
		t.expect(IceLogic.slackFor(28)).toBe(IceLogic.REACH_SLACK + 28 * IceLogic.LAG_ALLOW)
		t.expect(IceLogic.slackFor(1e9)).toBe(IceLogic.REACH_SLACK + IceLogic.WALK_CAP * IceLogic.LAG_ALLOW)
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 14), false, IceLogic.slackFor(28))).toBe(true)
		t.expect(IceLogic.inReach(cf, size, cf * Vector3.new(0, 0, 3 + 18), false, IceLogic.slackFor(28))).toBe(false)
	end)

	t.test(
		"view guard (owner 2026-12-04): a box between the camera and the face is caught, one beside it is not",
		function()
			local cf = CFrame.new(0, 2, 0) -- a 6 x 4 x 4 block facing -Z (LookVector)
			local face = FocusFrame.face(cf, Vector3.new(6, 4, 4))
			local pts = FocusFrame.viewPoints(face)
			t.expect(#pts).toBe(9)
			for _, p in pts do
				-- every point is on the face's front, inside its span
				local lp = cf:PointToObjectSpace(p)
				t.expect(math.abs(lp.X) <= 3 and math.abs(lp.Y) <= 2 and lp.Z < -2).toBe(true)
			end
			local eye = Vector3.new(0, 4, -14)
			local function blocks(boxCf: CFrame, size: Vector3): boolean
				for _, p in pts do
					if FocusFrame.segmentHitsBox(eye, p, boxCf, size / 2) then
						return true
					end
				end
				return false
			end
			local pet = Vector3.new(3, 4, 3)
			t.expect(blocks(CFrame.new(0, 2.5, -7), pet)).toBe(true) -- right in front of the face
			t.expect(blocks(CFrame.new(1.5, 2.5, -9) * CFrame.Angles(0, 0.7, 0), pet)).toBe(true) -- turned, off-centre
			t.expect(blocks(CFrame.new(9, 2.5, -7), pet)).toBe(false) -- beside the view
			t.expect(blocks(CFrame.new(0, 2.5, -18), pet)).toBe(false) -- behind the camera
			t.expect(blocks(CFrame.new(0, 2.5, 6), pet)).toBe(false) -- behind the block
		end
	)
	t.test("TRC-02 gate P2, P3: billboards over the face and props on a sight line are found; others not", function()
		-- Studio on a 667 x 375 phone: another block's name tag sat over the traced face (UI/BandClear
		-- hides billboards whose screen box overlaps it) and a pen's name sign stood in front of it
		-- (UI/FocusClear fades props on a sight line; the ground, a curb and the block never count)
		local view = Vector2.new(667, 375)
		local function closeV(x: Vector2, y: Vector2, eps: number): boolean
			return (x - y).Magnitude <= eps
		end
		local cf = CFrame.new(0, 2, 0) -- a 6 x 4 x 4 block on the ground (top at 0), facing -Z
		local face = FocusFrame.face(cf, Vector3.new(6, 4, 4))
		local eye = Vector3.new(0, 4, -14)
		local cam = CFrame.lookAt(eye, face.centre)
		local flo, fhi = FocusFrame.pxRect(cam, FOV, view, FocusFrame.facePoints(face))
		t.expect(flo ~= nil and fhi ~= nil).toBe(true)
		local function over(at: Vector3, size: UDim2, sizeOffset: Vector2?): boolean
			local lo, hi = FocusFrame.boardBox(cam, FOV, view, at, Vector3.zero, size, sizeOffset or Vector2.zero)
			return lo ~= nil
				and hi ~= nil
				and lo.X < (fhi :: Vector2).X
				and hi.X > (flo :: Vector2).X
				and lo.Y < (fhi :: Vector2).Y
				and hi.Y > (flo :: Vector2).Y
		end
		local tag = UDim2.fromOffset(160, 48)
		t.expect(over(Vector3.new(1, 2.5, 3), tag)).toBe(true) -- a block's tag behind the face, on it
		t.expect(over(Vector3.new(0, 3, -6), tag)).toBe(true) -- in front of it
		t.expect(over(Vector3.new(14, 2, -2), tag)).toBe(false) -- beside the view
		t.expect(over(Vector3.new(0, 2, -20), tag)).toBe(false) -- behind the camera
		-- the box itself: centred on the projected point, Offset in px, Scale in studs at its depth,
		-- SizeOffset a share of its own size (+Y up)
		local at = eye + cam.LookVector * 10
		local lo, hi = FocusFrame.boardBox(cam, FOV, view, at, Vector3.zero, UDim2.fromOffset(100, 40), Vector2.zero)
		t.expect(closeV((lo :: Vector2):Lerp(hi :: Vector2, 0.5), view / 2, 1e-6)).toBe(true)
		t.expect(closeV((hi :: Vector2) - (lo :: Vector2), Vector2.new(100, 40), 1e-6)).toBe(true)
		local k = view.Y / (2 * math.tan(math.rad(FOV) / 2) * 10)
		lo, hi = FocusFrame.boardBox(cam, FOV, view, at, Vector3.zero, UDim2.fromScale(2, 1), Vector2.new(0, 0.5))
		t.expect(closeV((hi :: Vector2) - (lo :: Vector2), Vector2.new(2 * k, k), 1e-3)).toBe(true)
		t.expect(math.abs((lo :: Vector2).Y + k / 2 - (view.Y / 2 - k / 2)) < 1e-3).toBe(true)
		-- props: the pen sign in front of the face is one and is on a sight line; the ground, a curb, the
		-- block and its pet are not props
		local sign, signSize = CFrame.new(2, 1.5, -6), Vector3.new(8, 3.2, 0.8)
		t.expect(FocusFrame.isProp(face, sign, signSize / 2, 0.3)).toBe(true)
		local seen = false
		for _, p in FocusFrame.viewPoints(face) do
			seen = seen or FocusFrame.segmentHitsBox(eye, p, sign, signSize / 2)
		end
		t.expect(seen).toBe(true)
		t.expect(FocusFrame.isProp(face, CFrame.new(0, -0.5, 0), Vector3.new(20, 1, 20) / 2, 0.3)).toBe(false)
		t.expect(FocusFrame.isProp(face, CFrame.new(0, 0.1, -5), Vector3.new(4, 0.2, 1) / 2, 0.3)).toBe(false)
		t.expect(FocusFrame.isProp(face, cf, Vector3.new(6, 4, 4) / 2, 0.3)).toBe(false)
		t.expect(FocusFrame.isProp(face, CFrame.new(0.5, 1.5, 0.5), Vector3.new(1.5, 1.5, 1.5) / 2, 0.3)).toBe(false)
		-- a turned prop: its reach over the ground counts its rotation
		local tilted = CFrame.new(3, 0.1, -6) * CFrame.Angles(0, 0, math.rad(60))
		t.expect(FocusFrame.isProp(face, tilted, Vector3.new(2, 0.2, 0.5) / 2, 0.3)).toBe(true)
	end)

	t.test(
		"rev 115 thin cracks: every line drawn in proportion (at least MIN_PX) on a 667 x 375 phone, the hit corridor at least HIT_PX",
		function()
			-- Owner 2026-12-05 (rev 105): "it's hard to hit the cracks; make every crack wider"; then (rev
			-- 115, docs/notes/OWNER-LOOK-FIXES.md): "the lines are far too wide and not in proportion". Rev
			-- 115 draws one width per layer, Config/Trace THICK of the face (at least MIN_PX on screen at the
			-- thinnest drawn line's px per unit, never wider than the contact: FocusFrame.lineUnits, as
			-- BeamController drawnThick); the corridor reaches past the drawn edge by TOL_PX x zone, or up to
			-- half of HIT_PX from the centre where the line is drawn thinner (x the sample's px per unit over
			-- the layer's). Here: every block size, both face shapes, block yaws, both sides; every layer of
			-- each rarity's layout, every zone's contact factor; three points per segment.
			local W, H = 667, 375
			local aspect = W / H
			local tv = math.tan(math.rad(FOV) / 2)
			local m = FocusFrame.margin(0.61, true)
			local low, lowPpu, n, beyond = math.huge, math.huge, 0, 0
			local past, ratio, drawnPx = {}, {}, {}
			for ci, case in SIZES do
				local cls = IceClasses.get(case.cls)
				local layouts = {}
				for ri, r in Rarities.list do
					Breath.take()
					if (cls.weights[ri] or 0) > 0 then
						table.insert(layouts, IceLogic.layout(r.id, ci * 7919 + 31 + ri, case.cls, case.biome))
					end
				end
				for _, yaw in { 0, 0.45, 2.1 } do
					local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
					for _, k in { 1, 2 } do
						local face = FocusFrame.face(cf, case.size, k)
						local spu = math.max(face.hw, face.hh) / 2 -- studs per screen-consistent unit
						for _, side in { -1, 1 } do
							local root = FocusFrame.spot(face, side, 3)
							local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, m)
							local nominal = H / (2 * tv * (cam.Position - face.centre).Magnitude) * spu
							for _, layers in layouts do
								for _, layout in layers do
									local lines = {}
									for _, seam in layout do
										table.insert(lines, seam.points)
									end
									-- the contact: with the thinnest line's px per unit, clamped to the server's bound
									local ppu = math.min(nominal, FocusFrame.thinPx(cam, FOV, H, face, lines) * spu)
									lowPpu = math.min(lowPpu, ppu)
									for _, zone in { 0.92, 1, 1.15 } do
										local contact = math.min(
											TraceLogic.contact(Trace.THICK, ppu, zone),
											TraceLogic.serverContact(Trace.THICK, zone)
										)
										-- one width for the layer, in screen-consistent units
										local units = FocusFrame.lineUnits(
											Trace.THICK,
											ppu,
											Trace.MIN_PX,
											contact,
											Trace.DRAWN_MAX
										)
										t.expect(units <= 2 * contact + 1e-9).toBe(true)
										-- rev 69's corridor for its thinnest (most common) line: 0.07 units, 8 px floor
										local oldContact = math.max(0.07, 8 / math.max(ppu, Trace.PX_MIN)) / 2
											+ Trace.TOL_PX * zone / math.max(ppu, Trace.PX_MIN)
										for _, pts in lines do
											for i = 2, #pts do
												local dir = pts[i] - pts[i - 1]
												for _, at in { 0, 0.5, 1 } do
													local here = FocusFrame.acrossPx(
														cam,
														FOV,
														H,
														face,
														pts[i - 1]:Lerp(pts[i], at),
														dir
													) * spu
													local px = units * here
													low = math.min(low, px)
													table.insert(drawnPx, px)
													local over = (2 * contact * here - px) / 2
													table.insert(past, over)
													local allowed =
														math.max(Trace.TOL_PX * zone, (Trace.HIT_PX - units * ppu) / 2)
													if over > allowed * here / ppu + 1e-6 then
														beyond += 1
													end
													table.insert(ratio, contact / oldContact)
													n += 1
												end
											end
										end
									end
								end
							end
						end
					end
				end
			end
			table.sort(past)
			table.sort(ratio)
			table.sort(drawnPx)
			t.expect(n > 0).toBe(true)
			-- at least MIN_PX everywhere (rev 69: 8 px, Studio 6.9 px before TRC-02's floor); rev 125: MIN_PX 7,
			-- but at most DRAWN_MAX (the gap between lines), so at the fewest px per unit a little under it
			t.expect(low >= math.min(Trace.MIN_PX, Trace.DRAWN_MAX * lowPpu) - 0.05).toBe(true)
			t.expect(low > 5).toBe(true) -- thicker than rev 115's 5 px floor
			-- thin: rev 105 drew at least 22 px here (median 24-25 px); rev 115 under 9 px on this phone
			t.expect(drawnPx[math.ceil(#drawnPx / 2)] <= 9).toBe(true)
			-- the corridor reaches past the drawn edge by TOL_PX x zone, or to HIT_PX / 2 from the centre,
			-- no more (round 4 drew the near side narrower than its corridor: up to 5.5 px past the edge)
			t.expect(beyond).toBe(0)
			-- never narrower than rev 69's corridor (8 px + TOL), the hit is as easy as before rev 105
			t.expect(ratio[1] >= 1).toBe(true)
			print(
				string.format(
					"  rev 115 at 667 x 375: drawn line min %.2f px, median %.2f px, most %.2f px (fewest px per unit %.1f); past the edge median %.2f px, most %.2f px; corridor vs rev 69 min %.2f x, median %.2f x",
					low,
					drawnPx[math.ceil(#drawnPx / 2)],
					drawnPx[#drawnPx],
					lowPpu,
					past[math.ceil(#past / 2)],
					past[#past],
					ratio[1],
					ratio[math.ceil(#ratio / 2)]
				)
			)
		end
	)

	-- Round 5 S1 (Studio gate after round 4, HIGH): the sanctum's terraces as world/Landmarks.luau builds
	-- them (BUILDERS.sanctum: Terrace i 80 - 14i by 4 by 52 - 9i, base 4i, centred at z = -2i; Trim i
	-- 0.4 wider and deeper, 0.5 tall, base 4i + 3.56), the landmark at the origin.
	local function terraces(): { any }
		local out = {}
		for i = 0, 4 do
			local w, d, y = 80 - i * 14, 52 - i * 9, i * 4
			table.insert(
				out,
				{ name = `Terrace{i}`, cf = CFrame.new(0, y + 2, -i * 2), half = Vector3.new(w, 4, d) / 2 }
			)
			table.insert(out, {
				name = `Trim{i}`,
				cf = CFrame.new(0, y + 3.56 + 0.25, -i * 2),
				half = Vector3.new(w + 0.4, 0.5, d + 0.4) / 2,
			})
		end
		return out
	end
	local function inside(p: Vector3, b: any, pad: number): boolean
		local l = b.cf:PointToObjectSpace(p)
		return math.abs(l.X) <= b.half.X + pad and math.abs(l.Y) <= b.half.Y + pad and math.abs(l.Z) <= b.half.Z + pad
	end

	t.test(
		"round 5 S1: in the sanctum the focus camera rises over the terraces; what still hides the face fades",
		function()
			local world = terraces()
			local core = IceClasses.get("core")
			local phone = { aspect = 667 / 375, margin = FocusFrame.margin(0.55, true) }
			local desk = { aspect = 16 / 9, margin = FocusFrame.MARGIN }
			local n, wasBlocked, wasInside, raised = 0, 0, 0, 0
			for _, sz in core.size do
				local size = IceLogic.blockSize("sanctum", sz)
				-- a Divine Core on terrace 1's side band (top 8.06), its trace face toward terrace 2's riser
				-- (x = +-26) 0.5 to 4 studs away; the player on terrace 2 (the Studio repro) or on terrace 1
				for _, mirror in { 1, -1 } do
					Breath.take()
					for _, gap in { 0.5, 2, 4 } do
						local x = mirror * (26 + gap + size.X / 2)
						local cf = CFrame.new(x, 8.06 + size.Y / 2, 0) * CFrame.Angles(0, math.rad(90 * mirror), 0)
						local face = FocusFrame.face(cf, size, 1)
						t.expect(face.n.X * mirror < -0.99).toBe(true) -- facing the terraces that rise behind the camera
						-- the camera's solids, as BeamController picks them (a side of SOLID_MIN or more, not the
						-- terrace under the block)
						local solids = {}
						for _, b in world do
							if
								math.max(b.half.X, b.half.Y, b.half.Z) * 2 >= FocusFrame.SOLID_MIN
								and FocusFrame.isProp(face, b.cf, b.half, 0.3)
							then
								table.insert(solids, b)
							end
						end
						for _, rootY in { 8.06 + 3, 12.06 + 3 } do
							for _, side in { -1, 1 } do
								for _, view in { phone, desk } do
									n += 1
									local root = FocusFrame.spot(face, side, rootY)
									local plain =
										FocusFrame.camera(face, side, root, FOV, view.aspect, nil, nil, view.margin)
									local plainN = FocusFrame.hidden(plain.Position, face, solids)
									local cam, left = FocusFrame.unblocked(
										face,
										side,
										root,
										FOV,
										view.aspect,
										nil,
										nil,
										view.margin,
										solids
									)
									t.expect(left <= plainN).toBe(true)
									t.expect(left).toBe(FocusFrame.hidden(cam.Position, face, solids))
									if plainN > 0 then
										wasBlocked += 1
									end
									if plainN > 9 then
										wasInside += 1
									end
									-- never inside the world's geometry (the Studio repro: 0.7 studs from Trim4)
									for _, b in world do
										t.expect(inside(cam.Position, b, FocusFrame.EYE_PAD)).toBe(false)
									end
									-- every framing rule holds at the pitch it took: the face whole inside the margins,
									-- its shorter side at least FACE_MIN, the look down at most PITCH_MAX
									local pitch = math.asin(-cam.LookVector.Y)
									t.expect(pitch >= FocusFrame.PITCH - 1e-6 and pitch <= FocusFrame.PITCH_MAX + 1e-6)
										.toBe(true)
									if pitch > FocusFrame.PITCH + 1e-3 then
										raised += 1
									end
									local m = view.margin
									local lo, hi = FocusFrame.rect(cam, FOV, view.aspect, corners(face))
									t.expect(lo ~= nil and hi ~= nil).toBe(true)
									local flo, fhi = lo :: Vector2, hi :: Vector2
									t.expect(flo.X >= -1 + m.left - 0.02 and fhi.X <= 1 - m.right + 0.02).toBe(true)
									t.expect(flo.Y >= -1 + m.bottom - 0.02 and fhi.Y <= 1 - m.top + 0.02).toBe(true)
									t.expect(
										FocusFrame.faceShare(cam, FOV, view.aspect, face) >= FocusFrame.FACE_MIN - 0.01
									)
										.toBe(true)
									-- whatever still lies on a sight line to the face fades (UI/FocusClear: any part
									-- FocusFrame.isProp takes, of any size since round 5): nothing opaque stays over it
									for _, p in FocusFrame.viewPoints(face) do
										for _, b in world do
											if FocusFrame.segmentHitsBox(cam.Position, p, b.cf, b.half) then
												t.expect(FocusFrame.isProp(face, b.cf, b.half, 0.3)).toBe(true)
											end
										end
									end
								end
							end
						end
					end
				end
			end
			t.expect(n).toBe(#core.size * 2 * 3 * 2 * 2 * 2)
			-- the fixture is the failing geometry: the round 4 framing was blocked in every case and had the eye
			-- inside a terrace in some; the camera rose in some
			t.expect(wasBlocked).toBe(n)
			t.expect(wasInside > 0).toBe(true)
			t.expect(raised > 0).toBe(true)
			-- the terrace under the block never fades (the ground), the riser in front of the face does
			local face = FocusFrame.face(
				CFrame.new(26.5 + 5, 8.06 + 5, 0) * CFrame.Angles(0, math.rad(90), 0),
				Vector3.new(10, 10, 10),
				1
			)
			t.expect(FocusFrame.isProp(face, world[3].cf, world[3].half, 0.3)).toBe(false) -- Terrace1
			t.expect(FocusFrame.isProp(face, world[5].cf, world[5].half, 0.3)).toBe(true) -- Terrace2
			-- nothing in the way: the usual framing, unchanged
			local cf = CFrame.new(20, 3, -30)
			local flatFace = FocusFrame.face(cf, Vector3.new(6, 6, 6), 1)
			local root = FocusFrame.spot(flatFace, 1, 3)
			local base = FocusFrame.camera(flatFace, 1, root, FOV, 16 / 9)
			local same, none = FocusFrame.unblocked(flatFace, 1, root, FOV, 16 / 9, nil, nil, nil, {})
			t.expect(same).toBe(base)
			t.expect(none).toBe(0)
			local far = { { cf = CFrame.new(400, 0, 400), half = Vector3.new(30, 30, 30) } }
			t.expect((FocusFrame.unblocked(flatFace, 1, root, FOV, 16 / 9, nil, nil, nil, far))).toBe(base)
		end
	)

	t.test("round 5 S2: the character's parts over the face or its lines are found; the others are not", function()
		-- a Divine Core in the sanctum on a 667 x 375 phone with the touch margins, the character on the
		-- left; an R15-sized rig facing the face centre, at the planned spot and stopped short toward the
		-- face (the Studio repro: the lower-left corner covered, 2 px from a line; a walk blocked 3 studs
		-- or more short puts the body over the face's corner)
		local size = IceLogic.blockSize("sanctum", IceClasses.get("core").size[2])
		local cf = CFrame.new(0, size.Y / 2, 0)
		local face = FocusFrame.face(cf, size, 1)
		local aspect, m = 667 / 375, FocusFrame.margin(0.55, true)
		local side = -1
		local spot = FocusFrame.spot(face, side, 3)
		local cam = FocusFrame.camera(face, side, spot, FOV, aspect, nil, nil, m)
		local layout = IceLogic.layout("divine", 23, "core", "sanctum")
		local pts = FocusFrame.viewPoints(face, 0.95)
		for _, seam in IceLogic.flat(layout) do
			for _, p in seam.points do
				table.insert(pts, FocusFrame.toWorld(face, p, 0.085))
			end
		end
		local function rig(root: Vector3): { any }
			local look = CFrame.lookAt(root, FocusFrame.aim(face, root))
			local function box(name: string, at: Vector3, sz: Vector3): any
				return { name = name, cf = look * CFrame.new(at), half = sz / 2 }
			end
			return {
				box("Head", Vector3.new(0, 1.5, 0), Vector3.new(1.2, 1.2, 1.2)),
				box("UpperTorso", Vector3.new(0, 0.4, 0), Vector3.new(2, 1.6, 1)),
				box("LowerTorso", Vector3.new(0, -0.6, 0), Vector3.new(2, 0.4, 1)),
				box("LeftUpperArm", Vector3.new(-1.5, 0.5, 0), Vector3.new(1, 1.2, 1)),
				box("LeftLowerArm", Vector3.new(-1.5, -0.4, 0), Vector3.new(1, 1, 1)),
				box("LeftUpperLeg", Vector3.new(-0.5, -1.4, 0), Vector3.new(1, 1.2, 1)),
				box("RightUpperLeg", Vector3.new(0.5, -1.4, 0), Vector3.new(1, 1.2, 1)),
				box("LeftLowerLeg", Vector3.new(-0.5, -2.5, 0), Vector3.new(1, 1, 1)),
				box("RightLowerLeg", Vector3.new(0.5, -2.5, 0), Vector3.new(1, 1, 1)),
			}
		end
		-- brute force: a part covers when it lies on a sight line to any point (no screen pre-check)
		local function brute(parts: { any }): { boolean }
			local out = {}
			for i, b in parts do
				out[i] = false
				for _, p in pts do
					if FocusFrame.segmentHitsBox(cam.Position, p, b.cf, b.half) then
						out[i] = true
						break
					end
				end
			end
			return out
		end
		local anyShort = 0
		for _, short in { 0, 1.2, 2.4, 3.0, 3.6 } do
			-- stopped `short` studs before the planned spot, toward the face (along u)
			local root = spot + face.u * -side * short
			local parts = rig(root)
			local got = FocusFrame.covering(cam, FOV, aspect, face, parts, pts)
			local want = brute(parts)
			for i in parts do
				-- the screen pre-check never drops a part that covers the face
				t.expect(got[i]).toBe(want[i])
			end
			if short >= 3 then
				local count = 0
				for i, b in parts do
					if got[i] then
						count += 1
					end
					-- the head stays solid: it is above the face's corner and beside it
					if b.name == "Head" then
						t.expect(got[i]).toBe(false)
					end
				end
				if count > 0 then
					anyShort += 1
				end
			end
		end
		t.expect(anyShort > 0).toBe(true)
		-- faded, not hidden: the character stays readable as a ghost (and the held heater keeps HELD_FADE)
		t.expect(FocusFrame.BODY_FADE > 0 and FocusFrame.BODY_FADE < 1).toBe(true)
		-- a part behind the camera's eye is skipped; one wholly off the face's screen rect too
		local behindCam = { { cf = cam * CFrame.new(0, 0, 5), half = Vector3.new(0.5, 0.5, 0.5) } }
		t.expect(FocusFrame.covering(cam, FOV, aspect, face, behindCam, pts)[1]).toBe(false)
	end)

	t.test("rev 115: an accessory fades with the part it is worn on; nothing else joins a group", function()
		-- Head 1, hair 2 and glasses 3 worn on it, UpperTorso 4, a belt 5 worn on it, LeftHand 6
		local groupOf = { 1, 1, 1, 4, 4, 6 }
		-- only the hair reaches over the face: the head and the glasses fade with it, nothing else
		local got = FocusFrame.groupCover({ false, true, false, false, false, false }, groupOf)
		t.expect(got[1] and got[2] and got[3]).toBe(true)
		t.expect(got[4] or got[5] or got[6]).toBe(false)
		-- only the head: its hair and glasses fade too (owner: solid glasses floated on a ghost head)
		got = FocusFrame.groupCover({ true, false, false, false, false, false }, groupOf)
		t.expect(got[2] and got[3]).toBe(true)
		-- the torso alone takes its belt, not the head
		got = FocusFrame.groupCover({ false, false, false, true, false, false }, groupOf)
		t.expect(got[5]).toBe(true)
		t.expect(got[1] or got[2] or got[3] or got[6]).toBe(false)
		-- no groups given: each part on its own (covering unchanged)
		got = FocusFrame.groupCover({ true, false }, {})
		t.expect(got[1]).toBe(true)
		t.expect(got[2]).toBe(false)
	end)

	t.test("round 5 C6: FocusClear queries the props again on a move and every PROP_REFRESH seconds", function()
		local move, every = 2, 0.5
		local eye = Vector3.new(0, 10, 0)
		t.expect(FocusFrame.propsDue(nil, 0, eye, 0, move, every)).toBe(true) -- the first pass
		t.expect(FocusFrame.propsDue(eye, 1, eye + Vector3.new(0.5, 0, 0), 1.2, move, every)).toBe(false)
		t.expect(FocusFrame.propsDue(eye, 1, eye + Vector3.new(2, 0, 0), 1.05, move, every)).toBe(true)
		t.expect(FocusFrame.propsDue(eye, 1, eye, 1.5, move, every)).toBe(true) -- a still camera, later
		-- a settled camera at 20 passes a second for 10 s: a part streaming in is found within `every`
		-- seconds, and the queries stay a small fixed budget (2 a second)
		local lastEye, lastAt, queries, found = nil :: Vector3?, 0, 0, nil :: number?
		local arrives = 3.3
		for k = 0, 199 do
			local now = k / 20
			if FocusFrame.propsDue(lastEye, lastAt, eye, now, move, every) then
				lastEye, lastAt = eye, now
				queries += 1
				if not found and now >= arrives then
					found = now
				end
			end
		end
		t.expect(queries <= 10 / every + 1).toBe(true)
		t.expect(found ~= nil and (found :: number) - arrives <= every + 1e-9).toBe(true)
	end)

	t.test(
		"round 6 S4: a billboard over the face hides whatever its distance (76 from the camera, 60 from Focus)",
		function()
			-- Studio round 5 on a 667 x 375 phone (sanctum, Divine Core, block tapped): another block's chip
			-- (IceController: 240 x 70 px, SizeOffset (0, 0.5), MaxDistance 70) stood 76.1 studs from the
			-- camera and 60.1 from Camera.Focus (the face centre) and covered x 445-555 over the face's right
			-- edge at 468. BandClear skipped it as "beyond MaxDistance from the camera"; the engine drew it.
			local view = Vector2.new(667, 375)
			local aspect = view.X / view.Y
			local m = FocusFrame.margin(0.55, true)
			local core = IceClasses.get("core")
			local size = IceLogic.blockSize("sanctum", core.size[#core.size])
			local cf = CFrame.new(-32, size.Y / 2, -3660) * CFrame.Angles(0, math.pi, 0)
			local face = FocusFrame.face(cf, size, 1)
			local root = FocusFrame.spot(face, 1, 3)
			local cam = FocusFrame.camera(face, 1, root, FOV, aspect, nil, nil, m)
			local focusAt = face.centre -- BeamController.setCamBase: Camera.Focus = the face centre
			local flo, fhi = FocusFrame.pxRect(cam, FOV, view, FocusFrame.facePoints(face))
			t.expect(flo ~= nil and fhi ~= nil).toBe(true)
			local lo, hi = flo :: Vector2, fhi :: Vector2
			local CHIP, CHIP_OFFSET, MAX = UDim2.fromOffset(240, 70), Vector2.new(0, 0.5), 70
			-- the world point (StudsOffsetWorldSpace added) whose chip's box has its left edge `into` px
			-- inside the face's right edge and its top `down` px under the face's top, `dist` studs away
			local k1 = view.Y / (2 * math.tan(math.rad(FOV) / 2)) -- px per stud at depth 1
			local function chipAt(into: number, down: number, dist: number): Vector3
				local x = hi.X - into + 120 -- the box's centre (240 wide)
				local y = lo.Y + down + 70 -- the anchor: the box's bottom edge (SizeOffset (0, 0.5))
				local dir = cam:VectorToWorldSpace(Vector3.new((x - view.X / 2) / k1, -(y - view.Y / 2) / k1, -1)).Unit
				return cam.Position + dir * dist
			end
			local at = chipAt(23, 0, 76.1)
			local fromCam, fromFocus = (at - cam.Position).Magnitude, (at - focusAt).Magnitude
			t.expect(math.abs(fromCam - 76.1) < 1e-3).toBe(true)
			t.expect(fromCam > MAX).toBe(true) -- the old rule: "not drawn"
			t.expect(fromFocus < MAX and fromFocus > 55).toBe(true) -- 62.6 here: drawn when measured from Camera.Focus
			local bl, bh = FocusFrame.boardBox(cam, FOV, view, at, Vector3.zero, CHIP, CHIP_OFFSET)
			t.expect(bl ~= nil and bh ~= nil).toBe(true)
			t.expect(math.abs((bl :: Vector2).X - (hi.X - 23)) < 1e-3).toBe(true)
			t.expect(math.abs((bl :: Vector2).Y - lo.Y) < 1e-3).toBe(true)
			-- the old BandClear: beyond MaxDistance from the camera -> skipped, so it stayed over the face
			local function oldHides(p: Vector3): boolean
				if (p - cam.Position).Magnitude > MAX then
					return false
				end
				local a, b = FocusFrame.boardBox(cam, FOV, view, p, Vector3.zero, CHIP, CHIP_OFFSET)
				return a ~= nil and b ~= nil and a.X < hi.X and b.X > lo.X and a.Y < hi.Y and b.Y > lo.Y
			end
			t.expect(oldHides(at)).toBe(false)
			-- now: hidden over the face at any distance on that sight line, from just behind the block to 500
			for _, d in { 20, 40, 60.1, 76.1, 120, 500 } do
				local hide, over, top = FocusFrame.boardHides(
					cam,
					FOV,
					view,
					chipAt(23, 0, d),
					Vector3.zero,
					CHIP,
					CHIP_OFFSET,
					0,
					flo,
					fhi
				)
				t.expect(hide).toBe(true)
				t.expect(over).toBe(true)
				t.expect(top ~= nil and math.abs((top :: number) - lo.Y) < 1e-3).toBe(true)
			end
			-- touching or within BOARD_PAD of the face's edge hides too; a chip clear of it stays
			local pad = FocusFrame.BOARD_PAD
			local function hides(into: number, down: number): (boolean, boolean)
				local h, o = FocusFrame.boardHides(
					cam,
					FOV,
					view,
					chipAt(into, down, 76.1),
					Vector3.zero,
					CHIP,
					CHIP_OFFSET,
					0,
					flo,
					fhi
				)
				return h, o
			end
			t.expect((hides(-(pad - 1), 0))).toBe(true)
			t.expect((hides(-(pad + 1), 0))).toBe(false)
			t.expect((hides(23, -(70 + pad - 1)))).toBe(true) -- its bottom edge just above the face's top
			t.expect((hides(23, -(70 + pad + 1)))).toBe(false)
			-- the HUD band: a chip clear of the face but reaching above the band hides, not "over"
			local h, o = FocusFrame.boardHides(
				cam,
				FOV,
				view,
				chipAt(-(pad + 1), -(lo.Y - 10), 76.1),
				Vector3.zero,
				CHIP,
				CHIP_OFFSET,
				lo.Y,
				flo,
				fhi
			)
			t.expect(h).toBe(true)
			t.expect(o).toBe(false)
			-- behind the camera: nothing to hide
			local behind = cam.Position - cam.LookVector * 30
			t.expect((FocusFrame.boardHides(cam, FOV, view, behind, Vector3.zero, CHIP, CHIP_OFFSET, 200, flo, fhi)))
				.toBe(false)
		end
	)
	t.test("round 7 S7: the heater over any open line fades, traced or not; closed and far lines do not", function()
		-- TRC-02 final Studio gate (desktop 1920 x 1064, an Epic Large in Birch, Thaw focus, nothing
		-- traced): the nozzle sat on the first ~16 px of the left line and hovering there did not fade it;
		-- the fade counted only the beam's point and the traced line (none while nothing is traced). Now
		-- the points along every open line of the drawn layer count (BeamLogic.openLines,
		-- FocusFrame.alongLines, FocusFrame.covers).
		t.expect(FocusFrame.HELD_STEP < FocusFrame.HELD_RADIUS).toBe(true)
		local reaches: { Vector2 } = { FocusFrame.reach(nil) }
		for tier = 1, #HeaterModels.recipes do
			local tip = HeaterModels.build(tier, Instance.new("Folder")):FindFirstChild("Tip") :: Attachment
			table.insert(reaches, FocusFrame.reach(tip.Position))
		end
		local W, H = 1920, 1064
		local views = {
			{ aspect = W / H, margin = FocusFrame.MARGIN, desktop = true },
			{ aspect = PHONE_W / PHONE_H, margin = FocusFrame.TOUCH_MARGIN, desktop = false },
		}
		local function seam(a: Vector2, b: Vector2): any
			return { points = { a, b }, length = (b - a).Magnitude, cum = { 0, (b - a).Magnitude } }
		end
		local HEIGHTS = { -1.5, -0.5, 0.5, 1.5 }
		local stances, covered, repro, reproCovered, farChecked, maxPx = 0, 0, 0, 0, 0, 0
		for _, case in SIZES do
			local cf = CFrame.new(20, case.size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			for k = 1, 2 do
				Breath.take()
				local face = FocusFrame.face(cf, case.size, k)
				for _, side in { -1, 1 } do
					-- a fresh layer: lines from just inside the near edge (where the heater reaches over
					-- the face) toward the centre, and lines on the far half
					local near, far = {}, {}
					for _, v in HEIGHTS do
						table.insert(near, seam(Vector2.new(side * 1.85, v), Vector2.new(side * 0.3, v)))
						table.insert(far, seam(Vector2.new(-side * 0.9, v), Vector2.new(-side * 1.85, v)))
					end
					local layer = table.clone(near)
					table.move(far, 1, #far, #layer + 1, layer)
					local melt = TraceLogic.state({ layer }, Vector2.one, 1, 0.06)
					local polys, key = BeamLogic.openLines(melt)
					t.expect(#polys).toBe(#layer)
					local pts = FocusFrame.alongLines(face, polys, FocusFrame.HELD_STEP, 0.085)
					-- the near lines closed: they no longer count, and the key tells the cache
					local closedMelt = TraceLogic.state({ layer }, Vector2.one, 1, 0.06)
					for i = 1, #near do
						local l = closedMelt.layers[1][i]
						for j = 1, #l.melt do
							l.melt[j] = 1
						end
						l.open = 0
					end
					local farPolys, farKey = BeamLogic.openLines(closedMelt)
					t.expect(#farPolys).toBe(#far)
					t.expect(farKey ~= key).toBe(true)
					local farPts = FocusFrame.alongLines(face, farPolys, FocusFrame.HELD_STEP, 0.085)
					for _, view in views do
						local cam = FocusFrame.camera(
							face,
							side,
							FocusFrame.spot(face, side, 3),
							FOV,
							view.aspect,
							nil,
							nil,
							view.margin
						)
						for _, reach in reaches do
							local spot = FocusFrame.spot(face, side, 3)
							local aim = FocusFrame.aim(face, spot, reach)
							local root = CFrame.lookAt(spot, Vector3.new(aim.X, spot.Y, aim.Z))
							local shoulder = root.Position + root.RightVector + Vector3.yAxis * 0.6
							local hand = root.Position
								+ root.LookVector * FocusFrame.HAND_FORWARD
								+ root.RightVector * FocusFrame.HAND_RIGHT
							local tip = root.Position + root.LookVector * reach.X + root.RightVector * reach.Y
							local segs = { { shoulder, hand }, { hand, tip } }
							stances += 1
							-- the round 3 rule with nothing traced: no beam point, no traced line, no points
							local fades = FocusFrame.covers(cam, FOV, segs, FocusFrame.HELD_RADIUS, pts)
							if fades then
								covered += 1
							end
							local d2 = view.desktop and case.biome == "birch" and case.cls == "large" and side == -1
							if d2 then
								repro += 1
								reproCovered += if fades then 1 else 0
								-- how much of a near line's start lies under the heater, in px of the capture
								for _, v in HEIGHTS do
									local fine = FocusFrame.alongLines(
										face,
										{ { Vector2.new(side * 1.85, v), Vector2.new(side * 0.3, v) } },
										0.01,
										0.085
									)
									local lo, hi = nil :: Vector2?, nil :: Vector2?
									for _, q in fine do
										if FocusFrame.covers(cam, FOV, segs, FocusFrame.HELD_RADIUS, { q }) then
											local s = FocusFrame.project(cam, FOV, view.aspect, q) :: Vector2
											local px = Vector2.new((s.X + 1) / 2 * W, (1 - s.Y) / 2 * H)
											lo = lo or px
											hi = px
										end
									end
									if lo and hi then
										maxPx = math.max(maxPx, (hi - lo).Magnitude)
										t.expect(fades).toBe(true)
									end
								end
							end
							-- only the near lines closed: on a wide face the far half is never under the
							-- heater, so it stays solid and the beam's origin reads
							if face.hw >= 4 then
								farChecked += 1
								t.expect(FocusFrame.covers(cam, FOV, segs, FocusFrame.HELD_RADIUS, farPts)).toBe(false)
							end
						end
					end
				end
			end
		end
		print(
			string.format(
				"[S7] %d stances: an open line under the heater or arm in %d (fade on, nothing traced); Birch Large desktop left side %d of %d, up to %.0f px of a near line under the modelled arm and heater (HELD_RADIUS + HELD_PAD); far half of %d wide-face stances clear",
				stances,
				covered,
				reproCovered,
				repro,
				maxPx,
				farChecked
			)
		)
		t.expect(covered > 0).toBe(true)
		t.expect(reproCovered > 0).toBe(true) -- the gate's view is reproduced and now fades
		t.expect(farChecked > 0).toBe(true)
		-- alongLines: every vertex, and no two neighbours further apart than the step
		local face = FocusFrame.face(CFrame.new(0, 3, 0), Vector3.new(8, 6, 5))
		local poly = { Vector2.new(-1.8, -1), Vector2.new(0.3, 1.4), Vector2.new(1.9, 1.4) }
		local along = FocusFrame.alongLines(face, { poly }, FocusFrame.HELD_STEP, 0.085)
		t.expect((along[1] - FocusFrame.toWorld(face, poly[1], 0.085)).Magnitude < 1e-6).toBe(true)
		t.expect((along[#along] - FocusFrame.toWorld(face, poly[3], 0.085)).Magnitude < 1e-6).toBe(true)
		for i = 2, #along do
			t.expect((along[i] - along[i - 1]).Magnitude <= FocusFrame.HELD_STEP + 1e-6).toBe(true)
		end
		t.expect(#FocusFrame.alongLines(face, {}, FocusFrame.HELD_STEP, 0.085)).toBe(0)
		-- no open line and no beam point: nothing to fade for
		local cam = CFrame.lookAt(Vector3.new(0, 0, 10), Vector3.zero)
		t.expect(FocusFrame.covers(cam, FOV, { { Vector3.new(-1, 0, 2), Vector3.new(1, 0, 2) } }, 0.35, {})).toBe(false)
	end)

	t.test("round 8 S9: another ice block between the eye and the face hides whole; this block never", function()
		-- TRC-02 close gate on a 667 x 375 phone (sanctum, `thawBlock large epic 7` beside a world block):
		-- the neighbour's opaque frost cap hid 60 % of line 4 and 75 % of line 7. A block is the server's
		-- hitbox (tag "IceBlock", Transparency 1, CanQuery true; Systems/Ice) and the model IceController
		-- draws round it (Ice, FrostCap, ChipA, ChipB and the pet, all CanQuery false), built here the way
		-- both build them. FocusClear took its candidates from a spatial query, which returns CanQuery
		-- parts only, and dropped those at Transparency >= 0.98, so nothing was left to fade.
		local view = Vector2.new(667, 375)
		local aspect = view.X / view.Y
		local m = FocusFrame.margin(0.55, true)
		local large = IceClasses.get("large")
		local size = IceLogic.blockSize("sanctum", large.size[#large.size])
		local world = Instance.new("Folder")
		local visuals: { [Instance]: Model } = {}
		local function visual(p: BasePart): Model?
			return visuals[p]
		end
		local function newPart(name: string, sz: Vector3, cf: CFrame, transparency: number, parent: Instance): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Size = sz
			p.CFrame = cf
			p.Transparency = transparency
			p.CanQuery = false
			p.Parent = parent
			return p
		end
		-- a block as Systems/Ice (hitbox) and IceController.build (the drawn model) make it
		local function block(cf: CFrame, sz: Vector3): (BasePart, Model)
			local hit = newPart("Ice_test", sz, cf, 1, world)
			hit.CanQuery = true
			local model = Instance.new("Model")
			model.Name = "IceVisual_test"
			newPart("Ice", sz, cf, 0.42, model)
			local cap = Vector3.new(sz.X * 1.02, math.max(0.25, sz.Y * 0.07), sz.Z * 1.02)
			newPart("FrostCap", cap, cf * CFrame.new(0, sz.Y / 2, 0), 0, model)
			local chipA = cf * CFrame.new(sz.X * 0.42, -sz.Y * 0.36, sz.Z * 0.38) * CFrame.Angles(0, math.rad(35), 0)
			newPart("ChipA", Vector3.new(sz.X * 0.22, sz.Y * 0.3, sz.Z * 0.3), chipA, 0.25, model)
			local chipB = cf * CFrame.new(-sz.X * 0.44, -sz.Y * 0.4, -sz.Z * 0.36) * CFrame.Angles(0, math.rad(-20), 0)
			newPart("ChipB", Vector3.new(sz.X * 0.18, sz.Y * 0.22, sz.Z * 0.26), chipB, 0.25, model)
			local pet = Instance.new("Model")
			pet.Name = "Pet"
			newPart("Body", sz * Vector3.new(0.5, 0.4, 0.4), cf * CFrame.new(0, -sz.Y * 0.1, 0), 0, pet)
			newPart("Head", sz * 0.25, cf * CFrame.new(sz.X * 0.3, sz.Y * 0.15, 0), 0, pet)
			pet.Parent = model
			model.Parent = world
			visuals[hit] = model
			return hit, model
		end
		local function hits(eye: Vector3, pts: { Vector3 }, cf: CFrame, half: Vector3): number
			local n = 0
			for _, p in pts do
				if FocusFrame.segmentHitsBox(eye, p, cf, half) then
					n += 1
				end
			end
			return n
		end
		-- the old FocusClear candidates: what a query can return (CanQuery parts; no box limit here, so
		-- this is generous), less the invisible ones and the ground and block (isProp)
		local function oldCandidates(face: any): number
			local n = 0
			for _, p in world:GetDescendants() do
				if
					p:IsA("BasePart")
					and p.CanQuery
					and p.Transparency < 0.98
					and FocusFrame.isProp(face, p.CFrame, p.Size / 2, 0.3)
				then
					n += 1
				end
			end
			return n
		end

		local fcf = CFrame.new(25, size.Y / 2, -3600) * CFrame.Angles(0, math.rad(160), 0)
		local fHit, fModel = block(fcf, size)
		local face = FocusFrame.face(fcf, size, 1)
		-- the face's points: FocusClear's 3 x 3 grid and a 9 x 9 one standing in for its lines
		local grid: { Vector3 } = {}
		for i = -4, 4 do
			for j = -4, 4 do
				table.insert(
					grid,
					face.centre + face.u * (i / 4.2) * face.hw + face.v * (j / 4.2) * face.hh + face.n * 0.05
				)
			end
		end
		local placements, covered, capCovered, worst, hidden, kept = 0, 0, 0, 0, 0, 0
		for _, side in { -1, 1 } do
			local root = FocusFrame.spot(face, side, 3)
			local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, m)
			local eye = cam.Position
			local targets = FocusFrame.viewPoints(face)
			table.move(grid, 1, #grid, #targets + 1, targets)
			table.insert(targets, root + Vector3.new(0, 1.5, 0)) -- the head and torso
			table.insert(targets, root + Vector3.new(0, 0.5, 0))
			-- this block is left out by identity: it is never one of the blocks found
			for _, b in FocusFrame.nearBlocks(eye, face.centre, targets, { fHit }, fHit, visual) do
				t.expect(b.model ~= fModel).toBe(true)
			end
			t.expect(#FocusFrame.nearBlocks(eye, face.centre, targets, { fHit }, fHit, visual)).toBe(0)
			for _, gap in { 0.4, 1.5, 3, 5, 8 } do
				for lat = -8, 8, 2 do
					Breath.take()
					for _, yaw in { 0, 0.35 } do
						if yaw ~= 0 and gap < 1.5 then
							continue -- a turned block that close would stand in this one
						end
						local at = face.centre + face.n * (gap + size.Z / 2) + face.u * (lat / 5) * face.hw
						local ncf = CFrame.new(at) * fcf.Rotation * CFrame.Angles(0, yaw, 0)
						-- not on the character's spot or round the eye (the walk and framing would differ)
						local function within(p: Vector3, pad: number): boolean
							local l = ncf:PointToObjectSpace(p)
							return math.abs(l.X) <= size.X / 2 + pad
								and math.abs(l.Y) <= size.Y / 2 + pad
								and math.abs(l.Z) <= size.Z / 2 + pad
						end
						if within(root, 1.2) or within(eye, 1) then
							continue
						end
						placements += 1
						local nHit, nModel = block(ncf, size)
						t.expect(oldCandidates(face)).toBe(0) -- the bug: nothing for the old rule to fade
						-- brute force: a drawn part of the neighbour on a sight line
						local brute, onFace, capHits = false, 0, 0
						for _, p in nModel:GetDescendants() do
							if p:IsA("BasePart") then
								brute = brute or hits(eye, targets, p.CFrame, p.Size / 2) > 0
								local n = hits(eye, grid, p.CFrame, p.Size / 2)
								onFace = math.max(onFace, n)
								if p.Name == "FrostCap" then
									capHits = n
								end
							end
						end
						local found = FocusFrame.nearBlocks(eye, face.centre, targets, { fHit, nHit }, fHit, visual)
						local hides = false
						for _, b in found do
							t.expect(b.model).toBe(nModel) -- never this block
							kept += 1
							-- the boxes kept: every drawn part inside the hull (CFrames are single precision:
							-- 0.01 studs at z = -3600), the cap reaching over the hitbox
							for _, p in nModel:GetDescendants() do
								if p:IsA("BasePart") then
									local h = p.Size / 2
									for _, c in { Vector3.new(h.X, h.Y, h.Z), Vector3.new(-h.X, -h.Y, -h.Z) } do
										local l = b.hull.cf:PointToObjectSpace(p.CFrame:PointToWorldSpace(c))
										t.expect(math.abs(l.X) <= b.hull.half.X + 0.01).toBe(true)
										t.expect(math.abs(l.Y) <= b.hull.half.Y + 0.01).toBe(true)
										t.expect(math.abs(l.Z) <= b.hull.half.Z + 0.01).toBe(true)
									end
								end
							end
							t.expect(b.hull.half.Y > size.Y / 2).toBe(true)
							hides = hides or FocusFrame.blockOnSight(eye, targets, b)
						end
						-- hidden exactly when a drawn part is on a sight line (the sphere test never drops one)
						t.expect(hides).toBe(brute)
						if brute then
							covered += 1
						end
						if hides then
							hidden += 1
						end
						if capHits > 0 then
							capCovered += 1
							t.expect(hides).toBe(true)
						end
						worst = math.max(worst, onFace)
						visuals[nHit] = nil
						nHit:Destroy()
						nModel:Destroy()
					end
				end
			end
		end
		print(
			string.format(
				"[S9] %d neighbour placements on the phone: a drawn part on a sight line in %d (old rule: 0 candidates in all), the frost cap over the face in %d, up to %d of %d face points behind one part; hidden whole: %d; kept near the sight lines: %d",
				placements,
				covered,
				capCovered,
				worst,
				#grid,
				hidden,
				kept
			)
		)
		t.expect(covered > 0).toBe(true)
		t.expect(capCovered > 0).toBe(true) -- the gate's case: the cap itself over the face
		t.expect(hidden).toBe(covered)

		-- a model gone (cracked) or not drawn yet: not kept; a zone's other blocks: one sphere test each,
		-- the boxes only for the few near the view
		local root = FocusFrame.spot(face, 1, 3)
		local eye = FocusFrame.camera(face, 1, root, FOV, aspect, nil, nil, m).Position
		local targets = FocusFrame.viewPoints(face)
		local gone, goneModel = block(fcf * CFrame.new(0, 0, -size.Z - 3), size)
		goneModel.Parent = nil
		t.expect(#FocusFrame.nearBlocks(eye, face.centre, targets, { gone }, fHit, visual)).toBe(0)
		local tagged: { Instance } = { fHit }
		for i = 0, 5 do
			for j = 0, 4 do
				local at = fcf * CFrame.new((i - 2.5) * 14, 0, (j - 1) * 14 + 7)
				if (at.Position - fcf.Position).Magnitude > size.Magnitude then
					table.insert(tagged, (block(at, size)))
				end
			end
		end
		local zone = FocusFrame.nearBlocks(eye, face.centre, targets, tagged, fHit, visual)
		t.expect(#tagged >= 25).toBe(true)
		t.expect(#zone <= 6).toBe(true)
		local reach = FocusFrame.sightRadius(face.centre, targets) + FocusFrame.BLOCK_SLACK
		for _, b in zone do
			t.expect(b.model ~= fModel).toBe(true)
		end
		for _, p in tagged do
			local part = p :: BasePart
			local r = part.Size.Magnitude / 2 * FocusFrame.BLOCK_GROW
			if not FocusFrame.nearSight(eye, face.centre, reach, part.CFrame.Position, r) then
				-- far from every sight line: never on one
				t.expect(hits(eye, targets, part.CFrame, part.Size / 2 * 1.1)).toBe(0)
			end
		end
		world:Destroy()
	end)

	t.test(
		"round 8 S10: the player's own name and title tag hides for the whole focus; others keep the rule",
		function()
			-- TRC-02 close gate: after a Divine catch the player's own TitleController tag (name and "Lucky
			-- Find", 8 x 1.7 studs, 2.3 over the head) floated large beside the face. Clear of the face and
			-- the HUD band, FocusFrame.boardHides kept it; `own` hides it wherever it is (BandClear marks
			-- billboards on the local character and shows them again on Exit). Model: every block size, faces
			-- 1-2, both sides, the head 1.5 studs over the root.
			local view = Vector2.new(667, 375)
			local aspect = view.X / view.Y
			local m = FocusFrame.margin(0.55, true)
			local band = m.top * view.Y / 2 - 8 -- the HUD band's bottom edge (BeamController.focusMargin)
			local TAG, LIFT = UDim2.fromScale(8, 1.7), Vector3.new(0, 2.3, 0) -- TitleController TAG_SIZE, TAG_OFFSET
			local framings, shown, widest = 0, 0, 0
			for _, case in SIZES do
				local cf = CFrame.new(20, case.size.Y / 2, -30)
				for k = 1, 2 do
					Breath.take()
					local face = FocusFrame.face(cf, case.size, k)
					for _, side in { -1, 1 } do
						framings += 1
						local root = FocusFrame.spot(face, side, 3)
						local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, m)
						local flo, fhi = FocusFrame.pxRect(cam, FOV, view, FocusFrame.facePoints(face))
						local at = root + Vector3.new(0, 1.5, 0) + LIFT -- the head, then the tag's offset
						local hideOld, overOld, topOld =
							FocusFrame.boardHides(cam, FOV, view, at, Vector3.zero, TAG, Vector2.zero, band, flo, fhi)
						local hideNo, overNo, topNo = FocusFrame.boardHides(
							cam,
							FOV,
							view,
							at,
							Vector3.zero,
							TAG,
							Vector2.zero,
							band,
							flo,
							fhi,
							false
						)
						local hideOwn, overOwn = FocusFrame.boardHides(
							cam,
							FOV,
							view,
							at,
							Vector3.zero,
							TAG,
							Vector2.zero,
							band,
							flo,
							fhi,
							true
						)
						-- not own: the rule as before; own: hidden, the face test still reported
						t.expect(hideNo).toBe(hideOld)
						t.expect(overNo).toBe(overOld)
						t.expect(topNo).toBe(topOld)
						t.expect(hideOwn).toBe(true)
						t.expect(overOwn).toBe(overOld)
						if not hideOld then
							shown += 1
							local lo, hi = FocusFrame.boardBox(cam, FOV, view, at, Vector3.zero, TAG, Vector2.zero)
							widest = math.max(widest, ((hi :: Vector2) - (lo :: Vector2)).X)
						end
					end
				end
			end
			print(
				string.format(
					"[S10] %d phone framings: the own tag stayed drawn under the old rule in %d (up to %.0f px wide); hidden in all now",
					framings,
					shown,
					widest
				)
			)
			t.expect(shown > 0).toBe(true) -- the gate's case: drawn beside the face, not over it
			t.expect(widest > 100).toBe(true) -- large on a 667 px phone
			-- behind the camera: an own billboard still counts as hidden, another one has nothing to hide
			local cam = CFrame.lookAt(Vector3.new(0, 5, 10), Vector3.zero)
			local behind = cam.Position - cam.LookVector * 5
			t.expect(
				(FocusFrame.boardHides(cam, FOV, view, behind, Vector3.zero, TAG, Vector2.zero, 0, nil, nil, true))
			)
				.toBe(true)
			t.expect((FocusFrame.boardHides(cam, FOV, view, behind, Vector3.zero, TAG, Vector2.zero, 0, nil, nil)))
				.toBe(false)
		end
	)

	t.test("round 9 S11: a decor prop fades whole when a part hides the face, between the lines too", function()
		-- AC8 re-check after round 8 on a 667 x 375 phone (sanctum, crowd spot 2, after a burst): a lamp's
		-- opaque Collar stayed drawn over 5.7 % of the face while its Post faded and read as a floating box.
		-- FocusClear faded world parts one by one, each only while it lay on a sight line to the sampled
		-- points; the collar sat between the lines. The lamp here is built as world/Props.lamp builds it
		-- (Plinth, Post, Collar turned 45 degrees at 0.62 of the post, the lantern), a path lamp
		-- (Walkways: PropKind "Lamp" and Architectural "path lamps" on the same Model).
		local view = Vector2.new(667, 375)
		local aspect = view.X / view.Y
		local m = FocusFrame.margin(0.55, true)
		local large = IceClasses.get("large")
		local size = IceLogic.blockSize("sanctum", large.size[#large.size])
		local fcf = CFrame.new(25, size.Y / 2, -3600) * CFrame.Angles(0, math.rad(160), 0)
		local face = FocusFrame.face(fcf, size, 1)
		local function newPart(parent: Instance, name: string, sz: Vector3, cf: CFrame): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Size = sz
			p.CFrame = cf
			p.Parent = parent
			return p
		end
		-- world/Props.lamp at `pos` (on the ground), turned `yaw`, scale `s`
		local function lamp(parent: Instance, pos: Vector3, yaw: number, s: number): (Model, { [string]: BasePart })
			local lm = Instance.new("Model")
			lm.Name = "Lamp1"
			local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
			local parts: { [string]: BasePart } = {}
			local function block(name: string, sz: Vector3, x: number, y: number, z: number, turn: number)
				parts[name] = newPart(lm, name, sz, cf * CFrame.new(x, y + sz.Y / 2, z) * CFrame.Angles(0, turn, 0))
			end
			local h = 8 * s
			block("Plinth", Vector3.new(1.8, 0.7, 1.8), 0, 0, 0, 0)
			block("Post", Vector3.new(0.7, h, 0.7), 0, 0.7, 0, 0)
			block("Collar", Vector3.new(1.2, 0.35, 1.2), 0, h * 0.62, 0, math.rad(45))
			local top = 0.7 + h
			block("Base", Vector3.new(1.9, 0.3, 1.9), 0, top, 0, 0)
			for i, c in
				{ Vector2.new(-0.8, -0.8), Vector2.new(0.8, -0.8), Vector2.new(-0.8, 0.8), Vector2.new(0.8, 0.8) }
			do
				block(`Bar{i}`, Vector3.new(0.22, 1.7, 0.22), c.X, top + 0.3, c.Y, 0)
			end
			block("Core", Vector3.new(1.2, 1.4, 1.2), 0, top + 0.45, 0, 0)
			block("Roof", Vector3.new(2.3, 0.4, 2.3), 0, top + 2, 0, 0)
			block("Roof2", Vector3.new(1.4, 0.4, 1.4), 0, top + 2.4, 0, math.rad(45))
			block("Finial", Vector3.new(0.4, 0.6, 0.4), 0, top + 2.8, 0, 0)
			lm:SetAttribute("PropKind", "Lamp")
			lm:SetAttribute("Architectural", "path lamps")
			lm.Parent = parent
			return lm, parts
		end
		local function onLine(eye: Vector3, pts: { Vector3 }, p: BasePart): boolean
			for _, pt in pts do
				if FocusFrame.segmentHitsBox(eye, pt, p.CFrame, p.Size / 2) then
					return true
				end
			end
			return false
		end
		local function over(cam: CFrame, flo: Vector2, fhi: Vector2, p: BasePart): boolean?
			return FocusFrame.overFace(cam, FOV, aspect, face, p.CFrame, p.Size / 2, flo, fhi)
		end
		-- FocusClear's candidates: the lamp's parts FocusFrame.isProp takes (the query box is left out, so
		-- this is generous)
		local function candidates(parts: { [string]: BasePart }): { BasePart }
			local out = {}
			for _, p in parts do
				if FocusFrame.isProp(face, p.CFrame, p.Size / 2, 0.3) then
					table.insert(out, p)
				end
			end
			return out
		end
		-- a dense 25 x 25 grid over the whole face, standing in for the pixels a part covers
		local dense: { Vector3 } = {}
		for i = -12, 12 do
			for j = -12, 12 do
				table.insert(
					dense,
					face.centre + face.u * (i / 12.2) * face.hw + face.v * (j / 12.2) * face.hh + face.n * 0.05
				)
			end
		end
		local world = Instance.new("Folder")
		local placements, s11, between, offLines, oldPartial, loose = 0, 0, 0, 0, 0, 0
		-- QA fixes 2026-12-05: 1,500 lamps never yielded, so a Studio runTests hit the script timeout here
		-- and aborted the whole suite. A breath after every 50 ms of work (the checks are unchanged); Lune
		-- without the DOM shim has no task library.
		local breathAt = os.clock()
		local function breathe()
			if os.clock() - breathAt >= 0.05 then
				pcall(function()
					task.wait()
				end)
				breathAt = os.clock()
			end
		end
		for _, side in { -1, 1 } do
			local root = FocusFrame.spot(face, side, 3)
			local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, m)
			local eye = cam.Position
			local lo, hi = FocusFrame.rect(cam, FOV, aspect, FocusFrame.facePoints(face))
			t.expect(lo ~= nil and hi ~= nil).toBe(true)
			local flo, fhi = lo :: Vector2, hi :: Vector2
			-- the sampled sight lines: the 3 x 3 grid and the character's head and torso (FocusClear adds the
			-- seam points of the drawn layer and the beam)
			local targets = FocusFrame.viewPoints(face)
			table.insert(targets, root + Vector3.new(0, 1.5, 0))
			table.insert(targets, root + Vector3.new(0, 0.5, 0))
			for _, gap in { 1.5, 2.5, 4, 6, 9 } do
				for lat = -12, 12 do
					for _, s in { 0.9, 1, 1.2 } do
						for _, yaw in { 0, 0.5 } do
							local at = face.centre + face.n * gap + face.u * (lat / 10) * face.hw
							local pos = Vector3.new(at.X, 0, at.Z)
							-- not on the character's spot, not round the eye
							if
								Vector3.new(pos.X - root.X, 0, pos.Z - root.Z).Magnitude < 2.5
								or Vector3.new(pos.X - eye.X, 0, pos.Z - eye.Z).Magnitude < 2.5
							then
								continue
							end
							local lm, parts = lamp(world, pos, yaw, s)
							placements += 1
							local cands = candidates(parts)
							local units = FocusFrame.propUnits(cands, cam, FOV, aspect, face, {})
							-- one unit, the lamp Model: all its parts fade together
							t.expect(#units <= 1).toBe(true)
							local unit = units[1]
							if unit then
								t.expect(unit.inst).toBe(lm)
								t.expect(#unit.parts).toBe(#cands)
							end
							local faded = unit ~= nil and FocusFrame.unitOnSight(eye, targets, unit)
							-- the old rule: each part alone, while on a sight line
							local oldFaded, anyLine, anyOver, anyCover = 0, false, false, false
							for _, p in cands do
								if onLine(eye, targets, p) then
									oldFaded += 1
									anyLine = true
								end
								anyOver = anyOver or over(cam, flo, fhi, p) == true
								-- a part that truly hides some of the face (dense grid) is always over it on screen
								if onLine(eye, dense, p) then
									anyCover = true
									t.expect(over(cam, flo, fhi, p)).toBe(true)
								end
							end
							-- the new rule: the whole lamp while a part is on a sight line or over the face
							t.expect(faded).toBe(anyLine or anyOver)
							if anyCover then
								t.expect(faded).toBe(true)
							end
							if oldFaded > 0 and oldFaded < #cands then
								oldPartial += 1 -- the old rule left some of this lamp drawn
							end
							if onLine(eye, dense, parts.Collar) and not onLine(eye, targets, parts.Collar) then
								between += 1 -- the collar over the face between the sampled lines
								if onLine(eye, targets, parts.Post) then
									s11 += 1 -- the S11 view: the post faded alone, the collar stayed a floating box
									t.expect(faded).toBe(true)
									t.expect(unit ~= nil and unit.over).toBe(true)
								end
							end
							if anyCover and not anyLine then
								offLines += 1 -- no part on a sampled line, yet the lamp hides some of the face
								t.expect(faded).toBe(true)
							end
							if faded and not anyCover and not anyLine then
								loose += 1 -- the screen box reaches the face, the silhouette no dense point
							end
							lm:Destroy()
							breathe()
						end
					end
				end
			end
			-- a lamp fully off the face stays drawn: beside the view, on the far side from the character
			local off = face.centre + face.n * 4 - face.u * side * (face.hw + 7)
			local lmOff, offParts = lamp(world, Vector3.new(off.X, 0, off.Z), 0.3, 1)
			for _, p in offParts do
				t.expect(onLine(eye, targets, p)).toBe(false)
				t.expect(over(cam, flo, fhi, p)).toBe(false)
			end
			local offUnits = FocusFrame.propUnits(candidates(offParts), cam, FOV, aspect, face, {})
			t.expect(#offUnits).toBe(1)
			t.expect(offUnits[1].inst).toBe(lmOff)
			t.expect(offUnits[1].over).toBe(false)
			t.expect(FocusFrame.unitOnSight(eye, targets, offUnits[1])).toBe(false)
			lmOff:Destroy()
			-- a lamp behind the block, over the face on screen (seen through the ice), stays drawn: the plane cut
			local back = face.centre - face.n * (face.depth + 3)
			local lmBack, backParts = lamp(world, Vector3.new(back.X, 0, back.Z), 0, 1)
			local behindOnScreen = false
			for _, p in backParts do
				local pts = {}
				for _, x in { -1, 1 } do
					for _, y in { -1, 1 } do
						for _, z in { -1, 1 } do
							table.insert(pts, p.CFrame:PointToWorldSpace(p.Size / 2 * Vector3.new(x, y, z)))
						end
					end
				end
				local plo, phi = FocusFrame.rect(cam, FOV, aspect, pts)
				if plo and phi and plo.X < fhi.X and phi.X > flo.X and plo.Y < fhi.Y and phi.Y > flo.Y then
					behindOnScreen = true
				end
				t.expect(over(cam, flo, fhi, p)).toBe(false)
			end
			t.expect(behindOnScreen).toBe(true)
			for _, u in FocusFrame.propUnits(candidates(backParts), cam, FOV, aspect, face, {}) do
				t.expect(FocusFrame.unitOnSight(eye, targets, u)).toBe(false)
			end
			lmBack:Destroy()
		end
		print(
			`round 9 S11 fixture: {placements} placements, collar between the lines {between}, S11 views {s11}, `
				.. `off the lines {offLines}, old rule partial {oldPartial}, faded by the screen box alone {loose}`
		)
		-- the fixture is the failing view: the post on a line with the collar over the face between the lines,
		-- and lamps hiding some of the face with no part on a sampled line
		t.expect(s11 > 0).toBe(true)
		t.expect(offLines > 0).toBe(true)
		t.expect(oldPartial > 0).toBe(true)
	end)

	t.test("round 9 S11: architecture and big props keep the part rule; a prop is found by PropKind", function()
		local face = FocusFrame.face(CFrame.new(0, 3, 0), Vector3.new(6, 6, 6), 1)
		local eye = face.centre + face.n * 16 + Vector3.new(0, 3, 0)
		local cam = CFrame.lookAt(eye, face.centre)
		local aspect = 667 / 375
		local function newPart(parent: Instance, name: string, sz: Vector3, cf: CFrame): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Size = sz
			p.CFrame = cf
			p.Parent = parent
			return p
		end
		local function model(parent: Instance, name: string, kind: string?, arch: string?): Model
			local mm = Instance.new("Model")
			mm.Name = name
			if kind then
				mm:SetAttribute("PropKind", kind)
			end
			if arch then
				mm:SetAttribute("Architectural", arch)
			end
			mm.Parent = parent
			return mm
		end
		local root = Instance.new("Folder")
		-- a lamp in an Architectural gate is the lamp; a part of the gate itself is architecture
		local gate = model(root, "ExitGate", nil, "gate")
		local gateLamp = model(gate, "Lamp1", "Lamp")
		local post = newPart(gateLamp, "Post", Vector3.new(0.7, 8, 0.7), CFrame.new(1, 4, -5))
		local lintel = newPart(gate, "Lintel", Vector3.new(30, 3.4, 5.4), CFrame.new(0, 12, -5))
		t.expect(FocusFrame.propGroup(post)).toBe(gateLamp)
		t.expect(FocusFrame.propGroup(lintel)).toBe(nil)
		-- a path lamp carries PropKind and Architectural on one Model: a prop
		local pathLamp = model(root, "Lamp2", "Lamp", "path lamps")
		t.expect(FocusFrame.propGroup(newPart(pathLamp, "Post", Vector3.one, CFrame.new()))).toBe(pathLamp)
		-- nested decor: the outermost PropKind Model; an Architectural model between them stops the walk
		local pile = model(root, "LogPile", "LogPile")
		local log = model(pile, "Log1", "Log")
		t.expect(FocusFrame.propGroup(newPart(log, "Bark", Vector3.one, CFrame.new()))).toBe(pile)
		local cart = model(root, "Cart", "Cart")
		local rails = model(cart, "Rails", nil, "rail track")
		t.expect(FocusFrame.propGroup(newPart(rails, "Rail", Vector3.one, CFrame.new()))).toBe(nil)
		-- loose structure (no attribute anywhere) is no prop
		t.expect(FocusFrame.propGroup(newPart(root, "Ground", Vector3.one, CFrame.new()))).toBe(nil)
		-- the sanctum terraces (round 5 S1) as Landmarks builds them: an Architectural model of parts. Each
		-- part is its own unit, never `over`: it fades alone while on a sight line, exactly the old rule
		local terr = model(root, "Terraces", nil, "sanctuary terraces")
		local riser = newPart(terr, "Terrace2", Vector3.new(52, 4, 34), CFrame.new(0, 2, -4 - 17))
		local trim = newPart(terr, "Trim2", Vector3.new(4, 0.5, 1), CFrame.new(-4.2, 1.2, -6))
		local units = FocusFrame.propUnits({ riser, trim }, cam, FOV, aspect, face, {})
		t.expect(#units).toBe(2)
		local targets = FocusFrame.viewPoints(face)
		for _, u in units do
			t.expect(u.inst == riser or u.inst == trim).toBe(true)
			t.expect(#u.parts).toBe(1)
			t.expect(u.over).toBe(false)
			local p = u.parts[1]
			local line = false
			for _, pt in targets do
				line = line or FocusFrame.segmentHitsBox(eye, pt, p.CFrame, p.Size / 2)
			end
			t.expect(FocusFrame.unitOnSight(eye, targets, u)).toBe(line)
		end
		-- the same small part as decor fades whole over the face; as architecture it keeps the line rule
		local lo, hi = FocusFrame.rect(cam, FOV, aspect, FocusFrame.facePoints(face))
		local trimOver =
			FocusFrame.overFace(cam, FOV, aspect, face, trim.CFrame, trim.Size / 2, lo :: Vector2, hi :: Vector2)
		t.expect(trimOver).toBe(true)
		local deco = model(root, "Crate", "Crate")
		local lid = newPart(deco, "Lid", trim.Size, trim.CFrame)
		newPart(deco, "Box", Vector3.new(1, 1, 1), trim.CFrame * CFrame.new(0, -0.75, 0))
		local cu = FocusFrame.propUnits({ lid }, cam, FOV, aspect, face, {})
		t.expect(#cu).toBe(1)
		t.expect(cu[1].inst).toBe(deco)
		t.expect(cu[1].over).toBe(true)
		-- a decor Model over PROP_WHOLE (a big rock) is sized like architecture: part by part
		local rock = model(root, "BigRock", "BigRock")
		local slab = newPart(rock, "Slab", Vector3.new(30, 6, 8), CFrame.new(0, 3, -8))
		newPart(rock, "Chip", Vector3.new(2, 2, 2), CFrame.new(10, 1, -8))
		t.expect(FocusFrame.wholeProp(rock)).toBe(false)
		t.expect(FocusFrame.wholeProp(deco)).toBe(true)
		local fits: { [Instance]: boolean } = {}
		local ru = FocusFrame.propUnits({ slab }, cam, FOV, aspect, face, fits)
		t.expect(ru[1].inst).toBe(slab)
		t.expect(ru[1].over).toBe(false)
		t.expect(fits[rock]).toBe(false) -- kept for the next refresh
		-- an invisible part does not size a prop
		local hitbox = newPart(deco, "Hitbox", Vector3.new(60, 1, 1), trim.CFrame)
		hitbox.Transparency = 1
		t.expect(FocusFrame.wholeProp(deco)).toBe(true)
		root:Destroy()
	end)

	-- Codex audit 2026-12-05c #6 (P3): FocusClear wrote a fade only to an instance with a parent and
	-- dropped the record once it had eased back to 0. A decor prop that left the Workspace while faded
	-- (streamed out, removed) was never written again: when the same model came back it kept its fade
	-- and its lettering stayed off. The loop below is FocusClear.step's: per frame each record's
	-- FocusFrame.fadeTick, `apply` (here: what the instance shows) when it says write, forget on drop.
	t.test("audit 05c #6: a faded prop that leaves the Workspace is restored before its record is dropped", function()
		local RATE = (1 / 60) / 0.15 -- FocusClear.FADE_TIME at 60 fps
		-- frames 1..60: fade in to 0.85; `detachAt` it leaves the Workspace; `stopAt` the focus ends
		-- (target 0); `backAt` the same model comes back. Returns the fade it shows at the end.
		local function run(detachAt: number?, stopAt: number, backAt: number?): (number, boolean)
			local fd: any = { target = 0.85, value = 0 }
			local shown, attached, kept = 0, true, true
			for frame = 1, 120 do
				if frame == detachAt then
					attached = false
				end
				if frame == backAt then
					attached = true
				end
				if frame == stopAt then
					fd.target = 0
				end
				if kept then
					local write, drop = FocusFrame.fadeTick(fd, RATE, attached)
					if write then
						shown = fd.value -- apply: parts, decals, lettering off while > 0
					end
					if drop then
						kept = false
					end
				end
			end
			return shown, kept
		end
		-- stays in the Workspace: fades in and back to 0, then forgotten
		local a, keptA = run(nil, 40, nil)
		t.expect(a == 0 and not keptA).toBe(true)
		-- leaves while fully faded, focus ends, then streams back as the same model: shown solid again
		local b, keptB = run(30, 40, 80)
		print(
			string.format(
				"[05c #6] detached while faded, back after the focus: shows %.2f (record kept %s)",
				b,
				tostring(keptB)
			)
		)
		t.expect(b).toBe(0)
		t.expect(keptB).toBe(false)
		-- leaves mid-fade-in, or mid-fade-out: the same
		t.expect((run(4, 40, 80))).toBe(0)
		t.expect((run(43, 40, 80))).toBe(0)
		-- a record that is not done keeps easing while attached
		local fd: any = { target = 0.85, value = 0 }
		local write, drop = FocusFrame.fadeTick(fd, RATE, true)
		t.expect(write and not drop and fd.value > 0).toBe(true)
	end)
end
