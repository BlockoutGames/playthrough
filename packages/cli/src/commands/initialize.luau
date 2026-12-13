--!strict
-- playthrough init: a playthrough.toml with every key at its default, an example end-to-end spec,
-- and .playthrough/ and coverage/ in .gitignore. Leaves any file that exists as it is.

local fs = require("@lune/fs")
local args = require("../util/args")
local config = require("../project/config")

local EXAMPLE_SPEC = [[
--!strict
-- An example Playthrough spec. Each test drives a real client through its screen.
-- Docs: https://github.com/BlockoutGames/playthrough/blob/main/docs/writing-tests.md

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("the game loads for a player", function(session)
		local player = session:client(1)
		expect(player.player.Parent).toBe(game:GetService("Players"))
		print(player:snapshot())
	end)
end)
]]

local EXAMPLE_CONFIG = [[
# Playthrough settings. Every key is optional; these are the defaults.
# Docs: https://github.com/BlockoutGames/playthrough/blob/main/docs/configuration.md

project = "default.project.json"   # the Rojo project the test place is built from
specs = "e2e"                      # the folder searched for *.e2e.luau files
unit = "tests"                     # the folder searched for *.spec.luau files
runtime = "DevPackages/Playthrough" # where specs require Playthrough from
timeout = 300                      # seconds per spec file, Studio's start included
workers = 1                        # Studio instances run side by side
coverage = ["src"]                 # what --coverage measures
coverageThreshold = 0              # --coverage fails the run below this percentage
coverageDir = "coverage"           # where lcov.info and index.html are written
]]

return {
	name = "init",
	usage = "init",
	summary = "Add playthrough.toml and an example spec",
	options = {},
	run = function(_: args.Parsed): number
		if fs.isFile(config.FILE) then
			print(`{config.FILE} already exists; left as it is`)
		else
			fs.writeFile(config.FILE, EXAMPLE_CONFIG)
			print(`wrote {config.FILE}`)
		end
		if not fs.isDir("e2e") then
			fs.writeDir("e2e")
		end
		local example = "e2e/Example.e2e.luau"
		if fs.isFile(example) then
			print(`{example} already exists; left as it is`)
		else
			fs.writeFile(example, EXAMPLE_SPEC)
			print(`wrote {example}`)
		end
		if fs.isFile(".gitignore") then
			for _, entry in { "/.playthrough/", "/coverage/" } do
				local ignore = fs.readFile(".gitignore")
				if not string.find(ignore, entry, 1, true) then
					local separator = if ignore == "" or string.sub(ignore, -1) == "\n" then "" else "\n"
					fs.writeFile(".gitignore", ignore .. separator .. entry .. "\n")
					print(`added {entry} to .gitignore`)
				end
			end
		end
		print("next: playthrough doctor, then playthrough run")
		return 0
	end,
}
