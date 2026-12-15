-- Listening tour (AUD-01 owner ear check). Studio, Edit mode or a Play client, through execute_luau
-- AFTER `apply_feel_bank.py manifest ...` and a Rojo sync. Returns at once with the play order; the
-- sounds then play one by one, each spaced by its measured length plus a gap, and every start prints
-- "tour <n> <what>" to the Output so the listener can name the one to replace.
--
-- Every verified feel role in Config/SoundBank (UI, actions, reveal bands, steps, a 10 s slice of each
-- music track). Spec rev 132 removed the pet voices (and this tour's "voices" part); the pet sounds
-- are the feel roles pet_follow and pet_show. Unverified roles are skipped (they play nothing in the
-- game either) and listed in the return value.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundBank = require(Shared.Config.SoundBank)

local THAW = { thaw_sizzle = true, ice_crackle = true, ice_shatter = true }
local GAP = 0.6
local MUSIC_SLICE = 10

local old = SoundService:FindFirstChild("FeelTour")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "FeelTour"
folder.Parent = SoundService

type Step = { what: string, id: number, volume: number, length: number }
local plan: { Step } = {}
local skipped: { string } = {}

local roles = {}
for role in SoundBank do
	if not THAW[role] then
		table.insert(roles, role)
	end
end
table.sort(roles)
for _, role in roles do
	local e = SoundBank[role]
	if e.verified then
		local length = if e.looped then math.min(e.length, MUSIC_SLICE) else e.length
		table.insert(plan, { what = role, id = e.id, volume = e.volume, length = length })
	else
		table.insert(skipped, role)
	end
end

local t = 0.5
local lines = {}
for i, p in plan do
	local at = t
	table.insert(lines, string.format("%d %.1fs %s", i, at, p.what))
	task.delay(at, function()
		if not folder.Parent then
			return
		end
		local s = Instance.new("Sound")
		s.SoundId = `rbxassetid://{p.id}`
		s.Volume = p.volume
		s.Parent = folder
		s:Play()
		print(`tour {i} {p.what}`)
		task.delay(p.length + 0.2, function()
			s:Destroy()
		end)
	end)
	t += p.length + GAP
end

return string.format(
	"tour feel: %d sounds over %.0f s; skipped (unverified) %d: %s\n%s",
	#plan,
	t,
	#skipped,
	table.concat(skipped, " "),
	table.concat(lines, "\n")
)
