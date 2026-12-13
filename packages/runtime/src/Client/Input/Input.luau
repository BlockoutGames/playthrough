--!strict
-- Client side: real input through UserInputService:CreateVirtualInput(), which Roblox processes
-- exactly like hardware input. Studio test sessions only; Roblox refuses input that would touch
-- its own interface (the top bar, chat, the escape menu) and keys bound to core actions.
-- Points are in GUI space (AbsolutePosition's); the top-bar inset is added here.

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Input = {}

local device: VirtualInput? = nil

local function virtual(): VirtualInput
	if device == nil then
		device = (UserInputService:CreateVirtualInput() :: any) :: VirtualInput?
	end
	if device == nil then
		error("VirtualInput is unavailable: Playthrough drives input only in a Studio test session", 0)
	end
	return device :: VirtualInput
end

function Input.frame(count: number?)
	for _ = 1, count or 1 do
		RunService.RenderStepped:Wait()
	end
end

-- GUI space to the window space VirtualInput expects.
function Input.toScreen(point: Vector2): Vector2
	return point + GuiService:GetGuiInset()
end

local BUTTONS: { [string]: Enum.UserInputType } = {
	left = Enum.UserInputType.MouseButton1,
	right = Enum.UserInputType.MouseButton2,
	middle = Enum.UserInputType.MouseButton3,
}

function Input.move(point: Vector2)
	virtual():SendMousePosition(Input.toScreen(point))
	Input.frame()
end

-- Presses a mouse button down, with a clear message when the point is over Roblox's interface.
local function press(
	input: VirtualInput,
	screen: Vector2,
	inputType: Enum.UserInputType,
	point: Vector2,
	repeatCount: number
)
	local ok, problem = pcall(input.SendMouseButton, input, screen, inputType, true, repeatCount)
	if ok then
		return
	end
	-- VirtualInput refuses points over Roblox's own interface (top bar, chat, menus).
	if string.find(tostring(problem), "CoreGUI", 1, true) then
		error(
			`a Roblox interface (the top bar, chat or a menu) is over this point ({point.X}, {point.Y}); `
				.. "tests cannot click it, so the element must be visible elsewhere",
			0
		)
	end
	error(problem, 0)
end

function Input.click(point: Vector2, button: string?, count: number?)
	local inputType = BUTTONS[button or "left"]
	assert(inputType, `unknown mouse button {string.format("%q", tostring(button))}: left, right or middle`)
	local screen = Input.toScreen(point)
	local input = virtual()
	input:SendMousePosition(screen)
	Input.frame()
	for index = 1, count or 1 do
		press(input, screen, inputType, point, index - 1)
		Input.frame()
		input:SendMouseButton(screen, inputType, false, index - 1)
		Input.frame()
	end
end

function Input.wheel(point: Vector2, delta: number)
	virtual():SendPointerAction(Input.toScreen(point), { Wheel = delta })
	Input.frame()
end

local ALIASES: { [string]: Enum.KeyCode } = {
	ctrl = Enum.KeyCode.LeftControl,
	control = Enum.KeyCode.LeftControl,
	shift = Enum.KeyCode.LeftShift,
	alt = Enum.KeyCode.LeftAlt,
	enter = Enum.KeyCode.Return,
	space = Enum.KeyCode.Space,
	esc = Enum.KeyCode.Escape,
}

-- "E", "Return", "Shift+E", "Ctrl+A": a KeyCode name, a single character or an alias.
function Input.keyCode(name: string): Enum.KeyCode
	local alias = ALIASES[string.lower(name)]
	if alias then
		return alias
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[if #name == 1 then string.upper(name) else name]
	end)
	if not ok or code == nil then
		error(`unknown key {string.format("%q", name)}: use a KeyCode name such as "E" or "Return"`, 0)
	end
	return code
end

function Input.key(code: Enum.KeyCode, down: boolean)
	virtual():SendKey(down, code, false)
	Input.frame()
end

-- Presses a key or a chord (modifiers held while the last key goes down and up).
function Input.press(combo: string)
	local codes = {}
	for part in string.gmatch(combo, "[^%+]+") do
		table.insert(codes, Input.keyCode(part))
	end
	assert(#codes > 0, 'press expects a key, such as "E" or "Shift+E"')
	for _, code in codes do
		Input.key(code, true)
	end
	for index = #codes, 1, -1 do
		Input.key(codes[index], false)
	end
end

-- Holds a key for `seconds`, for walking or charging an action.
function Input.hold(name: string, seconds: number)
	local code = Input.keyCode(name)
	Input.key(code, true)
	task.wait(seconds)
	Input.key(code, false)
end

-- Types into the focused TextBox as a keyboard would.
function Input.text(text: string)
	virtual():SendTextInput(text)
	Input.frame()
end

return Input
