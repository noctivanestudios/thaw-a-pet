--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- The thaw's client/server pipeline offline (GAME_SPEC R4, R42; spec rev 124 false-overheat repro). One
-- attempt on one block: the client side mirrors BeamController (emit -> BeamLogic queue -> send at
-- SEND_HZ with the idle share and meter, the reservation wait, `adopt` on a traceSync: a fresh melt,
-- the server's snapshot, the unacked reports and unsent samples melted again, the bar from its meter);
-- the server side mirrors Systems/Ice (TraceBegin: the thaw, the tool, the first sync; TraceUpdate: the
-- argument checks, the layer check, the bank, the contact clamp, TraceLogic.replay, the overheat, the
-- scaled and drift re-syncs; Guard's rate limit). Messages travel with latency and stay in order per
-- direction. A scripted hand traces what the client shows.
--
-- `run(opts)` returns per attempt: whether the server overheated, the client's highest shown meter
-- before the overheat reached it, the worst gap between the meter the client showed and the server's
-- at every report, and counters. tools/sim/trace_sim.luau `--only pipe` gates it.

local env = require("./lune_env")

local Shared = env.game:GetService("ReplicatedStorage").Shared
local TraceLogic = env.require(Shared.Logic.TraceLogic)
local BeamLogic = env.require(Shared.Logic.BeamLogic)
local OverheatLogic = env.require(Shared.Logic.OverheatLogic)
local PowerLogic = env.require(Shared.Logic.PowerLogic)
local Trace = env.require(Shared.Config.Trace)
local Validate = env.require(env.game:GetService("ServerScriptService").Server.Net.Validate)
local Random = env.Random

local Pipe = {}

local function sourceNumber(path, name)
	local text = require("@lune/fs").readFile(path)
	local v = tonumber(string.match(text, name:gsub("%.", "%%.") .. " = ([%d%.]+)"))
	assert(v, `{name} not found in {path}`)
	return v
end
local BEAM = "src/client/Controllers/BeamController.luau"
local SEND_HZ = sourceNumber(BEAM, "BeamController.SEND_HZ")
local HOLD_EVERY = sourceNumber(BEAM, "BeamController.HOLD_EVERY")
local LOG_KEEP = sourceNumber(BEAM, "BeamController.LOG_KEEP")
local EARLY_MAX = 4 * Trace.MAX_REPORT -- BeamController.EARLY_MAX (rev 125)

-- A message queue with latency, in order (a later message never arrives before an earlier one).
local function channel(rng, latency, jitter)
	local q = { items = {}, last = 0 }
	function q.send(now, payload)
		local at = math.max(q.last, now + latency + rng:NextNumber() * jitter)
		q.last = at
		table.insert(q.items, { at = at, payload = payload })
	end
	function q.due(now)
		local out = {}
		while q.items[1] and q.items[1].at <= now + 1e-9 do
			table.insert(out, table.remove(q.items, 1).payload)
		end
		return out
	end
	return q
end

-- A deep copy through a "wire" (a RemoteEvent drops nothing here but shares no tables).
local function wire(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = wire(x)
	end
	return out
end

-- One attempt. opts:
--   thaw        IceLogic.Thaw of the block (layers, scale, need, thick, zone, initial, ratio)
--   biome       the block's zone id (its capacity)
--   seed        the run's seed
--   ppu         the client's px per unit (its contact; a function of time for a settling camera)
--   fps         frames per second (default 60); hitch = { every, length } seconds
--   up, down    one-way latency (s); jitter (s)
--   modes       optional list of { at, mode } switches (the client's mode from then on)
--   hand        "mouse" (default), "search" (wanders over bare ice now and then), "sweep" (fast strokes)
--   limit       seconds (default 30)
--   rate        Guard's token bucket on TraceUpdate (default Trace.REPORT_RATE / REPORT_BURST); false: none
--   refuse      optional function(now) -> reason?: the server refuses a taken report (too far / face /
--               moved, as Systems/Ice does; rev 124: with a re-sync when it carried samples)
--   blind       optional factor > 1: the client's own prediction melts with its contact x this (a
--               divergence on purpose: its meter misses excursions the server counts; the rev 124 hold
--               must still show the bar nearly full before any overheat)
--   hold        false: the server without the rev 124 hold (the old behaviour, for the repro)
--   mute        the client reports no meter share (an old or modified client: no meter re-sync)
--   drop        optional function(seq) -> boolean: Guard refuses that report before the handler takes it
--               (a rate drop, as the token bucket's; spec rev 160b)
--   owed        false: the server without the rev 160b re-sync after a report it never took (the repro)
--   settle      optional seconds: the hand lets go this long before `limit`, so every report is answered;
--               `localOnly` is then the most any sample of the client's melt stands above the server's
function Pipe.run(opts)
	local t = opts.thaw
	local rng = Random.new(opts.seed or 1)
	local fps = opts.fps or 60
	local up = channel(rng, opts.up or 0, opts.jitter or 0)
	local down = channel(rng, opts.down or 0, opts.jitter or 0)
	local limit = opts.limit or 30
	local tool = OverheatLogic.tool({ zone = opts.biome, ratio = t.ratio })
	local r = {
		overheated = false,
		shownMax = 0, -- the client's highest bar (share) before the overheat notice reached it
		shownAtOver = 0, -- the bar the client showed when the server overheated
		serverMax = 0,
		worstGap = 0, -- |shown - server| at every report the server took, the client's shown meter then
		syncs = 0,
		meterSyncs = 0,
		holds = 0,
		dropped = 0,
		owedSyncs = 0, -- rev 160b: re-syncs sent after a report the server never took
		localOnly = nil, -- rev 160b: see `settle`
		refused = {},
		cracked = false,
		time = 0,
		progress = 0,
	}
	local now = 0
	local mode = "normal"
	local function modeNow()
		if opts.modes then
			for _, m in opts.modes do
				if now >= m.at then
					mode = m.mode
				end
			end
		end
		return mode
	end

	-- the server (Systems/Ice)
	local sv = { m = nil, seq = 0, bank = 0, reportAt = 0, over = false, entry = 1, seen = nil, heldAt = nil }
	local tokens, tokenAt = (opts.rate ~= false and Trace.REPORT_BURST or math.huge), 0
	-- rev 160b (Systems/Ice owedSync): a report refused before it was taken (Ice.UNTAKEN)
	local owed = false
	local function sendSync()
		r.syncs += 1
		down.send(
			now,
			wire(TraceLogic.syncPayload(sv.m, { kind = "traceSync", seq = sv.seq, entry = sv.entry, need = sv.m.base, thick = t.thick }))
		)
	end
	local function serverBegin(power)
		local m = TraceLogic.state(t.layers, t.scale, t.need, TraceLogic.serverContact(t.thick, t.zone), false, t.initial)
		TraceLogic.setTool(m, tool, 1)
		TraceLogic.setMode(m, PowerLogic.fromWire(power) or PowerLogic.DEFAULT)
		sv.m = m
		sv.bank, sv.seq, sv.reportAt = 0, 0, now
		sv.seen, sv.heldAt = nil, nil
		sendSync()
	end
	local function serverUpdate(seq, layer, contact, samples, progress, power, heat)
		if opts.rate ~= false then
			tokens = math.min(Trace.REPORT_BURST, tokens + (now - tokenAt) * Trace.REPORT_RATE)
			tokenAt = now
			if tokens < 1 then
				r.dropped += 1
				owed = true
				return
			end
			tokens -= 1
		end
		if opts.drop and opts.drop(seq) then
			r.dropped += 1
			owed = true
			return
		end
		local m = sv.m
		if not m or sv.over then
			return
		end
		if
			not Validate.isIntegerInRange(seq, sv.seq + 1, 2 ^ 31)
			or not Validate.isIntegerInRange(layer, 1, #m.layers)
			or not Validate.isFiniteNumber(contact)
			or contact < 0
			or (samples ~= nil and not TraceLogic.samplesOk(samples))
			or (progress ~= nil and not Validate.inRange(progress, 0, 1))
			or not OverheatLogic.wireOk(heat)
		then
			r.refused.args = (r.refused.args or 0) + 1
			owed = true
			return
		end
		sv.seq = seq
		local wasOwed = owed and opts.owed ~= false
		owed = false
		if type(heat) == "number" then
			sv.seen = heat
		end
		local why = opts.refuse and opts.refuse(now)
		if why then
			r.refused[why] = (r.refused[why] or 0) + 1
			if wasOwed or (type(samples) == "table" and #samples > 0) then
				sendSync()
			end
			return
		end
		sv.bank = math.min(Trace.BANK_MAX, sv.bank + math.max(0, now - sv.reportAt))
		sv.reportAt = now
		local list = samples or {}
		local synced = false
		if #list > 0 then
			if layer ~= m.layer then
				r.refused.layer = (r.refused.layer or 0) + 1
				sendSync()
				return
			end
			TraceLogic.setMode(m, PowerLogic.fromWire(power) or PowerLogic.DEFAULT)
			m.contact = math.min(contact, TraceLogic.serverCorridor(t.thick, t.zone, m.cmult))
			m.melted = 0
			local used, scaled = TraceLogic.replay(m, list, sv.bank)
			sv.bank = math.max(0, sv.bank - used)
			if m.meter then
				r.serverMax = math.max(r.serverMax, OverheatLogic.fraction(m.meter) or 0)
			end
			if m.meter and m.meter.over and opts.hold ~= false then
				local first = sv.heldAt == nil
				if OverheatLogic.hold(m.meter, sv.seen, sv.heldAt, now) then
					if first then
						sv.heldAt = now
						r.holds += 1
						sendSync()
						synced = true
					end
				end
			end
			if m.meter and m.meter.over then
				sv.over = true
				r.overheated = true
				r.overAt = now
				down.send(now, { kind = "overheat" })
				return
			end
			if scaled and not synced then
				r.refused.scaled = (r.refused.scaled or 0) + 1
				sendSync()
				synced = true
			end
		end
		if wasOwed and not synced then
			r.owedSyncs += 1
			sendSync()
			synced = true
		end
		if not synced and type(progress) == "number" then
			if TraceLogic.drifted(m, progress) then
				r.refused.drift = (r.refused.drift or 0) + 1
				sendSync()
			elseif OverheatLogic.drifted(m.meter, heat) then
				r.meterSyncs += 1
				sendSync()
			end
		end
		if TraceLogic.complete(m) then
			r.cracked = true
		end
	end

	-- the client (BeamController)
	local f = {
		outbox = {},
		outContact = {},
		outLayer = {},
		outMode = nil,
		sent = {},
		stroke = BeamLogic.stroke(),
		thick = t.thick,
		contact = 0,
		ppu = 80,
		synced = false,
		confirmed = false,
		since = 0,
		stepAt = 0,
		lastSend = 0,
		overheatAt = nil,
		melt = nil,
		mine = false, -- ReservedBy replicated (one down-trip after the server took TraceBegin)
	}
	local function ppuNow()
		return if type(opts.ppu) == "function" then opts.ppu(now) else (opts.ppu or 80)
	end
	local function updateContact()
		f.ppu = ppuNow()
		local c = math.min(TraceLogic.contact(f.thick, f.ppu, t.zone), TraceLogic.serverContact(f.thick, t.zone))
		f.contact = math.floor(c * 1e4 + 0.5) / 1e4
	end
	local function newMelt(need)
		local m = TraceLogic.state(t.layers, t.scale, need, f.contact, false, t.initial)
		TraceLogic.setTool(m, OverheatLogic.tool({ zone = opts.biome, ratio = t.ratio }), 1)
		TraceLogic.setMode(m, modeNow())
		return m
	end
	local reportSeq = 0
	local function send()
		local m = f.melt
		local flat, c, layer, md = BeamLogic.take(f, f.contact, m.layer, PowerLogic.toWire(m.mode))
		reportSeq += 1
		local idle = #f.outbox == 0
		local progress = if idle then TraceLogic.progress(m) else nil
		local heat = if opts.mute then nil else OverheatLogic.fraction(m.meter)
		up.send(now, { kind = "update", args = wire({ reportSeq, layer, c, flat, progress, md, heat }), shown = OverheatLogic.fraction(m.meter) or 0 })
		if #flat > 0 then
			table.insert(f.sent, { seq = reportSeq, flat = flat, contact = c, mode = md })
			if #f.sent > LOG_KEEP then
				table.remove(f.sent, 1)
			end
		end
		f.lastSend = now
	end
	local function flush()
		if not f.confirmed or f.overheatAt then
			return
		end
		if #f.outbox == 0 then
			if now - f.lastSend >= HOLD_EVERY then
				send()
			end
			return
		end
		BeamLogic.drain(f, now - f.lastSend >= 1 / SEND_HZ, send)
	end
	local function emit(u, v, dt)
		local m = f.melt
		local md = modeNow()
		if md ~= m.mode then
			TraceLogic.setMode(m, md)
		end
		local w = PowerLogic.toWire(m.mode)
		local view = TraceLogic.corridor(f.contact, f.thick, f.ppu, m.cmult)
		local c = BeamLogic.queueContact(f, view, TraceLogic.serverCorridor(f.thick, t.zone, m.cmult), w)
		BeamLogic.queue(f, u, v, dt, c, m.layer, w)
		m.contact = c * (opts.blind or 1)
		TraceLogic.sample(m, u, v, dt)
	end
	local function adopt(p)
		updateContact()
		local need = if type(p.need) == "number" and p.need > 0 then p.need else f.melt.need
		local m = newMelt(need)
		TraceLogic.restore(m, p)
		local seq = if type(p.seq) == "number" then p.seq else 0
		for _, rep in f.sent do
			if rep.seq > seq then
				TraceLogic.setMode(m, PowerLogic.fromWire(rep.mode) or PowerLogic.DEFAULT)
				m.contact = rep.contact * (opts.blind or 1)
				local flat = rep.flat
				for i = 1, #flat - 2, 3 do
					TraceLogic.sample(m, flat[i], flat[i + 1], flat[i + 2])
				end
			end
		end
		local o = f.outbox
		local modes = f.outMode
		for i = 1, #o // 3 do
			f.outLayer[i] = m.layer
			local wr = if modes then modes[i] else nil
			TraceLogic.setMode(m, PowerLogic.fromWire(wr) or PowerLogic.DEFAULT)
			m.contact = f.outContact[i] * (opts.blind or 1)
			TraceLogic.sample(m, o[3 * i - 2], o[3 * i - 1], o[3 * i])
		end
		TraceLogic.setMode(m, modeNow())
		m.contact = f.contact
		m.melting, m.melted, m.burst = false, 0, 0
		table.clear(m.dirty)
		f.melt = m
	end

	-- the hand: traces the nearest open line of the shown melt (as trace_sim's honest mouse), jumps
	-- between lines at `travel` px/s, `jitter` px; "search" now and then wanders over bare ice for
	-- 0.2-0.6 s looking for the next line; "sweep" traces at 3x the pace
	local hand = opts.hand or "mouse"
	local trace, travel, jitter = 320, 700, 2
	if hand == "sweep" then
		trace = 960
	end
	local hx, hy, noise = nil, nil, 0
	local held, wanderUntil, wanderV = false, 0, { 0, 0 }
	local function lineAt(l, s)
		local xs, ys, cum = l.xs, l.ys, l.cum
		for i = 2, #xs do
			if s <= cum[i] or i == #xs then
				local len = cum[i] - cum[i - 1]
				local k = if len > 0 then math.clamp((s - cum[i - 1]) / len, 0, 1) else 0
				local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
				local d = math.sqrt(dx * dx + dy * dy)
				return xs[i - 1] + dx * k, ys[i - 1] + dy * k, if d > 0 then -dy / d else 0, if d > 0 then dx / d else 1
			end
		end
		return xs[1], ys[1], 0, 1
	end
	local function handPoint(m, dt)
		local ppu = f.ppu
		if hand == "chaos" and now >= wanderUntil then
			-- random strokes over the face (trace_sim's chaos): a new direction every 0.1-0.4 s
			local a = rng:NextNumber() * 2 * math.pi
			local v = 2 + rng:NextNumber() * 5
			wanderUntil = now + 0.1 + rng:NextNumber() * 0.3
			wanderV = { math.cos(a) * v, math.sin(a) * v }
			hx, hy = hx or 0, hy or 0
		end
		if hand == "search" and now >= wanderUntil and rng:NextNumber() < dt / 1.5 then
			local a = rng:NextNumber() * 2 * math.pi
			wanderUntil = now + 0.2 + rng:NextNumber() * 0.4
			wanderV = { math.cos(a) * 3, math.sin(a) * 3 }
		end
		if hx and now < wanderUntil then
			hx = math.clamp(hx + wanderV[1] * dt, -1.9 * m.sx, 1.9 * m.sx)
			hy = math.clamp(hy + wanderV[2] * dt, -1.9 * m.sy, 1.9 * m.sy)
			return hx, hy
		end
		local lines = m.layers[m.layer]
		local bestL, bestJ, bestD = nil, 0, math.huge
		for _, l in lines do
			if l.open > 0 then
				for j, v in l.melt do
					if v < Trace.CLOSED then
						local px, py = lineAt(l, (j - 0.5) * l.h)
						local d = if hx then (px - hx) ^ 2 + (py - hy) ^ 2 else 0
						if d < bestD then
							bestL, bestJ, bestD = l, j, d
						end
					end
				end
			end
		end
		if not bestL then
			return hx, hy
		end
		local l = bestL
		local dir = if bestJ < #l.melt and l.melt[bestJ + 1] < Trace.CLOSED then 1 else -1
		local tx, ty, nx, ny = lineAt(l, math.clamp((bestJ - 0.5) * l.h + dir * Trace.SPOT * 0.85, 0, l.length))
		noise = 0.8 * noise + (rng:NextNumber() * 2 - 1) * jitter
		if not hx then
			hx, hy = tx, ty
		else
			local dx, dy = tx - hx, ty - hy
			local d = math.sqrt(dx * dx + dy * dy)
			local v = (if d > 2 * Trace.SPOT then travel else trace) / ppu
			local step = math.min(d, v * dt)
			if d > 1e-9 then
				hx, hy = hx + dx / d * step, hy + dy / d * step
			end
		end
		return hx + nx * noise / ppu, hy + ny * noise / ppu
	end

	-- the press that enters focus: TraceBegin goes out, the beam heats from the first frame
	updateContact()
	f.melt = newMelt(t.need)
	f.since = now
	up.send(now, { kind = "begin", power = PowerLogic.toWire(modeNow()) })
	held = true
	local hitchAt = if opts.hitch then opts.hitch.every else math.huge
	while now < limit do
		local dt = 1 / fps
		if now >= hitchAt then
			dt = opts.hitch.length
			hitchAt += opts.hitch.every
		end
		now += dt
		if opts.settle and now >= limit - opts.settle then
			held = false
		end
		-- the server takes what arrived
		for _, msg in up.due(now) do
			if msg.kind == "begin" then
				serverBegin(msg.power)
				down.send(now, { kind = "reserved" })
			elseif msg.kind == "update" then
				local a = msg.args
				local gapBefore = sv.m and sv.m.meter and OverheatLogic.fraction(sv.m.meter)
				serverUpdate(a[1], a[2], a[3], a[4], a[5], a[6], a[7])
				if sv.m and sv.m.meter and not sv.over and gapBefore then
					r.worstGap = math.max(r.worstGap, (OverheatLogic.fraction(sv.m.meter) or 0) - msg.shown)
				end
			end
		end
		-- the client takes what arrived
		for _, msg in down.due(now) do
			if msg.kind == "reserved" then
				f.mine = true
			elseif msg.kind == "traceSync" then -- one block, one entry: every sync is this focus's
				adopt(msg)
				f.synced = true
			elseif msg.kind == "overheat" then
				f.overheatAt = now
			end
		end
		if f.overheatAt then
			break
		end
		local hold = BeamLogic.reservation(f.mine, f.synced, f.confirmed, now - f.since, 5)
		f.confirmed = hold == "held"
		updateContact()
		local m = f.melt
		m.melting, m.melted, m.warming = false, 0, false
		OverheatLogic.clearFeedback(m.meter)
		local tdt = BeamLogic.traceDt(dt, now - f.since)
		f.stepAt = now
		local room = f.confirmed or #f.outbox < 3 * EARLY_MAX
		local px, py = handPoint(m, dt)
		local p = if held and px then { X = px / m.sx, Y = py / m.sy } else nil
		local flat = BeamLogic.strokeFrame(f.stroke, p, false, nil, tdt, room, nil)
		for i = 1, #flat - 2, 3 do
			emit(flat[i], flat[i + 1], flat[i + 2])
		end
		local shown = OverheatLogic.fraction(f.melt.meter) or 0
		if not sv.over then
			r.shownMax = math.max(r.shownMax, shown)
		end
		if sv.over and r.shownAtOver == 0 then
			r.shownAtOver = shown
		end
		flush()
		if r.cracked then
			break
		end
	end
	r.time = now
	r.progress = if sv.m then TraceLogic.progress(sv.m) else 0
	if opts.settle and sv.m and f.melt and not r.cracked and not r.overheated then
		local most = 0
		for i, lines in f.melt.layers do
			for j, l in lines do
				local server = sv.m.layers[i][j].melt
				for k, x in l.melt do
					most = math.max(most, x - (server[k] or 0))
				end
			end
		end
		r.localOnly = most
	end
	return r
end

return Pipe
