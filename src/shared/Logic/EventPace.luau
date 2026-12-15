--!strict
-- A fixed clock plus bounded re-scaling for shared ice. Only server-replayed melt earns weight.
-- Work is cumulative across layers. Taking a fresh baseline every window prevents the same work
-- from counting twice, and avoids extra network traffic while the effective group is stable.
local EventPace = {}

EventPace.WINDOW = 4
EventPace.MIN_FRACTION = 0.4
EventPace.WAIT_WINDOWS = 2

export type State = {
	since: number?,
	baseline: { [any]: number },
	credit: { [any]: number },
	workers: number,
	layer: number,
	afterBurst: boolean,
}

function EventPace.new(): State
	return { since = nil, baseline = {}, credit = {}, workers = 1, layer = 1, afterBurst = false }
end

function EventPace.start(s: State, now: number, limit: number): number?
	if s.since ~= nil then
		return nil
	end
	s.since = now
	return now + limit
end

-- An uninterrupted beam would erase elapsed/workSeconds of the block at the current strength.
-- Count each hand that did substantial work once. Two ordinary hands at 80% each
-- are two workers. Waiting for the last line or the next layer can briefly maintain
-- an existing group, but can never add to it or grant credit to a new arrival.
function EventPace.sample(
	s: State,
	now: number,
	total: number,
	workSeconds: number,
	work: { [any]: { length: number, lines: number } },
	active: (any) -> boolean,
	open: number?,
	layer: number?
): number?
	local since = s.since
	if not since or now - since < EventPace.WINDOW then
		return nil
	end
	local elapsed = now - since
	s.since = now
	local advanced = layer ~= nil and layer ~= s.layer
	local limited = (open ~= nil and open < s.workers) or advanced or s.afterBurst
	s.layer = layer or s.layer
	s.afterBurst = advanced
	local workers, waiting = 0, 0
	local credit: { [any]: number } = {}
	for who, own in work do
		local delta = own.length - (s.baseline[who] or 0)
		s.baseline[who] = own.length
		if total > 0 and active(who) then
			local fraction = delta / total * workSeconds / elapsed
			if fraction >= EventPace.MIN_FRACTION then
				workers += 1
				credit[who] = EventPace.WAIT_WINDOWS
			elseif limited and elapsed < 2 * EventPace.WINDOW and (s.credit[who] or 0) > 0 then
				waiting += 1
				credit[who] = s.credit[who] - 1
			end
		end
	end
	s.credit = credit
	s.workers = math.max(1, workers, math.min(s.workers, workers + waiting))
	return s.workers
end

return EventPace
