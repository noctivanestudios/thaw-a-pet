--!strict
-- FOL-07. One reusable billboard per nearby resting follower, clocked by
-- FollowRest. No independent tweens, timers, image assets or connections.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FollowRest = require(ReplicatedStorage.Shared.Logic.FollowRest)
local Theme = require(ReplicatedStorage.Shared.Theme)

local SleepLetters = {}
SleepLetters.HEIGHT = 1.85
SleepLetters.WIDTH = 2.1
local COUNT = 4

export type Drift = {
	board: BillboardGui,
	letters: { TextLabel },
	tick: number,
}

function SleepLetters.new(tag: BillboardGui): Drift
	local board = Instance.new("BillboardGui")
	board.Name = "SleepLetters"
	board.Enabled = false
	board.Adornee = tag.Adornee
	board.LightInfluence = 0
	board.MaxDistance = tag.MaxDistance
	board.Size = UDim2.fromScale(SleepLetters.WIDTH, SleepLetters.HEIGHT)
	local letters: { TextLabel } = {}
	for i = 1, COUNT do
		local z = Instance.new("TextLabel")
		z.Name = "Drift" .. i
		z.AutoLocalize = false
		z.BackgroundTransparency = 1
		z.AnchorPoint = Vector2.new(0.5, 0.5)
		z.FontFace = Theme.font.display
		z.TextScaled = true
		z.TextStrokeColor3 = Color3.fromRGB(42, 46, 104)
		z.TextColor3 = if i % 2 == 1 then Color3.fromRGB(174, 248, 255) else Color3.fromRGB(240, 230, 255)
		z.Parent = board
		letters[i] = z
	end
	board.Parent = tag.Parent
	return { board = board, letters = letters, tick = -1 }
end

function SleepLetters.draw(d: Drift, tag: BillboardGui, s: FollowRest.State, quiet: boolean, offsetX: number)
	local board = d.board
	if not FollowRest.drowsy(s) or tag.PlayerToHideFrom or not tag.Enabled or tag.MaxDistance <= 0.01 then
		board.Enabled = false
		return
	end
	board.StudsOffsetWorldSpace = tag.StudsOffsetWorldSpace
	board.StudsOffset = tag.StudsOffset + Vector3.new(offsetX, (tag.Size.Y.Scale + SleepLetters.HEIGHT) / 2, 0)
	local tick = if quiet then (if s.phase == "sleep" then -2 else -3) else math.floor(s.idle * 20)
	if board.Enabled and tick == d.tick then
		return
	end
	d.tick = tick
	local elapsed = s.idle - s.sleepAt
	for i, z in d.letters do
		local age = elapsed / 3.2 - (i - 1) / COUNT
		local u, opacity = age % 1, 1
		if elapsed < 0 then
			-- A single soft lowercase z on the yawn before the first full breath.
			u = if quiet then 0.22 else math.clamp((elapsed + 3.2) / 2.75, 0, 1) * 0.45
			opacity = if i == 1 then (if quiet then 1 else s.yawn) else 0
		elseif quiet then
			u = if i == 1 then 0.18 else 0.58
			opacity = if i <= 2 then 1 else 0
		else
			opacity = if age < 0 then 0 else math.min(1, u * 8, (1 - u) * 5)
		end
		z.Visible = opacity > 0
		if z.Visible then
			local size = 0.43 + 0.34 * u
			local sway = 0.17 * math.sin(u * math.pi * 2)
			z.Text = if elapsed < 0 or i % 2 == 1 then "z" else "Z"
			z.Size = UDim2.fromScale(size / SleepLetters.WIDTH, size / SleepLetters.HEIGHT)
			z.Position = UDim2.fromScale(0.5 + s.side * ((u - 0.5) * 0.57 - sway), 0.83 - 0.61 * u)
			z.Rotation = s.side * (u * 24 - 12)
			z.TextTransparency = 1 - opacity
			z.TextStrokeTransparency = 1 - opacity * 0.87
		end
	end
	board.Enabled = true
end

return SleepLetters
