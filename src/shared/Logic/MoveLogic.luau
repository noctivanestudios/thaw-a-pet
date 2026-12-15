--!strict
-- The movement budget behind the server's movement check (GAME_SPEC R21, rev 40; Codex audit
-- 2026-12-04 finding 1.2). Pure rules: no Instances, no services; Systems/Movement samples every
-- character with them and the tests call them with plain numbers.
--
-- Every character has a budget of horizontal studs. Time refills it at walk speed x SLACK per
-- second, and it holds at most HOLD seconds of refill plus EXTRA studs (`cap`). Each server sample
-- spends the character's horizontal move since the previous sample. Below zero the budget is
-- overdrawn: checks fail until time has refilled it. The old rule renewed 4 studs of slack on every
-- check, so at 10 Hz about 61 studs/s still counted.
--
-- Honest play never overdraws: the refill is 30 % above the walk speed (jumps keep the walk speed
-- sideways), and the cap absorbs jitter and a connection that stalls for up to about 2 s and then
-- catches up in one jump. A speed hack drains it: at 2x the walk speed the budget falls by
-- 0.7 x walk speed per second and runs out after about 3 s.

local MoveLogic = {}

MoveLogic.SLACK = 1.3 -- refill: walk speed x SLACK studs per second
MoveLogic.HOLD = 1.5 -- seconds of refill the budget holds at most
MoveLogic.EXTRA = 4 -- studs on top of that (a step, rounding)

-- The most the budget holds at this walk speed.
function MoveLogic.cap(walk: number): number
	return math.max(0, walk) * MoveLogic.SLACK * MoveLogic.HOLD + MoveLogic.EXTRA
end

-- The budget after one sample. `left`: the budget before it; `walk`: studs/s; `dt`: seconds since
-- the previous sample; `move`: horizontal studs moved since then. Never above `cap`; below zero it
-- is overdrawn. A move that is not a finite number overdraws by a full cap.
function MoveLogic.spend(left: number, walk: number, dt: number, move: number): number
	local cap = MoveLogic.cap(walk)
	if move ~= move or move == math.huge or move < 0 then
		return math.min(left, 0) - cap
	end
	local refill = math.max(0, walk) * MoveLogic.SLACK * math.max(0, dt)
	return math.min(cap, left + refill - move)
end

-- Whether a check passes with this budget.
function MoveLogic.ok(left: number): boolean
	return left >= 0
end

return MoveLogic
