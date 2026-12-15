--!strict
-- Client mirror of the player's profile (read-only view; the server owns every value). Listens to
-- StateSync / PetsSync from init() on, queues what arrives before the first snapshot, then applies
-- the snapshot and replays the queue in start(). Other controllers read `state` / `pets` and
-- subscribe with onChanged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local StateMirror = require(ReplicatedStorage.Shared.Logic.StateMirror)

local ProfileController = {}
ProfileController.order = 0

ProfileController.state = {} :: { [string]: any }
ProfileController.pets = {} :: { [string]: any }
-- rev 50: pet uid -> its server-filtered nickname (PetsSync "names"); the only nickname text to show
ProfileController.names = {} :: { [string]: string }
-- rev 55 (TAL-01, SKL-01): pet uid -> its bonus line from the server (PetsSync "bonus"; Logic/BonusText)
ProfileController.bonus = {} :: { [string]: any }

local listeners: { (what: string) -> () } = {}
local ready = false
local queue: { { kind: string, a: any, b: any } } = {}

local function emit(what: string)
	for _, fn in listeners do
		task.spawn(fn, what)
	end
end

-- Every state message is the server's whole snapshot: a key it no longer sends is cleared (Logic/StateMirror)
local function applyState(state: any)
	if StateMirror.apply(ProfileController.state, state) then
		emit("state")
	end
end

local function applyPets(op: any, payload: any)
	local pets = ProfileController.pets
	if op == "full" and type(payload) == "table" then
		table.clear(pets)
		for id, rec in payload do
			pets[id] = rec
		end
	elseif (op == "add" or op == "update") and type(payload) == "table" and type(payload.id) == "string" then
		pets[payload.id] = payload
	elseif op == "remove" and type(payload) == "string" then
		pets[payload] = nil
	elseif op == "removeMany" and type(payload) == "table" then
		for _, id in payload do
			if type(id) == "string" then
				pets[id] = nil
			end
		end
	elseif op == "bonus" and type(payload) == "table" then
		-- rev 55: pet uid -> its bonus line (BonusLogic.Line: k, v, st) or false (no line any more)
		local bonus = ProfileController.bonus
		for id, line in payload do
			if type(id) ~= "string" then
				continue
			elseif type(line) == "table" and type(line.k) == "string" and type(line.v) == "number" then
				bonus[id] = line
			else
				bonus[id] = nil
			end
		end
	elseif op == "names" and type(payload) == "table" then
		local names = ProfileController.names
		for id, name in payload do
			if type(id) ~= "string" then
				continue
			elseif type(name) == "string" and name ~= "" then
				names[id] = name
			else
				names[id] = nil
			end
		end
	else
		return
	end
	emit("pets")
end

function ProfileController.onChanged(fn: (what: string) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

function ProfileController.init()
	Net.event("StateSync").OnClientEvent:Connect(function(state)
		if ready then
			applyState(state)
		else
			table.insert(queue, { kind = "state", a = state, b = nil })
		end
	end)
	Net.event("PetsSync").OnClientEvent:Connect(function(op, payload)
		if ready then
			applyPets(op, payload)
		else
			table.insert(queue, { kind = "pets", a = op, b = payload })
		end
	end)
end

-- `snapshot` = GetProfile result: { state = {...}, pets = { [id] = record } }.
function ProfileController.start(snapshot: { [string]: any })
	applyState(snapshot.state)
	applyPets("full", snapshot.pets or {})
	ready = true
	for _, e in queue do
		if e.kind == "state" then
			applyState(e.a)
		else
			applyPets(e.a, e.b)
		end
	end
	table.clear(queue)
end

return ProfileController
