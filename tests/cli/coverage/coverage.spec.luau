--!strict
local Playthrough = require("../../../packages/runtime/src")
local Protocol = require("../../../packages/runtime/src/Shared/Protocol")
local instrument = require("../../../packages/cli/src/coverage/instrument")
local lcov = require("../../../packages/cli/src/coverage/formats/lcov")
local lexer = require("../../../packages/cli/src/coverage/instrument/lexer")
local luau = require("@lune/luau")
local statements = require("../../../packages/cli/src/coverage/instrument/statements")
local summary = require("../../../packages/cli/src/coverage/summary")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

local function lineCount(text: string): number
	local _, count = string.gsub(text, "\n", "")
	return count
end

-- Instruments `source`, runs it with its own _G, and returns the hits by line and the lines.
local function run(source: string): (Protocol.Hits, { number })
	local result = instrument.apply(source, "file.luau")
	expect(lineCount(result.source)).toBe(lineCount(source))
	local globals = {}
	local chunk = luau.load(result.source, { debugName = "=file.luau", environment = { _G = globals } })
	chunk()
	local counters = globals[Protocol.COVERAGE_GLOBAL] or {}
	return counters["file.luau"] or {}, result.lines
end

local function linesOf(source: string): { number }
	local lines = {}
	for _, statement in statements.find(source) do
		table.insert(lines, statement.line)
	end
	return lines
end

return Playthrough.spec(function()
	describe("lexer", function()
		test("strings and comments are single tokens, never code", function()
			local tokens = lexer.tokenize('local a = "x -- y" -- comment\nlocal b = [==[ ]] ]==] --[[ a\nb ]] c')
			local values = {}
			for _, token in tokens do
				table.insert(values, token.value)
			end
			expect(values).toEqual({ "local", "a", "=", '"x -- y"', "local", "b", "=", "[==[ ]] ]==]", "c", "" })
			expect(tokens[9].line).toBe(3)
		end)

		test("an interpolated string with braces and nested strings is one token", function()
			local tokens = lexer.tokenize("x = `a {f(`b {1}`)} \\{ {'}'}`")
			expect(tokens[3].kind).toBe("string")
			expect(tokens[4].kind).toBe("eof")
		end)

		test("numbers in every form", function()
			for _, number in { "0xFF_FF", "0b1010", "1_000", "3.14", ".5", "1e-3", "2E+10" } do
				local tokens = lexer.tokenize(number)
				expect(tokens[1].kind).toBe("number")
				expect(tokens[1].value).toBe(number)
			end
		end)

		test("an unfinished string is an error", function()
			expect(function()
				lexer.tokenize('local a = "oops')
			end).toThrow("unfinished string")
		end)
	end)

	describe("statements", function()
		test("finds statements inside functions, loops and branches", function()
			local source = table.concat({
				"local x = 1", -- 1
				"local function f(a: number): number", -- 2
				"\tif a > 0 then", -- 3
				"\t\treturn a", -- 4
				"\tend", -- 5
				"\treturn -a", -- 6
				"end", -- 7
				"for i = 1, 3 do x += i end", -- 8
			}, "\n")
			expect(linesOf(source)).toEqual({ 1, 2, 3, 4, 6, 8, 8 })
		end)

		test("type declarations and type functions are not counted", function()
			local source = table.concat({
				"export type Point = { x: number, y: number }", -- 1
				"type Pair<T> = (T, T) -> T", -- 2
				"type function twice(t)", -- 3
				"\treturn t", -- 4
				"end", -- 5
				"local p: Point = { x = 1, y = 2 }", -- 6
			}, "\n")
			expect(linesOf(source)).toEqual({ 6 })
		end)

		test("casts, generics, if-expressions, attributes and continue", function()
			local source = table.concat({
				"local value = (thing :: any) :: number", -- 1
				"local pick = if value > 1 then 'a' elseif value < 0 then 'b' else 'c'", -- 2
				"@native local function g<T>(list: { T }, ...: T): (T, number)", -- 3
				"\tfor _, item in list do", -- 4
				"\t\tif not item then continue end", -- 5
				"\tend", -- 6
				"\treturn list[1], #list", -- 7
				"end", -- 8
				"local continue = 1", -- 9
				"continue += 1", -- 10
				"obj:method 'text'", -- 11
			}, "\n")
			expect(linesOf(source)).toEqual({ 1, 2, 3, 4, 5, 5, 7, 9, 10, 11 })
		end)

		test("a syntax error names its line", function()
			expect(function()
				statements.find("local a = 1\nlocal = 2")
			end).toThrow("line 2: expected a name")
		end)
	end)

	describe("instrument", function()
		test("an ignore comment leaves its line, the next line or a block out of the lines", function()
			local _, lines = run(table.concat({
				"local x = 1", -- 1
				"if x > 5 then", -- 2
				"\tx = 0 -- playthrough: ignore -- never above 5", -- 3
				"end", -- 4
				"-- playthrough: ignore -- the guard below never trips", -- 5
				"", -- 6
				"x += 1", -- 7
				"-- playthrough: ignore start", -- 8
				"x += 2", -- 9
				"x += 3", -- 10
				"-- playthrough: ignore end", -- 11
				"return x", -- 12
			}, "\n"))
			expect(lines).toEqual({ 1, 2, 12 })
		end)

		test("counts each line as often as it runs, and keeps every line number", function()
			local hits, lines = run(table.concat({
				"local total = 0", -- 1
				"for i = 1, 3 do", -- 2
				"\ttotal += i", -- 3
				"end", -- 4
				"if total > 100 then", -- 5
				"\ttotal = 0", -- 6
				"end", -- 7
				"return total", -- 8
			}, "\n"))
			expect(lines).toEqual({ 1, 2, 3, 5, 6, 8 })
			expect(hits[1]).toBe(1)
			expect(hits[3]).toBe(3)
			expect(hits[6]).toBeNil()
			expect(hits[8]).toBe(1)
		end)

		test("counts each function's calls, one-liners and empty bodies included", function()
			local source = table.concat({
				"local M = {}", -- 1
				"function M.get() return 1 end", -- 2
				"local function never() end", -- 3
				"local twice = function(x: number): number", -- 4
				"\treturn x", -- 5
				"end", -- 6
				"function M:method() end", -- 7
				"M.get()", -- 8
				"twice(1) twice(2)", -- 9
				"return M", -- 10
			}, "\n")
			local hits = run(source)
			expect(instrument.apply(source, "file.luau").functions).toEqual({
				{ name = "M.get", line = 2 },
				{ name = "never", line = 3 },
				{ name = "<anonymous>", line = 4 },
				{ name = "M:method", line = 7 },
			})
			expect(hits[-1]).toBe(1)
			expect(hits[-2]).toBeNil()
			expect(hits[-3]).toBe(2)
			expect(hits[-4]).toBeNil()
		end)

		test("a type function is not a function of the program", function()
			local result = instrument.apply("type function f(t) return t end\nlocal function g() end", "file.luau")
			expect(result.functions).toEqual({ { name = "g", line = 2 } })
		end)

		test("counts each arm of an if, empty arms and the implicit else included", function()
			local source = table.concat({
				"local function sign(n: number): string", -- 1
				"\tif n > 0 then return '+' elseif n < 0 then return '-' else return '0' end", -- 2
				"end", -- 3
				"local function touch(flag: boolean)", -- 4
				"\tif flag then end", -- 5
				"\tif flag then", -- 6
				"\t\tif not flag then end", -- 7
				"\tend", -- 8
				"end", -- 9
				"sign(1) sign(2) sign(0)", -- 10
				"touch(true) touch(false)", -- 11
			}, "\n")
			local result = instrument.apply(source, "file.luau")
			expect(#result.functions).toBe(2)
			expect(result.branches).toEqual({
				{ line = 2, block = 1, arm = 0 },
				{ line = 2, block = 1, arm = 1 },
				{ line = 2, block = 1, arm = 2 },
				{ line = 5, block = 2, arm = 0 },
				{ line = 5, block = 2, arm = 1 },
				{ line = 6, block = 3, arm = 0 },
				{ line = 7, block = 4, arm = 0 },
				{ line = 7, block = 4, arm = 1 },
				{ line = 6, block = 3, arm = 1 },
			})
			local hits = run(source)
			local taken = {}
			for index = 1, #result.branches do
				table.insert(taken, hits[-(2 + index)] or 0)
			end
			expect(taken).toEqual({ 2, 0, 1, 1, 1, 1, 0, 1, 1 })
		end)

		test("a traceback still points at the original line", function()
			local result = instrument.apply("local a = 1\n\nerror('third')", "file.luau")
			local chunk = luau.load(result.source, { debugName = "=file.luau", environment = { _G = {} } })
			expect(chunk).toThrow("file.luau:3: third")
		end)

		test("the global form compiles where the local one runs out of locals", function()
			local names = {}
			for index = 1, 200 do
				table.insert(names, `local v{index} = tostring({index})`)
			end
			local source = table.concat(names, "\n")
			local result, problem = instrument.safe(source, "many.luau", luau.compile)
			expect(problem).toBeNil()
			local declared = string.find(result.source, "local __PT", 1, true)
			expect(declared).toBeNil()
			expect(#result.lines).toBe(200)
		end)

		test("a file that is not valid Luau comes back unchanged with the reason", function()
			local result, problem = instrument.safe("local = 1", "bad.luau", luau.compile)
			expect(result.source).toBe("local = 1")
			expect(problem).toContain("line 1")
		end)
	end)

	describe("summary and reports", function()
		local function built()
			return summary.build({ ["src/A.luau"] = { 1, 2, 3, 5, 9 }, ["src/B.luau"] = { 1 } }, {
				["src/A.luau"] = { [1] = 4, [5] = 1 },
			})
		end

		test("totals and per-file percentages; a file never loaded is not covered", function()
			local result = built()
			expect(result.total).toBe(6)
			expect(result.covered).toBe(2)
			expect(result.files[1].missed).toEqual({ 2, 3, 9 })
			expect(result.files[2].percent).toBe(0)
		end)

		test("missed lines read as ranges over statement lines", function()
			expect(summary.ranges({ 2, 3, 9 }, { 1, 2, 3, 5, 9 })).toBe("2-3, 9")
			expect(summary.ranges({ 3, 5 }, { 3, 5, 7 })).toBe("3-5")
		end)

		test("spec files and packages are never measured", function()
			expect(summary.measures("src/Shop.luau", { "src" })).toBe(true)
			expect(summary.measures("src/Shop.spec.luau", { "src" })).toBe(false)
			expect(summary.measures("src/Shop.e2e.luau", { "src" })).toBe(false)
			expect(summary.measures("Packages/_Index/x/init.luau", { "." })).toBe(false)
			expect(summary.measures("lib/Shop.luau", { "src" })).toBe(false)
			expect(summary.measures("src/readme.md", { "src" })).toBe(false)
		end)

		test("lcov lists every statement line with its count", function()
			local text = lcov.write(built())
			expect(text).toContain("SF:src/A.luau\nDA:1,4\nDA:2,0\nDA:3,0\nDA:5,1\nDA:9,0\nLF:5\nLH:2\nend_of_record")
		end)

		test("functions called, in the totals, the table, the summary and lcov", function()
			local result = summary.build({ ["src/A.luau"] = { 1, 2 } }, { ["src/A.luau"] = { [1] = 1, [-1] = 3 } }, {
				["src/A.luau"] = { { name = "get", line = 1 }, { name = "<anonymous>", line = 2 } },
			})
			expect(result.functionsCovered).toBe(1)
			expect(result.functionsTotal).toBe(2)
			expect(result.files[1].functions[2].calls).toBe(0)
			expect(summary.table(result)).toContain("1/2")
			expect(summary.markdown(result)).toContain("1/2 functions")
			expect(lcov.write(result)).toContain(
				"FN:1,get:1\nFN:2,<anonymous>:2\nFNDA:3,get:1\nFNDA:0,<anonymous>:2\nFNF:2\nFNH:1\nDA:1,1"
			)
		end)

		test("branches taken, in the totals, the table, the summary and lcov", function()
			local result = summary.build(
				{ ["src/A.luau"] = { 1, 4 } },
				{ ["src/A.luau"] = { [1] = 2, [-1] = 1, [-2] = 2 } },
				{ ["src/A.luau"] = { { name = "f", line = 1 } } },
				{
					["src/A.luau"] = {
						{ line = 1, block = 1, arm = 0 },
						{ line = 1, block = 1, arm = 1 },
						{ line = 4, block = 2, arm = 0 },
						{ line = 4, block = 2, arm = 1 },
					},
				}
			)
			expect(result.branchesCovered).toBe(1)
			expect(result.branchesTotal).toBe(4)
			expect(summary.table(result)).toContain("1/4")
			expect(summary.markdown(result)).toContain("1/1 functions, 1/4 branches")
			-- Line 4 never ran: its arms are "-", not 0.
			expect(lcov.write(result)).toContain(
				"BRDA:1,1,0,2\nBRDA:1,1,1,0\nBRDA:4,2,0,-\nBRDA:4,2,1,-\nBRF:4\nBRH:1\nDA:1,2"
			)
		end)

		test("coverage survives the trip through Roblox's JSON and merges", function()
			local merged: Protocol.Coverage = {}
			Protocol.mergeCoverage(merged, Protocol.encodeCoverage({ ["a.luau"] = { [3] = 2, [10] = 1, [-1] = 4 } }))
			Protocol.mergeCoverage(
				merged,
				Protocol.encodeCoverage({ ["a.luau"] = { [3] = 5 }, ["b.luau"] = { [1] = 1 } })
			)
			expect(merged).toEqual({ ["a.luau"] = { [3] = 7, [10] = 1, [-1] = 4 }, ["b.luau"] = { [1] = 1 } })
		end)
	end)

	test("and, or and if-expressions count each arm and keep every value", function()
		local source = table.concat({
			"local function f(a, b, c)",
			"\tlocal x = a and b or c",
			"\tlocal y = if a then 1 elseif b then 2 else 3",
			"\treturn x, y, (not a and b) or 'z'",
			"end",
			"return { f(1, 2, 3), f(nil, false, 3), f(nil, 'q', nil) }",
		}, "\n")
		local result = instrument.apply(source, "expr.luau")
		local globals: any = {}
		local values = luau.load(result.source, { environment = { _G = globals } })()
		-- The values are what the code gives without coverage.
		local plain = luau.load(source)()
		expect(#values).toBe(#plain)
		for index in plain do
			expect(values[index]).toBe(plain[index])
		end
		local hits = globals[Protocol.COVERAGE_GLOBAL]["expr.luau"]
		local counts = {}
		for index, branch in result.branches do
			table.insert(counts, `{branch.line}:{branch.block}:{branch.arm}={hits[-(#result.functions + index)] or 0}`)
		end
		expect(counts).toEqual({
			"2:1:0=1", -- a and b: b ran once
			"2:1:1=2", -- a was falsy twice
			"2:2:0=2", -- ... or c: c ran twice
			"2:2:1=1", -- a and b was truthy once
			"3:3:0=1",
			"3:3:1=1",
			"3:3:2=1",
			"4:4:0=2",
			"4:4:1=1",
			"4:5:0=2",
			"4:5:1=1",
		})
	end)
end)
