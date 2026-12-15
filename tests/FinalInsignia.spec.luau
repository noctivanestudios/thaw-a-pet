--!strict
-- One quiet, bounded surface detail on the final coat. Covers the catalogue,
-- including new high-tier pets whose anatomy needs its own panel assignment.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Builder = require(Shared.PetBuilder)

local function check(model: Model, expected: boolean)
	local count = 0
	for _, item in model:GetDescendants() do
		if item:IsA("SurfaceGui") and item.Name == "FinalInsignia" then
			count += 1
			local p = item.Parent
			assert(p and p:IsA("Part") and p.Shape == Enum.PartType.Block, model.Name)
			assert(item.Face == Enum.NormalId.Top or item.Face == Enum.NormalId.Front, model.Name)
			assert(
				not item.AlwaysOnTop and not item.Active and item.MaxDistance > 0 and item.MaxDistance <= 72,
				model.Name
			)
			local c = item.CanvasSize
			assert(c.X <= 128 and c.Y <= 128, model.Name)
			local strokes = item:GetChildren()
			assert(#strokes >= 1 and #strokes <= 6, model.Name)
			for _, f in strokes do
				assert(f:IsA("Frame") and #f:GetChildren() == 0, model.Name)
				local w, h = f.Size.X.Offset, f.Size.Y.Offset
				local a = math.rad(f.Rotation)
				local u, v = math.abs(math.cos(a)), math.abs(math.sin(a))
				local dx, dy = 0.5 * (w * u + h * v), 0.5 * (h * u + w * v)
				local x, y = f.Position.X.Offset, f.Position.Y.Offset
				assert(w >= 2 and h >= 2 and x >= dx and x <= c.X - dx and y >= dy and y <= c.Y - dy, model.Name)
			end
		end
	end
	assert(count == (if expected then 1 else 0), model.Name)
	model:Destroy()
end

return function(t: any)
	t.test("Final engraving fits one panel on every Legendary or higher five-star coat", function()
		for _, sp in Pets.list do
			local eligible = Rarities.get(sp.rarity).tier >= Rarities.get("legendary").tier
			check(Builder.build(sp.id, "normal", { stars = 5, sparkle = false }), eligible)
			if eligible then
				for _, v in Builder.VARIANTS do
					if v ~= "normal" then
						check(Builder.build(sp.id, v, { stars = 5, fitExhibit = true, sparkle = false }), true)
					end
				end
			end
		end
	end)
	t.test("Final engraving stays off earlier forms and ice silhouettes", function()
		check(Builder.build("seraph_owl", "golden", { stars = 4, sparkle = false }), false)
		check(Builder.build("seraph_owl", "normal", { stars = 5, tint = Color3.new(0, 0, 0) }), false)
	end)
end
