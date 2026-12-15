--!strict
-- The screen room the Thaw focus tool cluster keeps (GAME_SPEC §8 Overheat and power, OVH-02-AC5:
-- "FocusFrame keeps the cluster's box clear on every input type, as it keeps EXIT clear").
-- PowerController writes how many screen px from the viewport's right and bottom edges the cluster
-- reaches (Logic/PowerLayout.keep) whenever its layout changes (also outside focus, so the camera knows
-- it when a focus starts); BeamController's focus margin reads one of them as a share of the half view
-- (Logic/FocusFrame.margin `right` or `bottom`): the edge whose share is smaller, so the cluster centred
-- at the bottom (spec rev 121) is kept at the bottom, the portrait corner fallback at either edge. A plain value holder: no Instances,
-- no requires, so the beam and the power controllers can both use it without requiring each other.

local FocusKeep = {}

local rightPx, bottomPx = 0, 0

local function px(v: number): number
	return if v == v and v > 0 and v < math.huge then v else 0
end

-- Screen px from the viewport's right and bottom edges kept free (0, 0: nothing kept).
function FocusKeep.set(right: number, bottom: number)
	rightPx, bottomPx = px(right), px(bottom)
end

function FocusKeep.get(): (number, number)
	return rightPx, bottomPx
end

-- The kept room as shares of the half view of a `width` x `height` px viewport: (right, 0) or
-- (0, bottom), whichever share is smaller; (0, 0) when nothing is kept.
function FocusKeep.shares(width: number, height: number): (number, number)
	if rightPx <= 0 or bottomPx <= 0 or not (width > 0 and height > 0) then
		return 0, 0
	end
	local r, b = rightPx / (width / 2), bottomPx / (height / 2)
	if r <= b then
		return r, 0
	end
	return 0, b
end

return FocusKeep
