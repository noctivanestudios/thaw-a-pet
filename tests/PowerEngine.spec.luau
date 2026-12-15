--!strict
-- OVH-02 engine (GAME_SPEC R43, §5 settings.power, §12 ThawModes, §13 PowerSet; spec rev 106 and rev
-- 109) and the ZON-06 Forge vents that stay: the PowerSet remote through its real Guard pipeline
-- (Guard.dispatch), the saved mode in the profile and the state snapshot, ThawModes, and the vents in
-- the installed world. Needs Play with a player: ServerStorage.QA:Invoke("runTests", nil, "PowerEngine")
-- (t.skip otherwise).
-- * AC2: anything but a whole number 1..3 is refused "args" and changes nothing; a locked mode is refused
--   "power"; a restricted account (R16) switches like anyone; the choice is saved in settings.power and
--   is in the next state snapshot (Logic/StateMirror replaces the client's copy with it);
-- * owner 2026-12-05: a switch in the middle of an attempt (Ice.inFocus) is allowed;
-- * faster than 4/s (burst 6) the rate limit drops the surplus;
-- * AC7: ThawModes, one event per mode used, value = seconds, field = mode;
-- * ZON-06-AC3: the Forge has 4-6 vents, no other zone any; a block within 14 studs of one is Warm and
--   thaws x1.2 (+/- 2 %), a block farther away is not.
-- Each case puts back what it changed (zones, settings.power, policy, Analytics, rate limit, blocks).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local NetFolder = Server:WaitForChild("Net")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local VentLogic = require(Shared:WaitForChild("Logic"):WaitForChild("VentLogic")) :: any

local AMBER = { birch = true, amber = true }
local FORGE = { birch = true, amber = true, coral = true, pine = true, forge = true }

return function(t: any)
	local function setup(): (Player, any)
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local PlayerData = require(Server:WaitForChild("Data"):WaitForChild("PlayerData")) :: any
		local profile = PlayerData.get(p)
		if not profile then
			t.skip("needs a loaded profile")
		end
		return p :: Player, profile
	end

	-- Runs `fn` with the player's zones replaced by `zones` (merged over theirs: nothing is taken away
	-- but the listed false ones), the reject hook and an Analytics recorder; puts everything back.
	local function withPower(zones: { [string]: boolean }, fn: (p: Player, profile: any, log: any) -> ())
		local p, profile = setup()
		local Guard = require(NetFolder:WaitForChild("Guard")) :: any
		local RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any
		local Analytics = require(Server:WaitForChild("Analytics")) :: any
		local Perks = require(Systems:WaitForChild("Perks")) :: any
		local Power = require(Systems:WaitForChild("Power")) :: any
		local savedZones = profile.zones
		local savedPower = profile.settings.power
		local savedPolicy = table.clone(Perks.policy(p))
		local savedTally = Power.tallyOf(p)
		local log = { rejects = {} :: { string }, drops = 0, custom = {} :: { any } }
		local off = Guard.onReject(function(player: Player, remote: string, reason: string, count: number?)
			if player == p and remote == Power.REMOTE then
				if reason == "rate" then
					log.drops += count or 1
				else
					table.insert(log.rejects, reason)
				end
			end
		end)
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(player: Player, name: string, value: number, fields: any)
				if player == p then
					table.insert(log.custom, { name = name, value = value, fields = fields })
				end
			end,
		})
		profile.zones = zones
		profile.settings.power = "normal"
		RateLimit.clear(p)
		local ok: boolean, err: any = pcall(fn, p, profile, log)
		Power.flush(p) -- the test's seconds go to the recorder, not to the real backend
		Analytics.setBackend(nil)
		if type(off) == "function" then
			off()
		end
		profile.zones = savedZones
		profile.settings.power = savedPower
		Perks.setPolicyForQA(p, savedPolicy.restrictedRandom == true, savedPolicy.paidTrading == true)
		for mode, seconds in savedTally do
			Power.beamTime(p, seconds, mode)
		end
		RateLimit.clear(p)
		if not ok then
			error(err, 0)
		end
	end

	local function guard(): any
		return require(NetFolder:WaitForChild("Guard")) :: any
	end

	t.test("OVH-02-AC2 engine: PowerSet takes whole numbers 1..3 only; anything else is 'args'", function()
		withPower(FORGE, function(p, profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			local RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any
			-- F-h (Studio batch 2026-12-09): 11 calls in a row are more than Power.BURST, so the rate limit
			-- (it runs before the argument check) dropped the surplus. Each call gets a fresh bucket here;
			-- the rate limit has its own test below.
			local function send(...: any)
				RateLimit.clear(p)
				guard().dispatch(Power.REMOTE, p, ...)
			end
			for _, v in { 0, 4, 2.5, -1, 0 / 0, math.huge, "x", "2", true, {} } :: { any } do
				send(v)
			end
			send() -- no argument
			t.expect(log.drops).toBe(0)
			t.expect(#log.rejects).toBe(11)
			for _, reason in log.rejects do
				t.expect(reason).toBe("args")
			end
			t.expect(profile.settings.power).toBe("normal")
		end)
	end)

	t.test("OVH-02-AC2 engine (rev 109): a locked mode is refused 'power'; Overdrive opens with the Forge", function()
		withPower(AMBER, function(p, profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			guard().dispatch(Power.REMOTE, p, 3)
			t.expect(table.concat(log.rejects, ",")).toBe("power")
			t.expect(profile.settings.power).toBe("normal")
			t.expect((Power.allowed(p, "overdrive"))).toBe(false)
			guard().dispatch(Power.REMOTE, p, 1) -- Low is open with Amber Quarry
			t.expect(#log.rejects).toBe(1)
			t.expect(profile.settings.power).toBe("low")
			-- Pine Hollow (zone 4) is not enough
			profile.zones = { birch = true, amber = true, coral = true, pine = true }
			guard().dispatch(Power.REMOTE, p, 3)
			t.expect(log.rejects[2]).toBe("power")
			profile.zones = FORGE
			guard().dispatch(Power.REMOTE, p, 3)
			t.expect(#log.rejects).toBe(2)
			t.expect(profile.settings.power).toBe("overdrive")
			t.expect(Power.get(p)).toBe("overdrive")
		end)
	end)

	t.test("OVH-02-AC2 engine: a restricted account switches; the mode is in the state snapshot", function()
		withPower(FORGE, function(p, profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			local Perks = require(Systems:WaitForChild("Perks")) :: any
			local Sync = require(Systems:WaitForChild("Sync")) :: any
			Perks.setPolicyForQA(p, true, false) -- R16: the modes are earned by play
			local changed: { string } = {}
			local stop = Power.onChanged(function(player: Player, mode: string)
				if player == p then
					table.insert(changed, mode)
				end
			end)
			guard().dispatch(Power.REMOTE, p, 3)
			guard().dispatch(Power.REMOTE, p, 3) -- no change: no second notice
			task.wait()
			stop()
			t.expect(#log.rejects).toBe(0)
			t.expect(profile.settings.power).toBe("overdrive")
			t.expect(table.concat(changed, ",")).toBe("overdrive")
			local snap = Sync.snapshot(p)
			t.expect(snap ~= nil and snap.settings ~= nil and snap.settings.power).toBe("overdrive")
		end)
	end)

	t.test("OVH-02 engine (owner 2026-12-05): a switch in the middle of an attempt is allowed", function()
		withPower(FORGE, function(p, profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			local Ice = require(Systems:WaitForChild("Ice")) :: any
			local IceLogic = require(Shared:WaitForChild("Logic"):WaitForChild("IceLogic")) :: any
			local block = nil
			local ok, err = pcall(function()
				local roll = IceLogic.rollClass("forge", "small", Random.new(5), os.time())
				local char = p.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
				local at = if root then root.Position + Vector3.new(0, 0, 400) else Vector3.new(0, 200, 0)
				block = Ice.spawnBlock("forge", "qa", roll, CFrame.new(at), `qa{p.UserId}#power`, p)
				block.reservedBy = p -- an attempt in progress
				t.expect(Ice.inFocus(p)).toBe(true)
				guard().dispatch(Power.REMOTE, p, 3)
				guard().dispatch(Power.REMOTE, p, 1)
				t.expect(#log.rejects).toBe(0)
				t.expect(profile.settings.power).toBe("low")
			end)
			if block then
				block.reservedBy = nil
				if Ice.get(block.id) == block then
					Ice.remove(block)
				end
			end
			if not ok then
				error(err, 0)
			end
		end)
	end)

	t.test("OVH-02 engine: faster than 4/s (burst 6) the rate limit drops the surplus", function()
		withPower(FORGE, function(p, _profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			local RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any
			local clock = os.clock()
			RateLimit.setClock(function()
				return clock
			end)
			local ok, err = pcall(function()
				for i = 1, 20 do
					guard().dispatch(Power.REMOTE, p, (i % 3) + 1)
				end
				guard().flushDrops(p)
			end)
			RateLimit.setClock(os.clock)
			if not ok then
				error(err, 0)
			end
			t.expect(Power.RATE).toBe(4)
			t.expect(log.drops).toBe(20 - Power.BURST)
			t.expect(#log.rejects).toBe(0)
		end)
	end)

	t.test("OVH-02-AC7 engine: ThawModes sends one event per mode used (seconds, field = mode)", function()
		withPower(FORGE, function(p, _profile, log)
			local Power = require(Systems:WaitForChild("Power")) :: any
			Power.flush(p) -- the session so far (put back afterwards) goes to the recorder first
			table.clear(log.custom)
			Power.beamTime(p, 2.04, "overdrive")
			Power.beamTime(p, 10, "normal")
			Power.beamTime(p, 1, "overdrive")
			Power.beamTime(p, 3) -- the saved mode (normal)
			t.expect(Power.flush(p)).toBe(2)
			t.expect(#log.custom).toBe(2)
			-- F-h: Analytics.custom hands the backend its fields keyed CustomField01..03 (AnalyticsService's
			-- custom field keys), not as a list
			local f1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
			local a, b = log.custom[1], log.custom[2]
			t.expect(`{a.name} {a.value} {a.fields and a.fields[f1]}`).toBe("ThawModes 13 normal")
			t.expect(`{b.name} {b.value} {b.fields and b.fields[f1]}`).toBe("ThawModes 3 overdrive")
			t.expect(Power.flush(p)).toBe(0)
		end)
	end)

	t.test("ZON-06-AC3 engine: 4-6 vents in the Forge only; Warm within 14 studs thaws x1.2", function()
		local p = setup()
		local Vents = require(Systems:WaitForChild("Vents")) :: any
		local Ice = require(Systems:WaitForChild("Ice")) :: any
		local IceLogic = require(Shared:WaitForChild("Logic"):WaitForChild("IceLogic")) :: any
		local Biomes = require(Shared:WaitForChild("Config"):WaitForChild("Biomes")) :: any
		for _, b in Biomes.list do
			local n = #Vents.vents(b.id)
			if b.id == "forge" then
				t.expect(n >= 4 and n <= 6).toBe(true)
			else
				t.expect(`{b.id} {n}`).toBe(`{b.id} 0`)
			end
		end
		local vent = Vents.vents("forge")[1]
		local made = {}
		local ok, err = pcall(function()
			local roll = IceLogic.rollClass("forge", "small", Random.new(3), os.time())
			local near = Ice.spawnBlock(
				"forge",
				"qa",
				roll,
				CFrame.new(vent + Vector3.new(9, 0, 9)), -- 12.7 studs
				`qa{p.UserId}#ventnear`,
				p
			)
			table.insert(made, near)
			local far = nil
			for _, off in
				{
					Vector3.new(16, 0, 0),
					Vector3.new(-16, 0, 0),
					Vector3.new(0, 0, 16),
					Vector3.new(0, 0, -16),
					Vector3.new(34, 0, 0),
					Vector3.new(-34, 0, 0),
					Vector3.new(0, 0, 34),
					Vector3.new(0, 0, -34),
				}
			do
				if not VentLogic.warmAt(vent + off, Vents.vents("forge")) then
					far = Ice.spawnBlock("forge", "qa", roll, CFrame.new(vent + off), `qa{p.UserId}#ventfar`, p)
					break
				end
			end
			t.expect(near.part:GetAttribute("Warm")).toBe(true)
			t.expect(far ~= nil).toBe(true)
			table.insert(made, far)
			t.expect(far.part:GetAttribute("Warm")).toBe(nil)
			local ratio = Ice.speedFor(p, near) / Ice.speedFor(p, far)
			t.expect(math.abs(ratio - 1.2) <= 1.2 * 0.02).toBe(true)
		end)
		for _, b in made do
			if Ice.get(b.id) == b then
				Ice.remove(b)
			end
		end
		if not ok then
			error(err, 0)
		end
	end)
end
