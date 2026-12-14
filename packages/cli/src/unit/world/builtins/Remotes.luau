--!strict
-- Remotes and bindables inside one world. Keeps: BindableEvent:Fire fires Event; BindableFunction:Invoke
-- calls OnInvoke and returns what it returns; RemoteEvent and UnreliableRemoteEvent FireServer (client
-- only), FireClient and FireAllClients (server only) are accepted and go nowhere, so a stub spies
-- on them. A spec plays the other side itself: world:fire(remote, "OnServerEvent", player, ...) or
-- world:callback(remote, "OnServerInvoke")(player, ...). Does not claim a second world, Roblox's
-- copying of tables across the boundary, or InvokeServer and InvokeClient (stub them).

local Engine = require("../engine")

return function(engine: Engine.Engine)
	local membrane = engine.membrane
	local server = engine.side == "server"

	local function from(side: boolean, method: string): (...any) -> ()
		return function()
			if not side then
				error(`{method} can only be called from the {if server then "client" else "server"}`, 2)
			end
		end
	end

	local remote = {
		FireServer = from(not server, "FireServer"),
		FireClient = from(server, "FireClient"),
		FireAllClients = from(server, "FireAllClients"),
	}
	engine.builtin("RemoteEvent", remote)
	engine.builtin("UnreliableRemoteEvent", remote)
	engine.builtin("BindableEvent", {
		Fire = function(bindable: any, ...: any)
			membrane.fire(bindable, "Event", ...)
		end,
	})
	engine.builtin("BindableFunction", {
		Invoke = function(bindable: any, ...: any): ...any
			local callback = membrane.callback(bindable, "OnInvoke")
			if callback == nil then
				error(`{bindable:GetFullName()} has no OnInvoke`, 2)
			end
			return callback(...)
		end,
	})
end
