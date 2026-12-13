--!strict
-- playthrough init: a playthrough.toml with every key at its default, an example end-to-end spec,
-- .playthrough/, coverage/ and playthrough-report/ in .gitignore, and the agent skill in the project's skill folders.
-- Leaves any file that exists as it is.

local fs = require("@lune/fs")
local args = require("../util/args")
local config = require("../project/config")
local embedded = require("../embedded")

-- Where agents look for skills: the Agent Skills folder (Codex, Gemini CLI, Copilot, Cursor) and
-- Claude Code's.
local SKILL_FOLDERS = { ".agents/skills", ".claude/skills" }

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
builder = "rojo"                   # what builds it: "rojo" or "argon"
specs = "e2e"                      # the folder searched for *.e2e.luau files
unit = "tests"                     # the folder searched for *.spec.luau files
runtime = "DevPackages/Playthrough" # where specs require Playthrough from
timeout = 300                      # seconds per spec file, Studio's start included
workers = 1                        # Studio instances run side by side
retries = 0                        # times a failed spec file runs again
coverage = ["src"]                 # what --coverage measures
coverageThreshold = 0              # --coverage fails the run below this percentage
coverageDir = "coverage"           # where lcov.info and index.html are written
report = "playthrough-report"      # where the HTML report is written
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
			for _, entry in { "/.playthrough/", "/coverage/", "/playthrough-report/" } do
				local ignore = fs.readFile(".gitignore")
				if not string.find(ignore, entry, 1, true) then
					local separator = if ignore == "" or string.sub(ignore, -1) == "\n" then "" else "\n"
					fs.writeFile(".gitignore", ignore .. separator .. entry .. "\n")
					print(`added {entry} to .gitignore`)
				end
			end
		end
		-- The agent skill goes where the project already keeps skills; no folder is made for it.
		local installed = false
		for _, folder in SKILL_FOLDERS do
			if fs.isDir(folder) then
				installed = true
				local target = `{folder}/playthrough/SKILL.md`
				if fs.isFile(target) then
					print(`{target} already exists; left as it is`)
				elseif embedded.skill == nil then
					print(`{target} not written: this development build has no skill built in`)
				else
					fs.writeDir(`{folder}/playthrough`)
					fs.writeFile(target, embedded.skill)
					print(`wrote {target}`)
				end
			end
		end
		if not installed then
			print(
				"AI agents: copy skills/playthrough/SKILL.md from the Playthrough repository into your agent's skills folder (docs/ai.md)"
			)
		end
		print("next: playthrough doctor, then playthrough run")
		return 0
	end,
}
