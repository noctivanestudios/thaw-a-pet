--!strict
-- The player the engine specs act on (a helper module, not a spec). Codex audit 2026-12-05c #3: QA
-- `runTests(userId, ...)` ignored its userId and every engine spec took `Players:GetPlayers()[1]`, so in
-- a multi-client Studio session the specs could change another tester's profile, even one off the QA
-- allowlist. QA `runTests` now resolves its target (in the server, on the allowlist), runs one run at a
-- time, and sets the UserId on the folder it runs (attribute ATTRIBUTE); the specs ask `player()`.
-- A run without that attribute (TestRunner called directly, e.g. from execute_luau) gets the only
-- player in the server when exactly one is there and allowed; otherwise nil and the engine specs skip.

local QaTarget = {}

-- The attribute QA `runTests` sets on the folder it runs (ServerStorage.Tests or its subset copy).
QaTarget.ATTRIBUTE = "QaTarget"

-- Pure: the target among `players` (anything with a UserId): the one whose UserId is `target` when
-- given, else the only player when there is exactly one; nil when that one is not `allowed` (QA.allowed).
-- Never the first of several by default.
function QaTarget.pick(players: { any }, target: number?, allowed: (number) -> boolean): any?
	local p: any = nil
	if target ~= nil then
		for _, q in players do
			if q.UserId == target then
				p = q
				break
			end
		end
	elseif #players == 1 then
		p = players[1]
	end
	if p ~= nil and allowed(p.UserId) then
		return p
	end
	return nil
end

-- The player this run's engine specs change, or nil (they skip).
function QaTarget.player(): Player?
	local list = game:GetService("Players"):GetPlayers()
	if #list == 0 then
		return nil
	end
	local root = script.Parent
	local target = if root then root:GetAttribute(QaTarget.ATTRIBUTE) else nil
	local QA = require(game:GetService("ServerScriptService"):WaitForChild("Server").Systems.QA) :: any
	local studio = game:GetService("RunService"):IsStudio()
	return QaTarget.pick(list, if type(target) == "number" then target else nil, function(id: number): boolean
		return QA.allowed(studio, id)
	end)
end

-- Keep the requested order and fail closed if anyone left, was duplicated or lost access.
function QaTarget.resolve(players: { any }, ids: { number }, allowed: (number) -> boolean): { any }
	local out = {}
	for _, id in ids do
		local p = QaTarget.pick(players, id, allowed)
		if not p or table.find(out, p) then
			return {}
		end
		table.insert(out, p)
	end
	return out
end

function QaTarget.participants(): { Player }
	local first = QaTarget.player()
	if not first then
		return {}
	end
	local root = script.Parent
	local count = root:GetAttribute("QaTargetCount")
	if count == nil then
		return { first }
	end
	if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 16 then
		return {}
	end
	local ids = { first.UserId }
	for i = 2, count do
		local id = root:GetAttribute(`QaTarget{i}`)
		if type(id) ~= "number" then
			return {}
		end
		table.insert(ids, id)
	end
	local QA = require(game:GetService("ServerScriptService"):WaitForChild("Server").Systems.QA) :: any
	local studio = game:GetService("RunService"):IsStudio()
	return QaTarget.resolve(game:GetService("Players"):GetPlayers(), ids, function(id: number)
		return QA.allowed(studio, id)
	end)
end

return QaTarget
