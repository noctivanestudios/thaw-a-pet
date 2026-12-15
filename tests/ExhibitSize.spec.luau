--!strict
-- Exhibit pets at their real relative size (spec rev 130, owner 2026-12-06; replaces rev 38's pedestal
-- fit and its Studio round 4 footprint rule, tests/PedestalFit.spec). A pet on show is drawn at
-- Config/ExhibitSize.baseScale of its world size, so a bigger pet stands bigger; only a pet too big for
-- its slot is capped by the slot's room (ExhibitLogic.slotRoom): never into a neighbour's room, the
-- high step's riser, the back wall, the awning or its own tag. Unit checks plus an all-species check
-- that builds every species (offline: `lune run tools/sim/run_specs.luau ExhibitSize.spec`). The rooms
-- against the built pens: tests/World.spec ("EXH rev 130").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local ExhibitSize = require(Shared.Config.ExhibitSize) :: any
local HubLayout = require(Shared.HubLayout) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Economy = require(Shared.Config.Economy) :: any

local NAN = 0 / 0
local EPS = 1e-6

local function close(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- a room as a box in the pen's frame: x, z round the pedestal, y from its top
local function boxOf(slot: number): (Vector3, Vector3)
	local o = HubLayout.PEDESTAL_OFFSETS[slot]
	local r = ExhibitLogic.slotRoom(slot)
	local lo = Vector3.new(o.X - r.halfWidth, o.Y, o.Z - r.halfLength)
	local hi = Vector3.new(o.X + r.halfWidth, o.Y + r.height + ExhibitLogic.HEADROOM, o.Z + r.halfLength)
	return lo, hi
end

return function(t: any)
	t.test("EXH rev 130: one shared base scale; a pet that fits is never capped, a big one is", function()
		t.expect(ExhibitSize.baseScale).toBe(0.6)
		local room = { halfWidth = 2, halfLength = 3, height = 4 }
		-- fits: exactly baseScale x the world size
		local s, capped = ExhibitLogic.showScale(1.5, 1, 2, 1.5, room)
		t.expect(close(s, 1.5 * ExhibitSize.baseScale)).toBe(true)
		t.expect(capped).toBe(false)
		-- a bigger rolled size draws bigger until the room caps it, then holds
		local prev = 0
		for _, world in { 0.8, 1, 1.25, 1.6, 2.1, 2.6, 4, 8 } do
			local x = ExhibitLogic.showScale(world, 1, 2, 1.5, room)
			t.expect(x >= prev - EPS).toBe(true)
			prev = x
		end
		-- too tall: held by the height
		local tall, hit = ExhibitLogic.showScale(10, 0.5, 0.5, 2, room)
		t.expect(hit).toBe(true)
		t.expect(close(tall * 2, 4)).toBe(true)
		-- too long: its footprint turned by the idle look stays in the room's length and width
		local long, hit2 = ExhibitLogic.showScale(10, 1, 4, 0.5, room)
		t.expect(hit2).toBe(true)
		local T = ExhibitLogic.TURN_ANGLE
		local hw, hl = 0.5 * long, 2 * long
		t.expect(hl * math.cos(T) + hw * math.sin(T) <= room.halfLength + EPS).toBe(true)
		t.expect(hw * math.cos(T) + hl * math.sin(T) <= room.halfWidth + EPS).toBe(true)
		-- bad input stays finite and positive
		local bad = ExhibitLogic.showScale(NAN, NAN, NAN, NAN, room)
		t.expect(bad == bad and bad > 0).toBe(true)
		local h = ExhibitLogic.footprintHalf(NAN, NAN, NAN)
		t.expect(h == h).toBe(true)
		t.expect(math.abs(ExhibitLogic.footprintHalf(2, 2, 0) - 1) < 1e-9).toBe(true)
	end)

	t.test("EXH rev 130: the 14 slot rooms never overlap and keep off the step, the wall and the tags", function()
		t.expect(#HubLayout.PEDESTAL_OFFSETS).toBe(Economy.MAX_SLOTS)
		local g = ExhibitSize.gap
		for i = 1, Economy.MAX_SLOTS do
			local r = ExhibitLogic.slotRoom(i)
			t.expect(r.halfWidth > 1.5 and r.halfLength > 1.5 and r.height > 3).toBe(true)
			local lo, hi = boxOf(i)
			for j = i + 1, Economy.MAX_SLOTS do
				local lo2, hi2 = boxOf(j)
				-- apart by at least the gap along X or Z (the rows stand at different heights; a room
				-- may not reach over the other row in plan either)
				local dx = math.max(lo2.X - hi.X, lo.X - hi2.X)
				local dz = math.max(lo2.Z - hi.Z, lo.Z - hi2.Z)
				if math.max(dx, dz) < g - EPS then
					error(`rooms {i} and {j} are {math.max(dx, dz)} apart`)
				end
			end
			if i <= ExhibitLogic.LOW_ROW then
				-- the front row stops short of the high step's riser behind it
				t.expect(hi.Z <= HubLayout.TIER_HIGH_Z - HubLayout.TIER_DEPTH / 2 - g / 2 + EPS).toBe(true)
			else
				t.expect(hi.Z <= HubLayout.TIER_HIGH_Z + HubLayout.TIER_DEPTH / 2 - g / 2 + EPS).toBe(true)
				t.expect(hi.Z <= HubLayout.BASE_DEPTH / 2 - HubLayout.BACK_WALL - g / 2 + EPS).toBe(true)
				t.expect(hi.Y <= HubLayout.GALLERY_CLEAR - g / 2 + EPS).toBe(true)
			end
		end
		-- with every pedestal holding a pet at its room's full height (the tallest case; `heads` are the
		-- resting tops ExhibitController passes), every tag's lower edge stays TAG_GAP over its pet's
		-- resting head (tagHeights), and the idle on show (HEADROOM) never reaches the tag
		local heads = {}
		for i = 1, Economy.MAX_SLOTS do
			local _, hi = boxOf(i)
			heads[i] = hi.Y - ExhibitLogic.HEADROOM
		end
		local ys = ExhibitLogic.tagHeights(heads, ExhibitLogic.TAG_H)
		for i = 1, Economy.MAX_SLOTS do
			local bottom = ys[i] - ExhibitLogic.TAG_H / 2
			t.expect(bottom >= heads[i] + ExhibitLogic.TAG_GAP - EPS).toBe(true)
		end
		t.expect(ExhibitLogic.HEADROOM < ExhibitLogic.TAG_GAP).toBe(true)
		-- no slot: the tightest room fits in every slot's
		local tight = ExhibitLogic.slotRoom(nil)
		for i = 1, Economy.MAX_SLOTS do
			local r = ExhibitLogic.slotRoom(i)
			t.expect(tight.halfWidth <= r.halfWidth and tight.halfLength <= r.halfLength and tight.height <= r.height)
				.toBe(true)
		end
	end)

	-- Every part of every species, at both ends of every size it can roll, drawn at the exhibit's scale
	-- for every slot (PetLook "exhibit": the path ExhibitController draws with) and turned by the idle
	-- look either way, stays inside the slot's room. PetBuilder scales every part from the bottom-centre
	-- pivot by one factor, so the parts' reach at scale 1 times the scale is their reach on the pen.
	t.test("EXH rev 130: every species at every size stays in every slot's room; uncapped = base x world", function()
		local PetBuilder = require(Shared.PetBuilder) :: any
		local PetLook = require(Shared.Logic.PetLook) :: any
		local PetLogic = require(Shared.Logic.PetLogic) :: any
		local IceClasses = require(Shared.Config.IceClasses) :: any
		local IceLogic = require(Shared.Logic.IceLogic) :: any
		local T = ExhibitLogic.TURN_ANGLE
		local signs = { -1, 1 }
		local bad: { string } = {}
		local n, capped = 0, 0
		for _, sp in PetsConfig.list do
			local m = PetBuilder.build(sp.id, "normal", { sparkle = false })
			local rx, rz, top = 0, 0, 0
			for _, part in m:GetDescendants() do
				if part:IsA("BasePart") then
					local half = part.Size / 2
					for _, x in signs do
						for _, y in signs do
							for _, z in signs do
								local p = part.CFrame * Vector3.new(x * half.X, y * half.Y, z * half.Z)
								local ax, az = math.abs(p.X), math.abs(p.Z)
								-- this corner turned by up to T either way about the pivot (the origin)
								rx = math.max(rx, ax * math.cos(T) + az * math.sin(T), ax)
								rz = math.max(rz, az * math.cos(T) + ax * math.sin(T), az)
								top = math.max(top, p.Y)
							end
						end
					end
				end
			end
			m:Destroy()
			local lo, hi = math.huge, 0
			for _, cls in IceClasses.list do
				if IceLogic.holds(cls.id, sp.id) then
					lo, hi = math.min(lo, cls.size[1]), math.max(hi, cls.size[2])
				end
			end
			for _, sz in { lo, (lo + hi) / 2, hi } do
				for slot = 1, Economy.MAX_SLOTS do
					n += 1
					local s, hit = PetLook.exhibitScale(sp.id, sz, slot)
					t.expect(PetLook.describe({ sp = sp.id, sz = sz }, "exhibit", slot).scale).toBe(s)
					local room = ExhibitLogic.slotRoom(slot)
					if
						s * rx > room.halfWidth + 1e-3
						or s * rz > room.halfLength + 1e-3
						or s * top > room.height + 1e-3
					then
						table.insert(
							bad,
							`{sp.id}@{sz} slot {slot}: {string.format("%.2f %.2f %.2f", s * rx, s * rz, s * top)}`
						)
					end
					if hit then
						capped += 1
						-- Only limit a model if the slot actually constrains it.
						local width, length = PetLogic.speciesFootprint(sp.id)
						local function swept(a: number, b: number): number
							local yaw = math.min(T, math.atan2(b, a))
							return s * 0.5 * (a * math.cos(yaw) + b * math.sin(yaw))
						end
						local atLimit = close(s * PetLogic.speciesTallest(sp.id), room.height)
							or close(swept(width, length), room.halfWidth)
							or close(swept(length, width), room.halfLength)
						if not atLimit then
							table.insert(bad, `{sp.id}@{sz} slot {slot} unnecessarily capped`)
						end
					else
						-- base x world; a flyer at least its wingspan floor (M01, ExhibitSize.minFlyerSpan)
						local want = PetLogic.worldScale(sp.id, sz) * ExhibitSize.baseScale
						if PetLook.isFlyer(sp.id) then
							local fw, fl = PetLogic.speciesFootprint(sp.id)
							want = math.max(want, ExhibitSize.minFlyerSpan / math.max(fw, fl))
						end
						if not close(s, want) then
							table.insert(bad, `{sp.id}@{sz} slot {slot}: {s} is not {want}`)
						end
					end
				end
			end
			if #bad > 20 then
				break
			end
		end
		t.expect(#PetsConfig.list >= 120).toBe(true)
		t.expect(table.concat(bad, "; ")).toBe("")
		-- At 1.5x the largest Tiny rolls can reach the walls of their slots.
		-- Regular Tiny specimens must still fit at full exhibit scale in all 14.
		local tiny = 0
		for _, sp in PetsConfig.list do
			if sp.sizeClass == "tiny" then
				tiny += 1
				for slot = 1, Economy.MAX_SLOTS do
					local _, hit = PetLook.exhibitScale(sp.id, 1, slot)
					t.expect(hit).toBe(false)
				end
			end
		end
		t.expect(tiny).toBe(43)
		print(`[exhibit size] {n} species x sizes x slots in their rooms; {capped} capped by the room`)
	end)

	-- Studio review 2 2026-12-09, M01: both moths read tiny on their pads. A flyer (wings spread flat,
	-- Pets `p.wings`) shows its wingspan at least ExhibitSize.minFlyerSpan studs in every slot; above that
	-- floor it keeps base x world (a bigger roll draws bigger, never smaller); no other species changes.
	t.test("M01: a flyer's wingspan on show is at least minFlyerSpan; above it base x world; only flyers", function()
		local PetLook = require(Shared.Logic.PetLook) :: any
		local PetLogic = require(Shared.Logic.PetLogic) :: any
		t.expect(ExhibitSize.minFlyerSpan).toBe(2.2)
		local flyers = {}
		for _, sp in PetsConfig.list do
			if PetLook.isFlyer(sp.id) then
				table.insert(flyers, sp.id)
			end
		end
		table.sort(flyers)
		t.expect(table.concat(flyers, ","))
			.toBe("astrolabe_crane,auric_scarab,night_moth,starlight_moth,sundial_mantis")
		-- the floor itself: showScale never draws under it, a bad floor is none
		local room = { halfWidth = 3, halfLength = 3, height = 4 }
		t.expect(close((ExhibitLogic.showScale(0.2, 1, 1, 1, room, 0.5)), 0.5)).toBe(true)
		t.expect(close((ExhibitLogic.showScale(2, 1, 1, 1, room, 0.5)), 2 * ExhibitSize.baseScale)).toBe(true)
		t.expect(close((ExhibitLogic.showScale(0.2, 1, 1, 1, room, NAN)), 0.2 * ExhibitSize.baseScale)).toBe(true)
		for _, id in flyers do
			local fw, fl = PetLogic.speciesFootprint(id)
			local span = math.max(fw, fl)
			for slot = 1, Economy.MAX_SLOTS do
				local prev = 0
				for _, sz in { 0.8, 1.2, 1.7, 2.2, 2.6 } do
					local s, hit = PetLook.exhibitScale(id, sz, slot)
					t.expect(s >= prev - EPS).toBe(true)
					prev = s
					if not hit then
						t.expect(s * span >= ExhibitSize.minFlyerSpan - 1e-6).toBe(true)
						local base = PetLogic.worldScale(id, sz) * ExhibitSize.baseScale
						t.expect(close(s, math.max(base, ExhibitSize.minFlyerSpan / span))).toBe(true)
					end
				end
			end
		end
	end)
end
