--!strict
-- Exhibit pets at their real relative size (spec rev 130; owner 2026-12-06,
-- design/owner-input/2026-12-06-ember-marker-exhibit-size.md: "несправжній розмір петів на виставці ...
-- лишати чи показувати реальний", answered "та, давай" to one shared base scale). Every pet on show is
-- drawn at `baseScale` of its world size (PetLogic.worldScale: the size it had in its ice block, as a
-- runner and as a follower), so a bigger pet stands bigger on the pen. Only a pet too big for its slot
-- is capped, by the slot's room (ExhibitLogic.slotRoom): never into a neighbour's room, the high step
-- behind the front row, the back wall or the awning, and never into its own name tag.

local ExhibitSize = {
	-- the share of the world size every pet on show is drawn at (rev 130: 0.6)
	baseScale = 0.6,
	-- studs kept free on every side of a slot's room: two neighbouring rooms are `gap` apart and a room
	-- stays `gap / 2` off the step, the wall and the awning
	gap = 0.3,
	-- Flyers (Studio review 2 2026-12-09, M01: both moths read tiny on their pads from the path). A pet
	-- whose wings are spread flat (Pets `p.wings`: the Night Moth and the Starlight Moth) is sized by its
	-- wingspan and its body is a fraction of that, so at baseScale its body was a sliver (wingspan 0.77-1.15
	-- studs at the smallest roll). On show its wingspan is at least `minFlyerSpan` studs: about 8 degrees
	-- of view, a readable silhouette, from the path 15 studs off. Above the floor it keeps baseScale x its
	-- world size, so a bigger roll still draws bigger; the slot's room still caps it. Catch and drop sizes
	-- are unchanged.
	minFlyerSpan = 2.2,
}

return ExhibitSize
