--!strict
-- Codex audit 2026-12-05c #3 (P2): QA `runTests(userId, ...)` ignored its userId, and the engine specs
-- took the first player in the server (`Players:GetPlayers()[1]`). In a multi-client Studio session
-- that can be another tester, even one off the QA allowlist, whose profile the specs then change.
-- runTests now resolves the target (in the server, on the allowlist), runs one at a time and puts the
-- UserId on the folder it runs; the specs take their player from tests/QaTarget.

local QaTarget = require(script.Parent.QaTarget) :: any

return function(t: any)
	t.test("audit 05c #3: the specs act on the requested allowlisted player, never the first one by default", function()
		local stranger = { UserId = 1, Name = "Stranger" } -- not on the allowlist
		local tester = { UserId = 12094198501, Name = "Tester" }
		local local1 = { UserId = -1, Name = "Player1" } -- a Studio test-server player
		local allow = { [12094198501] = true } :: { [number]: boolean }
		local function allowed(id: number): boolean
			return id < 0 or allow[id] == true
		end
		local both = { stranger, tester }
		local all = { stranger, local1, tester }
		local pair = QaTarget.resolve(all, { tester.UserId, local1.UserId }, allowed)
		t.expect(#pair).toBe(2)
		t.expect(pair[1]).toBe(tester)
		t.expect(pair[2]).toBe(local1)
		t.expect(#QaTarget.resolve(all, { tester.UserId }, allowed)).toBe(1)
		t.expect(#QaTarget.resolve(all, { tester.UserId, tester.UserId }, allowed)).toBe(0)
		t.expect(#QaTarget.resolve(all, { tester.UserId, stranger.UserId }, allowed)).toBe(0)
		t.expect(#QaTarget.resolve(both, { tester.UserId, local1.UserId }, allowed)).toBe(0)
		-- the requested tester, though not first
		t.expect(QaTarget.pick(both, tester.UserId, allowed)).toBe(tester)
		-- the first player is never taken in its place: requested but off the allowlist, or not requested
		t.expect(QaTarget.pick(both, stranger.UserId, allowed)).toBe(nil)
		t.expect(QaTarget.pick(both, nil, allowed)).toBe(nil)
		-- a requested player who is not in the server
		t.expect(QaTarget.pick({ stranger }, tester.UserId, allowed)).toBe(nil)
		-- no target (TestRunner run directly): only an unambiguous, allowlisted sole player
		t.expect(QaTarget.pick({ tester }, nil, allowed)).toBe(tester)
		t.expect(QaTarget.pick({ local1 }, nil, allowed)).toBe(local1)
		t.expect(QaTarget.pick({ stranger }, nil, allowed)).toBe(nil)
		t.expect(QaTarget.pick({ local1, tester }, nil, allowed)).toBe(nil)
		t.expect(QaTarget.pick({}, nil, allowed)).toBe(nil)
		-- the live target (QA fixes 2026-12-05: this line expected nil, which holds only offline): with no
		-- players nothing to act on; in Play it is one of this server's players or nil, never a stand-in
		local present = game:GetService("Players"):GetPlayers()
		local live = QaTarget.player()
		if #present == 0 then
			t.expect(live).toBe(nil)
		else
			t.expect(live == nil or table.find(present, live) ~= nil).toBe(true)
		end
	end)
end
