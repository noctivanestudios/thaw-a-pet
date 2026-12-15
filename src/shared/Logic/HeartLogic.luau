--!strict
-- HP-01. All timestamps use the same monotonic server clock.
local HeartLogic = {}
HeartLogic.MAX = 3
HeartLogic.IMMUNITY = 1.25
HeartLogic.SAFE_DELAY = 8
HeartLogic.HEAL_INTERVAL = 4

export type State = { count: number, immuneUntil: number, healAt: number }
function HeartLogic.new(): State
	return { count = HeartLogic.MAX, immuneUntil = 0, healAt = math.huge }
end

function HeartLogic.danger(state: State, now: number)
	state.healAt = now + HeartLogic.SAFE_DELAY
end

function HeartLogic.hit(state: State, now: number): boolean
	HeartLogic.danger(state, now)
	if state.count <= 0 or now < state.immuneUntil then
		return false
	end
	state.count -= 1
	state.immuneUntil = if state.count > 0 then now + HeartLogic.IMMUNITY else 0
	return true
end

function HeartLogic.recover(state: State, now: number)
	if state.count > 0 and state.count < HeartLogic.MAX and now >= state.healAt then
		state.count += 1
		state.healAt = now + HeartLogic.HEAL_INTERVAL
	end
end

return HeartLogic
