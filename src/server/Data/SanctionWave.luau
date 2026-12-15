--!strict
-- SAFE-10. Server orchestrator. The adapter supplies a unique lease token per
-- invocation and explicit outcomes for individual platform requests. An unknown
-- outcome stays in review instead of sending a second potentially successful ban.
local Ban = require(script.Parent.BanLogic)
local Gate = require(script.Parent.AdminGate)
local Rbac = require(script.Parent.Rbac)
local S = require(script.Parent.Sanctions)
local Wave = {}
local function key(id: string): string
	assert(type(id) == "string" and #id <= 36 and id:match("^[%w_%-]+$"), "wave id")
	return "wave_" .. id
end
local function approved(p: any, by: number, e: any): boolean
	local c = p.case(e.u, e.case)
	if
		not c
		or c.confirmed ~= true
		or c.overturned
		or c.id ~= e.case
		or c.confirmedBy ~= e.confirmedBy
		or not Gate.userId(c.confirmedBy)
	then
		return false
	end
	local target = p.role(e.u)
	return Rbac.can(p.role(by), "place", "wave", by, e.u, target)
		and Rbac.can(p.role(c.confirmedBy), "place", "confirmCase", c.confirmedBy, e.u, target)
end

-- p.case and p.role are trusted, fail-closed server lookups. A lookup
-- outage throws and cannot be mistaken for a confirmed or overturned case.
function Wave.preview(p: any, id: string, actor: number, due: number, entries: any): any
	key(id)
	if
		not Gate.userId(actor)
		or not Gate.CHANNELS[p.channel]
		or not Rbac.can(p.role(actor), "place", "wave", actor, nil, nil)
		or type(due) ~= "number"
		or due % 1 ~= 0
		or due < p.now()
		or type(entries) ~= "table"
		or #entries < 1
		or #entries > 200
	then
		return nil
	end
	local seen: any = {}
	local rows: any = {}
	-- Reject malformed batches before any case lookups can yield.
	for i, e in entries do
		if
			type(i) ~= "number"
			or i % 1 ~= 0
			or i < 1
			or i > #entries
			or type(e) ~= "table"
			or not Gate.userId(e.u)
			or seen[e.u]
			or not S.config({ e.u }, e.dur, e.case, e.code, p.appeal)
		then
			return nil
		end
		seen[e.u] = true
	end
	for i = 1, #entries do
		if not entries[i] then
			return nil
		end
	end
	for i, e in entries do
		local c = p.case(e.u, e.case)
		local row =
			{ u = e.u, case = e.case, dur = e.dur, code = e.code, confirmedBy = if c then c.confirmedBy else nil }
		if (e.confirmedBy ~= nil and e.confirmedBy ~= row.confirmedBy) or not approved(p, actor, row) then
			return nil
		end
		rows[i] = row
	end
	for i = 1, #entries do
		if rows[i] == nil then
			return nil
		end
	end
	return rows
end

function Wave.prepare(p: any, id: string, actor: number, due: number, reason: string, typed: string?, entries: any): any
	if not Gate.commitOk(p.channel, reason, typed) then
		return nil
	end
	local rows = Wave.preview(p, id, actor, due, entries)
	if not rows then
		return nil
	end
	return { state = "scheduled", due = due, by = actor, reason = reason, entries = rows, results = {}, rev = 1 }
end

function Wave.schedule(
	p: any,
	id: string,
	actor: number,
	due: number,
	reason: string,
	typed: string?,
	entries: any
): boolean
	local proposed = Wave.prepare(p, id, actor, due, reason, typed, entries)
	if not proposed then
		return false
	end
	local created = false
	local ok = p.store.update(key(id), function(old: any): any
		created = old == nil
		return if created then proposed else nil
	end)
	return ok and created
end

local function process(p: any, id: string, token: string): string
	assert(type(p.studio) == "boolean", "unknown execution surface")
	local k = key(id)
	local ok, w = p.store.get(k)
	assert(ok and w, "wave unavailable")
	if w.state ~= "scheduled" and w.state ~= "running" then
		return w.state
	end
	if w.due > p.now() then
		return "early"
	end
	local function renew()
		assert(p.lease(k, token, 120), "lease unavailable")
	end
	renew()
	-- Revision fencing protects the result store if a suspended worker resumes.
	local function save()
		renew()
		local expected = w.rev
		local wrote = false
		local saved = p.store.update(k, function(old: any): any
			wrote = old ~= nil and old.rev == expected and (old.state == "scheduled" or old.state == "running")
			if not wrote then
				return nil
			end
			local value = table.clone(w)
			value.rev = expected + 1
			return value
		end)
		assert(saved and wrote, "wave changed")
		w.rev = expected + 1
	end
	w.state = "running"
	save()
	local function outcome(e: any): any
		return w.results[tostring(e.u)]
	end
	local function set(e: any, status: string)
		local prior = outcome(e)
		w.results[tostring(e.u)] = {
			status = status,
			attempts = (if prior then prior.attempts else 0) + (if status == "sending" then 1 else 0),
		}
	end
	-- Only cancel this wave's own local fallback. Never undo a later
	-- staff decision. Wave records refuse to replace active sanctions.
	local function withdraw(e: any)
		renew()
		local request = k .. "/" .. tostring(e.u)
		local now = p.now()
		local withdrawn = p.bans.update(Ban.key(e.u), function(old: any): any
			if not old or not Ban.banned(old, now) then
				return nil
			end
			local tail = old.history[#old.history]
			if not tail or tail.request ~= request then
				return nil
			end
			local rec = assert(Ban.unban(old, e.u, w.by, "Case approval withdrawn", now))
			rec.history[#rec.history].request = request .. "/withdraw"
			return rec
		end, e.u)
		assert(withdrawn, "withdrawal pending")
		set(e, "skipped")
	end
	for _, e in w.entries do
		local result = outcome(e)
		if result and (result.status == "sending" or result.status == "uncertain") then
			-- An interrupted platform call cannot safely be sent again. A
			-- withdrawal affects our fallback only. Keep the audit uncertain.
			if not approved(p, w.by, e) then
				withdraw(e)
			end
			set(e, "uncertain")
		end
	end
	for round = 1, 4 do
		local groups: any = {}
		for _, e in w.entries do
			local r = outcome(e)
			if not r or (r.status == "retry" and r.attempts < 4) then
				local group = tostring(e.dur) .. "_" .. e.code
				groups[group] = groups[group] or {}
				table.insert(groups[group], e)
			end
		end
		for _, group in groups do
			local longest = 0
			for _, e in group do
				longest = math.max(longest, #e.case)
			end
			local limit = math.min(50, math.floor((1000 - #group[1].code - 3) / (longest + 1)))
			for start = 1, #group, limit do
				if w.last then
					local delay = w.last + 5 * 2 ^ math.max(0, round - 2) - p.now()
					if delay > 0 then
						p.wait(delay)
					end
				end
				renew()
				local pending = {}
				for i = start, math.min(start + limit - 1, #group) do
					local e = group[i]
					if not approved(p, w.by, e) then
						withdraw(e)
						continue
					end
					local cfg = S.config({ e.u }, e.dur, e.case, e.code, p.appeal)
					assert(cfg, "ban config unavailable")
					renew()
					local snapshot, why = S.record(
						p.bans,
						e.u,
						w.by,
						cfg.DisplayReason,
						if e.dur == -1 then 0 else e.dur,
						p.now(),
						k .. "/" .. tostring(e.u),
						false,
						true
					)
					if not snapshot then
						if why == "existing ban" or why == "superseded" then
							set(e, "skipped")
							continue
						end
						error(why or "record unavailable")
					end
					table.insert(pending, e)
				end
				if not p.studio and #pending > 0 then
					for _, e in pending do
						set(e, "sending")
					end
					w.last = p.now()
					save()
					renew()
				end
				if p.beginBatch then
					p.beginBatch()
				end
				local ready, rejected = {}, {}
				local users, refs, batch = {}, {}, {}
				-- Earlier entries may have been overturned while later writes yielded.
				for _, e in pending do
					local current = false
					local checked = p.bans.update(Ban.key(e.u), function(old: any): any
						local tail = old and old.history[#old.history]
						current = tail ~= nil and tail.request == k .. "/" .. tostring(e.u) and Ban.banned(old, p.now())
						return nil
					end, e.u)
					assert(checked, "record check unavailable")
					if not current then
						set(e, "skipped")
						continue
					end
					if not approved(p, w.by, e) then
						withdraw(e)
						continue
					end
					if p.studio then
						set(e, "recorded")
						continue
					end
					table.insert(ready, e)
				end
				if #ready > 0 then
					-- The store checks yield. Fence the worker again, then require a
					-- non-yielding invalidation check against the adapter's current
					-- lease, case and local sanction cache immediately before handoff.
					renew()

					for _, e in ready do
						if p.dispatchable(k, token, e, k .. "/" .. tostring(e.u), w.by) == true then
							table.insert(batch, e)
							table.insert(users, e.u)
							table.insert(refs, e.case)
						else
							table.insert(rejected, e)
						end
					end
				end
				if #batch > 0 then
					local cfg = S.config(users, batch[1].dur, batch[1].case, batch[1].code, p.appeal)
					cfg.PrivateReason = table.concat(refs, ",") .. " | " .. batch[1].code
					assert(#cfg.PrivateReason <= 1000, "private reason")
					local sent, results = pcall(p.send, cfg)
					w.last = p.now()
					for _, e in batch do
						local result = if sent and type(results) == "table" then results[e.u] else nil
						set(
							e,
							if result == true
								then "banned"
								elseif result ~= false then "uncertain"
								elseif outcome(e).attempts >= 4 then "failed"
								else "retry"
						)
					end
				end
				for _, e in rejected do
					if not approved(p, w.by, e) then
						withdraw(e)
					elseif outcome(e).attempts < 4 then
						-- No platform call was made. Revalidate on the next bounded
						-- round, under the same idempotent local request.
						set(e, "retry")
					else
						withdraw(e)
						set(e, "review")
					end
				end
				save()
			end
		end
	end
	for _, e in w.entries do
		local result = outcome(e)
		assert(result and p.audit(k .. "/" .. tostring(e.u), e, result), "audit pending")
	end
	w.state = "done"
	w.ended = p.now()
	save()
	return "done"
end

function Wave.run(p: any, id: string, token: string): (string?, string?)
	assert(type(token) == "string" and #token > 0, "lease identity")
	local ok, value = pcall(process, p, id, token)
	if not ok then
		return nil, tostring(value)
	end
	return value, nil
end
function Wave.prune(store: any, id: string, now: number): boolean
	local done = false
	local ok = store.update(key(id), function(w: any): any
		done = false
		if not w or w.state ~= "done" or w.counts or now < w.ended + 30 * 86400 then
			return nil
		end
		local counts: any = {}
		for _, r in w.results do
			counts[r.status] = (counts[r.status] or 0) + 1
		end
		done = true
		return { state = "done", ended = w.ended, counts = counts, rev = w.rev + 1 }
	end)
	return done and ok
end
return Wave
