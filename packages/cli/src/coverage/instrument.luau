--!strict
-- Adds line-coverage counters to a Luau file. Before each statement it inserts a counter for the
-- statement's line, on that same line, so every line number (and so every traceback and failure
-- line) stays what it was. The counters live in `_G[Protocol.COVERAGE_GLOBAL][key][line]`, which
-- the host reads after the run: the Studio harness on the server and on each client, the unit
-- runner in Lune.
--
--   local result = instrument.apply(source, "src/Shared/Price.luau")
--   result.source  -- the instrumented code
--   result.lines   -- the lines that hold a statement, sorted: what 100% means for this file
--   result.functions -- each function's name and line; function k counts calls at key -k
--   result.branches  -- each `if` arm; branch k counts at key -(#functions + k)

local Protocol = require("../../../runtime/src/Shared/Protocol")
local statements = require("./statements")

local instrument = {}

-- The local the counters are reached through; unlikely to clash with a game's own names.
local LOCAL = "__PT"

-- "local" keeps the file's counters in one local: fast. "global" reaches them through _G every
-- time, for a file that already uses all 200 of Luau's locals.
export type Form = "local" | "global"

export type Function = { name: string, line: number }
export type Branch = { line: number, block: number, arm: number }
export type Result = { source: string, lines: { number }, functions: { Function }, branches: { Branch } }

local function prelude(key: string, form: Form): string
	-- One line's worth of code, put before the first statement, so no line moves.
	local global = `_G.{Protocol.COVERAGE_GLOBAL}`
	local quoted = string.format("%q", key)
	local create = `local g = {global} if not g then g = \{} {global} = g end`
	if form == "global" then
		return `do {create} if not g[{quoted}] then g[{quoted}] = \{} end end; `
	end
	return `local {LOCAL} do {create} {LOCAL} = g[{quoted}] if not {LOCAL} then {LOCAL} = \{} g[{quoted}] = {LOCAL} end end; `
end

-- A counter for statement line `line`, or (negative) for function -`line`'s calls.
local function counter(line: number, key: string, form: Form): string
	local target = if form == "global" then `_G.{Protocol.COVERAGE_GLOBAL}[{string.format("%q", key)}]` else LOCAL
	return `{target}[{line}] = ({target}[{line}] or 0) + 1; `
end

-- Instruments `source`, identified as `key` in the counters; errors with the line when the file
-- is not valid Luau.
function instrument.apply(source: string, key: string, form: Form?): Result
	assert(not string.find(key, "[\r\n]"), "a coverage key is one line")
	local resolved: Form = form or "local"
	local found, bodies, arms = statements.find(source)
	-- Each counter goes in at a position: statements before themselves, functions at the start
	-- of their body (a call counts even when the body is empty or on the definition's line),
	-- branches at the start of their arm, an implicit `else` just before the `if`'s `end`.
	-- `rank` orders counters at one position: an empty `then` arm's counter before the `else`.
	local inserts: { { start: number, key: number, rank: number, prefix: string } } = {}
	local lines: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, statement in found do
		table.insert(inserts, { start = statement.start, key = statement.line, rank = 2, prefix = "" })
		if not seen[statement.line] then
			seen[statement.line] = true
			table.insert(lines, statement.line)
		end
	end
	local functions: { Function } = {}
	for index, body in bodies do
		table.insert(inserts, { start = body.start, key = -index, rank = 0, prefix = "" })
		table.insert(functions, { name = body.name, line = body.line })
	end
	local branches: { Branch } = {}
	for index, arm in arms do
		local rank, prefix = if arm.implicit then 3 else 1, if arm.implicit then "else " else ""
		table.insert(inserts, { start = arm.start, key = -(#bodies + index), rank = rank, prefix = prefix })
		table.insert(branches, { line = arm.line, block = arm.block, arm = arm.arm })
	end
	table.sort(inserts, function(a, b)
		if a.start ~= b.start then
			return a.start < b.start
		end
		return if a.rank ~= b.rank then a.rank < b.rank else a.key < b.key
	end)
	local parts = {}
	local cursor = 1
	for index, insert in inserts do
		table.insert(parts, string.sub(source, cursor, insert.start - 1))
		if index == 1 then
			table.insert(parts, prelude(key, resolved))
		end
		table.insert(parts, insert.prefix .. counter(insert.key, key, resolved))
		cursor = insert.start
	end
	table.insert(parts, string.sub(source, cursor))
	table.sort(lines)
	return { source = table.concat(parts), lines = lines, functions = functions, branches = branches }
end

-- Like apply, but checked: the result is compiled, the global form is tried when the local one
-- does not compile, and a file that cannot be instrumented comes back unchanged with a reason
-- (it then counts as not measured rather than breaking the run).
function instrument.safe(source: string, key: string, compile: (source: string) -> any): (Result, string?)
	local problem = "not valid Luau"
	for _, form: Form in { "local" :: Form, "global" :: Form } do
		local ok, result = pcall(instrument.apply, source, key, form)
		if not ok then
			return { source = source, lines = {}, functions = {}, branches = {} }, tostring(result)
		end
		local compiled, reason = pcall(compile, result.source)
		if compiled then
			return result, nil
		end
		problem = tostring(reason)
	end
	return { source = source, lines = {}, functions = {}, branches = {} }, problem
end

return instrument
