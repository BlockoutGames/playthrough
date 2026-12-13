--!strict
-- Interfaces drawn in the world: a SurfaceGui on a sign and on a floor pad, and a BillboardGui
-- over the kiosk. Locators find their elements as they find any other, and clicks land where
-- each shows on the screen.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("a button on a sign is clicked where the sign shows it", function(session)
		local player = session:client(1)
		expect(player:getByText("Welcome")).toBeVisible()
		player:getByTestId("sign-press"):click()
		expect(player:getByTestId("sign-press")).toHaveText("Pressed")
	end)

	test("a button on the far side of the sign cannot be clicked", function(session)
		expect(function()
			session:client(1):getByTestId("sign-behind"):click({ timeout = 0.5 })
		end).toThrow("turned away from the camera")
	end)

	test("a button on the top of a floor pad is clicked", function(session)
		local player = session:client(1)
		player:getByTestId("pad-press"):click()
		expect(player:getByTestId("pad-press")).toHaveText("Pressed")
	end)

	test("a button on a billboard is clicked", function(session)
		local player = session:client(1)
		player:getByTestId("kiosk-ping"):click()
		expect(player:getByTestId("kiosk-ping")).toHaveText("Pressed")
	end)
end)
