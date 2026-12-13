--!strict
-- lune run plugincheck
--
-- Checks the Studio plugin's runs end to end, without installing it: builds the executable and
-- the plugin, starts `playthrough serve` in fixtures/demo, opens the demo game in Studio with the
-- plugin's modules in ServerStorage, and from there (a plugin-level script, as the plugin is)
-- runs three spec files one after another through serve: one player, two players with saves,
-- and a server-only session. Needs Roblox Studio installed and signed in.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")
local studio = require("../packages/cli/src/studio/studio")

local DEMO = "fixtures/demo"
local WORK = `{DEMO}/.playthrough`
local PORT = 34874 -- not serve's default, so a serve the developer has running is left alone
local MARKER = "PLAYTHROUGH_PLUGINCHECK "
local SPECS = { "Shop", "Saves", "ServerOnly" }

local function run(program: string, arguments: { string }, cwd: string?)
	local result = process.exec(program, arguments, { stdio = "inherit", cwd = cwd })
	if not result.ok then
		process.exit(result.code)
	end
end

run("lune", { "run", "bundle" })
run("rojo", { "build", "packages/plugin/default.project.json", "--output", "build/Playthrough.rbxm" })
if not fs.isDir(WORK) then
	fs.writeDir(WORK)
end
run("rojo", { "build", "default.project.json", "--output", ".playthrough/plugincheck.rbxl" }, DEMO)

-- The demo game as a developer has it open, with the plugin's modules where a script can reach them.
local game = roblox.deserializePlace(fs.readFile(`{WORK}/plugincheck.rbxl`))
for _, instance in roblox.deserializeModel(fs.readFile("build/Playthrough.rbxm")) do
	instance.Parent = game:GetService("ServerStorage")
end
-- A plugin may reach localhost as it is; a command-line script needs HTTP on for the place.
(game:GetService("HttpService") :: any).HttpEnabled = true
fs.writeFile(`{WORK}/plugincheck.rbxl`, roblox.serializePlace(game))

local executable = `{process.cwd}build/playthrough{if process.os == "windows" then ".exe" else ""}`
local serve = process.create(executable, { "serve", "--port", tostring(PORT) }, { cwd = DEMO })
local ready = false
for _ = 1, 50 do
	local ok, response = pcall(net.request, `http://127.0.0.1:{PORT}/api/info`)
	if ok and response.ok then
		ready = true
		break
	end
	task.wait(0.2)
end
if not ready then
	serve:kill()
	error("playthrough serve did not start")
end

local boot = table.concat({
	"--!nocheck",
	'local HttpService = game:GetService("HttpService")',
	'local folder = game:GetService("ServerStorage"):WaitForChild("Playthrough")',
	"local Connection = require(folder.Connection)",
	"local Run = require(folder.Run)",
	`local wanted = HttpService:JSONDecode({string.format("%q", serde.encode("json", SPECS))})`,
	"local ok, problem = pcall(function()",
	`	local connection = Connection.new("localhost:{PORT}")`,
	"	local specs = {}",
	"	for _, spec in connection.specs() do",
	"		for _, name in wanted do",
	'			if string.find(spec.file, name .. ".e2e", 1, true) then table.insert(specs, spec) end',
	"		end",
	"	end",
	"	local summary = { files = {}, left = false }",
	"	summary.results = Run.all(connection, specs, {})",
	"	for _, result in summary.results do",
	"		local passed, failed = 0, 0",
	"		for _, test in result.tests do",
	'			if test.status == "passed" then passed += 1 elseif test.status == "failed" then failed += 1 end',
	"		end",
	"		table.insert(summary.files, { file = result.file, passed = passed, failed = failed, error = result.error })",
	"	end",
	'	summary.left = game:GetService("ReplicatedStorage"):FindFirstChild("Playthrough") ~= nil',
	-- The panel, built and filled with these results, shows one line per test that passed.
	"	local Panel = require(folder.Panel)",
	"	local noop = function() end",
	'	local panel = Panel.new(Instance.new("ScreenGui"), "localhost", { connect = noop, runAll = noop, runOne = noop })',
	"	panel.setSpecs(specs)",
	"	for index, result in summary.results do panel.showResult(specs[index], result) end",
	'	panel.setStatus("done", "good")',
	"	summary.results = nil",
	"	summary.panelPassed = 0",
	"	for _, item in panel.root:GetDescendants() do",
	'		if item:IsA("TextLabel") and string.sub(item.Text, 1, 3) == "✓" then summary.panelPassed += 1 end',
	"	end",
	"	return summary",
	"end)",
	`print({string.format("%q", MARKER)} .. HttpService:JSONEncode(if ok then problem else \{ error = tostring(problem) \}))`,
}, "\n")
local bootFile = `{WORK}/plugincheck-boot.luau`
fs.writeFile(bootFile, boot)

print("Running three spec files through the plugin's modules in Studio...")
local result = studio.run(studio.find(nil), `{WORK}/plugincheck.rbxl`, bootFile, `{WORK}/plugincheck-log.txt`, 600)
serve:kill()
local printed = serve.stdout:readToEnd()

local line = string.match(result.log, MARKER .. "([^\r\n]*)")
if not line then
	print(result.log)
	error(if result.timedOut then "Studio timed out" else "the check printed no result")
end
local summary = serde.decode("json", line)
print(serde.encode("json", summary, true))
local passedTotal = 0
for _, file in summary.files or {} do
	passedTotal += file.passed
end
local good = summary.error == nil
	and summary.left == false
	and #summary.files == #SPECS
	and summary.panelPassed == passedTotal
for _, file in summary.files or {} do
	good = good and file.error == nil and file.failed == 0 and file.passed > 0
	-- serve printed the result the plugin sent it
	if not string.find(printed, file.file, 1, true) then
		print(`serve did not print {file.file}`)
		good = false
	end
end
print(if good then "\nplugin check passed" else "\nplugin check FAILED")
process.exit(if good then 0 else 1)
