--!strict
-- Studio round 5 (R38 Sure-foot): ProfileController merged each StateSync into its mirror, so a key the
-- server stopped sending (slickAccel after the Sure-foot follower was stored) kept its old value until
-- a rejoin. Logic/StateMirror takes each snapshot as it is. The gate: every StateSync is the whole
-- Sync.snapshot (one sender), so clearing a missing key is right.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StateMirror = require(ReplicatedStorage:WaitForChild("Shared").Logic.StateMirror) :: any

return function(t: any)
	t.test("a key the server no longer sends is cleared; the table stays the same", function()
		local mirror: { [string]: any } = {}
		local held = mirror
		t.expect(StateMirror.apply(mirror, { coins = 10, slickAccel = 40, vipDaily = 3 })).toBe(true)
		t.expect(mirror.slickAccel).toBe(40)
		-- the Sure-foot follower stored: Bonuses.slickAccel is nil, so the snapshot has no key
		t.expect(StateMirror.apply(mirror, { coins = 12 })).toBe(true)
		t.expect(mirror.slickAccel).toBe(nil)
		t.expect(mirror.vipDaily).toBe(nil)
		t.expect(mirror.coins).toBe(12)
		t.expect(held == mirror).toBe(true)
		-- and back when the follower follows again
		StateMirror.apply(mirror, { coins = 12, slickAccel = 40 })
		t.expect(mirror.slickAccel).toBe(40)
	end)

	t.test("a message that is not a table changes nothing", function()
		local mirror: { [string]: any } = { coins = 5 }
		t.expect(StateMirror.apply(mirror, nil)).toBe(false)
		for _, bad in { 5, "x", true } :: { any } do
			t.expect(StateMirror.apply(mirror, bad)).toBe(false)
		end
		t.expect(mirror.coins).toBe(5)
	end)

	t.test("gate: StateSync carries only the whole Sync.snapshot; the client applies it through StateMirror", function()
		local fs: any = nil
		pcall(function()
			fs = (require :: any)("@lune/fs")
		end)
		if not fs then
			t.skip("reads the sources (offline runner)")
		end
		local senders: { string } = {}
		local function walk(dir: string)
			for _, name in fs.readDir(dir) do
				local path = `{dir}/{name}`
				if fs.isDir(path) then
					walk(path)
				elseif string.sub(name, -5) == ".luau" then
					local code = string.gsub(fs.readFile(path), "%-%-[^\n]*", "")
					if string.find(code, '"StateSync"%)') then
						table.insert(senders, path)
					end
				end
			end
		end
		walk("src/server")
		t.expect(table.concat(senders, ",")).toBe("src/server/Systems/Sync.luau")
		local sync = string.gsub(fs.readFile("src/server/Systems/Sync.luau"), "%-%-[^\n]*", "")
		-- one send, of the snapshot; GetProfile returns the same snapshot
		local n = 0
		for _ in string.gmatch(sync, 'Net%.event%("StateSync"%)') do
			n += 1
		end
		t.expect(n).toBe(1)
		t.expect(string.find(sync, "local state = Sync.snapshot(player)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(sync, ":FireClient(player, state)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(sync, "state = Sync.snapshot(player)", 1, true) ~= nil).toBe(true)
		local client = fs.readFile("src/client/Controllers/ProfileController.luau")
		t.expect(string.find(client, "StateMirror.apply(ProfileController.state, state)", 1, true) ~= nil).toBe(true)
		-- no other client code writes into the mirror (a client-only key would be cleared by a snapshot)
		local writers: { string } = {}
		local function scan(dir: string)
			for _, name in fs.readDir(dir) do
				local path = `{dir}/{name}`
				if fs.isDir(path) then
					scan(path)
				elseif string.sub(name, -5) == ".luau" then
					local code = string.gsub(fs.readFile(path), "%-%-[^\n]*", "")
					if
						string.find(code, "ProfileController%.state%.[%w_]+%s*=[^=]")
						or string.find(code, "ProfileController%.state%[[^%]]+%]%s*=[^=]")
					then
						table.insert(writers, path)
					end
				end
			end
		end
		scan("src/client")
		t.expect(table.concat(writers, ",")).toBe("")
	end)
end
