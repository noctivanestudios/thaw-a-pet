--!strict
-- CAT-03-AC4 unit checks of Systems/Focus (the replication focus seam) with stand-in players and
-- parts: runs offline (lune run tools/sim/run_specs.luau Focus.spec) and in Studio. The engine half
-- (a real re-frozen block, thawed, cracked, expired, its owner leaving) is in CatchEngine.spec.
-- A focus is added once, recorded, ended when its part leaves the DataModel (every way a block goes
-- ends in Destroy) or its player leaves, and the count always returns to where it was.

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

-- a signal: Connect returns a connection with Disconnect; `fire` calls what is connected
local function signal(): any
	local fns: { (...any) -> () } = {}
	local s = { fns = fns }
	function s.Connect(_self: any, fn: (...any) -> ())
		table.insert(fns, fn)
		return {
			Disconnect = function()
				local i = table.find(fns, fn)
				if i then
					table.remove(fns, i)
				end
			end,
		}
	end
	function s.fire(_self: any, ...: any)
		for _, fn in table.clone(fns) do
			fn(...)
		end
	end
	return s
end

-- a part: in the DataModel until `destroy` (Destroying, then AncestryChanged, as Instance:Destroy)
local function fakePart(name: string): any
	local part = { Name = name, alive = true, Destroying = signal(), AncestryChanged = signal() }
	function part.IsDescendantOf(self: any, _root: any): boolean
		return self.alive
	end
	function part.destroy(self: any)
		self.Destroying:fire()
		self.alive = false
		self.AncestryChanged:fire(self, nil)
	end
	return part
end

-- a player: records the engine calls; `refuse` makes AddReplicationFocus throw
local function fakePlayer(name: string): any
	local p = { Name = name, Parent = Players, added = {}, removed = {}, refuse = false }
	function p.AddReplicationFocus(self: any, part: any)
		if self.refuse then
			error("refused")
		end
		table.insert(self.added, part)
	end
	function p.RemoveReplicationFocus(self: any, part: any)
		table.insert(self.removed, part)
	end
	return p
end

return function(t: any)
	t.test("CAT-03-AC4 the focus seam adds once, ends with its part or its player, never leaks", function()
		local Focus = require(ServerScriptService.Server.Systems.Focus) :: any
		local base = Focus.count() -- a live server may hold real foci: only the change counts here
		local a, b = fakePlayer("a"), fakePlayer("b")
		local block1, block2, block3 = fakePart("b1"), fakePart("b2"), fakePart("b3")

		-- the block appears: a focus for its owner, recorded, the engine asked once
		t.expect(Focus.add(a, block1)).toBe(true)
		t.expect(Focus.add(a, block1)).toBe(true) -- again: still one
		t.expect(#a.added).toBe(1)
		t.expect(#Focus.of(a)).toBe(1)
		t.expect(Focus.of(a)[1]).toBe(block1)
		t.expect(Focus.count()).toBe(base + 1)

		-- thawed, cracked or expired: Ice destroys the part (after the crack's linger, or at the sweep)
		block1:destroy()
		t.expect(#Focus.of(a)).toBe(0)
		t.expect(Focus.count()).toBe(base)
		t.expect(#a.removed).toBe(1)
		t.expect(a.removed[1]).toBe(block1)
		t.expect(#block1.Destroying.fns + #block1.AncestryChanged.fns).toBe(0) -- disconnected
		block1:destroy() -- a second Destroy changes nothing
		t.expect(#a.removed).toBe(1)

		-- moved within the DataModel: still a focus; taken out of it (Parent = nil): ended
		t.expect(Focus.add(a, block2)).toBe(true)
		block2.AncestryChanged:fire(block2, {})
		t.expect(#Focus.of(a)).toBe(1)
		block2.alive = false
		block2.AncestryChanged:fire(block2, nil)
		t.expect(#Focus.of(a)).toBe(0)
		t.expect(Focus.count()).toBe(base)

		-- the owner leaves: every focus of theirs ends, another player's stays
		local own1, own2, other = fakePart("o1"), fakePart("o2"), fakePart("x")
		Focus.add(a, own1)
		Focus.add(a, own2)
		Focus.add(b, other)
		t.expect(Focus.count()).toBe(base + 3)
		Focus.drop(a)
		t.expect(#Focus.of(a)).toBe(0)
		t.expect(#Focus.of(b)).toBe(1)
		t.expect(Focus.count()).toBe(base + 1)
		t.expect(#a.removed).toBe(4) -- block1, block2, own1, own2
		own1:destroy() -- Ice removes the leaver's blocks afterwards: nothing left to end
		t.expect(#a.removed).toBe(4)
		Focus.remove(b, other)
		t.expect(Focus.remove(b, other)).toBe(false) -- not a focus any more

		-- the engine refuses, or the player is not in the game: nothing is recorded
		a.refuse = true
		t.expect(Focus.add(a, block3)).toBe(false)
		t.expect(#Focus.of(a)).toBe(0)
		a.refuse = false
		local gone = fakePlayer("gone")
		gone.Parent = nil
		t.expect(Focus.add(gone, block3)).toBe(false)
		t.expect(#gone.added).toBe(0)

		-- many blocks over a session: the count always comes back
		for i = 1, 50 do
			local part = fakePart(`s{i}`)
			Focus.add(if i % 2 == 0 then a else b, part)
			if i % 3 == 0 then
				Focus.drop(if i % 2 == 0 then a else b)
			end
			part:destroy()
		end
		Focus.drop(a)
		Focus.drop(b)
		t.expect(Focus.count()).toBe(base)
	end)
end
