--!strict
-- EVO-01 appearance contracts. Also runs with the Lune DOM.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetDisplay = require(Shared.PetDisplay)
local Builder = require(Shared.PetBuilder)
local PetLook = require(Shared.Logic.PetLook)
local Pets = require(Shared.Config.Pets)

return function(t: any)
	t.test("EVO-01 glints progress in world and preview with one budgeted emitter per pet", function()
		for _, variant in Builder.VARIANTS do
			local peak, side = 0, 0
			for stars = 1, 5 do
				local rec = { sp = "sir_briar", sz = 2.2, va = variant, stars = stars }
				local world = PetDisplay.model(assert(PetLook.describe(rec, "follower")))
				local host = Instance.new("Frame")
				local overlay = PetDisplay.uiSparkle(host, assert(PetLook.describe(rec, "card")))
				local count = 0
				for _, d in world:GetDescendants() do
					if d:IsA("ParticleEmitter") then
						count += 1
						t.expect(d:HasTag(PetDisplay.TAG_SPARKLE)).toBe(true)
						local current = d.Size.Keypoints[2].Value
						t.expect(current > peak).toBe(true)
						peak = current
					end
				end
				local visible = variant ~= "normal" or stars > 1
				t.expect(count).toBe(if visible then 1 else 0)
				t.expect(overlay ~= nil).toBe(visible)
				if overlay then
					local current = (overlay:FindFirstChild("Twinkle1") :: Frame).Size.X.Scale
					t.expect(current > side).toBe(true)
					side = current
				end
				host:Destroy()
				world:Destroy()
			end
		end
	end)
	t.test("EVO-01 final forms change anatomy without changing coat, interaction flags or pedestal fit", function()
		local signatures = {}
		for id in Pets.byId do
			local start = Builder.build(id, "normal", { sparkle = false })
			local final = Builder.build(id, "normal", { stars = 5, sparkle = false })
			local display = Builder.build(id, "normal", { stars = 5, sparkle = false, fitExhibit = true })
			for _, key in { "Height", "Length", "Width" } do
				t.expect((display:GetAttribute(key) :: number) <= (start:GetAttribute(key) :: number) + 0.001)
					.toBe(true)
			end
			local count = 0
			local remaining: { Part } = {}
			for _, p in start:GetChildren() do
				if p:IsA("Part") then
					table.insert(remaining, p)
				end
			end
			local sculpted = false
			local sizes = {}
			for _, q in final:GetChildren() do
				if q:IsA("Part") then
					count += 1
					local p = start:FindFirstChild(q.Name)
					if p and p:IsA("Part") then
						-- A 5-star ornament can be replaced. The pet's own coat and eyes stay intact.
						if string.match(q.Name, "^Body") or string.match(q.Name, "^Eye") then
							assert(
								q.Color == p.Color and q.Material == p.Material and q.Transparency == p.Transparency,
								id .. " " .. q.Name
							)
						end
					end
					-- Match the original shapes ignoring their names, rotations and uniform scale.
					-- A renamed feather or a bigger ear alone cannot earn a final form.
					local matched = false
					for i, original in remaining do
						if original.Shape == q.Shape and (q.Size.Unit - original.Size.Unit).Magnitude < 0.012 then
							table.remove(remaining, i)
							matched = true
							break
						end
					end
					sculpted = sculpted or not matched
					assert(q.Anchored and not (q.CanCollide or q.CanTouch or q.CanQuery), id)
					assert(q.Shape == Enum.PartType.Block or q.Shape == Enum.PartType.Wedge, id)
					table.insert(sizes, string.format("%.4f/%.4f/%.4f", q.Size.X, q.Size.Y, q.Size.Z))
				else
					assert(not q:IsA("BasePart"), id)
				end
			end
			assert(count <= Builder.MAX_PARTS and count == final:GetAttribute("PartCount"), id)
			assert(final:FindFirstChild("Body") and final.PrimaryPart == final:FindFirstChild("Body"), id)
			if Pets.listed(id) then
				assert(sculpted, id .. ": final shape only resizes existing parts")
			end
			table.sort(sizes)
			local signature = table.concat(sizes, ";")
			assert(not signatures[signature], id)
			signatures[signature] = id
			display:Destroy()
			final:Destroy()
			start:Destroy()
		end
	end)
end
