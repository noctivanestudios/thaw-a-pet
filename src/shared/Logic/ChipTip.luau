--!strict
-- The boost chips' one-line tips (GAME_SPEC §8 HUD, spec rev 158; owner 2026-12-09, on the "Core Warmth 3:42"
-- chip: "I don't understand what it gives. A description somewhere would be good, at least on hover"). Pure:
-- no Instances, no services. Controllers/HudController draws the tip; ShopLogic.boostTip writes its text from
-- the applied numbers; tests/ChipTip.spec checks both offline.
--
-- * When: the mouse over a chip (until it leaves), a tap on a chip with touch (TAP_SECONDS, or until the
--   same chip is tapped again or another one is), the gamepad selection on a chip (until it moves off).
--   A chip that goes (its boost ended) takes its tip with it. One tip at a time; the newest cause wins.
-- * Where: under the boost row, GAP below it, centred under its chip and kept inside the top-centre column
--   (HudLayout's centreMinLeft .. centreMaxRight, so clear of the rail, the chat window and the player
--   list) at most `maxWidth` wide (one line at the HUD's 18 px text; longer text wraps). The HUD counts it
--   in the top band while it shows, so toasts, the FTUE prompt and the rare-find banner move under it:
--   it never covers them.

local ChipTip = {}

ChipTip.TAP_SECONDS = 4 -- a tapped tip hides by itself after this long (a toast's 3 s and its fade)
ChipTip.GAP = 12 -- logical px between the boost row and the tip (the HUD's gap)
ChipTip.MAX_WIDTH = 360 -- logical px, at most (and never wider than the centre column)

export type Via = "hover" | "tap" | "select"
export type State = { id: string, via: Via, untilAt: number? }

-- The tip after one input. `state`: the tip shown now (nil: none); `event`: "enter" / "leave" (the
-- mouse), "tap" (touch), "select" / "deselect" (the gamepad), "tick" (time passes), "gone" (the chip
-- `id` is no longer in the row); `now`: os.clock() seconds.
function ChipTip.step(state: State?, event: string, id: string?, now: number): State?
	if event == "tick" then
		if state and state.via == "tap" and state.untilAt ~= nil and now >= state.untilAt then
			return nil
		end
		return state
	end
	if type(id) ~= "string" or id == "" then
		return state
	end
	if event == "enter" then
		return { id = id, via = "hover" }
	elseif event == "select" then
		return { id = id, via = "select" }
	elseif event == "tap" then
		if state and state.id == id and state.via == "tap" then
			return nil -- a second tap on the same chip hides it
		end
		return { id = id, via = "tap", untilAt = now + ChipTip.TAP_SECONDS }
	elseif event == "leave" then
		if state and state.id == id and state.via == "hover" then
			return nil
		end
	elseif event == "deselect" then
		if state and state.id == id and state.via == "select" then
			return nil
		end
	elseif event == "gone" then
		if state and state.id == id then
			return nil
		end
	end
	return state
end

-- G2 judge 2026-12-10 (D2, image 27): a hover tip stayed on screen after the pointer had left its chip
-- (a missed MouseLeave: a fast move, or the row re-laid out under a still pointer). On every mouse move
-- the HUD says which chip the pointer is over (`overId`; nil: none): a hover tip follows the pointer, so
-- it hides off the chips and moves to another chip under it; a tapped or selected tip stays.
function ChipTip.pointer(state: State?, overId: string?): State?
	if not state or state.via ~= "hover" then
		return state
	end
	if type(overId) ~= "string" or overId == "" then
		return nil
	end
	if overId ~= state.id then
		return { id = overId, via = "hover" }
	end
	return state
end

-- Whether the point (`px`, `py`) is inside the box at (`x`, `y`) of `w` x `h` (edges included; an empty
-- box holds nothing).
function ChipTip.over(px: number, py: number, x: number, y: number, w: number, h: number): boolean
	return w > 0 and h > 0 and px >= x and px <= x + w and py >= y and py <= y + h
end

-- The tip's widest box in the layout `l` (logical px): the centre column, at most MAX_WIDTH.
function ChipTip.maxWidth(l: { centreMinLeft: number, centreMaxRight: number }): number
	return math.max(0, math.min(ChipTip.MAX_WIDTH, l.centreMaxRight - l.centreMinLeft))
end

-- The tip's top-left (logical px): centred under the chip (`chipX`, `chipW`), GAP under the row's bottom
-- (`rowBottom`), shifted to stay inside the centre column; a tip wider than the column starts at its left.
function ChipTip.place(
	l: { centreMinLeft: number, centreMaxRight: number },
	chipX: number,
	chipW: number,
	rowBottom: number,
	tipW: number
): (number, number)
	local x = chipX + chipW / 2 - tipW / 2
	x = math.min(x, l.centreMaxRight - tipW)
	x = math.max(x, l.centreMinLeft)
	return x, rowBottom + ChipTip.GAP
end

type Box = { x: number, y: number, w: number, h: number }
type Frame = {
	w: number,
	h: number,
	centreMinLeft: number,
	centreMaxRight: number,
	reserved: { [string]: Box },
}

local function apart(a: Box, b: Box): number
	local dx = math.max(0, math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w))
	local dy = math.max(0, math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h))
	return math.sqrt(dx * dx + dy * dy)
end

-- B68 (phones stack the boost chips at the top right, HudLayout.boostRow): the tip for `chip` (logical
-- rect) of a row or stack whose bounding box is `stack`, `tipW` x `tipH` as measured. Under the stack as
-- `place` where that keeps one GAP from the touch keep boxes and stays in the frame; else beside the
-- stack, one GAP to its left and centred on its chip's line, at most as wide as the centre column leaves
-- there (BESIDE_MIN or more; the tip wraps to it). Returns x, y and, beside, that width cap (nil under).
ChipTip.BESIDE_MIN = 120
function ChipTip.placeIn(l: Frame, chip: Box, stack: Box, tipW: number, tipH: number): (number, number, number?)
	local x, y = ChipTip.place(l, chip.x, chip.w, stack.y + stack.h, tipW)
	local under = { x = x, y = y, w = tipW, h = tipH }
	local clear = y + tipH <= l.h + 1e-6
	for _, zone in { "thumbstick", "jump" } do
		local z = l.reserved[zone]
		if z and apart(under, z) < ChipTip.GAP - 1e-6 then
			clear = false
		end
	end
	local room = stack.x - ChipTip.GAP - l.centreMinLeft
	if clear or room < ChipTip.BESIDE_MIN - 1e-6 then
		return x, y, nil
	end
	local w = math.min(tipW, room)
	local by = math.clamp(chip.y + chip.h / 2 - tipH / 2, 0, math.max(0, l.h - tipH))
	return stack.x - ChipTip.GAP - w, by, room
end

return ChipTip
