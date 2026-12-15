--!strict
-- The client's mirror of the synced profile state (Controllers/ProfileController). Every StateSync
-- (and the GetProfile snapshot) is the whole `Sync.snapshot`, so the mirror takes it as it is: a key
-- the server no longer sends is gone, not kept from an older snapshot. Studio round 5: after the
-- Sure-foot follower was stored the server sent no `slickAccel`, but a merge kept the client's 40 until
-- a rejoin (the same held for `vipDaily`, `festivalUntil` and `huddles`).
--
-- Pure: no Instances, no services.

local StateMirror = {}

-- Makes `mirror` equal to `state` (shallow, in place: readers that hold the table see the change).
-- Returns false and changes nothing when `state` is not a table.
function StateMirror.apply(mirror: { [string]: any }, state: any): boolean
	if type(state) ~= "table" then
		return false
	end
	for k in mirror do
		if state[k] == nil then
			mirror[k] = nil
		end
	end
	for k, v in state do
		if type(k) == "string" then
			mirror[k] = v
		end
	end
	return true
end

return StateMirror
