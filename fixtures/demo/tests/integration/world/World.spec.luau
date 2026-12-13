--!strict
-- Integration: the game's server scripts have run on a real server with no players, so what they
-- built is there to check, with Playthrough's own API.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Playthrough = require("../../../DevPackages/Playthrough")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

return Playthrough.spec(function()
	test("the server runs with no players", function()
		expect(#Players:GetPlayers()).toBe(0)
	end)

	describe("what the server script made", function()
		test("its remotes", function(session)
			local remotes = session:waitFor(function()
				return ReplicatedStorage:FindFirstChild("DemoRemotes")
			end, { message = "the demo's remotes" })
			expect(remotes:FindFirstChild("Collect")).toBeTruthy()
			expect(remotes:FindFirstChild("GetCoins")).toBeTruthy()
		end)

		test("the shared total, at zero with nobody collecting", function()
			expect(ReplicatedStorage:GetAttribute("Total")).toBe(0)
		end)

		test("the button's click detector, at the button", function()
			local button = workspace:WaitForChild("Button") :: Part
			expect(button:FindFirstChildOfClass("ClickDetector")).toBeTruthy()
		end)
	end)
end)
