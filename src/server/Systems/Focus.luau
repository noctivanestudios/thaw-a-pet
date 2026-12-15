--!strict
-- Extra replication foci (CAT-03-AC4: a re-frozen block is a replication focus for its owner while it
-- lasts, so streaming keeps its area loaded however far they walk). Player:AddReplicationFocus and
-- RemoveReplicationFocus (server only; no effect without StreamingEnabled) have no getter, so every
-- add and remove goes through this seam, which records the parts that are a focus now: `of(player)`
-- and `count()` let tests prove a focus is added, removed and never leaks.
--
-- A focus ends when its part leaves the DataModel (Destroy: a thawed or cracked block after its linger,
-- an expired one, the owner's blocks when they leave) or its player leaves (Players.PlayerRemoving,
-- `drop`); `remove` ends it at once. Ending twice is harmless.

local Players = game:GetService("Players")

local Focus = {}

type Entry = { conns: { RBXScriptConnection } }

local held: { [Player]: { [BasePart]: Entry } } = {}

-- Ends the focus `part` gives `player` (no-op when it is not one); true when it was.
function Focus.remove(player: Player, part: BasePart): boolean
	local mine = held[player]
	local entry = mine and mine[part]
	if not mine or not entry then
		return false
	end
	mine[part] = nil
	if next(mine) == nil then
		held[player] = nil
	end
	for _, c in entry.conns do
		c:Disconnect()
	end
	-- a player who is leaving (or gone) has nothing left to stream: the engine call may refuse it
	pcall(function()
		player:RemoveReplicationFocus(part)
	end)
	return true
end

-- Makes `part` a replication focus for `player` until it leaves the DataModel or the player leaves;
-- true when it is one (also when it already was), false when the engine refused it.
function Focus.add(player: Player, part: BasePart): boolean
	local mine = held[player]
	if mine and mine[part] then
		return true
	end
	if player.Parent ~= Players then
		return false
	end
	local ok = pcall(function()
		player:AddReplicationFocus(part)
	end)
	if not ok then
		return false
	end
	local entry: Entry = { conns = {} }
	local function gone()
		Focus.remove(player, part)
	end
	table.insert(entry.conns, part.Destroying:Connect(gone))
	table.insert(
		entry.conns,
		part.AncestryChanged:Connect(function()
			if not part:IsDescendantOf(game) then
				gone()
			end
		end)
	)
	local list: { [BasePart]: Entry } = mine or {}
	list[part] = entry
	held[player] = list
	return true
end

-- Ends every focus of a player (they left).
function Focus.drop(player: Player)
	local mine = held[player]
	if not mine then
		return
	end
	local parts: { BasePart } = {}
	for part in mine do
		table.insert(parts, part)
	end
	for _, part in parts do
		Focus.remove(player, part)
	end
end

-- The parts that are a replication focus for `player` now (QA, tests).
function Focus.of(player: Player): { BasePart }
	local out: { BasePart } = {}
	local mine = held[player]
	if mine then
		for part in mine do
			table.insert(out, part)
		end
	end
	return out
end

-- How many foci are held for all players together (tests: back to where it was, never leaks).
function Focus.count(): number
	local n = 0
	for _, mine in held do
		for _ in mine do
			n += 1
		end
	end
	return n
end

local started = false
function Focus.start()
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(Focus.drop)
end

return Focus
