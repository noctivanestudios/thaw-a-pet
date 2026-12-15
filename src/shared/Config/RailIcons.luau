--!strict
-- Left HUD rail only. These use the same rounded boxes as Kit.drawParts and PowerIcons.
-- Coordinates are hundredths of HudLayout.iconBox. Cutouts use the deep panel blue so
-- the spaces in the book, bag and trophy stay distinct over the button's frost gradient.
local Theme = require(script.Parent.Parent.Theme)
local ink = Theme.ICE_WHITE:ToHex()
local cut = Theme.palette.panel:ToHex()

local function shape(
	x: number,
	y: number,
	w: number,
	h: number,
	radius: number,
	z: number?,
	rot: number?,
	tint: string?
)
	local layer = z or 2
	return {
		cx = x / 100,
		cy = y / 100,
		w = w / 100,
		h = h / 100,
		radius = radius,
		rot = rot or 0,
		z = layer,
		color = tint or (if layer % 2 == 0 then ink else cut),
	}
end

type Shape = typeof(shape(0, 0, 1, 1, 0))
local icons: { [string]: { Shape } } = {
	-- Tilted toes follow the curve of the pad. Two lobes soften its lower edge.
	Collection = {
		shape(18, 40, 18, 23, 0.5, 2, -25),
		shape(39, 24, 18, 24, 0.5, 2, -9),
		shape(61, 24, 18, 24, 0.5, 2, 9),
		shape(82, 40, 18, 23, 0.5, 2, 25),
		shape(50, 61, 36, 38, 0.5),
		shape(39, 71, 32, 32, 0.5),
		shape(61, 71, 32, 32, 0.5),
	},
	-- A tilted field guide. Dark binding and page edge, small paw print and orange ribbon.
	Album = {
		shape(50, 49, 54, 65, 0.13, 2, -8),
		shape(33, 49, 5, 56, 0.35, 3, -8),
		shape(55, 68, 43, 5, 0.4, 3, -8),
		shape(55, 48, 19, 14, 0.45, 3, -8),
		shape(42, 38, 8, 10, 0.5, 3, -26),
		shape(52, 33, 8, 10, 0.5, 3, -8),
		shape(63, 35, 8, 10, 0.5, 3, 10),
		shape(68, 75, 10, 19, 0.11, 4, -8, Theme.palette.heat:ToHex()),
	},
	-- The three rising bars still share a baseline and have no arrow.
	Upgrades = {
		shape(20, 71, 21, 34, 0.38),
		shape(50, 60, 21, 56, 0.38),
		shape(80, 49, 21, 78, 0.38),
	},
	Shop = {
		shape(50, 65, 72, 48, 0.17),
		shape(35, 65, 23, 20, 0.3, 3),
		shape(67, 73, 20, 35, 0.23, 3),

		shape(19, 30, 31, 34, 0.5, 4),
		shape(50, 30, 31, 34, 0.5, 4),
		shape(81, 30, 31, 34, 0.5, 4),
	},
	-- A loop, domed backpack and contrasting front pocket with a single zip pull.
	Items = {
		shape(50, 22, 40, 34, 0.46),
		shape(50, 24, 23, 22, 0.43, 3),
		shape(50, 58, 78, 74, 0.37, 4),
		shape(50, 66, 59, 37, 0.35, 5),
		shape(50, 70, 45, 17, 0.36, 6),
		shape(62, 56, 8, 15, 0.5, 6),
	},
	-- Open handles, a scooped bowl and a small inset diamond.
	Achievements = {
		shape(23, 35, 38, 33, 0.46),
		shape(77, 35, 38, 33, 0.46),
		shape(24, 34, 25, 17, 0.5, 3),
		shape(76, 34, 25, 17, 0.5, 3),
		shape(50, 14, 65, 12, 0.5, 4),
		shape(50, 34, 53, 55, 0.5, 4),
		shape(50, 22, 53, 19, 0.2, 4),
		shape(50, 67, 15, 28, 0.25, 4),
		shape(50, 85, 55, 13, 0.5, 4),
		shape(50, 34, 15, 15, 0.2, 5, 45),
	},
}

return icons
