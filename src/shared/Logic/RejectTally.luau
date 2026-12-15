--!strict
-- Refusal tallies for the ThawRejected analytics event (ANA-01, GAME_SPEC §12; Systems/ThawRejects).
-- Pure: a player's refusals of the thaw remotes are counted per (remote, reason) between flushes, so the
-- event goes out once per pair and flush with the count as its value, never once per refused report
-- (a client tracing at 10 reports a second could be refused on every one).
--
-- Counted: locked PowerSet choices and thaw remotes (REMOTES). Exclude reasons that refuse no thaw
-- (SKIP: a block that is gone, a no-op the server asked for). At most MAX_PAIRS pairs per tally; further
-- pairs go to the "other" reason of their remote, so a tally stays small whatever arrives.

local RejectTally = {}

RejectTally.REMOTES = { TraceBegin = true, TraceUpdate = true, TraceEnd = true } :: { [string]: boolean }
RejectTally.SKIP = { stale = true, quiet = true } :: { [string]: boolean }
RejectTally.MAX_PAIRS = 16
RejectTally.MAX_REASON = 24 -- characters kept of a reason

export type Tally = { counts: { [string]: number }, pairs: number }
export type Row = { remote: string, reason: string, count: number }

function RejectTally.new(): Tally
	return { counts = {}, pairs = 0 }
end

-- Counts `count` refusals (default 1) of `remote` for `reason`. Returns whether they were counted.
function RejectTally.add(tally: Tally, remote: any, reason: any, count: any): boolean
	-- OVH-02-AC2. Only the locked-mode refusal pertains to thawing on PowerSet.
	if remote == "PowerSet" then
		if reason ~= "power" then
			return false
		end
	elseif type(remote) ~= "string" or not RejectTally.REMOTES[remote] then
		return false
	end
	if type(reason) ~= "string" or reason == "" or RejectTally.SKIP[reason] then
		return false
	end
	local n = if type(count) == "number"
			and count == count
			and count >= 1
			and count < math.huge
		then math.floor(count)
		else 1
	local key = `{remote}\0{string.sub(reason, 1, RejectTally.MAX_REASON)}`
	if tally.counts[key] == nil then
		if tally.pairs >= RejectTally.MAX_PAIRS then
			key = `{remote}\0other`
		end
		if tally.counts[key] == nil then
			tally.pairs += 1
			tally.counts[key] = 0
		end
	end
	tally.counts[key] += n
	return true
end

-- The counted rows (sorted by remote, then reason) and an empty tally.
function RejectTally.drain(tally: Tally): { Row }
	local rows: { Row } = {}
	for key, n in tally.counts do
		local at = string.find(key, "\0", 1, true) or 0
		table.insert(rows, { remote = string.sub(key, 1, at - 1), reason = string.sub(key, at + 1), count = n })
	end
	table.clear(tally.counts)
	tally.pairs = 0
	table.sort(rows, function(a, b)
		if a.remote ~= b.remote then
			return a.remote < b.remote
		end
		return a.reason < b.reason
	end)
	return rows
end

return RejectTally
