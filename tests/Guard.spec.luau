--!strict
-- CORE-03: remote argument validation rejects every bad value with a reason; the token bucket
-- (15/s, burst 20) refuses call 21 within a second and refills after 1 s.

local QaTarget = require(script.Parent.QaTarget) :: any
local ServerScriptService = game:GetService("ServerScriptService")

local NetFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Net")
local Validate = require(NetFolder:WaitForChild("Validate")) :: any
local RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any

local BAD_NUMBERS: { { any } } = {
	{ 0 / 0, "nan" },
	{ math.huge, "inf" },
	{ -math.huge, "inf" },
	{ -1, "range" },
	{ 1.5, "integer" },
	{ 1e9, "range" },
	{ "5", "type" },
	{ true, "type" },
	{ {}, "type" },
}

return function(t: any)
	t.test("invalid integers are rejected with a reason", function()
		local spec = { kind = "int", min = 0, max = 1000 }
		for _, case in BAD_NUMBERS do
			local ok, reason = Validate.check(case[1], spec)
			t.expect(ok).toBe(false)
			t.expect(reason).toBe(case[2])
		end
		t.expect((Validate.check(0, spec))).toBe(true)
		t.expect((Validate.check(1000, spec))).toBe(true)
		t.expect((Validate.check(42, spec))).toBe(true)
	end)

	t.test("numbers, strings, enums, booleans and user ids", function()
		local num = { kind = "number", min = 0, max = 1 }
		t.expect((Validate.check(0.5, num))).toBe(true)
		t.expect(select(2, Validate.check(0 / 0, num))).toBe("nan")
		t.expect(select(2, Validate.check(1.01, num))).toBe("range")

		local str = { kind = "string", maxLength = 32 }
		t.expect((Validate.check("ok", str))).toBe(true)
		t.expect(select(2, Validate.check(string.rep("x", 2000), str))).toBe("length")
		t.expect(select(2, Validate.check("", str))).toBe("length")
		t.expect(select(2, Validate.check(12, str))).toBe("type")

		local enum = { kind = "enum", options = { lock = true, follow = true } }
		t.expect((Validate.check("lock", enum))).toBe(true)
		t.expect(select(2, Validate.check("explode", enum))).toBe("option")
		t.expect(select(2, Validate.check({}, enum))).toBe("type")

		t.expect((Validate.check(false, { kind = "bool" }))).toBe(true)
		t.expect(select(2, Validate.check("true", { kind = "bool" }))).toBe("type")

		local uid = { kind = "userId" }
		t.expect((Validate.check(12345, uid))).toBe(true)
		t.expect((Validate.check(-1, uid))).toBe(true) -- Studio test players
		t.expect(select(2, Validate.check(0, uid))).toBe("range")
		t.expect(select(2, Validate.check(2 ^ 53, uid))).toBe("range")
		t.expect(select(2, Validate.check(1.5, uid))).toBe("integer")
	end)

	t.test("argument lists: missing, extra and optional arguments", function()
		local specs: { any } =
			{ { kind = "enum", options = { place = true } }, { kind = "int", min = 1, max = 14, optional = true } }
		t.expect((Validate.args(specs, "place", 3))).toBe(true)
		t.expect((Validate.args(specs, "place"))).toBe(true)
		t.expect(select(2, Validate.args(specs, "place", 3, "extra"))).toBe("arg3:extra")
		t.expect(select(2, Validate.args(specs, nil, 3))).toBe("arg1:type")
		t.expect(select(2, Validate.args(specs, "place", 99))).toBe("arg2:range")
	end)

	t.test("token bucket: call 21 within 1 s is refused, refills after 1 s", function()
		local now = 1000
		RateLimit.setClock(function()
			return now
		end)
		local fake = newproxy(false) :: any
		local allowed = 0
		for _ = 1, 20 do
			if RateLimit.allow(fake, "Test", 15, 20) then
				allowed += 1
			end
		end
		t.expect(allowed).toBe(20)
		now += 0.05 -- still inside the same second: 0.75 tokens back, not enough
		t.expect(RateLimit.allow(fake, "Test", 15, 20)).toBe(false)
		now += 1 -- one second later the bucket has refilled 15 tokens
		local after = 0
		for _ = 1, 15 do
			if RateLimit.allow(fake, "Test", 15, 20) then
				after += 1
			end
		end
		t.expect(after).toBe(15)
		RateLimit.clear(fake)
		RateLimit.setClock(os.clock)
	end)

	-- Codex audit A9: every over-limit call of a reliable remote ran every rejection hook (one
	-- task.spawn per hook per call). Drops are aggregated per player and remote: the first of a window
	-- is reported at once, the rest of it once, together; nothing is lost.
	t.test("audit A9 rate drops: the first of a window reported at once, the rest once, none lost", function()
		t.expect(type(RateLimit.drop)).toBe("function")
		local now = 2000
		RateLimit.setClock(function()
			return now
		end)
		local fake = newproxy(false) :: any
		local ok, err = pcall(function()
			local reports, reported, opened = 0, 0, 0
			for _ = 1, 1000 do
				local n, open = RateLimit.drop(fake, "Spam")
				if n then
					reports += 1
					reported += n
				end
				opened += if open then 1 else 0
			end
			t.expect(`{reports}|{reported}|{opened}`).toBe("1|1|1")
			-- another remote has its own window
			t.expect(`{RateLimit.drop(fake, "Other")}`).toBe("1")
			-- the window's flush takes the other 999 once
			t.expect(RateLimit.takeDrops(fake, "Spam")).toBe(999)
			t.expect(RateLimit.takeDrops(fake, "Spam")).toBe(0)
			-- counted but never flushed: carried into the next window's first report
			for _ = 1, 5 do
				RateLimit.drop(fake, "Spam")
			end
			now += RateLimit.DROP_WINDOW
			local n, open = RateLimit.drop(fake, "Spam")
			t.expect(`{n}|{open}`).toBe("6|true")
			-- takeAllDrops (Guard.flushDrops) empties every key
			RateLimit.drop(fake, "Spam")
			RateLimit.drop(fake, "Other") -- a new window for Other (reported at once) ...
			RateLimit.drop(fake, "Other") -- ... and one counted in it
			local all = RateLimit.takeAllDrops(fake)
			t.expect(`{all.Spam}|{all.Other}`).toBe("1|1")
			t.expect(next(RateLimit.takeAllDrops(fake))).toBe(nil)
			-- clear forgets the windows: the next drop is reported at once
			RateLimit.drop(fake, "Spam")
			RateLimit.clear(fake)
			t.expect(`{RateLimit.drop(fake, "Spam")}`).toBe("1")
		end)
		RateLimit.clear(fake)
		RateLimit.setClock(os.clock)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("audit A9 engine: 500 over-limit calls run the rejection hooks twice, with every drop counted", function()
		local RunService = game:GetService("RunService")
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Guard = require(NetFolder:WaitForChild("Guard")) :: any
		local Titles = require(ServerScriptService.Server.Systems.Titles) :: any
		local calls, dropped = 0, 0
		local off = Guard.onReject(function(player: Player, remote: string, reason: string, count: number?)
			if player == p and remote == Titles.REMOTE and reason == "rate" then
				calls += 1
				dropped += count or 1
			end
		end)
		local now = os.clock()
		RateLimit.clear(p)
		RateLimit.setClock(function()
			return now
		end)
		local ok, err = pcall(function()
			for _ = 1, 500 + Titles.BURST do
				Guard.dispatch(Titles.REMOTE, p, "no such title")
			end
			t.expect(`first {calls}|{dropped}`).toBe("first 1|1") -- reported at once
			Guard.flushDrops(p)
			t.expect(`flushed {calls}|{dropped}`).toBe("flushed 2|500")
		end)
		RateLimit.setClock(os.clock)
		RateLimit.clear(p)
		if type(off) == "function" then
			off()
		end
		if not ok then
			error(err, 0)
		end
	end)
end
