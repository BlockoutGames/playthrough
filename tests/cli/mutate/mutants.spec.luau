--!strict
-- Mutants: one change each, in source order; ones that do not compile left out; strings and
-- comments untouched; every loop body ticks, so a mutant that loops forever can be stopped.
local Playthrough = require("../../../packages/runtime/src")
local luau = require("@lune/luau")
local mutants = require("../../../packages/cli/src/mutate/mutants")
local test, expect = Playthrough.test, Playthrough.expect

local function changes(source: string): { string }
	local list = mutants.of(source)
	local out = {}
	for _, mutant in list do
		table.insert(out, `{mutant.line}: {mutant.from} -> {mutant.to}`)
	end
	return out
end

return Playthrough.spec({}, function()
	test("each operator is swapped once, in source order", function()
		expect(changes("local a = x < 1 and not y\nreturn a + 1")).toEqual({
			"1: < -> <=",
			"1: and -> or",
			"1: not -> ",
			"2: + -> -",
		})
	end)

	test("a mutant that does not compile is left out and counted", function()
		local list, skipped = mutants.of("local t: Map<string, number> = {}\nreturn -1")
		expect(#list).toBe(0)
		expect(skipped).toBe(3) -- < and > in the type, and the unary minus
	end)

	test("strings and comments are never mutated", function()
		expect(changes('-- a < b\nreturn "x == y"')).toEqual({})
	end)

	test("every mutant and the baseline compile, with a tick in each loop body", function()
		local source = "local n = 0\nwhile n < 3 do\n\tn += 1\nend\nrepeat n -= 1 until n == 0\nreturn n"
		local baseline = mutants.baseline(source)
		expect(baseline).toContain(`do _G.{mutants.TICK}();`)
		expect(baseline).toContain(`repeat _G.{mutants.TICK}();`)
		for _, mutant in (mutants.of(source)) do
			expect(pcall(luau.compile, mutant.source)).toBe(true)
			expect(mutant.source).toContain(`do _G.{mutants.TICK}();`)
		end
	end)

	test("a mutant keeps every line where it was", function()
		local source = "local a = 1\nlocal b = a == 1\nreturn b"
		for _, mutant in (mutants.of(source)) do
			expect(#string.split(mutant.source, "\n")).toBe(3)
		end
	end)
end)
