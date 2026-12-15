--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Builder = require(Shared:WaitForChild("PetBuilder"))
local Logic = Shared:WaitForChild("Logic")
local Anim = require(Logic:WaitForChild("PetAnim"))
local Rig = require(Logic:WaitForChild("PetRig"))
local Rest = require(Logic:WaitForChild("FollowRest"))

local function verify(id: string, stars: number)
	local model = Builder.build(id, "normal", { stars = stars, sparkle = false })
	local d = assert(Rig.describe(model))
	local rig =
		Rig.build(d.parts, { species = id, plan = d.plan, family = "flyer", height = d.height, pivots = d.pivots })
	local rest, sizes = {}, {}
	for i, part in d.parts do
		rest[i], sizes[i] = part.cf, part.size
	end
	model:Destroy()
	Anim.fit(rig)
	local rt = Anim.newRuntime(rig, rest, sizes, d.height, "follower", 0.37)
	local indices = rig.index
	local spacing = math.abs(rest[indices.Foot].X - rest[indices.Foot2].X) / sizes[indices.Body].X
	assert(spacing > 0.7 and spacing <= 0.81, `{id}/{stars} boot spacing {spacing}`)
	local limbs = { indices.Hand, indices.Hand2, indices.Foot, indices.Foot2 }
	assert(#rig.byKind.arm == 2 and #rig.byKind.leg == 2, id)
	for _, suffix in { "", "2" } do
		local arm = rig.partGroup[indices["Arm" .. suffix]]
		assert(arm == rig.partGroup[indices["Hand" .. suffix]], id)
		local cuff, leg = indices["SleeveCuff" .. suffix], indices["Leg" .. suffix]
		assert(not cuff or arm == rig.partGroup[cuff], id)
		if leg then
			local foot = indices["Foot" .. suffix]
			assert(rig.partGroup[leg] == rig.partGroup[foot] and math.abs(rest[leg].X - rest[foot].X) < 0.001, id)
		end
	end

	for _, speed in { 0, 19 } do
		local first, peak = {}, {}
		for frame = 1, 108 do
			if frame == 80 then
				Anim.react(rt)
			end
			Anim.update(rt, 1 / 30, speed, "move", false, 1, CFrame.identity)
			if frame <= 12 then
				continue
			end
			for _, i in limbs do
				local cf = rt.pose[indices.Body]:ToObjectSpace(rt.pose[i])
				first[i] = first[i] or cf
				peak[i] = math.max(peak[i] or 0, (first[i].Position - cf.Position).Magnitude)
			end
			if frame % 6 == 0 or frame >= 80 then
				for i, p in rig.parts do
					local kind = rig.groups[rig.partGroup[i]].kind
					if kind ~= "arm" and kind ~= "leg" then
						continue
					end
					for j, q in rig.parts do
						if
							rig.partGroup[i] == rig.partGroup[j]
							or (rt.pose[i].Position - rt.pose[j].Position).Magnitude
								> (sizes[i].Magnitude + sizes[j].Magnitude) / 2
						then
							continue
						end
						local before = Rig.gap(rest[i], sizes[i], rest[j], sizes[j])
						local after = Rig.gap(rt.pose[i], sizes[i], rt.pose[j], sizes[j])
						assert(before <= 0 or after >= -0.001, `{id}/{stars} {p.name} crossed {q.name} by {-after}`)
					end
				end
			end
		end
		for _, i in limbs do
			assert(peak[i] > 0.03, `{id}/{stars} {rig.parts[i].name} static at {speed}: {peak[i]}`)
		end
	end

	local runner = Anim.newRuntime(rig, rest, sizes, d.height, "runner", 0.37)
	local function checkFloor(mode: Anim.Mode)
		for _ = 1, 36 do
			Anim.update(runner, 1 / 30, 14, mode, false, 1, CFrame.identity)
			for _, i in { indices.Foot, indices.Foot2 } do
				for _, corner in Rig.corners(runner.pose[i], sizes[i]) do
					assert(corner.Y >= -0.001, `{id}/{stars} {mode} boot below floor at {corner.Y}`)
				end
			end
		end
	end

	checkFloor("move")
	checkFloor("slide")
	checkFloor("hold")

	for _, low in { true, false } do
		if not low then
			local c = Rest.new(0.37)
			c.sit, c.sleep = 1, 1
			rt.companion = c
		end
		Anim.update(rt, 1 / 30, 0, "move", low, 1, CFrame.identity)
		for _, i in limbs do
			assert(rt.offsets[rig.partGroup[i]] == CFrame.identity, id)
		end
	end
end

return function(t: any)
	t.test(
		"all four fairies alternate attached hands and boots in hover and travel before and after evolution",
		function()
			for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
				verify(id, 1)
				verify(id, 5)
			end
		end
	)
end
