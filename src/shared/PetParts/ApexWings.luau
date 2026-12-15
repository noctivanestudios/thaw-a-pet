--!strict
-- Sweep each pair of wings as a unit, then draw out its outer flight
-- feathers from their roots. PetRig keeps the original shoulder pivots.
local Kit = require(script.Parent.Kit)
type Reach = { raise: number, sweep: number, span: number, tip: number }
local flight: { [string]: Reach } = {
	seraph_owl = { raise = 0, sweep = 1, span = 1.015, tip = 1.48 },
	sphinx_cat = { raise = 1, sweep = 17, span = 1.02, tip = 1.22 },
	moonveil_ray = { raise = -6, sweep = -4, span = 1.09, tip = 1.58 },
	astrolabe_crane = { raise = -4, sweep = 7, span = 1.132, tip = 1.365 },
	auric_scarab = { raise = 0, sweep = 0, span = 1, tip = 2.04 },
	sundial_mantis = { raise = -7, sweep = 3, span = 1.188, tip = 1.37 },
	veiled_eye = { raise = -9, sweep = 4, span = 1.181, tip = 1.24 },
}

return function(ctx: Kit.Ctx)
	local spec = flight[ctx.speciesId]
	if not spec then
		return
	end
	for _, rec in ctx.recs do
		local p = rec.part
		local group = p:GetAttribute(Kit.RIG)
		if group ~= "WingL" and group ~= "WingR" then
			continue
		end
		local side = if group == "WingL" then -1 else 1
		local hinge = ctx.rigs[group]
		local cf = p.CFrame
		local rel = CFrame.new((cf.Position - hinge) * spec.span) * cf.Rotation
		p.CFrame = CFrame.new(hinge) * Kit.R(0, spec.sweep * side, spec.raise * side) * rel
		p.Size *= spec.span
		if ctx.speciesId == "auric_scarab" then
			-- Clear the shell across the entire downstroke and upstroke.
			p.CFrame += Vector3.new(side * 0.022, 0, 0)
		elseif ctx.speciesId == "moonveil_ray" then
			p.CFrame += Vector3.new(side * 0.134, 0, 0.116)
		end
		if rec.shape ~= "wedge" then
			continue
		end
		local name = string.match(p.Name, "^%a+")
		local factor = spec.tip
		if name == "Feather" then
			if ctx.speciesId == "seraph_owl" and cf.Y > 2.7 then
				-- Limit the top fan's contribution to height-scaled breathing.
				factor = 1.175
			end
		elseif name == "WingTip" then
			if ctx.speciesId == "moonveil_ray" then
				-- The inner half of the fork already meets the web.
				if p.Size.Z > 0.4 then
					continue
				end
			elseif ctx.speciesId == "sundial_mantis" then
				-- The tip rests on the spar, immediately above the silk.
				p.CFrame *= CFrame.new(0, 0.032, 0)
			end
		elseif name == "Wing" and ctx.speciesId == "auric_scarab" then
			if p.Size.Z > 1 then
				continue
			end
		elseif name ~= "WingFinger" then
			continue
		end
		-- Local +Z is the flat socket of a wedge. Only the far point moves.
		local extra = p.Size.Z * (factor - 1)
		p.Size += Vector3.new(0, 0, extra)
		p.CFrame *= CFrame.new(0, 0, -extra / 2)
	end
end
