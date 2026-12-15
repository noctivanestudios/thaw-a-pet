--!strict
-- SAFE-03 replay (spec rev 166, §4 Security Detection; AC2): a whole play session replayed through
-- Systems/Suspicion's source functions (fromSample, fromReturn, fromCorrection, fromRateWindow, fromRefusal,
-- fromReach), with the engine replaced by models. Pure: no Instances, no services; tests/Suspicion.spec
-- drives it (honest profiles must stay under watch; the cheating variants are its positive controls).
--
-- Models (each mirrors the server code it stands for; the line it copies is named):
-- * Connection: tests/LagModel links (LagModel.PROFILES). The client sends its character position 30 times a
--   second (physics: newest sent wins at the server) and its TraceUpdate reports 10 times a second
--   (reliable and ordered: a late report holds back the ones after it). Optional stalls hold both directions.
-- * Movement (Systems/Movement + Logic/MoveLogic): a sample every Movement.SAMPLE s and a check on every
--   report the server takes; 3 failed checks in 5 s return the character (R21) with an empty budget.
--   Respawns restart the track (Movement.reset) and the spawn grace.
-- * Thaw (Systems/Ice onUpdate): the token bucket of TraceUpdate (Config/Trace REPORT_RATE, REPORT_BURST)
--   with Net/RateLimit's 1 s drop windows, the bank (real time since the last taken report, at most
--   Trace.BANK_MAX) and TraceLogic.replay's scaling: a report over the bank is `scaled` with its excess.
--   A refused report (`face`, stale) makes the next reports in flight `drift` until the re-sync arrives.
-- * Catch (Systems/Catch ringTick): the owner chases a runner; hops keep the feet within a jump of the
--   ground; an optional ledge drop is a fall.
-- * Server: frames of 1/60 s; a hitch is one long frame (Suspicion.noteFrame) during which nothing runs.
-- * Refusals: stale, error and paused refusals of random remotes, and an optional old client's `args`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoveLogic = require(ReplicatedStorage.Shared.Logic.MoveLogic)
local Trace = require(ReplicatedStorage.Shared.Config.Trace)
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic)
local LagModel = require(script.Parent.LagModel)

local Replay = {}

-- Literals of the systems the models copy (never read from Config/Security).
Replay.SAMPLE = 0.2 -- Systems/Movement.SAMPLE
Replay.FAILS = 3 -- Systems/Movement.FAILS
Replay.WINDOW = 5 -- Systems/Movement.WINDOW
Replay.DROP_WINDOW = 1 -- Net/RateLimit.DROP_WINDOW

export type Case = {
	profile: LagModel.Link | { down: LagModel.Link, up: LagModel.Link },
	seconds: number,
	seed: number?,
	walk: number?, -- walk speed (studs/s), default 16
	speedX: number?, -- the character's true speed / walk (cheat control: 2)
	beamX: number?, -- beam seconds per real second in the reports (cheat control: 2)
	floodAt: { number }?, -- times a client sends 80 TraceUpdates at once (cheat control)
	stallEvery: number?, -- s between stalls of both directions
	stall: number?, -- s each stall lasts
	hitchEvery: number?, -- s between server hitches
	hitch: number?, -- s a hitch lasts
	respawnEvery: number?, -- s between respawns
	jumps: { { t: number, studs: number } }?, -- server-side jumps of the character at these times (teleports)
	ledgeAt: { number }?, -- times the owner drops off a ledge next to the runner (falls)
	flyFor: number?, -- the owner hovers in net range with no ground below for this long at `flyAt`
	flyAt: number?,
	staleEvery: number?, -- s between stale refusals (default 10)
	errorEvery: number?, -- s between error refusals (default 300)
	argsEvery: number?, -- s between an old client's `args` refusals (nil: none)
	pingOver: { { from: number, to: number, ping: number } }?, -- readings forced over the limit
	refuseEvery: number?, -- s between refused reports (stale `face`) that cause drift (default 30)
}

export type Hooks = {
	setTime: (t: number) -> (), -- the env clock (Suspicion.env.now / clock) now reads t
	setPing: (ping: number) -> (),
	placed: (t: number) -> (), -- a spawn or server move at t (Movement.sincePlaced)
	frame: (dt: number) -> (), -- Suspicion.noteFrame
	sample: (move: number, walk: number, dt: number) -> (),
	returned: (why: string) -> (),
	correction: (reason: string, excess: number) -> (),
	rateWindow: (remote: string) -> (),
	refusal: (remote: string, reason: string, count: number, class: string) -> (),
	reach: (beyond: boolean, dt: number) -> (),
}

export type Stats = {
	returns: number,
	scaled: number,
	drifts: number,
	windows: number,
	maxMoveRatio: number, -- the largest sample move / (cap + refill): 1 = the most an honest sample moves
	maxExcess: number,
	maxPing: number,
	samples: number,
	reports: number,
}

local function jitter(link: LagModel.Link, rng: Random): number
	local u = rng:NextNumber()
	if link.shape == "skewed" then
		u *= rng:NextNumber()
	end
	return link.min + link.jitter * u
end

local function linksOf(profile: any): (LagModel.Link, LagModel.Link)
	if profile.down and profile.up then
		return profile.down, profile.up
	end
	return profile, profile
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Replay.run(case: Case, h: Hooks): Stats
	local rng = Random.new(case.seed or 1)
	local down, up = linksOf(case.profile)
	local W = case.walk or 16
	local speed = W * (case.speedX or 1)
	local beamX = case.beamX or 1
	local F = 1 / 60
	local stats: Stats = {
		returns = 0,
		scaled = 0,
		drifts = 0,
		windows = 0,
		maxMoveRatio = 0,
		maxExcess = 0,
		maxPing = 0,
		samples = 0,
		reports = 0,
	}
	local function stalled(t: number): (boolean, number)
		local every, len = case.stallEvery, case.stall
		if not every or not len then
			return false, t
		end
		local phase = t % every
		if t >= every and phase < len then
			return true, t - phase + len
		end
		return false, t
	end
	-- arrival at the server of something sent at `t` (a stall holds it until the stall ends)
	local function arrive(t: number, link: LagModel.Link): number
		local _, after = stalled(t)
		return after + jitter(link, rng)
	end

	-- client: the character's true position
	local pos = Vector3.zero
	local dir = Vector3.new(1, 0, 0)
	local walking = true
	local nextTurn = 0
	-- position updates in flight: { sent, arrive, pos }; the server's view is the newest sent that arrived
	local ups: { { sent: number, arrive: number, pos: Vector3 } } = {}
	local view = pos
	local viewSent = -math.huge
	-- reports in flight (ordered): { sent, arrive, beam }
	local reports: { { sent: number, arrive: number, beam: number } } = {}
	local lastReportArrive = 0
	-- movement track (Systems/Movement)
	local tr = { pos = pos, t = 0, left = MoveLogic.cap(W), valid = pos, fails = {} :: { number } }
	local nextSample = Replay.SAMPLE
	-- thaw (Systems/Ice)
	local tokens, tokenAt = Trace.REPORT_BURST, 0
	local dropWindowAt = -math.huge
	local bank, reportAt = 0, 0
	local driftLeft = 0
	local nextRefuse = case.refuseEvery or 30
	-- refusals
	local nextStale = case.staleEvery or 10
	local nextError = case.errorEvery or 300
	local nextArgs = case.argsEvery
	local STALE = { "TraceBegin face", "PetFollow cooldown", "TradeRespond invite gone", "ShopAction vip claimed" }
	-- server
	local hitchUntil = -math.huge
	local nextHitch = case.hitchEvery
	local nextRespawn = case.respawnEvery
	local jumps = table.clone(case.jumps or {})
	local floods = table.clone(case.floodAt or {})
	-- catch: the runner keeps 0.79 x a 10-stud radius ahead of the owner; the owner hops; falls and hovers
	local airUntil = -math.huge
	local ledges = table.clone(case.ledgeAt or {})
	local nextRing = 0
	local beamSent = 0
	local nextReport = 0.1
	local nextUp = 0
	local ping = (LagModel.meanOneWay(down) + LagModel.meanOneWay(up))

	h.placed(0)
	local steps = math.floor(case.seconds / F)
	for k = 1, steps do
		local t = k * F
		h.setTime(t)
		-- the ping reading: the links' round trip, jittered; forced readings; a stall reads as its length
		local reading = ping + (rng:NextNumber() - 0.5) * 0.02
		local isStalled = stalled(t)
		if isStalled then
			reading = math.max(reading, case.stall or 0)
		end
		local forced: { { from: number, to: number, ping: number } } = case.pingOver or {}
		for _, o in forced do
			if t >= o.from and t < o.to then
				reading = o.ping
			end
		end
		stats.maxPing = math.max(stats.maxPing, reading)
		h.setPing(reading)

		-- client: walk (turns every 2-6 s, stands still sometimes)
		if t >= nextTurn then
			nextTurn = t + rng:NextNumber(2, 6)
			local a = rng:NextNumber(0, 2 * math.pi)
			dir = Vector3.new(math.cos(a), 0, math.sin(a))
			walking = rng:NextNumber() < 0.75
		end
		if walking then
			pos += dir * speed * F
		end
		if t >= nextUp then
			nextUp = t + 1 / 30
			table.insert(ups, { sent = t, arrive = arrive(t, up), pos = pos })
		end
		-- client: beam reports (0.1 s of beam each; a cheat claims more)
		if t >= nextReport then
			nextReport = t + 0.1
			local a = math.max(lastReportArrive, arrive(t, up))
			lastReportArrive = a
			table.insert(reports, { sent = t, arrive = a, beam = 0.1 * beamX })
			beamSent += 1
		end
		if #floods > 0 and t >= floods[1] then
			table.remove(floods, 1)
			for _ = 1, 80 do
				table.insert(reports, { sent = t, arrive = t + jitter(up, rng), beam = 0 })
			end
		end

		-- server frame (a hitch: one long frame, nothing runs inside it)
		if nextHitch and t >= nextHitch then
			nextHitch += case.hitchEvery :: number
			hitchUntil = t + (case.hitch or 0.5)
		end
		if t < hitchUntil then
			continue
		end
		if hitchUntil > -math.huge and t - F < hitchUntil then
			h.frame(case.hitch or 0.5) -- the frame that just ended
		else
			h.frame(F)
		end

		-- respawn and server-side jumps
		if nextRespawn and t >= nextRespawn then
			nextRespawn += case.respawnEvery :: number
			pos += Vector3.new(300, 0, 0)
			view = pos
			viewSent = t
			ups = {}
			tr = { pos = pos, t = t, left = MoveLogic.cap(W), valid = pos, fails = {} }
			h.placed(t)
		end
		if #jumps > 0 and t >= jumps[1].t then
			local j = table.remove(jumps, 1) :: any
			pos += Vector3.new(j.studs, 0, 0)
			view = pos -- the server sees the character where it is now (a teleport)
			viewSent = t
		end

		-- the server's view of the character: the newest update sent that has arrived
		local keep = {}
		for _, u in ups do
			if u.arrive <= t then
				if u.sent > viewSent then
					viewSent = u.sent
					view = u.pos
				end
			else
				table.insert(keep, u)
			end
		end
		ups = keep

		local function sampleNow(now: number): boolean
			local move = flat(view - tr.pos).Magnitude
			local dt = now - tr.t
			local budget = MoveLogic.cap(W) + W * MoveLogic.SLACK * math.max(0, dt)
			stats.maxMoveRatio = math.max(stats.maxMoveRatio, move / budget)
			stats.samples += 1
			h.sample(move, W, dt)
			tr.left = MoveLogic.spend(tr.left, W, dt, move)
			tr.pos = view
			tr.t = now
			local ok = MoveLogic.ok(tr.left)
			if ok then
				tr.valid = view
			end
			return ok
		end
		local function check(now: number)
			if sampleNow(now) then
				return
			end
			local recent = {}
			for _, ft in tr.fails do
				if now - ft <= Replay.WINDOW then
					table.insert(recent, ft)
				end
			end
			table.insert(recent, now)
			tr.fails = recent
			if #recent >= Replay.FAILS then
				-- R21 return: the server moves the character back; the client is there from now on
				tr.fails = {}
				pos = tr.valid
				view = tr.valid
				viewSent = t
				ups = {}
				tr.left = 0
				tr.pos = tr.valid
				stats.returns += 1
				h.returned("movement")
			end
		end

		if t >= nextSample then
			nextSample = t + Replay.SAMPLE
			sampleNow(t)
		end

		-- reports that arrived: token bucket, then the handler (bank, movement check)
		local i = 1
		while i <= #reports and reports[i].arrive <= t do
			local r = table.remove(reports, i) :: any
			tokens = math.min(Trace.REPORT_BURST, tokens + (t - tokenAt) * Trace.REPORT_RATE)
			tokenAt = t
			if tokens < 1 then
				if t - dropWindowAt >= Replay.DROP_WINDOW then
					dropWindowAt = t
					stats.windows += 1
					h.rateWindow("TraceUpdate")
				end
				continue
			end
			tokens -= 1
			stats.reports += 1
			if r.beam <= 0 then
				continue -- a flood's empty report
			end
			-- an occasional refused report (stale): the client's melt took its samples, so the reports in
			-- flight until the re-sync arrives drift
			if t >= nextRefuse then
				nextRefuse = t + (case.refuseEvery or 30)
				h.refusal("TraceUpdate", "face", 1, "stale")
				driftLeft = math.ceil((LagModel.meanOneWay(down) + LagModel.meanOneWay(up)) * 10) + 1
				continue
			end
			check(t)
			bank = math.min(Trace.BANK_MAX, bank + math.max(0, t - reportAt))
			reportAt = t
			local used = math.min(r.beam, bank)
			bank = math.max(0, bank - used)
			if r.beam > used + 1e-9 then
				stats.scaled += 1
				stats.maxExcess = math.max(stats.maxExcess, r.beam - used)
				h.correction("scaled", r.beam - used)
			elseif driftLeft > 0 then
				driftLeft -= 1
				stats.drifts += 1
				h.correction("drift", 0)
			end
		end

		-- catch ring ticks (10 Hz): the owner's feet are within a hop of the ground, except in a fall or hover
		if t >= nextRing then
			local dt = CatchLogic.TICK
			nextRing = t + dt
			if #ledges > 0 and t >= ledges[1] then
				table.remove(ledges, 1)
				-- a 30-stud drop: feet beyond the reach for the part of the fall above JUMP_REACH
				airUntil = t + math.sqrt(2 * (30 - CatchLogic.JUMP_REACH) / LagModel.GRAVITY)
			end
			local beyond = t < airUntil
			if case.flyAt and case.flyFor and t >= case.flyAt and t < case.flyAt + case.flyFor then
				beyond = true
			end
			h.reach(beyond, dt)
		end

		-- other remotes' refusals
		if t >= nextStale then
			nextStale = t + (case.staleEvery or 10)
			local pick = STALE[rng:NextInteger(1, #STALE)]
			local remote, reason = string.match(pick, "^(%S+) (.+)$")
			h.refusal(remote :: string, reason :: string, 1, "stale")
		end
		if t >= nextError then
			nextError = t + (case.errorEvery or 300)
			h.refusal("PetAction", "release error", 1, "error")
			h.refusal("TradeConfirm", "paused", 1, "paused")
		end
		if nextArgs and t >= nextArgs then
			nextArgs += case.argsEvery :: number
			h.refusal("PetLoadout", "args", 1, "args")
		end
	end
	return stats
end

return Replay
