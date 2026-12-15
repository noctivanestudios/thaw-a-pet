--!strict
-- Guide trail geometry (GAME_SPEC §9, ZON-01; spec rev 26, owner playtest 2026-12-04: the trail
-- ran straight through rocks and up a wall). Unit tests of Logic/GuideLogic, the pure half of
-- Controllers/GuideController: route cleaning, densifying and smoothing (ends kept, corners
-- rounded, never far from the walkable waypoints), path legs to the farthest gate in reach, sampling
-- along the route (horizontal arc length, a vertical step has no length, a smooth heading, the rest
-- of a route from a point), chevron placement (even spacing inside the window, flow, fades,
-- kept in place on a new route), stray detection and recompute reasons, and the ground checks
-- (walkable floor, no prop tops, no chevron across a step however low, forward on the slope); and the first-minute prompt
-- (FtueController: reached block with hysteresis, a chip that matches what is shown). The
-- PathfindingService route and the raycast probes need Play (docs/notes/ZON-01.md, trail checks).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GuideLogic = require(Shared.Logic.GuideLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local function same(a: Vector3, b: Vector3, eps: number?): boolean
	return (a - b).Magnitude <= (eps or 1e-6)
end

-- Horizontal distance from `p` to the polyline `pts`.
local function toPolyline(p: Vector3, pts: { Vector3 }): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
		local len2 = ab:Dot(ab)
		local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
		best = math.min(best, (ap - ab * t).Magnitude)
	end
	return best
end

-- The sharpest turn (degrees, horizontal) at any interior point of `pts`.
local function sharpest(pts: { Vector3 }): number
	local worst = 0
	for i = 2, #pts - 1 do
		local u = Vector3.new(pts[i].X - pts[i - 1].X, 0, pts[i].Z - pts[i - 1].Z)
		local v = Vector3.new(pts[i + 1].X - pts[i].X, 0, pts[i + 1].Z - pts[i].Z)
		if u.Magnitude > 1e-6 and v.Magnitude > 1e-6 then
			local c = math.clamp(u.Unit:Dot(v.Unit), -1, 1)
			worst = math.max(worst, math.deg(math.acos(c)))
		end
	end
	return worst
end

local L_ROUTE = { Vector3.new(0, 0, 0), Vector3.new(20, 0, 0), Vector3.new(20, 0, 20) }

return function(t: any)
	t.test("Second catch tour counts visible time and terminates after six hints", function()
		local state = { index = 1, elapsed = 0 }
		GuideLogic.advanceTour(state, 10, 6)
		t.expect(state.index).toBe(1)
		for _ = 1, 95 do
			GuideLogic.advanceTour(state, 0.25, 6)
		end
		t.expect(state.index).toBe(7)
		GuideLogic.advanceTour(state, 1, 6)
		t.expect(state.elapsed).toBe(0)
	end)
	t.test("First thaw hand only marks pixels that select the suggested ice", function()
		local guide = require(Shared.Logic.GuideTarget) :: any
		local target =
			{ CFrame = CFrame.new(80, 60, 0) * CFrame.Angles(0, math.pi / 2, 0), Size = Vector3.new(2, 4, 12) }
		local other = {}
		local visible, probes = true, 0
		local camera = {
			WorldToViewportPoint = function(_, p: Vector3)
				return p, visible
			end,
		}
		local function pick(point: Vector2): any
			probes += 1
			return if point.X > 82 then target else other
		end
		local aim = guide.tapPoint(target, camera, pick)
		t.expect(aim ~= nil and aim.X > 82 and aim.Y == 60).toBe(true)
		t.expect(probes <= 7).toBe(true)
		t.expect(guide.tapPoint(target, camera, function()
			return other
		end) == nil).toBe(true)
		probes = 0
		visible = false
		t.expect(guide.tapPoint(target, camera, pick) == nil).toBe(true)
		t.expect(probes).toBe(0)
		visible = true
		local center = guide.tapPoint(target, camera, function()
			probes += 1
			return target
		end)
		t.expect(center == Vector2.new(80, 60)).toBe(true)
		t.expect(probes).toBe(1)
		local shifted = guide.tapPoint(target, camera, function(point: Vector2)
			t.expect(point.Y > 61).toBe(true)
			return target
		end, function(point: Vector2)
			return point.Y <= 61
		end)
		t.expect(shifted ~= nil and shifted.Y > 61).toBe(true)
		-- The avatar can cover the centre and both axes on approach.
		-- A top corner of the rotated face still has a clear tap.
		local corner = guide.tapPoint(target, camera, function()
			return target
		end, function(point: Vector2)
			return math.abs(point.X - 80) < 2 or point.Y <= 61
		end)
		t.expect(corner ~= nil and math.abs(corner.X - 80) >= 2 and corner.Y > 61).toBe(true)
	end)

	t.test("Tap ring prefers clearance above the hair but preserves the only selectable pixel", function()
		local guide = require(Shared.Logic.GuideTarget) :: any
		local block = { CFrame = CFrame.new(330, 114, 0), Size = Vector3.new(80, 90, 80) }
		local camera = {
			WorldToViewportPoint = function(_, p: Vector3)
				return Vector3.new(p.X, 228 - p.Y, p.Z), true
			end,
		}
		local view = Vector2.new(666, 374)
		local function fits(point: Vector2): boolean
			return guide.ringFits(point, view, function(p: Vector2)
				return p.Y >= 128
			end)
		end
		local function pick()
			return block
		end
		local middle = Vector2.new(330, 114)
		t.expect(fits(middle)).toBe(false)
		t.expect(fits(Vector2.new(5, 90))).toBe(false)
		local above = guide.tapPoint(block, camera, pick, nil, fits)
		t.expect(above ~= nil and above.Y < 90 and fits(above)).toBe(true)
		t.expect(guide.tapPoint(block, camera, function(point: Vector2)
			return if point == middle then block else nil
		end, nil, fits) == middle).toBe(true)
		local calls = 0
		t.expect(guide.tapPoint(block, camera, pick, nil, function()
			calls += 1
			return false
		end) == middle).toBe(true)
		t.expect(calls).toBe(4)
	end)

	t.test("First tap keeps the palm off the head and inside a phone screen", function()
		local guide = require(Shared.Logic.GuideTarget)
		local screen = Vector2.new(666, 374)
		local tap = Vector2.new(333, 180)
		t.expect(guide.handSide(tap, screen, nil)).toBe(0)
		t.expect(guide.handSide(tap, screen, function(p: Vector2)
			return p.Y > 190
		end)).toBe(-1)
		t.expect(guide.handSide(tap, screen, function(p: Vector2)
			return p.Y > 190 or p.X < 330
		end)).toBe(1)
		t.expect(guide.handSide(Vector2.new(8, 360), screen, nil)).toBe(1)
		t.expect(guide.handSide(Vector2.new(660, 360), screen, nil)).toBe(-1)
		t.expect(guide.handSide(tap, screen, function()
			return true
		end) == nil).toBe(true)
	end)

	t.test("The first thaw keeps the palm off a downward crack without moving the touch point", function()
		local guide = require(Shared.Logic.GuideTarget)
		local screen = Vector2.new(666, 374)
		local aim = Vector2.new(320, 120)
		local function side(press: Vector2, delta: Vector2): number?
			return guide.handSide(press, screen, function(palm: Vector2)
				return guide.coversStroke(palm, aim, aim + delta)
			end)
		end
		t.expect(side(aim, Vector2.new(0, 50))).toBe(1)
		t.expect(side(aim, Vector2.new(0, -50))).toBe(0)
		t.expect(side(aim, Vector2.zero)).toBe(0)
		t.expect(side(aim + Vector2.new(0, 70), Vector2.new(0, 50))).toBe(0)
		t.expect(side(aim + Vector2.new(0, 70), Vector2.new(0, 100))).toBe(1)
	end)

	t.test("Transparent roots cannot hide a visible head from the guide ray", function()
		local guide = require(Shared.Logic.GuideTarget) :: any
		local root = { Transparency = 1, LocalTransparencyModifier = 0 }
		local head = { Transparency = 0, LocalTransparencyModifier = 0 }
		local parts = { root, head }
		local visible = {}
		t.expect(guide.updateCover(parts, visible)).toBe(true)
		t.expect(#visible == 1 and visible[1] == head).toBe(true)
		t.expect(guide.updateCover(parts, visible)).toBe(false)
		head.LocalTransparencyModifier = 1
		t.expect(guide.updateCover(parts, visible)).toBe(true)
		t.expect(#visible).toBe(0)
		head.LocalTransparencyModifier = 0
		t.expect(guide.updateCover(parts, visible)).toBe(true)
		t.expect(#visible == 1 and visible[1] == head).toBe(true)
	end)

	t.test("Pick the nearest available surface every scan and respect a voluntary focus", function()
		local pick = (require(Shared.Logic.GuideTarget) :: any).pick
		local biome = (require(Shared.Config.Biomes) :: any).starter.id
		local function block(id: string, x: number, width: number): any
			local attrs: any = { BlockId = id, Heat = 10, Biome = biome }
			return {
				Parent = true,
				attrs = attrs,
				IsA = function()
					return true
				end,
				GetAttribute = function(_, key: string)
					return attrs[key]
				end,
				CFrame = CFrame.new(x, 0, 0),
				Position = Vector3.new(x, 0, 0),
				Size = Vector3.new(width, 2, 2),
			}
		end
		local a, b = block("a", 10, 10), block("b", 7, 2)
		local function target(x: number, focus: string?)
			return pick({ b, a }, Vector3.new(x, 0, 0), 7, 10, focus, function(p: any)
				return p.cool
			end)
		end
		t.expect(target(0)).toBe(a)
		t.expect(target(0, "b")).toBe(b)
		local guide = require(Shared.Logic.GuideTarget) :: any
		local function visible(focus: string?)
			return guide.pick(
				{ a, b },
				Vector3.zero,
				7,
				10,
				focus,
				function()
					return nil
				end,
				nil,
				nil,
				function(part: any)
					return part == b
				end
			)
		end
		t.expect(visible(nil)).toBe(b)
		t.expect(visible("a")).toBe(a)
		local function press(marked: any, single: boolean?)
			return guide.nearby(if single then { b } else { b, a }, CFrame.new(), 7, 10, marked, function(p: any)
				return p.cool
			end)
		end
		-- The larger surface is closer even though its centre is further away.
		t.expect(press(nil)).toBe(b)
		t.expect(press(target(0))).toBe(a)
		a.attrs.ReservedBy = 6
		t.expect(press(a)).toBe(b)
		a.attrs.ReservedBy = nil
		b.cool = 1
		t.expect(press(b)).toBe(a)
		t.expect(press(b, true)).toBe(b) -- keep a refusal cue when every option is blocked
		b.cool = nil
		for field, value in { OwnerId = 6, ReservedBy = 6, Heat = 11, Cracked = true } do
			local old = b.attrs[field]
			b.attrs[field] = value
			t.expect(guide.available(b, 7, 10)).toBe(false)
			t.expect(press(b)).toBe(a)
			b.attrs[field] = old
		end
		b.attrs.ReservedBy = 6
		b.attrs.CoThaw = true
		t.expect(guide.available(b, 7, 10)).toBe(false)
		t.expect(press(nil)).toBe(b)
		b.attrs.HelperIds = ",3,17,"
		t.expect(press(nil)).toBe(a)
		b.attrs.HelperIds = ",3,7,"
		t.expect(press(nil)).toBe(b)
		b.attrs.HelperIds = ",3,4,"
		b.attrs.CoThaw = nil
		b.attrs.Kind = "core"
		t.expect(press(nil)).toBe(b)
		b.attrs.HelperIds = nil
		b.attrs.Kind = nil
		b.attrs.ReservedBy = nil
		b.CFrame = CFrame.new(12, 0, 0)
		t.expect(press(b)).toBe(a)
		t.expect(press(b, true)).toBe(nil)
		b.CFrame = CFrame.new(-6, 0, 0)
		t.expect(target(0)).toBe(a)
		t.expect(target(-1)).toBe(b)
		b.cool = 1
		t.expect(target(-1)).toBe(a)
		b.cool = nil
		for field, value in { OwnerId = 6, ReservedBy = 6, Heat = 11, Cracked = true, Biome = "invalid" } do
			local old = b.attrs[field]
			b.attrs[field] = value
			t.expect(target(-1)).toBe(a)
			b.attrs[field] = old
		end
		b.attrs.ReservedBy = 7
		t.expect(target(-1)).toBe(b)
		b.attrs.Biome = "amber"
		b.Position = Vector3.new(0, 0, 0)
		t.expect(target(-1)).toBe(a)
		t.expect(pick({ a, b }, Vector3.new(-1, 0, 0), 7, 10, nil, function()
			return nil
		end, { birch = true, amber = true })).toBe(b)
		b.attrs.Biome = biome
		b.Parent = nil
		t.expect(target(-1)).toBe(a)
	end)
	t.test("Your Pen waits for a first catch and returns on rejoin", function()
		t.expect(GuideLogic.showPen(nil)).toBe(false)
		t.expect(GuideLogic.showPen({ freed = 0 })).toBe(false)
		t.expect(GuideLogic.showPen({ freed = 1 })).toBe(true)
		t.expect(GuideLogic.showPen({ freed = 32 })).toBe(true)
	end)
	t.test(
		"route shape: near points merged, ends kept, long segments split, corners rounded close to the path",
		function()
			-- clean: a point within MIN_GAP of the previous one goes; the true end replaces its neighbour
			local a, b = Vector3.new(0, 0, 0), Vector3.new(10, 0, 0)
			local cleaned = GuideLogic.clean({ a, a + Vector3.new(0.1, 0, 0), b, b + Vector3.new(0.1, 0, 0) })
			t.expect(#cleaned).toBe(2)
			t.expect(same(cleaned[1], a)).toBe(true)
			t.expect(same(cleaned[2], b + Vector3.new(0.1, 0, 0))).toBe(true)
			-- densify: no segment longer than MAX_SEGMENT, the original points stay
			local dense = GuideLogic.densify({ a, Vector3.new(30, 0, 0) })
			t.expect(#dense).toBe(9) -- 30 studs in 8 pieces of 3.75
			for i = 2, #dense do
				t.expect(GuideLogic.flat(dense[i - 1], dense[i]) <= GuideLogic.MAX_SEGMENT + 1e-6).toBe(true)
			end
			t.expect(same(dense[#dense], Vector3.new(30, 0, 0))).toBe(true)
			-- the built L route: both ends kept, the corner rounded but never more than a stud off the
			-- walkable waypoints, the length a little shorter than the 40 studs of the raw L
			local route = GuideLogic.build(L_ROUTE)
			t.expect(same(route.points[1], L_ROUTE[1])).toBe(true)
			t.expect(same(route.points[#route.points], L_ROUTE[3])).toBe(true)
			t.expect(sharpest(L_ROUTE)).toBe(90)
			t.expect(sharpest(route.points) < 30).toBe(true)
			for _, p in route.points do
				t.expect(toPolyline(p, L_ROUTE) <= 1 + 1e-6).toBe(true)
			end
			t.expect(route.total < 40 and route.total > 38.5).toBe(true)
			t.expect(near(route.cum[1], 0)).toBe(true)
			t.expect(near(route.cum[#route.cum], route.total)).toBe(true)
			-- a long gate fallback segment is split before smoothing, so its corners move <= 1 stud
			local gates = { Vector3.new(0, 0, 0), Vector3.new(0, 0, -200), Vector3.new(80, 0, -230) }
			local long = GuideLogic.build(gates)
			for _, p in long.points do
				t.expect(toPolyline(p, gates) <= 1 + 1e-6).toBe(true)
			end
			-- a straight route stays straight
			for _, p in GuideLogic.build({ a, Vector3.new(50, 0, 0) }).points do
				t.expect(near(p.Z, 0)).toBe(true)
			end
			-- the gate fallback: the start, then the gate waypoints lowered to the floor
			local fb = GuideLogic.fallback(Vector3.new(1, 0, 2), { Vector3.new(0, 3, -10), Vector3.new(5, 3, -40) }, 3)
			t.expect(#fb).toBe(3)
			t.expect(same(fb[1], Vector3.new(1, 0, 2))).toBe(true)
			t.expect(same(fb[2], Vector3.new(0, 0, -10))).toBe(true)
			t.expect(same(fb[3], Vector3.new(5, 0, -40))).toBe(true)
			-- the goal pulled back towards the player (a target inside a solid block), never past them
			local goal, from = Vector3.new(0, 0, 0), Vector3.new(10, 1, 0)
			t.expect(same(GuideLogic.pullBack(goal, from, 6), Vector3.new(6, 0, 0))).toBe(true)
			t.expect(same(GuideLogic.pullBack(goal, from, 20), Vector3.new(10, 0, 0))).toBe(true)
			t.expect(same(GuideLogic.pullBack(goal, from, 0), goal)).toBe(true)
			-- one path leg: to the farthest chain point within LEG_REACH, at least the first
			local R = GuideLogic.LEG_REACH
			local origin = Vector3.new(0, 0, 0)
			local chain =
				{ Vector3.new(0, 3, -(R - 200)), Vector3.new(0, 3, -(R - 50)), Vector3.new(10, 3, -(R + 100)) }
			t.expect(GuideLogic.legEnd(origin, chain)).toBe(2)
			t.expect(GuideLogic.legEnd(origin, { Vector3.new(0, 3, -(R + 50)), Vector3.new(0, 3, -(R + 200)) })).toBe(1)
			t.expect(GuideLogic.legEnd(origin, { Vector3.new(30, 3, -40) })).toBe(1)
			t.expect(GuideLogic.legEnd(origin, chain, 1e6)).toBe(3)
		end
	)

	t.test("sampling: horizontal arc length, a vertical step has no length, probes every 2 studs", function()
		local straight = GuideLogic.build({ Vector3.new(0, 0, 0), Vector3.new(40, 0, 0) })
		t.expect(near(straight.total, 40)).toBe(true)
		t.expect(same(GuideLogic.pointAt(straight, 10), Vector3.new(10, 0, 0))).toBe(true)
		t.expect(same(GuideLogic.pointAt(straight, -5), Vector3.new(0, 0, 0))).toBe(true)
		t.expect(same(GuideLogic.pointAt(straight, 99), Vector3.new(40, 0, 0))).toBe(true)
		-- a step 3 studs up at x = 10 (lengths only; build would merge the stacked points)
		local stepPts = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(10, 3, 0), Vector3.new(20, 3, 0) }
		local cum, total = GuideLogic.lengths(stepPts)
		t.expect(near(total, 20)).toBe(true)
		t.expect(near(cum[2], cum[3])).toBe(true)
		local step = { points = stepPts, cum = cum, total = total }
		t.expect(same(GuideLogic.pointAt(step, 15), Vector3.new(15, 3, 0))).toBe(true)
		t.expect(same(GuideLogic.pointAt(step, 5), Vector3.new(5, 0, 0))).toBe(true)
		-- bracket: the probe interval holding a distance, searched from any hint
		local s = { 0, 2, 4, 6, 7 }
		for _, hint in { 1, 2, 4, 9 } do
			local i, f = GuideLogic.bracket(s, #s, 5, hint)
			t.expect(i).toBe(3)
			t.expect(near(f, 0.5)).toBe(true)
		end
		t.expect((GuideLogic.bracket(s, 1, 5, 1))).toBe(nil)
		-- heading: along the route, the same from any hint, turning smoothly round a corner (a
		-- chevron drifting through the bend never snaps by more than a few degrees per 0.1 stud)
		local L = GuideLogic.build(L_ROUTE)
		t.expect(GuideLogic.heading(L, 5, 1).Unit:Dot(Vector3.new(1, 0, 0)) > 0.999).toBe(true)
		t.expect(GuideLogic.heading(L, L.total - 5, 1).Unit:Dot(Vector3.new(0, 0, 1)) > 0.999).toBe(true)
		local prev: Vector3? = nil
		local hint, worst = 1, 0
		for k = 0, math.floor(L.total * 10) do
			local d, j = GuideLogic.heading(L, k / 10, hint)
			t.expect(same(d, (GuideLogic.heading(L, k / 10, 1)))).toBe(true)
			hint = j
			local dir = Vector3.new(d.X, 0, d.Z).Unit
			if prev then
				worst = math.max(worst, math.deg(math.acos(math.clamp(prev:Dot(dir), -1, 1))))
			end
			prev = dir
		end
		t.expect(worst < 6).toBe(true)
		-- tail: the rest of a route from a distance along it, measured from there, on the same points
		local tl = GuideLogic.tail(L, 10)
		t.expect(near(tl.total, L.total - 10)).toBe(true)
		t.expect(same(tl.points[1], GuideLogic.pointAt(L, 10))).toBe(true)
		t.expect(same(tl.points[#tl.points], L.points[#L.points])).toBe(true)
		t.expect(near(tl.cum[1], 0)).toBe(true)
		t.expect(near(tl.cum[#tl.cum], tl.total)).toBe(true)
		for _, d in { 0, 3.3, 12, 25 } do
			t.expect(same(GuideLogic.pointAt(tl, d), GuideLogic.pointAt(L, 10 + d), 1e-5)).toBe(true)
		end
		t.expect(#GuideLogic.tail(L, L.cum[5]).points).toBe(#L.points - 4) -- no doubled start point
		t.expect(near(GuideLogic.tail(L, 0).total, L.total)).toBe(true)
		-- probes: every PROBE_STEP studs plus the end, never beyond PROBE_LENGTH
		local out = {}
		t.expect(GuideLogic.probes(7, out)).toBe(5)
		t.expect(out[4]).toBe(6)
		t.expect(out[5]).toBe(7)
		local n = GuideLogic.probes(300, out)
		t.expect(n).toBe(GuideLogic.PROBE_LENGTH / GuideLogic.PROBE_STEP + 1)
		t.expect(out[n]).toBe(GuideLogic.PROBE_LENGTH)
		for i = 2, n do
			t.expect(out[i] - out[i - 1] <= GuideLogic.PROBE_STEP + 1e-9).toBe(true)
		end
		t.expect(GuideLogic.probes(0, out)).toBe(1)
	end)

	t.test(
		"chevrons: evenly spaced inside the window, flow forward, fade at both ends, stay put on a new route",
		function()
			local S = GuideLogic.SPACING
			local out = {}
			local progress, total, shift = 10, 200, 1.3
			local n = GuideLogic.markers(progress, total, shift, out)
			t.expect(n >= 12 and n <= GuideLogic.MAX_MARKERS).toBe(true)
			t.expect(out[1] >= progress + GuideLogic.NEAR_GAP).toBe(true)
			t.expect(out[1] < progress + GuideLogic.NEAR_GAP + S).toBe(true)
			t.expect(out[n] <= progress + GuideLogic.WINDOW + 1e-9).toBe(true)
			for i = 1, n do
				t.expect(near((out[i] - shift) % S, 0, 1e-6) or near((out[i] - shift) % S, S, 1e-6)).toBe(true)
				if i > 1 then
					t.expect(near(out[i] - out[i - 1], S)).toBe(true)
				end
			end
			-- only the next WINDOW studs are ever drawn
			t.expect((n - 1) * S <= GuideLogic.WINDOW).toBe(true)
			-- near the end of the route: nothing on its last END_GAP studs; at the end: nothing
			n = GuideLogic.markers(180, 200, 0, out)
			t.expect(out[n] <= 200 - GuideLogic.END_GAP + 1e-9).toBe(true)
			t.expect(GuideLogic.markers(199, 200, 0, out)).toBe(0)
			-- fades: zero right in front of the player, full in the middle, zero at the window's end and
			-- at the route's end
			t.expect(near(GuideLogic.alpha(progress + GuideLogic.NEAR_GAP, progress, total), 0)).toBe(true)
			t.expect(near(GuideLogic.alpha(progress + 25, progress, total), 1)).toBe(true)
			t.expect(near(GuideLogic.alpha(progress + GuideLogic.WINDOW, progress, total), 0)).toBe(true)
			t.expect(near(GuideLogic.alpha(total - GuideLogic.END_GAP, 170, total), 0)).toBe(true)
			t.expect(GuideLogic.alpha(total - 4, 170, total) < GuideLogic.alpha(total - 8, 170, total)).toBe(true)
			-- flow: one second later every chevron stands FLOW studs further along
			local d = (GuideLogic.shift(5.0, 0.7) + GuideLogic.FLOW - GuideLogic.shift(6.0, 0.7)) % S
			t.expect(near(d, 0, 1e-6) or near(d, S, 1e-6)).toBe(true)
			-- a new route from where the player stands now: rebase keeps every chevron at the same
			-- distance in front of the player, so nothing jumps
			local now, base = 12.34, 0.9
			local oldP, newP = 13.7, 0.4
			local a = {}
			local na = GuideLogic.markers(oldP, 500, GuideLogic.shift(now, base), a)
			local b = {}
			local nb = GuideLogic.markers(newP, 500, GuideLogic.shift(now, GuideLogic.rebase(base, oldP, newP)), b)
			t.expect(na).toBe(nb)
			for i = 1, na do
				t.expect(near(a[i] - oldP, b[i] - newP, 1e-6)).toBe(true)
			end
		end
	)

	t.test("lead-in (owner 2026-12-04): the trail starts under the player and blends into the route", function()
		local J = GuideLogic.JOIN
		t.expect(J > GuideLogic.NEAR_GAP).toBe(true) -- the first chevrons are still on the blend
		t.expect(GuideLogic.JOIN_MAX <= GuideLogic.STRAY).toBe(true)
		-- full offset at (and behind) the player, none from JOIN studs ahead, falling in between
		t.expect(GuideLogic.leadIn(50, 50)).toBe(1)
		t.expect(GuideLogic.leadIn(48, 50)).toBe(1)
		t.expect(GuideLogic.leadIn(50 + J, 50)).toBe(0)
		t.expect(GuideLogic.leadIn(50 + 2 * J, 50)).toBe(0)
		local prev = 1
		for k = 1, 19 do
			local s = 50 + J * k / 20
			local w, dw = GuideLogic.leadIn(s, 50)
			t.expect(w < prev and w > 0).toBe(true)
			-- the slope matches the weights on either side (a chevron faces along the blended line)
			local h = 1e-4
			local numeric = ((GuideLogic.leadIn(s + h, 50)) - (GuideLogic.leadIn(s - h, 50))) / (2 * h)
			t.expect(near(dw, numeric, 1e-5)).toBe(true)
			prev = w
		end
		-- the first visible chevron (NEAR_GAP ahead) carries most of the offset: the line starts at the player
		t.expect((GuideLogic.leadIn(50 + GuideLogic.NEAR_GAP, 50)) > 0.7).toBe(true)
		-- on flat ground the shift is horizontal; on a slope the point stays on the ground plane
		local base = Vector3.new(4, 2, -3)
		t.expect(same(GuideLogic.leadPoint(base, Vector3.new(0, 1, 0), Vector3.new(2, 0, 1)), Vector3.new(6, 2, -2)))
			.toBe(true)
		local slope = Vector3.new(0.3, 1, 0.2).Unit
		local moved = GuideLogic.leadPoint(base, slope, Vector3.new(-2.5, 0, 1.5))
		t.expect(near((moved - base):Dot(slope), 0, 1e-6)).toBe(true)
		t.expect(near(moved.X - base.X, -2.5) and near(moved.Z - base.Z, 1.5)).toBe(true)
	end)

	t.test("stray detection: progress along the route, off by more than STRAY studs means a new route", function()
		local route = GuideLogic.build(L_ROUTE)
		local s, dist = GuideLogic.locate(route, Vector3.new(10, 3, 3), 1)
		t.expect(near(s, 10, 0.05)).toBe(true)
		t.expect(near(dist, 3, 0.05)).toBe(true)
		t.expect(GuideLogic.strayed(dist)).toBe(false)
		local _, far = GuideLogic.locate(route, Vector3.new(10, 0, 12), 1)
		t.expect(GuideLogic.strayed(far)).toBe(true)
		t.expect(GuideLogic.needsRoute(0, far, 10, 140, 39, true)).toBe("strayed")
		-- a route that turns back past the player: the return leg 2 studs away never steals the
		-- progress from the leg the player walks on (4 studs away)
		local u = GuideLogic.build({
			Vector3.new(0, 0, 0),
			Vector3.new(30, 0, 0),
			Vector3.new(30, 0, 6),
			Vector3.new(0, 0, 6),
		})
		local us, ud, ui = GuideLogic.locate(u, Vector3.new(5, 0, 4), 1)
		t.expect(us < 10).toBe(true)
		t.expect(near(ud, 4, 0.05)).toBe(true)
		-- walking on, the hint follows the player round the bend onto the return leg
		local hint = ui
		for x = 6, 29 do
			_, _, hint = GuideLogic.locate(u, Vector3.new(x, 0, 0), hint)
		end
		for x = 29, 5, -1 do
			us, ud, hint = GuideLogic.locate(u, Vector3.new(x, 0, 6), hint)
		end
		t.expect(us > 55).toBe(true)
		t.expect(near(ud, 0, 0.05)).toBe(true)
		-- the other reasons: age (only for the gate line: a path is never renewed on a timer, so its
		-- chevrons never shift sideways), and a window running past the probed or path-walked part
		t.expect(GuideLogic.needsRoute(GuideLogic.REFRESH, 0, 0, 140, 300, false)).toBe("refresh")
		t.expect(GuideLogic.needsRoute(GuideLogic.REFRESH, 0, 0, 140, 300, true)).toBe(nil)
		t.expect(GuideLogic.needsRoute(60, 0, 0, 140, 300, true)).toBe(nil)
		t.expect(GuideLogic.needsRoute(1, 0, 100, 140, 300, false)).toBe("ahead")
		t.expect(GuideLogic.needsRoute(1, 0, 100, 140, 300, true)).toBe("ahead")
		t.expect(GuideLogic.needsRoute(1, 0, 50, 140, 300, true)).toBe(nil)
		t.expect(GuideLogic.needsRoute(1, 0, 100, 120, 120, true)).toBe(nil) -- all probed: no reason
		-- a path to a gate 60 studs on, then the gate line: a new leg before the window passes the gate
		t.expect(GuideLogic.needsRoute(1, 0, 10, 60, 300, true)).toBe("ahead")
		t.expect(GuideLogic.needsRoute(1, 0, 5, 60, 300, true)).toBe(nil)
		-- an empty route is always strayed from
		local _, none = GuideLogic.locate({ points = {}, cum = {}, total = 0 }, Vector3.new(), 1)
		t.expect(GuideLogic.strayed(none)).toBe(true)
	end)

	t.test("ground: walkable floor only, no chevron across a step, forward follows the slope", function()
		-- floor at the route's height; wall faces and prop tops are not floor
		t.expect(GuideLogic.walkable(1, 0.1, 0, 0)).toBe(true)
		t.expect(GuideLogic.walkable(0.3, 0.1, 0, 0)).toBe(false)
		t.expect(GuideLogic.walkable(1, 3, 0, 0)).toBe(false)
		-- a gate line at ground height (bias: the walks, 0.44 up): the pen floor (0.8) is floor, a
		-- rock or log top 1.9 studs up is not (Codex/reviewer: chevrons sat on low props)
		t.expect(GuideLogic.walkable(1, 0.8, 0, 0.44)).toBe(true)
		t.expect(GuideLogic.walkable(1, 0, 0, 0.44)).toBe(true)
		t.expect(GuideLogic.walkable(1, 1.9, 0, 0.44)).toBe(false)
		t.expect(GuideLogic.walkable(1, 1.5, 0, 0.44)).toBe(false)
		-- waypoints all half a stud under the floor: the bias (median) absorbs it, a prop hit does not
		-- move the median
		local bias = GuideLogic.floorBias({ 0.4, 0.5, 3.0, 0.45, 0.5 })
		t.expect(near(bias, 0.5)).toBe(true)
		t.expect(GuideLogic.walkable(1, 0.5, 0, bias)).toBe(true)
		t.expect(GuideLogic.floorBias({})).toBe(0)
		t.expect(near(GuideLogic.floorBias({ 1, 2 }), 1.5)).toBe(true)
		-- a chevron lies only between two probes on one floor: the height between them is what their
		-- slopes predict. Flat floors at different heights (a walk's edge 0.44, a pen floor 0.8 or
		-- 0.36 above a walk) are a step, however low; a ramp of any walkable slope is not.
		local up = Vector3.new(0, 1, 0)
		local o = Vector3.new(0, 0, 0)
		t.expect(GuideLogic.span(o, up, Vector3.new(2, 0, 0), up)).toBe(true)
		t.expect(GuideLogic.span(o, up, Vector3.new(2, 0.1, 0), up)).toBe(true) -- uneven tiles
		for _, h in { 0.36, 0.44, 0.8, 3 } do
			t.expect(GuideLogic.span(o, up, Vector3.new(2, h, 0), up)).toBe(false)
			t.expect(GuideLogic.span(Vector3.new(0, h, 0), up, Vector3.new(0, 0, 2), up)).toBe(false)
		end
		local rising = Vector3.new(-0.75, 1, 0).Unit -- a ~37 degree ramp rising along +X
		t.expect(GuideLogic.span(o, rising, Vector3.new(2, 1.5, 0), rising)).toBe(true)
		t.expect(GuideLogic.span(o, rising, Vector3.new(2, -1.5, 0), rising)).toBe(false)
		t.expect(GuideLogic.span(Vector3.new(2, 1.5, 0), rising, o, rising)).toBe(true) -- walked down
		-- across the ramp (no rise along the step), and onto the ramp from the flat floor at its foot
		t.expect(GuideLogic.span(o, rising, Vector3.new(0, 0, 2), rising)).toBe(true)
		t.expect(GuideLogic.span(o, up, Vector3.new(2, 0.75, 0), rising)).toBe(true)
		-- probes over the step route (flat floors): only the pair across the step is refused
		local stepPts = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(10, 3, 0), Vector3.new(20, 3, 0) }
		local cum, total = GuideLogic.lengths(stepPts)
		local step = { points = stepPts, cum = cum, total = total }
		local s = {}
		local n = GuideLogic.probes(total, s)
		local refused = 0
		for i = 1, n - 1 do
			local pa, pb = GuideLogic.pointAt(step, s[i]), GuideLogic.pointAt(step, s[i + 1])
			if not GuideLogic.span(pa, up, pb, up) then
				refused += 1
				t.expect(pa.X <= 10 and pb.X >= 10).toBe(true)
			end
		end
		t.expect(refused).toBe(1)
		-- forward: the route direction laid on the ground plane
		t.expect(same(GuideLogic.forward(Vector3.new(2, 0, 0), up), Vector3.new(1, 0, 0))).toBe(true)
		local slope = Vector3.new(-1, 2, 0).Unit
		local f = GuideLogic.forward(Vector3.new(1, 0, 0), slope)
		t.expect(f ~= nil).toBe(true)
		local fv = f :: Vector3
		t.expect(near(fv:Dot(slope), 0)).toBe(true)
		t.expect(fv.X > 0 and fv.Y > 0).toBe(true) -- up the slope
		t.expect(near(fv.Magnitude, 1)).toBe(true)
		t.expect(GuideLogic.forward(Vector3.new(0, 1, 0), up)).toBe(nil)
	end)

	t.test("FTUE reach 2026-12-04: the trail ends and the hand shows only where the block can be tapped", function()
		-- arriving at the trail's radius round the centre puts the player within reach of the surface,
		-- whatever way the block faces
		for _, size in { Vector3.new(3.9, 3.1, 2.6), Vector3.new(16.1, 12, 6), Vector3.new(10, 16, 10) } do
			local r = GuideLogic.blockRadius(size, IceLogic.REACH)
			for k = 0, 23 do
				local yaw = k / 24 * 2 * math.pi
				local cf = CFrame.new(0, 3, 0) * CFrame.Angles(0, yaw, 0)
				for j = 0, 15 do
					local a = j / 16 * 2 * math.pi
					local p = Vector3.new(math.cos(a) * r, 3, math.sin(a) * r)
					t.expect(IceLogic.surfaceDistance(cf, size, p) <= IceLogic.REACH + 1e-4).toBe(true) -- float32 vectors
				end
			end
		end
		-- the hand: on the block only while it can be tapped, on the first seam in focus on it
		local reach = IceLogic.REACH
		t.expect(GuideLogic.hand(true, reach - 0.5, reach, "none", false)).toBe("block")
		t.expect(GuideLogic.hand(true, reach + 0.5, reach, "none", false)).toBe(nil) -- walked back: chip only
		t.expect(GuideLogic.hand(true, reach + 5, reach, "this", false)).toBe("seam")
		t.expect(GuideLogic.hand(true, 2, reach, "other", false)).toBe(nil)
		t.expect(GuideLogic.hand(false, 2, reach, "none", false)).toBe(nil)
		t.expect(GuideLogic.hand(true, 2, reach, "none", true)).toBe(nil)
		-- the chip says tap/click exactly where the hand shows on the block
		t.expect(GuideLogic.prompt(true, reach - 0.5, reach, nil, "ftue", true, false)).toBe("tap")
		t.expect(GuideLogic.prompt(true, reach + 0.5, reach, nil, "ftue", true, false)).toBe("closer")
	end)

	t.test("FTUE prompt: the chip never claims arrows that are not shown, no silent 36-48 stud band", function()
		local NEAR, REGUIDE = 36, 12
		-- a block first known 46 studs away is not reached: the trail leads to it (Codex finding)
		t.expect(GuideLogic.reached(nil, "b1", 46, NEAR, REGUIDE)).toBe(nil)
		-- reached within NEAR, kept while walking back up to NEAR + REGUIDE, lost beyond it
		t.expect(GuideLogic.reached(nil, "b1", 30, NEAR, REGUIDE)).toBe("b1")
		t.expect(GuideLogic.reached("b1", "b1", 46, NEAR, REGUIDE)).toBe("b1")
		t.expect(GuideLogic.reached("b1", "b1", 49, NEAR, REGUIDE)).toBe(nil)
		-- another target, or none: nothing reached
		t.expect(GuideLogic.reached("b1", "b2", 46, NEAR, REGUIDE)).toBe(nil)
		t.expect(GuideLogic.reached("b1", nil, 10, NEAR, REGUIDE)).toBe(nil)
		-- the chip
		local function prompt(
			reached: boolean,
			d: number,
			trail: string?,
			hasTarget: boolean,
			focused: boolean?
		): string?
			return GuideLogic.prompt(reached, d, NEAR, trail, "ftue", hasTarget, focused)
		end
		t.expect(prompt(true, 20, nil, true)).toBe("tap") -- reached, not in focus: tap the block itself
		t.expect(prompt(true, 20, nil, true, true)).toBe("trace") -- in Thaw focus the seams show
		t.expect(prompt(true, 46, nil, true)).toBe("closer") -- walked back: the hand still marks it
		t.expect(prompt(false, 46, "ftue", true)).toBe("walk") -- the trail shows
		t.expect(prompt(false, 200, "ftue", false)).toBe("walk") -- the trail into the zone
		t.expect(prompt(false, math.huge, nil, false)).toBe("explore") -- in the zone, no block known
		t.expect(prompt(false, 200, "home", true)).toBe(nil) -- the player's own Home trail
		t.expect(prompt(false, math.huge, "home", false)).toBe(nil)
		t.expect(prompt(false, 46, nil, true)).toBe(nil) -- a target without a trail: no false claim
		-- A path can be active while its short last leg draws zero chevrons.
		t.expect(GuideLogic.prompt(false, 10.94, 8, "ftue", "ftue", true, false, false)).toBe("closer")
		t.expect(GuideLogic.prompt(false, 10.94, 8, "ftue", "ftue", true, false, true)).toBe("walk")
		t.expect(GuideLogic.prompt(false, math.huge, 8, "ftue", "ftue", false, false, false)).toBe("explore")
		t.expect(GuideLogic.prompt(false, 10.94, 8, "home", "ftue", true, false, false)).toBe(nil)
		t.expect(GuideLogic.prompt(true, 7, 8, nil, "ftue", true, false, false)).toBe("tap")
		-- "walk" only ever with the ftue trail, whatever else holds
		for _, reached in { false, true } do
			for _, d in { 10, 40, 46, 60, math.huge } do
				for _, trail in { "ftue", "home", "" } do
					for _, has in { false, true } do
						local tr: string? = if trail ~= "" then trail else nil
						local p = prompt(reached, d, tr, has)
						t.expect(p ~= "walk" or tr == "ftue").toBe(true)
						t.expect(p ~= "trace" or (reached and d <= NEAR)).toBe(true)
					end
				end
			end
		end
	end)
end
