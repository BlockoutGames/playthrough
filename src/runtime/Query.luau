--!strict
-- Client side: turns a locator's steps into the GuiObjects they match in the player's PlayerGui,
-- and answers the questions an action waits on: is it visible, on screen, enabled, and the
-- topmost thing under the point a click would land on. Positions are in GUI space (the space of
-- AbsolutePosition, below Roblox's top bar); Input adds the inset when it sends a click.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local Values = require("./Values")

local Query = {}

-- The attribute getByTestId reads. A game tags an element with SetAttribute("TestId", "shop.buy").
Query.testIdAttribute = "TestId"

export type Step = {
	kind: "css" | "text" | "testId" | "role" | "name" | "nth" | "filter",
	selector: string?,
	text: string?,
	exact: boolean?,
	pattern: boolean?,
	id: string?,
	role: string?,
	name: string?,
	index: number?,
	hasText: string?,
	hasNotText: string?,
	visible: boolean?,
}

export type Rect = { min: Vector2, max: Vector2 }

-- getByRole names and the classes they match (IsA).
local ROLES: { [string]: { string } } = {
	button = { "GuiButton" },
	textbox = { "TextBox" },
	text = { "TextLabel" },
	image = { "ImageLabel", "ImageButton" },
	list = { "ScrollingFrame" },
	frame = { "Frame", "CanvasGroup" },
	video = { "VideoFrame" },
	viewport = { "ViewportFrame" },
}
Query.roles = ROLES

local function playerGui(): PlayerGui
	local player = Players.LocalPlayer
	return player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui") :: PlayerGui
end

local function isText(instance: Instance): boolean
	return instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")
end

-- An element's own text as a player reads it: ContentText strips rich-text tags.
local function ownText(instance: Instance): string
	if instance:IsA("TextBox") then
		return instance.Text
	elseif instance:IsA("TextLabel") or instance:IsA("TextButton") then
		return instance.ContentText
	end
	return ""
end

-- The text of an element and everything inside it, in tree order (Playwright's textContent).
function Query.textOf(instance: Instance): string
	local parts = {}
	local own = ownText(instance)
	if own ~= "" then
		table.insert(parts, own)
	end
	for _, descendant in instance:GetDescendants() do
		if isText(descendant) and (descendant :: GuiObject).Visible then
			local text = ownText(descendant)
			if text ~= "" then
				table.insert(parts, text)
			end
		end
	end
	return Values.normalize(table.concat(parts, " "))
end

local function isAny(instance: Instance, classes: { string }): boolean
	for _, class in classes do
		if instance:IsA(class) then
			return true
		end
	end
	return false
end

local function each(scopes: { Instance }, visit: (Instance) -> ())
	for _, scope in scopes do
		for _, descendant in scope:GetDescendants() do
			visit(descendant)
		end
	end
end

local function apply(scopes: { Instance }, step: Step): { Instance }
	local found: { Instance } = {}
	local seen: { [Instance]: boolean } = {}
	local function add(instance: Instance)
		if not seen[instance] then
			seen[instance] = true
			table.insert(found, instance)
		end
	end
	local kind = step.kind
	if kind == "css" then
		for _, scope in scopes do
			local ok, matches = pcall(scope.QueryDescendants, scope, step.selector :: string)
			if not ok then
				error(`invalid selector {string.format("%q", step.selector :: string)}: {matches}`, 0)
			end
			for _, match in matches do
				add(match)
			end
		end
	elseif kind == "text" then
		local query = { text = step.text :: string, exact = step.exact, pattern = step.pattern }
		each(scopes, function(instance)
			if isText(instance) and Values.textMatches(ownText(instance), query) then
				add(instance)
			end
		end)
	elseif kind == "testId" then
		each(scopes, function(instance)
			if instance:GetAttribute(Query.testIdAttribute) == step.id then
				add(instance)
			end
		end)
	elseif kind == "role" then
		local classes = ROLES[step.role :: string]
		if not classes then
			error(`unknown role {string.format("%q", step.role :: string)}`, 0)
		end
		local query = if step.name then { text = step.name, exact = step.exact, pattern = step.pattern } else nil
		each(scopes, function(instance)
			if isAny(instance, classes) and (query == nil or Values.textMatches(Query.textOf(instance), query)) then
				add(instance)
			end
		end)
	elseif kind == "name" then
		each(scopes, function(instance)
			if instance.Name == step.name then
				add(instance)
			end
		end)
	elseif kind == "nth" then
		local index = step.index :: number
		local pick = if index < 0 then scopes[#scopes + 1 + index] else scopes[index + 1]
		if pick then
			add(pick)
		end
	elseif kind == "filter" then
		for _, instance in scopes do
			local keep = true
			if step.hasText then
				keep = Values.textMatches(Query.textOf(instance), { text = step.hasText })
			end
			if keep and step.hasNotText then
				keep = not Values.textMatches(Query.textOf(instance), { text = step.hasNotText })
			end
			if keep and step.visible ~= nil then
				keep = (Query.visibility(instance) ~= nil) == step.visible
			end
			if keep then
				add(instance)
			end
		end
	end
	return found
end

-- Every instance the steps match, in tree order, searched from the player's PlayerGui.
function Query.resolve(steps: { Step }): { Instance }
	local current: { Instance } = { playerGui() }
	for _, step in steps do
		current = apply(current, step)
	end
	return current
end

local function intersect(a: Rect, b: Rect): Rect
	return { min = a.min:Max(b.min), max = a.max:Min(b.max) }
end

local function empty(rect: Rect): boolean
	return rect.max.X - rect.min.X <= 0 or rect.max.Y - rect.min.Y <= 0
end

local function rectOf(gui: GuiBase2d): Rect
	return { min = gui.AbsolutePosition, max = gui.AbsolutePosition + gui.AbsoluteSize }
end

-- A readable path for messages: PlayerGui.Shop.Window.Buy becomes Shop > Window > Buy.
function Query.describe(instance: Instance): string
	local names = {}
	local node: Instance? = instance
	local gui = playerGui()
	while node and node ~= gui and node ~= game do
		table.insert(names, 1, node.Name)
		node = node.Parent
	end
	local label = `{instance.ClassName} {table.concat(names, " > ")}`
	local text = ownText(instance)
	if text ~= "" then
		label ..= ` "{string.sub(Values.normalize(text), 1, 40)}"`
	end
	return label
end

-- The part of `instance` a player can see, or nil and why not. The third value is the
-- ScrollingFrame that clips it out of view, so the caller can scroll it in.
function Query.visibility(instance: Instance): (Rect?, string?, ScrollingFrame?)
	if not instance:IsA("GuiObject") then
		return nil, `{instance.ClassName} is not a GuiObject`, nil
	end
	local gui = playerGui()
	if not instance:IsDescendantOf(gui) then
		return nil, "is no longer in PlayerGui", nil
	end
	if instance.AbsoluteSize.X <= 0 or instance.AbsoluteSize.Y <= 0 then
		return nil, "has no size", nil
	end
	local rect = rectOf(instance)
	local clipper: ScrollingFrame? = nil
	local node: Instance? = instance
	while node and node ~= gui do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return nil,
					if node == instance
						then "has Visible = false"
						else `is inside {node.Name}, which has Visible = false`,
					nil
			end
			if node:IsA("CanvasGroup") and node.GroupTransparency >= 0.99 then
				return nil, `is inside {node.Name}, a fully transparent CanvasGroup`, nil
			end
			if node ~= instance and (node.ClipsDescendants or node:IsA("ScrollingFrame")) then
				local clipped = intersect(rect, rectOf(node))
				if empty(clipped) then
					return nil,
						`is clipped out of view by {node.Name}`,
						if node:IsA("ScrollingFrame") then node else nil
				end
				if
					node:IsA("ScrollingFrame")
					and clipper == nil
					and (clipped.min ~= rect.min or clipped.max ~= rect.max)
				then
					clipper = node
				end
				rect = clipped
			end
		elseif node:IsA("LayerCollector") then
			if not node.Enabled then
				return nil, `is inside {node.Name}, which has Enabled = false`, nil
			end
			if not node:IsA("ScreenGui") then
				return nil, `is inside a {node.ClassName}, which is drawn in the 3D world`, nil
			end
			rect = intersect(rect, rectOf(node))
			if empty(rect) then
				return nil, "is off screen", nil
			end
		end
		node = node.Parent
	end
	return rect, nil, clipper
end

local function interactable(instance: Instance): boolean
	local ok, value = pcall(function()
		return (instance :: any).Interactable
	end)
	return not ok or value ~= false
end

-- Whether an element takes input: no Interactable = false on it or above it, no Disabled
-- attribute, and for a TextBox, TextEditable.
function Query.enabled(instance: Instance): boolean
	if instance:GetAttribute("Disabled") == true then
		return false
	end
	if instance:IsA("TextBox") and not instance.TextEditable then
		return false
	end
	local node: Instance? = instance
	while node and node:IsA("GuiObject") do
		if not interactable(node) then
			return false
		end
		node = node.Parent
	end
	return true
end

-- Whether an object stops a click from reaching what is under it.
local function sinksInput(instance: Instance): boolean
	if not instance:IsA("GuiObject") or not interactable(instance) then
		return false
	end
	return instance:IsA("GuiButton") or instance:IsA("TextBox") or instance.Active
end

-- Whether a click at `point` reaches `target` (it, something inside it, or a container of it is
-- the topmost thing that takes input there); otherwise the object in the way.
function Query.receivesClick(target: Instance, point: Vector2): (boolean, Instance?)
	for _, hit in playerGui():GetGuiObjectsAtPosition(math.floor(point.X), math.floor(point.Y)) do
		if hit == target or hit:IsDescendantOf(target) or target:IsDescendantOf(hit) then
			return true, nil
		end
		if sinksInput(hit) then
			return false, hit
		end
	end
	return true, nil
end

-- Scrolls every ScrollingFrame between `instance` and the screen so it is in view.
function Query.scrollIntoView(instance: GuiObject)
	local node = instance.Parent
	while node and not node:IsA("LayerCollector") do
		if node:IsA("ScrollingFrame") then
			local frame = rectOf(node)
			local element = rectOf(instance)
			local offset = Vector2.zero
			if element.min.Y < frame.min.Y then
				offset += Vector2.new(0, element.min.Y - frame.min.Y)
			elseif element.max.Y > frame.max.Y then
				offset += Vector2.new(0, math.min(element.max.Y - frame.max.Y, element.min.Y - frame.min.Y))
			end
			if element.min.X < frame.min.X then
				offset += Vector2.new(element.min.X - frame.min.X, 0)
			elseif element.max.X > frame.max.X then
				offset += Vector2.new(math.min(element.max.X - frame.max.X, element.min.X - frame.min.X), 0)
			end
			node.CanvasPosition += offset
		end
		node = node.Parent
	end
end

function Query.isFocused(instance: Instance): boolean
	if instance:IsA("TextBox") and instance:IsFocused() then
		return true
	end
	return GuiService.SelectedObject == instance
end

-- A one-line description of a locator for messages: getByText("Buy") >> nth(0).
function Query.describeSteps(steps: { Step }): string
	local parts = {}
	for _, step in steps do
		local kind = step.kind
		if kind == "css" then
			table.insert(parts, `locator({string.format("%q", step.selector :: string)})`)
		elseif kind == "text" then
			table.insert(parts, `getByText({string.format("%q", step.text :: string)})`)
		elseif kind == "testId" then
			table.insert(parts, `getByTestId({string.format("%q", step.id :: string)})`)
		elseif kind == "role" then
			local name = if step.name then `, name = {string.format("%q", step.name)}` else ""
			table.insert(parts, `getByRole({string.format("%q", step.role :: string)}{name})`)
		elseif kind == "name" then
			table.insert(parts, `getByName({string.format("%q", step.name :: string)})`)
		elseif kind == "nth" then
			table.insert(parts, `nth({step.index})`)
		elseif kind == "filter" then
			table.insert(parts, "filter(...)")
		end
	end
	return if #parts == 0 then "the screen" else table.concat(parts, " >> ")
end

return Query
