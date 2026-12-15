--!strict
-- EXP-01 Living Field: the session meter's pure part (Systems/ExpMeter samples every player once per
-- second in Studio; tests/Experiments.spec). A session keeps one tally per variant (A: flag off, B: on),
-- so a flip mid-session never mixes them. A sample's state, by priority: focus (Ice.inFocus), chase
-- (Catch.active), away (no character), still (below the still speed: the player stops to watch),
-- moving. Cracks give the gaps between blocks and blocks per minute; marks count named events
-- (cascades).

local ExpMeterLogic = {}

-- "focus" | "chase" | "away" | "still" | "moving" (strings: the literals widen across modules)
export type State = string
ExpMeterLogic.STATES = { "focus", "chase", "still", "moving", "away" } :: { State }

export type Tally = {
	seconds: { [string]: number },
	total: number,
	stops: number, -- entries into `still`
	cracks: number,
	gaps: { number }, -- seconds between the player's cracks, the first `maxGaps` (for the median)
	gapSum: number, -- every gap (for the mean)
	gapCount: number,
	marks: { [string]: number },
	kinds: number,
}

export type Session = {
	tallies: { [string]: Tally },
	prev: State?,
	lastCrack: number?,
}

export type Summary = {
	seconds: number,
	shares: { [string]: number },
	forced: number, -- share of time in focus or chase
	stops: number,
	cracks: number,
	perMinute: number,
	gapMedian: number?,
	gapMean: number?,
	marks: { [string]: number },
}

function ExpMeterLogic.new(): Session
	return { tallies = {}, prev = nil, lastCrack = nil }
end

function ExpMeterLogic.tallyOf(session: Session, variant: string): Tally
	local t = session.tallies[variant]
	if not t then
		t = {
			seconds = {},
			total = 0,
			stops = 0,
			cracks = 0,
			gaps = {},
			gapSum = 0,
			gapCount = 0,
			marks = {},
			kinds = 0,
		}
		session.tallies[variant] = t
	end
	return t
end

-- Horizontal studs per second from the last sample's position: nil without a character now, huge
-- without a last position (a spawn or the first sample is never "still").
function ExpMeterLogic.speed(prev: Vector3?, now: Vector3?, dt: number): number?
	if not now then
		return nil
	end
	if not prev or dt <= 0 then
		return math.huge
	end
	local dx, dz = now.X - prev.X, now.Z - prev.Z
	return math.sqrt(dx * dx + dz * dz) / dt
end

function ExpMeterLogic.classify(inFocus: boolean, inChase: boolean, speed: number?, stillSpeed: number): State
	if inFocus then
		return "focus"
	elseif inChase then
		return "chase"
	elseif speed == nil then
		return "away"
	elseif speed < stillSpeed then
		return "still"
	end
	return "moving"
end

function ExpMeterLogic.sample(session: Session, variant: string, state: State, dt: number)
	local t = ExpMeterLogic.tallyOf(session, variant)
	if dt > 0 then
		t.seconds[state] = (t.seconds[state] or 0) + dt
		t.total += dt
	end
	if state == "still" and session.prev ~= "still" then
		t.stops += 1
	end
	session.prev = state
end

function ExpMeterLogic.crack(session: Session, variant: string, now: number, maxGaps: number)
	local t = ExpMeterLogic.tallyOf(session, variant)
	t.cracks += 1
	local last = session.lastCrack
	if last then
		local gap = math.max(0, now - last)
		t.gapSum += gap
		t.gapCount += 1
		if #t.gaps < maxGaps then
			table.insert(t.gaps, gap)
		end
	end
	session.lastCrack = now
end

-- Counts a named event; at most `maxKinds` distinct names per tally (later names are dropped).
function ExpMeterLogic.mark(t: Tally, kind: string, maxKinds: number)
	local n = t.marks[kind]
	if n then
		t.marks[kind] = n + 1
	elseif t.kinds < maxKinds then
		t.marks[kind] = 1
		t.kinds += 1
	end
end

function ExpMeterLogic.median(list: { number }): number?
	local n = #list
	if n == 0 then
		return nil
	end
	local sorted = table.clone(list)
	table.sort(sorted)
	if n % 2 == 1 then
		return sorted[(n + 1) // 2]
	end
	return (sorted[n // 2] + sorted[n // 2 + 1]) / 2
end

function ExpMeterLogic.summary(t: Tally): Summary
	local shares = {}
	for _, state in ExpMeterLogic.STATES do
		shares[state] = if t.total > 0 then (t.seconds[state] or 0) / t.total else 0
	end
	return {
		seconds = t.total,
		shares = shares,
		forced = shares.focus + shares.chase,
		stops = t.stops,
		cracks = t.cracks,
		perMinute = if t.total > 0 then t.cracks / (t.total / 60) else 0,
		gapMedian = ExpMeterLogic.median(t.gaps),
		gapMean = if t.gapCount > 0 then t.gapSum / t.gapCount else nil,
		marks = table.clone(t.marks),
	}
end

local function pct(x: number): string
	return string.format("%d%%", math.floor(x * 100 + 0.5))
end

local function secs(x: number?): string
	return if x then string.format("%.1fs", x) else "-"
end

-- One summary line: `[ExpMeter] <A|B> <name> (<userId>) ...`.
function ExpMeterLogic.format(name: string, userId: number, variant: string, s: Summary): string
	local states = {}
	for _, state in ExpMeterLogic.STATES do
		table.insert(states, `{state} {pct(s.shares[state])}`)
	end
	local kinds = {}
	for kind in s.marks do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	local marks = {}
	for _, kind in kinds do
		table.insert(marks, `{kind} {s.marks[kind]}`)
	end
	return string.format(
		"[ExpMeter] %s %s (%d) %.1f min | %s | forced %s | stops %d | blocks %d (%.2f/min) gap median %s mean %s | marks %s",
		variant,
		name,
		userId,
		s.seconds / 60,
		table.concat(states, " "),
		pct(s.forced),
		s.stops,
		s.cracks,
		s.perMinute,
		secs(s.gapMedian),
		secs(s.gapMean),
		if #marks > 0 then table.concat(marks, ", ") else "-"
	)
end

return ExpMeterLogic
