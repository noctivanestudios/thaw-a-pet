--!strict
-- Client bootstrap retry (Codex audit 2026-12-04 P3). Pure; src/client/init.client.luau applies it.
-- The client used to stop for good after 5 failed GetProfile invokes, before any controller started.
-- Now it keeps asking with a bounded backoff (1, 2, 4, 8, then every 15 s, each +-20 % so a server
-- hiccup does not bring every client back on the same tick), shows one small "Reconnecting" chip
-- after SHOW_AFTER failures (no toasts, nothing blocks input) and warns in the log only now and then.
-- The server's GetProfile allows 1 call per second (burst 3) and one in flight, which this respects.

local BootRetry = {}

BootRetry.BASE = 1 -- s after the first failure
BootRetry.MAX_DELAY = 15 -- s: the backoff stops growing here; the client keeps asking
BootRetry.JITTER = 0.2 -- each wait is the backoff times 1 +- this
BootRetry.SHOW_AFTER = 2 -- failed attempts before the chip shows (a single hiccup shows nothing)
BootRetry.LOG_EVERY = 10 -- after the first failure, a log line every this many failures

-- Seconds to wait after `failures` failed attempts (1 or more); `u` in [0, 1) spreads it (0.5: none).
function BootRetry.delay(failures: number, u: number?): number
	local n = math.max(1, math.floor(failures))
	local base = math.min(BootRetry.MAX_DELAY, BootRetry.BASE * 2 ^ math.min(n - 1, 10))
	local r = if type(u) == "number" and u == u then math.clamp(u, 0, 1) else 0.5
	return math.max(BootRetry.BASE, base * (1 + BootRetry.JITTER * (2 * r - 1)))
end

-- Whether the "Reconnecting" chip shows after `failures` failed attempts.
function BootRetry.showChip(failures: number): boolean
	return failures >= BootRetry.SHOW_AFTER
end

-- Whether to warn in the log after `failures` failed attempts (the first, then every LOG_EVERY).
function BootRetry.log(failures: number): boolean
	return failures == 1 or failures % BootRetry.LOG_EVERY == 0
end

return BootRetry
