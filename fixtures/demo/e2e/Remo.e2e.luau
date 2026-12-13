--!strict
-- Remo's names: the demo has no Remo, so the test builds the layout Remo (littensy/remo) makes at
-- runtime: one remote per declared remote, named with its dotted name, in a Configuration called
-- "container" inside the package. Then fires and invokes them by those names.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("fire, record and invoke by Remo's dotted names", function(session)
		local package = Instance.new("Folder")
		package.Name = "remo"
		local container = Instance.new("Configuration")
		container.Name = "container"
		container.Parent = package
		local buy = Instance.new("RemoteEvent")
		buy.Name = "shop.buy"
		buy.Parent = container
		local getItems = Instance.new("RemoteFunction")
		getItems.Name = "shop.getItems"
		getItems.Parent = container
		local bought = {}
		buy.OnServerEvent:Connect(function(_, item)
			table.insert(bought, item)
		end)
		getItems.OnServerInvoke = function()
			return { "sword", "shield" }
		end
		package.Parent = ReplicatedStorage
		-- A remote added during a session is recorded from a second after it appears, and the
		-- client needs it replicated.
		task.wait(1.5)

		local player = session:client(1)
		player:fireServer("shop.buy", "sword")
		expect(session:waitForRemoteEvent("shop.buy").args).toEqual({ "sword" })
		-- The game's handler ran on the same event the recorder saw.
		expect(bought).toEqual({ "sword" })
		expect(player:invokeServer("shop.getItems")).toEqual({ "sword", "shield" })
		package:Destroy()
	end)
end)
