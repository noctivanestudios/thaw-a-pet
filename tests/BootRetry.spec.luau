--!strict
-- Codex audit 2026-12-04 P3: the client bootstrap gave up for good after 5 failed GetProfile invokes.
-- Logic/BootRetry: a bounded backoff that never stops, one quiet chip, a sparse log.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BootRetry = require(ReplicatedStorage.Shared.Logic.BootRetry)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)

return function(t: any)
	t.test("audit P3 bootstrap retry: bounded backoff that keeps going, one chip, sparse log", function()
		-- without jitter (u = 0.5): 1, 2, 4, 8, then 15 s for as long as it takes
		local seq = {}
		for f = 1, 6 do
			table.insert(seq, tostring(BootRetry.delay(f, 0.5)))
		end
		t.expect(table.concat(seq, ",")).toBe("1,2,4,8,15,15")
		t.expect(BootRetry.delay(1000, 0.5)).toBe(BootRetry.MAX_DELAY)
		t.expect(BootRetry.delay(1e9, 0.5)).toBe(BootRetry.MAX_DELAY)
		-- jitter stays within +-20 %, never under the server's 1 call per second
		for f = 1, 40 do
			for _, u in { 0, 0.25, 0.999 } do
				local d = BootRetry.delay(f, u)
				local base = BootRetry.delay(f, 0.5)
				t.expect(d >= BootRetry.BASE and d >= base * 0.8 - 1e-9 and d <= base * 1.2 + 1e-9).toBe(true)
			end
		end
		-- a bad jitter input or count falls back to the plain backoff
		t.expect(BootRetry.delay(3, 0 / 0)).toBe(4)
		t.expect(BootRetry.delay(0, nil)).toBe(1)
		t.expect(BootRetry.delay(-5, nil)).toBe(1)
		-- the chip: not for a single hiccup, then on until the profile arrives
		t.expect(BootRetry.showChip(1)).toBe(false)
		t.expect(BootRetry.showChip(2)).toBe(true)
		t.expect(BootRetry.showChip(500)).toBe(true)
		-- one short line (minimal player text)
		t.expect(#UiText.reconnecting <= 16).toBe(true)
		-- the log: the first failure, then every 10th (an hour of retries is about 240 tries: 25 lines)
		local lines = 0
		for f = 1, 240 do
			if BootRetry.log(f) then
				lines += 1
			end
		end
		t.expect(lines).toBe(25)
	end)
end
