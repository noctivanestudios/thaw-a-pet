--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local Wave = require(Data.SanctionWave) :: any
local Queue = require(Data.WaveQueue) :: any
local Port = require(Data.StorePort) :: any
local B = require(Data.BanLogic) :: any
local function fixture(n: number): any
	local w: any = {
		store = Port.memory("wave-fixture"),
		bans = Port.memory("qa-bans"),
		channel = "dev",
		appeal = "test support",
		t = 100,
		entries = {},
		cases = {},
		audits = {},
		sent = {},
		calls = {},
		locks = {},
		studio = false,
	}
	for i = 1, n do
		w.entries[i] = { u = i, case = "c" .. i, dur = 86400, code = "trade" }
		w.cases[i] = { id = "c" .. i, confirmedBy = 302, confirmed = true }
	end
	w.role = function(id: number)
		return if id == 301 then "Admin" elseif id == 302 then "Moderator" else nil
	end
	w.case = function(uid: number)
		return w.cases[uid]
	end
	w.lease = function(k: string, token: string, ttl: number)
		local row = w.locks[k]
		if row and row.token ~= token and w.t < row.expires then
			return false
		end
		w.locks[k] = { token = token, expires = w.t + ttl }
		return true
	end
	w.dispatchable = function(k: string, token: string, e: any, request: string)
		local record = w.bans.dump()[B.key(e.u)]
		return w.locks[k].token == token
			and w.locks[k].expires > w.t
			and not w.cases[e.u].overturned
			and w.cases[e.u].confirmed == true
			and B.banned(record, w.t)
			and record.history[#record.history].request == request
	end
	w.now = function()
		return w.t
	end
	w.wait = function(s: number)
		w.t += s
	end
	w.audit = function(k: string, _e: any, r: any)
		w.audits[k] = r.status
		return true
	end
	w.send = function(cfg: any)
		table.insert(w.calls, { time = w.t, config = cfg })
		local out: any = {}
		for _, id in cfg.UserIds do
			w.sent[id] = (w.sent[id] or 0) + 1
			out[id] = true
		end
		return out
	end
	return w
end
return function(t: any)
	t.test("SAFE-10 stale final reads retry, repeated invalidations retire only the unsent fallback", function()
		for _, invalidations in { 1, 4 } do
			local w = fixture(1)
			local batches = 0
			w.beginBatch = function()
				batches += 1
			end
			local current = w.dispatchable
			w.dispatchable = function(...)
				return batches > invalidations and current(...)
			end
			assert(Wave.schedule(w, "stale", 301, 100, "confirmed cases", nil, w.entries))
			t.expect(Wave.run(w, "stale", "worker")).toBe("done")
			local sent = invalidations == 1
			t.expect(batches).toBe(if sent then 2 else 4)
			t.expect(#w.calls).toBe(if sent then 1 else 0)
			t.expect(B.banned(w.bans.dump()[B.key(1)], w.t)).toBe(sent)
			t.expect(w.store.dump().wave_stale.results["1"].status).toBe(if sent then "banned" else "review")
		end
	end)

	t.test("SAFE-10 a dropped wave ping still runs at due time, then only compact counts remain", function()
		local w = fixture(2)
		w.guid = function()
			return "worker1"
		end
		local pings = 0
		w.publish = function(msg: any)
			assert(msg.t == "wave" and w.store.dump()[Queue.KEY].a == 200, "ping before durable queue")
			pings += 1
			error("lost ping")
		end
		assert(Queue.schedule(w, "a", 301, 200, "verified report", nil, w.entries))
		t.expect(pings).toBe(1)
		t.expect(Queue.poll(w)).toBe(0)
		w.t = 200
		w.cases[2].overturned = true
		t.expect(Queue.poll(w)).toBe(1)
		t.expect(w.audits["wave_a/2"]).toBe("skipped")
		local count = #w.calls
		assert(count > 0, "expected dispatch")
		t.expect(Queue.poll(w)).toBe(0)
		w.t += 30 * 86400
		t.expect(Queue.poll(w)).toBe(1)
		t.expect(#w.calls).toBe(count)
		local data = w.store.dump()
		t.expect(data[Queue.KEY].a).toBe(nil)
		t.expect(data.wave_a.entries).toBe(nil)
		t.expect(data.wave_a.counts.skipped).toBe(1)
	end)
	t.test("SAFE-10 failed index publication cannot dispatch and does not notify", function()
		local w = fixture(1)
		local update = w.store.update
		local pings = 0
		w.publish = function()
			pings += 1
		end
		w.store.update = function(k: string, f: any)
			if k == Queue.KEY then
				return false
			end
			return update(k, f)
		end
		t.expect(Queue.schedule(w, "b", 301, 100, "verified report", nil, w.entries)).toBe(false)
		t.expect(pings).toBe(0)
		t.expect(Queue.poll(w)).toBe(0)
		t.expect(#w.calls).toBe(0)
	end)
	t.test("SAFE-10 a contended lease leaves the job due for another poll", function()
		local w = fixture(1)
		w.studio = true
		w.guid = function()
			return "worker2"
		end
		w.publish = function() end
		assert(Queue.schedule(w, "c", 301, 100, "verified report", nil, w.entries))
		assert(w.lease("wave_c", "worker1", 120), "lease")
		local n, pending = Queue.poll(w)
		t.expect(n).toBe(0)
		t.expect(pending).toBe(1)
		w.t += 121
		t.expect(Queue.poll(w)).toBe(1)
		t.expect(#w.calls).toBe(0)
		t.expect(w.audits["wave_c/1"]).toBe("recorded")
	end)
	t.test("SAFE-10 invalidation or lease takeover during final scan prevents dispatch", function()
		for _, expire in { false, true } do
			local w = fixture(2)
			t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
			local update = w.bans.update
			local scans = 0
			w.bans.update = function(k: any, f: any, u: number)
				if u == 2 then
					scans += 1
					if scans == 2 then
						if expire then
							w.t += 121
							t.expect(Wave.run(w, "q", "worker2")).toBe("done")
						else
							w.cases[1].overturned = true
							update(B.key(1), function(old: any)
								return B.unban(old, 1, 400, "staff review", 100)
							end, 1)
						end
					end
				end
				return update(k, f, u)
			end
			local result = Wave.run(w, "q", "worker1")
			if expire then
				t.expect(result).toBe(nil)
				t.expect(#w.calls).toBe(0)
			else
				t.expect(result).toBe("done")
				t.expect(w.sent[1]).toBe(nil)
				t.expect(w.sent[2]).toBe(1)
				t.expect(w.audits["wave_q/1"]).toBe("skipped")
			end
		end
	end)
	t.test("SAFE-10 intervening staff lift supersedes platform dispatch", function()
		local w = fixture(2)
		t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
		local update = w.bans.update
		local lifted = false
		w.bans.update = function(k: any, f: any, uid: number)
			if uid == 2 and not lifted then
				lifted = true
				update(B.key(1), function(old: any)
					return B.unban(old, 1, 400, "review successful", 100)
				end, 1)
			end
			return update(k, f, uid)
		end
		t.expect(Wave.run(w, "q", "a")).toBe("done")
		t.expect(w.sent[1]).toBe(nil)
		t.expect(w.audits["wave_q/1"]).toBe("skipped")
		t.expect(w.sent[2]).toBe(1)
	end)
	t.test("SAFE-10 revocation during intent save wins over dispatch", function()
		local w = fixture(2)
		w.cases[1].confirmed = false
		t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(false)
		w.cases[1].confirmed = true
		t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
		local update = w.store.update
		w.store.update = function(k: any, f: any)
			local ok = update(k, f)
			local v = w.store.dump()[k].results["1"]
			if v and v.status == "sending" then
				w.cases[1].overturned = true
			end
			return ok
		end
		t.expect(Wave.run(w, "q", "a")).toBe("done")
		t.expect(w.sent[1]).toBe(nil)
		t.expect(w.audits["wave_q/1"]).toBe("skipped")
		t.expect(B.banned(w.bans.dump()[B.key(1)], w.t)).toBe(false)
		t.expect(w.sent[2]).toBe(1)
	end)
	t.test("SAFE-10 bounded reason for long case ids and implicit surface refused", function()
		local w = fixture(50)
		for i, e in w.entries do
			e.case = "c" .. string.format("%023d", i)
			w.cases[i].id = e.case
		end
		t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
		w.studio = nil
		t.expect(Wave.run(w, "q", "a") == nil).toBe(true)
		t.expect(next(w.bans.dump()) == nil).toBe(true)
		w.studio = false
		t.expect(Wave.run(w, "q", "b")).toBe("done")
		t.expect(#w.calls).toBe(2)
		for _, r in w.calls do
			t.expect(#r.config.PrivateReason <= 1000).toBe(true)
		end
		for i = 1, 50 do
			t.expect(w.sent[i]).toBe(1)
		end
	end)
	t.test("SAFE-10 a withdrawn approval cancels only this wave's fallback while preparing its batch", function()
		local w = fixture(3)
		t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
		local update = w.bans.update
		w.bans.update = function(k: any, fn: any, u: any)
			if u == 3 then
				w.cases[1].overturned = true
				w.cases[2].overturned = true
				update(B.key(2), function(old: any)
					return B.ban(old, 2, 400, "independent staff reason", 0, 100)
				end, 2)
			end
			return update(k, fn, u)
		end
		t.expect(Wave.run(w, "q", "a")).toBe("done")
		t.expect(w.sent[1] or w.sent[2]).toBe(nil)
		t.expect(w.sent[3]).toBe(1)
		t.expect(B.banned(w.bans.dump()[B.key(1)], 100)).toBe(false)
		t.expect(w.bans.dump()[B.key(2)].by).toBe(400)
	end)
	t.test(
		"SAFE-10 scheduling requires reviewed cases, rank, typed production confirmation and unique targets",
		function()
			local w = fixture(2)
			local function schedule()
				return Wave.schedule(w, "q", 301, 100, "verified report", "LIVE", w.entries)
			end
			t.expect(Wave.schedule(w, "q", 302, 100, "reviewed", nil, w.entries)).toBe(false)
			w.channel = "prod"
			t.expect(Wave.schedule(w, "q", 301, 100, "reviewed", "", w.entries)).toBe(false)
			w.cases[2].confirmedBy = nil
			t.expect(schedule()).toBe(false)
			w.cases[2].confirmedBy = 302
			w.entries[3] = w.entries[1]
			t.expect(schedule()).toBe(false)
			w.entries[3] = nil
			t.expect(schedule()).toBe(true)
			t.expect(schedule()).toBe(false)
		end
	)
	t.test("SAFE-10 two workers, 120 confirmed, one overturned, bounded retries and 30-day retention", function()
		local w = fixture(120)
		t.expect(Wave.schedule(w, "q", 301, 110, "verified report", nil, w.entries)).toBe(true)
		t.expect(Wave.run(w, "q", "early")).toBe("early")
		w.t = 110
		local send = w.send
		w.send = function(cfg: any)
			local results = send(cfg)
			if #w.calls == 1 then
				w.racer = Wave.run(w, "q", "second") or "refused"
				w.cases[119].overturned = true
			end
			if results[2] and w.sent[2] < 4 then
				results[2] = false
			end
			if results[3] then
				results[3] = false
			end
			return results
		end
		local status, why = Wave.run(w, "q", "first")
		assert(status, why)
		t.expect(status).toBe("done")
		t.expect(w.racer).toBe("refused")
		t.expect(#w.calls).toBe(6)
		t.expect(w.sent[119]).toBe(nil)
		t.expect(w.bans.dump()[B.key(119)]).toBe(nil)
		for i = 1, 120 do
			if i == 119 then
				continue
			end
			t.expect(w.sent[i]).toBe(if i == 2 or i == 3 then 4 else 1)
			local rec = w.bans.dump()[B.key(i)]
			t.expect(B.banned(rec, w.t)).toBe(true)
			t.expect(#rec.history).toBe(1)
		end
		t.expect(w.audits["wave_q/3"]).toBe("failed")
		t.expect(w.audits["wave_q/2"]).toBe("banned")
		t.expect(w.audits["wave_q/119"]).toBe("skipped")
		for i, r in w.calls do
			t.expect(#r.config.UserIds <= 50).toBe(true)
			if i > 1 then
				t.expect(r.time - w.calls[i - 1].time >= 5).toBe(true)
			end
		end
		t.expect(w.calls[6].time - w.calls[5].time).toBe(20)
		t.expect(Wave.run(w, "q", "third")).toBe("done")
		t.expect(#w.calls).toBe(6)
		t.expect(Wave.prune(w.store, "q", w.t + 30 * 86400 - 1)).toBe(false)
		t.expect(Wave.prune(w.store, "q", w.t + 30 * 86400)).toBe(true)
		local row = w.store.dump().wave_q
		t.expect(row.counts.banned).toBe(118)
		t.expect(row.entries or row.by or row.results).toBe(nil)
	end)
	t.test("SAFE-10 Studio records only and unknown delivery is never retried blindly", function()
		for _, studio in { true, false } do
			local w = fixture(1)
			w.studio = studio
			local sends = 0
			w.send = function()
				sends += 1
				error("response lost")
			end
			t.expect(Wave.schedule(w, "q", 301, 100, "verified report", nil, w.entries)).toBe(true)
			t.expect(Wave.run(w, "q", "first")).toBe("done")
			t.expect(w.audits["wave_q/1"]).toBe(if studio then "recorded" else "uncertain")
			t.expect(sends).toBe(if studio then 0 else 1)
			t.expect(B.banned(w.bans.dump()[B.key(1)], w.t)).toBe(true)
		end
	end)
end
