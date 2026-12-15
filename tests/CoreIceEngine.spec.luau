--!strict
-- COR-02-AC4 engine test (GAME_SPEC R12 rev 147, §12; Systems/CoreIce). It needs a running server with the
-- Core Ice clock (Studio Play; no player is needed and no profile changes), so it skips offline.
--
-- The announcement starts on cue (CoreIceSoon, the rise's server time; QA `coreIce('soon')` moves it to 3 s)
-- and the block rises on the clock's next step: CoreIceSoon clears, CoreIceProgress is 0, CoreIcePhase 1,
-- the block is the cube with n + 3 lines in 3 layers (LineCounts) and its melt factor holds the strength's
-- work. While the shared melt rises, CoreIceProgress never goes down and changes at most
-- PROGRESS_RATE times a second. A block that goes away ends the event once: CoreIceEnd's numbers
-- (CoreIce.lastEnd) are written one time, outcome "faded".
-- The toast, the chip's "Soon" and fill bar, the court ring and the phase bursts are client views of
-- these attributes: the Studio checklist in docs/notes/RADIANT-SCAR-147.md ("COR-02 as built").
--
-- COR-03 engine test (spec rev 156; needs Play with a QA player): a zone 8 player's cursor melts at the
-- canon's seconds per spot with speed 1 (the reference pace) although its own R14 rate is many times the
-- reference; a contributor whose profile stamp is under the cooldown gets nothing (no Coins, pet, title
-- count; the stamp stays), and with the stamp cleared the same event pays and stamps its rise. The
-- "No Core Ice reward this round" toast is a client view: the Studio checklist ("Rev 156").

local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IceLogic = require(Shared.Logic.IceLogic) :: any
local CoreIceLogic = require(Shared.Logic.CoreIceLogic) :: any
local EventIceLogic = require(Shared.Logic.EventIceLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local QaTarget = require(script.Parent.QaTarget) :: any

local function running(): boolean
	local ok, yes = pcall(function(): boolean
		return RunService:IsRunning() and RunService:IsServer()
	end)
	return ok and yes == true and type(game:GetService("Workspace"):GetAttribute("CoreIceNext")) == "number"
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
	t.test("Shared ice | rejoining before a sample needs new work, reward credit survives", function()
		if not running() then
			t.skip("needs the server Ice module in Studio Play")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Ice = require(Server.Systems.Ice) :: any
		local Pace = require(Shared.Logic.EventPace) :: any
		local players = game:GetService("Players")
		-- Isolated identity doubles. No profile, live event or active player is changed.
		local a = { UserId = 1, DisplayName = "A", Parent = players }
		local b = { UserId = 2, DisplayName = "B", Parent = players }
		local work = { [a] = { length = 3, lines = 0 }, [b] = { length = 3, lines = 0 } }
		local block: any = {
			helpers = { [a] = {}, [b] = {} },
			sight = {},
			share = { total = 75, work = work, states = {} },
			melt = { layer = 1, layers = { { { open = 1 }, { open = 1 } }, { { open = 1 } } } },
			part = { SetAttribute = function() end },
			eventPace = Pace.new(),
		}
		Pace.start(block.eventPace, 0, 300)
		t.expect(Ice.eventWorkers(block, 75, 4)).toBe(2)
		block.melt.layer = 2
		work[a].length += 3
		work[b].length += 3
		Ice.dropHelper(block, b)
		t.expect(work[b].length).toBe(6)
		block.helpers[b] = {}
		t.expect(Ice.eventWorkers(block, 75, 8)).toBe(1)
		work[a].length += 3
		work[b].length += 3
		t.expect(Ice.eventWorkers(block, 75, 12)).toBe(2)
		block.helpers[b] = nil
		work[a].length += 3
		t.expect(Ice.eventWorkers(block, 75, 16)).toBe(1)
	end)

	t.test("COR-02-AC4 engine: announcement, rise, monotonic progress at <= 4 Hz, one CoreIceEnd", function()
		if not running() then
			t.skip("needs a running server with the Core Ice clock (Studio Play)")
		end
		local Workspace = game:GetService("Workspace")
		local Server = ServerScriptService:WaitForChild("Server")
		local CoreIce = require(Server.Systems.CoreIce) :: any
		local Ice = require(Server.Systems.Ice) :: any
		local prev = CoreIce.live()
		if prev and Ice.get(prev.id) then
			Ice.remove(prev)
			CoreIce.step()
		end
		local block: any = nil
		local conn: RBXScriptConnection? = nil
		local ok, err = pcall(function()
			-- the announcement
			CoreIce.announce(3)
			local soon = Workspace:GetAttribute("CoreIceSoon")
			local now = Workspace:GetServerTimeNow()
			t.expect(type(soon)).toBe("number")
			t.expect(soon > now + 1.5 and soon < now + 4).toBe(true)
			t.expect(Workspace:GetAttribute("CoreIceLive")).toBe(false)
			-- the rise on the clock's step
			t.expect(waitFor(8, function(): boolean
				return Workspace:GetAttribute("CoreIceLive") == true
			end)).toBe(true)
			block = CoreIce.live()
			t.expect(block ~= nil).toBe(true)
			t.expect(Workspace:GetAttribute("CoreIceSoon")).toBe(nil)
			t.expect(Workspace:GetAttribute("CoreIceProgress")).toBe(0)
			t.expect(Workspace:GetAttribute("CoreIcePhase")).toBe(1)
			local st = CoreIce.strength()
			local plan = CoreIceLogic.plan(st.n0)
			t.expect(block.part:GetAttribute("LineCounts")).toBe(IceLogic.countsAttribute(plan.counts))
			t.expect(#block.layout).toBe(3)
			for _, layer in block.layout do
				t.expect(#layer).toBe(plan.lines)
			end
			local size = block.part.Size
			t.expect(math.abs(size.X - CoreIceLogic.SIZE) < 1e-3 and math.abs(size.Y - size.Z) < 1e-3).toBe(true)
			t.expect(math.abs(block.thawFactor - st.factor) < 1e-9).toBe(true)
			t.expect(math.abs(st.dwell / st.factor - plan.work) < 1e-6 * plan.work).toBe(true)
			-- the shared progress: raise the canon's melt each frame for 2 s (below a closed line)
			local seen: { { at: number, v: number } } = {}
			conn = Workspace:GetAttributeChangedSignal("CoreIceProgress"):Connect(function()
				local v = Workspace:GetAttribute("CoreIceProgress")
				table.insert(seen, { at = os.clock(), v = if type(v) == "number" then v else -1 })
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
				-- one dip in the middle: the shown progress never follows it down
				if step == 60 then
					for _, l in m.layers[1] do
						for j in l.melt do
							l.melt[j] = 0.05
						end
					end
				end
				task.wait()
			end
			task.wait(0.3)
			local c = conn
			if c then
				c:Disconnect()
			end
			t.expect(#seen >= 2).toBe(true)
			t.expect(#seen <= 2.3 * CoreIceLogic.PROGRESS_RATE + 1).toBe(true)
			for i, s in seen do
				t.expect(s.v >= 0 and s.v <= 1).toBe(true)
				if i > 1 then
					t.expect(s.v >= seen[i - 1].v).toBe(true)
				end
			end
			-- A departed tracer still has work but is absent at CoreIceEnd.
			block.share.work["departed"] = { length = 0.2, lines = 0 }
			Ice.remove(block)
			CoreIce.step()
			local e1 = CoreIce.lastEnd()
			t.expect(e1 ~= nil).toBe(true)
			t.expect(e1.outcome).toBe("faded")
			t.expect(e1.participants).toBe(0)
			CoreIce.step()
			t.expect(CoreIce.lastEnd()).toBe(e1)
			t.expect(Workspace:GetAttribute("CoreIceLive")).toBe(false)
			t.expect(Workspace:GetAttribute("CoreIceProgress")).toBe(nil)
			t.expect(Workspace:GetAttribute("CoreIcePhase")).toBe(nil)
		end)
		local c = conn
		if c then
			c:Disconnect()
		end
		if block and Ice.get(block.id) then
			Ice.remove(block)
			CoreIce.step()
		end
		if not ok then
			error(err, 0)
		end
	end)
	t.test("COR-03 engine: a zone 8 cursor at the reference pace; the cooldown refuses, a clear stamp pays", function()
		if not running() then
			t.skip("needs a running server with the Core Ice clock (Studio Play)")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local QA = require(Server.Systems.QA) :: any
		local p = QaTarget.player()
		if not p or not p.Character or not QA.allowed(RunService:IsStudio(), p.UserId) then
			t.skip("needs Play with a QA player")
		end
		local player = p :: Player
		local CoreIce = require(Server.Systems.CoreIce) :: any
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local profile = PlayerData.get(player)
		local saved = {
			heater = profile.heater,
			zones = table.clone(profile.zones),
			rise = profile.coreIce.rise,
			cframe = (player.Character :: Model):GetPivot(),
		}
		local prev = CoreIce.live()
		if prev and Ice.get(prev.id) then
			Ice.remove(prev)
			CoreIce.step()
		end
		local block: any = nil
		local restore = require(script.Parent.QaRewards).begin(player)
		local ok, err = pcall(function()
			-- A synthetic discovery must never be the real album's Heartwood unlock.
			profile.album = {}
			for _, b in { "amber", "coral", "pine", "forge", "grotto", "polar", "sanctum" } do
				profile.zones[b] = true
			end
			profile.heater = 12 -- a zone 8 heater
			local hrp = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			block = CoreIce.spawn(hrp.CFrame * CFrame.new(0, -3, -12), 1)
			t.expect(block ~= nil).toBe(true)
			local size = block.part.Size
			block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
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
			-- a contributor's work (as a full trace leaves it) for the reward pass
			block.share.work[player] = { length = block.share.total, lines = 1 }
			local cores = profile.stats.coresJoined
			-- rewarded 5 min ago in another server: on the cooldown
			local recent = CoreIce.rise() - 300
			profile.coreIce.rise = recent
			t.expect(#CoreIce.reward(block)).toBe(0)
			local r1 = CoreIce.lastRewards()[player]
			t.expect(r1 ~= nil and r1.rested == true and r1.coins == 0 and r1.pet == false).toBe(true)
			t.expect(profile.stats.coresJoined).toBe(cores)
			t.expect(profile.coreIce.rise).toBe(recent)
			-- the stamp cleared (QA coreIce('ready')): the same event pays once and stamps its rise
			profile.coreIce.rise = 0
			-- Mirror the live tier restrictions without starting a lobby-wide
			-- rest or announcing a synthetic rare reward to other testers.
			local RareRest = require(Server.Systems.RareRest) :: any
			local lobby = RareRest.lobbyRest()
			local fixtureTier: string? = nil
			CoreIce.setLobbyRest({
				resting = lobby.resting,
				spawned = function(tier: string)
					fixtureTier = tier
				end,
			})
			local paidOk, paid = pcall(CoreIce.reward, block)
			CoreIce.setLobbyRest(lobby)
			if not paidOk then
				error(paid, 0)
			end
			t.expect(#paid).toBe(1)
			local r2 = CoreIce.lastRewards()[player]
			t.expect(r2.rested).toBe(false)
			t.expect(fixtureTier).toBe(if r2.rarity == "legendary" then r2.rarity else nil)
			t.expect(r2.coins > 0).toBe(true)
			t.expect(CoreIceLogic.closed(nil)[r2.rarity]).toBe(nil) -- a table tier
			t.expect(profile.stats.coresJoined).toBe(cores + 1)
			t.expect(profile.coreIce.rise).toBe(CoreIce.rise())
		end)
		if block and Ice.get(block.id) then
			Ice.remove(block)
			CoreIce.step()
		end
		profile.heater = saved.heater
		profile.zones = saved.zones
		profile.coreIce.rise = saved.rise
		Ice.releaseFor(player)
		restore()
		if player.Character then
			(player.Character :: Model):PivotTo(saved.cframe)
			Movement.reset(player)
		end
		if not ok then
			error(err, 0)
		end
	end)
end
