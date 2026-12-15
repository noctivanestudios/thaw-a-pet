--!strict
-- Follower name tags apart on screen (Logic/TagStack; Studio QA 2026-12-05 petmeta-qa: a Solar Phoenix,
-- a Howl Wolf and a Longsnout Aardvark following, their tags drawn over each other). A label is the name
-- tag alone (14 px on the 667 x 375 phone): spec rev 87 removed the star badge that rode over it, so no
-- room is kept for one. Pure: runs offline (lune run tools/sim/run_specs.luau TagStack.spec) and in
-- Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TagStack = require(Shared.Logic.TagStack) :: any

local function box(x: number, y: number, w: number, h: number, depth: number): any
	return { lo = Vector2.new(x, y), hi = Vector2.new(x + w, y + h), depth = depth }
end

local function lifted(b: any, lift: number): { number }
	return { b.lo.X, b.lo.Y - lift, b.hi.X, b.hi.Y - lift }
end

local function apart(a: { number }, b: { number }): boolean
	return a[3] <= b[1] or b[3] <= a[1] or a[4] <= b[2] or b[4] <= a[2]
end

return function(t: any)
	t.test("Sleeping beside a title moves only the Zs, never the pet names", function()
		local owner = box(362, 207, 324, 92, 9)
		local left = box(297, 314, 132, 24, 12)
		local right = box(606, 317, 156, 24, 12)
		local names = { left, right }
		local lifts = TagStack.lifts(names, nil, { owner })
		local occupied = { owner, left, right }
		t.expect(TagStack.sleepOffset(left, 80, 70, 0, 972, occupied)).toBe(-66)
		t.expect(TagStack.sleepOffset(right, 80, 70, 0, 972, occupied)).toBe(78)
		t.expect(lifts[1]).toBe(0)
		t.expect(lifts[2]).toBe(0)
		t.expect(left.lo.Y).toBe(314)
		t.expect(right.lo.Y).toBe(317)
	end)

	t.test("Sleep letters stay centred in free space and yield to other labels and the HUD", function()
		local name = box(120, 120, 70, 14, 8)
		local occupied = { name }
		t.expect(TagStack.sleepOffset(name, 46, 40, 81, 667, occupied)).toBe(nil)
		t.expect(TagStack.sleepOffset(name, 46, 40, 80, 667, occupied)).toBe(0)
		t.expect(TagStack.sleepOffset(name, 46, 40, 80, 667, occupied)).toBe(nil)
		t.expect(#occupied).toBe(2)
		t.expect(TagStack.sleepOffset(name, 46, 40, 0, 667, { box(50, 80, 200, 30, 5) })).toBe(nil)
	end)

	t.test("FOL tags: overlapping follower labels rise apart, the nearest stays (QA 2026-12-05)", function()
		-- the 667 x 375 capture: three labels about 70 x 14 px, heads within a few px of each other
		local boxes = {
			box(196, 186, 76, 14, 14), -- Solar Phoenix: its name tag (no star badge since rev 87)
			box(190, 238, 70, 14, 11), -- Howl Wolf, nearest
			box(150, 246, 84, 14, 12), -- Longsnout Aardvark
		}
		local lifts = TagStack.lifts(boxes)
		t.expect(lifts[2]).toBe(0) -- the nearest keeps its place
		for i, l in lifts do
			t.expect(l >= 0).toBe(true)
			for j = i + 1, #lifts do
				local a, b = lifted(boxes[i], l), lifted(boxes[j], lifts[j])
				t.expect(`{i}/{j} {apart(a, b)}`).toBe(`{i}/{j} true`)
			end
		end
		-- the Aardvark's label rises just over the Wolf's, one GAP above it
		local a = lifted(boxes[3], lifts[3])
		t.expect(math.abs(a[4] - (boxes[2].lo.Y - TagStack.GAP)) < 1e-6).toBe(true)
		-- the same set in another order gives the same lifts
		local again = TagStack.lifts({ boxes[3], boxes[1], boxes[2] })
		t.expect(`{again[1]},{again[2]},{again[3]}`).toBe(`{lifts[3]},{lifts[1]},{lifts[2]}`)
	end)

	t.test("FOL tags: labels already apart do not move; a lift stays within MAX_LIFT heights", function()
		local lifts = TagStack.lifts({ box(0, 100, 60, 14, 10), box(80, 100, 60, 14, 12), box(0, 60, 60, 14, 15) })
		t.expect(`{lifts[1]},{lifts[2]},{lifts[3]}`).toBe("0,0,0")
		t.expect(#TagStack.lifts({})).toBe(0)
		-- five labels on the same spot: each rises one label above the last, never past the cap
		local same = {}
		for i = 1, 5 do
			same[i] = box(100, 200, 70, 14, i)
		end
		local up = TagStack.lifts(same)
		for i, l in up do
			t.expect(l <= TagStack.MAX_LIFT * (14 + TagStack.GAP) + 1e-6).toBe(true)
			t.expect(math.abs(l - (i - 1) * (14 + TagStack.GAP)) < 1e-6).toBe(true)
		end
		t.expect(TagStack.EVERY <= 0.25).toBe(true) -- re-measured four times a second or more
	end)

	t.test(
		"FOL tags: labels keep clear of the owner's own name tag, which never moves (re-check 2026-12-05)",
		function()
			-- the 667 x 375 capture: the owner's tag (name over title, 8 x 1.7 studs) over the head, a Solar
			-- Phoenix's tag covering its lower edge, a Howl Wolf's tag beside it and a Longsnout's tag clear
			-- below
			local owner = box(250, 150, 160, 40, 12)
			local boxes = {
				box(300, 180, 76, 14, 14), -- Solar Phoenix: covers the owner's title line
				box(380, 176, 70, 14, 15), -- Howl Wolf: overlaps the owner's tag's right end
				box(150, 240, 84, 14, 13), -- Longsnout Aardvark: clear of everything
			}
			local lifts = TagStack.lifts(boxes, nil, { owner })
			local ownerBox = { owner.lo.X, owner.lo.Y, owner.hi.X, owner.hi.Y }
			for i, l in lifts do
				t.expect(l >= 0 and l <= TagStack.MAX_LIFT * (boxes[i].hi.Y - boxes[i].lo.Y + TagStack.GAP) + 1e-6)
					.toBe(true)
				local a = lifted(boxes[i], l)
				t.expect(`{i} clear of the owner {apart(a, ownerBox)}`).toBe(`{i} clear of the owner true`)
				for j = i + 1, #lifts do
					t.expect(`{i}/{j} {apart(a, lifted(boxes[j], lifts[j]))}`).toBe(`{i}/{j} true`)
				end
			end
			-- the Phoenix rises just above the owner's tag, one GAP over it
			t.expect(math.abs(lifted(boxes[1], lifts[1])[4] - (owner.lo.Y - TagStack.GAP)) < 1e-6).toBe(true)
			t.expect(lifts[3]).toBe(0) -- a label clear of everything stays put
			-- a follower nearer the camera than its owner still keeps clear of the owner's tag
			local near = TagStack.lifts({ box(300, 180, 76, 14, 6) }, nil, { owner })
			t.expect(apart(lifted(box(300, 180, 76, 14, 6), near[1]), ownerBox)).toBe(true)
			-- without the owner's tag the labels behave as before
			local plain = TagStack.lifts(boxes)
			local again = TagStack.lifts(boxes, nil, {})
			t.expect(`{plain[1]},{plain[2]},{plain[3]}`).toBe(`{again[1]},{again[2]},{again[3]}`)
			t.expect(plain[1]).toBe(0) -- the Phoenix is the nearest label but the owner's tag outranks it
		end
	)

	t.test("FOL tags rev 87: a tag one GAP over the next stays put (no room kept for a star badge)", function()
		-- two followers' 14 px tags, the farther one drawn just over the nearer: the tag alone fits and
		-- neither moves
		local lower = box(200, 200, 70, 14, 10)
		local upper = box(205, 200 - 14 - TagStack.GAP, 70, 14, 12)
		local lifts = TagStack.lifts({ lower, upper })
		t.expect(`{lifts[1]},{lifts[2]}`).toBe("0,0")
		-- until rev 87 the nearer label also held its star badge (12 px over its tag), which reached into
		-- the farther tag and made it rise
		local badged = box(200, 200 - 12, 70, 26, 10)
		t.expect(TagStack.lifts({ badged, upper })[2] > 0).toBe(true)
	end)

	-- B68 D7 (the phone audit: a size-2.2 Golden follower's name tag ended under the top HUD)
	t.test("B68 D7 a follower tag reaching into the HUD band hides, with hysteresis, its lift counted", function()
		local band = 94 -- viewport px: the 58 px top bar and a 36 px info row under it
		t.expect(TagStack.underBand(50, band)).toBe(true)
		t.expect(TagStack.underBand(band - 0.5, band)).toBe(true)
		t.expect(TagStack.underBand(band, band)).toBe(false)
		t.expect(TagStack.underBand(200, band)).toBe(false)
		-- no band (the HUD hidden, or not measured yet): never hidden
		t.expect(TagStack.underBand(-40, 0)).toBe(false)
		-- hysteresis: a hidden tag comes back only HYSTERESIS px under the edge, a shown one hides at it
		local hy = TagStack.HYSTERESIS
		t.expect(hy > 0 and hy <= 8).toBe(true)
		t.expect(TagStack.underBand(band + hy / 2, band, true)).toBe(true)
		t.expect(TagStack.underBand(band + hy / 2, band, false)).toBe(false)
		t.expect(TagStack.underBand(band + hy, band, true)).toBe(false)
		-- the lifted top is what counts: two followers' tags, the farther one lifted over the nearer
		local near = box(300, 104, 90, 26, 10)
		local far = box(310, 100, 90, 26, 20)
		local lifts = TagStack.lifts({ near, far })
		t.expect(lifts[1]).toBe(0)
		t.expect(lifts[2] > 0).toBe(true)
		t.expect(TagStack.underBand(near.lo.Y - lifts[1], band)).toBe(false)
		t.expect(TagStack.underBand(far.lo.Y - lifts[2], band)).toBe(true)
	end)
end
