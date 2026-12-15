--!strict
-- AUD-01 hooks (Hooks agent, 2026-12-05): other players' beams (Logic/BeamSyncLogic: the relay's
-- payload, its rate and stale rules, the client's draw and hear choice: at most 3 other beams audible
-- at 25 %, AUD-01-AC2) and the event theme (Config/FeedbackBank.music.events, FeedbackLogic.eventMusic).
-- Pure: runs under Lune (tools/sim/run_specs.luau Aud01.spec). The engine half (relay -> clients,
-- sounds in the SFX group) is in the AUD-01 Studio checklist (docs/notes/AUD-01.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BeamSyncLogic = require(Shared.Logic.BeamSyncLogic) :: any
local FeedbackBank = require(Shared.Config.FeedbackBank) :: any
local FeedbackLogic = require(Shared.Logic.FeedbackLogic) :: any
local SoundBank = require(Shared.Config.SoundBank) :: any
local Trace = require(Shared.Config.Trace) :: any

-- a mixed payload as a client would receive it
local function P(...: any): { any }
	return { ... }
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	t.test("AUD-01 relay: the beam spot is the last accepted sample; a lift or no sample turns it off", function()
		local u, v = BeamSyncLogic.lastPoint({ 0.1, 0.2, Trace.START, 0.5, -0.25, 0.016 })
		t.expect(u).toBe(0.5)
		t.expect(v).toBe(-0.25)
		t.expect((BeamSyncLogic.lastPoint({ 0.5, 0.5, 0.016, 0, 0, Trace.LIFT }))).toBe(nil)
		t.expect((BeamSyncLogic.lastPoint({}))).toBe(nil)
		t.expect((BeamSyncLogic.lastPoint({ 1, 2 }))).toBe(nil)
		-- rounded to 0.01 face units and clamped to the sample range
		local q = BeamSyncLogic.quantize(1.23456)
		t.expect(math.abs(q - 1.23) < 1e-9).toBe(true)
		t.expect(BeamSyncLogic.quantize(9)).toBe(math.floor(Trace.MAX_COORD / 0.01 + 0.5) * 0.01)
		t.expect(BeamSyncLogic.quantize(0 / 0)).toBe(0)
	end)

	t.test(
		"AUD-01 relay: only changes are sent; stale beams go off once; players with no beam are forgotten",
		function()
			local states = {}
			local s = BeamSyncLogic.newState()
			states[101] = s
			BeamSyncLogic.report(s, "blockA", { 0.5, 0.5, 0.02 }, true, 10)
			local out = BeamSyncLogic.collect(states, 10.05, {})
			t.expect(#out).toBe(BeamSyncLogic.STRIDE)
			t.expect(out[1]).toBe(101)
			t.expect(out[2]).toBe("blockA")
			t.expect(out[5]).toBe(1)
			-- nothing new: nothing sent
			t.expect(#BeamSyncLogic.collect(states, 10.1, {})).toBe(0)
			-- a report at the same spot: nothing sent; a moved spot: sent
			BeamSyncLogic.report(s, "blockA", { 0.5, 0.5, 0.02 }, true, 10.15)
			t.expect(#BeamSyncLogic.collect(states, 10.2, {})).toBe(0)
			BeamSyncLogic.report(s, "blockA", { 0.6, 0.5, 0.02 }, false, 10.25)
			local moved = BeamSyncLogic.collect(states, 10.3, {})
			t.expect(#moved).toBe(BeamSyncLogic.STRIDE)
			t.expect(moved[5]).toBe(0)
			-- no report for longer than STALE: one "off", then the player is forgotten
			local off = BeamSyncLogic.collect(states, 10.25 + BeamSyncLogic.STALE + 0.01, {})
			t.expect(#off).toBe(BeamSyncLogic.STRIDE)
			t.expect(off[2]).toBe("")
			t.expect(states[101]).toBe(nil)
			t.expect(#BeamSyncLogic.collect(states, 20, {})).toBe(0)
			-- a lift sends "off" at once
			local s2 = BeamSyncLogic.newState()
			states[202] = s2
			BeamSyncLogic.report(s2, "blockB", { 0, 1, 0.02 }, true, 30)
			BeamSyncLogic.collect(states, 30.05, {})
			BeamSyncLogic.report(s2, "blockB", { 0, 1, 0.02, 0, 0, Trace.LIFT }, false, 30.1)
			local lifted = BeamSyncLogic.collect(states, 30.15, {})
			t.expect(lifted[2]).toBe("")
			-- an over-long id is never relayed
			local s3 = BeamSyncLogic.newState()
			states[303] = s3
			BeamSyncLogic.report(s3, string.rep("x", BeamSyncLogic.ID_MAX + 1), { 0, 0, 0.02 }, true, 40)
			t.expect(#BeamSyncLogic.collect(states, 40.05, {})).toBe(0)
		end
	)

	t.test("AUD-01 relay: 10 beams split into events of at most BATCH beams, each well under 1000 bytes", function()
		local states = {}
		for i = 1, 10 do
			local s = BeamSyncLogic.newState()
			states[1000000000 + i] = s
			-- the longest block id a client may trace (Ice.MAX_BLOCK_ID)
			BeamSyncLogic.report(s, string.rep("p", BeamSyncLogic.ID_MAX), { -2.5, 2.5, 0.02 }, true, 1)
		end
		local flat = BeamSyncLogic.collect(states, 1.05, {})
		t.expect(#flat).toBe(10 * BeamSyncLogic.STRIDE)
		local chunks = BeamSyncLogic.chunks(flat)
		t.expect(#chunks).toBe(math.ceil(10 / BeamSyncLogic.BATCH))
		local beams = 0
		for _, c in chunks do
			t.expect(#c <= BeamSyncLogic.STRIDE * BeamSyncLogic.BATCH).toBe(true)
			-- rough upper bound of the encoded size: 9 bytes a number, the string plus 4, 4 per value
			local bytes = 0
			for _, v in c do
				bytes += 4 + (if type(v) == "string" then #v + 4 else 9)
			end
			t.expect(bytes < 600).toBe(true)
			beams += #BeamSyncLogic.read(c)
		end
		t.expect(beams).toBe(10)
		-- the relay's rate is its own: at most HZ ticks a second, whatever the clients send
		t.expect(BeamSyncLogic.HZ <= 10).toBe(true)
	end)

	t.test("AUD-01 client: a forged or broken BeamSync payload is skipped, never an error", function()
		t.expect(#BeamSyncLogic.read(nil)).toBe(0)
		t.expect(#BeamSyncLogic.read("x")).toBe(0)
		t.expect(#BeamSyncLogic.read(P(-5, "a", 0, 0, 1))).toBe(0)
		t.expect(#BeamSyncLogic.read(P(1.5, "a", 0, 0, 1))).toBe(0)
		t.expect(#BeamSyncLogic.read(P(7, 12, 0, 0, 1))).toBe(0)
		t.expect(#BeamSyncLogic.read(P(7, "a", 0 / 0, 0, 1))).toBe(0)
		t.expect(#BeamSyncLogic.read(P(7, string.rep("a", 200), 0, 0, 1))).toBe(0)
		local ok = BeamSyncLogic.read(P(7, "a", 99, -99, 1, 8, "", 0, 0, 0))
		t.expect(#ok).toBe(2)
		t.expect(ok[1].u).toBe(Trace.MAX_COORD)
		t.expect(ok[1].v).toBe(-Trace.MAX_COORD)
		t.expect(ok[1].hot).toBe(true)
		t.expect(ok[2].id).toBe("")
		-- more than BATCH beams in one event: the rest is ignored
		local big: { any } = {}
		for i = 1, 10 do
			for _, v in P(i, "b", 0, 0, 1) do
				table.insert(big, v)
			end
		end
		t.expect(#BeamSyncLogic.read(big)).toBe(BeamSyncLogic.BATCH)
	end)

	t.test("AUD-01-AC2 choice: 10 beams -> nearest 9 drawn, at most 3 heard (hot, in range), at 25 %", function()
		local dists, hot = {}, {}
		for i = 1, 10 do
			dists[i] = i * 5 -- 5 .. 50 studs
			hot[i] = true
		end
		local drawn, audible = BeamSyncLogic.pick(dists, hot)
		t.expect(count(drawn)).toBe(BeamSyncLogic.MAX_DRAWN)
		t.expect(drawn[10]).toBe(nil)
		t.expect(count(audible)).toBe(3)
		t.expect(audible[1] and audible[2] and audible[3]).toBe(true)
		t.expect(BeamSyncLogic.MAX_AUDIBLE).toBe(3)
		t.expect(BeamSyncLogic.VOLUME).toBe(0.25)
		-- beams that do not melt are drawn but silent; the next hot ones are heard instead
		hot[1], hot[2] = false, false
		local _, heard = BeamSyncLogic.pick(dists, hot)
		t.expect(heard[1]).toBe(nil)
		t.expect(heard[3] and heard[4] and heard[5]).toBe(true)
		t.expect(count(heard)).toBe(3)
		-- out of hearing range: drawn, not heard; out of draw range: neither
		local far, farHot =
			{ [1] = BeamSyncLogic.HEAR_RANGE + 1, [2] = BeamSyncLogic.DRAW_RANGE + 1 }, { [1] = true, [2] = true }
		local d2, a2 = BeamSyncLogic.pick(far, farHot)
		t.expect(d2[1]).toBe(true)
		t.expect(a2[1]).toBe(nil)
		t.expect(d2[2]).toBe(nil)
		-- the sizzle the others use is the thaw's proven loop
		t.expect(SoundBank.thaw_sizzle.looped).toBe(true)
		-- the drawn spot eases toward updates: never overshoots, a long frame lands
		t.expect(BeamSyncLogic.follow(0)).toBe(0)
		t.expect(BeamSyncLogic.follow(1 / 60) > 0 and BeamSyncLogic.follow(1 / 60) < 1).toBe(true)
		t.expect(BeamSyncLogic.follow(1) > 0.99).toBe(true)
	end)

	t.test(
		"AUD-01 event theme: Core Ice and comets name a looped Music role; live events win where they play",
		function()
			local M = FeedbackBank.music
			for _, kind in { "coreIce", "comet" } do
				local role = M.events[kind]
				t.expect(type(role)).toBe("string")
				local entry = SoundBank[role]
				t.expect(entry ~= nil).toBe(true)
				t.expect(entry.looped).toBe(true)
				t.expect(table.find(M.eventOrder, kind) ~= nil).toBe(true)
				-- not one of the area tracks (the event must sound different)
				for _, areaRole in M.tracks do
					t.expect(areaRole ~= role).toBe(true)
				end
			end
			local events = { coreIce = "m_core", comet = "m_comet" }
			local order = { "coreIce", "comet" }
			local all = function(_: string): boolean
				return true
			end
			local none = function(_: string): boolean
				return false
			end
			t.expect(FeedbackLogic.eventMusic(events, order, {}, "hub", all)).toBe(nil)
			t.expect(FeedbackLogic.eventMusic(events, order, { coreIce = "hub" }, "hub", all)).toBe("m_core")
			t.expect(FeedbackLogic.eventMusic(events, order, { coreIce = "hub" }, "birch", all)).toBe(nil)
			t.expect(FeedbackLogic.eventMusic(events, order, { comet = true }, "birch", all)).toBe("m_comet")
			t.expect(FeedbackLogic.eventMusic(events, order, { comet = true, coreIce = true }, "pine", all))
				.toBe("m_core")
			t.expect(FeedbackLogic.eventMusic(events, order, { coreIce = false }, "hub", all)).toBe(nil)
			-- an unproven track changes nothing (the area music keeps playing)
			t.expect(FeedbackLogic.eventMusic(events, order, { comet = true }, "birch", none)).toBe(nil)
		end
	)
end
