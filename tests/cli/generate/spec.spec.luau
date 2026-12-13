--!strict
local Playthrough = require("../../../packages/runtime/src")
local inspect = require("../../../packages/cli/src/generate/inspect")
local spec = require("../../../packages/cli/src/generate/spec")
local values = require("../../../packages/cli/src/generate/values")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

local MATH = [[
local MathUtil = {}
export type Range = { low: number, high: number, label: string? }
function MathUtil.add(a: number, b: number): number
	return a + b
end
function MathUtil.clamp(value: number, range: Range): number
	return value
end
function MathUtil.log(message: string?)
	print(message)
end
return MathUtil
]]

local ROOTS = { unit = "tests/unit", integration = "tests/integration", e2e = "tests/e2e" }

local function report(): inspect.Report
	local members, types = inspect.source(MATH)
	return {
		version = 1,
		module = "src/shared/MathUtil.luau",
		name = "MathUtil",
		members = members,
		types = types,
		specs = {},
	}
end

local function names(tests: { spec.Test }): { string }
	local out = {}
	for _, generated in tests do
		table.insert(out, generated.name)
	end
	return out
end

return Playthrough.spec(function()
	describe("values", function()
		test("builds an example of each type, and nil for what it does not know", function()
			local aliases = { Range = "{ low: number, high: number, label: string? }" }
			expect(values.example("number", aliases)).toBe("1")
			expect(values.example("string?", aliases)).toBe('"text"')
			expect(values.example("Range", aliases)).toBe("{ low = 1, high = 1 }")
			expect(values.example("{ string }", aliases)).toBe('{ "text" }')
			expect(values.example("(value: any) -> boolean", aliases)).toBe("function() return true end")
			expect(values.example("() -> ()", aliases)).toBe("function() end")
			expect(values.example('"left" | "right"', aliases)).toBe('"left"')
			expect(values.example("Vector3", aliases)).toBe("Vector3.new(1, 2, 3)")
			expect(values.example("Owner", aliases)).toBeNil()
		end)

		test("knows optional types and what typeof gives", function()
			expect((select(2, values.optional("number?")))).toBe(true)
			expect((select(2, values.optional("(string | nil)")))).toBe(true)
			expect((values.optional("(string | nil)"))).toBe("string")
			expect((select(2, values.optional("number")))).toBe(false)
			expect(values.kind('"a" | "b"', {})).toBe("string")
			expect(values.kind("{ [string]: number }", {})).toBe("table")
			expect(values.kind("number | string", {})).toBeNil()
		end)

		test("edge cases per type", function()
			local function labels(text: string): { string }
				local out = {}
				for _, edge in values.edges(text, {}) do
					table.insert(out, edge.label)
				end
				return out
			end
			expect(labels("number")).toEqual({ "0", "a negative number", "a huge number", "NaN" })
			expect(labels("string?")).toEqual({ "an empty string", "a long string", "nil" })
			expect(labels("boolean")).toEqual({ "false" })
			expect(labels("{ number }")).toEqual({ "an empty table" })
			expect(labels("CFrame")).toEqual({ "the identity CFrame" })
		end)
	end)

	describe("tests", function()
		test("a test per behaviour slot: the call with typed arguments, a typed check and a TODO", function()
			local generated = spec.memberTests(report().members[1], "MathUtil", report())
			expect(generated[1].name).toBe("add returns a number for two numbers")
			expect(generated[1].code).toBe(table.concat({
				'test("add returns a number for two numbers", function()',
				"\tlocal result = MathUtil.add(1, 1)",
				"\t-- TODO: expect(result).toEqual(<the exact value>)",
				'\texpect(typeof(result)).toBe("number")',
				"end)",
			}, "\n"))
			expect(generated[1].snippet).toContain("MathUtil.add(${1:1}, ${2:1})")
			expect(generated[9].name).toBe("add handles NaN for b")
			expect(generated[9].code).toContain("MathUtil.add(1, 0 / 0)")
			expect(#generated).toBe(9)
		end)

		test(
			"a record argument is built from the module's type, and a function without a result must not throw",
			function()
				local all = spec.tests(report(), "MathUtil")
				local clamp = all[10]
				expect(clamp.name).toBe("clamp returns a number for a number and a Range")
				expect(clamp.code).toContain("MathUtil.clamp(1, { low = 1, high = 1 })")
				local log = all[#all - 3]
				expect(log.name).toBe("log runs with a string")
				expect(log.code).toContain("end).never.toThrow()")
				expect(all[#all].name).toBe("log handles nil for message")
				expect(all[#all].code).toContain("\t\tMathUtil.log()") -- a trailing nil is left out
			end
		)
	end)

	describe("where specs go", function()
		test("mirrors the module's path in the level's folder, without src or a leading packages", function()
			expect(spec.location("src/shared/Prices.luau", "unit", ROOTS)).toBe("tests/unit/shared/Prices.spec.luau")
			expect(spec.location("src/shop/Cart/init.luau", "unit", ROOTS)).toBe("tests/unit/shop/Cart.spec.luau")
			local repo = { unit = "tests", integration = "tests/integration", e2e = "tests/e2e" }
			expect(spec.location("packages/runtime/src/Shared/Values.luau", "unit", repo)).toBe(
				"tests/runtime/Shared/Values.spec.luau"
			)
			expect(spec.location("src/shared/Prices.luau", "integration", ROOTS)).toBe(
				"tests/integration/shared/Prices.spec.luau"
			)
		end)

		test("a folder two levels claim, or a glob, gets the level's suffix", function()
			local nested = { unit = "tests", integration = "tests/integration", e2e = "tests/e2e" }
			expect(spec.location("src/Prices.luau", "integration", nested)).toBe(
				"tests/integration/Prices.integration.luau"
			)
			local globbed = { unit = "src/**/*.spec.luau", integration = "tests/integration", e2e = "e2e" }
			expect(spec.location("src/shop/Prices.luau", "unit", globbed)).toBe("src/shop/Prices.unit.luau")
		end)

		test("requires Playthrough from the runtime's path, as the example spec does", function()
			expect(spec.runtimeRequire("tests/unit/shop/Prices.spec.luau", "DevPackages/Playthrough")).toBe(
				'local Playthrough = require("../../../DevPackages/Playthrough")'
			)
		end)
	end)

	describe("plan", function()
		test("a new spec file requires the runtime and the module, and holds every test", function()
			local plan = spec.plan(report(), "tests/unit/shared/MathUtil.spec.luau", "DevPackages/Playthrough", nil)
			local text = plan.text :: string
			expect(text).toContain('local MathUtil = require("../../../src/shared/MathUtil")')
			expect(text).toContain('local Playthrough = require("../../../DevPackages/Playthrough")')
			expect(text).toContain('\ttest("add returns a number for two numbers", function()')
			expect(string.sub(text, -6)).toBe("\nend)\n")
		end)

		test("an existing spec keeps every line it had and gains only tests for untested members", function()
			local existing = table.concat({
				"--!strict",
				'local Playthrough = require("../../../DevPackages/Playthrough")',
				'local Maths = require("../../../src/shared/MathUtil")',
				"local test, expect = Playthrough.test, Playthrough.expect",
				"",
				"return Playthrough.spec(function()",
				'\ttest("adds", function()',
				"\t\texpect(Maths.add(1, 2)).toBe(3) -- mine",
				"\tend)",
				"end)",
				"",
			}, "\n")
			local inspected = report()
			local found = inspect.usages("x.spec.luau", existing, "MathUtil", inspected.members) :: any
			for _, member in inspected.members do
				member.tests = found[member.name]
			end
			local plan =
				spec.plan(inspected, "tests/unit/shared/MathUtil.spec.luau", "DevPackages/Playthrough", existing)
			local text = plan.text :: string
			expect(plan.alias).toBe("Maths")
			expect(names(plan.tests)).never.toContain("add returns a number for two numbers")
			expect(plan.tests[1].name).toBe("clamp returns a number for a number and a Range")
			expect(text).toContain("Maths.clamp(1, ")
			-- Everything the user wrote is still there, in order: the tests go in before the last end).
			local head = string.sub(existing, 1, #existing - #"end)\n")
			expect(string.sub(text, 1, #head)).toBe(head)
			expect(string.sub(text, -6)).toBe("\nend)\n")
		end)

		test("never adds a test whose name the spec has, and adds a require when it has none", function()
			local existing = table.concat({
				'local Playthrough = require("../../../DevPackages/Playthrough")',
				"local test, expect = Playthrough.test, Playthrough.expect",
				"return Playthrough.spec(function()",
				'\ttest("add returns a number for two numbers", function() end)',
				"end)",
			}, "\n")
			local plan =
				spec.plan(report(), "tests/unit/shared/MathUtil.spec.luau", "DevPackages/Playthrough", existing)
			expect(names(plan.tests)).never.toContain("add returns a number for two numbers")
			expect(plan.text).toContain(
				'Playthrough")\nlocal MathUtil = require("../../../src/shared/MathUtil")\nlocal test, expect'
			)
			-- Run again on its own result: nothing left to add.
			local again = spec.plan(report(), "tests/unit/shared/MathUtil.spec.luau", "x", plan.text)
			expect(#again.tests).toBe(0)
			expect(again.text).toBeNil()
		end)

		test("a spec it cannot add to safely is refused, not changed", function()
			local testEZ = 'return function()\n\tit("adds", function() end)\nend\n'
			local plan = spec.plan(report(), "tests/unit/MathUtil.spec.luau", "x", testEZ)
			expect(plan.text).toBeNil()
			expect(plan.problem).toContain("is not a Playthrough spec")
		end)
	end)
end)
