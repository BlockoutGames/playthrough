--!strict
-- Actions on one element: click, hover, fill, type, press, focus, scroll, wheel. Each first waits
-- until its element is the only match, visible, settled, enabled and the topmost thing under the
-- point it acts on, as Playwright's do, and says which of those it was still waiting for.

local GuiService = game:GetService("GuiService")
local Input = require("./Input")
local Locator = require("../../Shared/Locator")
local Query = require("../Query/Query")

local Actions = {}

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

-- Whether an element moved between two frames. A pixel of slack: an element drawn in the world is
-- projected through the camera, which wobbles by fractions of a pixel while nothing moves.
local function moved(rect: Rect, previous: Rect): boolean
	return (rect.min - previous.min).Magnitude > 1 or (rect.max - previous.max).Magnitude > 1
end

-- Waits until the steps match exactly one element that meets `needs`; returns it and the rect
-- of it a player can see.
local function locate(steps: { Step }, needs: Needs, timeout: number, action: string): (GuiObject, Rect?)
	local deadline = os.clock() + timeout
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
				`{#found} elements match {Locator.describe(steps)}; narrow it or pick one with :first(), :nth(i), :last():\n{table.concat(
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
			elseif needs.stable and rect and previous and moved(rect, previous) then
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
	until os.clock() >= deadline
	error(`{action} {Locator.describe(steps)}: waited {timeout}s; {reason}`, 0)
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

local handlers: { [string]: (element: GuiObject, rect: Rect?, params: { [string]: any }) -> any } = {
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

-- Carries out `action` on the element `steps` match, waiting up to `timeout` seconds for it.
function Actions.run(action: string, steps: { Step }, params: { [string]: any }, timeout: number): any
	local needs = ACTIONS[action]
	assert(needs, `unknown action {action}`)
	local element, rect = locate(steps, needs, timeout, action)
	return handlers[action](element, rect, params)
end

-- Waits until the steps' first match is attached, detached, visible or hidden.
function Actions.waitFor(steps: { Step }, state: string, timeout: number)
	local deadline = os.clock() + timeout
	repeat
		local element: Instance? = Query.resolve(steps)[1]
		local visible = element ~= nil and Query.visibility(element) ~= nil
		if
			(state == "attached" and element ~= nil)
			or (state == "detached" and element == nil)
			or (state == "visible" and visible)
			or (state == "hidden" and not visible)
		then
			return
		end
		Input.frame()
	until os.clock() >= deadline
	error(`waitFor {Locator.describe(steps)} to be {state}: waited {timeout}s`, 0)
end

return Actions
