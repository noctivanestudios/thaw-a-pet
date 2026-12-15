--!strict
-- Same server adapter as a live chase, with a scripted checked position.
-- Keep the real character stationary. Every attack in this test is dodged.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local QaTarget = require(script.Parent.QaTarget) :: any
local Biomes = require(Shared.Config.Biomes)
local Catch = require(Shared.Logic.CatchLogic)
local Hazard = require(Shared.Logic.HazardLogic)
local Logic = require(Shared.Logic.EncounterLogic)

return function(t: any)
	t.test("CAT-07 server respects stun lockout, announces each size and gives recovery after a dodge", function()
		if not RunService:IsStudio() or not RunService:IsRunning() or #Players:GetPlayers() ~= 1 then
			t.skip("requires isolated solo Play")
			return
		end
		local p = QaTarget.player()
		local char = p and p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if
			not p
			or not char
			or not hum
			or not root
			or not root:IsA("BasePart")
			or char:FindFirstChildOfClass("ForceField")
			or char:GetAttribute("Invulnerable")
		then
			t.skip("needs a QA player after spawn protection")
			return
		end
		local Encounters = require(game:GetService("ServerScriptService").Server.Systems.Encounters)
		local zone = Biomes.starter
		local start = zone.origin
		local hip = if hum.RigType == Enum.HumanoidRigType.R6 then Hazard.R6_HIP else hum.HipHeight
		local goal = start + Vector3.new(5, root.Size.Y / 2 + hip, 0)
		local field: Catch.World =
			{ owner = goal, home = start, boundsCentre = start, boundsHalf = Vector2.new(40, 40) }
		local health = hum.Health
		t.expect(Encounters.new("moss_bun", 1, "runner")).toBe(nil)
		for i, kind in { "shove", "tumble", "charge" } do
			local size = ({ 0.5, 0.8, 1.6 })[i]
			local s = assert(Encounters.new("star_mammoth", size, "heavy"), "expected a physical encounter")
			t.expect(s.move.kind).toBe(kind)
			local r = Catch.newRunner(start, Vector3.xAxis)
			r.age = 2
			local marker = Instance.new("Part")
			local immunity = { [p] = 6 }
			local function step(at: number, point: Vector3)
				return Encounters.step(s, p, zone.id, point, r, field, "heavy", 0.1, at, immunity, {}, {}, marker)
			end
			field.twist = nil
			t.expect(step(5.99, goal)).toBe(nil)
			field.twist = "flight"
			field.ray = function()
				return nil
			end
			t.expect(step(6, goal)).toBe(nil)
			r.flyLook = 0.5

			local lane = assert(step(6, goal), "tell expected after immunity")
			t.expect(lane.phase).toBe("rushTell")
			local side = goal + Vector3.zAxis * 4
			step(6 + Logic.TELL - 0.01, side)
			t.expect(r.pos).toBe(start)
			for tick = 0, 15 do
				step(6 + Logic.TELL + tick / 10, side)
				if lane.phase == "rushRest" then
					break
				end
			end
			t.expect(lane.phase).toBe("rushRest")
			t.expect(lane.hit).toBe(false)
			t.expect(marker:GetAttribute("RushImpact")).toBe(nil)
			marker:Destroy()
			local finish = r.pos
			step(lane.untilTime - 0.01, side)
			t.expect((r.pos - finish):Dot(lane.direction) > 0).toBe(true)
			t.expect(lane.hit).toBe(false)
			t.expect(step(lane.untilTime, side)).toBe(nil)
			t.expect(s.lane).toBe(nil)
			t.expect(hum.Health).toBe(health)
		end
	end)
end
