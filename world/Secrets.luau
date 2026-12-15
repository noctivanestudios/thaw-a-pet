--!strict
-- The secret props (GAME_SPEC R28, §3 Achievements, secrets and style; SEC-02; content in the spoiler
-- section of design/ACHIEVEMENTS.md). 19 recognisable, grounded multi-part props in the hub and the
-- zones: 12 single places or objects, 4 old stone lanterns (a chain) and 3 carved star stones (a chain),
-- each at most MAX_PARTS parts, in the blocky cartoon look of its zone (owner 2026-12-09: the Forge's lava
-- fall and the Birch hollow log are removed and their secrets unhosted, so 17 are built). A hideout (a
-- rock hollow, a cave) is part of its prop, so the hidden place and the thing in it are one piece; Pine's
-- star stone stands on a crag of rock steps (its route).
--
-- Placement: each prop has a preferred spot from its landmark or hub feature (the spoiler table's
-- "Place") and a deterministic search around it for a free footprint: inside the walls, off walkways
-- and keep-out floors (PlacementLint clearances), off the zone's gates, clearings, slick sheets and exit
-- sightline, clear of every part already built, and within NEAR of other decor or landmark parts (a
-- secret prop is never alone on open ground: it stands in the zone's clumps). Built after the zone's
-- dressing passes (Bounds, Walkways), so nothing moves or removes them; PlacementLint, ConnectLint and
-- CoplanarLint check them with the rest of the Dressing.
--
-- No secret marker reaches the Workspace: props carry an ordinary PropKind and name. Each trigger's
-- anchor (position, area, the prop's kind, a prompt flag, and the lit look's frames of a chain prop) is a
-- Configuration in the world root's SecretAnchors folder, which World.install moves to ServerStorage
-- before the world is parented to the Workspace (Systems/Secrets reads it there). Prompts (one verb, no
-- object text, 8 studs, line of sight) sit on the interactable part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local Bounds = require(script.Parent.Bounds)
local Landmarks = require(script.Parent.Landmarks)
local PlacementLint = require(script.Parent.PlacementLint)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local SecretLogic = require(ReplicatedStorage.Shared.Logic.SecretLogic)

local Secrets = {}
Secrets.ENABLED = SecretLogic.ENABLED

Secrets.FOLDER = "SecretAnchors" -- under the world root while building; ServerStorage once installed
Secrets.MAX_PARTS = 30
Secrets.PROMPT_DISTANCE = 8
Secrets.WALK_CLEAR = 2 -- studs from a footprint to a walkway or keep-out floor (lint: 1.5)
Secrets.PART_GAP = 1 -- studs between a prop's box and any other part's box
Secrets.NEAR = 18 -- some other decor or landmark part within this many studs (in the clumps)
Secrets.WALL_IN = 16 -- studs a footprint keeps inside a zone's half extents
Secrets.HUB_WALL_IN = 7 -- studs a hub footprint keeps inside the lobby's walls
-- Catalogue secrets whose prop no area builds on this branch, and where it is going (the world specs leave
-- their steps out of "one built anchor per step"). Owner 2026-12-09: the Hidden Shrine by the Radiant
-- Scar's crater was removed and `sec.shrineBell` moved to the Heartwood's keeper shrine (world/Heartwood
-- writes its anchor). Owner 2026-12-09 ("remove this thing from the game entirely"): the Forge's lava fall
-- (its crag, fall, pool and nook) is gone and `sec.lavaFall` has no host; its catalogue entry is not built
-- (Server/Secrets/Catalogue), so it is neither listed nor findable, and its saved id stays reserved.
-- Owner 2026-12-09 (Studio screenshot 37, "You call it a secret. It stood in literally the most visible
-- place in the zone"): the Birch hollow log is gone and `sec.hollowLog` has no host either (not built,
-- saved id kept).
Secrets.UNHOSTED = {
	["sec.lavaFall"] = "removed with the Forge's lava fall (owner 2026-12-09); no host",
	["sec.hollowLog"] = "removed with the Birch hollow log (owner 2026-12-09); no host",
} :: { [string]: string }

local M = Enum.Material
local hex = Color3.fromHex
local block = Props.block
local frame = Props.frame

-- Colours shared by several props
local SNOW = hex("#F4F8FC")
local STONE = hex("#A9A49A")
local WOOD = hex("#8A5A33")
local WOOD_DARK = hex("#5C3D28")
local DARK = hex("#2A2A2E")

-- A part at an arbitrary local frame `at` of `cf` (centre).
local function piece(
	m: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	at: CFrame,
	color: Color3,
	mat: Enum.Material?,
	shape: Enum.PartType?
): Part
	return Kit.part(m, name, size, cf * at, color, { material = mat or M.SmoothPlastic, shape = shape })
end

-- A ProximityPrompt with one verb and no object text (R28) on `part`.
local function addPrompt(part: BasePart, verb: string, hold: number)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = verb
	p.ObjectText = ""
	p.HoldDuration = hold
	p.MaxActivationDistance = Secrets.PROMPT_DISTANCE
	p.RequiresLineOfSight = true
	p.Parent = part
end

-- Props --------------------------------------------------------------------------------------------------
-- Each builder: (parent, pos on the ground or a ledge top, yaw, tint?) -> the model and the local
-- spots its anchor needs. Front is local -Z (the pivot's LookVector).

export type Built = {
	model: Model,
	at: Vector3, -- the anchor: the place's centre on its floor, the prompt's part or the dig spot
	promptPart: BasePart?,
	glow: CFrame?, -- chain props: where the lit look goes (a lantern's window, a star's face)
	emblem: CFrame?, -- chain props: where the next step's emblem shows (lantern cap, stone face)
}

-- A snowman with stick arms, a scarf and a carrot nose, among small drifts.
function Secrets.snowFriend(parent: Instance, pos: Vector3, yaw: number): Built
	local m = Kit.model(parent, "Snowman")
	local cf = frame(pos, yaw)
	block(m, "Drift1", cf, Vector3.new(5.4, 1.1, 3), -1.4, -0.3, 1.7, 0.3, SNOW, M.Snow)
	block(m, "Drift2", cf, Vector3.new(3.6, 0.8, 2.6), 2.1, -0.3, -1.3, -0.5, SNOW, M.Snow)
	block(m, "Drift3", cf, Vector3.new(2.4, 0.6, 2), -2.5, -0.2, -1.7, 1.1, SNOW, M.Snow)
	block(m, "Body", cf, Vector3.new(3.6, 2.8, 3.6), 0, 0, 0, 0.1, SNOW, M.Snow)
	block(m, "Middle", cf, Vector3.new(2.7, 2.3, 2.7), 0, 2.6, 0, -0.15, SNOW, M.Snow)
	block(m, "Head", cf, Vector3.new(2, 1.9, 2), 0, 4.7, 0, 0.12, SNOW, M.Snow)
	block(m, "Nose", cf, Vector3.new(0.45, 0.45, 1.3), 0, 5.4, -1.45, 0, hex("#F08A2E"))
	block(m, "EyeL", cf, Vector3.new(0.35, 0.35, 0.2), -0.45, 5.85, -1.0, 0, DARK)
	block(m, "EyeR", cf, Vector3.new(0.35, 0.35, 0.2), 0.45, 5.85, -1.0, 0, DARK)
	block(m, "Scarf", cf, Vector3.new(2.5, 0.5, 2.5), 0, 4.6, 0, -0.1, hex("#D9413A"), M.Fabric)
	block(m, "ScarfTail", cf, Vector3.new(0.6, 1.6, 0.25), 0.7, 3.25, -1.3, -0.1, hex("#D9413A"), M.Fabric)
	block(m, "ButtonA", cf, Vector3.new(0.35, 0.35, 0.2), 0, 3.25, -1.36, 0, DARK)
	block(m, "ButtonB", cf, Vector3.new(0.35, 0.35, 0.2), 0.05, 3.85, -1.36, 0, DARK)
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		piece(
			m,
			`Arm{s}`,
			cf,
			Vector3.new(2.4, 0.25, 0.25),
			CFrame.new(side * 2.2, 3.9, 0) * CFrame.Angles(0, 0, side * 0.6),
			WOOD_DARK,
			M.Wood
		)
		piece(
			m,
			`Twig{s}`,
			cf,
			Vector3.new(0.2, 0.9, 0.2),
			CFrame.new(side * 3.05, 4.75, 0.05) * CFrame.Angles(0, 0, -side * 0.5),
			WOOD_DARK,
			M.Wood
		)
	end
	return { model = Props.finish(m, pos, yaw, "Snowman"), at = pos }
end

-- A stone well with a small roof, a bucket and ice in the shaft, half in a drift.
function Secrets.well(parent: Instance, pos: Vector3, yaw: number): Built
	local m = Kit.model(parent, "Well")
	local cf = frame(pos, yaw)
	local stone, stone2 = hex("#9A958C"), hex("#B3ADA2")
	block(m, "WallN", cf, Vector3.new(4.4, 2.4, 0.9), 0, 0, -1.75, 0, stone, M.Cobblestone)
	block(m, "WallS", cf, Vector3.new(4.4, 2.5, 0.9), 0, 0, 1.75, 0, stone2, M.Cobblestone)
	block(m, "WallW", cf, Vector3.new(0.9, 2.3, 2.62), -1.75, 0, 0, 0, stone2, M.Cobblestone)
	block(m, "WallE", cf, Vector3.new(0.9, 2.35, 2.62), 1.75, 0, 0, 0, stone, M.Cobblestone)
	-- the shaft frozen to the brim: a column of ice and a cap that bulges over the rim, so the prompt's
	-- part (the cap) is in plain sight over the walls (RequiresLineOfSight rays reach its centre)
	block(m, "IceFill", cf, Vector3.new(2.5, 2.42, 2.5), 0, 0, 0, 0, hex("#A9D6EA"), M.Ice)
	local ice = block(m, "Ice", cf, Vector3.new(2.5, 0.62, 2.5), 0, 2.28, 0, 0.08, hex("#BFE4F2"), M.Ice)
	block(m, "PostW", cf, Vector3.new(0.5, 4.9, 0.5), -1.75, 2.3, 0, 0, WOOD, M.Wood)
	block(m, "PostE", cf, Vector3.new(0.5, 4.95, 0.5), 1.75, 2.35, 0, 0, WOOD, M.Wood)
	block(m, "Crossbar", cf, Vector3.new(4.2, 0.4, 0.4), 0, 5.9, 0, 0, WOOD_DARK, M.Wood)
	block(m, "Ridge", cf, Vector3.new(5.4, 0.4, 0.4), 0, 7.35, 0, 0, WOOD_DARK, M.Wood)
	for side = -1, 1, 2 do
		piece(
			m,
			if side < 0 then "RoofN" else "RoofS",
			cf,
			Vector3.new(5.2, 0.35, 2.3),
			CFrame.new(0, 7.05, side * 0.95) * CFrame.Angles(side * 0.5, 0, 0),
			hex("#8A3E2E"),
			M.WoodPlanks
		)
	end
	block(m, "Rope", cf, Vector3.new(0.15, 1.75, 0.15), 0.35, 4.2, 0, 0, hex("#C9B48A"), M.Fabric)
	block(m, "Bucket", cf, Vector3.new(0.9, 0.9, 0.9), 0.35, 3.35, 0, 0.3, hex("#7A7F86"), M.Metal)
	block(m, "Handle", cf, Vector3.new(1, 0.15, 0.15), 0.35, 4.2, 0, 0.3, hex("#5A5E64"), M.Metal)
	block(m, "Drift1", cf, Vector3.new(3.2, 1.8, 5), 2.6, -0.3, 0.2, 0.15, SNOW, M.Snow)
	block(m, "Drift2", cf, Vector3.new(2.4, 1.1, 3.4), 3.8, -0.3, -1.3, -0.4, SNOW, M.Snow)
	block(m, "Drift3", cf, Vector3.new(2, 0.8, 2.2), 2.3, -0.2, 2.8, 0.7, SNOW, M.Snow)
	addPrompt(ice, "Warm", 1.5)
	return { model = Props.finish(m, pos, yaw, "Well"), at = ice.Position, promptPart = ice }
end

-- A tipped ore cart on a short bit of rail with a pick, spilled ore and a miner's lunchbox. The ore is
-- plain amber, not Neon (owner 2026-12-09: no glow advertises a secret).
function Secrets.oreCart(parent: Instance, pos: Vector3, yaw: number, ore: Color3): Built
	local m = Kit.model(parent, "OreCart")
	local cf = frame(pos, yaw)
	local metal = hex("#6E7178")
	for k, z in { -2.4, 0.1, 2.3 } do
		block(m, `Sleeper{k}`, cf, Vector3.new(3.4, 0.25, 0.6), -1.6, 0, z, 0.03 * k, WOOD_DARK, M.Wood)
	end
	block(m, "RailL", cf, Vector3.new(0.3, 0.3, 7), -2.7, 0.25, 0, 0, metal, M.Metal)
	block(m, "RailR", cf, Vector3.new(0.3, 0.3, 7), -0.5, 0.25, 0, 0, metal, M.Metal)
	-- the cart lies on its side beside the rails, its mouth away from them, wheels in the air
	local body = cf * CFrame.new(1.4, 1.9, 0.4) * CFrame.Angles(0, 0.25, math.rad(-80))
	Kit.part(m, "Body", Vector3.new(3.6, 2.4, 5), body, WOOD, { material = M.WoodPlanks })
	Kit.part(m, "Mouth", Vector3.new(3.2, 0.12, 4.6), body * CFrame.new(0, 1.2, 0), hex("#2A1E16"))
	for k, w in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		-- stepped plank wheels (Kit.wheelPieces; map-wide pass 2026-12-09: no round parts)
		local wf = body * CFrame.new(w.X * 1.6, -1.35, w.Y * 1.6) * CFrame.Angles(0, 0, math.rad(90))
		for _, wp in Kit.wheelPieces(1.4, 0.4) do
			Kit.part(
				m,
				`Wheel{k}{wp.suffix}`,
				wp.size,
				wf * wp.offset,
				if wp.suffix == "Hub" then hex("#55555C") else hex("#3A3A40"),
				{ material = M.Metal }
			)
		end
	end
	block(m, "Ore1", cf, Vector3.new(1, 0.9, 1), 3.9, 0, 1.6, 0.4, ore, M.SmoothPlastic)
	block(m, "Ore2", cf, Vector3.new(0.8, 0.7, 0.9), 4.3, 0, -0.7, 1.1, ore, M.SmoothPlastic)
	block(m, "Ore3", cf, Vector3.new(0.7, 0.6, 0.7), 3.6, 0, -2.0, 0.2, ore, M.SmoothPlastic)
	block(m, "PickHandle", cf, Vector3.new(0.3, 0.3, 3.2), -4.1, 0, 0.6, 0.55, WOOD, M.Wood)
	block(m, "PickHead", cf, Vector3.new(1.8, 0.35, 0.35), -3.3, 0, 1.95, 0.55, metal, M.Metal)
	block(m, "Lunchbox", cf, Vector3.new(1, 0.7, 0.7), -3.4, 0, -2.7, 0.3, hex("#3F6FAE"), M.Metal)
	block(m, "LunchHandle", cf, Vector3.new(0.6, 0.18, 0.15), -3.4, 0.7, -2.7, 0.3, hex("#2A2E36"), M.Metal)
	return { model = Props.finish(m, pos, yaw, "OreCart"), at = pos }
end

-- A stone cairn with a ribbon on a stick (stands on a terrace top: Elevated).
function Secrets.cairn(parent: Instance, pos: Vector3, yaw: number, stone: Color3): Built
	local m = Kit.model(parent, "Cairn")
	local cf = frame(pos, yaw)
	local tones = { stone, Props.shade(stone, 1.12), Props.shade(stone, 0.92) }
	local stack = {
		{ s = Vector3.new(2.6, 0.7, 2.2), y = 0, t = 0.2 },
		{ s = Vector3.new(2.1, 0.6, 1.8), y = 0.65, t = -0.3 },
		{ s = Vector3.new(1.7, 0.6, 1.4), y = 1.2, t = 0.5 },
		{ s = Vector3.new(1.2, 0.5, 1.0), y = 1.75, t = -0.1 },
		{ s = Vector3.new(0.8, 0.45, 0.7), y = 2.2, t = 0.7 },
	}
	for k, st in stack do
		block(m, `Stone{k}`, cf, st.s, 0.05 * k, st.y, -0.04 * k, st.t, tones[(k - 1) % 3 + 1], M.Slate)
	end
	block(m, "Stick", cf, Vector3.new(0.2, 2.6, 0.2), 0.2, 2.5, -0.2, 0, WOOD, M.Wood)
	block(m, "Knot", cf, Vector3.new(0.35, 0.3, 0.35), 0.2, 4.6, -0.2, 0.4, hex("#D9413A"), M.Fabric)
	block(m, "Ribbon", cf, Vector3.new(0.1, 1.2, 0.5), 0.36, 3.7, -0.05, 0.4, hex("#D9413A"), M.Fabric)
	block(m, "PebbleA", cf, Vector3.new(0.6, 0.4, 0.5), 1.6, 0, 0.9, 0.6, tones[2], M.Slate)
	block(m, "PebbleB", cf, Vector3.new(0.5, 0.35, 0.6), -1.4, 0, -1.0, 1.2, tones[3], M.Slate)
	local out = Props.finish(m, pos, yaw, "Cairn")
	out:SetAttribute("Elevated", "on a terrace top")
	return { model = out, at = pos }
end

-- A ship's bell wrapped in frozen seaweed on a driftwood frame.
function Secrets.tideBell(parent: Instance, pos: Vector3, yaw: number): Built
	local m = Kit.model(parent, "TideBell")
	local cf = frame(pos, yaw)
	local drift, bronze, weed = hex("#B8AC98"), hex("#B88A3A"), hex("#3E8E7E")
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		block(m, `Foot{s}`, cf, Vector3.new(1.4, 0.8, 1.6), side * 2.2, 0, 0, 0.2 * side, hex("#D9CBB0"), M.Limestone)
		block(m, `Post{s}`, cf, Vector3.new(0.6, 5.6, 0.6), side * 2.2, 0.6, 0, 0.1 * side, drift, M.Wood)
	end
	block(m, "Beam", cf, Vector3.new(5.4, 0.6, 0.6), 0, 5.8, 0, 0, drift, M.Wood)
	block(m, "Rope", cf, Vector3.new(0.15, 0.75, 0.15), 0, 5.15, 0, 0, hex("#C9B48A"), M.Fabric)
	block(m, "Crown", cf, Vector3.new(0.5, 0.4, 0.5), 0, 4.95, 0, 0, bronze, M.Metal)
	local bell = block(m, "Bell", cf, Vector3.new(1.5, 1.8, 1.5), 0, 3.25, 0, 0, bronze, M.Metal)
	block(m, "Lip", cf, Vector3.new(1.9, 0.35, 1.9), 0, 3.1, 0, 0, Props.shade(bronze, 0.85), M.Metal)
	block(m, "Clapper", cf, Vector3.new(0.35, 0.6, 0.35), 0, 2.6, 0, 0, hex("#5A4A2A"), M.Metal)
	block(m, "WeedL", cf, Vector3.new(0.78, 1.6, 0.78), -2.2, 2.0, 0, 0.3, weed, M.Glacier)
	block(m, "WeedR", cf, Vector3.new(0.78, 1.2, 0.78), 2.2, 3.6, 0, -0.4, weed, M.Glacier)
	block(m, "WeedBell", cf, Vector3.new(1.62, 0.3, 1.62), 0, 4.7, 0, 0.4, weed, M.Glacier)
	addPrompt(bell, "Ring", 0)
	return { model = Props.finish(m, pos, yaw, "TideBell"), at = bell.Position, promptPart = bell }
end

-- A small rock cave (7.6 studs under the roof) with a twig nest and three painted pebbles, its mouth half
-- hidden by a fallen pine.
function Secrets.rockHollow(parent: Instance, pos: Vector3, yaw: number, rock: Color3): Built
	local m = Kit.model(parent, "RockHollow")
	local cf = frame(pos, yaw)
	local rock2 = Props.shade(rock, 1.12)
	block(m, "Back", cf, Vector3.new(9, 8, 1.6), 0, 0, 3.2, 0, rock, M.Rock)
	block(m, "SideL", cf, Vector3.new(1.6, 8.2, 6.4), -4.0, 0, 0, 0, rock2, M.Rock)
	block(m, "SideR", cf, Vector3.new(1.6, 7.8, 6.4), 4.0, 0, 0, 0, rock, M.Rock)
	block(m, "Roof", cf, Vector3.new(9.8, 1.4, 7.6), 0, 7.6, 0.2, 0.04, rock2, M.Rock)
	block(m, "Roof2", cf, Vector3.new(6, 1.2, 4), -0.8, 8.8, 1.0, 0.3, rock, M.Rock)
	block(m, "RoofSnow", cf, Vector3.new(7.6, 0.4, 2.6), 0.8, 8.9, -2.2, 0.04, SNOW, M.Snow)
	block(m, "RubbleA", cf, Vector3.new(1.6, 1.2, 1.4), -4.4, 0, -4.0, 0.5, rock2, M.Rock)
	block(m, "RubbleB", cf, Vector3.new(1.2, 0.9, 1.0), -3.1, 0, -4.9, 1.2, rock, M.Rock)
	-- the fallen pine: trunk out in front, its crown across the right half of the mouth
	block(m, "Trunk", cf, Vector3.new(1, 1, 6), 3.2, 0, -7.4, 0.2, hex("#6A4226"), M.Wood)
	local leaf = hex("#2E6B4A")
	block(m, "Crown1", cf, Vector3.new(2.6, 2.2, 2.4), 1.7, 0, -3.9, 0.3, leaf, M.Grass)
	block(m, "Crown2", cf, Vector3.new(2.0, 1.8, 2.0), 1.4, 1.6, -4.1, -0.2, Props.shade(leaf, 1.12), M.Grass)
	block(m, "Crown3", cf, Vector3.new(1.6, 1.4, 1.6), 2.7, 0, -5.2, 0.6, leaf, M.Grass)
	-- the nest inside: a ring of twigs and three painted pebbles
	local twig = hex("#6A4A2A")
	block(m, "TwigN", cf, Vector3.new(1.5, 0.35, 0.3), 0, 0, 0.1, 0.1, twig, M.Wood)
	block(m, "TwigS", cf, Vector3.new(1.5, 0.4, 0.3), 0.05, 0, 1.3, -0.1, twig, M.Wood)
	block(m, "TwigW", cf, Vector3.new(0.3, 0.38, 1.3), -0.62, 0, 0.7, 0.1, twig, M.Wood)
	block(m, "TwigE", cf, Vector3.new(0.3, 0.36, 1.3), 0.66, 0, 0.7, -0.1, twig, M.Wood)
	block(m, "PebbleA", cf, Vector3.new(0.4, 0.3, 0.35), -0.2, 0, 0.55, 0.3, hex("#4F7DD6"))
	block(m, "PebbleB", cf, Vector3.new(0.35, 0.28, 0.4), 0.22, 0, 0.8, 1.0, hex("#F2C94C"))
	block(m, "PebbleC", cf, Vector3.new(0.38, 0.26, 0.36), 0, 0, 0.42, 0.6, hex("#F07AA8"))
	return { model = Props.finish(m, pos, yaw, "RockHollow"), at = (cf * CFrame.new(0, 0, -0.4)).Position }
end

-- The rock a free-standing hideout is set into (world lint debt 2026-12-09: the Owl's Hollow and the Echo
-- Cave stood as boxes in the open, LogicLint orphan, the pattern the owner caught in the Forge's old lava
-- nook). `d` describes the niche in its own frame (front -Z): `back` its back slab's outer face, `half` its
-- side walls' outer half width, `mouth` where the side walls end at the front, `h` its wall height. Two
-- masses behind take the back 0.2 into them, a cheek each side takes a side wall (the walls' front ends
-- stay in view as the mouth's jambs), a lower shoulder on the left and a boulder on the right break the
-- outline, a crown and snow sit on top. Nothing stands in front of the mouth.
export type Hideout = { back: number, half: number, mouth: number, h: number }
Secrets.HOLLOW = { back = 4.0, half = 4.8, mouth = -3.2, h = 8 } :: Hideout
Secrets.ECHO = { back = 4.8, half = 5.5, mouth = -3.8, h = 9 } :: Hideout
function Secrets.hideoutCrag(parent: Instance, pos: Vector3, yaw: number, rock: Color3, d: Hideout): Model
	local m = Kit.model(parent, "HideoutCrag")
	local cf = frame(pos, yaw)
	local rock2, rock3 = Props.shade(rock, 1.1), Props.shade(rock, 0.92)
	local z0, hx, h = d.back - 0.2, d.half, d.h
	local wA, wB = hx + 3.0, hx + 2.0
	-- the back masses each in two courses (Studio review 2026-12-09, V35: seen from behind they were one
	-- flat near-black face): the upper course lighter and set 0.4 in from the lower's back face, a strip of
	-- snow on the ledge between them, so the back has a lit ledge line and two values on each mass. The
	-- front faces (into the niche's back) are unchanged.
	local hA, hB = h + 2.6, h + 1.2
	local aLow, bLow = hA * 0.46, hB * 0.58
	block(m, "BackA", cf, Vector3.new(wA, aLow, 5.4), 1.5 - wA / 2, 0, z0 + 2.7, 0, rock, M.Rock)
	block(
		m,
		"BackA2",
		cf,
		Vector3.new(wA, hA - aLow, 5.0),
		1.5 - wA / 2,
		aLow,
		z0 + 2.5,
		0,
		Props.shade(rock, 1.24),
		M.Rock
	)
	block(m, "BackSnowA", cf, Vector3.new(wA - 1.6, 0.3, 0.36), 1.9 - wA / 2, aLow, z0 + 5.18, 0, SNOW, M.Snow)
	block(m, "BackB", cf, Vector3.new(wB, bLow, 4.6), wB / 2 - 0.2, 0, z0 + 2.2, -0.06, rock3, M.Rock)
	block(m, "BackB2", cf, Vector3.new(wB, hB - bLow, 4.2), wB / 2 - 0.2, bLow, z0 + 2.0, -0.06, rock2, M.Rock)
	local cl0, cl1 = d.mouth + 0.6, z0 + 2.0
	block(m, "CheekL", cf, Vector3.new(3.8, h + 0.6, cl1 - cl0), -(hx + 1.7), 0, (cl0 + cl1) / 2, 0, rock2, M.Rock)
	local cr0, cr1 = d.mouth + 1.0, z0 + 1.0
	block(m, "CheekR", cf, Vector3.new(3.4, h - 0.6, cr1 - cr0), hx + 1.5, 0, (cr0 + cr1) / 2, 0.05, rock3, M.Rock)
	block(m, "Shoulder", cf, Vector3.new(3.0, h * 0.55, 5.2), -(hx + 4.9), 0, z0 + 0.4, 0.12, rock3, M.Rock)
	Kit.part(
		m,
		"Boulder",
		Vector3.new(2.2, 1.7, 2.0),
		cf * CFrame.new(hx + 4.6, 0.6, z0 + 3.4) * CFrame.Angles(0.1, 0.7, -0.12),
		rock2,
		{ material = M.Rock }
	)
	local crownY = h + 2.3
	block(m, "Crown", cf, Vector3.new(4.8, 2.2, 4.0), -hx * 0.3, crownY, z0 + 2.9, 0.14, rock2, M.Rock)
	block(m, "SnowA", cf, Vector3.new(4.0, 0.4, 3.2), -hx * 0.3, crownY + 2.2, z0 + 2.9, 0.14, SNOW, M.Snow)
	block(m, "SnowB", cf, Vector3.new(hx + 0.6, 0.35, 3.4), wB / 2, h + 1.2, z0 + 2.4, -0.06, SNOW, M.Snow)
	block(m, "SnowC", cf, Vector3.new(3.0, 0.35, 4.6), -(hx + 1.7), h + 0.6, (cl0 + cl1) / 2 + 0.4, 0, SNOW, M.Snow)
	return Props.finish(m, pos, yaw, "Outcrop")
end

-- A frosted stone toad as big as a player, asleep under a giant mushroom cap.
function Secrets.mushroomToad(parent: Instance, pos: Vector3, yaw: number, capColor: Color3): Built
	local m = Kit.model(parent, "MushroomToad")
	local cf = frame(pos, yaw)
	local stem = hex("#E8DCF2")
	block(m, "StemBase", cf, Vector3.new(3.2, 1.2, 3.2), 2.6, 0, 2.2, 0.2, stem)
	block(m, "Stem", cf, Vector3.new(2.4, 9, 2.4), 2.6, 0, 2.2, 0.1, stem)
	block(m, "Gills", cf, Vector3.new(9, 0.5, 9), 1.2, 8.6, 1.0, 0.2, Props.shade(capColor, 0.7))
	block(m, "Cap", cf, Vector3.new(10, 2.6, 10), 1.2, 9.0, 1.0, 0.2, capColor)
	block(m, "CapTop", cf, Vector3.new(6.4, 1.2, 6.4), 1.0, 11.5, 1.1, 0.6, Props.shade(capColor, 1.08))
	block(m, "SpotA", cf, Vector3.new(1.4, 0.3, 1.4), 3.6, 11.5, 3.2, 0.4, hex("#F7F0FF"))
	block(m, "SpotB", cf, Vector3.new(1.2, 0.3, 1.2), 0.2, 12.6, 0.2, 0.9, hex("#F7F0FF"))
	local toad, toad2 = hex("#8E9A8C"), hex("#7C887A")
	block(m, "Body", cf, Vector3.new(4.6, 2.8, 5.0), -0.6, 0, -0.4, 0.1, toad, M.Slate)
	local head = block(m, "Head", cf, Vector3.new(3.6, 1.8, 2.2), -0.6, 2.2, -2.6, 0.1, toad2, M.Slate)
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		local x = -0.6 + side * 1.0
		block(m, `Eye{s}`, cf, Vector3.new(1.0, 0.9, 1.0), x, 3.8, -2.6, 0.1, toad, M.Slate)
		block(m, `Lid{s}`, cf, Vector3.new(0.8, 0.12, 0.12), x - 0.05, 4.2, -3.16, 0.1, DARK)
		block(m, `Hand{s}`, cf, Vector3.new(1.2, 1.2, 1.4), -0.6 + side * 2.1, 0, -2.4, 0.1, toad2, M.Slate)
		block(m, `Haunch{s}`, cf, Vector3.new(1.6, 1.8, 2.6), -0.6 + side * 2.4, 0, 0.8, 0.1, toad2, M.Slate)
	end
	block(m, "Mouth", cf, Vector3.new(2.6, 0.15, 0.12), -0.72, 2.7, -3.74, 0.1, DARK)
	block(m, "Frost", cf, Vector3.new(3.4, 0.35, 3.6), -0.6, 2.7, 0.4, 0.1, SNOW, M.Snow)
	addPrompt(head, "Warm", 1.5)
	return { model = Props.finish(m, pos, yaw, "MushroomToad"), at = head.Position, promptPart = head }
end

-- A side cave behind a narrow gap (3.6 wide, 7 tall: tall avatars fit) between two mushroom columns,
-- with a still pool and glowing pebbles (Neon parts only, no lights).
function Secrets.echoCave(parent: Instance, pos: Vector3, yaw: number, rock: Color3): Built
	local m = Kit.model(parent, "CaveGrotto")
	local cf = frame(pos, yaw)
	local rock2 = Props.shade(rock, 1.15)
	block(m, "Back", cf, Vector3.new(11, 9, 1.6), 0, 0, 4.0, 0, rock, M.Rock)
	block(m, "SideL", cf, Vector3.new(1.6, 8.9, 8.4), -4.7, 0, 0.4, 0, rock2, M.Rock)
	block(m, "SideR", cf, Vector3.new(1.6, 8.8, 8.4), 4.7, 0, 0.4, 0, rock2, M.Rock)
	block(m, "Roof", cf, Vector3.new(11.8, 1.6, 9.2), 0, 8.7, 0.4, 0, rock, M.Rock)
	block(m, "Roof2", cf, Vector3.new(7, 1.2, 5), 0.6, 10.1, 1.2, 0.25, rock2, M.Rock)
	block(m, "FrontL", cf, Vector3.new(2.6, 8.8, 1.4), -3.1, 0, -3.4, 0, rock2, M.Rock)
	block(m, "FrontR", cf, Vector3.new(2.5, 8.75, 1.4), 3.05, 0, -3.4, 0, rock2, M.Rock)
	block(m, "Lintel", cf, Vector3.new(4.0, 1.7, 1.5), 0, 7.0, -3.4, 0, rock, M.Rock)
	-- mushrooms by the mouth, not a matched pair of gate posts (Studio review 2026-12-09, V37): one tall
	-- one on the left, stood forward, and a clump of two small ones low on the right, clear of the rock
	local stem = hex("#E8DCF2")
	block(m, "StemTall", cf, Vector3.new(1.4, 8.6, 1.4), -3.3, 0, -5.4, 0.2, stem)
	block(m, "CapTall", cf, Vector3.new(3.6, 1.1, 3.6), -3.3, 8.6, -5.4, 0.35, hex("#E86FB3"))
	block(m, "CapTallTop", cf, Vector3.new(2.3, 0.7, 2.3), -3.1, 9.7, -5.3, 0.9, Props.shade(hex("#E86FB3"), 1.1))
	block(m, "CapTallSpot1", cf, Vector3.new(0.6, 0.3, 0.6), -3.55, 10.25, -5.75, 0.9, hex("#F7F0FF"))
	block(m, "CapTallSpot2", cf, Vector3.new(0.5, 0.3, 0.5), -2.55, 10.25, -5.0, 0.9, hex("#F7F0FF"))
	block(m, "StemSmall", cf, Vector3.new(0.8, 3.0, 0.8), 3.5, 0, -5.5, -0.1, stem)
	block(m, "CapSmall", cf, Vector3.new(2.0, 0.7, 2.0), 3.5, 3.0, -5.5, 0.15, hex("#6FC7E8"))
	block(m, "StemTiny", cf, Vector3.new(0.6, 1.6, 0.6), 4.9, 0, -5.0, 0.4, stem)
	block(m, "CapTiny", cf, Vector3.new(1.4, 0.5, 1.4), 4.9, 1.6, -5.0, 0.55, hex("#B88AF0"))
	block(m, "Rim", cf, Vector3.new(4.6, 0.5, 3.4), 0.4, 0, 1.4, 0.2, hex("#3A3450"), M.Rock)
	block(m, "Water", cf, Vector3.new(3.8, 0.12, 2.6), 0.4, 0.5, 1.4, 0.2, hex("#1E3550"), M.Glass)
	local glow = { hex("#4DEBB0"), hex("#8FFFE0") }
	local pebbles = {
		Vector3.new(-0.6, 0.55, 1.0),
		Vector3.new(1.2, 0.55, 1.8),
		Vector3.new(0.3, 0.55, 2.2),
		Vector3.new(-2.2, 0, 2.6),
		Vector3.new(2.7, 0, 2.3),
	}
	for k, q in pebbles do
		block(m, `Glow{k}`, cf, Vector3.new(0.35, 0.25, 0.35), q.X, q.Y, q.Z, k * 0.7, glow[k % 2 + 1], M.Neon)
	end
	return { model = Props.finish(m, pos, yaw, "CaveGrotto"), at = (cf * CFrame.new(0, 0, 0.4)).Position }
end

-- An overturned wooden sled with a rope and an unlit lantern, behind a snow drift.
function Secrets.lostSled(parent: Instance, pos: Vector3, yaw: number): Built
	local m = Kit.model(parent, "Sled")
	local cf = frame(pos, yaw)
	block(m, "Drift1", cf, Vector3.new(6, 2.2, 3.2), 0, -0.3, 2.6, 0.1, SNOW, M.Snow)
	block(m, "Drift2", cf, Vector3.new(4, 1.5, 2.4), 2.6, -0.3, 1.2, -0.4, SNOW, M.Snow)
	block(m, "Drift3", cf, Vector3.new(3, 1.0, 2), -2.8, -0.2, 1.6, 0.6, SNOW, M.Snow)
	local wood = hex("#B07A4A")
	for k, x in { -0.9, 0, 0.9 } do
		block(m, `Slat{k}`, cf, Vector3.new(0.8, 0.3, 5.0), x, 0, -0.2 + 0.03 * k, 0.02 * k, wood, M.WoodPlanks)
	end
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		block(m, `Board{s}`, cf, Vector3.new(0.3, 0.8, 4.4), side * 1.1, 0.3, -0.1, 0, WOOD_DARK, M.Wood)
		block(m, `Runner{s}`, cf, Vector3.new(0.3, 0.3, 5.6), side * 1.1, 1.1, -0.1, 0, hex("#7A7F86"), M.Metal)
		block(m, `Curl{s}`, cf, Vector3.new(0.3, 0.9, 0.3), side * 1.1, 0.5, -2.75, 0, hex("#7A7F86"), M.Metal)
	end
	block(m, "Rope", cf, Vector3.new(0.2, 0.2, 2.6), 0.4, 0, -3.9, 0.5, hex("#C9B48A"), M.Fabric)
	block(m, "RopeLoop", cf, Vector3.new(0.2, 0.2, 1.2), 1.15, 0, -4.9, -0.6, hex("#C9B48A"), M.Fabric)
	block(m, "LanternBase", cf, Vector3.new(0.9, 0.2, 0.9), -2.2, 0, -1.8, 0.3, DARK, M.Metal)
	block(m, "LanternGlass", cf, Vector3.new(0.7, 1.0, 0.7), -2.2, 0.2, -1.8, 0.3, hex("#DDE8F0"), M.Glass)
	block(m, "LanternCap", cf, Vector3.new(0.95, 0.25, 0.95), -2.2, 1.2, -1.8, 0.3, DARK, M.Metal)
	block(m, "LanternHandle", cf, Vector3.new(0.15, 0.5, 0.6), -2.2, 1.45, -1.8, 0.3, DARK, M.Metal)
	return { model = Props.finish(m, pos, yaw, "Sled"), at = pos }
end

-- A small shrine roof over a hanging gong, behind a gold-trimmed screen with a gap in it.
function Secrets.shrine(parent: Instance, pos: Vector3, yaw: number, gold: Color3): Built
	local m = Kit.model(parent, "Shrine")
	local cf = frame(pos, yaw)
	local marble, lacquer = hex("#F2EEE4"), hex("#B5403A")
	block(m, "Platform", cf, Vector3.new(6, 0.6, 5), 0, 0, 1.5, 0, marble, M.Marble)
	block(m, "PostL", cf, Vector3.new(0.6, 5.4, 0.6), -2.4, 0.6, 0.1, 0, lacquer, M.Wood)
	block(m, "PostR", cf, Vector3.new(0.6, 5.45, 0.6), 2.4, 0.6, 0.1, 0, lacquer, M.Wood)
	block(m, "BackPanel", cf, Vector3.new(5.4, 5.4, 0.4), 0, 0.6, 3.6, 0, hex("#E6E1D3"), M.Marble)
	block(m, "Roof", cf, Vector3.new(7.2, 0.6, 5.8), 0, 6.0, 1.7, 0, hex("#8A3E2E"), M.ClayRoofTiles)
	block(m, "Roof2", cf, Vector3.new(5.2, 0.6, 4.2), 0, 6.55, 1.7, 0, hex("#7A3428"), M.ClayRoofTiles)
	block(m, "Ridge", cf, Vector3.new(1.2, 0.5, 1.2), 0, 7.1, 1.7, math.rad(45), gold, M.Foil)
	block(m, "Crossbar", cf, Vector3.new(5.4, 0.35, 0.35), 0, 5.2, 0.1, 0, lacquer, M.Wood)
	piece(
		m,
		"Gong",
		cf,
		Vector3.new(0.25, 2.2, 2.2),
		CFrame.new(0, 3.2, 0.1) * CFrame.Angles(0, math.rad(90), 0),
		hex("#D9A23A"),
		M.Metal,
		Enum.PartType.Cylinder
	)
	local boss = piece(
		m,
		"Boss",
		cf,
		Vector3.new(0.3, 0.8, 0.8),
		CFrame.new(0, 3.2, -0.05) * CFrame.Angles(0, math.rad(90), 0),
		hex("#B8862E"),
		M.Metal,
		Enum.PartType.Cylinder
	)
	block(m, "CordL", cf, Vector3.new(0.1, 1.0, 0.1), -0.6, 4.22, 0.1, 0, hex("#C9B48A"), M.Fabric)
	block(m, "CordR", cf, Vector3.new(0.1, 1.0, 0.1), 0.6, 4.22, 0.1, 0, hex("#C9B48A"), M.Fabric)
	block(m, "MalletHandle", cf, Vector3.new(1.4, 0.2, 0.2), 1.5, 0.6, -0.5, 0.3, WOOD, M.Wood)
	block(m, "MalletHead", cf, Vector3.new(0.5, 0.5, 0.5), 2.2, 0.6, -0.75, 0.3, hex("#E6E1D3"), M.Fabric)
	-- the gold frame in front, a gap in its middle
	block(m, "ScreenL", cf, Vector3.new(4.0, 3.6, 0.5), -3.6, 0, -4.0, 0, marble, M.Marble)
	block(m, "ScreenTrimL", cf, Vector3.new(4.3, 0.4, 0.7), -3.6, 3.6, -4.0, 0, gold, M.Foil)
	block(m, "ScreenR", cf, Vector3.new(3.4, 3.4, 0.5), 3.4, 0, -4.2, 0, marble, M.Marble)
	block(m, "ScreenTrimR", cf, Vector3.new(3.7, 0.4, 0.7), 3.4, 3.4, -4.2, 0, gold, M.Foil)
	addPrompt(boss, "Ring", 0)
	return { model = Props.finish(m, pos, yaw, "Shrine"), at = boss.Position, promptPart = boss }
end

-- An old stone lantern (the Lantern Path chain): a step is warmed at its firebox. `moss` tints the
-- growth on its cap to the zone.
function Secrets.stoneLantern(parent: Instance, pos: Vector3, yaw: number, moss: Color3, elevated: boolean?): Built
	local m = Kit.model(parent, "StoneLantern")
	local cf = frame(pos, yaw)
	local stone2 = Props.shade(STONE, 1.1)
	block(m, "RockA", cf, Vector3.new(0.9, 0.5, 0.8), 1.25, 0, 0.6, 0.5, Props.shade(STONE, 0.9), M.Slate)
	block(m, "RockB", cf, Vector3.new(0.7, 0.4, 0.8), -1.1, 0, -0.9, 1.1, stone2, M.Slate)
	block(m, "Base", cf, Vector3.new(1.8, 0.6, 1.8), 0, 0, 0, 0, STONE, M.Slate)
	block(m, "Pillar", cf, Vector3.new(0.8, 2.25, 0.8), 0, 0.6, 0, 0, stone2, M.Slate)
	block(m, "Shelf", cf, Vector3.new(1.6, 0.4, 1.6), 0, 2.8, 0, 0, STONE, M.Slate)
	block(m, "Firebox", cf, Vector3.new(1.3, 1.2, 1.3), 0, 3.2, 0, 0, stone2, M.Slate)
	local window = block(m, "Window", cf, Vector3.new(0.7, 0.6, 0.12), 0, 3.5, -0.68, 0, DARK)
	block(m, "Cap", cf, Vector3.new(2.2, 0.45, 2.2), 0, 4.4, 0, math.rad(45), STONE, M.Slate)
	block(m, "Cap2", cf, Vector3.new(1.3, 0.6, 1.3), 0, 4.8, 0, 0.1, stone2, M.Slate)
	block(m, "Finial", cf, Vector3.new(0.45, 0.5, 0.45), 0, 5.4, 0, 0.3, STONE, M.Slate)
	block(m, "Moss", cf, Vector3.new(1.5, 0.2, 1.1), 0.35, 4.75, 0.3, 0.2, moss, M.Grass)
	addPrompt(window, "Warm", 1)
	local out = Props.finish(m, pos, yaw, "StoneLantern")
	if elevated then
		out:SetAttribute("Elevated", "on a terrace top")
	end
	return {
		model = out,
		at = window.Position,
		promptPart = window,
		glow = cf * CFrame.new(0, 3.8, -0.77),
		-- the upper cap's front face (Cap2: 0.6 tall from 4.8, turned 0.1, 0.65 to its face)
		emblem = cf * CFrame.new(0, 5.1, 0) * CFrame.Angles(0, 0.1, 0) * CFrame.new(0, 0, -0.65),
	}
end

-- A carved star stone set in the ground (the Star Stones chain): a step is standing on it. `hub`: the
-- lobby's look (owner 2026-12-10, Studio check of build 62: the hub folds Rock into its cobblestone, so the
-- slate stone read as a dark cobble slab like its cover); painted in the light grey the zones' stones show
-- (their slate under the rock role's lift), the hub having no room for a ninth material.
function Secrets.starStone(parent: Instance, pos: Vector3, yaw: number, elevated: boolean?, hub: boolean?): Built
	local m = Kit.model(parent, "StarStone")
	local cf = frame(pos, yaw)
	local slabTop = 0.4
	local mat = if hub then M.SmoothPlastic else M.Slate
	local slab = if hub then hex("#A7AAAF") else hex("#8E8A82")
	local stone = if hub then hex("#9A9DA3") else STONE
	block(m, "Slab", cf, Vector3.new(4, 0.7, 4), 0, -0.3, 0, 0.1, slab, mat)
	local carve = if hub then hex("#E4E4E0") else hex("#D8D2C4")
	block(m, "Centre", cf, Vector3.new(1.0, 0.2, 1.0), 0, slabTop - 0.02, 0, math.rad(45), carve, mat)
	for k = 0, 4 do
		local a = math.rad(90 + 72 * k)
		piece(
			m,
			`Point{k + 1}`,
			cf,
			Vector3.new(0.45, 0.2, 1.1),
			CFrame.new(math.cos(a) * 0.85, slabTop + 0.08, -math.sin(a) * 0.85) * CFrame.Angles(0, a - math.pi / 2, 0),
			carve,
			mat
		)
	end
	block(m, "PebbleA", cf, Vector3.new(0.6, 0.35, 0.5), 2.3, 0, 0.9, 0.5, stone, mat)
	block(m, "PebbleB", cf, Vector3.new(0.5, 0.3, 0.6), -2.1, 0, -1.6, 1.3, Props.shade(stone, 0.9), mat)
	block(m, "PebbleC", cf, Vector3.new(0.55, 0.3, 0.45), 0.4, 0, 2.35, 0.2, Props.shade(stone, 1.1), mat)
	local out = Props.finish(m, pos, yaw, "StarStone")
	if elevated then
		out:SetAttribute("Elevated", "on a crag top")
	end
	return {
		model = out,
		at = (cf * CFrame.new(0, slabTop, 0)).Position,
		glow = cf * CFrame.new(0, slabTop + 0.2, 0),
		-- on the slab top past the star, laid flat (the emblem plane is its local XY, facing local -Z: up)
		emblem = cf * CFrame.new(0, slabTop, 1.45) * CFrame.Angles(math.pi / 2, 0, 0),
	}
end

-- A crag of rock steps rising to a mossy top (Pine's star stone stands on it): each step is a normal
-- jump (3 studs) above the last. Returns the model and the top's centre.
function Secrets.crag(parent: Instance, pos: Vector3, yaw: number, rock: Color3): (Model, Vector3)
	local m = Kit.model(parent, "Crag")
	local cf = frame(pos, yaw)
	local steps = {
		{ s = Vector3.new(5, 3, 5), x = -11.2, z = 0.6, t = 0.3 },
		{ s = Vector3.new(5.5, 6, 5), x = -7.6, z = 1.9, t = 0.2 },
		{ s = Vector3.new(6, 9, 6), x = -3.8, z = 0.9, t = -0.15 },
		{ s = Vector3.new(7.4, 11.4, 7.4), x = 0, z = 0, t = 0.1 },
	}
	for k, st in steps do
		block(m, `Step{k}`, cf, st.s, st.x, 0, st.z, st.t, Props.shade(rock, 0.95 + 0.05 * k), M.Rock)
	end
	block(m, "Moss", cf, Vector3.new(6.6, 0.3, 6.4), 0.1, 11.3, 0.05, 0.12, hex("#4F7A4A"), M.Grass)
	block(m, "SnowA", cf, Vector3.new(3.6, 0.35, 3.2), -3.9, 8.95, 1.6, -0.1, SNOW, M.Snow)
	block(m, "SnowB", cf, Vector3.new(3.0, 0.3, 2.8), -7.5, 5.95, 2.2, 0.25, SNOW, M.Snow)
	block(m, "RubbleA", cf, Vector3.new(1.8, 1.2, 1.6), -13.6, 0, -1.4, 0.7, rock, M.Rock)
	block(m, "RubbleB", cf, Vector3.new(1.4, 1.0, 1.2), 4.2, 0, 3.4, 1.2, Props.shade(rock, 1.1), M.Rock)
	return Props.finish(m, pos, yaw, "Crag"), (cf * CFrame.new(0.1, 11.6, 0.05)).Position
end

-- Cover --------------------------------------------------------------------------------------------------
-- Owner 2026-12-09 ("You call it a secret. It stood in literally the most visible place in the zone. If you
-- make secrets — hide them properly"): a secret prop that does not hide in a hideout of its own stands in
-- the lee of its own cover, built with it and part of its footprint (as hideoutCrag is the Owl's Hollow's
-- and the Echo Cave's): two cheeks and a back of stepped masses at least 7.5 studs tall (shrubs under 5
-- are no cover), the way in (local -Z, the prop's front) turned away from the walks. `open`: no back of its
-- own, where a pen's back wall or a hill closes that side. The cheeks differ (a long left one with a low
-- shoulder at the mouth, a shorter right one with a leaning shard); `flip` mirrors them. LogicLint's hidden
-- rule checks the result for every secret.
export type Lee = {
	kind: string, -- the cover's PropKind
	half: number, -- half the room between the cheeks' inner faces (local x)
	front: number, -- where the cheeks end at the mouth (local z, negative)
	back: number, -- the back's inner face (local z); `open`: where the cheeks end at the back
	h: number, -- the cheeks' height (the back stands a stud taller)
	open: boolean?,
	flip: boolean?,
	rock: Color3,
	mat: Enum.Material,
	cap: Color3?, -- snow (or frost) on the ledges and tops; nil: none
	shard: Color3?, -- the leaning shard at the mouth (ice); nil: a slab of the rock
	shardMat: Enum.Material?,
	-- owner 2026-12-10 (Studio check of build 62: the Snow Friend's banks read as a mirrored U): the short
	-- cheek stands lower, set farther back and turned more, and the long cheek's upper course steps back
	skew: boolean?,
}
Secrets.LEE_APRON = 1.5 -- studs in front of the mouth kept in the footprint, so no decor blocks the way in

function Secrets.lee(parent: Instance, pos: Vector3, yaw: number, d: Lee): Model
	local m = Kit.model(parent, "Cover")
	local cf = frame(pos, yaw)
	local s = if d.flip then -1 else 1
	local hw, h = d.half, d.h
	local rock, rock2, rock3 = d.rock, Props.shade(d.rock, 1.1), Props.shade(d.rock, 0.9)
	local zBack = d.back + (if d.open then 0 else 1.4)
	-- the long cheek: a lower course, an upper course set in from its outer face, a low shoulder outside
	-- the mouth's end
	local lenL = zBack - d.front
	local zL = (d.front + zBack) / 2
	local lowL = h * 0.56
	local skew = d.skew == true
	block(m, "CheekL", cf, Vector3.new(3.8, lowL, lenL), -s * (hw + 1.9), -0.3, zL, 0.04 * s, rock3, d.mat)
	block(
		m,
		"CheekL2",
		cf,
		Vector3.new(3.1, h + 0.4 - lowL, lenL * (if skew then 0.68 else 0.82)),
		-s * (hw + 1.7),
		lowL - 0.5,
		zL + lenL * (if skew then 0.15 else 0.06),
		(if skew then 0.12 else 0.07) * s,
		rock,
		d.mat
	)
	block(
		m,
		"ShoulderL",
		cf,
		Vector3.new(2.8, h * 0.42, 2.6),
		-s * (hw + 2.6),
		-0.3,
		d.front - 0.9,
		0.35 * s,
		rock2,
		d.mat
	)
	-- the short cheek: starts a stud back from the mouth, a shard leans at its front end
	local f0 = d.front + (if skew then 1.9 else 1.0)
	local lenR = zBack - f0
	local zR = (f0 + zBack) / 2
	local lowR = h * (if skew then 0.44 else 0.62)
	local topR = if skew then h * 0.76 else h - 0.2 -- the short cheek's top
	local turnR = if skew then -0.22 else -0.05
	block(
		m,
		"CheekR",
		cf,
		Vector3.new(if skew then 3.0 else 3.4, lowR, lenR),
		s * (hw + (if skew then 2.0 else 1.7)),
		-0.25,
		zR,
		turnR * s,
		rock2,
		d.mat
	)
	block(
		m,
		"CheekR2",
		cf,
		Vector3.new(2.8, topR + 0.5 - lowR, lenR * (if skew then 0.55 else 0.75)),
		s * (hw + (if skew then 1.9 else 1.5)),
		lowR - 0.5,
		zR + (if skew then 1.1 else 0.4),
		(if skew then -0.34 else -0.09) * s,
		rock3,
		d.mat
	)
	block(
		m,
		"Shard",
		cf,
		Vector3.new(1.6, h * 0.85, 1.9),
		s * (hw + 1.2),
		-0.3,
		d.front + 0.2,
		0.5 * s,
		d.shard or rock,
		if d.shard then d.shardMat or M.Ice else d.mat
	)
	local top = h
	if not d.open then
		-- the back: a wide lower course, an upper course a stud over the cheeks, a crown off-centre
		local lowB = h * 0.6
		block(m, "Rear", cf, Vector3.new(2 * hw + 7.0, lowB, 3.0), s * 0.4, -0.35, d.back + 1.5, 0.03 * s, rock, d.mat)
		block(
			m,
			"Rear2",
			cf,
			Vector3.new(2 * hw + 4.0, h + 1.5 - lowB, 2.4),
			-s * 0.5,
			lowB - 0.5,
			d.back + 1.7,
			-0.04 * s,
			rock2,
			d.mat
		)
		block(m, "Crown", cf, Vector3.new(4.6, 1.8, 3.2), -s * hw * 0.4, h + 0.8, d.back + 2.0, 0.14 * s, rock3, d.mat)
		top = h + 2.6
	end
	if d.cap then
		local c = d.cap
		block(
			m,
			"CapL",
			cf,
			Vector3.new(2.4, 0.35, lenL * 0.6),
			-s * (hw + 1.8),
			h - 0.2,
			zL + lenL * 0.08,
			0.07 * s,
			c,
			M.Snow
		)
		block(
			m,
			"CapR",
			cf,
			Vector3.new(2.0, 0.35, lenR * (if skew then 0.4 else 0.5)),
			s * (hw + (if skew then 1.9 else 1.5)),
			topR - 0.1,
			zR + (if skew then 1.2 else 0.6),
			(if skew then -0.34 else -0.09) * s,
			c,
			M.Snow
		)
		if not d.open then
			block(
				m,
				"CapCrown",
				cf,
				Vector3.new(3.6, 0.35, 2.4),
				-s * hw * 0.4,
				h + 2.45,
				d.back + 2.0,
				0.14 * s,
				c,
				M.Snow
			)
		end
	end
	m:SetAttribute("Height", top)
	return Props.finish(m, pos, yaw, d.kind)
end

-- The footprint of a prop in its lee (Secrets.lee) with the mouth's apron: the union of the prop's own
-- footprint and the cover's (a stud of margin for the turned masses).
function Secrets.leeFoot(prop: Foot, d: Lee): Foot
	local x0, x1 = -(d.half + 4.5), d.half + 4.5
	local z0 = d.front - 2.8 - Secrets.LEE_APRON
	local z1 = if d.open then d.back + 0.5 else d.back + 3.8
	x0, x1 = math.min(x0, prop.cx - prop.hx), math.max(x1, prop.cx + prop.hx)
	z0, z1 = math.min(z0, prop.cz - prop.hz), math.max(z1, prop.cz + prop.hz)
	local top = if d.open then d.h else d.h + 2.8
	return { cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, hx = (x1 - x0) / 2, hz = (z1 - z0) / 2, h = math.max(top, prop.h) }
end

-- Owner 2026-12-10 (Studio check of build 62: "behind lone rocks on bare ground"): a small prop's cover is
-- a clump of the landscape instead of one walled nook: four rocks of uneven size (a broad back rock with a
-- loose stone on its top, a long flank with a boulder on its far end, a short low rock and a front boulder
-- on the other side, each turned its own way), two pebbles, snow on the tops and the zone's growth standing
-- out of it on the low side (a fir, a birch with a bush or a giant mushroom with a young one), so the cover is at
-- least 7 studs tall all round the walks' side. The way in (local -Z, the prop's front) stays open. No
-- Random: the same clump in Studio and offline. `flip` mirrors it. LogicLint's hidden rule checks it.
export type Clump = {
	kind: string, -- the cover's PropKind
	rock: Color3,
	mat: Enum.Material,
	cap: Color3?, -- snow on the rock tops; nil: none
	growth: string, -- "fir", "birch" or "mushroom"
	leaf: Color3, -- the growth's colour (the mushroom's cap)
	flip: boolean?,
}

function Secrets.clump(parent: Instance, pos: Vector3, yaw: number, d: Clump): Model
	local m = Kit.model(parent, "Cover")
	local cf = frame(pos, yaw)
	local s = if d.flip then -1 else 1
	local rock, rock2, rock3 = d.rock, Props.shade(d.rock, 1.12), Props.shade(d.rock, 0.86)
	local function R(name: string, size: Vector3, x: number, y: number, z: number, turn: number, c: Color3)
		block(m, name, cf, size, s * x, y, z, s * turn, c, d.mat)
	end
	-- the back: a broad rock with a loose stone on its top, off-centre
	R("RockBack", Vector3.new(6.4, 7.9, 3.3), -0.5, -0.35, 3.75, 0.08, rock)
	R("RockBackTop", Vector3.new(3.4, 1.9, 2.5), -1.5, 7.1, 3.95, 0.32, rock2)
	-- the long flank, a boulder on its far end
	R("RockFlank", Vector3.new(3.1, 6.4, 5.8), -3.95, -0.3, 0.3, -0.16, rock3)
	R("RockFlankTop", Vector3.new(2.5, 2.0, 2.8), -4.2, 5.7, 1.3, 0.4, rock)
	-- the other side: a short low rock and a lower boulder in front of it
	R("RockLow", Vector3.new(2.7, 5.5, 3.1), 3.65, -0.3, 2.3, 0.38, rock2)
	R("Boulder", Vector3.new(2.6, 3.7, 2.4), 3.4, -0.3, -1.1, -0.3, rock3)
	R("PebbleA", Vector3.new(1.3, 0.75, 1.1), -2.6, -0.25, -3.1, 0.6, rock3)
	R("PebbleB", Vector3.new(0.9, 0.55, 1.0), 5.9, -0.2, 3.9, 1.1, rock)
	if d.cap then
		local c = d.cap
		block(m, "CapBack", cf, Vector3.new(2.2, 0.35, 2.2), s * 1.35, 7.4, 3.6, s * 0.08, c, M.Snow)
		block(m, "CapBackTop", cf, Vector3.new(2.6, 0.35, 1.8), s * -1.5, 8.85, 3.95, s * 0.32, c, M.Snow)
		block(m, "CapFlank", cf, Vector3.new(1.8, 0.3, 2.0), s * -4.2, 7.55, 1.3, s * 0.4, c, M.Snow)
		block(m, "CapLow", cf, Vector3.new(1.9, 0.3, 2.2), s * 3.65, 5.05, 2.3, s * 0.38, c, M.Snow)
	end
	-- the growth out of the low side, behind the rocks
	local gx, gz = s * 6.4, 0.4
	local leaf = d.leaf
	if d.growth == "fir" then
		block(m, "Trunk", cf, Vector3.new(0.9, 2.2, 0.9), gx, -0.2, gz, 0, WOOD_DARK, M.Wood)
		block(m, "Tier1", cf, Vector3.new(4.4, 2.4, 4.4), gx, 1.7, gz, s * 0.2, leaf, M.LeafyGrass)
		block(m, "Tier2", cf, Vector3.new(3.4, 2.3, 3.4), gx, 3.9, gz, s * 0.98, Props.shade(leaf, 1.1), M.LeafyGrass)
		block(m, "Tier3", cf, Vector3.new(2.3, 2.1, 2.3), gx, 6.0, gz, s * 0.2, leaf, M.LeafyGrass)
		block(m, "Tip", cf, Vector3.new(1.1, 1.6, 1.1), gx, 7.9, gz, s * 0.98, Props.shade(leaf, 1.1), M.LeafyGrass)
	else
		if d.growth == "birch" then
			-- a bush at the foot (the low cover the stem leaves open)
			block(
				m,
				"Bush",
				cf,
				Vector3.new(3.4, 2.6, 3.0),
				gx - s * 0.3,
				-0.2,
				gz - 0.6,
				s * 0.3,
				Props.shade(leaf, 0.8),
				M.LeafyGrass
			)
			block(m, "Bush2", cf, Vector3.new(2.2, 2.0, 2.0), gx + s * 0.2, 2.2, gz - 0.9, s * 0.9, leaf, M.LeafyGrass)
			local gx2 = gx + s * 0.9
			block(m, "Trunk", cf, Vector3.new(1.1, 9.4, 1.1), gx2, -0.2, gz + 1.1, 0, hex("#EDE6D6"), M.SmoothPlastic)
			block(m, "Mark1", cf, Vector3.new(0.55, 0.25, 1.24), gx2 + s * 0.33, 4.6, gz + 1.1, 0, DARK)
			block(m, "Mark2", cf, Vector3.new(0.55, 0.25, 1.24), gx2 - s * 0.33, 6.7, gz + 1.1, 0, DARK)
			block(m, "Canopy", cf, Vector3.new(5.4, 4.0, 5.4), gx2, 7.8, gz + 1.1, s * 0.35, leaf, M.LeafyGrass)
			block(
				m,
				"Canopy2",
				cf,
				Vector3.new(3.6, 2.8, 3.6),
				gx2 + s * 0.6,
				11.0,
				gz + 0.6,
				s * 1.0,
				Props.shade(leaf, 1.12),
				M.LeafyGrass
			)
		else
			-- a young mushroom at the foot (the low cover the tall stem leaves open)
			local yx, yz = gx + s * 0.4, gz - 2.4
			block(m, "Stem2", cf, Vector3.new(1.0, 2.4, 1.0), yx, -0.2, yz, s * 0.5, hex("#E8DCF2"), M.SmoothPlastic)
			block(
				m,
				"Cap2",
				cf,
				Vector3.new(3.4, 1.1, 3.4),
				yx,
				2.1,
				yz,
				s * 0.5,
				Props.shade(leaf, 0.85),
				M.SmoothPlastic
			)
			block(m, "CapTop2", cf, Vector3.new(2.0, 0.8, 2.0), yx, 3.15, yz, s * 0.9, leaf, M.SmoothPlastic)
			-- a giant mushroom: a square stem and a stepped cap
			local gx2 = gx + s * 0.6
			block(
				m,
				"Stem",
				cf,
				Vector3.new(1.5, 6.6, 1.5),
				gx2,
				-0.2,
				gz + 1.0,
				s * 0.1,
				hex("#E8DCF2"),
				M.SmoothPlastic
			)
			block(
				m,
				"Gills",
				cf,
				Vector3.new(4.6, 0.4, 4.6),
				gx2,
				6.2,
				gz + 1.0,
				s * 0.1,
				Props.shade(leaf, 0.7),
				M.SmoothPlastic
			)
			block(m, "Cap", cf, Vector3.new(5.8, 1.6, 5.8), gx2, 6.6, gz + 1.0, s * 0.1, leaf, M.SmoothPlastic)
			block(
				m,
				"CapTop",
				cf,
				Vector3.new(3.8, 1.1, 3.8),
				gx2,
				8.2,
				gz + 1.0,
				s * 0.55,
				Props.shade(leaf, 1.1),
				M.SmoothPlastic
			)
		end
	end
	m:SetAttribute("Height", 9.0)
	return Props.finish(m, pos, yaw, d.kind)
end

-- The footprint of a prop in its clump (Secrets.clump) with the mouth's apron.
function Secrets.clumpFoot(prop: Foot, d: Clump): Foot
	local s = if d.flip then -1 else 1
	local x0, x1 = -6.2, 11.0 -- the flank's outer face; the growth's crown on the low side
	if s < 0 then
		x0, x1 = -x1, -x0
	end
	local z0, z1 = -4.0 - Secrets.LEE_APRON, 5.9 -- the front pebble; the back rock
	x0, x1 = math.min(x0, prop.cx - prop.hx), math.max(x1, prop.cx + prop.hx)
	z0, z1 = math.min(z0, prop.cz - prop.hz), math.max(z1, prop.cz + prop.hz)
	return { cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, hx = (x1 - x0) / 2, hz = (z1 - z0) / 2, h = math.max(9.2, prop.h) }
end

-- A low crest of rock on a summit (the Top Terrace: owner rule 2026-12-09 and its audit): three slabs in
-- front of the cairn (local -Z, downhill), so it no longer breaks the skyline over the rim.
function Secrets.crest(parent: Instance, pos: Vector3, yaw: number, rock: Color3): Model
	local m = Kit.model(parent, "Crest")
	local cf = frame(pos, yaw)
	block(m, "SlabA", cf, Vector3.new(2.4, 2.8, 1.6), -0.9, -0.2, -2.7, 0.18, Props.shade(rock, 0.92), M.Slate)
	block(m, "SlabB", cf, Vector3.new(1.8, 2.2, 1.4), 1.0, -0.2, -3.0, -0.22, rock, M.Slate)
	block(m, "SlabC", cf, Vector3.new(1.2, 1.5, 1.2), 2.0, -0.2, -2.5, 0.5, Props.shade(rock, 1.1), M.Slate)
	block(m, "Snow", cf, Vector3.new(1.9, 0.35, 1.1), -1.0, 2.5, -2.7, 0.18, SNOW, M.Snow)
	local out = Props.finish(m, pos, yaw, "Crest")
	out:SetAttribute("Elevated", "on a terrace top")
	return out
end

-- Footprints (local, around the pivot) used for placement: centre offset, half extents, height.
export type Foot = { cx: number, cz: number, hx: number, hz: number, h: number }
Secrets.FOOT = {
	snowFriend = { cx = 0, cz = 0, hx = 4.2, hz = 3.6, h = 6.6 },
	well = { cx = 1.0, cz = 0.2, hx = 4.0, hz = 3.4, h = 7.8 },
	oreCart = { cx = 0, cz = 0, hx = 5.2, hz = 3.8, h = 4.2 },
	cairn = { cx = 0, cz = 0, hx = 2.0, hz = 2.0, h = 5.2 },
	tideBell = { cx = 0, cz = 0, hx = 3.1, hz = 1.0, h = 6.4 },
	rockHollow = { cx = -0.45, cz = -0.5, hx = 11.1, hz = 9.9, h = 13.0 }, -- with its crag (hideoutCrag)
	mushroomToad = { cx = 1.2, cz = 1.0, hx = 5.2, hz = 5.2, h = 12.9 },
	echoCave = { cx = -0.45, cz = 1.7, hx = 11.8, hz = 8.4, h = 14.0 }, -- with its crag (hideoutCrag)
	lostSled = { cx = 0, cz = -0.6, hx = 4.6, hz = 4.8, h = 2.4 },
	shrine = { cx = -0.2, cz = -0.3, hx = 5.7, hz = 4.4, h = 7.4 },
	stoneLantern = { cx = 0, cz = 0, hx = 1.7, hz = 1.6, h = 6.0 },
	starStone = { cx = 0, cz = 0, hx = 2.7, hz = 2.6, h = 0.8 },
	crag = { cx = -4.6, cz = 0.4, hx = 10.6, hz = 4.6, h = 12.0 },
} :: { [string]: Foot }

-- Placement ------------------------------------------------------------------------------------------------

-- `owner`: the decor model the box belongs to when that model may be cleared for a secret prop (a
-- Dressing / Clusters / Scenery child with a PropKind that is neither architecture nor path furniture)
type Box = { lo: Vector3, hi: Vector3, owner: Model? }

export type Area = {
	root: Instance, -- the area model (Hub or Biome_<id>)
	dressing: Instance, -- where the props go (the Dressing folder: PlacementLint checks them there)
	anchors: Folder,
	areaId: string, -- "hub" or the zone id
	origin: Vector3,
	halfX: number, -- inner half extents a footprint keeps within (walls minus the keep)
	halfZ: number,
	blocked: ((Vector3, number) -> boolean)?, -- the area's own rules (gates, clearings, sheets, sightline)
	boxes: { Box }, -- every part's box (Ground and Path excluded)
	walks: { PlacementLint.Walk }, -- walkways and keep-out floors
	cleared: number, -- decor models removed to make room (the search's second pass)
	missing: number, -- props with no room at all (a warning; World.spec requires 0)
}

local DECOR = { Dressing = true, Clusters = true, Scenery = true } :: { [string]: boolean }
local FURNITURE = { Lamp = true, Bench = true } :: { [string]: boolean }

-- The decor model of `part` that a secret prop may replace, or nil (architecture, path furniture,
-- landmarks, walls and anything outside the decor folders stay).
local function clearable(root: Instance, part: Instance): Model?
	local node: Instance? = part
	local model: Model? = nil
	while node and node ~= root do
		if node:GetAttribute("Architectural") ~= nil then
			return nil
		end
		local parent = node.Parent
		if node:IsA("Model") and parent and parent:IsA("Folder") then
			-- decor as PlacementLint reads it: a model in a decor folder, or in folders inside one (the
			-- hub's Dressing/Edge)
			local f: Instance? = parent
			while f and f:IsA("Folder") and not DECOR[f.Name] do
				f = f.Parent
			end
			if f and f:IsA("Folder") then
				model = node
			end
		end
		node = parent
	end
	if not model then
		return nil
	end
	local kind = model:GetAttribute("PropKind")
	if type(kind) ~= "string" or FURNITURE[kind] then
		return nil
	end
	return model
end

-- Part boxes of the area (everything but its Ground and Path folders and invisible markers).
local function boxesOf(root: Instance): { Box }
	local out: { Box } = {}
	local skip: { Instance } = {}
	for _, name in { "Ground", "Path" } do
		local f = root:FindFirstChild(name)
		if f then
			table.insert(skip, f)
		end
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and (d.Transparency < 0.95 or d.CanCollide) then
			local under = false
			for _, f in skip do
				if d:IsDescendantOf(f) then
					under = true
					break
				end
			end
			if not under then
				local lo, hi = Bounds.aabb(d)
				table.insert(out, { lo = lo, hi = hi, owner = clearable(root, d) })
			end
		end
	end
	return out
end

local function addBoxes(a: Area, m: Instance)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local lo, hi = Bounds.aabb(d)
			table.insert(a.boxes, { lo = lo, hi = hi })
		end
	end
end

-- The rotated footprint `f` of a prop at `pos` (pivot) turned by `yaw`: its centre and box half extents.
local function footAt(f: Foot, pos: Vector3, yaw: number): (Vector3, number, number)
	local c = (CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.new(f.cx, 0, f.cz)).Position
	local cs, sn = math.abs(math.cos(yaw)), math.abs(math.sin(yaw))
	return c, cs * f.hx + sn * f.hz, sn * f.hx + cs * f.hz
end

-- Whether a prop with footprint `f` fits at `pos` / `yaw` standing at height `y0` (its support's top).
-- `clear` (the second pass): clearable decor does not block; the models it would replace are returned.
-- The third value says why a spot does not fit (the exact placement's warning).
local function fits(
	a: Area,
	f: Foot,
	pos: Vector3,
	yaw: number,
	y0: number,
	clear: boolean
): (boolean, { Model }?, string?)
	local c, ex, ez = footAt(f, pos, yaw)
	if math.abs(c.X - a.origin.X) + ex > a.halfX or math.abs(c.Z - a.origin.Z) + ez > a.halfZ then
		return false, nil, "outside the area's walls"
	end
	if a.blocked and a.blocked(c, math.max(ex, ez)) then
		return false, nil, "on one of the area's keep-outs"
	end
	local rect = PlacementLint.rect(c, yaw, f.hx, f.hz)
	for _, w in a.walks do
		if PlacementLint.gap(rect, w) < Secrets.WALK_CLEAR then
			return false, nil, `too near {w.name}`
		end
	end
	local g = Secrets.PART_GAP
	local lo = Vector3.new(c.X - ex - g, y0 + 0.1, c.Z - ez - g)
	local hi = Vector3.new(c.X + ex + g, y0 + f.h, c.Z + ez + g)
	local near = false
	local replace: { Model } = {}
	for _, b in a.boxes do
		local hit = b.lo.X < hi.X
			and b.hi.X > lo.X
			and b.lo.Z < hi.Z
			and b.hi.Z > lo.Z
			and b.lo.Y < hi.Y
			and b.hi.Y > lo.Y
		if hit then
			if not clear or b.owner == nil then
				return false, nil, `into a part at {b.lo}..{b.hi}`
			end
			if not table.find(replace, b.owner :: Model) then
				table.insert(replace, b.owner :: Model)
			end
		elseif not near then
			local dx = math.max(b.lo.X - (c.X + ex), (c.X - ex) - b.hi.X, 0)
			local dz = math.max(b.lo.Z - (c.Z + ez), (c.Z - ez) - b.hi.Z, 0)
			near = math.sqrt(dx * dx + dz * dz) <= Secrets.NEAR and b.hi.Y > y0 + 0.5
		end
	end
	return near, replace, if near then nil else "nothing else within reach (not in a clump)"
end

-- Removes the decor models a prop replaces, and their boxes.
local function clearFor(a: Area, models: { Model })
	if #models == 0 then
		return
	end
	local keep: { Box } = {}
	for _, b in a.boxes do
		if not (b.owner and table.find(models, b.owner)) then
			table.insert(keep, b)
		end
	end
	a.boxes = keep
	for _, m in models do
		m:Destroy()
	end
	a.cleared += #models
end

-- The first spot around `prefer` (rings 2 studs apart out to `reach`) where the footprint fits; `yawAt`
-- turns the prop for a spot. Deterministic. A first pass keeps every part; when nothing fits (the
-- engine's Random lays the decor out differently from the offline build), a second pass lets the prop
-- replace clearable decor (never architecture, furniture, landmarks, walls, walkways or the area's
-- own keep-outs). Nil when even that finds nothing: the caller warns and skips the prop.
local function search(
	a: Area,
	what: string,
	f: Foot,
	prefer: Vector3,
	reach: number,
	yawAt: (Vector3) -> number,
	y0: number?
): (Vector3?, number)
	local y = y0 or 0
	local step = 2
	for pass = 1, 2 do
		local clear = pass == 2
		for ring = 0, math.floor(reach / step) do
			local r = ring * step
			local count = if ring == 0 then 1 else math.max(6, math.floor(2 * math.pi * r / 3))
			for k = 0, count - 1 do
				local ang = (k + 0.5 * (ring % 2)) / count * math.pi * 2
				local p = Vector3.new(prefer.X + math.cos(ang) * r, y, prefer.Z + math.sin(ang) * r)
				local yaw = yawAt(p)
				local ok, replace = fits(a, f, p, yaw, y, clear)
				if ok then
					clearFor(a, replace or {})
					return p, yaw
				end
			end
		end
	end
	warn(`[secrets] {a.areaId}: no room for {what} near {prefer}: not built`)
	a.missing += 1
	return nil, 0
end

-- Writes one anchor (server-only once installed): its place, area, prop kind and the lit look's frames.
local function anchor(a: Area, name: string, built: Built)
	local c = Instance.new("Configuration")
	c.Name = name
	c:SetAttribute("At", built.at)
	c:SetAttribute("Area", a.areaId)
	c:SetAttribute("Kind", built.model:GetAttribute("PropKind"))
	if built.promptPart then
		c:SetAttribute("Prompt", true)
	end
	if built.glow then
		c:SetAttribute("Glow", built.glow)
	end
	if built.emblem then
		c:SetAttribute("Emblem", built.emblem)
	end
	c.Parent = a.anchors
end

local function place(a: Area, built: Built, name: string)
	assert(#built.model:GetDescendants() <= Secrets.MAX_PARTS, `[secrets] {name}: over {Secrets.MAX_PARTS} parts`)
	addBoxes(a, built.model)
	anchor(a, name, built)
end

local function facing(target: Vector3): (Vector3) -> number
	-- the front (local -Z) towards `target`
	return function(p: Vector3): number
		local d = target - p
		return math.atan2(-d.X, -d.Z)
	end
end
local function fixed(yaw: number): (Vector3) -> number
	return function(_: Vector3): number
		return yaw
	end
end

-- The anchors folder of a world root (created on first use).
function Secrets.anchorsOf(worldRoot: Instance): Folder
	local f = worldRoot:FindFirstChild(Secrets.FOLDER)
	if f and f:IsA("Folder") then
		return f
	end
	return Kit.folder(worldRoot, Secrets.FOLDER)
end

-- Searches a spot (search) and builds the prop there with `build`; nothing when there is no room.
local function put(
	a: Area,
	what: string,
	f: Foot,
	prefer: Vector3,
	reach: number,
	yawAt: (Vector3) -> number,
	y0: number?,
	build: (Vector3, number) -> Built,
	name: string
): Built?
	local p, yaw = search(a, what, f, prefer, reach, yawAt, y0)
	if not p then
		return nil
	end
	local built = build(p, yaw)
	place(a, built, name)
	return built
end

-- A prop in its own cover (`cover` builds it: Secrets.lee or Secrets.clump; `f` the footprint of both) at
-- an exact spot `at` turned by `yaw` (its mouth along the front), worked out from the area's fixed
-- architecture. Zone spots are reserved before the landmark's pieces and the decor are laid out
-- (Secrets.reserve), so nothing stands there; the spot still clears decor in its footprint at once (never
-- architecture, furniture, landmarks, walls, walkways or keep-outs). When even that does not fit, a
-- warning and the ring search from the spot (the cover goes with the prop, so the prop stays in its cover
-- wherever it lands).
local function putIn(
	a: Area,
	what: string,
	f: Foot,
	cover: (Vector3, number) -> Model,
	at: Vector3,
	yaw: number,
	reach: number,
	build: (Vector3, number) -> Built,
	name: string
): Built?
	local function both(p: Vector3, y: number): Built
		addBoxes(a, cover(p, y))
		return build(p, y)
	end
	local ok, replace, why = fits(a, f, at, yaw, at.Y, true)
	if ok then
		clearFor(a, replace or {})
		local built = both(at, yaw)
		place(a, built, name)
		return built
	end
	warn(`[secrets] {a.areaId}: {what} does not fit at {at} ({why}): searching round it`)
	return put(a, what, f, at, reach, fixed(yaw), at.Y, both, name)
end

-- A prop in the lee of its own cover (Secrets.lee).
local function putLee(
	a: Area,
	what: string,
	prop: Foot,
	d: Lee,
	at: Vector3,
	yaw: number,
	reach: number,
	build: (Vector3, number) -> Built,
	name: string
): Built?
	return putIn(a, what, Secrets.leeFoot(prop, d), function(p: Vector3, y: number): Model
		return Secrets.lee(a.dressing, p, y, d)
	end, at, yaw, reach, build, name)
end

-- Build counters on the anchors folder (server-only once installed; nothing named after secrets in the
-- Workspace): decor cleared for the props and props with no room, per area.
local function report(a: Area)
	a.anchors:SetAttribute(`Cleared_{a.areaId}`, a.cleared)
	a.anchors:SetAttribute(`Missing_{a.areaId}`, a.missing)
end

-- Hub --------------------------------------------------------------------------------------------------

-- The hub's secrets, each in a pocket behind a column pen (owner 2026-12-09): the Snow Friend behind pen 8,
-- the Wishing Well behind pen 2 and the first star stone behind pen 10. Call at the end of Hub.build.
function Secrets.buildHub(root: Instance, worldRoot: Instance)
	if not Secrets.ENABLED then
		return
	end
	local dressing = root:FindFirstChild("Dressing") :: Instance
	local hx = HubLayout.LOBBY_HALF_X
	local zn, zs = HubLayout.LOBBY_MIN_Z, HubLayout.LOBBY_MAX_Z
	local walks = PlacementLint.walksOf(root)
	for _, k in PlacementLint.keepOutsOf(root) do
		table.insert(walks, k)
	end
	local a: Area = {
		root = root,
		dressing = dressing,
		anchors = Secrets.anchorsOf(worldRoot),
		areaId = "hub",
		origin = Vector3.new(0, 0, (zn + zs) / 2),
		halfX = hx - Secrets.HUB_WALL_IN,
		halfZ = (zs - zn) / 2 - Secrets.HUB_WALL_IN,
		blocked = nil,
		boxes = boxesOf(root),
		walks = walks,
		cleared = 0,
		missing = 0,
	}
	-- Owner 2026-12-09 ("hide them properly"; audit SECRETS-HIDDEN-AUDIT): the hub's three secrets stood on
	-- open ground (the Snow Friend at an alley's mouth, the Wishing Well by the Core Ice court, the first star
	-- stone at the Heat Tower's green circle). Each now stands in a pocket behind a column pen: the pen's
	-- back wall (12 studs) closes the side the walks and pens are on, the prop's own cover (Secrets.lee)
	-- closes the strip's two ways, and the mouth faces the lobby wall. Spots come from the pens (fixed
	-- architecture), so Studio builds them where the offline build does.
	local function behindPen(index: number, f: Foot, dz: number): (Vector3, number)
		local base = HubLayout.base(index).cframe.Position
		local e = if base.X > 0 then 1 else -1 -- towards the lobby's side wall
		local edge = base.X
		local tag = `Base{index}.`
		for _, w in walks do
			if string.sub(w.name, 1, #tag) == tag then
				local ex = math.abs(w.ax.X) * w.hx + math.abs(w.az.X) * w.hz
				edge = if e > 0 then math.max(edge, w.c.X + ex) else math.min(edge, w.c.X - ex)
			end
		end
		-- the strip between the pen's kerb (plus the walk clearance) and the wall's keep-in
		local inner, outer = math.abs(edge) + Secrets.WALK_CLEAR, a.halfX
		assert(outer - inner >= 2 * f.hz, `[secrets] the strip behind pen {index} is too narrow`)
		-- the mouth (local -Z) towards the wall; local +Z towards the pen, so the footprint's centre lies
		-- f.cz behind the pivot along the pen's way
		local mid = (inner + outer) / 2
		return Vector3.new(e * (mid + f.cz), 0, base.Z + dz), -e * math.pi / 2
	end
	local ICE, ICE_MAT = hex("#BFE4F2"), M.Ice
	-- Snow Friend: behind pen 8 (the east column's middle), between two snow banks
	local snowLee: Lee = {
		kind = "SnowBank",
		half = 5.0,
		front = -4.4,
		back = 4.6,
		h = 8.2,
		open = true,
		rock = hex("#E6EEF6"),
		mat = M.Snow,
		shard = ICE,
		shardMat = ICE_MAT,
		skew = true,
	}
	local sp, sy = behindPen(8, Secrets.leeFoot(Secrets.FOOT.snowFriend, snowLee), 3)
	putLee(a, "Snow Friend", Secrets.FOOT.snowFriend, snowLee, sp, sy, 30, function(p, yaw)
		return Secrets.snowFriend(dressing, p, yaw)
	end, "sec.snowFriend")
	-- Wishing Well: behind pen 2 (the west column's second), in an alcove of grey rock
	local wellLee: Lee = {
		kind = "Outcrop",
		half = 6.0,
		front = -3.9,
		back = 4.0,
		h = 8.0,
		open = true,
		rock = hex("#8E8A84"),
		mat = M.Rock,
		cap = SNOW,
		shard = ICE,
		shardMat = ICE_MAT,
	}
	local wp, wy = behindPen(2, Secrets.leeFoot(Secrets.FOOT.well, wellLee), 4)
	putLee(a, "Wishing Well", Secrets.FOOT.well, wellLee, wp, wy, 30, function(p, yaw)
		return Secrets.well(dressing, p, yaw)
	end, "sec.wishingWell")
	-- Star stone 1: behind pen 10 (the east column's last but one). Owner 2026-12-10 (Studio check of build
	-- 62): the stone and its walled nook both read as dark cobble; the stone is the light-grey star stone of
	-- the zones (Secrets.starStone's hub look) and its cover a clump of the hub's rock with a fir
	local starClump: Clump = {
		kind = "Outcrop",
		rock = hex("#6F6A66"),
		mat = M.Rock,
		cap = SNOW,
		growth = "fir",
		leaf = hex("#2F5E46"),
		flip = true,
	}
	local starFoot = Secrets.clumpFoot(Secrets.FOOT.starStone, starClump)
	local tp, ty = behindPen(10, starFoot, -3)
	putIn(
		a,
		"star stone (hub)",
		starFoot,
		function(p: Vector3, y: number): Model
			return Secrets.clump(dressing, p, y, starClump)
		end,
		tp,
		ty,
		30,
		function(p, yaw)
			return Secrets.starStone(dressing, p, yaw, nil, true)
		end,
		SecretLogic.anchorName("sec.starStones", 1)
	)
	report(a)
end

-- Zones ------------------------------------------------------------------------------------------------

export type ZoneArgs = {
	dressing: Instance,
	landmark: Model,
	lmPos: Vector3,
	lmRadius: number,
	side: number, -- +1 / -1: the landmark's side of the zone (away from the path)
	blocked: (Vector3, number) -> boolean,
}

-- The planned spot of a zone secret: its pivot, turn and footprint (with its cover), and the cover.
export type Spot = {
	at: Vector3,
	yaw: number,
	prop: Foot, -- the prop's own footprint
	foot: Foot, -- with its cover
	lee: Lee?,
	clump: Clump?,
}

local ICE = hex("#BFE4F2")

-- Owner 2026-12-10 (Studio check of build 62: four props moved because decor or landmark pieces stood on
-- their spots, which the engine's Random lays out differently from the offline build): every zone secret's
-- spot comes from the landmark's place and side alone (fixed architecture), so world/Biome reserves it
-- (Secrets.reserve) before the landmark's scattered pieces, the ice slabs, the clearings and the decor are
-- laid out, and the prop lands there in Studio as offline. Landmark-relative points: L in the landmark's
-- frame, H with x mirrored to the landmark's hidden side (away from the path).
local function zonePlan(b: Biomes.Biome, p0: Vector3, sx: number): { [string]: Spot }
	local F = Secrets.FOOT
	local function L(x: number, zz: number): Vector3
		return Vector3.new(p0.X + x, 0, p0.Z + zz)
	end
	local function H(x: number, zz: number): Vector3
		return Vector3.new(p0.X + sx * x, 0, p0.Z + zz)
	end
	-- Owner 2026-12-09 ("hide them properly"; audit SECRETS-HIDDEN-AUDIT): every zone secret that stood on
	-- open ground stands in the lee of its own cover, its mouth turned to the landmark's hidden side (away
	-- from the path) with a small turn of its own: a yaw whose front (local -Z) points at +sx X.
	local function away(turn: number): number
		return -sx * math.pi / 2 + turn
	end
	local function inLee(at: Vector3, yaw: number, prop: Foot, d: Lee): Spot
		return { at = at, yaw = yaw, prop = prop, foot = Secrets.leeFoot(prop, d), lee = d }
	end
	local function inClump(at: Vector3, yaw: number, prop: Foot, d: Clump): Spot
		return { at = at, yaw = yaw, prop = prop, foot = Secrets.clumpFoot(prop, d), clump = d }
	end
	local function bare(at: Vector3, yaw: number, f: Foot): Spot
		return { at = at, yaw = yaw, prop = f, foot = f }
	end
	local out: { [string]: Spot } = {}
	if b.id == "birch" then
		-- (owner 2026-12-09: the Hollow Log beside the frozen pond is removed, Secrets.UNHOSTED)
		-- Lantern 1: east of the pond's fence, looking over the ice (its back to the path), in a clump of
		-- grey rock with a birch of the pond's grove growing out of it (owner 2026-12-10)
		out[SecretLogic.anchorName("sec.lanternPath", 1)] = inClump(L(50, 6), away(0.2), F.stoneLantern, {
			kind = "Outcrop",
			rock = hex("#77726A"),
			mat = M.Rock,
			cap = SNOW,
			growth = "birch",
			leaf = hex("#9DBE8C"),
		})
	elseif b.id == "amber" then
		-- Miner's Lunchbox: the tipped ore cart in a nook of ochre rock at the hill's foot on the side away
		-- from the path, the hill behind it (the quarry's derrick yard stands on the path's side). Owner
		-- 2026-12-10: 6 studs farther out and a stud south, clear of every turn the hill's back crag (BackNW)
		-- and the fallen rocks at its foot take (their yaws and sizes are drawn), so it never searches
		out["sec.lunchbox"] = inLee(H(60, -10), away(-0.15), F.oreCart, {
			kind = "Outcrop",
			half = 5.8,
			front = -4.4,
			back = 4.4,
			h = 8.0,
			rock = hex("#B07A45"),
			mat = M.Sandstone,
			cap = SNOW,
			shard = ICE, -- (an amber tint reads badly as Glacier, the zone's ice: LogicLint material)
			shardMat = M.Ice,
		})
	elseif b.id == "coral" then
		-- Tide Bell: in a limestone alcove west of the reef arch's west foot, its mouth away from the arch
		-- and the path (it hung open between the arch's feet)
		out["sec.tideBell"] = inLee(L(-42, -4.5), away(0.1), F.tideBell, {
			kind = "Outcrop",
			half = 3.6,
			front = -2.6,
			back = 2.4,
			h = 8.4,
			flip = true,
			rock = hex("#CDBFA3"),
			mat = M.Limestone,
		})
		-- Lantern 2: by the beached boat and the largest tide pool, in a limestone nook on the boat's far side
		out[SecretLogic.anchorName("sec.lanternPath", 2)] = inLee(L(-52, 38), away(-0.25), F.stoneLantern, {
			kind = "Outcrop",
			half = 2.5,
			front = -2.0,
			back = 2.4,
			h = 7.6,
			rock = hex("#C9B79A"),
			mat = M.Limestone,
		})
	elseif b.id == "pine" then
		-- Owl's Hollow (a cave at the back of the gorge, its mouth to the timber gate) and the crag of star
		-- stone 2 beside the gorge's outer cliff: searched round these spots
		out["sec.owlHollow"] = bare(L(0, -20), math.pi, F.rockHollow)
		out[SecretLogic.anchorName("sec.starStones", 2)] = bare(H(52, -4), if sx > 0 then 0 else math.pi, F.crag)
	elseif b.id == "grotto" then
		-- Sleeping Toad: under its giant mushroom cap in a nook of dark rock on the landmark's hidden side
		out["sec.toad"] = inLee(H(44, -42), away(-0.2), F.mushroomToad, {
			kind = "Outcrop",
			half = 5.0,
			front = -4.2,
			back = 4.4,
			h = 7.6,
			rock = hex("#4A4060"),
			mat = M.Rock,
			cap = SNOW,
		})
		-- Echo Cave: behind the domed vault, its gap facing the vault (searched round the spot)
		out["sec.echoCave"] = bare(L(0, -40), math.pi, F.echoCave)
		-- Lantern 3: on the mushroom vault's hidden flank (owner 2026-12-09: it stood at the vault's front
		-- door), in a clump of dark rock with a giant mushroom of the grotto growing out of it; clear of every
		-- turn the vault's stems take (owner 2026-12-10: the clump is wider than the old nook)
		out[SecretLogic.anchorName("sec.lanternPath", 3)] = inClump(L(sx * 24, 38), away(0.25), F.stoneLantern, {
			kind = "Outcrop",
			rock = hex("#4A4060"),
			mat = M.Rock,
			cap = SNOW,
			growth = "mushroom",
			leaf = hex("#B88AF0"),
			flip = true,
		})
	elseif b.id == "polar" then
		-- Lost Sled: near the outer wall on the landmark's side, in the lee of a snow bank with an ice shard
		-- (the spec's drift; owner 2026-12-09: it lay in the open), its mouth to the wall
		local sledLee: Lee = {
			kind = "SnowBank",
			half = 5.0,
			front = -5.6,
			back = 4.6,
			h = 8.0,
			flip = true,
			rock = hex("#E6EEF6"),
			mat = M.Snow,
			shard = ICE,
			shardMat = M.Ice,
		}
		local sledFoot = Secrets.leeFoot(F.lostSled, sledLee)
		-- the footprint's far edge (local -Z, towards the wall) keeps inside the wall's keep-in
		local hx = b.size.X / 2
		local wallX = b.origin.X + sx * (hx - Secrets.WALL_IN - (sledFoot.hz - sledFoot.cz) - 2)
		out["sec.lostSled"] = inLee(Vector3.new(wallX, 0, p0.Z + 26), away(0.12), F.lostSled, sledLee)
		-- Star stone 3: beside the observatory (spec rev 135), outside its foundation on the back right,
		-- between a window and the drifts (the observatory's frame: Landmarks.observatoryFrame)
		local obsAt = (Landmarks.observatoryFrame(p0, -sx) * CFrame.new(17, 0, 18)).Position
		local q = Vector3.new(obsAt.X, 0, obsAt.Z)
		local d = p0 - q
		out[SecretLogic.anchorName("sec.starStones", 3)] = bare(q, math.atan2(-d.X, -d.Z), F.starStone)
	elseif b.id == "sanctum" then
		-- spec rev 147 (the crater of the star-core replaced the hill and its Sun Gate): Lantern 4 uprange of
		-- the crater, in its ejecta's forbidden zone (owner 2026-12-09: the furrow, whose head it stood by, is
		-- gone). Owner 2026-12-09: the Hidden Shrine on the crater's far rim is removed; `sec.shrineBell` moves
		-- to the Heartwood's keeper shrine (Secrets.UNHOSTED until that branch hosts it). Landmarks.SANCTUM is
		-- in the landmark frame (x towards the path), H mirrors x to the hidden side, so a landmark x is H's -x.
		-- Owner 2026-12-10 (Studio check of build 62): its mouth faced the crater, the busiest open side; it
		-- turns to the zone's wall on the landmark's side as the others do, in a clump of the Scar's rock with
		-- a fir growing out of it, 12 studs on from its old spot (clear of the crater's light lily)
		local S = Landmarks.SANCTUM
		out[SecretLogic.anchorName("sec.lanternPath", 4)] =
			inClump(H(-S.LANTERN.X, S.LANTERN.Y + 12), away(0.3), F.stoneLantern, {
				kind = "Outcrop",
				rock = hex("#8A7A66"),
				mat = M.Rock,
				cap = SNOW,
				growth = "fir",
				leaf = hex("#2F5E46"),
			})
	end
	return out
end

-- Spots kept clear of the zone's landmark pieces, ice slabs and decor: world/Biome keeps its landmark's
-- scattered pieces (Landmarks.keepOff), its ice slabs, clearings, clumps, edge props and vents off these
-- circles before it lays them out. The Forge's circle is where the lava crag stood (landmark-relative, x
-- mirrored to the landmark's hidden side); owner 2026-12-09 removed the lava fall, and the spot stays a
-- clearing (room for ice blocks). Every other circle holds a secret's footprint with its cover (zonePlan:
-- the circle round its box), so the engine's Random never puts a piece on it (owner 2026-12-10).
Secrets.CLEARING_AT = Vector2.new(73, -36)
Secrets.CLEARING_R = math.sqrt(12.4 * 12.4 + 11.1 * 11.1) -- the old crag's footprint's half diagonal
function Secrets.reserve(b: Biomes.Biome, lmPos: Vector3, side: number): { { c: Vector3, r: number } }
	local out: { { c: Vector3, r: number } } = {}
	if b.id == "forge" then
		local c = Vector3.new(lmPos.X + side * Secrets.CLEARING_AT.X, 0, lmPos.Z + Secrets.CLEARING_AT.Y + 0.5)
		table.insert(out, { c = c, r = Secrets.CLEARING_R })
	end
	-- Preserve the scatter exclusions while secrets are off. Changing these reseeds unrelated decor.
	for _, spot in zonePlan(b, lmPos, side) do
		local f = spot.foot
		local c = (CFrame.new(spot.at) * CFrame.Angles(0, spot.yaw, 0) * CFrame.new(f.cx, 0, f.cz)).Position
		table.insert(out, { c = Vector3.new(c.X, 0, c.Z), r = math.sqrt(f.hx * f.hx + f.hz * f.hz) })
	end
	return out
end

-- The zone's secrets, built at the end of Biome.build (after Bounds and Walkways) with its rules.
function Secrets.buildZone(root: Instance, worldRoot: Instance, b: Biomes.Biome, z: ZoneArgs)
	if not Secrets.ENABLED then
		return
	end
	local hx, hz = b.size.X / 2, b.size.Y / 2
	local walks = PlacementLint.walksOf(root)
	local a: Area = {
		root = root,
		dressing = z.dressing,
		anchors = Secrets.anchorsOf(worldRoot),
		areaId = b.id,
		origin = b.origin,
		halfX = hx - Secrets.WALL_IN,
		halfZ = hz - Secrets.WALL_IN,
		blocked = z.blocked,
		boxes = boxesOf(root),
		walks = walks,
		cleared = 0,
		missing = 0,
	}
	local p0, sx = z.lmPos, z.side
	local folder = z.dressing
	local F = Secrets.FOOT
	local plan = zonePlan(b, p0, sx)
	local pal = b.palette
	local function lanternStep(k: number): string
		return SecretLogic.anchorName("sec.lanternPath", k)
	end
	local function starStep(k: number): string
		return SecretLogic.anchorName("sec.starStones", k)
	end
	-- a planned prop in its cover (lee or clump) at its spot
	local function inCover(what: string, name: string, reach: number, build: (Vector3, number) -> Built)
		local spot = plan[name]
		if spot.clump then
			local d = spot.clump :: Clump
			putIn(a, what, spot.foot, function(p: Vector3, y: number): Model
				return Secrets.clump(a.dressing, p, y, d)
			end, spot.at, spot.yaw, reach, build, name)
		else
			putLee(a, what, spot.prop, spot.lee :: Lee, spot.at, spot.yaw, reach, build, name)
		end
	end
	if b.id == "birch" then
		inCover("lantern (birch)", lanternStep(1), 16, function(p, yaw)
			return Secrets.stoneLantern(folder, p, yaw, hex("#6E9A4E"))
		end)
	elseif b.id == "amber" then
		inCover("ore cart", "sec.lunchbox", 24, function(p, yaw)
			return Secrets.oreCart(folder, p, yaw, pal.accent)
		end)
		-- Top Terrace: a cairn on the quarry's summit (spec rev 146: the natural rock top west of the adit,
		-- Landmarks.AMBER_CAIRN in the landmark frame, x towards the path), away from the adit's mouth and
		-- the top of the timber stairs; owner 2026-12-09 (audit): set back from the rim with a low crest of
		-- rock on its downhill side (Secrets.crest), so it no longer breaks the skyline
		local c = Landmarks.AMBER_CAIRN
		local top = c.Y
		local down = Landmarks.AMBER_DOWNHILL
		local downYaw = math.atan2(sx * down.X, -down.Z) -- the front (local -Z) downhill: world (-sx x, z)
		local cairnFoot: Foot = { cx = 0.35, cz = -1.3, hx = 2.6, hz = 2.7, h = 5.2 } -- with its crest
		local at = Vector3.new(p0.X - sx * c.X, top, p0.Z + c.Z)
		put(a, "cairn", cairnFoot, at, 4, fixed(downYaw), top, function(p, yaw)
			addBoxes(a, Secrets.crest(folder, p, yaw, pal.wall))
			return Secrets.cairn(folder, p, yaw, pal.wall)
		end, "sec.topTerrace")
	elseif b.id == "coral" then
		inCover("Tide Bell", "sec.tideBell", 16, function(p, yaw)
			return Secrets.tideBell(folder, p, yaw)
		end)
		inCover("lantern (coral)", lanternStep(2), 14, function(p, yaw)
			return Secrets.stoneLantern(folder, p, yaw, hex("#3E8E7E"))
		end)
	elseif b.id == "pine" then
		-- Owl's Hollow: a small cave at the back of the gorge behind the timber gate, its mouth to the gate
		-- (world lint debt 2026-12-09: set into a rock outcrop, it stood as a box in the open)
		local owl = plan["sec.owlHollow"]
		put(a, "Owl's Hollow", F.rockHollow, owl.at, 8, fixed(owl.yaw), nil, function(p, yaw)
			local rock = Props.shade(pal.wall, 1.5)
			addBoxes(a, Secrets.hideoutCrag(folder, p, yaw, rock, Secrets.HOLLOW))
			return Secrets.rockHollow(folder, p, yaw, rock)
		end, "sec.owlHollow")
		-- Star stone 2: on a crag top beside the gorge's outer cliff (rock steps up)
		local cs = plan[starStep(2)]
		local q, qy = search(a, "crag", F.crag, cs.at, 26, fixed(cs.yaw))
		if q then
			local crag, top = Secrets.crag(folder, q, qy, Props.shade(pal.wall, 1.4))
			addBoxes(a, crag)
			place(a, Secrets.starStone(folder, top, qy + 0.3, true), starStep(2))
		end
	elseif b.id == "grotto" then
		inCover("toad", "sec.toad", 26, function(p, yaw)
			return Secrets.mushroomToad(folder, p, yaw, hex("#B88AF0"))
		end)
		-- Echo Cave: behind the domed vault, its gap facing the vault
		-- (world lint debt 2026-12-09: set into a rock outcrop, it stood as a box in the open)
		put(a, "Echo Cave", F.echoCave, plan["sec.echoCave"].at, 22, facing(p0), nil, function(p, yaw)
			addBoxes(a, Secrets.hideoutCrag(folder, p, yaw, hex("#4A4060"), Secrets.ECHO))
			return Secrets.echoCave(folder, p, yaw, hex("#4A4060"))
		end, "sec.echoCave")
		inCover("lantern (grotto)", lanternStep(3), 16, function(p, yaw)
			return Secrets.stoneLantern(folder, p, yaw, hex("#9B7BD6"))
		end)
	elseif b.id == "polar" then
		inCover("Lost Sled", "sec.lostSled", 40, function(p, yaw)
			return Secrets.lostSled(folder, p, yaw)
		end)
		put(a, "star stone (polar)", F.starStone, plan[starStep(3)].at, 10, facing(p0), nil, function(p, yaw)
			return Secrets.starStone(folder, p, yaw)
		end, starStep(3))
	elseif b.id == "sanctum" then
		inCover("lantern (sanctum)", lanternStep(4), 10, function(p, yaw)
			return Secrets.stoneLantern(folder, p, yaw, hex("#E8E2D0"))
		end)
	end
	report(a)
end

-- Moves the anchors out of a built world root (World.install puts them in ServerStorage). Nil when
-- the root has none.
function Secrets.takeAnchors(worldRoot: Instance): Folder?
	local f = worldRoot:FindFirstChild(Secrets.FOLDER)
	if f and f:IsA("Folder") then
		f.Parent = nil
		return f
	end
	return nil
end

return Secrets
