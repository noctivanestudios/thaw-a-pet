--!strict
-- The admin console's one remote (spec rev 164, ADM-01): the client asks, the server answers. Lives only in
-- the admin place (admin.project.json); the game place has no admin remote. Every request goes through the
-- server's gate (allowlist, role, rate limit, Data/AdminGate) and returns { ok, data?, err? }.

local AdminProtocol = {}

AdminProtocol.REMOTE = "AdminRequest" -- RemoteFunction in ReplicatedStorage (client -> server only)

export type Reply = { ok: boolean, data: any?, err: string? }

AdminProtocol.PAGE = 50 -- journal events and trades per page

return AdminProtocol
