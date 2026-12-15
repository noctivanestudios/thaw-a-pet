--!strict
-- Spec rev 162b (owner 2026-12-09: "Make the pet start running away a bit later. It starts running while my
-- ice-breaking animation is still playing."): a fresh runner bolts only after the client's break animation
-- of its block's class has ended, plus a beat. One source (Config/Breakout) for the client animation and
-- the server hold: the shard flight per class (Effects/IceBreak), the crack's camera hold
-- (BeamController.CRACK_HOLD) and the beat; CatchLogic.breakout is what Systems/Catch and the chase sim
-- ask every tick. Controls come back with the camera. Wiring checks read the source and skip
-- where it cannot be read (a Play server). The live hold is CatchEngine.spec "rev 162b".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Breakout = require(Shared.Config.Breakout) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local EPS = 1e-9

-- A source file's text with its comments removed (nil where it cannot be read).
local function code(instancePath: { string }, file: string): string?
	local okStudio, fromStudio = pcall(function()
		local node: Instance = game
		for _, name in instancePath do
			node = node:FindFirstChild(name) :: Instance
		end
		return (node :: any).Source
	end)
	local text: string? = nil
	if okStudio and type(fromStudio) == "string" then
		text = fromStudio
	else
		local okFile, fromFile = pcall(function()
			return (require :: any)("@lune/fs").readFile(file)
		end)
		text = if okFile and type(fromFile) == "string" then fromFile else nil
	end
	return if text then (string.gsub(text, "%-%-[^\n]*", "")) else nil
end

local function has(src: string, needle: string): boolean
	return string.find(src, needle, 1, true) ~= nil
end

return function(t: any)
	t.test("rev 162b every ice class has a shard flight; an unknown class gets the longest", function()
		local longest = 0
		for _, cls in IceClasses.list do
			local life = Breakout.SHARD_LIFE[cls.id]
			t.expect(`{cls.id} {type(life) == "number" and life > 0}`).toBe(`{cls.id} true`)
			longest = math.max(longest, life)
		end
		for id in Breakout.SHARD_LIFE do
			t.expect(`{id} is a class {IceClasses.byId[id] ~= nil}`).toBe(`{id} is a class true`)
		end
		t.expect(Breakout.SHARD_LONGEST).toBe(longest)
		t.expect(Breakout.shardLife(nil)).toBe(longest)
		t.expect(Breakout.shardLife("no such class")).toBe(longest)
		-- One net tick for the glance, with no extra wait after the burst.
		t.expect(Breakout.BEAT >= CatchLogic.TICK).toBe(true)
	end)

	t.test("rev 162b the runner starts at or after the break's end + the beat, for every class", function()
		local function check(id: string?)
			local name = tostring(id)
			local shards = Breakout.shardLife(id)
			local breakEnd = Breakout.breakSeconds(id)
			local hold = Breakout.holdSeconds(id)
			t.expect(hold <= 0.5 + EPS).toBe(true)
			-- the break is the longest of its parts: the shards and the camera hold
			t.expect(`{name} {math.abs(breakEnd - math.max(shards, Breakout.CAMERA_HOLD)) < EPS}`).toBe(`{name} true`)
			t.expect(`{name} {hold >= shards + Breakout.BEAT - EPS}`).toBe(`{name} true`)
			t.expect(`{name} {hold >= Breakout.CAMERA_HOLD + Breakout.BEAT - EPS}`).toBe(`{name} true`)
			-- the server's 10 Hz ticks: break, then beat, then it runs; never running before the hold
			local first: number? = nil
			local sawBeat = false
			for k = 1, 40 do
				local age = k * CatchLogic.TICK
				local phase = CatchLogic.breakout(age, id)
				if age < breakEnd - EPS then
					t.expect(`{name} {age} {phase}`).toBe(`{name} {age} break`)
				elseif age < hold - EPS then
					t.expect(`{name} {age} {phase}`).toBe(`{name} {age} beat`)
					sawBeat = true
				else
					t.expect(`{name} {age} {phase}`).toBe(`{name} {age} nil`)
					first = first or age
				end
			end
			t.expect(`{name} beat {sawBeat}`).toBe(`{name} beat true`)
			t.expect(`{name} first run {first ~= nil and (first :: number) >= shards + Breakout.BEAT - EPS}`)
				.toBe(`{name} first run true`)
		end
		check(nil)
		check("no such class")
		for _, cls in IceClasses.list do
			check(cls.id)
		end
	end)

	t.test("a delayed tick credits only the glance to the ring and only the tail to movement", function()
		local beat, moving = CatchLogic.breakoutTime(0.52, 0.15, nil)
		assert(math.abs(beat - 0.12) < EPS and math.abs(moving - 0.02) < EPS, "late tick crossed the hold")
		local ringTime, chaseTime = 0, 0
		for i = 1, 10 do
			local b, m = CatchLogic.breakoutTime(i / 10, 0.1, nil)
			ringTime += b + m
			chaseTime += m
		end
		assert(math.abs(ringTime - 0.62) < EPS and math.abs(chaseTime - 0.5) < EPS, "first second of chase")
	end)

	t.test("rev 162b the beat's glance turns the drawn pet towards its owner's side, not round", function()
		local heading = Vector3.new(0, 0, 1)
		for _, owner in { Vector3.new(3, 0, -5), Vector3.new(-3, 0, -5), Vector3.new(0, 4, -5), Vector3.new(5, 0, 2) } do
			local g = CatchLogic.glance(heading, owner)
			t.expect(math.abs(g.Y) < EPS and math.abs(g.Magnitude - 1) < 1e-6).toBe(true)
			-- GLANCE off its heading, on the owner's side
			t.expect(math.abs(math.acos(math.clamp(g:Dot(heading), -1, 1)) - CatchLogic.GLANCE) < 1e-6).toBe(true)
			local flatOwner = Vector3.new(owner.X, 0, owner.Z).Unit
			local other = CatchLogic.glance(heading, Vector3.new(-owner.X, 0, owner.Z))
			if math.abs(owner.X) > EPS then
				t.expect(g:Dot(flatOwner) > other:Dot(flatOwner)).toBe(true)
			end
		end
	end)

	t.test("rev 162b the client animation and the server hold read the same Config/Breakout", function()
		local iceBreak = code(
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Effects", "IceBreak" },
			"src/client/Effects/IceBreak.luau"
		)
		local beam = code(
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "BeamController" },
			"src/client/Controllers/BeamController.luau"
		)
		local ice = code(
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "IceController" },
			"src/client/Controllers/IceController.luau"
		)
		local catch = code({ "ServerScriptService", "Server", "Systems", "Catch" }, "src/server/Systems/Catch.luau")
		local server = code({ "ServerScriptService", "Server", "Systems", "Ice" }, "src/server/Systems/Ice.luau")
		if not (iceBreak and beam and ice and catch and server) then
			t.skip("needs the source (offline runner or Studio command bar)")
			return
		end
		-- client: the shards fly for the block class's life, the camera holds CAMERA_HOLD (no own numbers)
		t.expect(has(iceBreak, "local life = Breakout.shardLife(classId)")).toBe(true)
		t.expect(has(iceBreak, "IceBreak.LIFE = Breakout.SHARD_LONGEST")).toBe(true)
		t.expect(has(iceBreak, "t >= life")).toBe(true)
		t.expect(has(beam, "BeamController.CRACK_HOLD = Breakout.CAMERA_HOLD")).toBe(true)
		-- The camera hold token guards both the camera and movement against stale callbacks.
		t.expect(has(beam, "controlsAfterBolt")).toBe(false)
		local offline, simulator = pcall(function()
			return (require :: any)("@lune/fs").readFile("tools/sim/catch_sim.luau")
		end)
		if offline then
			t.expect(has(simulator, 'local lock = opts.lock or "camera"')).toBe(true)
			t.expect(has(simulator, "else Breakout.CAMERA_HOLD")).toBe(true)
			t.expect(has(simulator, "CatchLogic.breakoutTime(t, DT, nil)")).toBe(true)
		end
		t.expect(string.find(beam, "handBackCamera%(%)%s+setControls%(true%)") ~= nil).toBe(true)
		t.expect(has(ice, 'part:GetAttribute("Class")')).toBe(true)
		-- server: the prize carries the block's class and every tick asks CatchLogic.breakout with it
		t.expect(has(server, "prize.cls = block.cls")).toBe(true)
		t.expect(has(catch, "cls = prize.cls")).toBe(true)
		t.expect(has(catch, "CatchLogic.breakoutTime(now - run.started, dt, run.cls)")).toBe(true)
		t.expect(has(catch, 'part:SetAttribute("State", "breakout")')).toBe(true)
	end)
end
