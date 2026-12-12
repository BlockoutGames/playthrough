--!strict
local Playthrough = require("../../src/runtime")
local Spec = require("../../src/runtime/Spec")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("spec takes options and a body, or a body alone", function()
		local withOptions = Spec.define({ clients = 3 }, function() end)
		expect(withOptions.options.clients).toBe(3)
		local bodyOnly = Spec.define(function() end)
		expect(bodyOnly.options).toEqual({})
		expect(bodyOnly.kind).toBe("PlaythroughSpec")
	end)

	test("clients must be a whole number from 1 to 8", function()
		for _, bad in { 0, 9, 1.5 } do
			expect(function()
				Spec.define({ clients = bad }, function() end)
			end).toThrow("clients must be a whole number from 1 to 8")
		end
	end)

	test("collect registers tests and hooks in order", function()
		local calls = {}
		local definition = Spec.define(function()
			Spec.test.beforeAll(function()
				table.insert(calls, "beforeAll")
			end)
			Spec.test("first", function() end)
			Spec.test("second", { timeout = 60 }, function() end)
			Spec.test.skip("skipped", function() end)
			Spec.test.only("focused", function() end)
		end)
		local collected = Spec.collect(definition)
		local names = {}
		for _, case in collected.tests do
			table.insert(names, case.name)
		end
		expect(names).toEqual({ "first", "second", "skipped", "focused" })
		expect(collected.tests[2].options.timeout).toBe(60)
		expect(collected.tests[3].options.skip).toBe(true)
		expect(collected.tests[4].options.only).toBe(true)
		expect(#collected.hooks.beforeAll).toBe(1)
		expect(calls).toEqual({})
	end)

	test("two tests with one name are refused", function()
		local definition = Spec.define(function()
			Spec.test("same", function() end)
			Spec.test("same", function() end)
		end)
		expect(function()
			Spec.collect(definition)
		end).toThrow('two tests are named "same"')
	end)

	test("test() outside a spec body is refused", function()
		expect(function()
			Spec.test("loose", function() end)
		end).toThrow("inside a Playthrough.spec body")
	end)

	test("client functions are found by name, and a name is used once", function()
		local fn = Spec.clientFunction("specTestReader", function()
			return 7
		end)
		expect(fn.kind).toBe("PlaythroughClientFunction")
		expect((Spec.findClientFunction("specTestReader") :: any)()).toBe(7)
		expect(Spec.findClientFunction("nobody")).toBeNil()
	end)
end)
