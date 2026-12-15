--!strict
-- ICE-06 shared biome blocks with reservation (GAME_SPEC R5, §4 Ice; spec rev 138). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau Ice06.spec`. Two stand-in players (plain tables) on one block's
-- reservation (Logic/ReserveLogic, the rules Systems/Ice runs):
--
-- ICE-06-AC1 (offline part): A takes the block, B is refused "reserved" (A may re-enter; a co-thaw helper
-- or a Core Ice tracer is left to the co-thaw rules); the name ring B sees names A, A's own chip keeps the
-- heat badge; 8 s without progress or a report releases it (an idle focus report renews it for at most
-- 120 s without progress; anyone's melt renews it); A leaving, dying, respawning or leaving the block's
-- zone releases it at the next sweep; a crack ends the block, not the reservation; once released, B
-- takes it. Density: one reservation per player keeps at least 20 shared blocks of a zone unheld at any
-- crowd of 10 to 16 players. The engine half (Systems/Ice with two players) is Ice06Engine.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ReserveLogic = require(Shared.Logic.ReserveLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any

-- two stand-in players
local A = { name = "Ann", id = 101 }
local B = { name = "Bo", id = 202 }

local function newHold(): any
	return { reservedBy = nil, lastProgress = 0, heatAt = 0, cracked = false }
end

-- what Systems/Ice does when a begin is taken (setReservation + the clocks)
local function take(hold: any, who: any, now: number)
	hold.reservedBy = who
	ReserveLogic.start(hold, now)
end

-- the holder as the server sees them at a sweep: present, alive, the same body, in the zone
local function here(): any
	return { present = true, alive = true, sameBody = true, away = false }
end

return function(t: any)
	t.test(
		"ICE-06-AC1 (pure) A reserves; B is refused 'reserved'; A re-enters; helpers go to the co-thaw rules",
		function()
			local hold = newHold()
			t.expect(ReserveLogic.refusal(hold, A)).toBe(nil) -- free: anyone may take it
			t.expect(ReserveLogic.refusal(hold, B)).toBe(nil)
			take(hold, A, 10)
			t.expect(ReserveLogic.refusal(hold, B)).toBe("reserved")
			t.expect(ReserveLogic.REASON).toBe("reserved")
			t.expect(ReserveLogic.refusal(hold, A)).toBe(nil) -- A re-enters its own reservation
			-- a co-thaw helper or Core Ice tracer is not refused here (CoThawLogic.joinRefusal decides)
			t.expect(ReserveLogic.refusal(hold, B, true)).toBe(nil)
			-- B's refusals change nothing
			t.expect(hold.reservedBy).toBe(A)
			t.expect(hold.lastProgress).toBe(10)
		end
	)

	t.test("ICE-06-AC1 (pure) the name ring B sees names A; A's own chip keeps the heat badge", function()
		local base = { cls = "Medium", holder = A.id, name = A.name, me = B.id, helpers = "" }
		t.expect(ReserveLogic.ring(base)).toBe("Medium: Ann is thawing")
		local own = table.clone(base)
		own.me = A.id
		t.expect(ReserveLogic.ring(own)).toBe(nil)
		local free = table.clone(base)
		free.holder = 0
		free.name = ""
		t.expect(ReserveLogic.ring(free)).toBe(nil)
		-- the name not replicated yet: a placeholder, never an empty name
		local early = table.clone(base)
		early.name = ""
		t.expect(ReserveLogic.ring(early)).toBe("Medium: Someone is thawing")
		-- rev 93 (R31, R12): helpers after the reserver, for everyone; a crowd names two and counts
		local helped = table.clone(base)
		helped.cls = "Titan"
		helped.helpers = "Bo, Cy"
		t.expect(ReserveLogic.ring(helped)).toBe("Titan: Ann + Bo, Cy")
		local core = { cls = "Core", holder = 0, name = "", me = B.id, helpers = "Ann, Bo, Cy, Di, Ed" }
		t.expect(ReserveLogic.ring(core)).toBe("Core: Ann, Bo +3")
	end)

	t.test("ICE-06-AC1 (pure) 8 s without progress or a report releases it; reports and melt renew it", function()
		local hold = newHold()
		take(hold, A, 0)
		t.expect(ReserveLogic.TIMEOUT).toBe(8)
		t.expect(ReserveLogic.verdict(hold, 7.9, here())).toBe(nil)
		t.expect(ReserveLogic.verdict(hold, 8.01, here())).toBe("idle")
		-- A in Thaw focus reports every 2 s while idle: the timeout runs from the last report
		ReserveLogic.renew(hold, 6)
		t.expect(ReserveLogic.verdict(hold, 13.9, here())).toBe(nil)
		t.expect(ReserveLogic.verdict(hold, 14.01, here())).toBe("idle")
		-- ... but only for HOLD_MAX s without progress (rev 24): a block is never held forever
		t.expect(ReserveLogic.HOLD_MAX).toBe(120)
		ReserveLogic.renew(hold, 119)
		t.expect(hold.lastProgress).toBe(119)
		ReserveLogic.renew(hold, 121)
		t.expect(hold.lastProgress).toBe(119)
		t.expect(ReserveLogic.verdict(hold, 127.1, here())).toBe("idle")
		-- melt by anyone on the block (A, or a co-thaw helper B) restarts both clocks
		ReserveLogic.progress(hold, 125)
		t.expect(hold.heatAt).toBe(125)
		t.expect(ReserveLogic.verdict(hold, 132.9, here())).toBe(nil)
		ReserveLogic.renew(hold, 200)
		t.expect(hold.lastProgress).toBe(200)
		-- the server passes its own timeout (Systems/Ice RESERVE_TIMEOUT)
		t.expect(ReserveLogic.verdict(hold, 203, here(), 2)).toBe("idle")
		-- a stand-in holder the server cannot see: only the timeout applies
		t.expect(ReserveLogic.verdict(hold, 207, nil)).toBe(nil)
		t.expect(ReserveLogic.verdict(hold, 208.5, nil)).toBe("idle")
	end)

	t.test("ICE-06 (pure) A leaving, dying, respawning or leaving the zone releases it at once", function()
		local hold = newHold()
		take(hold, A, 0)
		local function seen(over: { [string]: boolean }): any
			local s = here()
			for k, v in over do
				s[k] = v
			end
			return s
		end
		t.expect(ReserveLogic.verdict(hold, 1, seen({}))).toBe(nil)
		t.expect(ReserveLogic.verdict(hold, 1, seen({ present = false }))).toBe("left")
		t.expect(ReserveLogic.verdict(hold, 1, seen({ alive = false }))).toBe("died")
		t.expect(ReserveLogic.verdict(hold, 1, seen({ sameBody = false }))).toBe("respawned")
		t.expect(ReserveLogic.verdict(hold, 1, seen({ away = true }))).toBe("zone")
		-- the first reason wins (a player who left has no body either)
		t.expect(ReserveLogic.verdict(hold, 1, seen({ present = false, alive = false, away = true }))).toBe("left")
		t.expect(ReserveLogic.verdict(hold, 1, seen({ alive = false, sameBody = false }))).toBe("died")
		-- nobody holds it: nothing to release
		local free = newHold()
		t.expect(ReserveLogic.verdict(free, 99, seen({ present = false }))).toBe(nil)
	end)

	t.test("ICE-06 review (pure) helpers and Core Ice tracers leave for the holder's reasons (presence)", function()
		-- review 2026-12-08 low 4: Systems/Ice's sweep drops a co-thaw helper or a Core Ice tracer who left,
		-- died (Health 0 or no character), respawned or is out of the block's zone, as it releases a holder
		local function seen(over: { [string]: boolean }): any
			local s = here()
			for k, v in over do
				s[k] = v
			end
			return s
		end
		t.expect(ReserveLogic.presence(here())).toBe(nil)
		t.expect(ReserveLogic.presence(seen({ present = false }))).toBe("left")
		t.expect(ReserveLogic.presence(seen({ alive = false }))).toBe("died")
		t.expect(ReserveLogic.presence(seen({ sameBody = false }))).toBe("respawned")
		t.expect(ReserveLogic.presence(seen({ away = true }))).toBe("zone")
		-- the same order as the holder's verdict, which reads it
		local cases: { { [string]: boolean } } = {
			{ present = false, alive = false },
			{ alive = false, sameBody = false, away = true },
			{ sameBody = false, away = true },
		}
		for _, over in cases do
			local hold = newHold()
			take(hold, A, 0)
			t.expect(ReserveLogic.verdict(hold, 1, seen(over))).toBe(ReserveLogic.presence(seen(over)))
		end
		-- a Core Ice block stands in the lobby (no zone): its tracers are never away
		t.expect(ReserveLogic.away(nil, "birch", false, false)).toBe(false)
	end)

	t.test("ICE-06 (pure) out of the zone: another zone or the lobby and beyond the keep reach", function()
		-- in the block's zone, or within the keep reach (tracing from the zone's edge): never away
		t.expect(ReserveLogic.away("birch", "birch", false, false)).toBe(false)
		t.expect(ReserveLogic.away("birch", "pine", false, true)).toBe(false)
		t.expect(ReserveLogic.away("birch", nil, true, true)).toBe(false)
		-- another zone or the lobby, beyond reach: away
		t.expect(ReserveLogic.away("birch", "pine", false, false)).toBe(true)
		t.expect(ReserveLogic.away("birch", nil, true, false)).toBe(true)
		-- a border passage (no zone, not the lobby): the 8 s rule decides, not this one
		t.expect(ReserveLogic.away("birch", nil, false, false)).toBe(false)
		-- ice in no zone (e.g. a QA block at the base): never away this way
		t.expect(ReserveLogic.away(nil, "birch", false, false)).toBe(false)
	end)

	t.test("ICE-06 (pure) a crack ends the block, not the reservation; once released, B takes it", function()
		local hold = newHold()
		take(hold, A, 0)
		hold.cracked = true
		-- no release verdict on a cracked block (it goes after its linger); nobody may begin it
		t.expect(ReserveLogic.verdict(hold, 60, { present = false, alive = false, sameBody = false, away = true }))
			.toBe(nil)
		t.expect(ReserveLogic.refusal(hold, A)).toBe("stale")
		t.expect(ReserveLogic.refusal(hold, B)).toBe("stale")
		-- a released block (the server clears the holder): B takes it, A is now the one refused
		local other = newHold()
		take(other, A, 0)
		t.expect(ReserveLogic.verdict(other, 9, here())).toBe("idle")
		other.reservedBy = nil
		t.expect(ReserveLogic.refusal(other, B)).toBe(nil)
		take(other, B, 9)
		t.expect(ReserveLogic.refusal(other, A)).toBe("reserved")
		t.expect(ReserveLogic.ring({ cls = "Small", holder = B.id, name = B.name, me = A.id, helpers = "" }))
			.toBe("Small: Bo is thawing")
	end)

	t.test("ICE-06 density: one reservation per player leaves at least 20 blocks of a zone free", function()
		t.expect(IceSpawnLogic.PER_ZONE).toBe(30)
		for n = 0, 16 do
			local floor = ReserveLogic.freeFloor(n)
			t.expect(floor).toBe(IceSpawnLogic.slotsFor(n) - n)
			t.expect(floor >= 20).toBe(true)
		end
		t.expect(ReserveLogic.freeFloor(0)).toBe(30)
		t.expect(ReserveLogic.freeFloor(2)).toBe(28) -- the AC's two players
		t.expect(ReserveLogic.freeFloor(10)).toBe(20)
		-- rev 112 crowd slots: each player above 10 brings a slot, so the floor holds at 20 up to 16
		t.expect(ReserveLogic.freeFloor(13)).toBe(20)
		t.expect(ReserveLogic.freeFloor(16)).toBe(20)
		t.expect(IceSpawnLogic.slotsFor(16)).toBe(36)
		-- malformed counts read as an empty zone
		t.expect(ReserveLogic.freeFloor(0 / 0)).toBe(30)
		t.expect(ReserveLogic.freeFloor(-3)).toBe(30)
	end)
end
