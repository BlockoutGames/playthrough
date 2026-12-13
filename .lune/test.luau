--!strict
-- lune run test [-- <filter>... --grep <text>]
--
-- Runs Playthrough's own unit specs (tests/**/*.spec.luau) through the CLI's `test` command, from
-- source: the framework is tested with itself. Settings are in playthrough.toml at the root.

local process = require("@lune/process")
local args = require("../packages/cli/src/util/args")
local test = require("../packages/cli/src/commands/test")

local list = { "test" }
for _, value in process.args do
	table.insert(list, value)
end
local ok, code = pcall(test.run, args.parse(list))
if not ok then
	print(`lune run test: {code}`)
	process.exit(2)
end
process.exit(code)
