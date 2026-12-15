--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rest = require(Shared.Logic.FollowRest)
local Pets = require(Shared.Config.Pets) :: any
local Anim = require(Shared.Logic.PetAnim)
local Eyes = require(Shared.Logic.SleepEyes)
local Audit = require(game:GetService("ServerStorage").Tests.PetAnimAudit) :: any

return function(t: any)
	t.test("FOL-07 sleeping followers close every eye and restore the exact finishes on wake and release", function()
		for _, sp in Pets.list do
			local pet = Audit.pet(sp)
			local rt = Anim.newRuntime(pet.rig, pet.rest0, pet.size0, pet.height, "follower", 0.5)
			local parts = pet.d.instances
			local finishes = {}
			for i, p in parts do
				finishes[i] = { p.Color, p.Material, p.Transparency }
			end
			for _, scale in { 1, 2.6 } do
				local s = Rest.new(0.5)
				rt.companion = s
				Rest.step(s, s.sleepAt + 2, false)
				Anim.update(rt, 0.1, 0, "move", false, scale, CFrame.identity)
				local state = Eyes.apply(parts, rt, nil)
				assert(state, sp.id)
				local used = {}
				for i, j in state.pairs do
					assert(i ~= j and not used[j], sp.id .. " missing second stroke")
					used[i], used[j] = true, true
					for _, k in { i, j } do
						local p = parts[k]
						assert(
							p.Transparency == 0
								and p.Color == parts[i].Color
								and p.Color.R < 0.65
								and p.Color.G < 0.6
								and p.Color.B < 0.75
								and p.Material == Enum.Material.SmoothPlastic,
							sp.id
						)
					end
					local cf = rt.out[i]:ToObjectSpace(rt.out[j])
					assert(cf.RightVector.Y > 0.4 and cf.Position.Magnitude < rt.outSize[i].X, sp.id .. " broken arch")
				end
				for i, p in parts do
					local name = string.gsub(p.Name, "%d+$", "")
					if name == "Eye" and not pet.rig.index.EyeLid then
						assert(used[i], sp.id .. " still open")
					elseif
						name == "EyeShine"
						or name == "Pupil"
						or name == "EyeRim"
						or name == "Sclera"
						or name == "Lash"
						or name:match("^EyeWhite")
					then
						assert(used[i] or p.Transparency == 1, sp.id .. " visible " .. p.Name)
					end
				end
				Anim.update(rt, 0.1, 0, "move", false, scale, CFrame.identity)
				assert(Eyes.apply(parts, rt, state) == state, sp.id)
				-- Switch from a crouch to reduced motion at a different scale.
				-- Only the two strokes change size; a stale body squash must not survive.
				local lowScale = if scale == 1 then 2.6 else 1
				for _, effect in { true, false, true } do
					Anim.update(rt, 0.1, 0, "move", effect, lowScale, CFrame.identity)
					assert(Eyes.closed(rt) and Eyes.apply(parts, rt, state) == state, sp.id)
					assert(rt.staticLids == effect, sp.id)
					if effect then
						assert(
							rt.blink == 0 and not rt.squashing and rt.crouch == 0 and rt.base.Y <= Anim.LOW_BOB,
							sp.id
						)
						for i, size in rt.size do
							if used[i] then
								assert(rt.outSize[i].Y < rt.outSize[i].X * 0.5, sp.id .. " open reduced lid")
							else
								assert(rt.outSize[i] == size, sp.id .. " stale reduced size")
								assert(
									(rt.out[i].Position - (rt.base * rt.rest[i]).Position).Magnitude < 1e-5,
									sp.id .. " secondary motion"
								)
							end
						end
					end
				end
				if scale == 1 then
					Rest.step(s, 1 / 60, true)
					Anim.update(rt, 1 / 60, 14, "move", true, lowScale, CFrame.identity)
					assert(not Eyes.closed(rt), sp.id)
					assert(not Eyes.apply(parts, rt, state), sp.id)
				else
					Anim.restPose(rt, CFrame.identity)
					assert(not Eyes.closed(rt), sp.id)
					assert(not Eyes.apply(parts, rt, state, true), sp.id)
				end
				for i, p in parts do
					local f = finishes[i]
					assert(
						p.Color == f[1] and p.Material == f[2] and p.Transparency == f[3],
						sp.id .. " failed to restore " .. p.Name
					)
				end
			end
		end
	end)

	t.test("FOL-07 reduced motion skips yawning then closes lids on the first sleeping frame", function()
		local pet = Audit.pet(Pets.byId.moon_maid)
		local rt = Anim.newRuntime(pet.rig, pet.rest0, pet.size0, pet.height, "follower", 0.5)
		local s = Rest.new(0.5)
		rt.companion = s
		Rest.step(s, s.sleepAt - 1.8, false)
		Anim.update(rt, 0.1, 0, "move", true, 1, CFrame.identity)
		assert(s.yawn > 0.8 and rt.blink == 0 and not Eyes.closed(rt), "animated yawn")
		Rest.step(s, 1.81, false)
		Anim.update(rt, 0.1, 0, "move", true, 1, CFrame.identity)
		assert(s.sleep < 0.01 and Eyes.closed(rt), "late closure")
		local parts = pet.d.instances
		local state = Eyes.apply(parts, rt, nil)
		assert(state, "missing lids")
		local eye = rt.rig.index.Eye
		local first = rt.base:ToObjectSpace(rt.out[eye])
		Rest.step(s, 2, false)
		Anim.update(rt, 0.15, 0, "move", true, 1, CFrame.identity)
		assert(Eyes.apply(parts, rt, state) == state, "lid state replaced")
		assert((rt.base:ToObjectSpace(rt.out[eye]).Position - first.Position).Magnitude < 1e-5, "lid moved")
	end)
end
