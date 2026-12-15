--!strict
-- CORE-05-AC2: QA refuses a non-Studio call and any player not on the allowlist, before a command
-- runs (no state change).

local QaTarget = require(script.Parent.QaTarget) :: any
local ServerScriptService = game:GetService("ServerScriptService")

local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local QA = require(Systems:WaitForChild("QA")) :: any

return function(t: any)
	t.test("the gate: Studio plus the UserId allowlist", function()
		t.expect(QA.allowed(false, nil)).toBe(false)
		t.expect(QA.allowed(false, 12094198501)).toBe(false)
		t.expect(QA.allowed(true, nil)).toBe(true)
		t.expect(QA.allowed(true, -1)).toBe(true) -- Studio test-server player
		t.expect(QA.allowed(true, 12094198501)).toBe(true)
		t.expect(QA.allowed(true, 1)).toBe(false)
		t.expect(QA.allowed(true, 0 / 0)).toBe(false)
	end)

	t.test("a non-Studio call is refused before any command runs", function()
		local ran = false
		QA.register("probeSpec", "test probe", function()
			ran = true
			return true
		end)
		t.expect(QA.call(false, "probeSpec")).toBe("refused")
		t.expect(ran).toBe(false)
		t.expect(QA.call(true, "probeSpec")).toBe(true)
		t.expect(ran).toBe(true)
	end)

	t.test("a player off the allowlist cannot be changed", function()
		local p = QaTarget.player()
		if not p then
			return -- needs a playtest with a player
		end
		local was = QA.ALLOWLIST[p.UserId]
		QA.ALLOWLIST[p.UserId] = nil
		local ok, result = pcall(QA.call, true, "setCoins", p.UserId, 777)
		QA.ALLOWLIST[p.UserId] = was
		t.expect(ok).toBe(true)
		t.expect(result).toBe(false)
	end)

	-- Spec rev 160b (Studio batch 2026-12-09 F-c): `catchNear` refused a shelved species with false where
	-- `grantPet` and `spawnNear` return nil; every QA species command now refuses it with nil (catchNear
	-- adds the reason: "shelved", or "args" for an unknown id)
	t.test("rev 160b engine: the QA species commands refuse a shelved species with nil", function()
		local p = QaTarget.player()
		if not p or not game:GetService("RunService"):IsRunning() then
			t.skip("needs Play with a player")
		end
		local uid = (p :: Player).UserId
		local okC, whyC = QA.call(true, "catchNear", uid, "mimic_crate")
		t.expect(okC).toBe(nil)
		t.expect(whyC).toBe("shelved")
		local okU, whyU = QA.call(true, "catchNear", uid, "no_such_species")
		t.expect(okU).toBe(nil)
		t.expect(whyU).toBe("args")
		t.expect(QA.call(true, "grantPet", uid, "mimic_crate")).toBe(nil)
		t.expect(QA.call(true, "spawnNear", uid, "mimic_crate")).toBe(nil)
	end)

	-- Codex audit 2026-12-05c #3: runTests resolves its target before any spec runs, and one run at a time
	t.test("audit 05c #3 engine: runTests refuses an unknown or unlisted target and a second run", function()
		local p = QaTarget.player()
		if not p or not game:GetService("RunService"):IsStudio() then
			t.skip("needs Play with a player")
		end
		local function err(...: any): string?
			local r = QA.call(true, "runTests", ...)
			return if type(r) == "table" then r.error else nil
		end
		-- a userId not in the server, a forged one, none while players are in, a player off the allowlist
		local invalid = "each tester must be distinct, in the server and on the QA allowlist"
		t.expect(err(987654321, "NoSuchSpec")).toBe(invalid)
		t.expect(err("1", "NoSuchSpec")).toBe(invalid)
		t.expect(err(nil, "NoSuchSpec")).toBe("pass the target userId: the engine specs change that player's profile")
		-- Repeating the target as a partner must be refused before the nested-run check.
		t.expect(err((p :: Player).UserId, "NoSuchSpec", (p :: Player).UserId)).toBe(invalid)
		local was = QA.ALLOWLIST[(p :: Player).UserId]
		if (p :: Player).UserId > 0 then
			QA.ALLOWLIST[(p :: Player).UserId] = nil
			local off = err((p :: Player).UserId, "NoSuchSpec")
			QA.ALLOWLIST[(p :: Player).UserId] = was
			t.expect(off).toBe(invalid)
		end
		-- inside runTests (the run's folder carries the target): a second run is refused, not nested
		if script.Parent and script.Parent:GetAttribute(QaTarget.ATTRIBUTE) ~= nil then
			t.expect(err((p :: Player).UserId, "NoSuchSpec")).toBe("another runTests is still running")
		end
	end)
end
