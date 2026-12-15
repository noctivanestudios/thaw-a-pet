--!strict
-- Per-player token buckets keyed by remote name. `allow` consumes one token; buckets refill
-- continuously at `ratePerSecond` up to `burst`. Call `clear(player)` on PlayerRemoving.

local RateLimit = {}

type Bucket = { tokens: number, last: number }

local buckets: { [Player]: { [string]: Bucket } } = {}
local clock: () -> number = os.clock

function RateLimit.setClock(fn: () -> number)
	clock = fn
end

function RateLimit.allow(player: Player, key: string, ratePerSecond: number, burst: number): boolean
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local now = clock()
	local bucket = perPlayer[key]
	if not bucket then
		bucket = { tokens = burst, last = now }
		perPlayer[key] = bucket
	end
	local elapsed = math.max(0, now - bucket.last)
	bucket.tokens = math.min(burst, bucket.tokens + elapsed * ratePerSecond)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

-- Drops over the limit (Codex audit A9): a flood of over-limit calls must not run every rejection
-- hook once per call. Per player and key, the first drop of a window is reported at once (with the
-- drops left over from the window before); later drops in the window are only counted, and the
-- caller reports them together once (`takeDrops`, DROP_WINDOW s after the window opened).
RateLimit.DROP_WINDOW = 1

type Drops = { at: number, pending: number }
local drops: { [Player]: { [string]: Drops } } = {}

-- Counts one drop. Returns how many drops to report now (nil: counted for later) and whether this
-- drop opened a window (the caller then reports the rest once, DROP_WINDOW s later).
function RateLimit.drop(player: Player, key: string): (number?, boolean)
	local perPlayer = drops[player]
	if not perPlayer then
		perPlayer = {}
		drops[player] = perPlayer
	end
	local now = clock()
	local d = perPlayer[key]
	if d == nil or now - d.at >= RateLimit.DROP_WINDOW or now < d.at then
		local carried = if d then d.pending else 0
		perPlayer[key] = { at = now, pending = 0 }
		return 1 + carried, true
	end
	d.pending += 1
	return nil, false
end

-- The drops counted but not reported yet for one key (cleared), or for every key of the player.
function RateLimit.takeDrops(player: Player, key: string): number
	local d = drops[player] and drops[player][key]
	if not d then
		return 0
	end
	local n = d.pending
	d.pending = 0
	return n
end

function RateLimit.takeAllDrops(player: Player): { [string]: number }
	local out: { [string]: number } = {}
	local perPlayer: { [string]: Drops } = drops[player] or {}
	for key, d in perPlayer do
		if d.pending > 0 then
			out[key] = d.pending
			d.pending = 0
		end
	end
	return out
end

function RateLimit.clear(player: Player)
	buckets[player] = nil
	drops[player] = nil
end

return RateLimit
