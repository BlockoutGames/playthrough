--!strict
-- expect(value): matchers for plain values, checked at once, and for locators, sent to the
-- client and retried there until they pass or the action timeout runs out (like Playwright's
-- web-first assertions). `expect.poll(fn)` retries a server-side read the same way.
-- No Roblox APIs here except through the locator and the injected clock, so Lune tests it.

local Locator = require("./Locator")
local Values = require("./Values")

local Expect = {}

-- The clock poll uses; the server runner leaves the default, Lune specs swap it.
Expect.clock = {
	now = os.clock,
	wait = function(seconds: number)
		task.wait(seconds)
	end,
}

-- Fails the running test with a message (and the screen, when a client sent one); the report
-- shows it without a stack trace.
local function fail(message: string, snapshot: string?): never
	error({ playthroughFailure = true, message = message, snapshot = snapshot }, 0)
end

Expect.fail = fail

-- Whether an error came from a failed expectation (shown without a stack) or from the test's code.
local function isFailure(problem: any): boolean
	return type(problem) == "table" and problem.playthroughFailure == true
end

Expect.isFailure = isFailure

-- Soft assertions (expect.soft) record their failures here instead of stopping the test; the
-- runner gives each test a fresh list and fails the test at its end with every entry.
export type SoftFailure = { message: string, snapshot: string?, trace: string }
Expect.softFailures = {} :: { SoftFailure }

local function failOrRecord(soft: boolean, message: string, snapshot: string?)
	if soft then
		table.insert(Expect.softFailures, { message = message, snapshot = snapshot, trace = debug.traceback() })
	else
		fail(message, snapshot)
	end
end

-- Each value matcher returns (pass, message when it fails without `never`, message with `never`).
type Matcher = (actual: any, ...any) -> (boolean, string, string)

local function described(actual: any): string
	return Values.format(actual)
end

local valueMatchers: { [string]: Matcher } = {
	toBe = function(actual, expected)
		return actual == expected,
			`expected {described(actual)} to be {Values.format(expected)}`,
			`expected {described(actual)} not to be {Values.format(expected)}`
	end,
	toEqual = function(actual, expected)
		local difference = Values.diff(actual, expected)
		return difference == nil,
			`not equal: {difference}`,
			`expected {described(actual)} not to equal {Values.format(expected)}`
	end,
	toBeTruthy = function(actual)
		return actual ~= nil and actual ~= false,
			`expected {described(actual)} to be truthy`,
			`expected {described(actual)} to be falsy`
	end,
	toBeFalsy = function(actual)
		return actual == nil or actual == false,
			`expected {described(actual)} to be falsy`,
			`expected {described(actual)} to be truthy`
	end,
	toBeNil = function(actual)
		return actual == nil, `expected {described(actual)} to be nil`, `expected a value, got nil`
	end,
	toBeGreaterThan = function(actual, expected)
		return type(actual) == "number" and actual > expected,
			`expected {described(actual)} > {expected}`,
			`expected {described(actual)} <= {expected}`
	end,
	toBeGreaterThanOrEqual = function(actual, expected)
		return type(actual) == "number" and actual >= expected,
			`expected {described(actual)} >= {expected}`,
			`expected {described(actual)} < {expected}`
	end,
	toBeLessThan = function(actual, expected)
		return type(actual) == "number" and actual < expected,
			`expected {described(actual)} < {expected}`,
			`expected {described(actual)} >= {expected}`
	end,
	toBeLessThanOrEqual = function(actual, expected)
		return type(actual) == "number" and actual <= expected,
			`expected {described(actual)} <= {expected}`,
			`expected {described(actual)} > {expected}`
	end,
	toBeCloseTo = function(actual, expected, places)
		local tolerance = 10 ^ -(places or 2) / 2
		return type(actual) == "number" and math.abs(actual - expected) < tolerance,
			`expected {described(actual)} to be close to {expected} (±{tolerance})`,
			`expected {described(actual)} not to be close to {expected}`
	end,
	toContain = function(actual, item)
		local found = false
		if type(actual) == "string" then
			found = string.find(actual, tostring(item), 1, true) ~= nil
		elseif type(actual) == "table" then
			found = table.find(actual, item) ~= nil
		end
		return found,
			`expected {described(actual)} to contain {Values.format(item)}`,
			`expected {described(actual)} not to contain {Values.format(item)}`
	end,
	toHaveLength = function(actual, length)
		local size = if type(actual) == "string" or type(actual) == "table" then #actual else nil
		return size == length,
			`expected length {length}, got {Values.format(size)}`,
			`expected a length other than {length}`
	end,
	toMatch = function(actual, pattern)
		return type(actual) == "string" and string.find(actual, pattern) ~= nil,
			`expected {described(actual)} to match {string.format("%q", pattern)}`,
			`expected {described(actual)} not to match {string.format("%q", pattern)}`
	end,
	toThrow = function(actual, pattern)
		assert(type(actual) == "function", "toThrow expects a function")
		local ok, problem = pcall(actual)
		local text = if type(problem) == "table" and problem.message then problem.message else tostring(problem)
		local pass = not ok and (pattern == nil or string.find(text, pattern, 1, true) ~= nil)
		return pass,
			if ok
				then "expected the function to throw"
				else `expected an error containing {string.format("%q", pattern)}, got {string.format("%q", text)}`,
			`expected the function not to throw, it threw {string.format("%q", text)}`
	end,
}

-- The matchers a locator supports: each is evaluated on the client (Client.luau `expect`).
local LOCATOR_MATCHERS = {
	toBeVisible = true,
	toBeHidden = true,
	toBeEnabled = true,
	toBeDisabled = true,
	toBeFocused = true,
	toHaveText = true,
	toContainText = true,
	toHaveCount = true,
	toHaveAttribute = true,
	toHaveProperty = true,
}

-- Matchers are called with a dot, `expect(x).toBe(1)`, as in Jest and Playwright; a colon call
-- `expect(x):toBe(1)` works too, so the expectation itself is dropped when it comes first.
local function withoutSelf(expectation: any, ...: any): { n: number, [number]: any }
	local args = table.pack(...)
	if args.n > 0 and args[1] == expectation then
		return table.pack(select(2, ...))
	end
	return args
end

local function build(actual: any, negate: boolean, poll: { timeout: number, interval: number }?, soft: boolean): any
	local expectation = {}
	if Locator.isLocator(actual) then
		for name in LOCATOR_MATCHERS do
			expectation[name] = function(...: any)
				local args = withoutSelf(expectation, ...)
				if not soft then
					local result = actual:_assert(name, args, negate)
					if not result.pass then
						fail(result.message or name)
					end
					return
				end
				-- The session fails a locator assertion itself (with the screen): catch it to record.
				local ok, result = pcall(actual._assert, actual, name, args, negate)
				if ok and not result.pass then
					failOrRecord(true, result.message or name)
				elseif not ok then
					if not isFailure(result) then
						error(result, 0)
					end
					failOrRecord(true, result.message, result.snapshot)
				end
			end
		end
	else
		for name, matcher in valueMatchers do
			expectation[name] = function(...: any)
				local args = withoutSelf(expectation, ...)
				local passed, message, negated
				if poll then
					local deadline = Expect.clock.now() + poll.timeout
					repeat
						passed, message, negated = matcher((actual :: () -> any)(), table.unpack(args, 1, args.n))
						if passed ~= negate then
							return
						end
						Expect.clock.wait(poll.interval)
					until Expect.clock.now() >= deadline
				else
					passed, message, negated = matcher(actual, table.unpack(args, 1, args.n))
				end
				if passed == negate then
					local text = if negate then negated else message
					failOrRecord(soft, if poll then `{text} (polled for {poll.timeout}s)` else text)
				end
			end
		end
	end
	if not negate then
		expectation.never = build(actual, true, poll, soft)
	end
	return expectation
end

export type Wait = { timeout: number? }

export type Expectation = {
	toBe: (expected: any) -> (),
	toEqual: (expected: any) -> (),
	toBeTruthy: () -> (),
	toBeFalsy: () -> (),
	toBeNil: () -> (),
	toBeGreaterThan: (expected: number) -> (),
	toBeGreaterThanOrEqual: (expected: number) -> (),
	toBeLessThan: (expected: number) -> (),
	toBeLessThanOrEqual: (expected: number) -> (),
	toBeCloseTo: (expected: number, places: number?) -> (),
	toContain: (item: any) -> (),
	toHaveLength: (length: number) -> (),
	toMatch: (pattern: string) -> (),
	toThrow: (contains: string?) -> (),
	-- Locator matchers, retried on the client until they pass or time out.
	-- Each takes an optional last `{ timeout = seconds }`.
	toBeVisible: (options: Wait?) -> (),
	toBeHidden: (options: Wait?) -> (),
	toBeEnabled: (options: Wait?) -> (),
	toBeDisabled: (options: Wait?) -> (),
	toBeFocused: (options: Wait?) -> (),
	toHaveText: (text: string, options: Wait?) -> (),
	toContainText: (text: string, options: Wait?) -> (),
	toHaveCount: (count: number, options: Wait?) -> (),
	toHaveAttribute: (name: string, value: any, options: Wait?) -> (),
	toHaveProperty: (name: string, value: any, options: Wait?) -> (),
	never: Expectation,
}

local expect = setmetatable({}, {
	__call = function(_, actual: any): Expectation
		return build(actual, false, nil, false)
	end,
})

-- expect.poll(read, { timeout = 5, interval = 0.1 }).toBe(3): re-reads until the matcher passes.
function expect.poll(read: () -> any, options: { timeout: number?, interval: number? }?): Expectation
	assert(type(read) == "function", "expect.poll expects a function to read the value")
	return build(read, false, {
		timeout = (options and options.timeout) or 5,
		interval = (options and options.interval) or 0.1,
	}, false)
end

-- expect.soft(value).toBe(3): a failure is recorded and the test goes on; it fails at its end
-- with every soft failure, so one run shows all that is wrong.
function expect.soft(actual: any): Expectation
	return build(actual, false, nil, true)
end

Expect.expect = (expect :: any) :: ((actual: any) -> Expectation) & {
	poll: (read: () -> any, options: { timeout: number?, interval: number? }?) -> Expectation,
	soft: (actual: any) -> Expectation,
}

return Expect
