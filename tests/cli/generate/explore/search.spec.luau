--!strict
-- New arguments from ones that ran: constants from the source, and values one change away.
local Playthrough = require("../../../../packages/runtime/src")
local search = require("../../../../packages/cli/src/generate/explore/search")
local test, expect = Playthrough.test, Playthrough.expect

local NONE: search.Constants = { numbers = {}, strings = {}, exact = {} }

return Playthrough.spec(function()
	test(
		"constants are the source's numbers with their neighbours, smallest first, its short strings and field names",
		function()
			local found = search.constants(
				"if level > 10 then return \"max\" elseif kind == 'gold-coin' then return 0x10 end\n"
					.. 'local _ = "has space", "'
					.. string.rep("x", 25)
					.. '", 1e10, 10, "max", [[long]], `{level}`, { cap = level, cap = level }'
			)
			expect(found.numbers).toEqual({ 9, 10, 11, 15, 16, 17 })
			-- Punctuation and spaces first; a table's field names are strings too.
			expect(found.strings).toEqual({ "gold-coin", "has space", "max", "cap" })
		end
	)

	test("constants keep the first sixteen of each", function()
		local parts = {}
		for index = 1, 30 do
			table.insert(parts, `"s{index}", {index * 10}`)
		end
		local found = search.constants(`return \{ {table.concat(parts, ", ")} \}`)
		expect(#found.numbers).toBe(16)
		expect(found.numbers[1]).toBe(9)
		expect(#found.strings).toBe(16)
		expect(found.strings[16]).toBe("s16")
	end)

	test("value reads an argument's code when it is plain data", function()
		local plain, value = search.value('{ name = "a", tags = { 1, 2 } }')
		expect(plain).toBe(true)
		expect(value).toEqual({ name = "a", tags = { 1, 2 } })
		expect(select(2, search.value('string.rep("a", 3)'))).toBe("aaa")
		expect({ search.value("function() end") }).toEqual({ false })
		expect({ search.value("Shop.new()") }).toEqual({ false })
	end)

	test("a number changes to zero, its neighbours, its negation, its double and the constants", function()
		expect(search.variants(5, { numbers = { 0, 10 }, strings = {}, exact = {} })).toEqual({ 0, 6, 4, -5, 10 })
		expect(search.variants(math.huge, NONE)).toEqual({ 0, -math.huge })
	end)

	test("a string becomes empty, a constant, or itself and a constant or a character; a boolean flips", function()
		local found = search.variants("hello", { numbers = {}, strings = { "max", "hello" }, exact = {} })
		expect({ table.unpack(found, 1, 6) }).toEqual({ "", "max", "hellomax", "hellohello", "hello ", "hello\n" })
		expect(found).toContain('hello"')
		expect(search.variants(true, NONE)).toEqual({ false })
	end)

	test(
		"a table loses its last element, repeats its first, drops a field, or changes one; an empty one gains one",
		function()
			expect(search.variants({ 1, 2 }, NONE)).toEqual({
				{},
				{ 1 },
				{ 1, 2, 1 },
				{ 0, 2 }, -- the elements take turns
				{ 1, 0 },
				{ 2, 2 },
				{ 1, 3 },
				{ -1, 2 },
				{ 1, 1 },
				{ 1, -2 },
				{ 1, 4 },
			})
			expect(search.variants({ on = true }, NONE)).toEqual({ {}, { on = false } })
			expect(search.variants({}, NONE)).toEqual({ { 1 }, { "text" }, { text = 1 } } :: { any })
			-- An empty one also becomes a map keyed by each of the source's words.
			local words = { numbers = {}, strings = { "a-b", "tests", "logs" }, exact = {} }
			expect(search.variants({}, words)).toEqual(
				{ { 1 }, { "text" }, { text = 1 }, { tests = {} }, { logs = {} } } :: { any }
			)
		end
	)

	test("tables deeper than three levels, and objects, are left as they are", function()
		expect(search.variants({ { { { 1 } } } }, NONE)).toEqual({
			{},
			{ { { { 1 } } }, { { { 1 } } } },
			{ {} },
			{ { { { 1 } }, { { 1 } } } },
			{ { {} } },
			{ { { { 1 }, { 1 } } } },
		})
		expect(search.variants(setmetatable({ 1 }, {}), NONE)).toEqual({})
		expect(search.variants({ { { {} } } }, NONE)).never.toContainEqual({ { { { 1 } } } }) -- five deep
	end)
end)
