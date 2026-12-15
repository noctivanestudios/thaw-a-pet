--!strict
-- Entry point of the world builders (GAME_SPEC §7). `ensure()` builds Workspace.World when it is
-- missing or its layout signature differs from the source, so the published place and every Studio
-- session run the world that matches the code in Git. Per-area signatures let a test prove that a
-- change in one biome leaves every other area untouched (RLT lesson 43). Every build is linted
-- (PlacementLint); `ensure({ strict = true })` (tools, tests) refuses a world that fails.

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Hub = require(script.Parent.Hub)
local Biome = require(script.Parent.Biome)
local PlacementLint = require(script.Parent.PlacementLint)
local CoplanarLint = require(script.Parent.CoplanarLint)
local LogicLint = require(script.Parent.LogicLint) -- World.logicLint (World.spec gates its hidden rule)
local RoundLint = require(script.Parent.RoundLint) -- map-wide pass 2026-12-09: no round world part
local SurfaceLint = require(script.Parent.SurfaceLint) -- owner 2026-12-09: no seams in the hub's walks
local Materials = require(script.Parent.Materials)
local Secrets = require(script.Parent.Secrets) -- SEC-02
local Bounds = require(script.Parent.Bounds) -- SCAR-04: the Heartwood's bounds
local WallCreep = require(script.Parent.WallCreep) -- SCAR-03
local Heartwood = require(script.Parent.Heartwood) -- SCAR-05
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)

local World = {}

-- Bump when a builder changes in a way the signature cannot see (materials, colours, attributes).
-- 4: texture palette (MAT-01); 5-6: palette rounds 2-3; 7: owner fixes (seams, flicker, ice); 8: 0.01
-- signature, gate undersides; 9: decor flicker resolver; 10: no starter spots at the pens (spec rev 19);
-- 11: IceField attributes instead of spawn markers (spec rev 20); 12: closed boundary (Bounds:
-- invisible walls, backdrop outside the walls, decor kept off wall tops); 13: walkways (Walkway
-- attribute, decor kept off them, lint "path"), path furniture, snow-drift mounds, Amber's railway;
-- 14: pens are keep-out floors (KeepOut on each base kerb, decor kept off them, lint "keepout");
-- 15: Polar slick sheets (ZON-08: the `Slick` folder, decor kept off the ice); 16: the secret props
-- (SEC-02, world/Secrets) and their anchors (moved to ServerStorage on install); 17: spec rev 134, the
-- railway leaves Amber for the Forge (crag, collapsed mine, smelter and smithy yard; smoke, lights);
-- 18: spec rev 135, the Polar Observatory is a walk-in building (hall, dome, telescope, interior);
-- 19: spec rev 137, the Sanctuary is a snowy woodland overtaken by a divine bloom (world/Hallow);
-- 20: spec rev 140, the observatory dome's exact facets, the
-- Forge mine in the side wall (KeepClear, the walk to it kept clear), Amber's adit, the gate lamps
-- off the wall ledges; 21: spec rev 142, hub pens in two columns of 6 and a south row of 4 (no pen
-- over another's apron), merged with 140 in Integration 10; 22: spec rev 143, Sanctum round 2 (dense
-- woodland pockets, the sun gate on a crystal-split hill without terraces, light column, floating
-- shards, heart tree, ground veins, frontier, no clouds over the Sanctuary), merged with Integration 10;
-- 23: spec rev 144, the Forge polish (shaded bevelled ingots, a mould and a crusted runner, a smoking
-- mine shaft, the rails stopped short of the scree at a timber stop, the brazier's coals); 24: spec rev
-- 146, the Amber Quarry is a natural rock hill cut into quarry benches (fresh-rock faces, strata, amber
-- nodules, timber stairs, derrick yard; EncaseAway) with a bigger adit; 25: spec rev 147 SCAR-04, the
-- Heartwood's bounds (the Radiant Scar's boundary opens its far wall's gate, the Heartwood's invisible
-- walls and the placeholder root seal, world/Bounds); 26: spec rev 147, the Radiant Scar's part 1 is the crater
-- of the star-core (no Sun Gate, hill or heart tree; 8 star shards and earth chunks over it, deeper bark)
-- and the bloom creeps onto the Polar face of the Polar-Scar wall (world/WallCreep, SCAR-02/03); 27: spec
-- rev 153, the crater is a real pit with a molten pool (the zone's base opens under it), the Scar zone is
-- built square (Kit.square) and the wall creep covers the whole Polar face; 28: Scar ground polish
-- (owner 2026-12-09): no ground veins, flush toned ground patches, a stepped-bank furrow, set-in square
-- ponds with reeds, gold-tinted wall icicles, and the Polar face infected in the wall itself (no stickers);
-- 30: Forge and Amber decor polish (owner 2026-12-08/09): natural clusters (no decor anvils, scaffolds or
-- crate stacks; basalt columns, obsidian, charred trees, hoodoos, amber outcrops), a shallow lava pool,
-- orange-tinted Forge wall icicles, and the lava-fall nook set into a basalt crag (Secrets.lavaCrag)
-- 31: houses at player scale (owner 2026-12-08/09): the Pine Gorge's walk-in Japanese house (world/PineHouse)
-- with square gate posts, igloos at player scale, the observatory's observing bridge and chair
-- 32: spec rev 147 SCAR-05, the Heartwood (world/Heartwood: walls, gate arch and radiant ice, the path
-- and court, the giant tree and its climbable roots, pockets of old woodland, the block field) and the
-- gate cut through the Scar's far wall
-- 34: world lint debt (2026-12-09): the Pine and Polar frost-barrier crests' warm chunks in smooth tinted
-- ice (no Glacier on orange or gold), the Owl's Hollow and the Echo Cave set into rock (Secrets.hideoutCrag)
-- and the Amber quarry's second timber flight moved off bench B1's corner
-- 35: the Heartwood's tree and court on the west side (owner 2026-12-09, option 2: the Scar's star beam no
-- longer crosses the crown from the Scar's entry or Polar), the path, pockets and clumps re-placed
-- 36 (built as 33 on its branch): the map-wide round-shapes pass (owner 2026-12-08: no balls, circles, ovals or cylinders in world
-- models): Kit.square for the whole world; stepped toned ground patches, set-in stepped ponds and mitred
-- path bends in every zone; stepped rows for disc pools, the slick sheets and the hub's warm circle;
-- toned clumps for the hub's snow shades; octagonal crater floor and court; 12-sided observatory floor
-- and foundation; stepped plank cart wheels and an octagonal sheave; a stepped Heat Tower core.
-- world/RoundLint fails a build with a round part (World.lint, check "round")
-- 38 (37 is a parallel branch's): the Forge's look fixes from the Studio review of build 36 (V21, V24,
-- V42-V44): the frozen lava fall rebuilt as opaque stepped crust tongues with glowing seams over a set-in
-- splash pool, in a columnar basalt crag; a lit nook with a fire and a copper kettle; ice icicles with an
-- amber root (and the barrier crests' Forge chunks in that amber); untextured charred trees that taper;
-- open-top ore carts with a heap in them, and the bunker's ore inside its timbers
-- 39 (37 and 38 are other branches'): Studio visual review 2026-12-09 point fixes: the Birch pond's fence in
-- straight runs along its stepped shore (a gate at the pier, one broken bay); the Grotto spring as water in
-- a stone kerb (dark bed, shallows, a glow, a trickle with foam); mushrooms without the stem collar and with
-- painted square spots; the Echo Cave's mushrooms uneven; the igloo's second ring square (no wedge in the
-- door); the Pine gate painted timber on stone footings, the ice slabs kept off it (EncaseMargin); the hub
-- crater's rim mitred (Props.octagonRing) and the court kerbed with joint bands; the Amber flights' stringers
-- set in and rail posts off the treads; the Pine house's veranda, sill and plinth on one plane; a stepped
-- bush with berries; no one-cell tone strips in ground patches; the frost barrier's sheet opaque up to the
-- bridge, stone lintels for grass zones; two-course hideout crag backs; drifts as stepped snow layers
-- 40 (built as 37 on its branch): the Radiant Scar's crater on a fixed side (HeartwoodLayout.CRATER_SIDE, west: the live game's)
-- instead of the zone's Random roll, which came out west in Studio and east offline (Studio QA 2026-12-09,
-- V38); the Heartwood's tree three times bigger at the zone's centre, with a grove round it (owner
-- 2026-12-09); Polar's far camera from the built geometry (V41)
-- 42: the Forge lava fall, round 3 (Studio review F01/F02): a bright molten stream from a cave mouth high
-- in a crag of tilted masses, widening into a pool with crust rafts, embers and a glowing rim, broken crust
-- plates over it; the blue obsidian slab gone; a brighter nook (F03); opaque amber icicle roots (F05b); the
-- Forge's loose rock a warm broken boulder with no snow (F06)
-- 43 (41 and 42 are other branches'): Studio visual review 2 (2026-12-09) minor fixes: the Birch pond's ice
-- without the slit between two slabs of one row (Props.ROW_BRIDGE); the Grotto spring's source a stepped
-- rock with a slot and a falling stream (stacked see-through blocks round a glowing core, foam and splash
-- at its foot); the octagonal rims' mitre triangles the right way round (no notch at the outer corners);
-- no crest chunks under the frost barriers' bridges; TP_Wood only on flat boards, every other Wood part
-- stock Wood (signs, timbers, sleepers read as brick)
-- 46 (44 and 45 are other branches'): owner 2026-12-09, "Remove the small ponds, except the hub, from the
-- game entirely as decorations": no zone's decor scatter or Scar pocket builds a small pond (frozen or the
-- Grotto's); their slots take the same draws (Scenery.skip) and their spots the zone's own decor
-- 47 (built as 44 on its branch) (41 and 43 are parallel branches'): the Forge lava fall, round 4 (Studio review R3): a glowing source
-- cleft 16 studs up under a brow and one continuous stream down a chute and the rock sheet; overlapping
-- lobes in their own tones with a meandering hot core, cooled crust-red edges and crust plates lying flat
-- inside the flow; the pool kept inside its banks; a brighter nook (the fire's light raised and stronger, a
-- second warm light); the Forge's icicle roots a deep amber band under a glossy see-through glaze, and its
-- icicles in organic clumps (uneven lengths, widths and gaps)
-- 48 (built as 45 on its branch): the Radiant Scar crater's oblique impact (owner 2026-12-09): the
-- furrow gone, the bowl elongated downrange with a low uprange lip; butterfly-wing ejecta of flush stepped
-- gold cells (world/Ejecta: two wings, a forbidden zone uprange, a short downrange tongue, broad breaking
-- rays, secondary craters, thrown blocks); the berm's outer slopes gold; glowing cracks by the pool; the
-- Hidden Shrine by the crater removed (its secret moves to the Heartwood)
-- 49 (built as 41 on its branch): the Heartwood's look pass (owner and Studio QA 2026-12-09): the grove scaled to the tree, forking and
-- arching roots through the zone, over its walls and a little into the Scar, the tree's golden veins and
-- aura, the keeper's shrine with the Hidden Shrine's bell (sec.shrineBell moved from the crater), no pond
-- 51 (50 is a parallel branch's): Forge polish round 5 (Studio review of build 48): no crust squares on the
-- lava fall's vertical stream (thin dark-red cooled edges along its sides; crust only flat on the pool), the
-- source in the stream's own orange in scorched rock; the nook lit (the fire moved into view from the way
-- in, the kettle set down beside it, warm light linings, brighter lights and the lava's wash through the
-- rock sheet); the Forge icicles' amber band and glaze replaced by narrow opaque amber drips of uneven
-- lengths; every zone's freed pond spots dressed as full clumps (a hero, a second prop, two smalls)
-- 53 (built as 50 on its branch): the crater's ejecta, round 2 (Studio check of build 48, owner 2026-12-09): two dominant swept-back
-- wings with bare snow between them (a wide V uprange, a notch each side of one narrow tongue downrange, no
-- collar round the rest of the rim); every tone in the zone's gold family (no brown); tones in clumps with
-- brighter streaks; the wings' inner blanket in low walkable steps (0.2-0.6) by the rim; more and larger
-- thrown blocks in the wings
-- 54 (built as 52 on its branch) (50 and 51 are parallel branches): the Heartwood's third look pass (owner and Studio QA R2 2026-12-09):
-- massive surface roots (humps and saddles) to the walls and thick roots climbing them, bracket fungus,
-- the trunk's glow pool and a stronger aura, the far gold glow (client), the shrine turned and grounded
-- 57 (55 and 56 are parallel branches): the hub's walk surfaces without seams (owner 2026-12-09, screenshot
-- 35: "in the hub, see this layer overlap? it's a problem"): every walk, plaza and court at one top, pieces
-- edge to edge on a 1.5-stud grid (no slab over or under another; world/SurfaceLint, lint "seam"); the
-- plaza one rect (no turned squares) and the court a stepped octagon, both inside a flush darker kerb;
-- the walks end at what they meet; a sill between the gate apron and the gate floor
-- 58 (built as 55 on its branch) (polish of Studio build 54, owner 2026-12-09): the Forge's lava fall removed (crag, fall, pool, nook,
-- lights, emitters, clutter; its spot a decor clearing; `sec.lavaFall` unhosted); the Forge icicles' amber as
-- stepped tapered drips under a glossy glaze; the Heartwood court's glow pool calmer and warmer, its neon
-- square broken into glowing cracks, the band seam gone; the Scar's spread to every wall and corner (far
-- patches, cells under the walls' feet, stains climbing the side walls) in clear yellow golds under amber
-- wings; the coral prop forked (staghorn) and its peach tone gone; the Scar's eye-level cameras clear
-- 60 (built as 56 on its branch) (55 is a parallel branch): the Heartwood's roots rebuilt (owner 2026-12-09: "the roots are cringe"):
-- 7 buttress fins at the trunk (tall where they join it, one smooth sloping edge to the ground, flared
-- feet, gold veins, bracket fungus on their flanks; the shrine hidden in a far bay behind a curtain);
-- field roots of bevelled half-buried logs rising out of the snow and diving under it across the zone to
-- the walls; wall roots hugging the faces in a smooth lean, gripping the crest and hanging over it (tips
-- into the Scar by the gate)
-- 62 (built as 59 on its branch) (56 is a parallel branch's): secrets hidden for real (owner 2026-12-09: "You call it a secret. It stood
-- in literally the most visible place in the zone. If you make secrets — hide them properly"): the Birch hollow
-- log removed (`sec.hollowLog` unhosted); every secret that stood on open ground in the lee of its own cover
-- (Secrets.lee: two cheeks and a back 7.5+ studs tall, the mouth away from the walks): the Snow Friend, the
-- Wishing Well and the first star stone behind column pens, the lanterns, the tide bell, the toad, the ore
-- cart and the sled in rock, snow or coral nooks; the Top Terrace cairn set back behind a low crest; the
-- ore cart's ore no longer glows; LogicLint's hidden rule checks every secret as an error
-- 64 (owner 2026-12-10, Studio check of build 62; 63 is the Heartwood branch): every zone secret's spot
-- reserved before the landmark's pieces, the ice slabs and the decor are laid out (Secrets.reserve,
-- Landmarks.keepOff), so the props land where offline puts them; Lanterns 1, 3 and 4 and the hub's star stone
-- in clumps of the landscape (Secrets.clump: uneven rocks with a birch, a giant mushroom or a fir), Lantern
-- 4's mouth turned to the wall, the hub's star stone light grey, the Snow Friend's banks uneven; the
-- landmark's approach corridor a keep-out for decor as LogicLint reads it; the Scar's corners keep their
-- gold (no wild pocket on a corner's core, wall fragments trimmed last); the Amber west ridge crag turned
-- clear of the Top Terrace cairn
-- 66 (built as 63 on its branch feat/heartwood-flare; 65 is a parallel branch's): the Heartwood's root flare at
-- the trunk (owner 2026-12-10: thicker roots by the trunk), fins kept out of walking and jumping reach
-- (Heartwood.climb), the shrine bay hidden by a root arch (SECRET_OK waiver removed), court flagstones,
-- trunk foot glow deeper amber, wall roots snaking, the crate-like box replaced by root flares
-- 67 (owner 2026-12-10, image 42): the Heartwood's two root bows over the walk removed (65 is a parallel branch's)
-- 68 (built as 65 on its branch fix/g4-crater-slick) (Studio G4 2026-12-10): the Radiant Scar's base layer under the crater's ground cut carries `UnderCut`
-- (no runner floor in the pit, D1); the Polar slick sheets are smooth pale glossy ice (no glacier map) with a
-- white frost rim along their stepped outline and slanted white glint pairs (`Frost` model per sheet, D3)
-- 69 (owner 2026-12-10, images 43 and 45): the Heartwood's buttresses taper from wide at the trunk to their
-- foot in faceted, skewed segments that plunge into the snow (no toe), bark in light and dark plates
-- spiralling up the trunk, moss in the shade and rootlets, gold veins as unbroken lines along the roots,
-- a denser crown with opaque crystals, light shafts parallel along the sun from all round the crown, and
-- no running jump at Boots level 8 onto a fin (Studio B66 A-1)
-- 70 (owner 2026-12-10, image 50, and Studio B69): every fin's and fork's foot dives into the snow (non-solid
-- dive pieces, no end face above the snow) and its field root comes up where the dive is buried; an invisible
-- climb guard over every fin's and fork's solid tip (no collision pop onto a fin); veins from inside the
-- trunk to the foot and on down the dive; the shrine's root knee runs on across its bay (no corridor sees
-- the bell); flower stems and blooms are walked through; the Scar's gold pockets keep 100 studs off the
-- crater; the build's coplanar pass never lifts a piece (a frost cap) off its prop
-- 71: the great tree's gold veins follow and stay inside the edges of the built bark faces.
-- 72: integrated root flares and gold cut into the buttress bark.
-- 73: two large Polar lakes, polished floors in Birch and the hub.
-- 74: wider shoulders over the outgoing field roots.
-- 75: tapered wall roots, gold inlays around the trunk and a passable shrine bay.
-- 76: curved, planted wall roots and closer alignment between successive trunk inlays.
-- 77: crown inlays and tapered wall roots curling over the actual snow caps.
-- 78: low, branching Heartwood roots winding through the snow on all four wall crests.
-- 79: draped roots follow both edges of the raised stone and the lower snow lip.
-- 80: four warm shafts opening below the overlapping Heartwood canopy.
-- 82: reserve the spawn sightline, thin overlapping hub decor and range the Birch sign.
-- 83: display the gate plaque and lettering at the same distance.
-- v84: copper lightning rod atop the heat tower.
-- v85: break up residual wall and snowbank rows after walkway clearance.
-- v86: zone readability pass, including snow cover and blue glacier ice in the Forge.
-- v87: keep the Scar gate bloom connected on the Polar face and its shared crests in ice.
-- v88: taper the Polar gate sandstone into uneven forks above the ice ledges.
World.BUILD_VERSION = 88

local function buildInto(root: Instance)
	-- the map-wide pass (2026-12-09): every area is built square (no round part; world/RoundLint)
	Kit.square = true
	Materials.apply(Hub.build(root), "hub")
	local biomeFolder = Kit.folder(root, "Biomes")
	for _, b in Biomes.list do
		Materials.apply(Biome.build(biomeFolder, b.id), b.id)
		Kit.square = true -- a builder that turned it off never leaks that into the next area
		task.wait()
	end
	-- spec rev 147 (R46, SCAR-04/05): the Heartwood behind the Radiant Scar: its bounds and gate seal
	-- (world/Bounds), then everything in it (world/Heartwood), with the Scar's palette
	local scar = biomeFolder:FindFirstChild(`Biome_{HeartwoodLayout.ZONE}`)
	-- Studio B70 F1 (2026-12-10): the build ran about 11 s without a yield and timed out multi-client
	-- boots; it yields between its heavy steps (and per area in World.lint) so no stretch nears the limit
	task.wait()
	Materials.apply(Heartwood.build(Bounds.buildHeartwood(root), scar), HeartwoodLayout.ZONE)
	Kit.square = true
	task.wait()
	-- spec rev 147 (SCAR-03), 2026-12-09: the Scar's infection in the Polar face of the wall at the Scar's
	-- gate, read from the built walls
	WallCreep.build(biomeFolder)
	task.wait()
	-- randomly placed decor can meet other faces in one plane: pull those faces apart (no flicker)
	CoplanarLint.resolveDecor(root)
end

-- Signatures per area (hub + each biome).
function World.signatures(root: Instance): { [string]: string }
	local out: { [string]: string } = {}
	local hub = root:FindFirstChild("Hub")
	if hub then
		out.hub = Kit.signature(hub)
	end
	local biomes = root:FindFirstChild("Biomes")
	if biomes then
		for _, child in biomes:GetChildren() do
			local id = child:GetAttribute("Biome")
			if type(id) == "string" then
				out[id] = Kit.signature(child)
			end
		end
	end
	local heartwood = root:FindFirstChild("Heartwood") -- spec rev 147 (SCAR-04)
	if heartwood then
		out.heartwood = Kit.signature(heartwood)
	end
	return out
end

function World.combined(sigs: { [string]: string }): string
	local keys = {}
	for k in sigs do
		table.insert(keys, k)
	end
	table.sort(keys)
	local parts = { `v{World.BUILD_VERSION}` }
	if not Secrets.ENABLED then
		table.insert(parts, "no-location-secrets")
	end
	for _, k in keys do
		table.insert(parts, `{k}={sigs[k]}`)
	end
	return table.concat(parts, ";")
end

-- Builds a fresh world into a detached folder and returns it with its signature (used by tests and
-- by ensure()).
function World.buildDetached(): (Model, string)
	local root = Instance.new("Model")
	root.Name = "World"
	buildInto(root)
	task.wait()
	local sig = World.combined(World.signatures(root))
	root:SetAttribute("Signature", sig)
	root:SetAttribute("BuildVersion", World.BUILD_VERSION)
	root:SetAttribute("BuildComplete", true)
	return root, sig
end

-- Placement lint per area (owner rule: no rows, no mirrors, no unrecognisable decor), with a failure
-- for every round part in the area (world/RoundLint, owner 2026-12-08: a blocky world; check "round").
function World.lint(
	root: Instance
): { [string]: { fails: { PlacementLint.Finding }, warns: { PlacementLint.Finding } } }
	local out = {}
	local function withRound(
		area: Instance,
		result: { fails: { PlacementLint.Finding }, warns: { PlacementLint.Finding } }
	)
		for _, f in RoundLint.check(area, root) do
			table.insert(result.fails, f)
		end
		return result
	end
	local hub = root:FindFirstChild("Hub")
	if hub then
		out.hub = withRound(hub, PlacementLint.check(hub, { center = Vector3.zero }))
		-- the hub's walk surfaces join edge to edge at one top (world/SurfaceLint, check "seam")
		for _, f in SurfaceLint.lint(hub, root) do
			table.insert(out.hub.fails, f)
		end
		task.wait() -- Studio B70 F1: one area per resumption
	end
	local biomes = root:FindFirstChild("Biomes")
	if biomes then
		for _, child in biomes:GetChildren() do
			local id = child:GetAttribute("Biome")
			if type(id) == "string" then
				local b = Biomes.get(id)
				out[id] = withRound(child, PlacementLint.check(child, { center = b.origin }))
				task.wait()
			end
		end
	end
	local heartwood = root:FindFirstChild("Heartwood") -- SCAR-05
	if heartwood then
		out.heartwood = withRound(heartwood, PlacementLint.check(heartwood, { center = HeartwoodLayout.CENTRE }))
	end
	return out
end

-- Placement lint failures of a built world: their count and a readable report (areas sorted).
function World.lintFailures(root: Instance): (number, string)
	local lint = World.lint(root)
	local areas = {}
	for area in lint do
		table.insert(areas, area)
	end
	table.sort(areas)
	local count, lines = 0, {}
	for _, area in areas do
		local result = lint[area]
		if #result.fails > 0 then
			count += #result.fails
			table.insert(lines, `{area}: {PlacementLint.format(result, 6)}`)
		end
	end
	return count, table.concat(lines, "\n")
end

-- Logic lint of a built world (does each object make sense where it is: hidden things hidden, niches
-- set into something, endpoints, scale against the avatar, materials, style, approaches). Not a build
-- error and not run on install; tests and tools/sim/logic_lint.luau call it. One rule is a gate: owner
-- 2026-12-09, tests/World.spec fails on any hidden error (a secret in plain sight or bare on open ground).
-- Returns the findings (errors first), those waived by a `LogicOk` attribute, and a readable report.
function World.logicLint(root: Instance, limit: number?): ({ LogicLint.Finding }, { LogicLint.Finding }, string)
	local findings, waived = LogicLint.check(root)
	return findings, waived, LogicLint.format(findings, limit or 40)
end

export type EnsureOptions = {
	-- tools and tests: a lint failure is a build error; nothing is installed and ensure errors
	strict: boolean?,
	-- where the world goes (tests use a scratch folder); default Workspace
	parent: Instance?,
	-- how a non-strict lint failure is reported; default an error in the output that does not stop
	-- the caller (task.spawn(error))
	report: ((string) -> ())?,
}

local function reportLoudly(message: string)
	task.spawn(error, message, 0)
end

-- Installs a built world (`fresh`, signature `sig`) under `opts.parent`, unless the world there
-- already has that signature. The fresh build is always linted (a matching saved world no longer
-- skips it) and the failure count is kept as the attribute LintFails on whichever world stays.
-- Lint failures (owner rule: a code-built world must pass PlacementLint):
--   strict (tools, tests): a build error; the fresh world is destroyed, the old one stays, error.
--   runtime (server start): never blocks play. The code's world is installed anyway, since gates,
--   pens and ice fields come from the same code and a stale world would break them; the failures
--   are reported as an error in the output (design/DECISIONS.md, Codex audit 3.6).
function World.install(fresh: Model, sig: string, opts: EnsureOptions?): Model
	local o: EnsureOptions = opts or {}
	local parent = o.parent or Workspace
	-- SEC-02: the secret anchors never enter the Workspace. They go to ServerStorage (a scratch parent
	-- keeps its own copy), replacing the old ones, whichever world stays (both builds are the same code).
	local anchors = Secrets.takeAnchors(fresh)
	local function storeAnchors()
		local store: Instance = if parent == Workspace then ServerStorage else parent
		local old = store:FindFirstChild(Secrets.FOLDER)
		if old and (anchors or not Secrets.ENABLED) then
			old:Destroy()
		end
		if anchors then
			anchors.Parent = store
		end
	end
	local fails, report = World.lintFailures(fresh)
	fresh:SetAttribute("LintFails", fails)
	if fails > 0 then
		local message = `[World] placement lint: {fails} failure(s)\n{report}`
		if o.strict then
			fresh:Destroy()
			if anchors then
				anchors:Destroy()
			end
			error(`{message}\nworld not installed (strict build)`, 0)
		end
		local reporter = o.report or reportLoudly
		reporter(message)
	end
	local existing = parent:FindFirstChild("World")
	if existing and existing:GetAttribute("Signature") == sig and existing:GetAttribute("BuildComplete") == true then
		fresh:Destroy()
		existing:SetAttribute("LintFails", fails)
		storeAnchors()
		return existing :: Model
	end
	if existing then
		existing:Destroy()
	end
	if parent == Workspace then
		-- the template baseplate and its SpawnLocation (grey plate with the stock decal next to the
		-- Heat Tower, owner review 2026-12-03) are not part of this game; the lobby builds its own spawn
		local baseplate = Workspace:FindFirstChild("Baseplate")
		if baseplate then
			baseplate:Destroy()
		end
		for _, child in Workspace:GetChildren() do
			if child:IsA("SpawnLocation") then
				child:Destroy()
			end
		end
	end
	storeAnchors()
	fresh.Parent = parent
	return fresh
end

-- Builds the world from code and installs it (World.install) when Workspace has none or one with
-- another signature.
function World.ensure(opts: EnsureOptions?): Model
	local fresh, sig = World.buildDetached()
	return World.install(fresh, sig, opts)
end

return World
