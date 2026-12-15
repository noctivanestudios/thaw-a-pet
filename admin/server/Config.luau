--!strict
-- Server-only configuration. StaffConfig owns the immutable root list in both places.
local Config = {}

-- The channel a new console session starts on; LIVE needs the role and the typed word every session.
Config.DEFAULT_CHANNEL = "dev"

-- Locks taken by a trade revert or a rollback give up after this many seconds (the player is online or
-- another admin holds the save).
Config.LOCK_WAIT = 20

return Config
