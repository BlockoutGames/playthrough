--!strict
local Playthrough = require("../../../packages/runtime/src")
local studio = require("../../../packages/cli/src/studio/studio")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("the background launch hands Studio its arguments as they are", function()
		expect(studio.commandLine("C:\\Roblox\\RobloxStudioBeta.exe", {
			"--task",
			"RunScript",
			"--localPlaceFile",
			"C:\\My Games\\work\\worker-1.rbxl",
			"",
		})).toBe(
			'C:\\Roblox\\RobloxStudioBeta.exe --task RunScript --localPlaceFile "C:\\My Games\\work\\worker-1.rbxl" ""'
		)
		-- Backslashes are doubled only before a quote, the closing one included.
		expect(studio.commandLine("a", { 'say "hi"', "C:\\a b\\", "x\\y" })).toBe('a "say \\"hi\\"" "C:\\a b\\\\" x\\y')
	end)

	test("windows show when asked, and always off Windows", function()
		expect(studio.showsWindows(false, "windows")).toBe(false)
		expect(studio.showsWindows(true, "windows")).toBe(true)
		expect(studio.showsWindows(false, "macos")).toBe(true)
	end)
end)
