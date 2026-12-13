--!strict
-- The Playthrough plugin: a test explorer that runs this project's spec files in the open place
-- through `playthrough serve` (which reads them from disk, prints each result in its terminal and
-- writes the HTML report). It lists each spec's tests, runs a file or a single test, reruns the
-- failures, reruns on save (Watch), opens failures at their line, and shows the last coverage.

local RunService = game:GetService("RunService")
local Connection = require("@self/Connection")
local Locations = require("@self/Locations")
local Panel = require("@self/Panel")
local Run = require("@self/Run")

local ADDRESS_SETTING = "PlaythroughServeAddress"
local TRACE_SETTING = "PlaythroughTrace"

-- The type definitions leave out Plugin's plugin-only methods.
local host: any = plugin

local toolbar = host:CreateToolbar("Playthrough")
local toggle = toolbar:CreateButton("Playthrough", "Run your Playthrough specs in this place", "")
toggle.ClickableWhenViewportHidden = true

local widget = host:CreateDockWidgetPluginGuiAsync(
	"Playthrough",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 380, 560, 280, 240)
)
widget.Title = "Playthrough"
toggle:SetActive(widget.Enabled)
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	toggle:SetActive(widget.Enabled)
end)

local connection: Connection.Connection? = nil
local specs: { Connection.Spec } = {}
local results: { [string]: any } = {} -- the last result of each spec file
local watching = false
local tracing = host:GetSetting(TRACE_SETTING) == true
local busy = false
local panel: Panel.Panel

local function failures(result: any): number
	if result.error then
		return 1
	end
	local count = 0
	for _, test in result.tests do
		if test.status == "failed" then
			count += 1
		end
	end
	return count
end

-- Lists every spec's tests in the panel (loading the specs in the edit place, no session).
local function refreshList()
	local current = connection
	if not current then
		return
	end
	local ok, listings = pcall(function()
		return Run.list(current.harness(), specs)
	end)
	panel.setSpecs(specs, if ok then listings else nil)
	for _, spec in specs do
		local last = results[spec.file]
		if last then
			panel.showResult(spec, last)
		end
	end
	if not ok then
		panel.setStatus(`Could not list the tests: {listings}`, "bad")
	end
end

-- Runs `chosen` one after another; `names` (by file) runs only those tests of a file.
local function runSpecs(chosen: { Connection.Spec }, names: { [string]: { string } }?)
	local current = connection
	if not current then
		panel.setStatus("Connect to playthrough serve first.", "bad")
		return
	end
	if #chosen == 0 or busy then
		return
	end
	if RunService:IsRunning() then
		panel.setStatus("Stop the running test first: a run starts its own.", "bad")
		return
	end
	busy = true
	panel.setRunning(true)
	for _, spec in chosen do
		panel.markRunning(spec.file, if names then names[spec.file] else nil)
	end
	panel.setStatus(`Running {#chosen} spec file{if #chosen == 1 then "" else "s"}...`, "normal")
	local failed = 0
	local ok, problem = pcall(Run.all, current, chosen, { trace = tracing }, function(spec, result)
		results[spec.file] = result
		panel.showResult(spec, result)
		failed += failures(result)
	end, names)
	busy = false
	panel.setRunning(false)
	if not ok then
		panel.setStatus(tostring(problem), "bad")
	elseif failed > 0 then
		panel.setStatus(
			`{failed} failed. The report and the terminal running playthrough serve have the details.`,
			"bad"
		)
	else
		panel.setStatus("All passed.", "good")
	end
end

-- The failed tests of the last run, by file, and the files that did not run at all.
local function failedRun(): ({ Connection.Spec }, { [string]: { string } })
	local chosen, names = {}, {}
	for _, spec in specs do
		local last = results[spec.file]
		if last and last.error then
			table.insert(chosen, spec)
		elseif last then
			local failedNames = {}
			for _, test in last.tests do
				if test.status == "failed" then
					table.insert(failedNames, test.name)
				end
			end
			if #failedNames > 0 then
				table.insert(chosen, spec)
				names[spec.file] = failedNames
			end
		end
	end
	return chosen, names
end

-- The instance a path of names leads to in the edit place, or nil.
local function resolve(path: { string }): Instance?
	local node: Instance? = nil
	for index, name in path do
		if index == 1 then
			local ok, service = pcall(game.GetService, game, name)
			node = if ok then service else game:FindFirstChild(name)
		elseif node then
			node = node:FindFirstChild(name)
		end
		if not node then
			return nil
		end
	end
	return node
end

local function openInStudio(path: { string }, line: number?): boolean
	local target = resolve(path)
	if target and target:IsA("LuaSourceContainer") then
		host:OpenScript(target, line or 1)
		return true
	end
	return false
end

-- Watch mode: wait for serve to see a save, then rerun the specs it touches (a spec file itself,
-- or all of them for a change to the game's code, which Rojo syncs into the place first).
local function watchLoop()
	local version = 0
	local current = connection
	if current then
		-- A version past any serve has gives back its current one at once.
		local ok, now = pcall(current.changes, 1e9)
		version = if ok then now.version else 0
	end
	while watching do
		current = connection
		if not current then
			break
		end
		local ok, changes = pcall(current.changes, version)
		if not watching then
			break
		end
		if not ok then
			panel.setStatus(`Watch stopped: {changes}`, "bad")
			watching = false
			panel.setToggles(watching, tracing)
			break
		end
		local before = version
		version = changes.version
		if changes.version < before or #changes.files == 0 then
			continue
		end
		local touched: { Connection.Spec } = {}
		local codeChanged = false
		for _, file in changes.files do
			local isSpec = false
			for _, spec in specs do
				if spec.file == file then
					table.insert(touched, spec)
					isSpec = true
				end
			end
			if not isSpec and string.match(file, "%.luau?$") then
				codeChanged = true
			end
			if string.match(file, "%.e2e%.luau$") and not isSpec then
				-- A spec added or removed: list them again.
				local okSpecs, found = pcall(current.specs)
				if okSpecs then
					specs = found
				end
			end
		end
		refreshList()
		local chosen = if codeChanged then specs else touched
		if #chosen > 0 and not busy then
			task.wait(1) -- give Rojo a moment to sync the change into the place
			runSpecs(chosen)
		end
	end
end

panel = Panel.new(widget, host:GetSetting(ADDRESS_SETTING) or Connection.DEFAULT_ADDRESS, {
	connect = function(address: string)
		host:SetSetting(ADDRESS_SETTING, address)
		local candidate = Connection.new(address)
		local ok, problem = pcall(function()
			local info = candidate.info()
			specs = candidate.specs()
			connection = candidate
			refreshList()
			panel.setStatus(
				`Connected to playthrough {info.version}: {#specs} spec file{if #specs == 1 then "" else "s"}.`,
				"good"
			)
		end)
		if not ok then
			connection = nil
			panel.setStatus(`Could not reach playthrough serve at {address}: {problem}`, "bad")
		end
	end,
	runAll = function()
		runSpecs(specs)
	end,
	runFailed = function()
		local chosen, names = failedRun()
		if #chosen == 0 then
			panel.setStatus("Nothing failed in the last run.", "muted")
			return
		end
		runSpecs(chosen, names)
	end,
	runSpec = function(spec)
		runSpecs({ spec })
	end,
	runTest = function(spec, name)
		runSpecs({ spec }, { [spec.file] = { name } })
	end,
	toggleWatch = function()
		if not connection then
			panel.setStatus("Connect to playthrough serve first.", "bad")
			return
		end
		watching = not watching
		panel.setToggles(watching, tracing)
		if watching then
			panel.setStatus("Watching: saving a spec or the game's code runs the specs again.", "normal")
			task.spawn(watchLoop)
		else
			panel.setStatus("Stopped watching.", "muted")
		end
	end,
	toggleTrace = function()
		tracing = not tracing
		host:SetSetting(TRACE_SETTING, tracing)
		panel.setToggles(watching, tracing)
		panel.setStatus(
			if tracing
				then "Trace on: each failed test keeps its commands and screens, in the report."
				else "Trace off.",
			"muted"
		)
	end,
	showReport = function()
		local current = connection
		if not current then
			panel.setStatus("Connect to playthrough serve first.", "bad")
			return
		end
		local ok, problem = pcall(current.showReport)
		if not ok then
			panel.setStatus(tostring(problem), "bad")
		end
	end,
	refreshCoverage = function()
		local current = connection
		if not current then
			return
		end
		local ok, coverage = pcall(current.coverage)
		if ok then
			panel.setCoverage(coverage)
		else
			panel.setStatus(`Could not read the coverage: {coverage}`, "bad")
		end
	end,
	openSpec = function(file: string, line: number?)
		local current = connection
		if not current then
			return
		end
		local ok, problem = pcall(current.open, file, line)
		if not ok then
			panel.setStatus(tostring(problem), "bad")
		end
	end,
	openScript = function(location: Locations.Location)
		for _, path in Locations.candidates(location.path) do
			if openInStudio(path, location.line) then
				return
			end
		end
		panel.setStatus(`{location.text} is not in the edit place (it may be made while the game runs).`, "muted")
	end,
	openCoverage = function(entry: Connection.CoverageFile)
		local first = entry.missed[1]
		if entry.instance and openInStudio(entry.instance, first) then
			return
		end
		local current = connection
		if current then
			pcall(current.open, entry.file, first)
		end
	end,
})
panel.setToggles(watching, tracing)
