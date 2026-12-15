--!strict
-- The Playthrough plugin in Studio's edit place, in a world with the `plugin` global: its toolbar
-- button and window, and the test explorer talking to a stand-in for `playthrough serve`.
local serde = require("@lune/serde")
local Playthrough = require("../../packages/runtime/src")
local test, expect = Playthrough.test, Playthrough.expect

local SRC = "packages/plugin/src"

local SPEC = [[
return {
	kind = "PlaythroughSpec",
	options = { clients = 1 },
	network = { IncomingReplicationLag = 0.25 },
	collect = function()
		return { tests = { { name = "buys a sword", line = 4 }, { name = "sells it", line = 9 } } }
	end,
}
]]

local function node(className: string, name: string, children: { any }?, source: string?): any
	return { className = className, name = name, children = children or {}, source = source }
end

-- A stand-in for `playthrough serve`: what each request gets back, and the requests it got.
local function serve(world: any): any
	local self = {
		calls = {},
		fail = nil :: string?,
		version = 1,
		specs = { { file = "tests/Shop.spec.luau", path = { "Shop.spec" } } },
		harness = {
			folder = node(
				"Folder",
				"Playthrough",
				{ node("Folder", "Root", { node("ModuleScript", "Shop.spec", nil, SPEC) }) }
			),
			server = node("Script", "PlaythroughServer"),
			client = node("LocalScript", "PlaythroughClient"),
		},
		coverage = {
			percent = 50,
			files = {
				{
					file = "src/Shop.luau",
					percent = 50,
					covered = 1,
					total = 2,
					missed = { 7 },
					instance = { "ServerScriptService", "Shop" },
				},
			},
		},
	}
	local answers = {
		["GET /api/info"] = function()
			return { version = "1.2.3", project = "Shop" }
		end,
		["GET /api/specs"] = function()
			return self.specs
		end,
		["GET /api/harness"] = function()
			return self.harness
		end,
		["GET /api/coverage"] = function()
			return self.coverage
		end,
		["GET /api/changes"] = function(query: string)
			local since = tonumber(string.match(query, "since=([%d%.e+]+)"))
			local version = self.version
			if since and since >= version then
				-- serve holds the request a while before it answers "none".
				world.game:GetService("RunService").Heartbeat:Wait()
				return { version = version, files = {} }
			end
			return { version = self.version, files = { "tests/Shop.spec.luau" } }
		end,
		["POST /api/finish"] = function()
			return { report = "report.html" }
		end,
		["POST /api/save-spec"] = function()
			return { file = "e2e/Recorded.e2e.luau" }
		end,
	}
	world:stub("HttpService", "RequestAsync", function(_: any, request: any): any
		local path, query = string.match(request.Url, "^http://[^/]+(/[^?]*)%??(.*)$")
		local body = if request.Body then serde.decode("json", request.Body) else nil
		table.insert(self.calls, { method = request.Method, path = path, body = body })
		if self.fail then
			return {
				Success = false,
				StatusCode = 500,
				StatusMessage = "Internal",
				Body = serde.encode("json", { error = self.fail }),
			}
		end
		local answer = answers[`{request.Method} {path}`]
		local value = if answer then answer(query) else {}
		return { Success = true, StatusCode = 200, StatusMessage = "OK", Body = serde.encode("json", value) }
	end)
	return self
end

-- Whether any text under `root` contains `part`.
local function shows(root: any, part: string): boolean
	for _, descendant in root:GetDescendants() do
		if
			(descendant:IsA("TextButton") or descendant:IsA("TextLabel"))
			and string.find(descendant.Text, part, 1, true)
		then
			return true
		end
	end
	return false
end

-- The first TextButton or TextLabel under `root` showing `text`; a label inside a button stands
-- for the button.
local function find(root: any, text: string): any
	for _, descendant in root:GetDescendants() do
		if (descendant:IsA("TextButton") or descendant:IsA("TextLabel")) and descendant.Text == text then
			return if descendant.Parent:IsA("GuiButton") then descendant.Parent else descendant
		end
	end
	return nil
end

-- The plugin loaded in an edit place, its window open: the world, the window, the serve stand-in,
-- and helpers to click a button by its text and read the status line.
local function studio(): (any, any, any, (string) -> (), () -> string)
	local world = Playthrough.world({ plugin = true })
	world:set("GuiBase2d", "AbsoluteSize", Vector2.new(380, 120))
	world:set("NetworkSettings", "IncomingReplicationLag", 0)
	world:stub("RunService", "IsRunning", function()
		return false
	end)
	world.Instance.new("StarterPlayerScripts").Parent = world.game:GetService("StarterPlayer")
	local server = serve(world)
	world:require(`{SRC}/init.server.luau`)
	local toolbar = world.plugin:FindFirstChild("Playthrough")
	world:fire(toolbar:FindFirstChild("Playthrough"), "Click")
	local widget = world.plugin:FindFirstChild("Playthrough") :: any
	if not widget:IsA("DockWidgetPluginGui") then
		widget = world.plugin:FindFirstChildOfClass("DockWidgetPluginGui")
	end
	local function click(text: string)
		local button = nil
		for _, descendant in widget:GetDescendants() do
			if descendant:IsA("TextButton") and descendant.Text == text then
				button = descendant
				break
			end
		end
		button = button or find(widget, text)
		assert(button and button:IsA("GuiButton"), `no button {text}`)
		world:fire(button, "Activated")
		world:advance(5)
	end
	local function status(): string
		for _, child in widget.Playthrough.Top:GetChildren() do
			if child:IsA("TextLabel") then
				return child.Text
			end
		end
		return ""
	end
	return world, widget, server, click, status
end

return Playthrough.spec(function()
	test("the toolbar button opens and closes the window, and unloading takes the panel out", function()
		local world = Playthrough.world({ plugin = true })
		world:set("GuiBase2d", "AbsoluteSize", Vector2.new(380, 120))
		world:require(`{SRC}/init.server.luau`)
		local toolbar = world.plugin:FindFirstChildOfClass("PluginToolbar")
		local button = toolbar:FindFirstChildOfClass("PluginToolbarButton")
		local widget = world.plugin:FindFirstChildOfClass("DockWidgetPluginGui")
		expect(toolbar.Name).toBe("Playthrough")
		expect(button.ClickableWhenViewportHidden).toBe(true)
		expect(widget.Title).toBe("Playthrough")
		expect(widget.Enabled).toBe(false)
		world:fire(button, "Click")
		expect(widget.Enabled).toBe(true)
		expect(find(widget, "Start `playthrough serve` in your project, then Connect.")).never.toBeNil()
		world:fire(world.plugin, "Unloading")
		expect(#widget:GetChildren()).toBe(0)
	end)

	test("connecting lists each spec's tests, and remembers the address", function()
		local world, widget, _, click, status = studio()
		click("Connect")
		expect(status()).toBe("Connected to playthrough 1.2.3: 1 spec file.")
		expect(world.plugin:GetSetting("PlaythroughServeAddress")).toBe("localhost:34873")
		expect(find(widget, "tests/Shop.spec.luau")).never.toBeNil()
		expect(find(widget, "buys a sword")).never.toBeNil()
		expect(find(widget, "sells it")).never.toBeNil()
	end)

	test("a serve that does not answer says why, and the run buttons ask to connect first", function()
		local _, _, server, click, status = studio()
		click("Run all")
		expect(status()).toBe("Connect to playthrough serve first.")
		server.fail = "no project here"
		click("Connect")
		expect(status()).toBe(
			"Could not reach playthrough serve at localhost:34873: playthrough serve: no project here"
		)
		click("Watch")
		expect(status()).toBe("Connect to playthrough serve first.")
		click("Report")
		expect(status()).toBe("Connect to playthrough serve first.")
	end)

	test("Run all runs each spec in a test session and shows its results; Rerun failed runs the failures", function()
		local world, widget, server, click, status = studio()
		local sessions = {}
		world:stub("StudioTestService", "ExecuteMultiplayerTestAsync", function(_: any, clients: number, args: any): any
			table.insert(sessions, { clients = clients, args = args })
			return {
				file = args.file,
				seconds = 2,
				tests = {
					{ name = "buys a sword", status = "passed", seconds = 0.5 },
					{
						name = "sells it",
						status = "failed",
						seconds = 1,
						line = 9,
						error = "ServerScriptService.Shop:12: no buyer",
					},
				},
			}
		end)
		local opened = world:stub(world.plugin, "OpenScript", function() end)
		local shop = world.Instance.new("Script")
		shop.Name = "Shop"
		shop.Parent = world.game:GetService("ServerScriptService")
		click("Connect")
		click("Run all")
		expect(status()).toBe("1 failed. The report and the terminal running playthrough serve have the details.")
		expect(#sessions).toBe(1)
		expect(sessions[1].clients).toBe(1)
		expect(sessions[1].args.file).toBe("tests/Shop.spec.luau")
		expect(sessions[1].args.spec).toEqual({ "Shop.spec" })
		expect(find(widget, "ServerScriptService.Shop:12: no buyer")).never.toBeNil()
		local posted = {}
		for _, call in server.calls do
			if call.method == "POST" then
				table.insert(posted, call.path)
			end
		end
		expect(posted).toEqual({ "/api/results", "/api/finish" })
		-- The harness is out of the place again.
		expect(world.game:GetService("ReplicatedStorage"):FindFirstChild("Playthrough")).toBeNil()

		click("Open ServerScriptService.Shop:12 in Studio")
		expect(opened).toHaveBeenCalledWith(world.plugin, shop, 12)
		click("Open tests/Shop.spec.luau:9")
		expect(server.calls[#server.calls].path).toBe("/api/open")
		expect(server.calls[#server.calls].body).toEqual({ file = "tests/Shop.spec.luau", line = 9 })

		click("Rerun failed")
		expect(sessions[2].args.names).toEqual({ "sells it" })
	end)

	test("a spec that cannot run, or a test session that cannot start, shows why", function()
		local world, widget, server, click, status = studio()
		server.specs = {
			{ file = "tests/Shop.spec.luau", path = { "Shop.spec" } },
			{ file = "tests/Gone.spec.luau", path = { "Gone.spec" } },
		}
		world:stub("StudioTestService", "ExecuteMultiplayerTestAsync", function(): any
			error("Studio is busy", 0)
		end)
		click("Connect")
		expect(shows(widget, "the spec module is missing from the harness")).toBe(true)
		click("Run all")
		expect(status()).toBe("2 failed. The report and the terminal running playthrough serve have the details.")
		expect(shows(widget, "Studio could not start the test: Studio is busy")).toBe(true)
	end)

	test("Trace, Report, Coverage and the Recorder tab do what they say", function()
		local world, widget, server, click, status = studio()
		local opened = world:stub(world.plugin, "OpenScript", function() end)
		click("Connect")
		click("Trace")
		expect(status()).toBe("Trace on: each failed test keeps its commands and screens, in the report.")
		expect(world.plugin:GetSetting("PlaythroughTrace")).toBe(true)
		click("Trace")
		expect(status()).toBe("Trace off.")
		click("Report")
		expect(server.calls[#server.calls].path).toBe("/api/show-report")

		click("Coverage")
		expect(find(widget, "50.0%")).never.toBeNil()
		click("src/Shop.luau  (1/2)")
		expect(server.calls[#server.calls].path).toBe("/api/open")
		local shop = world.Instance.new("Script")
		shop.Name = "Shop"
		shop.Parent = world.game:GetService("ServerScriptService")
		click("src/Shop.luau  (1/2)")
		expect(opened).toHaveBeenCalledWith(world.plugin, shop, 7)

		click("Recorder")
		click("Save as script")
		expect(status()).toBe("Nothing recorded yet: press Play, then Record in the Recorder window.")
		world.plugin:SetSetting("PlaythroughRecording", "-- a recording")
		world:stub("ChangeHistoryService", "TryBeginRecording", function()
			return "save"
		end)
		local committed = world:stub("ChangeHistoryService", "FinishRecording", function() end)
		click("Save as script")
		click("Save as script")
		local saved = world.game:GetService("ServerStorage").PlaythroughRecordings
		expect(saved:FindFirstChild("Recorded.e2e").Source).toBe("-- a recording")
		expect(saved:FindFirstChild("Recorded2.e2e")).never.toBeNil()
		expect(committed).toHaveBeenCalledTimes(2)
		click("Save as spec")
		expect(status()).toBe("Saved e2e/Recorded.e2e.luau. It runs with the other end-to-end specs.")
	end)

	test("Watch runs the specs a save touches, until it is turned off", function()
		local world, _, server, click, status = studio()
		local runs = 0
		world:stub(
			"StudioTestService",
			"ExecuteMultiplayerTestAsync",
			function(_: any, _clients: number, args: any): any
				runs += 1
				return {
					file = args.file,
					seconds = 1,
					tests = { { name = "buys a sword", status = "passed", seconds = 1 } },
				}
			end
		)
		click("Connect")
		click("Watch")
		expect(status()).toBe("Watching: saving a spec or the game's code runs the specs again.")
		server.version = 2
		world:advance(5)
		expect(runs).toBe(1)
		expect(status()).toBe("All passed.")
		click("Watching")
		expect(status()).toBe("Stopped watching.")
		server.version = 3
		world:advance(5)
		expect(runs).toBe(1)
	end)
end)
