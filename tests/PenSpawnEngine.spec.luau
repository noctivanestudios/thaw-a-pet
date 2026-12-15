--!strict
-- Run on an idle, fresh 0/0 Studio client, before any QA movement.
-- No profile edits. Re-load only the explicitly selected character.
return function(t: any)
	t.test("SRV-01 join and respawn stay at the claimed pen after engine placement", function()
		local run = game:GetService("RunService")
		if not run:IsStudio() or not run:IsRunning() or not run:IsServer() or game.PlaceId ~= 0 or game.GameId ~= 0 then
			t.skip("requires isolated Studio Play")
			return
		end
		local p = require(script.Parent.QaTarget).player()
		if not p or not p.Character or not p:GetAttribute("HandoffAt") then
			t.skip("needs a fresh idle QA player")
			return
		end
		local systems = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Systems")
		local base = require(systems.Exhibit).baseIndex(p)
		assert(base and p:GetAttribute("BaseIndex") == base, "pen assignment missing")
		local target = require(game:GetService("ReplicatedStorage").Shared.HubLayout).base(base).spawn
		local at = p:GetAttribute("HandoffAt")
		local function check(character: Model)
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
			assert(root and root:IsDescendantOf(workspace), "root not in world")
			local delta = root.Position - target.Position
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
			assert(flat <= 2 and math.abs(delta.Y) < 4, `pen {base}: {root.Position} vs {target.Position}`)
			assert(root.CFrame.LookVector:Dot(target.LookVector) > 0.95, "face the gate")
		end
		local first = p.Character
		check(first)
		t.expect(require(systems.CharacterSpawn).load(p)).toBe(true)
		local fresh = p.Character
		assert(fresh and fresh ~= first, "expected a fresh character")
		check(fresh)
		task.wait(2.5)
		t.expect(p.Character == fresh).toBe(true)
		t.expect(p:GetAttribute("HandoffAt")).toBe(at)
		t.expect(p:GetAttribute("BaseIndex")).toBe(base)
		check(fresh)
	end)
end
