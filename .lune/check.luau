--!strict
-- lune run check
--
-- Everything CI checks, in one command: formatting (StyLua), lint (Selene, actionlint), strict types
-- (luau-lsp: the runtime and the Studio plugin against the Roblox API, the CLI, tests and scripts against Lune's),
-- and the unit specs. Stops at the first step that fails. The end-to-end self-test needs
-- Roblox Studio, so it runs separately: lune run selftest.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")

-- Pinned to the luau-lsp release in rokit.toml: bump both together.
local LUAU_LSP_VERSION = "1.70.1"
local DEFINITIONS = `build/globalTypes-{LUAU_LSP_VERSION}.d.luau`

local function step(label: string, program: string, arguments: { string })
	print(`> {label}`)
	local result = process.exec(program, arguments, { stdio = "inherit" })
	if not result.ok then
		print(`\n{label} failed`)
		process.exit(1)
	end
end

if not fs.isDir("build") then
	fs.writeDir("build")
end
if not fs.isFile(DEFINITIONS) then
	print("Downloading the Roblox type definitions...")
	local response = net.request(
		`https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/{LUAU_LSP_VERSION}/scripts/globalTypes.None.d.luau`
	)
	assert(response.ok, `could not download the type definitions: {response.statusCode}`)
	fs.writeFile(DEFINITIONS, response.body)
end

local FOLDERS = { "packages", "tests", ".lune", "fixtures" }

step("format", "stylua", { "--check", table.unpack(FOLDERS) })
step("lint", "selene", FOLDERS)
step("workflows", "actionlint", {})
step("sourcemap", "rojo", { "sourcemap", "packages/runtime/default.project.json", "--output", "sourcemap.json" })
step("types: runtime, plugin", "luau-lsp", {
	"analyze",
	"--platform=roblox",
	`--definitions={DEFINITIONS}`,
	"--sourcemap=sourcemap.json",
	"packages/runtime/src",
	"packages/plugin/src",
})
-- The runtime is checked above, against the Roblox API; here the files that run in Lune.
step("types: cli, tests, scripts", "luau-lsp", {
	"analyze",
	"--platform=standard",
	`--definitions={DEFINITIONS}`,
	"--ignore=packages/runtime/**",
	"packages/cli/src",
	"tests",
	".lune",
})
step("unit specs", "lune", { "run", "test" })
print("\nall checks passed")
