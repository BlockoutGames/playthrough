--!strict
-- The Playthrough plugin: a panel that runs this project's spec files in the open place, through
-- `playthrough serve` (which reads them from disk and prints each result in its terminal).

local Connection = require("@self/Connection")
local Panel = require("@self/Panel")
local Run = require("@self/Run")

local ADDRESS_SETTING = "PlaythroughServeAddress"

-- The type definitions leave out Plugin's plugin-only methods.
local host: any = plugin

local toolbar = host:CreateToolbar("Playthrough")
local toggle = toolbar:CreateButton("Playthrough", "Run your Playthrough specs in this place", "")
toggle.ClickableWhenViewportHidden = true

local widget = host:CreateDockWidgetPluginGuiAsync(
	"Playthrough",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 360, 480, 260, 220)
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
local panel: Panel.Panel

-- Runs `chosen` one after another, showing each result as it finishes.
local function runSpecs(chosen: { Connection.Spec })
	local current = connection
	if not current then
		panel.setStatus("Connect to playthrough serve first.", "bad")
		return
	end
	if #chosen == 0 then
		return
	end
	if game:GetService("RunService"):IsRunning() then
		panel.setStatus("Stop the running test first: a run starts its own.", "bad")
		return
	end
	panel.setRunning(true)
	panel.setStatus(`Running {#chosen} spec file{if #chosen == 1 then "" else "s"}...`, "normal")
	local failures = 0
	local ok, problem = pcall(Run.all, current, chosen, {}, function(spec, result)
		panel.showResult(spec, result)
		if result.error then
			failures += 1
		else
			for _, test in result.tests do
				if test.status == "failed" then
					failures += 1
				end
			end
		end
	end)
	panel.setRunning(false)
	if not ok then
		panel.setStatus(tostring(problem), "bad")
	elseif failures > 0 then
		panel.setStatus(`{failures} failed. Details are also in the terminal running playthrough serve.`, "bad")
	else
		panel.setStatus("All passed.", "good")
	end
end

panel = Panel.new(widget, host:GetSetting(ADDRESS_SETTING) or Connection.DEFAULT_ADDRESS, {
	connect = function(address: string)
		host:SetSetting(ADDRESS_SETTING, address)
		local candidate = Connection.new(address)
		local ok, problem = pcall(function()
			local info = candidate.info()
			specs = candidate.specs()
			panel.setSpecs(specs)
			panel.setStatus(
				`Connected to playthrough {info.version}: {#specs} spec file{if #specs == 1 then "" else "s"}.`,
				"good"
			)
		end)
		if ok then
			connection = candidate
		else
			connection = nil
			panel.setStatus(`Could not reach playthrough serve at {address}: {problem}`, "bad")
		end
	end,
	runAll = function()
		runSpecs(specs)
	end,
	runOne = function(spec)
		runSpecs({ spec })
	end,
})
