--!strict
local Playthrough = require("../../packages/runtime/src")
local Locations = require("../../packages/plugin/src/Locations")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("find picks out script locations and passes over other text", function()
		local found = Locations.find(
			"ServerScriptService.Shop:31: attempt to index nil\n"
				.. "Stack: ServerScriptService.Shop:31 ReplicatedStorage.Shared.Price:7\n"
				.. "expected 1.5:2 to be e2e/Shop.e2e.luau:12, see Something.Else:4"
		)
		expect(found).toEqual({
			{ text = "ServerScriptService.Shop:31", path = { "ServerScriptService", "Shop" }, line = 31 },
			{ text = "ReplicatedStorage.Shared.Price:7", path = { "ReplicatedStorage", "Shared", "Price" }, line = 7 },
		})
	end)

	test("a client's copy of a script leads back to where it comes from", function()
		expect(Locations.candidates({ "Players", "Player1", "PlayerScripts", "Demo" })).toEqual({
			{ "Players", "Player1", "PlayerScripts", "Demo" },
			{ "StarterPlayer", "StarterPlayerScripts", "Demo" },
		})
		expect(Locations.candidates({ "Players", "Player1", "PlayerGui", "Shop", "Client" })[2]).toEqual({
			"StarterGui",
			"Shop",
			"Client",
		})
		expect(Locations.candidates({ "Workspace", "Player1", "Sprint" })[2]).toEqual({
			"StarterPlayer",
			"StarterCharacterScripts",
			"Sprint",
		})
		expect(#Locations.candidates({ "ServerScriptService", "Shop" })).toBe(1)
	end)
end)
