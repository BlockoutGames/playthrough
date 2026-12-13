--!strict
-- The 3D world: walking to a place, holding a ProximityPrompt, clicking a part, and the reasons
-- each refuses when a player could not do it either.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

local kiosk = workspace:WaitForChild("Kiosk") :: Part
local prompt = kiosk:WaitForChild("Prompt") :: ProximityPrompt
local button = workspace:WaitForChild("Button") :: Part

return Playthrough.spec({ clients = 1 }, function()
	test("a prompt out of reach is refused, then opened after walking to it", function(session)
		local player = session:client(1)
		expect(function()
			player:triggerPrompt(prompt, { timeout = 0.5 })
		end).toThrow("studs away; its MaxActivationDistance is 10")
		player:moveTo(kiosk)
		player:triggerPrompt(prompt)
		session:waitFor(function()
			return player.player:GetAttribute("Opened") == true
		end, { message = "the kiosk to open" })
	end)

	test("clicking a part in the world clicks its ClickDetector", function(session)
		local player = session:client(1)
		player:moveTo(Vector3.new(0, 0, 0))
		player:clickPart(button)
		session:waitFor(function()
			return player.player:GetAttribute("Pressed") == 1
		end, { message = "the button to be pressed" })
	end)

	test("a part behind another cannot be clicked", function(session)
		local player = session:client(1)
		player:moveTo(Vector3.new(0, 0, 0))
		expect(function()
			player:clickPart(workspace:WaitForChild("Hidden") :: Part)
		end).toThrow("Workspace.Hidden is behind Workspace.Button")
	end)

	test("a place the character cannot reach in time fails with how far it got", function(session)
		expect(function()
			session:client(1):moveTo(Vector3.new(0, 0, 120), { timeout = 1 })
		end).toThrow("could not reach")
	end)
end)
