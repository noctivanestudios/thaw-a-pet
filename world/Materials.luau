--!strict
-- Applies the texture palette (Config/MaterialPalette, MAT-01) to a built area: folds stock
-- materials into the area's short list, gives each role's parts its MaterialVariant and lifts their
-- colour so the painted colour maps keep the builders' hues.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MaterialPalette = require(ReplicatedStorage.Shared.Config.MaterialPalette)

local Materials = {}

local WHITE = Color3.new(1, 1, 1)

function Materials.apply(area: Instance, areaId: string)
	for _, d in area:GetDescendants() do
		if d:IsA("BasePart") then
			local m = MaterialPalette.resolve(d.Material, areaId)
			if m ~= d.Material then
				d.Material = m
			end
			-- every part gets exactly its role's variant (or none: no role, or a role that keeps its
			-- variant to flat boards and a part that is not one, MaterialPalette.variantFor); the colour
			-- is lifted once, when the binding is made, so running the pass again changes nothing
			local role = MaterialPalette.roleFor(m)
			local want = if role then MaterialPalette.variantFor(role, d.Size, d.CFrame) else ""
			if d.MaterialVariant ~= want then
				d.MaterialVariant = want
				if role and want ~= "" then
					local c = d.Color
					if role.sat then
						local h, s, v = c:ToHSV()
						c = Color3.fromHSV(h, s * role.sat, v)
					end
					d.Color = c:Lerp(role.tint or WHITE, role.lift)
				end
			end
		end
	end
end

return Materials
