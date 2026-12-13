--!strict
-- toBeAccessible on the demo's interface. The top bar's buttons are white 20 px text on blue
-- (48, 120, 255): about 4.0:1, under WCAG's 4.5:1 for normal text, so they fail by default and pass
-- with a lower threshold. The shop window passes once the same threshold is given.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("the blue buttons are under 4.5:1, and pass at 3.5:1", function(session)
		local player = session:client(1)
		local shopButton = player:getByTestId("open-shop")
		expect(shopButton).never.toBeAccessible()
		expect(shopButton).toBeAccessible({ contrast = 3.5 })
	end)

	test("the open shop has no other issue", function(session)
		local player = session:client(1)
		player:getByTestId("open-shop"):click()
		expect(player:getByTestId("shop")).toBeAccessible({ contrast = 3.5 })
	end)

	test("a hidden element is not accessible: it must be shown", function(session)
		local player = session:client(1)
		expect(player:getByTestId("shop")).never.toBeAccessible({ timeout = 1 })
	end)

	test("the touch target is an option", function(session)
		local player = session:client(1)
		-- The top bar's buttons are 140x44.
		expect(player:getByTestId("collect")).toBeAccessible({ contrast = 3.5 })
		expect(player:getByTestId("collect")).never.toBeAccessible({ contrast = 3.5, minTouchTarget = 48 })
	end)
end)
