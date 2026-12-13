--!strict
-- Client harness: runs in each player's client during a Playthrough session. It says it is
-- ready, then carries out the server's commands (find, act, assert, call a client function)
-- and replies. Actions wait until their element is attached, visible, stable, enabled and the
-- topmost thing under the click, as Playwright's do; a failure replies with a screen snapshot.

local LogService = game:GetService("LogService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local StudioTestService = game:GetService("StudioTestService")
local Input = require("./Input")
local Query = require("./Query")
local Snapshot = require("./Snapshot")
local Spec = require("./Spec")
local Values = require("./Values")

local Client = {}

-- Seconds to wait for the top bar at the start of a session; a game without one goes on after.
local SCREEN_TIMEOUT = 10
-- Seconds to wait for the server's channel; a session Playthrough started has it well before this.
local CHANNEL_TIMEOUT = 60

type Step = Query.Step
type Rect = Query.Rect

type Needs = { visible: boolean?, enabled: boolean?, hit: boolean?, stable: boolean? }

local ACTIONS: { [string]: Needs } = {
	click = { visible = true, enabled = true, stable = true, hit = true },
	hover = { visible = true, stable = true, hit = true },
	fill = { visible = true, enabled = true, stable = true, hit = true },
	type = { visible = true, enabled = true, stable = true, hit = true },
	press = { visible = true },
	focus = { visible = true },
	scrollIntoView = {},
	wheel = { visible = true, stable = true, hit = true },
}

local function center(rect: Rect): Vector2
	return (rect.min + rect.max) / 2
end

local function now(): number
	return os.clock()
end

-- Waits until the steps match exactly one element that meets `needs`; returns it and the rect
-- of it a player can see.
local function locate(steps: { Step }, needs: Needs, timeout: number, action: string): (GuiObject, Rect?)
	local deadline = now() + timeout
	local reason = "no element matches"
	local previous: Rect? = nil
	local scrolled = false
	repeat
		local found = Query.resolve(steps)
		if #found > 1 then
			local names = {}
			for index = 1, math.min(#found, 5) do
				table.insert(names, `  {index}. {Query.describe(found[index])}`)
			end
			error(
				`{#found} elements match {Query.describeSteps(steps)}; narrow it or pick one with :first(), :nth(i), :last():\n{table.concat(
					names,
					"\n"
				)}`,
				0
			)
		elseif #found == 1 then
			local element = found[1]
			if not element:IsA("GuiObject") then
				error(`{Query.describe(element)} is not a GuiObject`, 0)
			end
			local rect, why, clipper = Query.visibility(element)
			if clipper and not scrolled then
				Query.scrollIntoView(element)
				scrolled = true
				Input.frame()
				rect, why = Query.visibility(element)
			end
			if needs.visible and not rect then
				reason = `{Query.describe(element)} {why}`
			elseif needs.enabled and not Query.enabled(element) then
				reason = `{Query.describe(element)} is disabled`
			elseif needs.stable and rect and previous and (rect.min ~= previous.min or rect.max ~= previous.max) then
				reason = `{Query.describe(element)} is still moving`
			elseif needs.stable and rect and not previous then
				reason = `{Query.describe(element)} is settling`
			else
				local blocker: Instance? = nil
				if needs.hit and rect then
					local _, inTheWay = Query.receivesClick(element, center(rect))
					blocker = inTheWay
				end
				if blocker then
					reason = `{Query.describe(element)} is covered by {Query.describe(blocker)}`
				else
					return element, rect
				end
			end
			previous = rect
		else
			previous = nil
		end
		Input.frame()
	until now() >= deadline
	error(`{action} {Query.describeSteps(steps)}: waited {timeout}s; {reason}`, 0)
end

local function waitFocused(element: TextBox)
	for _ = 1, 30 do
		if element:IsFocused() then
			return
		end
		Input.frame()
	end
	error(`{Query.describe(element)} did not take focus when clicked`, 0)
end

local function selectAll(element: TextBox)
	element.SelectionStart = 1
	element.CursorPosition = #element.Text + 1
	Input.frame()
end

local actions: { [string]: (element: GuiObject, rect: Rect?, params: { [string]: any }) -> any } = {
	click = function(_, rect, params)
		Input.click(center(rect :: Rect) + (params.offset or Vector2.zero), params.button, params.count)
		return nil
	end,
	hover = function(_, rect)
		Input.move(center(rect :: Rect))
		return nil
	end,
	fill = function(element, rect, params)
		if not element:IsA("TextBox") then
			error(`fill needs a TextBox; {Query.describe(element)} is not one`, 0)
		end
		if not element:IsFocused() then
			Input.click(center(rect :: Rect))
			waitFocused(element)
		end
		if element.Text ~= "" then
			selectAll(element)
			Input.key(Enum.KeyCode.Backspace, true)
			Input.key(Enum.KeyCode.Backspace, false)
		end
		if params.text ~= "" then
			Input.text(params.text)
		end
		if params.submit then
			Input.press("Return")
		end
		return nil
	end,
	type = function(element, rect, params)
		if element:IsA("TextBox") then
			if not element:IsFocused() then
				Input.click(center(rect :: Rect))
				waitFocused(element)
			end
			-- A click puts the cursor where it landed; typing continues the text, as a player would.
			element.SelectionStart = -1
			element.CursorPosition = #element.Text + 1
		end
		Input.text(params.text)
		return nil
	end,
	press = function(element, rect, params)
		if element:IsA("TextBox") and not element:IsFocused() then
			Input.click(center(rect :: Rect))
			waitFocused(element)
		end
		Input.press(params.key)
		return nil
	end,
	focus = function(element)
		if element:IsA("TextBox") then
			element:CaptureFocus()
		else
			GuiService.SelectedObject = element
		end
		Input.frame()
		return nil
	end,
	scrollIntoView = function(element)
		Query.scrollIntoView(element)
		Input.frame()
		return nil
	end,
	wheel = function(_, rect, params)
		Input.wheel(center(rect :: Rect), params.delta)
		return nil
	end,
}

-- Locator assertions: each returns (passes, what was found), checked every frame until the
-- result matches the expectation (or its negation) or the timeout runs out.
local function single(steps: { Step }): (Instance?, string?)
	local found = Query.resolve(steps)
	if #found > 1 then
		return nil, `{#found} elements match`
	end
	return found[1], if #found == 0 then "no element matches" else nil
end

local matchers: { [string]: (steps: { Step }, args: { any }) -> (boolean, string) } = {
	toBeVisible = function(steps)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local rect, reason = Query.visibility(element)
		return rect ~= nil, if rect then "visible" else reason :: string
	end,
	toBeHidden = function(steps)
		local found = Query.resolve(steps)
		for _, element in found do
			if Query.visibility(element) then
				return false, `{Query.describe(element)} is visible`
			end
		end
		return true, if #found == 0 then "no element matches" else "hidden"
	end,
	toBeEnabled = function(steps)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local enabled = Query.enabled(element)
		return enabled, if enabled then "enabled" else "disabled"
	end,
	toBeDisabled = function(steps)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local enabled = Query.enabled(element)
		return not enabled, if enabled then "enabled" else "disabled"
	end,
	toBeFocused = function(steps)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local focused = Query.isFocused(element)
		return focused, if focused then "focused" else "not focused"
	end,
	toHaveText = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local text = Query.textOf(element)
		return Values.textMatches(text, { text = args[1], exact = true }), string.format("%q", text)
	end,
	toContainText = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local text = Query.textOf(element)
		return string.find(Values.normalize(text), Values.normalize(args[1]), 1, true) ~= nil, string.format("%q", text)
	end,
	toHaveCount = function(steps, args)
		local count = #Query.resolve(steps)
		return count == args[1], `{count}`
	end,
	toHaveAttribute = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local value = element:GetAttribute(args[1])
		return Values.diff(value, args[2]) == nil, Values.format(value)
	end,
	toHaveProperty = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local ok, value = pcall(function()
			return (element :: any)[args[1]]
		end)
		if not ok then
			return false, `no property {args[1]}`
		end
		return Values.diff(value, args[2]) == nil, Values.format(value)
	end,
}

local queries: { [string]: (steps: { Step }, params: { [string]: any }) -> any } = {
	count = function(steps)
		return #Query.resolve(steps)
	end,
	isVisible = function(steps)
		local element = single(steps)
		return element ~= nil and Query.visibility(element) ~= nil
	end,
	isEnabled = function(steps)
		local element = single(steps)
		return element ~= nil and Query.enabled(element)
	end,
	textContent = function(steps)
		local element, why = single(steps)
		if not element then
			error(`textContent {Query.describeSteps(steps)}: {why}`, 0)
		end
		return Query.textOf(element)
	end,
	allTexts = function(steps)
		local texts = {}
		for _, element in Query.resolve(steps) do
			table.insert(texts, Query.textOf(element))
		end
		return texts
	end,
	getAttribute = function(steps, params)
		local element, why = single(steps)
		if not element then
			error(`getAttribute {Query.describeSteps(steps)}: {why}`, 0)
		end
		return element:GetAttribute(params.name)
	end,
	getProperty = function(steps, params)
		local element, why = single(steps)
		if not element then
			error(`getProperty {Query.describeSteps(steps)}: {why}`, 0)
		end
		return (element :: any)[params.name]
	end,
	boundingBox = function(steps)
		local element = single(steps)
		if not element then
			return nil
		end
		local rect = Query.visibility(element)
		return if rect
			then { x = rect.min.X, y = rect.min.Y, width = rect.max.X - rect.min.X, height = rect.max.Y - rect.min.Y }
			else nil
	end,
}

local function findSpec(root: Instance, path: { string }): ModuleScript
	local node: Instance = root
	for _, name in path do
		node = node:WaitForChild(name, 10) :: Instance
		assert(node, `spec module {table.concat(path, "/")} is missing on the client`)
	end
	return node :: ModuleScript
end

local function commands(root: Instance): { [string]: (args: any) -> any }
	return {
		action = function(args)
			local needs = ACTIONS[args.action]
			assert(needs, `unknown action {args.action}`)
			local element, rect = locate(args.steps, needs, args.timeout, args.action)
			return actions[args.action](element, rect, args.params or {})
		end,
		waitFor = function(args)
			local state = args.state or "visible"
			local deadline = now() + args.timeout
			repeat
				local found = Query.resolve(args.steps)
				local element: Instance? = found[1]
				local visible = element ~= nil and Query.visibility(element) ~= nil
				if
					(state == "attached" and element ~= nil)
					or (state == "detached" and element == nil)
					or (state == "visible" and visible)
					or (state == "hidden" and not visible)
				then
					return nil
				end
				Input.frame()
			until now() >= deadline
			error(`waitFor {Query.describeSteps(args.steps)} to be {state}: waited {args.timeout}s`, 0)
		end,
		assert = function(args)
			local matcher = matchers[args.matcher]
			assert(matcher, `unknown matcher {args.matcher}`)
			local deadline = now() + args.timeout
			local found = ""
			repeat
				local passes
				passes, found = matcher(args.steps, args.args)
				if passes ~= args.negate then
					return { pass = true }
				end
				Input.frame()
			until now() >= deadline
			local expected = if #args.args > 0 then ` {Values.format(args.args[1])}` else ""
			if args.matcher == "toHaveAttribute" or args.matcher == "toHaveProperty" then
				expected = ` {args.args[1]} = {Values.format(args.args[2])}`
			end
			return {
				pass = false,
				message = `expect({Query.describeSteps(args.steps)}){if args.negate then ".never" else ""}.{args.matcher}({expected}): got {found} after {args.timeout}s`,
			}
		end,
		query = function(args)
			local query = queries[args.query]
			assert(query, `unknown query {args.query}`)
			return query(args.steps, args.params or {})
		end,
		press = function(args)
			Input.press(args.key)
			return nil
		end,
		hold = function(args)
			Input.hold(args.key, args.seconds)
			return nil
		end,
		keyDown = function(args)
			Input.key(Input.keyCode(args.key), true)
			return nil
		end,
		keyUp = function(args)
			Input.key(Input.keyCode(args.key), false)
			return nil
		end,
		type = function(args)
			Input.text(args.text)
			return nil
		end,
		mouseMove = function(args)
			Input.move(args.point)
			return nil
		end,
		mouseClick = function(args)
			Input.click(args.point, args.button, args.count)
			return nil
		end,
		wheel = function(args)
			Input.wheel(args.point, args.delta)
			return nil
		end,
		snapshot = function()
			return Snapshot.capture()
		end,
		call = function(args)
			-- Loading the spec registers its client functions.
			local _ = require(findSpec(root, args.spec)) :: any
			local fn = Spec.findClientFunction(args.name)
			assert(fn, `no client function {string.format("%q", args.name)} in {table.concat(args.spec, "/")}`)
			return table.pack(fn(table.unpack(args.params, 1, args.params.n)))
		end,
		leave = function()
			assert(StudioTestService:CanLeaveTest(), "this client cannot leave the test right now")
			task.defer(function()
				StudioTestService:LeaveTest()
			end)
			return nil
		end,
	}
end

-- Starts the harness in a client. `folder` is ReplicatedStorage.Playthrough.
-- Roblox's chat window and bar are Roblox's interface, drawn over the game's and shown or faded
-- by focus and timing; input cannot pass through them. Hidden unless the spec sets showChat.
local function followChatOption(folder: Instance)
	local function apply()
		local show = folder:GetAttribute("ShowChat") == true
		local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if window then
			window.Enabled = show
		end
		if bar then
			bar.Enabled = show
		end
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, show)
	end
	apply()
	folder:GetAttributeChangedSignal("ShowChat"):Connect(apply)
end

-- Waits until Roblox's top bar has taken its space. Until then every ScreenGui sits higher than
-- the positions the engine reports (by the inset), so the first click of a session would miss.
local function waitForScreen()
	local deadline = os.clock() + SCREEN_TIMEOUT
	while GuiService.TopbarInset.Height == 0 and os.clock() < deadline do
		RunService.RenderStepped:Wait()
	end
	-- A few frames for layouts that follow the inset change.
	for _ = 1, 5 do
		RunService.RenderStepped:Wait()
	end
end

function Client.start(folder: Instance)
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	-- The server makes the channel only in a session Playthrough started; in a test place opened
	-- by hand there is none, and the harness stays out of the game's way.
	local channel = folder:WaitForChild("Channel", CHANNEL_TIMEOUT) :: RemoteEvent?
	if channel == nil then
		return
	end
	followChatOption(folder)
	local handlers = commands(folder:WaitForChild("Root"))

	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning then
			channel:FireServer({
				kind = "log",
				level = if kind == Enum.MessageType.MessageError then "error" else "warning",
				message = string.sub(message, 1, 2000),
			})
		end
	end)

	channel.OnClientEvent:Connect(function(message)
		if type(message) ~= "table" or message.kind ~= "command" then
			return
		end
		task.spawn(function()
			local handler = handlers[message.name]
			local ok, value = pcall(function()
				assert(handler, `unknown command {message.name}`)
				return handler(message.args)
			end)
			local reply: { [string]: any } = { kind = "reply", id = message.id, ok = ok }
			if ok then
				reply.value = value
			else
				reply.error = if type(value) == "string" then value else tostring(value)
				local captured, screen = pcall(Snapshot.capture)
				reply.snapshot = if captured then screen else nil
			end
			channel:FireServer(reply)
		end)
	end)

	waitForScreen()
	channel:FireServer({ kind = "ready" })
end

return Client
