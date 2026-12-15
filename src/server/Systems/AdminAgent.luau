--!strict
-- In-game staff commands use the same stores, listeners and server-side
-- permission checks as the private console. No console dependencies.
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local Chat = game:GetService("TextChatService")
local Text = game:GetService("TextService")
local Messaging = game:GetService("MessagingService")
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Systems = script.Parent
local Data = Systems.Parent.Data
local Guard = require(Systems.Parent.Net.Guard)
local PlayerData = require(Data.PlayerData)
local Audit = require(Data.AdminAudit)
local AdminInbox = require(Systems.AdminInbox)
local Staff = require(Systems.StaffAccess)
local Commands = require(Data.StaffCommand)
local Items = require(Data.AdminItems)
local Kill = require(Systems.KillSwitch)
local Freeze = require(game:GetService("ReplicatedStorage").Shared.Logic.FreezeLogic)
local Journal = require(Systems.Journal)
local Pages = require(Data.JournalStore)
local Suspicion = require(Systems.Suspicion)
local Ban = require(Data.BanLogic)
local Sanctions = require(Data.Sanctions)
local Bans = require(Systems.Bans)
local Private = require(Systems.PrivateCompanions)
local AdminAgent = {}
local find = function(uid: number): Player?
	return Players:GetPlayerByUserId(uid)
end
local function publish(data: { [string]: any }): (boolean, string?)
	if PlayerData.USE_MOCK then
		return true, nil
	end
	local ok = pcall(function()
		Messaging:PublishAsync(PlayerData.NAMES.topic, data)
	end)
	return ok, if ok then nil else "messaging unavailable"
end
local function history(uid: number): string
	local events = Journal.buffered(uid)
	local lines = {}
	local function push(source: any)
		for i = #source, 1, -1 do
			if #lines >= 20 then
				break
			end
			local ev = source[i]
			table.insert(lines, `{os.date("!%H:%M:%S", ev.t)} | {ev.k}`)
		end
	end
	push(events)
	if #lines < 20 then
		local port = Journal.port()
		local pn = Pages.readPn(port, uid) or 0
		for index = pn, math.max(1, pn - 19), -1 do
			local ok, page = Pages.readPage(port, uid, index)
			if not ok or not page then
				break
			end
			push(page.e)
			if #lines >= 20 then
				break
			end
		end
	end
	return if #lines == 0 then "No recent events" else table.concat(lines, "\n")
end
local function run(actor: number, intent: any, id: string): (any?, string?)
	local cmd = intent.cmd
	if cmd == "companion" then
		local sender = find(actor)
		if not sender then
			return nil, "player left"
		end
		local ok, why = Private.toggle(sender, intent.token)
		if not ok then
			return nil, why or "unavailable"
		end
		return {}, nil
	end
	if intent.change then
		local ok, note = Kill.write(intent.change, publish)
		if not ok then
			error(note or "switch unavailable")
		end
		return { text = note or "Switch updated" }, nil
	end
	if cmd == "announce" then
		Net.event("Notify"):FireAllClients("liveOps", { text = intent.reason })
		return { text = "Sent to this server" }, nil
	end
	local uid = intent.target
	local player = find(uid)
	if not player then
		return nil, "player left"
	end
	if cmd == "summary" then
		local snap = Suspicion.snapshot(player)
		local profile = PlayerData.get(player)
		if not snap or not snap.loaded or not profile then
			return nil, "loading"
		end
		local holds = {}
		for key, pet in profile.pets do
			if pet.fz then
				table.insert(holds, key)
			end
		end
		local signals = {}
		for key, n in snap.counts do
			table.insert(signals, `{key} {n}`)
		end
		table.sort(signals)
		local blocked = Freeze.blocked(profile, os.time())
		return {
			text = `{player.Name} | {snap.tier} | {#snap.cases} cases\nTrade restriction | {if blocked
				then "yes"
				else "no"}\nSignals | {table.concat(signals, ", ")}\nReview locks | {table.concat(holds, ", ")}`,
		},
			nil
	elseif cmd == "events" then
		return { text = history(uid) }, nil
	elseif cmd == "spectate" then
		return { watch = uid, text = "Watching " .. player.Name }, nil
	elseif cmd == "warn" then
		Net.event("Notify"):FireClient(player, "liveOps", { text = intent.reason })
		Journal.log(player, "admin", { a = id, act = "warn", by = actor, ok = true })
	elseif cmd == "kick" then
		player:Kick(intent.reason)
	elseif cmd == "freeze" then
		local profile = PlayerData.get(player)
		if not profile then
			return nil, "loading"
		end
		local result = AdminInbox.apply(player, profile, intent.act, id, intent.reason)
		if not result.ok then
			return nil, result.why or "review failed"
		end
		PlayerData.save(player)
		Journal.log(player, "admin", { a = id, act = "freeze", by = actor, ok = true })
	elseif cmd == "shortBan" or cmd == "longBan" then
		local saved, why =
			Sanctions.record(Bans.storePort(), uid, actor, intent.reason, intent.seconds, os.time(), id, false)
		if not saved then
			return nil, why
		end
		if player.Parent == Players then
			player:Kick(Ban.KICK_MESSAGE)
		end
		publish({ t = "ban", u = uid })
	else
		return nil, "command"
	end
	return { text = "Applied | " .. cmd }, nil
end
local function filter(reason: string, uid: number): string?
	local ok, value = pcall(function()
		return Text:FilterStringAsync(reason, uid, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return nil
	end
	return value
end
function AdminAgent.start()
	Private.start()
	local remote = Net.event("StaffCommand")
	local service = Commands.new({
		role = Staff.role,
		session = find,
		reviewSnapshot = function(uid, act)
			local target = find(uid)
			return if target then Items.reviewSnapshot(PlayerData.get(target), act) else nil
		end,
		guid = function()
			return Http:GenerateGUID(false)
		end,
		job = game.JobId,
		now = os.time,
		paused = function()
			return Kill.isOn("staffInGame")
		end,
		filter = filter,
		charge = Staff.charge,
		run = run,
		audit = function(uid, id, phase, action, note)
			return Audit.append(AdminInbox.auditPort(), {
				id = id,
				at = os.time(),
				phase = phase,
				by = uid,
				via = "game",
				ch = PlayerData.CHANNEL,
				target = action.target,
				reason = action.reason,
				note = note,
				act = { k = action.cmd, seconds = action.seconds, change = action.change, lock = action.act },
			})
		end,
	})
	Players.PlayerRemoving:Connect(function(player)
		service.leave(player.UserId)
	end)
	Guard.on("StaffCommand", function(player, cmd, target, args, reason)
		local reply = service.handle(player.UserId, cmd, target, args, reason)
		-- No panel, preview, or private command metadata on the client.
		if cmd == "companion" then
			return true, nil
		end
		if reply and player.Parent == Players and Staff.role(player.UserId) then
			remote:FireClient(player, reply)
			-- The staff reply clears pending UI. Guard owns the single HUD refusal.
			if reply.error == "paused" then
				return false, "paused"
			end
		end
		return true, nil
	end)
	local chat = Instance.new("TextChatCommand")
	chat.Name = "StaffPanel"
	chat.PrimaryAlias = "/staff"
	chat.AutocompleteVisible = false
	-- Older Studio builds already sink triggered commands and have no override.
	pcall(function()
		(chat :: any).DeliverMessage = false
	end)
	chat.Triggered:Connect(function(source, line)
		if not source or #line > 300 then
			return
		end
		local sender = find(source.UserId)
		if not sender or not Staff.role(source.UserId) then
			return
		end
		local name, who, reason = string.match(line, "^%S+%s+(%w+)%s+([%w_]+)%s*(.*)$")
		local target = if who then Players:FindFirstChild(who) else nil
		if name and target and target:IsA("Player") then
			Guard.dispatch("StaffCommand", sender, name, target.UserId, {}, reason)
		else
			Guard.dispatch("StaffCommand", sender, "open", sender.UserId, {}, "")
		end
	end)
	chat.Parent = Chat
end
return AdminAgent
