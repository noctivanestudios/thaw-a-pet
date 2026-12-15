--!strict
-- Run the admin place's registered revert/rollback handlers against the same
-- fake saves used by the recovery adapter. No network, service or wall waits.
return function(t: any, w: any): any
	local ok, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	if not ok then
		t.skip("admin handlers need the offline Lune tree")
	end
	local luau = (require :: any)("@lune/luau")
	local sss: any = game:GetService("ServerScriptService")
	local admin = sss.Admin
	local port = (require :: any)(sss.GameData.StorePort)
	local copy = port.deepCopy
	local h: any = { snapshots = {}, audits = {}, actor = { userId = 99, name = "fixture" } }
	local function noop() end
	local function user(key: string): number
		return assert(tonumber(string.match(key, "^Player_(%d+)$")), "unexpected profile")
	end
	w.profiles.GetAsync = function(_: any, key: string, version: string)
		assert(version == "before", "unexpected snapshot")
		return { Data = copy(h.snapshots[user(key)]), KeyInfo = { CreatedTime = 100000 } }
	end
	w.profiles.StartSessionAsync = function(_: any, key: string)
		local u = user(key)
		assert(not w.held[u], "lock collision")
		if h.beforeLock then
			h.beforeLock(u)
		end
		assert(not w.held[u], "other operation did not release the session")
		w.held[u] = true
		local notify: any = noop
		local s: any = { Data = copy(w.d[u]), Reconcile = noop }
		s.OnAfterSave = {
			Connect = function(_: any, fn: any)
				notify = fn
				return {
					Disconnect = function()
						notify = noop
					end,
				}
			end,
		}
		s.IsActive = function()
			return w.held[u] == true
		end
		s.Save = function()
			w.d[u] = copy(s.Data)
			notify(w.d[u])
		end
		s.EndSession = function()
			s.Save()
			w.held[u] = nil
		end
		return s
	end
	local deps: { [any]: any } = {
		[admin.Channels] = { MOCK = false },
		[admin.Config] = { LOCK_WAIT = 1 },
		[admin.Reader] = {
			view = function(_: any, u: number)
				return { Data = copy(w.d[u]) }
			end,
			sessionOf = noop,
			tradeId = function(id: string)
				return id
			end,
		},
		[admin.Writer] = {
			register = function(k: string, v: any)
				h[k] = v
			end,
			deepCopy = copy,
			newId = function()
				return "offline"
			end,
			audit = function(_: any, _: any, row: any)
				table.insert(h.audits, row)
			end,
		},
	}
	local services: any = {
		ReplicatedStorage = game:GetService("ReplicatedStorage"),
		ServerScriptService = sss,
		DataStoreService = {
			GetRequestBudgetForRequestType = function()
				return 100
			end,
		},
	}
	local path = "admin/server/Locked.luau"
	local locked = luau.load(fs.readFile(path), {
		debugName = path,
		environment = {
			script = admin.Locked,
			Enum = Enum,
			game = {
				JobId = "offline",
				PlaceId = 0,
				GetService = function(_: any, key: string)
					return services[key]
				end,
			},
			task = {
				delay = function(_: number, fn: any)
					fn()
				end,
			},
			require = function(node: any)
				return deps[node] or (require :: any)(node)
			end,
		},
	})()
	locked.register()
	return h
end
