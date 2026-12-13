--!strict
local Playthrough = require("../packages/runtime/src")
local test, describe = Playthrough.test, Playthrough.describe

return Playthrough.spec({}, function()
	test("first", function() end)

	describe.skip("group", function()
		-- A skipped block's tests are listed as skipped.
		test("second", function() end)
	end)
end)
