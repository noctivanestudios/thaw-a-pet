--!strict
-- PSND-01 (GAME_SPEC rev 132 §4 Pet sounds; owner 2026-12-08: no per-pet sounds, only the default ones
-- on Follow and Base): one follow sound and one base sound, the same for every pet, 2D in SFX; no pet
-- voice code, clip or SoundGroup left; one follower change makes one follow sound and at most one
-- puff (FeedbackLogic.followCue). Pure: runs under Lune (tools/sim/run_specs.luau PetSounds.spec); the
-- source checks need Lune's fs and skip in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeedbackBank = require(Shared.Config.FeedbackBank) :: any
local FeedbackLogic = require(Shared.Logic.FeedbackLogic) :: any
local SoundBank = require(Shared.Config.SoundBank) :: any

-- The two pet sounds (spec rev 132): FeedbackBank action -> SoundBank role and its proven id.
local PET_SOUNDS: { [string]: { role: string, id: number } } = {
	pet_follow = { role = "pet_follow", id = 127044427614984 },
	pet_show = { role = "pet_show", id = 9114175929 },
}

local function lfs(): any
	local ok, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	return if ok then fs else nil
end

-- Every .luau file under `dir` (Lune fs).
local function luauFiles(fs: any, dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			luauFiles(fs, path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
end

local function set(list: { string }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, uid in list do
		out[uid] = true
	end
	return out
end

return function(t: any)
	t.test("PSND-01-AC1 one follow sound and one base sound: proven, 2D in SFX, the same for every pet", function()
		for action, want in PET_SOUNDS do
			local a = FeedbackBank.actions[action]
			t.expect(a ~= nil).toBe(true)
			t.expect(a.sound).toBe(want.role)
			t.expect(a.group).toBe("SFX") -- the SFX slider scales it and 0 mutes it
			t.expect(a.spatial == true).toBe(false) -- 2D, UI-style
			t.expect(a.escalate).toBe(nil) -- nothing per pet: no species, size or rarity step
			local e = SoundBank[want.role]
			t.expect(e ~= nil).toBe(true)
			t.expect(e.id).toBe(want.id)
			t.expect(e.verified).toBe(true)
			t.expect(e.looped).toBe(false)
		end
	end)

	t.test("PSND-01-AC1 no pet voice left: modules, clips, voice roles and the PetVoices group are gone", function()
		t.expect(Shared.Config:FindFirstChild("PetVoices")).toBe(nil)
		t.expect(Shared.Logic:FindFirstChild("PetVoiceLogic")).toBe(nil)
		for role in SoundBank do
			t.expect(string.sub(role, 1, 6) == "voice_").toBe(false)
		end
		local fs = lfs()
		if not fs then
			return -- Studio: the instance checks above are the test
		end
		t.expect(fs.isFile("src/client/Controllers/PetVoiceController.luau")).toBe(false)
		t.expect(fs.isFile("src/shared/Config/PetVoices.luau")).toBe(false)
		t.expect(fs.isFile("src/shared/Logic/PetVoiceLogic.luau")).toBe(false)
		local files: { string } = {}
		luauFiles(fs, "src", files)
		t.expect(#files > 100).toBe(true)
		local hits: { string } = {}
		for _, path in files do
			local code = fs.readFile(path)
			if string.find(code, "PetVoice", 1, true) then
				table.insert(hits, path)
			end
		end
		t.expect(table.concat(hits, ", ")).toBe("")
	end)

	t.test("PSND-01-AC2 one follower change: one follow cue, at most one puff, quiet with a follow", function()
		local QUIET = 0.6
		local far = math.huge
		-- Follow one pet
		local c = FeedbackLogic.followCue(set({ "a" }), { "a", "b" }, far, QUIET)
		t.expect(c.follow).toBe("b")
		t.expect(c.store).toBe(nil)
		-- Follow them: three new followers, one cue (the first new one in the list)
		c = FeedbackLogic.followCue(set({ "a" }), { "a", "d", "c", "e" }, far, QUIET)
		t.expect(c.follow).toBe("d")
		t.expect(c.store).toBe(nil)
		-- quick-follow swap (PetFollow(uid, true, replace), FOL-05): the follow sounds, the puff is quiet
		c = FeedbackLogic.followCue(set({ "a", "b" }), { "a", "c" }, far, QUIET)
		t.expect(c.follow).toBe("c")
		t.expect(c.store).toBe("b")
		t.expect(c.storeMuted).toBe(true)
		-- unfollow two at once: one puff with its sound
		c = FeedbackLogic.followCue(set({ "a", "b", "c" }), { "b" }, far, QUIET)
		t.expect(c.follow).toBe(nil)
		t.expect(c.store).toBe("a")
		t.expect(c.storeMuted).toBe(false)
		-- moved to the Base: the base sound spoke 0.2 s before, so the puff is quiet
		c = FeedbackLogic.followCue(set({ "a", "b" }), { "a" }, 0.2, QUIET)
		t.expect(c.store).toBe("b")
		t.expect(c.storeMuted).toBe(true)
		-- an old placement does not quiet a later unfollow
		c = FeedbackLogic.followCue(set({ "a", "b" }), { "a" }, 5, QUIET)
		t.expect(c.storeMuted).toBe(false)
		-- no change, bad entries ignored
		c = FeedbackLogic.followCue(set({ "a" }), { "a", 7, false } :: { any }, far, QUIET)
		t.expect(c.follow).toBe(nil)
		t.expect(c.store).toBe(nil)
		-- the first sync after an empty list (every follower new): still one cue
		c = FeedbackLogic.followCue({}, { "x", "y", "z", "w", "v" }, far, QUIET)
		t.expect(c.follow).toBe("x")
	end)

	t.test("PSND-01-AC2 base: Put on base tells the client once and sounds like Show best", function()
		local fs = lfs()
		if not fs then
			return
		end
		local function code(path: string): string
			return (string.gsub(fs.readFile(path), "%-%-[^\n]*", ""))
		end
		local bonuses = code("src/server/Systems/Bonuses.luau")
		local exhibit = code("src/server/Systems/Exhibit.luau")
		local feedback = code("src/client/Controllers/FeedbackController.luau")
		-- one Notify per Put on base, after the set is applied
		local _, n = string.gsub(bonuses, "Exhibit%.tellSet%(player%)", "")
		t.expect(n).toBe(1)
		t.expect(string.find(exhibit, 'tell(player, { action = "set" })', 1, true) ~= nil).toBe(true)
		-- the client plays the base sound once for it (the same key as Show best and Base)
		t.expect(string.find(feedback, 'p.action == "auto" or p.action == "set"', 1, true) ~= nil).toBe(true)
		-- the follower diff goes through followCue: one pet_follow fire per change
		t.expect(string.find(feedback, "FeedbackLogic.followCue(", 1, true) ~= nil).toBe(true)
		local _, fires = string.gsub(feedback, 'fire%("pet_follow"', "")
		t.expect(fires).toBe(1)
	end)
end
