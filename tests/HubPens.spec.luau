--!strict
-- Spec rev 142 (owner 2026-12-08, design/owner-input/2026-12-08-pen-overlap.md: "it doesn't look symmetric;
-- the side pen slightly overlaps the free space of the central one"): the hub's pens are architecture in
-- straight rows, so every pen covers the same ground (its plate: kerb, fences, lanterns, flag) and keeps
-- the same free ground in front (its apron, the walk it opens onto); neighbours in a row keep one equal
-- gap, an end pen keeps at least that gap free on its open side, no pen's plate or apron reaches into
-- another's, the layout is mirrored about the hub's axis and everything stays inside the lobby.
-- Pure: runs offline (`lune run tools/sim/run_specs.luau HubPens.spec`); World.spec checks every built
-- pen lies inside its HubLayout plate. `lune run tools/sim/hub_pens_probe.luau` prints the gap table.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HubLayout = require(Shared.HubLayout) :: any

local EPS = 0.05 -- studs
local N = HubLayout.BASE_COUNT

type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }

-- Overlap with area (rects that only touch along an edge do not overlap).
local function overlaps(a: Rect, b: Rect): boolean
	return math.min(a.maxX, b.maxX) - math.max(a.minX, b.minX) > 1e-6
		and math.min(a.maxZ, b.maxZ) - math.max(a.minZ, b.minZ) > 1e-6
end

-- Does pen `i`'s row run along X (the pen faces along Z)?
local function alongX(i: number): boolean
	return math.abs(HubLayout.base(i).cframe.LookVector.Z) > 0.5
end

-- A rect's extent along the row (`across`) and away from it (`deep`) for pen `i`.
local function across(i: number, r: Rect): (number, number)
	if alongX(i) then
		return r.minX, r.maxX
	end
	return r.minZ, r.maxZ
end
local function deep(i: number, r: Rect): (number, number)
	if alongX(i) then
		return r.minZ, r.maxZ
	end
	return r.minX, r.maxX
end

-- The rows: pens facing the same way on one line, ordered along it.
local function rows(): { { number } }
	local byKey: { [string]: { number } } = {}
	local keys: { string } = {}
	for i = 1, N do
		local cf = HubLayout.base(i).cframe
		local look = cf.LookVector
		local line = if alongX(i) then cf.Position.Z else cf.Position.X
		local key = string.format("%d,%d|%.2f", math.round(look.X), math.round(look.Z), line)
		if not byKey[key] then
			byKey[key] = {}
			table.insert(keys, key)
		end
		table.insert(byKey[key], i)
	end
	local out = {}
	for _, key in keys do
		local row = byKey[key]
		table.sort(row, function(a: number, b: number): boolean
			local pa, pb = HubLayout.base(a).cframe.Position, HubLayout.base(b).cframe.Position
			return if alongX(a) then pa.X < pb.X else pa.Z < pb.Z
		end)
		table.insert(out, row)
	end
	return out
end

-- The gap between two neighbours' plates along their row.
local function gap(a: number, b: number): number
	local a0, a1 = across(a, HubLayout.plate(a))
	local b0, b1 = across(a, HubLayout.plate(b))
	return math.max(b0 - a1, a0 - b1)
end

-- The free distance beside pen `i` on side `s` (-1: lower coordinate along its row, +1: higher): from its
-- plate's edge to the nearest other pen's plate or apron in the band beside it (the depth of its plate
-- and apron together); negative (minus the overlap) when one reaches over the pen's own width in that
-- band; huge when the side is open.
local function clearance(i: number, s: number): number
	local p, a = HubLayout.plate(i), HubLayout.apron(i)
	local pd0, pd1 = deep(i, p)
	local ad0, ad1 = deep(i, a)
	local lo, hi = math.min(pd0, ad0), math.max(pd1, ad1)
	local e0, e1 = across(i, p)
	local best = math.huge
	for j = 1, N do
		if j ~= i then
			for _, r in { HubLayout.plate(j), HubLayout.apron(j) } do
				local d0, d1 = deep(i, r)
				if d1 > lo + 1e-6 and d0 < hi - 1e-6 then
					local r0, r1 = across(i, r)
					if r1 > e0 + 1e-6 and r0 < e1 - 1e-6 then
						best = math.min(best, -(math.min(r1, e1) - math.max(r0, e0))) -- beside and over the pen
					elseif s > 0 and r0 >= e1 - 1e-6 then
						best = math.min(best, r0 - e1)
					elseif s < 0 and r1 <= e0 + 1e-6 then
						best = math.min(best, e0 - r1)
					end
				end
			end
		end
	end
	return best
end

local function dims(i: number, r: Rect): (number, number)
	local a0, a1 = across(i, r)
	local d0, d1 = deep(i, r)
	return a1 - a0, d1 - d0
end

return function(t: any)
	t.test("rev 142: every pen has the same plate and apron, the apron in front of its floor", function()
		local pw, pd = dims(1, HubLayout.plate(1))
		local aw, ad = dims(1, HubLayout.apron(1))
		t.expect(math.abs(pw - aw) < EPS).toBe(true) -- the apron is as wide as the plate
		t.expect(math.abs(ad - HubLayout.APRON) < EPS).toBe(true)
		for i = 1, N do
			local w, d = dims(i, HubLayout.plate(i))
			t.expect(`pen {i} plate {math.abs(w - pw) < EPS and math.abs(d - pd) < EPS}`).toBe(`pen {i} plate true`)
			local w2, d2 = dims(i, HubLayout.apron(i))
			t.expect(`pen {i} apron {math.abs(w2 - aw) < EPS and math.abs(d2 - ad) < EPS}`).toBe(`pen {i} apron true`)
			-- the apron starts at the floor's front and runs away from the pen
			local L = HubLayout.base(i)
			local floorFront = L.cframe.Position + L.cframe.LookVector * (HubLayout.BASE_DEPTH / 2)
			local outer = floorFront + L.cframe.LookVector * (HubLayout.APRON / 2)
			local a = HubLayout.apron(i)
			local inside = outer.X > a.minX and outer.X < a.maxX and outer.Z > a.minZ and outer.Z < a.maxZ
			t.expect(`pen {i} apron in front {inside}`).toBe(`pen {i} apron in front true`)
		end
	end)

	t.test("rev 142: the pad, sign, spawn and pedestals stand in the same places on every pen", function()
		local ref = HubLayout.base(1)
		local function rel(L: any, cf: CFrame): Vector3
			return L.cframe:PointToObjectSpace(cf.Position)
		end
		for i = 2, N do
			local L = HubLayout.base(i)
			local same = (rel(L, L.collector) - rel(ref, ref.collector)).Magnitude < 1e-4
				and (rel(L, L.sign) - rel(ref, ref.sign)).Magnitude < 1e-4
				and (rel(L, L.spawn) - rel(ref, ref.spawn)).Magnitude < 1e-4
			for k, p in L.pedestals do
				same = same and (rel(L, p) - rel(ref, ref.pedestals[k])).Magnitude < 1e-4
			end
			t.expect(`pen {i} same places {same}`).toBe(`pen {i} same places true`)
		end
	end)

	t.test("rev 142: neighbours in a row keep one equal gap; a pen between two has it on both sides", function()
		local all = rows()
		local first: number? = nil
		local lone = 0 -- a pen with no neighbour facing its way is not architecture in a row
		for _, row in all do
			if #row < 2 then
				lone += 1
			end
			for k = 2, #row do
				local g = gap(row[k - 1], row[k])
				first = first or g
				t.expect(`pens {row[k - 1]},{row[k]} gap {math.abs(g - (first :: number)) <= EPS}`)
					.toBe(`pens {row[k - 1]},{row[k]} gap true`)
			end
		end
		t.expect(`lone pens {lone}`).toBe("lone pens 0")
		t.expect((first :: number) > 0).toBe(true)
		-- the nearest thing on either side of a pen inside a row is its neighbour, the same distance away
		for _, row in all do
			for k = 2, #row - 1 do
				local i = row[k]
				local l, r = clearance(i, -1), clearance(i, 1)
				t.expect(`pen {i} sides {math.abs(l - r) <= EPS and math.abs(l - (first :: number)) <= EPS}`)
					.toBe(`pen {i} sides true`)
			end
		end
	end)

	t.test("rev 142: a row's end pen keeps at least the row gap free on its open side", function()
		local all = rows()
		local rowGap = gap(all[1][1], all[1][2])
		for _, row in all do
			for _, i in { row[1], row[#row] } do
				for _, s in { -1, 1 } do
					local c = clearance(i, s)
					t.expect(`pen {i} side {s} clear {c >= rowGap - EPS}`).toBe(`pen {i} side {s} clear true`)
				end
			end
		end
	end)

	t.test("rev 142: no pen's plate or apron reaches into another pen's plate or apron", function()
		local bad: { string } = {}
		for i = 1, N do
			for j = 1, N do
				if j ~= i then
					if j > i and overlaps(HubLayout.plate(i), HubLayout.plate(j)) then
						table.insert(bad, `plate {i} x plate {j}`)
					end
					if overlaps(HubLayout.plate(i), HubLayout.apron(j)) then
						table.insert(bad, `plate {i} x apron {j}`)
					end
					if j > i and overlaps(HubLayout.apron(i), HubLayout.apron(j)) then
						table.insert(bad, `apron {i} x apron {j}`)
					end
				end
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("rev 142: the pens are mirrored about the hub's axis (x = 0)", function()
		for i = 1, N do
			local cf = HubLayout.base(i).cframe
			local p, look = cf.Position, cf.LookVector
			local twin: number? = nil
			for j = 1, N do
				local o = HubLayout.base(j).cframe
				if
					math.abs(o.Position.X + p.X) < 1e-4
					and math.abs(o.Position.Z - p.Z) < 1e-4
					and math.abs(o.LookVector.X + look.X) < 1e-4
					and math.abs(o.LookVector.Z - look.Z) < 1e-4
				then
					twin = j
				end
			end
			t.expect(`pen {i} mirrored {twin ~= nil}`).toBe(`pen {i} mirrored true`)
		end
	end)

	t.test("rev 142: every pen's plate and apron lie inside the lobby box (ZoneLogic.inLobby)", function()
		local hx = HubLayout.LOBBY_HALF_X
		for i = 1, N do
			for _, r in { HubLayout.plate(i), HubLayout.apron(i) } do
				local inside = r.minX >= -hx
					and r.maxX <= hx
					and r.minZ >= HubLayout.LOBBY_MIN_Z
					and r.maxZ <= HubLayout.LOBBY_MAX_Z
				t.expect(`pen {i} inside {inside}`).toBe(`pen {i} inside true`)
			end
		end
	end)
end
