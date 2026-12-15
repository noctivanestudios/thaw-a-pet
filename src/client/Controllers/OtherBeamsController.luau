--!strict
-- Other players' beams (AUD-01; GAME_SPEC §4 Audio, §13). The server relays each player's accepted
-- beam spot (Systems/BeamRelay, unreliable BeamSync at <= 10 Hz; Logic/BeamSyncLogic payload); this
-- client draws the others' beams from their held heater's tip (Logic/BeamLogic.source, the same colours
-- and widths as the owner sees, in their worn look, STY-01) to that spot on the block's trace face (Logic/FocusFrame), eased
-- between updates. The nearest MAX_DRAWN beams within DRAW_RANGE studs of the camera are drawn; of
-- those, the nearest MAX_AUDIBLE that melt within HEAR_RANGE play the thaw sizzle at VOLUME (25 %) of
-- its bank volume as a 3D sound, so the player's own beam loop (BeamController, full volume) stays on
-- top (AUD-01-AC2). The local player's own beam is BeamController's and is skipped here. Cosmetic and
-- local only: nothing is sent. Low effects: no hit glow.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local BeamSyncLogic = require(Shared.Logic.BeamSyncLogic)
local BeamLogic = require(Shared.Logic.BeamLogic)
local FocusFrame = require(Shared.Logic.FocusFrame)
local SettingsController = require(script.Parent.SettingsController)
local Sfx = require(script.Parent.Parent.Effects.Sfx)

local OtherBeamsController = {}
OtherBeamsController.order = 45

local PICK_EVERY = 0.25 -- seconds between draw / hear choices
local OUT = 0.05 -- studs in front of the face (the spot sits on the ice, not inside it)
local SIZZLE = "thaw_sizzle"

local player = Players.LocalPlayer

type Rig = { anchor: Part, glow: Part, a0: Attachment, a1: Attachment, beam: Beam }

type Other = {
	userId: number,
	id: string,
	u: number,
	v: number,
	hot: boolean,
	at: number, -- clock of the last update
	su: number, -- drawn spot (eased toward u, v)
	sv: number,
	part: BasePart?,
	k: number, -- the trace face the cached frame is for
	face: FocusFrame.Face?,
	src: BeamLogic.Source?,
	rig: Rig?,
	sound: Sound?,
}

local others: { [number]: Other } = {}
local blocks: { [string]: BasePart } = {} -- BlockId -> hitbox part (tag IceBlock)
local folder: Folder? = nil
local low = false
local lastPick = 0

local function container(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	local made = Instance.new("Folder")
	made.Name = "OtherBeams"
	made.Parent = Workspace
	folder = made
	return made
end

local function newRig(): Rig
	local anchor = Instance.new("Part")
	anchor.Name = "OtherBeam"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Shape = Enum.PartType.Ball
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.CastShadow = false
	glow.Material = Enum.Material.Neon
	glow.Size = Vector3.one * 0.4
	glow.Transparency = 1
	glow.Parent = anchor
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	local a0 = Instance.new("Attachment")
	local beam = Instance.new("Beam")
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Enabled = false
	beam.Parent = anchor
	anchor.Parent = container()
	return { anchor = anchor, glow = glow, a0 = a0, a1 = a1, beam = beam }
end

local function stopSound(o: Other)
	if o.sound then
		Sfx.stop(o.sound)
		o.sound = nil
	end
end

local function dropRig(o: Other)
	stopSound(o)
	local rig = o.rig
	if rig then
		rig.a0:Destroy()
		rig.anchor:Destroy()
		o.rig = nil
	end
end

local function forget(userId: number)
	local o = others[userId]
	if o then
		dropRig(o)
		others[userId] = nil
	end
end

-- The block's hitbox while it can be drawn on (streamed in, not cracked), else nil.
local function partOf(o: Other): BasePart?
	local part = o.part
	if not part or not part.Parent or part:GetAttribute("BlockId") ~= o.id then
		part = blocks[o.id]
		o.part = part
		o.face = nil
	end
	if not part or not part.Parent or part:GetAttribute("Cracked") == true then
		return nil
	end
	return part
end

-- The trace face's frame for the block (cached until the block or its face changes).
local function faceOf(o: Other, part: BasePart): FocusFrame.Face?
	local k = part:GetAttribute("TraceFace")
	if type(k) ~= "number" or k < 1 or k > 4 then
		return nil
	end
	if not o.face or o.k ~= k then
		o.k = k
		o.face = FocusFrame.face(part.CFrame, part.Size, k)
	end
	return o.face
end

local function spotOf(o: Other): Vector3?
	local part = partOf(o)
	local face = if part then faceOf(o, part) else nil
	if not face then
		return nil
	end
	return FocusFrame.toWorld(face, Vector2.new(o.su, o.sv), OUT)
end

-- Where the beam starts (the other's heater tip, else the hand), with the rig's hand attachment.
local function originOf(rig: Rig, src: BeamLogic.Source): Attachment?
	if src.tip and src.tip.Parent then
		return src.tip
	end
	local hand = src.hand
	if hand and hand.Parent then
		if rig.a0.Parent ~= hand then
			-- a respawn destroys the old character with this attachment on its hand (its Parent is then
			-- locked; Workspace.PlayerCharacterDestroyBehavior): a fresh one on the new hand
			if not pcall(function()
				rig.a0.Parent = hand
			end) then
				local a0 = Instance.new("Attachment")
				a0.Parent = hand
				rig.a0 = a0
			end
		end
		return rig.a0
	end
	return nil
end

-- Spec rev 121: another player's beam has the one Normal look on and off the lines (their mode is not
-- sent); its glow still marks an open spot under it (`hot`, at the sync rate) unless Low effects.
local function applyLook(o: Other, rig: Rig, src: BeamLogic.Source)
	local s = BeamLogic.style(nil)
	rig.beam.Color = ColorSequence.new(src.core, src.color)
	rig.beam.Width0 = s.width0 * src.width
	rig.beam.Width1 = s.width1 * src.width
	rig.beam.Transparency = NumberSequence.new(s.t0, s.t1)
	rig.beam.LightEmission = s.emission
	rig.glow.Color = src.color
	rig.glow.Transparency = if o.hot and not low then 0.25 else 1
end

-- Chooses the drawn and heard beams (nearest first), makes or drops rigs and sizzles, refreshes looks.
local function pick()
	local now = os.clock()
	local cam = Workspace.CurrentCamera
	local from = if cam then cam.CFrame.Position else Vector3.zero
	low = SettingsController.shown("lowFx") == true
	local dists: { [number]: number } = {}
	local hot: { [number]: boolean } = {}
	for userId, o in others do
		if now - o.at > BeamSyncLogic.CLIENT_STALE then
			forget(userId)
			continue
		end
		local at = spotOf(o)
		if at then
			dists[userId] = (at - from).Magnitude
			hot[userId] = o.hot
		end
	end
	local drawn, audible = BeamSyncLogic.pick(dists, hot)
	for userId, o in others do
		if not drawn[userId] then
			dropRig(o)
			continue
		end
		local other = Players:GetPlayerByUserId(userId)
		-- STY-01: in the other player's worn look (their BeamLook attribute, set by Systems/Style)
		local src = BeamLogic.withLook(
			BeamLogic.source(if other then other.Character else nil),
			if other then other:GetAttribute("BeamLook") else nil
		)
		o.src = src
		local rig = o.rig or newRig()
		o.rig = rig
		applyLook(o, rig, src)
		if audible[userId] then
			if not o.sound then
				local sound = Sfx.play(SIZZLE, rig.anchor, 0, BeamSyncLogic.VOLUME)
				if sound then
					sound.RollOffMode = Enum.RollOffMode.InverseTapered
					sound.RollOffMinDistance = 8
					sound.RollOffMaxDistance = BeamSyncLogic.HEAR_RANGE
				end
				o.sound = sound
			end
		else
			stopSound(o)
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	if now - lastPick >= PICK_EVERY then
		lastPick = now
		pick()
	end
	local a = BeamSyncLogic.follow(dt)
	for _, o in others do
		local rig = o.rig
		local src = o.src
		if not rig or not src then
			continue
		end
		o.su += (o.u - o.su) * a
		o.sv += (o.v - o.sv) * a
		local at = spotOf(o)
		local origin = if at then originOf(rig, src) else nil
		if not at or not origin then
			rig.beam.Enabled = false
			rig.glow.Transparency = 1
			continue
		end
		if rig.beam.Attachment0 ~= origin then
			rig.beam.Attachment0 = origin
		end
		rig.anchor.CFrame = CFrame.new(at)
		rig.glow.CFrame = CFrame.new(at)
		rig.beam.Enabled = true
	end
end

local function onSync(payload: any)
	local now = os.clock()
	for _, b in BeamSyncLogic.read(payload) do
		if b.userId == player.UserId then
			continue
		end
		if b.id == "" then
			forget(b.userId)
			continue
		end
		local cur: Other
		local o = others[b.userId]
		if o and o.id == b.id then
			cur = o
		else
			if o then
				dropRig(o)
			end
			cur = {
				userId = b.userId,
				id = b.id,
				u = b.u,
				v = b.v,
				hot = b.hot,
				at = now,
				su = b.u,
				sv = b.v,
				part = nil,
				k = 0,
				face = nil,
				src = nil,
				rig = nil,
				sound = nil,
			}
			others[b.userId] = cur
		end
		local changed = cur.hot ~= b.hot
		cur.u, cur.v, cur.hot, cur.at = b.u, b.v, b.hot, now
		local rig, src = cur.rig, cur.src
		if changed and rig and src then
			applyLook(cur, rig, src)
		end
	end
end

local function track(inst: Instance)
	local id = inst:GetAttribute("BlockId")
	if inst:IsA("BasePart") and type(id) == "string" then
		blocks[id] = inst
	end
end

-- QA (Studio checklist AUD-01-AC2): every other beam known, drawn or heard, with its sizzle volume.
function OtherBeamsController.state(): { { userId: number, drawn: boolean, heard: boolean, volume: number } }
	local out = {}
	for userId, o in others do
		table.insert(out, {
			userId = userId,
			drawn = o.rig ~= nil and o.rig.beam.Enabled,
			heard = o.sound ~= nil and o.sound.IsPlaying,
			volume = if o.sound then o.sound.Volume else 0,
		})
	end
	return out
end

function OtherBeamsController.init()
	Net.unreliable("BeamSync").OnClientEvent:Connect(onSync)
end

function OtherBeamsController.start(_snapshot: { [string]: any })
	CollectionService:GetInstanceAddedSignal("IceBlock"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("IceBlock"):Connect(function(inst: Instance)
		local id = inst:GetAttribute("BlockId")
		if type(id) == "string" and blocks[id] == inst then
			blocks[id] = nil
		end
	end)
	for _, inst in CollectionService:GetTagged("IceBlock") do
		track(inst)
	end
	Players.PlayerRemoving:Connect(function(p: Player)
		forget(p.UserId)
	end)
	RunService.RenderStepped:Connect(step)
end

return OtherBeamsController
