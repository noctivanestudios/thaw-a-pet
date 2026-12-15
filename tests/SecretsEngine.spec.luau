--!strict
-- SEC-01-AC2 engine tests (GAME_SPEC R28, spec rev 111 / 119): Systems/Secrets in the live server with
-- the anchors World.install moved to ServerStorage. Needs Play with a player: run with
-- ServerStorage.QA:Invoke("runTests", userId, "SecretsEngine") (t.skip otherwise). Every test marks
-- the profile as QA (the session rolls it back) and the player as a test fixture, and puts back what
-- it changed (achievements, style, titles, zones) and where the character stood.
--
-- * The anchors are in ServerStorage, none in the Workspace; no Workspace object is named after a
--   secret or carries a "sec." attribute.
-- * A prompt fired by script from 30 studs does not count; beside it (in range, clear sight) it finds
--   the secret once (AchievementDone once, the look granted once); again it does nothing.
-- * A server move onto a place anchor does not count inside the movement-flag window; standing still on
--   it afterwards does, once.
-- * A night prompt by day does not count (when the server is in day; skipped at night).
-- * Chain steps count in order only; SecretStep once per step; a repeat or a skip does nothing.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SecretLogic = require(Shared.Logic.SecretLogic) :: any
local SpeciesConditions = require(Shared.Logic.SpeciesConditions) :: any

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local KEPT = { "achievements", "style", "titles", "zones" }

return function(t: any)
	local function setup(): (Player, any)
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local S = {
			PlayerData = require(Server.Data.PlayerData) :: any,
			Achievements = require(Server.Systems.Achievements) :: any,
			Secrets = require(Server.Systems.Secrets) :: any,
			Movement = require(Server.Systems.Movement) :: any,
			Analytics = require(Server.Analytics) :: any,
		}
		if not S.PlayerData.get(p) or not (p :: Player).Character then
			t.skip("needs a loaded profile and a character")
		end
		return p :: Player, S
	end

	local function keep(p: Player, S: any): () -> ()
		S.Achievements.fixtureForQA(p, true)
		S.PlayerData.markQA(p)
		local prof = S.PlayerData.get(p)
		local saved: { [string]: any } = {}
		for _, k in KEPT do
			saved[k] = deepCopy(prof[k])
		end
		local character = p.Character :: Model
		local at = character:GetPivot()
		return function()
			local now = S.PlayerData.get(p)
			if now then
				for _, k in KEPT do
					now[k] = deepCopy(saved[k])
				end
			end
			if p.Character == character then
				character:PivotTo(at)
				S.Movement.reset(p)
			end
			S.Achievements.fixtureForQA(p, false)
			S.Analytics.setBackend(nil)
		end
	end

	-- AchievementDone and SecretStep events of this spec ("id:value").
	local function capture(S: any): { done: { string }, steps: { string } }
		local log = { done = {} :: { string }, steps = {} :: { string } }
		local f1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
		S.Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player: any, name: string, value: any, fields: any)
				local id = if fields then fields[f1] else "?"
				if name == "AchievementDone" then
					table.insert(log.done, `{id}:{value}`)
				elseif name == "SecretStep" then
					table.insert(log.steps, `{id}:{value}`)
				end
			end,
		})
		return log
	end

	local function count(list: { string }, want: string): number
		local n = 0
		for _, v in list do
			n += if v == want then 1 else 0
		end
		return n
	end

	-- A server move (counts as a movement flag), with the R21 track restarted there.
	local function moveTo(p: Player, S: any, pos: Vector3)
		(p.Character :: Model):PivotTo(CFrame.new(pos))
		S.Movement.reset(p)
	end

	local function run(p: Player, S: any, body: () -> ())
		local restore = keep(p, S)
		local ok, err = pcall(body :: any)
		restore()
		if not ok then
			error(err, 0)
		end
	end

	if not SecretLogic.ENABLED then
		t.test("Disabled location secrets have no live anchors or prompt bindings", function()
			local _p, S = setup()
			t.expect(ServerStorage:FindFirstChild("SecretAnchors") == nil).toBe(true)
			t.expect(Workspace:FindFirstChild("SecretAnchors", true) == nil).toBe(true)
			t.expect(S.Secrets.anchor("sec.topTerrace") == nil).toBe(true)
			t.expect(S.Secrets.promptFor("sec.wishingWell") == nil).toBe(true)
		end)
		return
	end

	t.test("SEC-01-AC2 engine: anchors in ServerStorage only; no secret marker in the Workspace", function()
		local _p, S = setup()
		local store: Instance? = ServerStorage:FindFirstChild("SecretAnchors")
		t.expect(store ~= nil).toBe(true)
		-- 17 hosted steps (owner 2026-12-09: the lava fall and the hollow log are removed, Secrets.UNHOSTED)
		t.expect(#(store :: Instance):GetChildren()).toBe(17)
		t.expect(S.Secrets.anchor("sec.topTerrace") ~= nil).toBe(true)
		t.expect(S.Secrets.anchor("sec.hollowLog") == nil).toBe(true)
		t.expect(Workspace:FindFirstChild("SecretAnchors", true) == nil).toBe(true)
		local world: Instance? = Workspace:FindFirstChild("World")
		t.expect(world ~= nil).toBe(true)
		for _, d in (world :: Instance):GetDescendants() do
			t.expect(`{d.Name}:{string.find(string.lower(d.Name), "secret") ~= nil}`).toBe(`{d.Name}:false`)
			for key, v in d:GetAttributes() do
				local bad = string.find(string.lower(key), "secret") ~= nil
					or (type(v) == "string" and string.sub(v, 1, 4) == "sec.")
				t.expect(`{d.Name}.{key}:{bad}`).toBe(`{d.Name}.{key}:false`)
			end
		end
	end)

	t.test("SEC-01-AC2 engine: a prompt from 30 studs by script is refused; in range it finds once", function()
		local p, S = setup()
		run(p, S, function()
			local log = capture(S)
			local prof = S.PlayerData.get(p)
			prof.achievements.done["sec.wishingWell"] = nil
			prof.style.beams.wishwater = nil
			local found: ProximityPrompt? = S.Secrets.promptFor("sec.wishingWell")
			t.expect(found ~= nil).toBe(true)
			local prompt = found :: ProximityPrompt
			local part = prompt.Parent :: BasePart
			local ground = part.Position.Y - 2.6
			local front = (part.CFrame * CFrame.new(0, 0, -30)).Position
			moveTo(p, S, Vector3.new(front.X, ground + 3.5, front.Z))
			local ok, why = S.Secrets.onPrompt(prompt, p)
			t.expect(`{ok}:{why}`).toBe("false:far")
			task.wait(1.05) -- the rate (2 tries a second) is not what refuses the next try
			local near = (part.CFrame * CFrame.new(0, 0, -6)).Position
			moveTo(p, S, Vector3.new(near.X, ground + 3.5, near.Z))
			ok, why = S.Secrets.onPrompt(prompt, p)
			t.expect(`{ok}:{why}`).toBe("true:nil")
			t.expect(prof.achievements.done["sec.wishingWell"]).toBe(1)
			t.expect(prof.style.beams.wishwater).toBe(true)
			task.wait(1.05)
			ok, why = S.Secrets.onPrompt(prompt, p)
			t.expect(`{ok}:{why}`).toBe("false:closed")
			t.expect(count(log.done, "sec.wishingWell:1")).toBe(1)
		end)
	end)

	t.test(
		"SEC-01-AC2 engine: a server move onto a place does not count in the flag window; standing on counts",
		function()
			local p, S = setup()
			run(p, S, function()
				local log = capture(S)
				local prof = S.PlayerData.get(p)
				-- (owner 2026-12-09: the sample was the removed hollow log; the Top Terrace cairn now)
				prof.zones.amber = true
				prof.achievements.done["sec.topTerrace"] = nil
				prof.style.beams.highNoon = nil
				local a = S.Secrets.anchor("sec.topTerrace")
				t.expect(a ~= nil).toBe(true)
				moveTo(p, S, a.at + Vector3.new(0, 3.2, 0))
				-- polls inside the flag window (FLAG_CLEAR s): nothing counts
				local t0 = os.clock()
				while os.clock() - t0 < SecretLogic.FLAG_CLEAR - 0.3 do
					S.Secrets.poll(p, os.clock())
					task.wait(0.25)
				end
				t.expect(prof.achievements.done["sec.topTerrace"]).toBe(nil)
				-- standing on it past the window and the dwell: found once (the server poll runs on its own)
				local deadline = os.clock() + SecretLogic.FLAG_CLEAR + SecretLogic.DWELL + 2
				while os.clock() < deadline and prof.achievements.done["sec.topTerrace"] == nil do
					task.wait(0.1)
				end
				t.expect(prof.achievements.done["sec.topTerrace"]).toBe(1)
				task.wait(1)
				t.expect(count(log.done, "sec.topTerrace:1")).toBe(1)
			end)
		end
	)

	t.test("SEC-01-AC2 engine: a night prompt by day is refused (skipped at night)", function()
		local p, S = setup()
		if SpeciesConditions.live().night then
			t.skip("the server is at night now (QA `time 12` to run this)")
		end
		run(p, S, function()
			local prof = S.PlayerData.get(p)
			prof.zones.grotto = true
			prof.achievements.done["sec.toad"] = nil
			local prompt = S.Secrets.promptFor("sec.toad") :: ProximityPrompt
			local part = prompt.Parent :: BasePart
			local ground = part.Position.Y - 3.1
			local front = (part.CFrame * CFrame.new(0, 0, -5)).Position
			moveTo(p, S, Vector3.new(front.X, ground + 3.5, front.Z))
			local ok, why = S.Secrets.onPrompt(prompt, p)
			t.expect(`{ok}:{why}`).toBe("false:condition")
			t.expect(prof.achievements.done["sec.toad"]).toBe(nil)
		end)
	end)

	t.test("SEC-01-AC2 engine: chain steps count in order only, SecretStep once per step", function()
		local p, S = setup()
		run(p, S, function()
			local log = capture(S)
			local prof = S.PlayerData.get(p)
			prof.achievements.done["sec.lanternPath"] = nil
			prof.achievements.steps["sec.lanternPath"] = nil
			local A = S.Achievements
			local got = {
				A.secretStep(p, "sec.lanternPath", 2), -- out of order
				A.secretStep(p, "sec.lanternPath", 1),
				A.secretStep(p, "sec.lanternPath", 1), -- a repeat
				A.secretStep(p, "sec.lanternPath", 3), -- a skip
				A.secretStep(p, "sec.lanternPath", 2),
			}
			local text = {}
			for _, v in got do
				table.insert(text, tostring(v))
			end
			t.expect(table.concat(text, ",")).toBe("false,true,false,false,true")
			t.expect(prof.achievements.steps["sec.lanternPath"]).toBe(2)
			t.expect(table.concat(log.steps, ",")).toBe("sec.lanternPath:1,sec.lanternPath:2")
			-- the lit look of the two done lanterns, the next zone's emblem on the last one
			local lit = S.Secrets.litFor(prof)
			local lanterns, nexts = 0, {}
			for _, e in lit do
				if e.kind == "lantern" then
					lanterns += 1
					table.insert(nexts, e.next or "-")
				end
			end
			t.expect(lanterns).toBe(2)
			t.expect(table.concat(nexts, ",")).toBe("coral,grotto")
		end)
	end)
end
