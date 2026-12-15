--!strict
-- Spec rev 125 thaw feel (Logic/ThawFeel; docs/notes/THAW-FEEL.md). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau ThawFeel.spec`.
--
-- * settling in: within reach of the face there is no walk (and the nozzle clears after the turn); a
--   walk leg ends on arrival, on a stall (STALL_TIME of no progress) or after LEG_MAX; a blocked walk
--   holds the beam back for well under TRACE_BLOCK_MAX + the turn, not the old 2 s; the camera frames
--   again at most once, and only after a walk that ended far from where it framed;
-- * the miss glow: on at once on a miss, held through a short gap, eased out; it grows with the meter;
-- * sound levels: the hiss follows the melt rate without switching; the strain hum grows with the
--   meter and warns once per crossing; one-shots rate-limited;
-- * corrections ease when small and snap when large; a bursting layer fades out over FADE_TIME.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local ThawFeel = require(Shared.Logic.ThawFeel) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local GreatIce = require(Shared.Config.GreatIce) :: any
local Trace = require(Shared.Config.Trace) :: any
local HeaterModels = require(Shared.HeaterModels) :: any

local FRAME = 1 / 60
local FOV = 70
local PHONE = 749 / 388 -- the Studio iPhone 14 landscape preset (FocusFrame.spec)

local function close(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- A 6 x 5 x 6 block at the origin, face 1 (FocusFrame.face), and the reach of a held heater with its
-- Tip at the Handle's origin.
local function setup(): (any, Vector2)
	local face = FocusFrame.face(CFrame.new(0, 2.5, 0), Vector3.new(6, 5, 6), 1)
	return face, FocusFrame.reach(Vector3.zero)
end

local function at(face: any, ahead: number, lateral: number): Vector3
	local n = Vector3.new(face.n.X, 0, face.n.Z).Unit
	return face.centre + n * ahead + face.u * lateral
end

return function(t: any)
	t.test("rev 125 within reach: the player already stands in front of the face (rev 161g: stays if clear)", function()
		local face, reach = setup()
		-- in front of the face, at the thaw spot's distance, off to either side of the centre (within reach;
		-- rev 161g: ThawFeel.stance still steps aside where the character would stand over the face)
		for _, lateral in { -3, -1, 0, 1, 3 } do
			for _, ahead in { 3, 4, 5.5 } do
				local p = at(face, ahead, lateral)
				local here = ThawFeel.standHere(face, p, reach)
				if not here then
					error(`ahead {ahead} lateral {lateral}: should thaw from here`)
				end
				-- and once turned to FocusFrame.aim the nozzle is out of the ice (the beam draws from TIP_MIN)
				local toward = FocusFrame.aim(face, p, reach)
				t.expect(FocusFrame.nozzleOut(face, p, toward, reach) >= ThawFeel.NOZZLE_HERE - 1e-6).toBe(true)
				t.expect(ThawFeel.NOZZLE_HERE > FocusFrame.TIP_MIN).toBe(true)
			end
		end
		-- the planned thaw spot itself is within reach on both sides
		for _, side in { -1, 1 } do
			local spot = FocusFrame.spot(face, side, face.centre.Y)
			t.expect(ThawFeel.standHere(face, spot, reach)).toBe(true)
		end
		-- the side it is framed from is the side it stands on
		t.expect(ThawFeel.sideHere(face, at(face, 2, -2))).toBe(-1)
		t.expect(ThawFeel.sideHere(face, at(face, 2, 2))).toBe(1)
	end)

	t.test("rev 125 out of reach: behind the block, too far, far beside it or pressed to the face", function()
		local face, reach = setup()
		t.expect(ThawFeel.standHere(face, at(face, -2, 0), reach)).toBe(false) -- behind the face plane
		t.expect(ThawFeel.standHere(face, at(face, ThawFeel.AHEAD_MAX + 0.5, 0), reach)).toBe(false) -- too far
		t.expect(ThawFeel.standHere(face, at(face, 2, face.hw + ThawFeel.SIDE_MAX + 0.5), reach)).toBe(false)
		t.expect(ThawFeel.standHere(face, at(face, 0.5, 0), reach)).toBe(false) -- pressed to the face
		-- 2 studs straight in front: the nozzle stays in the ice however it turns (FocusFrame.aim): walk
		t.expect(ThawFeel.standHere(face, at(face, 2, 0), reach)).toBe(false)
		-- without a measured heater only the position counts
		t.expect(ThawFeel.standHere(face, at(face, 2, 0), nil)).toBe(true)
	end)

	t.test("rev 125 walk legs: arrival ends a leg at once; a stall ends it after STALL_TIME, not LEG_MAX", function()
		-- arrived
		local w = ThawFeel.walker()
		t.expect(ThawFeel.walkStep(w, FRAME, 10, ThawFeel.ARRIVE - 0.1)).toBe("next")
		-- walking at speed: goes on
		w = ThawFeel.walker()
		for _ = 1, 30 do
			t.expect(ThawFeel.walkStep(w, FRAME, 14, 5)).toBe("go")
		end
		-- blocked from the start (speed 0): the leg ends once STALL_GRACE and STALL_TIME have passed
		w = ThawFeel.walker()
		local time, result = 0, "go"
		while result == "go" and time < 5 do
			result = ThawFeel.walkStep(w, FRAME, 0, 5)
			time += FRAME
		end
		t.expect(result).toBe("next")
		t.expect(time <= math.max(ThawFeel.STALL_GRACE, ThawFeel.STALL_TIME) + 2 * FRAME).toBe(true)
		t.expect(time < 0.3).toBe(true) -- rev 124: 2 s (WALK_LEG) standing still
		-- walked, then ran into a prop: the leg ends STALL_TIME after the stop
		w = ThawFeel.walker()
		for _ = 1, 20 do
			ThawFeel.walkStep(w, FRAME, 14, 3)
		end
		time, result = 0, "go"
		while result == "go" and time < 5 do
			result = ThawFeel.walkStep(w, FRAME, 0.1, 3)
			time += FRAME
		end
		t.expect(close(time, ThawFeel.STALL_TIME, 2 * FRAME)).toBe(true)
		-- a slow but moving walk is no stall; LEG_MAX caps it
		w = ThawFeel.walker()
		time, result = 0, "go"
		while result == "go" and time < 5 do
			result = ThawFeel.walkStep(w, FRAME, ThawFeel.STALL_SPEED + 0.5, 4)
			time += FRAME
		end
		t.expect(close(time, ThawFeel.LEG_MAX, 2 * FRAME)).toBe(true)
	end)

	t.test("rev 125 a blocked walk holds the beam back for a moment, then one framing at most", function()
		-- the timeline BeamController follows: the leg stalls, the turn (TURN_TIME 0.25 s) starts at once;
		-- the beam is held back only while the nozzle is in the ice, so at most the stall plus the turn
		local stall = math.max(ThawFeel.STALL_GRACE, ThawFeel.STALL_TIME)
		t.expect(stall + 0.25 <= 2 * ThawFeel.TRACE_BLOCK_MAX).toBe(true)
		t.expect(ThawFeel.TRACE_BLOCK_MAX <= 0.3).toBe(true)
		-- no second framing after a walk that ended where it framed, or close to it
		local framed = Vector3.new(4, 0, 2)
		t.expect(ThawFeel.reframe(framed, framed + Vector3.new(0.5, 3, 0.5), false)).toBe(false)
		-- a blocked walk that ended far away frames once
		t.expect(ThawFeel.reframe(framed, framed + Vector3.new(3, 0, 0), false)).toBe(true)
		t.expect(ThawFeel.reframe(framed, framed + Vector3.new(3, 0, 0), true)).toBe(false)
	end)

	t.test("rev 125 miss glow: visible at once on a miss, no flicker, grows with the meter", function()
		local g = ThawFeel.glow()
		local shown = ThawFeel.missGlow(g, true, 0, FRAME)
		t.expect(shown > 0).toBe(true) -- the first miss frame
		for _ = 1, 10 do
			shown = ThawFeel.missGlow(g, true, 0, FRAME)
		end
		t.expect(shown).toBe(1)
		-- a hand wobbling at a seam's edge (miss on every other frame) keeps it on
		for i = 1, 60 do
			shown = ThawFeel.missGlow(g, i % 2 == 0, 0, FRAME)
			t.expect(shown).toBe(1)
		end
		-- back on the line: held MISS_HOLD, then eased out
		local time = 0
		while shown >= 1 and time < 2 do
			shown = ThawFeel.missGlow(g, false, 0, FRAME)
			time += FRAME
		end
		t.expect(time >= ThawFeel.MISS_HOLD - FRAME).toBe(true)
		local steps = 0
		while shown > 0 and steps < 600 do
			shown = ThawFeel.missGlow(g, false, 0, FRAME)
			steps += 1
		end
		t.expect(steps > 3).toBe(true) -- eased, not cut
		-- size and colour follow the meter: bigger and redder when fuller
		local a = ThawFeel.glow()
		local _, small, c0 = ThawFeel.missGlow(a, true, 0.1, FRAME)
		local _, big, c1 = ThawFeel.missGlow(a, true, 0.9, FRAME)
		t.expect(big > small).toBe(true)
		t.expect(c1.G < c0.G).toBe(true)
		-- the meter emptying (tracing) shrinks it smoothly, not in one frame
		local _, after = ThawFeel.missGlow(a, true, 0.1, FRAME)
		t.expect(after > small and after <= big).toBe(true)
	end)

	t.test("rev 125 hiss: follows the melt rate, eased, never switched per frame", function()
		local h = ThawFeel.level()
		local vols = {}
		-- melting on alternate frames (a held beam on an instant layer): the volume stays up
		for i = 1, 60 do
			local v = ThawFeel.hiss(h, if i % 2 == 0 then 1.5 else 0, true, FRAME)
			table.insert(vols, v)
		end
		local lo = math.huge
		for i = 20, 60 do
			lo = math.min(lo, vols[i])
		end
		t.expect(lo >= ThawFeel.HISS_WARM - 1e-6).toBe(true)
		-- a faster melt is louder and higher
		local slow, fast = ThawFeel.level(), ThawFeel.level()
		local vs, ps, vf, pf = 0, 0, 0, 0
		for _ = 1, 60 do
			vs, ps = ThawFeel.hiss(slow, 0.3, true, FRAME)
			vf, pf = ThawFeel.hiss(fast, 1.5, true, FRAME)
		end
		t.expect(vf > vs and pf > ps).toBe(true)
		-- off the line it eases out over a few frames
		local v1 = ThawFeel.hiss(fast, 0, false, FRAME)
		t.expect(v1 > 0 and v1 < vf).toBe(true)
	end)

	t.test("rev 125 strain: louder with the meter, one warning per crossing, re-armed below", function()
		local st = ThawFeel.strainState()
		local warns = 0
		local v = 0
		for i = 1, 120 do
			local share = i / 120 -- the meter filling while the beam misses
			local _, _, warn = ThawFeel.strain(st, true, share, FRAME)
			warns += if warn then 1 else 0
		end
		v = st.volume
		t.expect(warns).toBe(1)
		t.expect(v > ThawFeel.STRAIN_BASE).toBe(true)
		-- back on the line: it fades; the meter drops below the re-arm share and crosses again: one more
		for _ = 1, 30 do
			ThawFeel.strain(st, false, 0.5, FRAME)
		end
		t.expect(st.volume < v * 0.2).toBe(true)
		local _, _, again = ThawFeel.strain(st, true, 0.8, FRAME)
		t.expect(again).toBe(true)
		-- one-shots: at most one per gap
		local l = ThawFeel.limiter(0.1)
		t.expect(ThawFeel.allow(l, 1)).toBe(true)
		t.expect(ThawFeel.allow(l, 1.05)).toBe(false)
		t.expect(ThawFeel.allow(l, 1.1)).toBe(true)
	end)

	t.test("rev 125 corrections ease when small and snap when large; layers fade out", function()
		local shown = ThawFeel.ease(0.4, 0.5, FRAME, false)
		t.expect(shown > 0.4 and shown < 0.5).toBe(true)
		local frames = 0
		while shown ~= 0.5 and frames < 120 do
			shown = ThawFeel.ease(shown, 0.5, FRAME, false)
			frames += 1
		end
		t.expect(shown).toBe(0.5)
		t.expect(frames * FRAME <= 4 * ThawFeel.EASE_TIME).toBe(true)
		t.expect(ThawFeel.ease(0, 0.9, FRAME, false)).toBe(0.9) -- a large correction snaps
		t.expect(ThawFeel.ease(0.4, 0.5, FRAME, true)).toBe(0.5) -- the beam's own melt shows at once
		-- a restored melt grows in over REVEAL, from nothing
		t.expect(ThawFeel.reveal(0)).toBe(0)
		t.expect(ThawFeel.reveal(ThawFeel.REVEAL)).toBe(1)
		t.expect(ThawFeel.reveal(ThawFeel.REVEAL / 2) > 0 and ThawFeel.reveal(ThawFeel.REVEAL / 2) < 1).toBe(true)
		t.expect(ThawFeel.fade(0)).toBe(1)
		t.expect(ThawFeel.fade(ThawFeel.FADE_TIME)).toBe(0)
		local mid = ThawFeel.fade(ThawFeel.FADE_TIME / 2)
		t.expect(mid > 0 and mid < 1).toBe(true)
	end)

	t.test("A step aside avoids a tree that would hide the block from the new stance", function()
		local face = setup()
		local from = face.centre + face.n * 4
		local function frame(side: number, position: Vector3): CFrame
			return FocusFrame.camera(face, side, position, FOV, PHONE)
		end
		local function solve(visible: (Vector3) -> boolean): (boolean, number, Vector3)
			return ThawFeel.stance(face, from, nil, frame, FOV, PHONE, nil, nil, visible)
		end
		local preferred = FocusFrame.pickSide(face, from, nil)
		local near = FocusFrame.spot(face, preferred, from.Y)
		local far = FocusFrame.spot(face, -preferred, from.Y)
		local stay, side, position = solve(function(point)
			return point ~= near
		end)
		t.expect(stay).toBe(false)
		t.expect(side).toBe(-preferred)
		t.expect(position).toBe(far)
		local here, _, kept = solve(function(point)
			return point == from
		end)
		t.expect(here).toBe(true)
		t.expect(kept).toBe(from)
		local calls = 0
		local _, _, clear = solve(function()
			calls += 1
			return true
		end)
		t.expect(clear).toBe(near)
		t.expect(calls).toBe(1)
	end)

	-- Spec rev 161g (owner 2026-12-09: "you did nothing about the character blocking the camera? Before, at
	-- least he stepped aside"; QA revs 156-160: "the character and the heater partly cover the left lines").
	-- Every block the game spawns (each zone's shape at each class's smallest and largest scale), the
	-- owner's tall Coral Large, Core Ice and the Great Ice; approaches all round the block and in the rev
	-- 125 no-walk zone before the faces; a short and the longest heater; a desktop and a phone view. The
	-- character's box at its stance never lies over the face at the focus camera (rev 125 let it stand
	-- there); the stance is within reach and before the trace face, every leg of the step stays clear of
	-- the block, a re-press from the stance keeps the face and does not walk again.
	t.test("rev 161g the character steps aside out of the focus view; the stance stays in reach", function()
		local sizes: { Vector3 } = {
			Vector3.new(9.63, 7.13, 3.56), -- the owner's tall Coral Large (spec rev 160, bubble_jelly)
			Vector3.one * CoreIceLogic.SIZE,
			Vector3.one * GreatIce.SIZE,
		}
		for _, biome in Biomes.list do
			for _, cls in IceClasses.list do
				for _, sz in cls.size do
					table.insert(sizes, IceLogic.blockSize(biome.id, sz))
				end
			end
		end
		local reaches: { Vector2 } = {}
		for _, tier in { 1, #HeaterModels.recipes } do
			local tip = HeaterModels.build(tier, Instance.new("Folder")):FindFirstChild("Tip") :: Attachment
			table.insert(reaches, FocusFrame.reach(tip.Position))
		end
		local views = {
			{ aspect = 16 / 9, margin = FocusFrame.MARGIN },
			{ aspect = PHONE, margin = FocusFrame.margin(0.61, true) },
		}
		local n, stayed, aside, walked = 0, 0, 0, 0
		local rev125Worst, rev125Over = 0, 0 -- the stances rev 125 kept with the character over the face
		for _, size in sizes do
			local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, 0.45, 0)
			local half = math.max(size.X, size.Z) / 2
			local froms: { Vector3 } = {}
			for j = 0, 7 do
				local a = j / 8 * 2 * math.pi + 0.2
				for _, r in { half + 2, half + 4.5 } do
					table.insert(froms, cf.Position + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
				end
			end
			for k = 1, 2 do
				local face = FocusFrame.face(cf, size, k)
				local nf = Vector3.new(face.n.X, 0, face.n.Z).Unit
				for _, lat in { 0, 0.5 * face.hw, -0.5 * face.hw, face.hw + 1.5, -(face.hw + 1.5) } do
					for _, ahead in { 2.5, 4.5 } do
						table.insert(froms, face.centre + nf * ahead + face.u * lat)
					end
				end
			end
			for i, pos in froms do
				local from = Vector3.new(pos.X, 3, pos.Z)
				if IceLogic.surfaceDistance(cf, size, from) < 1 then
					continue
				end
				local k = FocusFrame.pickFace(cf, size, from)
				local face = FocusFrame.face(cf, size, k)
				local nf = Vector3.new(face.n.X, 0, face.n.Z).Unit
				for vi, view in views do
					local reach = reaches[(i + vi) % #reaches + 1]
					local function frame(side: number, p: Vector3): CFrame
						return FocusFrame.camera(face, side, p, FOV, view.aspect, nil, nil, view.margin)
					end
					local here, side, root, framed = ThawFeel.stance(face, from, reach, frame, FOV, view.aspect)
					local cam = framed or frame(side, root)
					local where = `size {size} face {k} from {from} aspect {view.aspect}`
					n += 1
					-- the character's box clear of the face on screen (FocusFrame.clearance: no overlap)
					local clear = ThawFeel.viewClear(cam, FOV, view.aspect, face, side, root)
					if clear < ThawFeel.VIEW_CLEAR - 1e-9 then
						t.expect(`{where}: the character over the face ({clear})`).toBe("")
						return
					end
					local flo, fhi = FocusFrame.rect(cam, FOV, view.aspect, FocusFrame.facePoints(face))
					local blo, bhi = FocusFrame.rect(cam, FOV, view.aspect, FocusFrame.bodyPoints(face, root))
					t.expect(flo ~= nil and blo ~= nil).toBe(true)
					local ox = math.min((fhi :: Vector2).X, (bhi :: Vector2).X)
						- math.max((flo :: Vector2).X, (blo :: Vector2).X)
					t.expect(ox <= 1e-9).toBe(true)
					-- within reach, before the trace face (the server's update rule needs no more than FACE_BEHIND)
					t.expect(IceLogic.surfaceDistance(cf, size, root) <= IceLogic.REACH).toBe(true)
					t.expect((root - face.centre):Dot(nf) >= ThawFeel.AHEAD_MIN - 1e-6).toBe(true)
					t.expect((root - face.centre):Dot(nf) >= -Trace.FACE_BEHIND).toBe(true)
					if here then
						stayed += 1
						t.expect((root - from).Magnitude < 1e-9).toBe(true)
						continue
					end
					-- the step: every leg clear of the block, ending at the stance
					local goal = from
					for _, p in FocusFrame.path(face, side, from) do
						for s = 1, 10 do
							local q = goal:Lerp(p, s / 10)
							t.expect(IceLogic.surfaceDistance(cf, size, Vector3.new(q.X, cf.Position.Y, q.Z)) > 0.5)
								.toBe(true)
						end
						goal = p
					end
					t.expect((goal - root).Magnitude < 1e-6).toBe(true)
					if ThawFeel.standHere(face, from, reach) then
						-- rev 125 kept it here: the character was over the face (the regression)
						aside += 1
						local s0 = ThawFeel.sideHere(face, from)
						local c0 = ThawFeel.viewClear(frame(s0, from), FOV, view.aspect, face, s0, from)
						t.expect(c0 < ThawFeel.VIEW_CLEAR).toBe(true)
						rev125Over += 1
						rev125Worst = math.min(rev125Worst, c0)
					else
						walked += 1
					end
					-- a re-press from the stance: the face stays (rev 160) and the character stays put
					t.expect(
						FocusFrame.keptAtSpot(cf, size, root, k, Trace.FACE_SLACK, IceLogic.REACH_SLACK)
							or FocusFrame.pickFace(cf, size, root, k, Trace.FACE_KEEP) == k
					).toBe(true)
					local again, side2, root2 = ThawFeel.stance(face, root, reach, frame, FOV, view.aspect)
					if not again or side2 ~= side or (root2 - root).Magnitude > 1e-9 then
						t.expect(`{where}: a re-press from the stance walks again`).toBe("")
						return
					end
				end
			end
		end
		print(
			string.format(
				"  rev 161g: %d stances, %d stayed clear, %d stepped aside (rev 125 kept them %d times over the face, down to %.2f), %d walked",
				n,
				stayed,
				aside,
				rev125Over,
				rev125Worst,
				walked
			)
		)
		t.expect(stayed > 0 and aside > 0 and walked > 0).toBe(true)
	end)

	t.test("rev 161g while tracing: a drift over the face steps aside again; the thaw spot never does", function()
		local face = FocusFrame.face(CFrame.new(0, 2.5, 0), Vector3.new(6, 5, 6), 1)
		local nf = Vector3.new(face.n.X, 0, face.n.Z).Unit
		for _, aspect in { 16 / 9, PHONE } do
			for _, side in { -1, 1 } do
				local spot = FocusFrame.spot(face, side, 3)
				local cam = FocusFrame.camera(face, side, spot, FOV, aspect)
				-- at the spot, swaying a little or stepped back from the face (FocusFrame.keep): no step
				t.expect((ThawFeel.drifted(cam, FOV, aspect, face, side, spot))).toBe(false)
				t.expect((ThawFeel.drifted(cam, FOV, aspect, face, side, spot + face.u * side * 0.3))).toBe(false)
				t.expect((ThawFeel.drifted(cam, FOV, aspect, face, side, spot - face.u * side * 0.3))).toBe(false)
				t.expect((ThawFeel.drifted(cam, FOV, aspect, face, side, spot + nf * 1.5))).toBe(false)
				-- pushed in front of the face: step aside
				local pushed = Vector3.new(face.centre.X, 3, face.centre.Z) + nf * FocusFrame.FRONT + face.u * side
				local over, clear = ThawFeel.drifted(cam, FOV, aspect, face, side, pushed)
				t.expect(over).toBe(true)
				t.expect(clear < -ThawFeel.VIEW_DRIFT).toBe(true)
			end
		end
		t.expect(ThawFeel.ASIDE_MAX >= 1 and ThawFeel.ASIDE_MAX <= 2).toBe(true)
		t.expect(ThawFeel.VIEW_DRIFT > 0 and ThawFeel.VIEW_DRIFT <= FocusFrame.GAP).toBe(true)
	end)
end
