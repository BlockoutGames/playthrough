--!strict
-- lune run selftest [-- <run options>]
--
-- Builds the executable and runs it against the demo game in fixtures/demo: Playthrough's own
-- end-to-end test. Needs Roblox Studio installed and signed in; Studio's windows open while it
-- runs, and real mouse or keyboard input on them can disturb a test.

local process = require("@lune/process")

local function run(program: string, arguments: { string }, cwd: string?)
	local result = process.exec(program, arguments, { stdio = "inherit", cwd = cwd })
	if not result.ok then
		process.exit(result.code)
	end
end

run("lune", { "run", "bundle" })
-- Absolute: a program path is resolved from this folder, not from the child's cwd.
local executable = `{process.cwd}build/playthrough{if process.os == "windows" then ".exe" else ""}`
local arguments = { "run" }
for _, value in process.args do
	if value ~= "--" then
		table.insert(arguments, value)
	end
end
run(executable, arguments, "fixtures/demo")
