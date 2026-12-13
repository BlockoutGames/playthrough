--!strict
local Playthrough = require("../../../packages/runtime/src")
local completions = require("../../../packages/cli/src/util/completions")
local test, expect = Playthrough.test, Playthrough.expect

local COMMANDS = {
	{ name = "run", summary = "Run the end-to-end specs", options = { "grep", "workers" } },
	{ name = "list", summary = "List the tests", options = { "config" } },
}

local function has(text: string, part: string): boolean
	return string.find(text, part, 1, true) ~= nil
end

return Playthrough.spec(function()
	test("every shell completes the commands and each one's options", function()
		for _, shell in completions.SHELLS do
			local script = completions.script(shell, COMMANDS) :: string
			expect(has(script, "run")).toBe(true)
			expect(has(script, "list")).toBe(true)
			expect(has(script, "completions")).toBe(true)
			expect(has(script, if shell == "fish" then "-l workers -r" else "--workers")).toBe(true)
		end
	end)

	test("bash keeps options per command", function()
		local script = completions.script("bash", COMMANDS) :: string
		expect(has(script, 'run) words="--grep --workers --help" ;;')).toBe(true)
		expect(has(script, 'list) words="--config --help" ;;')).toBe(true)
	end)

	test("fish quotes descriptions with apostrophes", function()
		local script =
			completions.script("fish", { { name = "x", summary = "Studio's start", options = {} } }) :: string
		expect(has(script, [[-d 'Studio\'s start']])).toBe(true)
	end)

	test("an unknown shell gives nothing", function()
		expect(completions.script("tcsh", COMMANDS)).toBe(nil)
	end)
end)
