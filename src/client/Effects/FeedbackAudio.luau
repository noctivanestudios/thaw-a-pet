--!strict
-- FeedbackAudio (AUD-01): plays Config/SoundBank roles for the Feedback controllers. Cosmetic only and
-- fail-inert: every entry point is pcall-isolated, and a role that is not `verified` (proven in Studio)
-- plays nothing, so an unproven id is always silent. (Spec rev 132 removed the pet voice clips.)
--
-- Sounds are pooled per role (a few Sounds built once, reused round-robin; no Instance per play).
-- 2D plays sit in SoundService; 3D plays go on a pooled Attachment under Terrain at the point, or on
-- the given part. Groups: SoundService.UI / SFX / Music, so the Settings volumes scale every sound.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundBank = require(Shared.Config.SoundBank)

local silentSession = require(script.Parent.SilentSession)

local FeedbackAudio = {}

export type Opts = {
	group: string?, -- "UI" | "SFX" | "Music" (default SFX)
	volume: number?, -- scale on the bank volume (default 1)
	pitch: number?, -- PlaybackSpeed (default 1)
	pitchVary: number?, -- +- half range
	at: Vector3?, -- 3D at this point
	part: BasePart?, -- 3D on this part (follows it)
	range: number?, -- 3D roll-off max distance (default 60)
	looped: boolean?,
}

type Source = { id: number, length: number, volume: number, start: number, looped: boolean }

local POOL = 3 -- Sounds per role
local SPOTS = 10 -- 3D attachments
local pools: { [string]: { sounds: { Sound }, next: number } } = {}
local spots: { Attachment } = {}
local nextSpot = 1

local function source(role: string): Source?
	if silentSession then
		return nil
	end
	local e = SoundBank[role]
	if e and e.verified then
		return {
			id = e.id,
			length = e.length,
			volume = e.volume,
			start = e.start or 0,
			looped = e.looped,
		}
	end
	return nil
end

-- Whether `role` would play (a verified bank entry).
function FeedbackAudio.ready(role: string): boolean
	return source(role) ~= nil
end

-- The SoundGroup for a group name (default SFX).
function FeedbackAudio.group(name: string?): SoundGroup?
	local g = SoundService:FindFirstChild(name or "SFX")
	return if g and g:IsA("SoundGroup") then g else nil
end

local function pool(role: string, src: Source): { sounds: { Sound }, next: number }
	local existing = pools[role]
	if existing then
		return existing
	end
	local made: { Sound } = {}
	for i = 1, POOL do
		local s = Instance.new("Sound")
		s.Name = `Fb_{role}_{i}`
		s.SoundId = `rbxassetid://{src.id}`
		s.Volume = 0 -- silent until a play sets its level
		s.Looped = src.looped
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 8
		s.RollOffMaxDistance = 60
		s.Parent = SoundService
		table.insert(made, s)
	end
	local p = { sounds = made, next = 1 }
	pools[role] = p
	return p
end

local function spot(at: Vector3): Attachment
	local a: Attachment? = spots[nextSpot]
	if not a or not a.Parent then
		local new = Instance.new("Attachment")
		new.Name = "FbSoundSpot"
		new.Parent = Workspace.Terrain
		spots[nextSpot] = new
		a = new
	end
	nextSpot = nextSpot % SPOTS + 1
	local s = a :: Attachment
	s.WorldPosition = at
	return s
end

-- Plays `role` once (a looped role keeps playing until FeedbackAudio.stop). Returns the Sound or nil.
function FeedbackAudio.play(role: string, opts: Opts?): Sound?
	local src = source(role)
	if not src then
		return nil
	end
	local ok, result = pcall(function(): Sound?
		local o: Opts = opts or {}
		local p = pool(role, src)
		-- a free one, else the next in turn (the oldest)
		local sound: Sound? = nil
		for _ = 1, #p.sounds do
			local s = p.sounds[p.next]
			p.next = p.next % #p.sounds + 1
			if not s.IsPlaying then
				sound = s
				break
			end
		end
		if not sound then
			sound = p.sounds[p.next]
			p.next = p.next % #p.sounds + 1
		end
		local s = sound :: Sound
		s:Stop()
		s.SoundGroup = FeedbackAudio.group(o.group)
		s.Volume = src.volume * math.clamp(o.volume or 1, 0, 2)
		local vary = o.pitchVary or 0
		s.PlaybackSpeed = math.clamp((o.pitch or 1) * (1 + (math.random() * 2 - 1) * vary), 0.5, 2)
		s.Looped = if o.looped ~= nil then o.looped else src.looped
		s.RollOffMaxDistance = o.range or 60
		if o.part then
			s.Parent = o.part
		elseif o.at then
			s.Parent = spot(o.at)
		else
			s.Parent = SoundService
		end
		s.TimePosition = src.start
		s:Play()
		return s
	end)
	return if ok then result else nil
end

function FeedbackAudio.stop(sound: Sound?)
	if sound then
		pcall(function()
			sound:Stop()
		end)
	end
end

-- Loads every ready role in the background (no yield for the caller).
function FeedbackAudio.preload(roles: { string })
	task.spawn(function()
		local list: { Instance } = {}
		for _, role in roles do
			local src = source(role)
			if src then
				local p = pool(role, src)
				table.insert(list, p.sounds[1])
			end
		end
		if #list > 0 then
			pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
		end
	end)
end

return FeedbackAudio
