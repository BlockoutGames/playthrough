--!strict
-- Remote events: what a click sends the server and what the server sends back, and a client
-- that fires remotes itself, as a modified client could.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("a click sends one Collect and the server answers with Collected", function(session)
		local player = session:client(1)
		player:getByTestId("collect"):click()
		local sent = session:waitForRemoteEvent("Collect")
		expect(sent.client).toBe(1)
		expect(sent.path).toBe("ReplicatedStorage.DemoRemotes.Collect")
		expect(session:remoteEvents("Collect")).toHaveLength(1)
		expect
			.poll(function()
				return #player:remoteEvents("Collected")
			end)
			.toBe(1)
		expect(player:remoteEvents("Collected")[1].args[1]).toBe(1)
	end)

	test("each test sees only its own events", function(session)
		expect(session:remoteEvents("Collect")).toHaveLength(0)
		expect(session:client(1):remoteEvents()).toHaveLength(0)
	end)

	test("a client can fire and invoke remotes directly", function(session)
		local player = session:client(1)
		player:fireServer("Collect")
		player:fireServer("ReplicatedStorage.DemoRemotes.Collect")
		session:waitFor(function()
			return player.player:GetAttribute("Coins") == 3
		end)
		expect(player:invokeServer("GetCoins")).toBe(3)
		expect(session:remoteEvents("Collect")).toHaveLength(2)
	end)

	test("a remote that does not exist is named in the failure", function(session)
		expect(function()
			session:client(1):fireServer("Nope")
		end).toThrow('no RemoteEvent named "Nope"')
	end)
end)
