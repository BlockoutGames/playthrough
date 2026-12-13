--!strict
local Playthrough = require("../../../packages/runtime/src")
local serde = require("@lune/serde")
local json = require("../../../packages/cli/src/util/json")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("empty lists are written as [] and empty objects stay {}", function()
		local text = json.encode({ files = { { file = "A.spec.luau", tests = {}, logs = {}, meta = {} } } }, true)
		expect(string.find(text, '"tests": []', 1, true) ~= nil).toBe(true)
		expect(string.find(text, '"logs": []', 1, true) ~= nil).toBe(true)
		expect(string.find(text, '"meta": {}', 1, true) ~= nil).toBe(true)
		expect(serde.decode("json", text).files[1].file).toBe("A.spec.luau")
	end)

	test("text that only looks like a key is left alone", function()
		local text = json.encode({ message = '"tests":{}' })
		expect(serde.decode("json", text).message).toBe('"tests":{}')
	end)
end)
