-- Two muted scratch mock clients. Prepend local side = 1 or 2, then run after
-- placing them on clear sides of the same Core. Prepend local eventKind
-- = "great" for the Heartwood or omit it for Core. This drives the existing Studio
-- pointer hook only. No remote calls, grants, server edits or clock overrides.
assert(game:GetService("RunService"):IsStudio() and game.PlaceId == 0 and game.GameId == 0)
local kind = eventKind or "core"
assert(kind == "core" or kind == "great")
local slot = side
assert(slot == 1 or slot == 2)
local player = game.Players.LocalPlayer
local qa = player.PlayerScripts:FindFirstChild("BeamQA")
assert(qa)
local part
for _, b in game:GetService("CollectionService"):GetTagged("IceBlock") do
	if b:GetAttribute("Kind") == kind then
		part = b
		break
	end
end
assert(part and qa:Invoke("enter", part:GetAttribute("BlockId")), "no accessible " .. kind)
local render = game:GetService("RunService").RenderStepped
local spot = require(game.ReplicatedStorage.Shared.Config.Trace).SPOT
local function run()
	local deadline = os.clock() + (if kind == "great" then 600 else 300)
	local retries = {}
	local last = 0
	while part.Parent and os.clock() < deadline do
		local state = qa:Invoke("state")
		if not state.focus or state.complete then
			break
		end
		if not state.confirmed or not state.settled or not state.need then
			task.wait(0.1)
			continue
		end
		local seams = qa:Invoke("seams")
		if not seams then
			break
		end
		local key, best, cost
		for i, l in seams do
			if not l.closed and not l.held then
				local id = state.layer * 100 + i
				local score = (retries[id] or 0) * 2 + (if i % 2 == slot % 2 then 0 else 1)
				if not cost or score < cost then
					key, best, cost = id, l, score
				end
			end
		end
		if not key then
			task.wait(0.12)
			continue
		end
		if last ~= state.layer then
			print(kind, "pair", slot, "phase", state.layer, workspace:GetServerTimeNow(), state.need)
			last = state.layer
		end
		retries[key] = (retries[key] or 0) + 1
		local points, segments = best.points, {}
		local total = 0
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			local length = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
			if length > 0 then
				table.insert(segments, { a, b, total, length })
				total += length
			end
		end
		local distance = 0
		for _, seg in segments do
			while distance < seg[3] + seg[4] do
				local a, b = seg[1], seg[2]
				local u = (distance - seg[3]) / seg[4]
				local pt = { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u }
				if qa:Invoke("drive", { pt }) == 0 then
					return
				end
				local dt = render:Wait()
				distance += math.min(dt, 0.05) * 1.6 * spot / state.need * total / best.length
			end
		end
		qa:Invoke("drive", { points[#points], false })
		task.wait(0.15)
	end
	print(kind, "pair", slot, "ended", workspace:GetServerTimeNow(), last)
end
task.spawn(run)
return "Tracing " .. kind, slot
