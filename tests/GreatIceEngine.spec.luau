--!strict
-- SCAR-06-AC5 / AC6 engine test (GAME_SPEC R47, §12; Systems/GreatIce). It needs a running server with
-- the Great Ice clock (Studio Play; no player is needed and no profile changes), so it skips offline.
--
-- AC5 (the server half): the announcement starts on cue (the view's `soon`, the rise's server time; QA
-- `greatIce('now', 2)`), the toast goes only to players who can reach the Heartwood, and the block rises on
-- the clock's step: `soon` clears, `live`, `progress` 0, `phase` 1; a Kind "great" SIZE-stud cube in the
-- court with the plan's lines in 3 layers and the strength's work; `progress` never goes down and changes
-- at <= 4 Hz. Spec rev 158: the view (was the Workspace attributes GreatIce*, now none of them is set) goes
-- only to players who can reach the Heartwood (Logic/EventGate). With a player in the server, a trace begun
-- from where they stand outside the court is refused (not for its arguments). GreatIce.reward pays a block
-- once (the guard). The bursts (n re-set from the last layer's melters) are pure in tests/GreatIce.spec.
-- AC6: a block nobody melts for FADE seconds sinks back: removed, one GreatIceEnd (outcome "sunk"),
-- nothing granted, a new gap of 10..120 minutes, the view cleared.
-- The tree reactions, the toasts and the 1- and 2-client runs to the crack (Radiant reveal, Coins by
-- share): the Studio checklist in docs/notes/RADIANT-SCAR-147.md ("SCAR-06 as built").
--
-- SCAR-06-AC9 engine test (spec rev 156, owner answers 2 and 3; needs Play with a QA player): a zone 8
-- player's cursor on the Great Ice melts at the canon's seconds per spot with speed 1 (the reference
-- pace) although its own R14 rate is many times the reference, and with Twin Beam (QA pass) its cursor
-- keeps the spill (`twin`) at that same pace. Beam times with 2 clients: the Studio checklist
-- (docs/notes/RADIANT-SCAR-147.md §8 "Rev 156").

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IceLogic = require(Shared.Logic.IceLogic) :: any
local GreatIceConfig = require(Shared.Config.GreatIce) :: any
local GreatIceLogic = require(Shared.Logic.GreatIceLogic) :: any
local EventIceLogic = require(Shared.Logic.EventIceLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local QaTarget = require(script.Parent.QaTarget) :: any
local EventGate = require(Shared.Logic.EventGate) :: any

local function running(): boolean
	local ok, yes = pcall(function(): boolean
		return RunService:IsRunning() and RunService:IsServer()
	end)
	if not (ok and yes == true) then
		return false
	end
	local Server = ServerScriptService:FindFirstChild("Server")
	local systems = Server and Server:FindFirstChild("Systems")
	return systems ~= nil and systems:FindFirstChild("GreatIce") ~= nil
end

local function waitFor(seconds: number, pred: () -> boolean): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if pred() then
			return true
		end
		task.wait(0.1)
	end
	return pred()
end

return function(t: any)
	t.test("SCAR-06-AC5/AC6 engine: announcement, rise, a burst, monotonic progress, sink, one end", function()
		if not running() then
			t.skip("needs a running server with the Great Ice clock (Studio Play)")
		end
		local Workspace = game:GetService("Workspace")
		local Server = ServerScriptService:WaitForChild("Server")
		local GreatIce = require(Server.Systems.GreatIce) :: any
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local prev = GreatIce.live()
		if prev and Ice.get(prev.id) then
			Ice.remove(prev)
			GreatIce.step(0)
		end
		if GreatIce.phase() ~= "wait" then
			t.skip("a Great Ice announcement is running already")
		end
		local block: any = nil
		local off: (() -> ())? = nil
		local function reaches(p: Player): boolean
			return EventGate.sees(PlayerData.get(p), nil, EventGate.INNER)
		end
		local ok, err = pcall(function()
			-- AC1 in a server: before the announcement nothing is published (spec rev 158: no Workspace
			-- attribute at all)
			t.expect(GreatIce.view().soon).toBe(nil)
			t.expect(GreatIce.view().live).toBe(nil)
			for _, name in { "GreatIceSoon", "GreatIceLive", "GreatIcePhase", "GreatIceProgress" } do
				t.expect(`{name}={Workspace:GetAttribute(name)}`).toBe(`{name}=nil`)
			end
			-- the announcement
			GreatIce.announce(2)
			local soon = GreatIce.view().soon
			local now = Workspace:GetServerTimeNow()
			t.expect(type(soon)).toBe("number")
			t.expect(soon > now + 1 and soon < now + 3).toBe(true)
			-- the toast only for players who can reach the Heartwood
			for _, p in GreatIce.toasted() do
				t.expect(reaches(p)).toBe(true)
			end
			for _, p in Players:GetPlayers() do
				if reaches(p) then
					t.expect(table.find(GreatIce.toasted(), p) ~= nil).toBe(true)
				end
			end
			-- spec rev 158: the view went to them and to nobody else (the send is deferred one step)
			task.wait(0.1)
			for _, p in GreatIce.viewSentTo() do
				t.expect(`{p.Name}:{reaches(p)}`).toBe(`{p.Name}:true`)
			end
			for _, p in Players:GetPlayers() do
				t.expect(`{p.Name}:{table.find(GreatIce.viewSentTo(), p) ~= nil}`).toBe(`{p.Name}:{reaches(p)}`)
			end
			-- the rise on the clock's step
			t.expect(waitFor(8, function(): boolean
				return GreatIce.view().live == true
			end)).toBe(true)
			block = GreatIce.live()
			t.expect(block ~= nil).toBe(true)
			t.expect(block.kind).toBe("great")
			t.expect(block.part:GetAttribute("Kind")).toBe("great")
			t.expect(GreatIce.view().soon).toBe(nil)
			t.expect(GreatIce.view().progress).toBe(0)
			t.expect(GreatIce.view().phase).toBe(1)
			local st = GreatIce.strength()
			t.expect(st.n0 >= 1).toBe(true)
			local plan = GreatIceLogic.plan(st.n0)
			t.expect(block.part:GetAttribute("LineCounts")).toBe(IceLogic.countsAttribute(plan.counts))
			t.expect(#block.layout).toBe(3)
			for _, layer in block.layout do
				t.expect(#layer).toBe(plan.lines)
			end
			local size = block.part.Size
			t.expect(math.abs(size.X - GreatIceConfig.SIZE) < 1e-3 and math.abs(size.Y - size.Z) < 1e-3).toBe(true)
			t.expect(GreatIceLogic.inCourt({ block.part.Position })).toBe(1)
			t.expect(math.abs(block.thawFactor - st.factor) < 1e-9).toBe(true)
			t.expect(math.abs(st.dwell / st.factor - plan.work) < 1e-6 * plan.work).toBe(true)
			-- a forged trace from where a player stands outside the court is refused (reach, R21)
			for _, p in Players:GetPlayers() do
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and GreatIceLogic.inCourt({ root.Position }) == 0 then
					local began, why = Ice.handlers.begin(p, block.id, 1, 0, nil)
					t.expect(began).toBe(false)
					t.expect(why ~= "args" and why ~= "stale").toBe(true)
				end
			end
			-- the shared progress: raise the canon's melt each frame for 2 s (below a closed line)
			local seen: { { at: number, v: number } } = {}
			off = GreatIce.onView(function(name: string, v: any)
				if name == "progress" then
					table.insert(seen, { at = os.clock(), v = if type(v) == "number" then v else -1 })
				end
			end)
			local m = block.melt
			local t0 = os.clock()
			local step = 0
			while os.clock() - t0 < 2 do
				step += 1
				for _, l in m.layers[1] do
					for j in l.melt do
						l.melt[j] = math.min(0.9, step * 0.006)
					end
				end
				if step == 60 then
					for _, l in m.layers[1] do
						for j in l.melt do
							l.melt[j] = 0.05 -- one dip: the shown progress never follows it down
						end
					end
				end
				task.wait()
			end
			task.wait(0.3)
			local stop = off
			if stop then
				stop()
				off = nil
			end
			t.expect(#seen >= 2).toBe(true)
			t.expect(#seen <= 2.3 * GreatIceConfig.PROGRESS_RATE + 1).toBe(true)
			for i, s in seen do
				t.expect(s.v >= 0 and s.v <= 1).toBe(true)
				if i > 1 then
					t.expect(s.v >= seen[i - 1].v).toBe(true)
				end
			end
			-- AC6: even when past work remains, nobody is here at timeout.
			block.share.work["departed"] = { length = 0.2, lines = 0 }
			GreatIce.step(0, os.clock() + GreatIceConfig.FADE + 1)
			local e1 = GreatIce.lastEnd()
			t.expect(e1 ~= nil).toBe(true)
			t.expect(e1.outcome).toBe("sunk")
			t.expect(e1.participants).toBe(0)
			t.expect(Ice.get(block.id)).toBe(nil)
			GreatIce.step(0)
			t.expect(GreatIce.lastEnd()).toBe(e1)
			t.expect(GreatIce.phase()).toBe("wait")
			t.expect(GreatIce.left() >= 600 and GreatIce.left() <= 7200).toBe(true)
			local v = GreatIce.view()
			t.expect(v.live).toBe(nil)
			t.expect(v.progress).toBe(nil)
			t.expect(v.phase).toBe(nil)
			t.expect(v.soon).toBe(nil)
			-- nothing granted; a block is paid at most once (the guard)
			t.expect(next(GreatIce.lastRewards())).toBe(nil)
			GreatIce.reward(block)
			t.expect(#GreatIce.reward(block)).toBe(0)
		end)
		local stop = off
		if stop then
			stop()
		end
		if block and Ice.get(block.id) then
			Ice.remove(block)
			GreatIce.step(0)
		end
		if not ok then
			error(err, 0)
		end
	end)
	t.test("SCAR-06-AC9 engine: a zone 8 cursor at the reference pace; Twin Beam kept at that pace", function()
		if not running() then
			t.skip("needs a running server with the Great Ice clock (Studio Play)")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local QA = require(Server.Systems.QA) :: any
		local p = QaTarget.player()
		if not p or not p.Character or not QA.allowed(RunService:IsStudio(), p.UserId) then
			t.skip("needs Play with a QA player")
		end
		local player = p :: Player
		local GreatIce = require(Server.Systems.GreatIce) :: any
		local Ice = require(Server.Systems.Ice) :: any
		local Perks = require(Server.Systems.Perks) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local prev = GreatIce.live()
		if prev and Ice.get(prev.id) then
			Ice.remove(prev)
			GreatIce.step(0)
		end
		if GreatIce.phase() ~= "wait" then
			t.skip("a Great Ice announcement is running already")
		end
		PlayerData.markQA(player)
		local profile = PlayerData.get(player)
		local saved = {
			heater = profile.heater,
			zones = table.clone(profile.zones),
			cframe = (player.Character :: Model):GetPivot(),
		}
		local block: any = nil
		local ok, err = pcall(function()
			for _, b in { "amber", "coral", "pine", "forge", "grotto", "polar", "sanctum" } do
				profile.zones[b] = true
			end
			profile.heater = 12 -- a zone 8 heater
			Perks.setPassForQA(player, "twinBeam", true)
			local hrp = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			block = GreatIce.rise(1, hrp.CFrame * CFrame.new(0, -3, -(GreatIceConfig.SIZE / 2 + 4)))
			t.expect(block ~= nil).toBe(true)
			t.expect(block.kind).toBe("great")
			Movement.reset(player)
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			t.expect((Ice.handlers.begin(player, block.id, face))).toBe(true)
			local cur = block.helpers[player]
			t.expect(cur ~= nil).toBe(true)
			-- the reference pace: the canon's seconds per spot (Normal) and speed 1, whatever the kit
			t.expect(math.abs(cur.melt.base - block.thaw.need) <= 1e-9 * block.thaw.need).toBe(true)
			t.expect(cur.melt.speed).toBe(1)
			local own = Ice.thawFor(player, block, cur.face)
			t.expect(EventIceLogic.rate(own, block.thaw) > 2).toBe(true)
			t.expect((GreatIce.rateOf(player) or 0) > 2).toBe(true) -- the QA state's rate
			-- Twin Beam (owner answer 2): the cursor keeps its spill, at the same pace
			t.expect(cur.melt.twin).toBe(true)
		end)
		if block and Ice.get(block.id) then
			Ice.remove(block)
			GreatIce.step(0)
		end
		Perks.setPassForQA(player, "twinBeam", nil)
		profile.heater = saved.heater
		profile.zones = saved.zones
		Ice.releaseFor(player)
		if player.Character then
			(player.Character :: Model):PivotTo(saved.cframe)
			Movement.reset(player)
		end
		if not ok then
			error(err, 0)
		end
	end)
end
