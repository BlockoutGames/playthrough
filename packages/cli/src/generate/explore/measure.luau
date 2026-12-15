--!strict
-- What a module's unit specs reach and catch, before and after generate writes its tests: the
-- lines and branch arms they run, the mutants they catch, and what is left for a test written by
-- hand: each arm no test reaches (the condition that decides it, the way it must go, and the
-- closest call the search made), each function never called, and each mutant on a line the
-- tests run that no test catches.

local Protocol = require("../../../../runtime/src/Shared/Protocol")
local discover = require("../../specs/discover")
local lexer = require("../../coverage/instrument/lexer")
local mutants = require("../../mutate/mutants")
local statements = require("../../coverage/instrument/statements")
local unit = require("../../unit/run")
local sandbox = require("./sandbox")

local measure = {}

measure.MUTANTS = 60 -- mutants run at most, picked evenly through the file
measure.BUDGET = 20 -- seconds of running mutants, per measure
local LOOP_FACTOR, LOOP_FLOOR = 20, 1e6 -- as playthrough mutate: a mutant's loop budget
local TEXT = 80 -- characters of a condition or call shown

export type Score = {
	lines: number,
	linesTotal: number,
	branches: number,
	branchesTotal: number,
	killed: number,
	mutants: number,
}
-- An arm no test reaches (`condition` must go `way`), or a function never called (`condition` nil).
export type Left = { line: number, member: string, condition: string?, way: boolean?, closest: string? }
export type Survivor = { line: number, change: string, code: string }
export type Result = {
	score: Score,
	left: { Left },
	survivors: { Survivor },
	hits: { [number]: number }, -- the counters the specs reached, as instrument numbers them
	caught: { [number]: boolean }, -- the mutants caught, by their place in mutants.of
}
export type Entry = { candidate: sandbox.Candidate, observation: sandbox.Observation }

local function short(text: string): string
	local flat = string.gsub(string.gsub(text, "%s+", " "), "^ ", "")
	flat = string.gsub(flat, " $", "")
	return if #flat > TEXT then string.sub(flat, 1, TEXT - 3) .. "..." else flat
end

-- The specs, the one at context.specFile as `text`, with `source` as the module: each test that
-- passed (by file and name), the module's counters, and the loop ticks the run took.
local function run(
	context: sandbox.Context,
	specs: { discover.SpecFile },
	text: string?,
	source: string,
	budget: number
): ({ [string]: boolean }, { [number]: number }, number)
	local ticks = 0
	local globals: { [any]: any } = {
		[mutants.TICK] = function()
			ticks += 1
			if ticks > budget then
				error("mutant stopped: a loop ran too long", 0)
			end
		end,
	}
	local quiet = function() end
	local replace = { [context.file] = source }
	if text then
		replace[context.specFile] = text
	end
	local results = unit.run(specs, {
		runtime = context.runtime,
		runtimeFiles = context.runtimeFiles,
		tree = context.tree,
		treeProblem = context.treeProblem,
		globals = globals,
		environment = { print = quiet, warn = quiet },
		replace = replace,
	})
	local passed: { [string]: boolean } = {}
	for _, result in results do
		for _, case in result.tests do
			if not result.error and case.status == "passed" then
				passed[`{result.file}\0{case.name}`] = true
			end
		end
	end
	local all = globals[Protocol.COVERAGE_GLOBAL]
	return passed, all and all[context.file] or {}, ticks
end

-- Each arm of `source`'s branches as a condition and the way it must go to take the arm (the
-- instrumenter's branch k is arms[k]), and the function each is in.
-- `further` marks the right side of an `and` or `or`: a call that runs it got further into the condition.
type Arm = { condition: string?, way: boolean, member: string, further: boolean }
local function arms(source: string): ({ Arm }, { statements.Function })
	local _, bodies, found = statements.find(source)
	local tokens = lexer.tokenize(source)
	local at: { [number]: number } = {}
	for index, token in tokens do
		at[token.start] = index
	end
	local lefts: { [number]: string } = {} -- an `and`/`or`'s left side, by block
	local rights: { [string]: string } = {} -- an `and`/`or`'s right side, by its operator and end
	for _, arm in found do
		local before = tokens[(at[arm.start] or 1) - 1]
		if arm.wrap and arm.wrap ~= "value" and arm.finish then
			lefts[arm.block] = string.sub(source, arm.start, arm.finish - 1)
		elseif arm.wrap and arm.finish and before and (before.value == "and" or before.value == "or") then
			rights[`{before.value}{arm.finish}`] = string.sub(source, arm.start, arm.finish - 1)
		end
	end
	local last: { [number]: string } = {} -- the latest condition of each block
	local out = {}
	for _, arm in found do
		local before = tokens[(at[arm.start] or 1) - 1]
		local word = if before then before.value else ""
		local condition, way, further = nil, true, false
		if arm.wrap == "falsy" or arm.wrap == "truthy" then
			-- `a or b` deciding alone, where `a` is `x or y`: what is new is `y` being true.
			local operator = if arm.wrap == "truthy" then "or" else "and"
			condition, way = rights[`{operator}{arm.finish}`] or lefts[arm.block], arm.wrap == "truthy"
		elseif arm.wrap and (word == "and" or word == "or") then
			condition, way, further = lefts[arm.block], word == "and", true
		elseif not arm.implicit and word == "then" then
			for index = at[arm.start] - 2, 1, -1 do
				local token = tokens[index]
				if token.kind == "keyword" and (token.value == "if" or token.value == "elseif") then
					condition = string.sub(source, token.start + #token.value, before.start - 1)
					break
				end
			end
			last[arm.block] = condition
		else
			condition, way = last[arm.block], false -- an `else`, written or not
		end
		local member = "<file>"
		for _, body in bodies do
			if body.start <= arm.start and arm.start < body.finish then
				member = body.name -- the last that holds it is the innermost
			end
		end
		table.insert(
			out,
			{ condition = if condition then short(condition) else nil, way = way, member = member, further = further }
		)
	end
	return out, bodies
end

-- What the specs reach and catch, `raw` being the module's source. `text` replaces the spec at
-- context.specFile; `entries` are the search's calls, for the closest to each arm left.
function measure.module(
	context: sandbox.Context,
	raw: string,
	specs: { discover.SpecFile },
	text: string?,
	entries: { Entry }
): Result
	local source = context.instrumented.source
	local instrumented = context.instrumented
	local passed, hits, ticks = run(context, specs, text, mutants.baseline(source), math.huge)
	local functions = #instrumented.functions
	local score: Score = {
		lines = 0,
		linesTotal = #instrumented.lines,
		branches = 0,
		branchesTotal = #instrumented.branches,
		killed = 0,
		mutants = 0,
	}
	for _, line in instrumented.lines do
		score.lines += if hits[line] then 1 else 0
	end
	for index in instrumented.branches do
		score.branches += if hits[-(functions + index)] then 1 else 0
	end

	-- Mutants, picked evenly. One on a line no test runs is counted but not run, and is no
	-- survivor: what is left says so.
	local result: Result = { score = score, left = {}, survivors = {}, hits = hits, caught = {} }
	local described, bodies = arms(raw)
	local lines = string.split(raw, "\n")
	-- The statement a line belongs to: itself, or for a line no statement starts on (an `elseif`,
	-- the rest of a call written over lines) the nearest statement above, indented no deeper.
	local function anchor(line: number): number
		local indent = #(string.match(lines[line] or "", "^%s*") :: string)
		local found = 0
		for _, start in instrumented.lines do
			if start == line or (start < line and #(string.match(lines[start], "^%s*") :: string) <= indent) then
				found = start
			end
		end
		return found
	end
	local function reached(line: number): boolean
		return hits[anchor(line)] ~= nil
	end
	local all = mutants.of(raw)
	local budget = math.max(LOOP_FLOOR, ticks * LOOP_FACTOR)
	local started = os.clock()
	local step = math.max(1, #all / measure.MUTANTS)
	local position = 1
	local named: { [string]: boolean } = {}
	while position <= #all and os.clock() - started < measure.BUDGET do
		local number = math.floor(position)
		local mutant = all[number]
		position += step
		score.mutants += 1
		if next(passed) == nil or not reached(mutant.line) then
			continue
		end
		local survived = run(context, specs, text, mutant.source, budget)
		local caught = false
		for key in passed do
			caught = caught or not survived[key]
		end
		if caught then
			score.killed += 1
			result.caught[number] = true
		else
			-- The same change twice on a line (two `or`s) is named once.
			local change = if mutant.to == "" then `drop {mutant.from}` else `{mutant.from} -> {mutant.to}`
			if not named[`{mutant.line} {change}`] then
				named[`{mutant.line} {change}`] = true
				table.insert(
					result.survivors,
					{ line = mutant.line, change = change, code = short(lines[mutant.line] or "") }
				)
			end
		end
	end

	-- What is left: functions defined but never called, and arms of branches the tests reach but
	-- never take, in the file's order.
	for index, body in bodies do
		if not hits[-index] and hits[body.line] then
			table.insert(result.left, { line = body.line, member = body.name })
		end
	end
	for index, branch in instrumented.branches do
		local arm = described[index]
		if hits[-(functions + index)] or not reached(branch.line) or not arm then
			continue
		end
		-- The closest call: of those that reach the line, the one that gets furthest into its
		-- conditions, then the shortest.
		local statement = anchor(branch.line)
		local closest, most, best = nil, -1, math.huge
		for _, entry in entries do
			local took = entry.observation.hits
			if took[statement] then
				local taken = 0
				for other, each in instrumented.branches do
					local further = each.line == branch.line and described[other] and described[other].further
					taken += if further and took[-(functions + other)] then 1 else 0
				end
				local call = `{entry.candidate.target}({table.concat(entry.candidate.args, ", ")})`
				if taken > most or (taken == most and #call < best) then
					closest, most, best = call, taken, #call
				end
			end
		end
		table.insert(result.left, {
			line = branch.line,
			member = arm.member,
			condition = arm.condition,
			way = arm.way,
			closest = if closest then short(closest) else nil,
		})
	end
	local order: { [Left]: number } = {}
	for index, item in result.left do
		order[item] = index
	end
	table.sort(result.left, function(a, b)
		return a.line < b.line or (a.line == b.line and order[a] < order[b])
	end)
	return result
end

return measure
