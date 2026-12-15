--!strict
-- R21 movement checks, rev 40 (Codex audit 2026-12-04 finding 1.2): the movement budget
-- (Logic/MoveLogic) that replaced the 4 studs of slack renewed on every check (~61 studs/s still
-- counted at 10 Hz). Unit: honest walking at the highest Speed level with jumps, network jitter
-- and a stalled connection never overdraws; a 2x speed hack overdraws within a few seconds and
-- stays overdrawn; the audit's 61 studs/s and a teleport fail at once; time refills an overdrawn
-- budget. Engine (Play with a player; skipped offline and in Edit): Systems/Movement walking a
-- character at its walk speed passes every check and hands back the validated position, a 2x
-- speed hack fails within a few seconds, and 3 failures return the character.
-- Offline: lune run tools/sim/run_specs.luau Movement.spec

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MoveLogic = require(Shared.Logic.MoveLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local Economy = require(Shared.Config.Economy) :: any

local SAMPLE = 0.2 -- Systems/Movement.SAMPLE (the server's sampling period)

-- Samples a path: `speedAt(t)` studs/s along a heading that turns now and then; `lag(t)` how late
-- (s) the server sees the position at sample time t. Returns the lowest budget and the first time
-- a sample failed (nil: never), sampling every `period` (± jitter) for `seconds`.
local function walk(
	walkSpeed: number,
	seconds: number,
	speedAt: (number) -> number,
	lag: ((number) -> number)?,
	period: number?,
	seed: number?
): (number, number?)
	local rng = Random.new(seed or 1)
	local dt = 0.01
	-- the true path: distance along a curvy line, recorded every 10 ms
	local path: { Vector3 } = { Vector3.zero }
	local heading = 0
	local pos = Vector3.zero
	for i = 1, math.ceil(seconds / dt) + 1 do
		heading += rng:NextNumber(-1.5, 1.5) * dt
		local v = speedAt(i * dt)
		pos += Vector3.new(math.cos(heading), 0, math.sin(heading)) * v * dt
		-- a jump: up and down, sideways at walk speed (Humanoid air control keeps it)
		local y = if (i % 150) < 40 then 3 * math.sin(math.pi * (i % 150) / 40) else 0
		path[i + 1] = Vector3.new(pos.X, y, pos.Z)
	end
	local function seen(t: number): Vector3
		local k = math.clamp(math.floor(t / dt) + 1, 1, #path)
		return path[k]
	end
	local left = MoveLogic.cap(walkSpeed)
	local lowest = left
	local failedAt: number? = nil
	local t = 0
	local last = seen(0)
	local lastT = 0
	while t < seconds do
		t += (period or SAMPLE) + rng:NextNumber(-0.05, 0.05)
		local p = seen(t - (if lag then lag(t) else 0))
		local move = Vector3.new(p.X - last.X, 0, p.Z - last.Z).Magnitude
		left = MoveLogic.spend(left, walkSpeed, t - lastT, move)
		last, lastT = p, t
		lowest = math.min(lowest, left)
		if not MoveLogic.ok(left) and failedAt == nil then
			failedAt = t
		end
	end
	return lowest, failedAt
end

return function(t: any)
	local walkMin = EconomyLogic.walkSpeed(0)
	local walkMax = EconomyLogic.walkSpeed(Economy.BOOTS_MAX)

	t.test("R21 rev 40 honest walking at the top Speed level passes: jumps, jitter, a 2 s stall", function()
		t.expect(walkMax > walkMin).toBe(true)
		for _, ws in { walkMin, walkMax } do
			-- two minutes of walking at full speed with jumps, sampled every 0.2 s +- 0.05 s
			local lowest, failed = walk(ws, 120, function()
				return ws
			end)
			t.expect(failed).toBe(nil)
			t.expect(lowest >= 0).toBe(true)
			-- network jitter: the server sees the character 50-350 ms late, varying every sample
			local jitter = Random.new(7)
			lowest, failed = walk(ws, 120, function()
				return ws
			end, function()
				return jitter:NextNumber(0.05, 0.35)
			end)
			t.expect(failed).toBe(nil)
			-- a connection that stalls 2 s (the server sees nothing move) and then catches up at once
			lowest, failed = walk(ws, 30, function()
				return ws
			end, function(at: number): number
				return if at >= 10 and at < 12 then at - 10 else 0
			end)
			if failed ~= nil then
				error(`walk {ws}: a 2 s stall failed at {failed} s (lowest budget {lowest})`)
			end
			-- checks at the catch ring's 10 Hz on top of the sampler change nothing
			lowest, failed = walk(ws, 60, function()
				return ws
			end, nil, 0.1)
			t.expect(failed).toBe(nil)
		end
	end)

	t.test("R21 rev 40 a 2x speed hack overdraws within a few seconds and stays overdrawn", function()
		for _, ws in { walkMin, walkMax } do
			-- sampled from a full budget: the drain is (2 - 1.3) x walk per second
			local left = MoveLogic.cap(ws)
			local tt, failedAt = 0, nil
			while tt < 20 do
				tt += SAMPLE
				left = MoveLogic.spend(left, ws, SAMPLE, 2 * ws * SAMPLE)
				if not MoveLogic.ok(left) then
					failedAt = failedAt or tt
				elseif failedAt then
					error(`walk {ws}: a 2x hack passed again at {tt} s`)
				end
			end
			if failedAt == nil or failedAt > 4 then
				error(`walk {ws}: a 2x hack first failed at {tostring(failedAt)} s (want <= 4 s)`)
			end
			-- on a curvy path with jumps too
			local _, failed = walk(ws, 20, function()
				return 2 * ws
			end)
			t.expect(failed ~= nil and (failed :: number) <= 4.5).toBe(true)
			-- 1.5x is caught too, later; 1.25x is inside the 30 % slack honest play needs
			_, failed = walk(ws, 30, function()
				return 1.5 * ws
			end)
			t.expect(failed ~= nil and (failed :: number) <= 13).toBe(true)
			_, failed = walk(ws, 60, function()
				return 1.25 * ws
			end)
			t.expect(failed).toBe(nil)
		end
	end)

	t.test("R21 rev 40 the old 61 studs/s and a teleport fail; time refills an overdrawn budget", function()
		local ws = walkMin
		-- the audit's case: 6.08 studs per 0.1 s check (walk x 0.1 x 1.3 + 4) passed every check
		local left = MoveLogic.cap(ws)
		local failedAt = nil
		for i = 1, 30 do
			left = MoveLogic.spend(left, ws, 0.1, ws * 0.1 * 1.3 + 4)
			if not MoveLogic.ok(left) and failedAt == nil then
				failedAt = i * 0.1
			end
		end
		t.expect(failedAt ~= nil and failedAt <= 1).toBe(true)
		-- a teleport one stud past a full budget fails at once
		left = MoveLogic.spend(MoveLogic.cap(ws), ws, 0, MoveLogic.cap(ws) + 1)
		t.expect(MoveLogic.ok(left)).toBe(false)
		-- standing still refills it at walk x 1.3 per second, never above the cap
		local need = -left / (ws * MoveLogic.SLACK)
		t.expect(MoveLogic.ok(MoveLogic.spend(left, ws, need * 0.9, 0))).toBe(false)
		t.expect(MoveLogic.ok(MoveLogic.spend(left, ws, need * 1.1, 0))).toBe(true)
		t.expect(MoveLogic.spend(0, ws, 1000, 0)).toBe(MoveLogic.cap(ws))
		-- the cap: 1.5 s of refill + 4 studs
		t.expect(math.abs(MoveLogic.cap(16) - (16 * 1.3 * 1.5 + 4)) < 1e-9).toBe(true)
		-- garbage moves overdraw
		t.expect(MoveLogic.ok(MoveLogic.spend(MoveLogic.cap(ws), ws, 0.2, 0 / 0))).toBe(false)
		t.expect(MoveLogic.ok(MoveLogic.spend(MoveLogic.cap(ws), ws, 0.2, math.huge))).toBe(false)
	end)

	-- Spec rev 100 (owner 2026-12-05: "more Speed levels"): Speed 0..48, 16 + 1 x level, so the top walk
	-- is 64 studs/s (was 29.5), and Sure-foot (+12 % at most, R38) takes it to 71.68. The budget scales
	-- with the walk, so every rev 40 guarantee holds at the new top: honest walking with jumps, jitter
	-- and a 2 s stall passes; 2x fails within 4 s; a jump of a full budget plus a stud fails at once.
	t.test("R21 rev 100 the new top Speed (64 studs/s, 71.68 with Sure-foot) keeps the movement budget sane", function()
		local EconomyData = require(Shared.Config.EconomyData) :: any
		t.expect(Economy.BOOTS_MAX).toBe(48)
		t.expect(walkMax).toBe(64)
		local sure = walkMax * (1 + EconomyData.skills.sureFoot.walkCap)
		t.expect(math.abs(sure - 71.68) < 1e-9).toBe(true)
		for _, ws in { walkMax, sure } do
			-- the cap holds 1.5 s of refill + 4 studs: 128.8 studs at 64 (35.2 at 16), about 2 s of
			-- walking at that speed, so a burst of free movement stays a short one
			t.expect(math.abs(MoveLogic.cap(ws) - (ws * 1.3 * 1.5 + 4)) < 1e-9).toBe(true)
			t.expect(MoveLogic.cap(ws) / ws < 2.1).toBe(true)
			t.expect(MoveLogic.ok(MoveLogic.spend(MoveLogic.cap(ws), ws, 0, MoveLogic.cap(ws) + 1))).toBe(false)
			-- a minute at full speed with jumps and a 50-350 ms jitter passes
			local jitter = Random.new(100)
			local _, failed = walk(ws, 60, function()
				return ws
			end, function()
				return jitter:NextNumber(0.05, 0.35)
			end)
			t.expect(failed).toBe(nil)
			-- twice the top fails within 4.5 s on a curvy path with jumps
			_, failed = walk(ws, 20, function()
				return 2 * ws
			end)
			t.expect(failed ~= nil and (failed :: number) <= 4.5).toBe(true)
		end
		-- 64 is a 4x walk; the old top (29.5 studs/s) is now between Speed 13 and 14; the 61 studs/s the
		-- audit found still fails within a second at walk 16 (previous test)
		t.expect(EconomyLogic.walkSpeed(13) < 29.5 and EconomyLogic.walkSpeed(14) > 29.5).toBe(true)
	end)

	-- Engine ----------------------------------------------------------------------------------------
	t.test("SKL-01 a missing or replaced root cannot keep a previous character's aura", function()
		local ok, run = pcall(function()
			return game:GetService("RunService")
		end)
		if not ok or not run:IsRunning() then
			t.skip("needs Play with server modules")
		end
		local Movement = require(game:GetService("ServerScriptService").Server.Systems.Movement) :: any
		local function character(x: number): any
			local r = {
				Position = Vector3.new(x, 2, 3),
				IsA = function(_self: any, class: string)
					return class == "BasePart"
				end,
			}
			return {
				FindFirstChild = function(_self: any, name: string)
					return if name == "HumanoidRootPart" then r else nil
				end,
			}
		end
		local p: any = { Character = character(1) }
		Movement.reset(p, 1)
		t.expect(Movement.lastValid(p)).toBe(Vector3.new(1, 2, 3))
		p.Character = nil
		t.expect(Movement.lastValid(p)).toBe(nil)
		p.Character = character(10)
		t.expect(Movement.lastValid(p)).toBe(nil)
		Movement.reset(p, 1)
		t.expect(Movement.lastValid(p)).toBe(Vector3.new(10, 2, 3))
		p.Character = nil
		Movement.reset(p, 1)
	end)

	t.test("R21 rev 40 engine: walking passes with the validated position; a 2x hack fails and returns", function()
		local okPlayers = pcall(function()
			return game:GetService("Players")
		end)
		local okRun, RunService = pcall(function()
			return game:GetService("RunService")
		end)
		if not okPlayers or not okRun or not (RunService :: RunService):IsRunning() then
			t.skip("needs Play with a player")
		end
		local p = QaTarget.player()
		local character = p and p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not p or not character or not root or not root:IsA("BasePart") then
			t.skip("needs Play with a player")
		end
		local ServerScriptService = game:GetService("ServerScriptService")
		local Movement = require(ServerScriptService.Server.Systems.Movement) :: any
		local Biomes = require(Shared.Config.Biomes) :: any
		local hrp = root :: BasePart
		local home = (character :: Model):GetPivot()
		local wasAnchored = hrp.Anchored
		local ok, err = pcall(function()
			-- anchored: the client's physics cannot move it, only this test does (in the starter zone)
			hrp.Anchored = true
			local centre = Biomes.starter.origin + Vector3.new(0, 4, 0)
			local radius = 15
			local angle = 0
			local function place(a: number)
				hrp.CFrame = CFrame.new(centre + Vector3.new(math.cos(a), 0, math.sin(a)) * radius)
			end
			place(angle)
			Movement.reset(p)
			local ws = Movement.walkSpeed(p)
			-- 3 s at the walk speed (each step covers walk x the time that really passed)
			local last = os.clock()
			local t0 = last
			while os.clock() - t0 < 3 do
				task.wait(0.1)
				local now = os.clock()
				angle += ws * (now - last) / radius
				last = now
				place(angle)
				local passed, at = Movement.check(p)
				if not passed then
					error(`honest walk failed at {os.clock() - t0} s (budget {Movement.budget(p)})`)
				end
				t.expect(at ~= nil and ((at :: Vector3) - hrp.Position).Magnitude < 1e-3).toBe(true)
			end
			-- then 2x the walk speed: it fails within a few seconds, without a position
			local failedAt: number? = nil
			local t1 = os.clock()
			last = t1
			while os.clock() - t1 < 6 and failedAt == nil do
				task.wait(0.1)
				local now = os.clock()
				angle += 2 * ws * (now - last) / radius
				last = now
				place(angle)
				local passed, at = Movement.check(p)
				if not passed then
					failedAt = os.clock() - t1
					t.expect(at).toBe(nil)
				end
			end
			if failedAt == nil or (failedAt :: number) > 4.5 then
				error(`a 2x hack first failed at {tostring(failedAt)} s (want <= 4.5 s)`)
			end
			-- still hacking: two more failures (3 within 5 s) return it to the last valid position.
			-- The 5 Hz sampler runs between these steps too. The anchored root stands still between
			-- them, so time can refill a slightly overdrawn budget, and the sampler then validates a
			-- spot that just failed its check: the debt is paid, as R21 intends. In Studio on
			-- 2026-12-04 the return landed 3.72 and 3.23 studs (one hack step) past a position read
			-- before these steps; an offline replay of this procedure was off in 251 of 500
			-- sampler phases. The last valid position is therefore read right before each check,
			-- with no yield between the read and the check that returns. Steps follow real time
			-- (2x walk x dt), so the refill (1.3x walk x dt) never covers one and every check fails.
			local valid: Vector3 = Movement.lastValid(p) :: Vector3
			local hacked: Vector3 = hrp.Position
			for _ = 1, 2 do
				task.wait(0.1)
				local now = os.clock()
				angle += 2 * ws * (now - last) / radius
				last = now
				place(angle)
				hacked = hrp.Position
				valid = Movement.lastValid(p) :: Vector3
				t.expect((Movement.check(p))).toBe(false)
			end
			local back = Vector3.new(hrp.Position.X - valid.X, 0, hrp.Position.Z - valid.Z).Magnitude
			if back > 0.01 then -- exact up to float32 rounding; the return adds 0.5 studs of height only
				error(`not returned to the last valid position ({back} studs off)`)
			end
			-- and it really went back: the valid spot lies at least one hack step behind the hacked one
			local undone = Vector3.new(hacked.X - valid.X, 0, hacked.Z - valid.Z).Magnitude
			if undone < ws * 0.1 then
				error(`the return did not undo the hack ({undone} studs)`)
			end
			-- with an empty budget: no fresh burst after the return
			t.expect((Movement.budget(p) :: number) <= MoveLogic.cap(ws) * 0.5).toBe(true)
		end)
		hrp.Anchored = wasAnchored
		local model = character :: Model
		model:PivotTo(home)
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)
end
