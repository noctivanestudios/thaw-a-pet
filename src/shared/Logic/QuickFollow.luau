--!strict
-- Quick follow in the Pets panel (GAME_SPEC rev 126, §8 Quick follow; owner 2026-12-06: "I need to
-- follow and unfollow pets quickly. Now I have to scroll a long time to find the pets to unfollow, to
-- follow new ones"). Pure: what a tap on the Following strip or on a card's follow toggle asks the
-- server for. The pedestal stores the exhibited pet. The server checks every move again (R40).
-- * Strip: one tile per owned follow slot, the followers in follow order, then empty slots ("+").
--   A follower tile: tap = unfollow (store) at once. An empty tile does nothing.
-- * Card toggle: a follower stops following; a pet in a trade is refused ("trade"); with a free slot the
--   pet follows; with every slot taken and one slot it swaps with the follower at once; with two or more
--   it opens swap mode (the strip's tiles pulse) for that pet.
-- * Swap mode: a follower tile swaps it in, in one request (`PetFollow(id, true, out)`: the new pet takes
--   that tile's place); a tile offered in a trade is refused and swap mode stays; a tile that became empty
--   takes the pet as a plain follow; tapping the same toggle again, a card or anywhere else cancels.

local QuickFollow = {}

-- Swap mode's look on the swappable follower tiles (§8 Quick follow: "the follower tiles pulse gold (a
-- steady gold rim with Reduced Motion)"). G2 judge 2026-12-10 (image 04: swap mode could not be told from
-- normal mode in a still): at the pulse's low point the rim was 2 px, thinner than the 3 px rarity rim,
-- and the glow nearly clear. Now every point of the pulse is a clear cue: a gold rim of SWAP_RIM.low ..
-- high px over the tile's gold glow at SWAP_GLOW.low .. high transparency (s = 0 .. 1).
QuickFollow.RARITY_RIM = 3 -- a strip tile's rim at rest (CollectionController)
QuickFollow.SWAP_RIM = { low = 5, high = 6 }
QuickFollow.SWAP_GLOW = { low = 0.55, high = 0.3 }

-- The rim thickness and the glow transparency at pulse phase `s` (0 .. 1; Reduced Motion: 1).
function QuickFollow.swapCue(s: number): (number, number)
	local k = math.clamp(if s == s then s else 1, 0, 1)
	local R, G = QuickFollow.SWAP_RIM, QuickFollow.SWAP_GLOW
	return R.low + (R.high - R.low) * k, G.low + (G.high - G.low) * k
end

export type Ctx = {
	followers: { string }, -- in follow order (profile.followers)
	slots: number, -- owned follow slots (PlaceLogic.slots)
	trade: { [string]: boolean }, -- pets offered in the open trade
	owned: (id: string) -> boolean,
}

-- One strip tile: a follower (`id`) or an empty owned slot (`id` nil); `offered`: in a trade.
export type Tile = { id: string?, offered: boolean }

export type Action = "none" | "follow" | "unfollow" | "store" | "swap" | "pick" | "cancel" | "blocked"

-- `id`: the pet to follow or unfollow (follow, unfollow, swap, pick); `replace`: the follower a swap
-- stores; `reason`: a UiText.followReason key (blocked).
export type Decision = { action: Action, id: string?, replace: string?, reason: string? }

local function decision(action: Action, id: string?, replace: string?, reason: string?): Decision
	return { action = action, id = id, replace = replace, reason = reason }
end

-- The strip's tiles: one per owned slot (at least 1), followers first in follow order.
function QuickFollow.tiles(ctx: Ctx): { Tile }
	local n = math.max(1, math.floor(ctx.slots))
	local out: { Tile } = {}
	for i = 1, n do
		local id = ctx.followers[i]
		out[i] = { id = id, offered = id ~= nil and ctx.trade[id] == true }
	end
	return out
end

local function isFollowing(ctx: Ctx, id: string): boolean
	return table.find(ctx.followers, id) ~= nil
end

-- The followers that may be swapped out (not offered in a trade), in follow order.
function QuickFollow.swappable(ctx: Ctx): { string }
	local out = {}
	for _, id in ctx.followers do
		if not ctx.trade[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- Whether swap mode for `id` still makes sense after a sync: the pet is owned, does not follow, is
-- not offered in a trade, every slot is taken and some follower can be swapped out.
function QuickFollow.swapValid(ctx: Ctx, id: string?): boolean
	if not id or not ctx.owned(id) or isFollowing(ctx, id) or ctx.trade[id] then
		return false
	end
	return #ctx.followers >= ctx.slots and #QuickFollow.swappable(ctx) > 0
end

-- A tap on the follow toggle of pet `id`'s card; `swapId`: the pet swap mode waits for, if any.
function QuickFollow.toggle(ctx: Ctx, id: string, swapId: string?, onShow: boolean?): Decision
	if not ctx.owned(id) then
		return decision("none")
	end
	if swapId == id or (onShow and swapId ~= nil) then
		return decision("cancel")
	end
	if ctx.trade[id] then
		return decision("blocked", id, nil, "trade")
	end
	if isFollowing(ctx, id) then
		return decision("unfollow", id)
	end
	if onShow then
		return decision("store", id)
	end
	if #ctx.followers < ctx.slots then
		return decision("follow", id)
	end
	local free = QuickFollow.swappable(ctx)
	if #free == 0 then
		return decision("blocked", id, nil, "slots")
	end
	if ctx.slots <= 1 then
		return decision("swap", id, free[1]) -- one slot: nothing to choose
	end
	return decision("pick", id)
end

-- A tap on strip tile `index`; `swapId`: the pet swap mode waits for, if any.
function QuickFollow.tapTile(ctx: Ctx, index: number, swapId: string?): Decision
	local tile = QuickFollow.tiles(ctx)[index]
	if not tile then
		return decision("none")
	end
	if swapId then
		if not ctx.owned(swapId) or isFollowing(ctx, swapId) or ctx.trade[swapId] then
			return decision("cancel")
		end
		if tile.id == nil then
			return decision("follow", swapId) -- a slot opened meanwhile: the pet takes it
		elseif tile.offered then
			return decision("blocked", tile.id, nil, "trade")
		end
		return decision("swap", swapId, tile.id)
	end
	if tile.id == nil then
		return decision("none")
	elseif tile.offered then
		return decision("blocked", tile.id, nil, "trade")
	end
	return decision("unfollow", tile.id)
end

return QuickFollow
