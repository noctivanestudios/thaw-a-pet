--!strict
-- Follower name tags apart on screen (Studio QA 2026-12-05, petmeta-qa: with three followers, e.g. a
-- Solar Phoenix, a Howl Wolf and a Longsnout Aardvark, the tags "Name" drew over each other). The
-- cause: each tag is a 3.4 x 0.64 stud billboard just over its pet's head, and the formation keeps
-- followers 1.5-3 studs apart, so neighbours' tags overlap whenever their heads are within a tag's
-- height on screen. Pure: given each follower label's screen box (the name tag alone, viewport px, y
-- down) and its depth, returns how many px each label is lifted so no two overlap: the nearest label
-- keeps its place, each farther one rises just above the labels it would cover, at most MAX_LIFT label
-- heights. Controllers/FollowerController applies it (BillboardGui StudsOffset, eased in).
-- Spec rev 87 (owner 2026-12-05): no star badge rides over a follower's tag any more, so a label is the
-- tag's own box and no room is kept above it for a badge.
-- Re-check 2026-12-05 (petmeta-recheck): the labels avoided each other but not the owner's own name
-- tag (TitleController's name and title over the head). `fixed` boxes (the owner's tag) never move and
-- are placed before every label, so a label that would cover one rises above it like above a nearer
-- label.

local TagStack = {}

TagStack.GAP = 2 -- px between two stacked labels
TagStack.MAX_LIFT = 4 -- a label rises at most this many of its own heights (five followers at most)
TagStack.EVERY = 0.2 -- seconds between two measurements (the lifts ease in between)

export type Box = { lo: Vector2, hi: Vector2, depth: number }

local function overlaps(ax0: number, ay0: number, ax1: number, ay1: number, b: { number }): boolean
	return ax0 < b[3] and b[1] < ax1 and ay0 < b[4] and b[2] < ay1
end

-- The lift in px (>= 0, upward) of each box, in the order given. `fixed`: boxes that stay where they
-- are (the owner's name tag) and that every label keeps clear of.
function TagStack.lifts(boxes: { Box }, gap: number?, fixed: { Box }?): { number }
	local g = gap or TagStack.GAP
	local order: { number } = {}
	for i in boxes do
		table.insert(order, i)
	end
	table.sort(order, function(a, b)
		local da, db = boxes[a].depth, boxes[b].depth
		if da ~= db then
			return da < db
		end
		return a < b
	end)
	local placed: { { number } } = {} -- x0, y0, x1, y1 after their lifts
	if fixed then
		for _, f in fixed do
			table.insert(placed, { f.lo.X, f.lo.Y, f.hi.X, f.hi.Y })
		end
	end
	local out: { number } = table.create(#boxes, 0)
	for _, i in order do
		local b = boxes[i]
		local x0, y0, x1, y1 = b.lo.X, b.lo.Y, b.hi.X, b.hi.Y
		local h = math.max(0, y1 - y0)
		local cap = TagStack.MAX_LIFT * (h + g)
		local lift = 0
		-- each pass clears one label it would cover by rising just above it; the lift only grows
		for _ = 1, #placed + 1 do
			local hit: { number }? = nil
			for _, p in placed do
				if overlaps(x0, y0 - lift, x1, y1 - lift, p) then
					hit = p
					break
				end
			end
			if not hit then
				break
			end
			lift = math.max(lift, y1 - hit[2] + g)
			if lift >= cap then
				lift = cap
				break
			end
		end
		out[i] = lift
		table.insert(placed, { x0, y0 - lift, x1, y1 - lift })
	end
	return out
end

-- Names have priority. Fit the drifting letters above the already placed name, then
-- try either shoulder of the same pet. No space means no letters for this frame.
function TagStack.sleepOffset(
	name: Box,
	width: number,
	height: number,
	band: number,
	screenWidth: number,
	occupied: { Box }
): number?
	local bottom = name.lo.Y
	local top = bottom - height
	if top < band then
		return nil
	end
	local centre = (name.lo.X + name.hi.X) / 2
	local shoulder = (name.hi.X - name.lo.X) / 2
	local outward = if centre < screenWidth / 2 then -shoulder else shoulder
	for _, dx in { 0, outward, -outward } do
		local left, right = centre + dx - width / 2, centre + dx + width / 2
		if left < 0 or right > screenWidth then
			continue
		end
		local clear = true
		for _, b in occupied do
			if left < b.hi.X and b.lo.X < right and top < b.hi.Y and b.lo.Y < bottom then
				clear = false
				break
			end
		end
		if clear then
			table.insert(occupied, { lo = Vector2.new(left, top), hi = Vector2.new(right, bottom), depth = name.depth })
			return dx
		end
	end
	return nil
end

-- B68 D7 (the phone audit: a size-2.2 Golden follower's name tag ended under the top HUD): a label whose
-- drawn top (`top`, viewport px, its lift included) reaches above `band` (viewport px: the HUD band's
-- bottom edge; 0: no band) is hidden for this player, as UI/BandClear does in the thaw focus. Within
-- HYSTERESIS px of the edge it keeps its last state (`was`), so a camera bob never makes it flicker.
TagStack.HYSTERESIS = 4
function TagStack.underBand(top: number, band: number, was: boolean?): boolean
	if band <= 0 then
		return false
	end
	if was then
		return top < band + TagStack.HYSTERESIS
	end
	return top < band
end

return TagStack
