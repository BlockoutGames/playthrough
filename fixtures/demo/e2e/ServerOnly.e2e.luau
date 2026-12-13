--!strict
-- A server-only session: no player windows, the game's server scripts and the engine, for
-- integration tests of services that need no player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 0 }, function()
	test("the server runs the game's scripts with no players", function(session)
		expect(#Players:GetPlayers()).toBe(0)
		expect(session.clients).toHaveLength(0)
		expect(ReplicatedStorage:WaitForChild("DemoRemotes", 5)).toBeTruthy()
		expect(workspace:FindFirstChild("Kiosk")).toBeTruthy()
	end)

	test("adding players is refused with the reason", function(session)
		expect(function()
			session:addClients(1)
		end).toThrow("server-only session")
	end)
end)
