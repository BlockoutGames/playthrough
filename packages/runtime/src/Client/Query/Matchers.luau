--!strict
-- Locator assertions on the client: each matcher reads the screen and says whether it passes and
-- what it found; `check` re-reads every frame until the result is the one expected (or its
-- negation, for `never`) or the timeout runs out.

local Accessibility = require("./Accessibility")
local Input = require("../Input/Input")
local Locator = require("../../Shared/Locator")
local Query = require("./Query")
local Snapshot = require("./Snapshot")
local Values = require("../../Shared/Assertions/Values")

local Matchers = {}

type Step = Query.Step

local single = Query.single

-- Each returns whether it passes, what it found, and for toMatchScreenSnapshot the outline.
local matchers: { [string]: (steps: { Step }, args: { any }) -> (boolean, string, string?) } = {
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
	toBeAccessible = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local shown, reason = Query.visibility(element)
		if not shown then
			return false, `an element that {reason}`
		end
		local issues = Accessibility.check(element, args[1])
		if #issues == 0 then
			return true, "no issues"
		end
		return false, `{#issues} issue{if #issues == 1 then "" else "s"}:\n  - {table.concat(issues, "\n  - ")}`
	end,
	-- args[1] is the saved outline, or nil when there is none yet: then any shown element passes.
	toMatchScreenSnapshot = function(steps, args)
		local element, why = single(steps)
		if not element then
			return false, why :: string
		end
		local shown, reason = Query.visibility(element)
		if not shown then
			return false, `an element that {reason}`
		end
		local outline = Snapshot.outline(element, true)
		return args[1] == nil or outline == args[1], "a different outline", outline
	end,
}

export type Check = { matcher: string, steps: { Step }, args: { any }, negate: boolean, timeout: number }

-- `value` is what the matcher read last, for the server to compare (the screen snapshot's outline).
function Matchers.check(args: Check): { pass: boolean, message: string?, value: string? }
	local matcher = matchers[args.matcher]
	assert(matcher, `unknown matcher {args.matcher}`)
	local deadline = os.clock() + args.timeout
	local found = ""
	local value: string? = nil
	repeat
		local passes
		passes, found, value = matcher(args.steps, args.args)
		if passes ~= args.negate then
			return { pass = true, value = value }
		end
		Input.frame()
	until os.clock() >= deadline
	-- The arguments as the test wrote them: toHaveText("Coins: 1"), toHaveAttribute("Level", 2).
	local expected = if #args.args > 0 then Values.format(args.args[1]) else ""
	if args.matcher == "toHaveAttribute" or args.matcher == "toHaveProperty" then
		expected = `{Values.format(args.args[1])}, {Values.format(args.args[2])}`
	elseif args.matcher == "toMatchScreenSnapshot" then
		expected = "" -- the saved outline: the server shows it as a diff
	end
	-- A list (toBeAccessible's issues) reads best last.
	local got = if string.find(found, "\n", 1, true)
		then `after {args.timeout}s, got {found}`
		else `got {found} after {args.timeout}s`
	return {
		pass = false,
		value = value,
		message = `expect({Locator.describe(args.steps)}){if args.negate then ".never" else ""}.{args.matcher}({expected}): {got}`,
	}
end

return Matchers
