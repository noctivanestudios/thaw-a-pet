--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local RailIcons = require(Shared.Config.RailIcons)
local HudLayout = require(Shared.Logic.HudLayout)

-- Outer ink extents of the previous glyphs in hundredths of the same icon box.
local before = {
	Collection = { 74, 67 },
	Album = { 67, 52 },
	Upgrades = { 72, 70 },
	Shop = { 84, 69 },
	Items = { 70, 80.5 },
	Achievements = { 82, 76 },
} :: { [string]: { number } }

return function(t: any)
	t.test("all six rail icons grow together and keep their label and touch margins", function()
		local total = 0
		for _, name in HudLayout.RAIL_ORDER do
			local x0, y0, x1, y1 = 1, 1, 0, 0
			local parts = RailIcons[name]
			total += #parts
			for _, p in parts do
				local c, s = math.abs(math.cos(math.rad(p.rot))), math.abs(math.sin(math.rad(p.rot)))
				-- The rotated inner rectangle plus its round corner radius.
				local r = math.min(p.w, p.h) * p.radius
				local dx = (p.w / 2 - r) * c + (p.h / 2 - r) * s + r
				local dy = (p.h / 2 - r) * c + (p.w / 2 - r) * s + r
				assert(p.cx >= dx and p.cx + dx <= 1 and p.cy >= dy and p.cy + dy <= 1, name)
				if p.z % 2 == 0 then
					x0, y0 = math.min(x0, p.cx - dx), math.min(y0, p.cy - dy)
					x1, y1 = math.max(x1, p.cx + dx), math.max(y1, p.cy + dy)
				end
			end
			local old = before[name]
			local growth = 100 * math.sqrt((x1 - x0) * (y1 - y0) / (old[1] * old[2]))
			assert(growth >= 1.1 and growth <= 1.14, name .. tostring(growth))
			for _, width in { 48, 64, 72 } do
				local captions = width == 72
				local box = HudLayout.iconBox(width, captions)
				local bottom = if captions then width - 22 else width
				assert(box.y + box.h * y1 <= bottom - 7, name)
				assert(box.y + box.h * y0 >= 7 and box.x + box.w * x0 >= 7 and box.x + box.w * x1 <= width - 7, name)
			end
		end
		t.expect(total <= 40).toBe(true)
	end)
end
