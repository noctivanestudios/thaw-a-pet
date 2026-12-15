--!strict
-- Snapshot interpolation for a part the server moves at a low rate (Catch runners, GAME_SPEC §4 Catch
-- client: the server moves the anchored root at 10 Hz and publishes each pose WITH its server clock
-- stamp in one attribute, `Pose`, see `encode`). The client keeps a short buffer of (server time,
-- CFrame) snapshots and draws the pose a fixed delay behind the newest one, so the pet moves at frame
-- rate along exactly the path the server decided instead of stepping ten times a second. The server
-- stays authoritative: this only decides where the client DRAWS the pet between two server positions.
--
-- Codex audit 2026-12-04 (#1, owner: "after I thawed the pet it flew off into the sky"): the pose and
-- its stamp used to be two writes (the part's CFrame, then the attribute T), so a client could pair a
-- stamp with the wrong CFrame, and a stall extrapolated the last segment in all three axes: a vault
-- arc (at most CatchLogic.VAULT_DRAWN_MAX above its ground) was drawn up to twice that high. Now the
-- pose and its stamp travel in one attribute, and a stall extrapolates only horizontally: the drawn
-- height never passes the last authoritative sample.
-- Audit #11: a short blink (3-6 studs, under CUT) was drawn as a glide. The pose carries the server's
-- discontinuity counter (`cuts`, +1 on every blink), so any jump is a cut whatever its length, and
-- `sample` reports when the drawn pose crosses one (the controller's own smoothing skips it too).
--
-- Pure: no Instances, no services. The caller feeds snapshots with its own frame clock (`now`, any
-- local clock in seconds) and samples with the same clock.

local SnapshotLogic = {}

SnapshotLogic.DELAY = 0.16 -- s drawn behind the newest snapshot (1.6 ticks: tick spread + jitter)
SnapshotLogic.MAX_EXTRAPOLATE = 0.25 -- s past the newest snapshot before the pose holds still
SnapshotLogic.CUT = 6 -- studs between two snapshots that make a jump even without a cut count
-- studs/s (spec rev 167): a gap between two snapshots is a jump only past CUT and past this speed over their
-- time apart. A dash now runs up to CatchLogic.TRICK_OVER over the zone's walk (57.6 studs/s in the
-- Sanctuary): 5.8 studs a 0.1 s tick, 11.5 between the 5 Hz poses of a far runner, so a run, never a jump.
SnapshotLogic.CUT_SPEED = 70
SnapshotLogic.KEEP = 1 -- s of history kept behind the newest snapshot
SnapshotLogic.OFFSET_GAIN = 0.1 -- share of each new clock sample taken into the target offset
SnapshotLogic.ADAPT = 2 -- 1/s: how fast the drawn offset follows its target (proportional)
SnapshotLogic.SLEW = 0.1 -- s per s: the drawn clock runs at most 10 % fast or slow while it adapts
SnapshotLogic.RESYNC = 0.5 -- s: a clock sample this far off resets the offset (stale first stamp)
SnapshotLogic.POSE_MAX = 120 -- characters: a longer Pose string is not a pose

export type Snapshot = {
	t: number,
	cf: CFrame,
	cut: boolean, -- reached by a jump from the snapshot before it (never drawn between them)
	cuts: number?, -- the server's discontinuity counter with this pose (nil: not sent)
	seg: number, -- how many cuts lie before it in this buffer (the stretch it belongs to)
}

export type Track = {
	snaps: { Snapshot }, -- ascending t
	target: number?, -- smoothed (server time - local time) at arrival
	offset: number?, -- the offset drawn with: eases towards `target` (ADAPT, at most SLEW s per s),
	-- so arrival jitter never makes the drawn clock (and the pet) jump
	clock: number?, -- local time of the last sample
	seg: number?, -- the stretch the last sampled pose belonged to
	lead: number?, -- s the last sample was drawn ahead of the buffer's own time by its floor (CAT-03-AC8)
}

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

function SnapshotLogic.new(): Track
	return { snaps = {}, target = nil, offset = nil, clock = nil, seg = nil }
end

-- The `Pose` attribute (server): stamp, drawn position, heading (horizontal; drawn as yaw) and the
-- discontinuity counter in one string, so a client never pairs a stamp with another tick's pose.
function SnapshotLogic.encode(t: number, pos: Vector3, heading: Vector3, cuts: number): string
	local yaw = if heading.X * heading.X + heading.Z * heading.Z > 1e-9 then math.atan2(-heading.X, -heading.Z) else 0
	return string.format("%.4f;%.3f;%.3f;%.3f;%.4f;%d", t, pos.X, pos.Y, pos.Z, yaw, math.floor(cuts))
end

-- The pose in a `Pose` attribute (client): its stamp, CFrame (facing its heading) and cut counter;
-- nil for anything that is not a well-formed, finite pose.
function SnapshotLogic.decode(raw: any): (number?, CFrame?, number?)
	if type(raw) ~= "string" or #raw > SnapshotLogic.POSE_MAX then
		return nil, nil, nil
	end
	local f = string.split(raw, ";")
	if #f ~= 6 then
		return nil, nil, nil
	end
	local n: { number } = {}
	for i, s in f do
		local v = tonumber(s)
		if v == nil or not finite(v) then
			return nil, nil, nil
		end
		n[i] = v
	end
	if n[6] < 0 or n[6] ~= math.floor(n[6]) then
		return nil, nil, nil
	end
	return n[1], CFrame.new(n[2], n[3], n[4]) * CFrame.Angles(0, n[5], 0), n[6]
end

-- Adds the snapshot stamped `t` (server clock) seen at local time `now`; `cuts` is the server's
-- discontinuity counter sent with it (a change from the newest snapshot's makes this one a cut).
-- Stamps that are not newer than the newest one, and non-finite input, are ignored (returns false).
function SnapshotLogic.push(track: Track, t: number, cf: CFrame, now: number, cuts: number?): boolean
	local p = cf.Position
	if not (finite(t) and finite(now) and finite(p.X) and finite(p.Y) and finite(p.Z)) then
		return false
	end
	local snaps = track.snaps
	local newest = snaps[#snaps]
	if newest and t <= newest.t then
		return false
	end
	local cut = false
	if newest then
		local gap = (p - newest.cf.Position).Magnitude
		cut = gap > math.max(SnapshotLogic.CUT, SnapshotLogic.CUT_SPEED * (t - newest.t))
			or (cuts ~= nil and newest.cuts ~= nil and cuts ~= newest.cuts)
	end
	local seg = if newest then newest.seg + (if cut then 1 else 0) else 0
	table.insert(snaps, { t = t, cf = cf, cut = cut, cuts = cuts, seg = seg })
	-- clock offset: arrival delays jitter, so follow them slowly; a sample far off (the first stamp
	-- was stale, a long stall) resets it at once
	local sample = t - now
	local target = track.target
	if target == nil or track.offset == nil or math.abs(sample - target) > SnapshotLogic.RESYNC then
		track.target = sample
		track.offset = sample
	else
		track.target = target + (sample - target) * SnapshotLogic.OFFSET_GAIN
	end
	-- keep one snapshot older than the window, so the oldest drawn time can still interpolate
	while #snaps > 2 and snaps[2].t < t - SnapshotLogic.KEEP do
		table.remove(snaps, 1)
	end
	return true
end

-- CAT-03-AC8 (Studio 2026-12-05 eve): the trip a pose takes to this client, measured as the client's
-- server clock (Workspace:GetServerTimeNow) on the frame it reads a new pose less the pose's stamp.
-- Studio read 0.115 s at p10 and about 0.13 s at the median under 25 + 150 ms jitter each way while
-- GetNetworkPing read 0.13 s: the ordered stream holds every pose behind a late packet, so a pose takes
-- about the whole ping, not half of it. `est` follows the samples (TRIP_GAIN of each; the first one
-- sets it); a sample is clamped to [0, TRIP_MAX] and a non-finite one is ignored.
SnapshotLogic.TRIP_GAIN = 0.1
SnapshotLogic.TRIP_MAX = 1
function SnapshotLogic.tripStep(est: number?, sample: number): number?
	if not finite(sample) then
		return est
	end
	local s = math.clamp(sample, 0, SnapshotLogic.TRIP_MAX)
	if est == nil or not finite(est) then
		return s
	end
	return est + (s - est) * SnapshotLogic.TRIP_GAIN
end

-- Server time drawn at local time `now` with the current offset, or nil before the first snapshot.
function SnapshotLogic.renderTime(track: Track, now: number): number?
	local offset = track.offset
	if offset == nil then
		return nil
	end
	return now + offset - SnapshotLogic.DELAY
end

-- How often another player's runner is drawn (Codex audit 2026-12-04 P3, crowded chases: every runner
-- used to be pivoted every frame). Seconds between draws by its distance from the camera: every frame
-- up close, then 20, 10 and 5 times a second. The local player's own runner is always drawn every
-- frame (CatchController). Each draw samples the buffer at the current time, so a slower runner is
-- still on its path, only in coarser steps.
SnapshotLogic.DRAW_TIERS = { { 45, 0 }, { 100, 1 / 20 }, { 200, 1 / 10 } } :: { { number } }
SnapshotLogic.DRAW_FAR = 1 / 5

function SnapshotLogic.drawEvery(distance: number): number
	for _, tier in SnapshotLogic.DRAW_TIERS do
		if distance <= tier[1] then
			return tier[2]
		end
	end
	return SnapshotLogic.DRAW_FAR
end

-- Codex audit 2026-12-05 N4: whether a throttled runner is drawn this frame. `acc`: seconds since it
-- was last drawn; `every`: its drawEvery; `forced`: it is hidden (blink, dig) or hides or shows this
-- frame, so its jump to the mark is drawn while it is out of sight, never in view.
function SnapshotLogic.drawDue(acc: number, every: number, forced: boolean): boolean
	return forced or acc >= every
end

-- The out-of-sight look of a runner (blink, dig), stepped every frame whatever its draw budget (audit
-- N4: a 0.25 s vanish used to be lost between two 5 Hz draws, so the pet jumped in full view). The
-- replicated state arrives with its pose stamp and shows DELAY later, with the drawn pose. `look`
-- holds `pendingVanish`, `pendingAt` (local clock) and `vanished` (drawn); returns true on the frame
-- `vanished` changes.
export type VanishLook = { vanished: boolean, pendingVanish: boolean, pendingAt: number }
-- `lead`: the track's lead (a floor draws the pose that much sooner, so the look follows it).
function SnapshotLogic.vanishStep(look: VanishLook, vanishedNow: boolean, now: number, lead: number?): boolean
	if vanishedNow ~= look.pendingVanish then
		look.pendingVanish = vanishedNow
		look.pendingAt = now + math.max(SnapshotLogic.DELAY - (lead or 0), 0)
	end
	if look.vanished ~= look.pendingVanish and now >= look.pendingAt then
		look.vanished = look.pendingVanish
		return true
	end
	return false
end

-- The pose at the drawn time `rt` and the stretch (cuts so far) it belongs to.
local function poseAt(snaps: { Snapshot }, rt: number, predict: boolean): (CFrame, number)
	local n = #snaps
	if rt <= snaps[1].t then
		return snaps[1].cf, snaps[1].seg
	end
	for i = 2, n do
		local b = snaps[i]
		if rt <= b.t then
			local a = snaps[i - 1]
			if b.cut then
				return a.cf, a.seg
			end
			local span = b.t - a.t
			return a.cf:Lerp(b.cf, if span > 1e-6 then (rt - a.t) / span else 1), b.seg
		end
	end
	local last = snaps[n]
	local prev = snaps[n - 1]
	if not prev or last.cut or last.t - prev.t <= 1e-6 then
		return last.cf, last.seg
	end
	-- a stall: run on along the last segment for at most MAX_EXTRAPOLATE, horizontally only (the
	-- height holds at the last authoritative sample: a vault never rises past its arc)
	local over = math.min(rt - last.t, SnapshotLogic.MAX_EXTRAPOLATE)
	local vel = (last.cf.Position - prev.cf.Position) / (last.t - prev.t)
	local flat = Vector3.new(vel.X, 0, vel.Z)
	-- A fast dash can turn through sixty degrees between two poses. Ease out
	-- only the speculative part of a short owner prediction, never interpolation.
	if predict and flat.Magnitude > 35 then
		over = over * (1 - 0.5 * math.clamp((flat.Magnitude - 35) / 20, 0, 1))
	end
	return last.cf + flat * over, last.seg
end

-- The pose to draw at local time `now` (nil before the first snapshot) and whether it lies across a
-- cut from the pose sampled before (draw it there at once, no smoothing); call once per frame (it
-- moves the drawn offset towards its target). Interpolated between the two snapshots around the
-- drawn time; across a cut it holds the older pose until the newer one's time; past the newest it
-- extrapolates horizontally along the last segment for at most MAX_EXTRAPOLATE.
-- `floor` (server time, optional; CAT-03-AC8): the drawn time never falls behind it. The owner's own
-- runner passes the server clock less CatchLogic.drawLagMax(ping, trip), so a jittery stream that delivers
-- poses late never draws the pet further back than the server's look-back covers; `track.lead` keeps
-- how far the floor moved the drawn time (0 when the buffer's own time was later).
-- Only ease fast predictions when the measured trip leaves enough headroom.
-- On a delayed link the full extrapolation is needed to stay within the rewind.
function SnapshotLogic.sample(track: Track, now: number, floor: number?, trip: number?): (CFrame?, boolean)
	local offset, target = track.offset, track.target
	if offset ~= nil and target ~= nil and finite(now) then
		local last = track.clock
		if last and now > last then
			local dt = now - last
			local room = SnapshotLogic.SLEW * dt
			local ease = (target - offset) * (1 - math.exp(-SnapshotLogic.ADAPT * dt))
			track.offset = offset + math.clamp(ease, -room, room)
		end
		track.clock = now
	end
	local snaps = track.snaps
	local rt = SnapshotLogic.renderTime(track, now)
	if #snaps == 0 or rt == nil then
		return nil, false
	end
	track.lead = 0
	if floor ~= nil and finite(floor) and rt < floor then
		track.lead = floor - rt
		rt = floor
	end
	local cf, seg = poseAt(snaps, rt, floor ~= nil and trip ~= nil and trip <= 0.04)
	local jumped = track.seg ~= nil and seg ~= track.seg
	track.seg = seg
	return cf, jumped
end

return SnapshotLogic
