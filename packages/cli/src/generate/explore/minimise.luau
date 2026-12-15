--!strict
-- Which calls become tests: the fewest that keep every line and branch the calls reached and
-- every mutant they catch (EvoSuite's and Pynguin's minimisation). Each mutant (mutate's: `<`
-- for `<=`, `-` for `+`, ...) on a line some call reached is run against the calls that reach
-- that line; a call catches it when it then does other than it did (another value, error or
-- change), so its test would fail. The mutants no call catches are the survivors: code the tests
-- reach but no expectation checks.

local mutants = require("../../mutate/mutants")
local sandbox = require("./sandbox")

local minimise = {}

export type Entry = { candidate: sandbox.Candidate, observation: sandbox.Observation }

minimise.MUTANTS = 60 -- mutants run at most, picked evenly through the file
minimise.BUDGET = 15 -- seconds of running mutants at most
local PER_MUTANT = 40 -- calls run against one mutant at most

-- The calls to write, in the order given, and the mutants none of the calls catches.
function minimise.select(context: sandbox.Context, source: string, entries: { Entry }): ({ Entry }, { string })
	local lines: { [number]: { number } } = {} -- line -> the entries that reach it
	for index, entry in entries do
		for key in entry.observation.hits do
			if key > 0 then
				lines[key] = lines[key] or {}
				table.insert(lines[key], index)
			end
		end
	end
	local reached = {}
	for _, mutant in (mutants.of(source)) do
		if lines[mutant.line] then
			table.insert(reached, mutant)
		end
	end
	local step = math.max(1, #reached / minimise.MUTANTS)
	local catches: { [number]: { [string]: boolean } } = {} -- entry -> what it holds in place
	for index, entry in entries do
		catches[index] = {}
		for key in entry.observation.hits do
			catches[index][`l{key}`] = true
		end
	end
	local survivors = {}
	local started = os.clock()
	local position = 1
	while position <= #reached and os.clock() - started < minimise.BUDGET do
		local number = math.floor(position)
		local mutant = reached[number]
		position += step
		local picked, list = {}, {}
		for _, index in lines[mutant.line] do
			local candidate = entries[index].candidate
			-- A mutant can make a huge argument hang inside a library call, where no tick stops it.
			if #picked < PER_MUTANT and not string.find(table.concat(candidate.args, ","), "string.rep", 1, true) then
				table.insert(picked, index)
				table.insert(list, candidate)
			end
		end
		if #list == 0 then
			continue
		end
		local mutated = table.clone(context)
		mutated.instrumented = { source = mutant.source, lines = {}, functions = {}, branches = {} }
		local run = sandbox.run(mutated, list)
		local caught = false
		for slot, index in picked do
			if sandbox.outcome(run.observations[slot]) ~= sandbox.outcome(entries[index].observation) then
				catches[index][`m{number}`] = true
				caught = true
			end
		end
		local text = `line {mutant.line}: {mutant.from} -> {mutant.to}`
		if not caught and not table.find(survivors, text) then
			table.insert(survivors, text)
		end
	end

	-- The seeds, then greedily the call that holds most of what is not yet held.
	local chosen: { [number]: boolean } = {}
	local held: { [string]: boolean } = {}
	local function take(index: number)
		chosen[index] = true
		for element in catches[index] do
			held[element] = true
		end
	end
	for index, entry in entries do
		if entry.candidate.seed then
			take(index)
		end
	end
	while true do
		local best, most = nil, 0
		for index in entries do
			if not chosen[index] then
				local count = 0
				for element in catches[index] do
					count += if held[element] then 0 else 1
				end
				if count > most then
					best, most = index, count
				end
			end
		end
		if not best then
			break
		end
		take(best)
	end
	local out = {}
	for index, entry in entries do
		if chosen[index] then
			table.insert(out, entry)
		end
	end
	return out, survivors
end

return minimise
