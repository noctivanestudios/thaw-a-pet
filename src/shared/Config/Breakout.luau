--!strict
-- The block breaking open and the pet breaking out (spec rev 162b; owner 2026-12-09: "Make the pet start
-- running away a bit later. It starts running while my ice-breaking animation is still playing."). One
-- source of truth for both sides, so they cannot drift:
-- * the client's break animation reads its lengths here: the shards' flight per block class
--   (Effects/IceBreak, from IceController's crack) and the crack's camera hold (BeamController.CRACK_HOLD);
-- * the server holds a freshly cracked block's runner where the block stood for `holdSeconds(class)`: the
--   longest of them (`breakSeconds`) plus BEAT (Systems/Catch through CatchLogic.breakout; the offline chase
--   sim tools/sim/catch_sim.luau models the same hold).
-- During the break the pet cannot be caught (the ring stays empty); during the beat it stands free and
-- glances at its owner, and the ring fills while the owner's net covers it (an owner who thawed it from
-- close by is rewarded); no re-freeze clock counts during either. Players can move once the camera returns. Low effects and
-- Reduced Motion play the same shard flight (IceBreak has no reduced variant), so the full length is the
-- longest. The client sees the crack and the runner's first stamped pose together and draws the runner
-- SnapshotLogic.DELAY behind the server, so the bolt shows at least BEAT (plus that delay) after the last
-- shard is gone.

local Breakout = {}

-- Seconds the break's shards fly, per ice block class (Config/IceClasses ids; tests/Breakout.spec checks
-- every class has one). The same for every class today; a class that gets a longer break changes this
-- table only, and its runner waits for it.
Breakout.SHARD_LIFE = {
	small = 0.38,
	medium = 0.38,
	large = 0.38,
	titan = 0.38,
	core = 0.38,
} :: { [string]: number }
-- Seconds the Thaw focus camera holds on the shards before it is handed back (the controls come back at
-- once; 2026-12-04 visual review: the cut hid the break).
Breakout.CAMERA_HOLD = 0.35
-- Seconds the pet stands free after the break before it bolts.
-- Keep one 10 Hz catch tick for the glance, with a half-second total release.
Breakout.BEAT = 0.12

local longest = 0
for _, s in Breakout.SHARD_LIFE do
	longest = math.max(longest, s)
end
-- The longest shard flight of any class (an unknown class or a block with none: Great Ice, Core Ice).
Breakout.SHARD_LONGEST = longest

-- Seconds the shards of a `classId` block fly (unknown or nil: the longest, so a runner never bolts early).
function Breakout.shardLife(classId: string?): number
	local s = if classId then Breakout.SHARD_LIFE[classId] else nil
	return s or Breakout.SHARD_LONGEST
end

-- Seconds the client's break animation of a `classId` block lasts: the longest of its parts.
function Breakout.breakSeconds(classId: string?): number
	return math.max(Breakout.shardLife(classId), Breakout.CAMERA_HOLD)
end

-- Seconds after the crack a `classId` block's runner starts to run: the break, then the beat.
function Breakout.holdSeconds(classId: string?): number
	return Breakout.breakSeconds(classId) + Breakout.BEAT
end

return Breakout
