--!strict
-- One client session. Reading a category and seeing a transient notice are independent.
local RewardQueue = {}
export type Notice = { text: string, icon: string }
export type State = { pending: { Notice }, unseen: { [string]: boolean } }

function RewardQueue.new(): State
	return { pending = {}, unseen = {} }
end

function RewardQueue.push(state: State, text: string, icon: string, section: string?)
	if section then
		state.unseen[section] = true
	end
	table.insert(state.pending, { text = text, icon = icon })
end

function RewardQueue.seen(state: State, section: string)
	state.unseen[section] = nil
end

function RewardQueue.styleNew(state: State): boolean
	local unseen = state.unseen
	return unseen.titles == true or unseen.beams == true or unseen.decor == true
end

-- A catch card, panel or priority warning can cut the display short. In that case
-- leave this notice first in line. A late completion must not eat a subsequent grant.
function RewardQueue.finish(state: State, notice: Notice, visibleSeconds: number): boolean
	if state.pending[1] ~= notice or visibleSeconds < 2.8 then
		return false
	end
	table.remove(state.pending, 1)
	return true
end

return RewardQueue
