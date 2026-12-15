--!strict
-- Pure helpers for world markers the player must find: the re-frozen block's countdown text (rev 27).
-- No off-screen arrow, to a re-frozen block or to the live runner (owner, rev 45 and again 2026-12-04;
-- the runner's edge arrow and its helper went in 22c4063 and the Codex audit follow-up; Escape.spec
-- checks the live CatchController draws none).

local MarkerLogic = {}

-- "1:23" for 83.4 s (rounded up, never below 0:00).
function MarkerLogic.countdown(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-6))
	return string.format("%d:%02d", s // 60, s % 60)
end

return MarkerLogic
