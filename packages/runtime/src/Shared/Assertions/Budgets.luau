--!strict
-- Perf budgets: a spec's `budgets = { frameTime = ms, memory = MB, dataSent = KB/s }`, measured on
-- every client through each test of an end-to-end spec (Client/Budgets.luau samples), checked
-- here when the test ends. A breach fails the test with the value, the client and when.
-- Pure: the session is passed in, so Lune tests it with a stand-in.

local Protocol = require("../Protocol")

local Budgets = {}

export type Limits = { frameTime: number?, memory: number?, dataSent: number? }

-- What a client measured through one test. Times are seconds into the test.
export type Measured = {
	frames: number,
	frameTime: number, -- ms, the 95th percentile of the frames' times
	worstFrame: number, -- ms
	worstFrameAt: number,
	memory: number, -- MB the client's memory grew by at its peak
	memoryAt: number,
	dataSent: number, -- KB/s at its peak
	dataSentAt: number,
}

local NAMES = { frameTime = true, memory = true, dataSent = true }

-- Fails the spec as it loads on a budget it does not know or a value that is not a positive number.
function Budgets.validate(limits: any)
	if limits == nil then
		return
	end
	assert(
		type(limits) == "table",
		"spec option budgets must be a table: { frameTime = ms, memory = MB, dataSent = KB/s }"
	)
	for name, value in limits do
		assert(NAMES[name], `spec option budgets: no budget {tostring(name)}; use frameTime, memory or dataSent`)
		assert(type(value) == "number" and value > 0, `spec option budgets.{name} must be a positive number`)
	end
end

-- The value at `fraction` (0.95) of the sorted list, by nearest rank.
function Budgets.percentile(values: { number }, fraction: number): number
	if #values == 0 then
		return 0
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(fraction * #sorted), 1, #sorted)]
end

local function round(value: number): string
	return (string.gsub(string.format("%.1f", value), "%.0$", ""))
end

-- One line per budget `measured` broke on client `client`.
function Budgets.breaches(limits: Limits, measured: Measured, client: number): { string }
	local found = {}
	if limits.frameTime and measured.frames > 0 and measured.frameTime > limits.frameTime then
		table.insert(
			found,
			`client {client}: frame time {round(measured.frameTime)} ms (95th percentile of {measured.frames} frames) is over the budget of {limits.frameTime} ms; the slowest frame took {round(
				measured.worstFrame
			)} ms, {round(measured.worstFrameAt)}s into the test`
		)
	end
	if limits.memory and measured.memory > limits.memory then
		table.insert(
			found,
			`client {client}: memory grew {round(measured.memory)} MB, over the budget of {limits.memory} MB, at its peak {round(
				measured.memoryAt
			)}s into the test`
		)
	end
	if limits.dataSent and measured.dataSent > limits.dataSent then
		table.insert(
			found,
			`client {client}: data sent reached {round(measured.dataSent)} KB/s, over the budget of {limits.dataSent} KB/s, {round(
				measured.dataSentAt
			)}s into the test`
		)
	end
	return found
end

-- The server's Session: Budgets uses its clients and asks them through _exchange, untraced.
type Session = any

-- At a test's start: every client starts measuring afresh.
function Budgets.start(session: Session, limits: Limits?)
	if limits == nil then
		return
	end
	for _, client in session.clients do
		pcall(session._exchange, session, client, "budgets", { reset = true }, nil, nil)
	end
end

-- At a test's end: reads every client and fails the test on a breach.
function Budgets.finish(session: Session, limits: Limits?, test: Protocol.TestResult)
	if limits == nil or test.status == "skipped" then
		return
	end
	local found = {}
	for _, client in session.clients do
		-- A client that left during the test has nothing to read; the test says so itself.
		local ok, measured = pcall(session._exchange, session, client, "budgets", { reset = false }, nil, nil)
		if ok and type(measured) == "table" then
			for _, line in Budgets.breaches(limits, measured, client.index) do
				table.insert(found, line)
			end
		end
	end
	if #found == 0 then
		return
	end
	local text = `over budget:\n  {table.concat(found, "\n  ")}`
	if test.status == "passed" then
		test.status = "failed"
		test.error = text
	else
		test.error = `{test.error or ""}\n{text}`
	end
end

return Budgets
