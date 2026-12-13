--!strict
-- playthrough mutate <module or folder>...: puts one small bug at a time into each module (see
-- mutate/mutants.luau), runs the unit specs that require it, and lists the bugs no test caught.
-- Coverage says a line ran; a surviving mutant says no test checks what it does.

local fs = require("@lune/fs")
local args = require("../util/args")
local changed = require("../specs/changed")
local common = require("../levels/common")
local config = require("../config/config")
local discover = require("../specs/discover")
local embedded = require("../embedded")
local instances = require("../unit/instances")
local mutants = require("../mutate/mutants")
local paths = require("../util/paths")
local selection = require("../specs/selection")
local unit = require("../unit/run")

-- A loop body may run this many times more than it did unmutated before the mutant is stopped.
local LOOP_FACTOR = 20
local LOOP_FLOOR = 1e6

-- The module files named: files as given, folders searched for .luau files that are not specs.
local function modules(positional: { string }): { string }
	local found = {}
	local function walk(path: string)
		if fs.isFile(path) then
			table.insert(found, paths.normalize(path))
		elseif fs.isDir(path) then
			local names = fs.readDir(path)
			table.sort(names)
			for _, name in names do
				local child = paths.join(path, name)
				if fs.isDir(child) or (string.match(name, "%.luau?$") and not discover.isSpec(name)) then
					walk(child)
				end
			end
		else
			error(`there is no module or folder at {path}`, 0)
		end
	end
	for _, path in positional do
		walk(path)
	end
	return found
end

local function percent(killed: number, total: number): number
	return if total == 0 then 100 else math.floor(killed / total * 100)
end

return {
	name = "mutate",
	usage = "mutate <module or folder>...",
	summary = "Put small bugs in modules and list those no unit spec catches",
	options = { "min-score", "config" },
	run = function(parsed: args.Parsed): number
		if #parsed.positional == 0 then
			error("mutate takes the modules to mutate: playthrough mutate src/shared/Prices.luau", 0)
		end
		local settings = config.load(args.text(parsed, "config"))
		local minScore = args.integer(parsed, "min-score", 0, 0, 100)
		local specs = common.specs(settings, common.UNIT)
		local tree, treeProblem = instances.fromProject(settings.project, settings.builder)

		-- The first failure of the specs with `source` in place of `file`, if any; and how many loop
		-- ticks the run took.
		local function fails(
			file: string,
			picked: { discover.SpecFile },
			source: string,
			budget: number
		): (string?, number)
			local ticks = 0
			local globals = {
				[mutants.TICK] = function()
					ticks += 1
					if ticks > budget then
						error("mutant stopped: a loop ran too long", 0)
					end
				end,
			}
			local results = unit.run(picked, {
				tree = tree,
				treeProblem = treeProblem,
				runtime = settings.runtime,
				runtimeFiles = embedded.runtime,
				replace = { [file] = source },
				globals = globals,
			})
			if selection.failures(results) == 0 then
				return nil, ticks
			end
			for _, result in results do
				if result.error then
					return `{result.file}: {result.error}`, ticks
				end
				for _, case in result.tests do
					if case.status == "failed" then
						return `{result.file} › {case.name}: {case.error or "failed"}`, ticks
					end
				end
			end
			return "a spec failed", ticks
		end

		local killedAll, totalAll = 0, 0
		local untested = false
		for _, file in modules(parsed.positional) do
			local picked = changed.select(specs, { file })
			if #picked == 0 then
				print(`{file}: no unit spec requires it, so nothing can catch a mutant`)
				untested = true
				continue
			end
			local source = fs.readFile(file)
			local broken, ticks = fails(file, picked, mutants.baseline(source), math.huge)
			if broken then
				print(`{file}: its unit specs fail without a mutant; make them pass first\n  {broken}`)
				untested = true
				continue
			end
			local budget = math.max(LOOP_FLOOR, ticks * LOOP_FACTOR)
			local list, skipped = mutants.of(source)
			local lines = string.split(source, "\n")
			local survivors = {}
			for _, mutant in list do
				if not fails(file, picked, mutant.source, budget) then
					table.insert(survivors, mutant)
				end
			end
			local killed = #list - #survivors
			killedAll += killed
			totalAll += #list
			local specNames = {}
			for _, spec in picked do
				table.insert(specNames, spec.file)
			end
			local by = table.concat(specNames, ", ")
			print(`{file}: {killed} of {#list} mutants caught ({percent(killed, #list)}%) by {by}`)
			for _, mutant in survivors do
				local to = if mutant.to == "" then `drop {mutant.from}` else `{mutant.from} → {mutant.to}`
				local text = string.gsub(lines[mutant.line] or "", "^%s+", "")
				print(`  line {mutant.line}: {to} survived    {text}`)
			end
			if skipped > 0 then
				print(`  ({skipped} more did not compile and were left out)`)
			end
		end
		local score = percent(killedAll, totalAll)
		print(`\nMutation score: {score}% ({killedAll} of {totalAll} caught)`)
		if score < minScore then
			print(`below --min-score {minScore}`)
			return 1
		end
		return if untested and totalAll == 0 then 1 else 0
	end,
}
