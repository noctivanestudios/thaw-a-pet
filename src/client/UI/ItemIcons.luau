--!strict
-- Original scale-only glyphs. The ticket's central half is reserved for its item.
local Kit = require(script.Parent.Kit)
local ItemIcons = {}

local function shape(
	color: Color3,
	x: number,
	y: number,
	w: number,
	h: number,
	r: number,
	layer: number,
	angle: number?
): Kit.IconPart
	return { cx = x, cy = y, w = w, h = h, rot = angle or 0, radius = r, color = color:ToHex(), z = layer }
end

function ItemIcons.bag(box: Frame, fg: Color3, bg: Color3)
	Kit.drawParts(box, {
		shape(fg, 0.50, 0.25, 0.34, 0.33, 0.5, 2),
		shape(bg, 0.50, 0.25, 0.18, 0.17, 0.5, 3),
		shape(fg, 0.50, 0.55, 0.70, 0.68, 0.32, 4),
		shape(bg, 0.50, 0.65, 0.52, 0.31, 0.35, 5),
		shape(fg, 0.50, 0.68, 0.40, 0.17, 0.35, 6),
		shape(fg, 0.50, 0.53, 0.10, 0.13, 0.22, 6),
	})
end

function ItemIcons.link(box: Frame, fg: Color3, bg: Color3)
	Kit.drawParts(box, {
		shape(fg, 0.335, 0.665, 0.62, 0.44, 0.5, 2, -45),
		shape(fg, 0.665, 0.335, 0.62, 0.44, 0.5, 2, -45),
		shape(bg, 0.335, 0.665, 0.40, 0.21, 0.5, 3, -45),
		shape(bg, 0.665, 0.335, 0.40, 0.21, 0.5, 3, -45),
		shape(bg, 0.50, 0.50, 0.32, 0.36, 0.25, 3, -45),
		shape(fg, 0.50, 0.50, 0.51, 0.115, 0.5, 4, -45),
	})
end

function ItemIcons.lock(box: Frame, fg: Color3, bg: Color3)
	Kit.drawParts(box, {
		shape(fg, 0.50, 0.385, 0.54, 0.60, 0.5, 2),
		shape(bg, 0.50, 0.39, 0.30, 0.38, 0.5, 3),
		shape(fg, 0.50, 0.655, 0.74, 0.52, 0.2, 4),
		shape(bg, 0.50, 0.62, 0.17, 0.17, 0.5, 5),
		shape(bg, 0.50, 0.706, 0.095, 0.145, 0.3, 5),
	})
end

function ItemIcons.ticket(box: Frame, fg: Color3, bg: Color3)
	Kit.drawParts(box, {
		shape(fg, 0.50, 0.50, 0.98, 0.76, 0.16, 2),
		shape(bg, 0.50, 0.50, 0.86, 0.64, 0.11, 3),
		shape(fg, 0.09, 0.50, 0.18, 0.26, 0.5, 4),
		shape(fg, 0.91, 0.50, 0.18, 0.26, 0.5, 4),
		shape(bg, 0.05, 0.50, 0.10, 0.15, 0.5, 5),
		shape(bg, 0.95, 0.50, 0.10, 0.15, 0.5, 5),
	})
end

return table.freeze(ItemIcons)
