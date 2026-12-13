--!strict
local Playthrough = require("../../packages/runtime/src")
local serde = require("@lune/serde")
local server = require("../../packages/cli/src/studio/server")
local test, expect = Playthrough.test, Playthrough.expect

local settings: any = {
	project = "fixtures/demo/default.project.json",
	builder = "rojo",
	specs = "fixtures/demo/e2e",
	runtime = "packages/runtime/src",
}

local function call(handle: any, method: string, path: string, body: string?): (number, any)
	local response = handle({ method = method, path = path, body = body })
	return response.status, serde.decode("json", response.body)
end

local function find(node: any, name: string): any
	for _, child in node.children do
		if child.name == name then
			return child
		end
	end
	return nil
end

return Playthrough.spec(function()
	local received: { any } = {}
	local handle = server.handler(settings, {
		version = "1.2.3",
		onResult = function(result)
			table.insert(received, result)
		end,
	})

	test("info and the spec files", function()
		local status, info = call(handle, "GET", "/api/info")
		expect(status).toBe(200)
		expect(info).toEqual({ name = "playthrough", version = "1.2.3", project = settings.project })
		local _, specs = call(handle, "GET", "/api/specs")
		expect(specs).toContainEqual({
			file = "fixtures/demo/e2e/Shop.e2e.luau",
			path = { "fixtures", "demo", "e2e", "Shop.e2e" },
		})
	end)

	test("the harness: the specs and the runtime under Root, and the three scripts", function()
		local status, harness = call(handle, "GET", "/api/harness")
		expect(status).toBe(200)
		expect(harness.folder.name).toBe("Playthrough")
		local root = find(harness.folder, "Root")
		local e2e = find(find(find(root, "fixtures"), "demo"), "e2e")
		local shop = find(e2e, "Shop.e2e")
		expect(shop.className).toBe("ModuleScript")
		expect(shop.source).toContain("Playthrough.spec")
		expect(find(harness.folder, "DataStores").source).toContain("dataStores()")
		expect(harness.server.className).toBe("Script")
		expect(harness.server.source).toContain("runServer")
		expect(harness.client.className).toBe("LocalScript")
	end)

	test("a result is handed on; anything else is refused", function()
		local result = { file = "e2e/Shop.e2e.luau", tests = {}, logs = {}, seconds = 1 }
		expect((call(handle, "POST", "/api/results", serde.encode("json", result)))).toBe(200)
		expect(received[#received].file).toBe("e2e/Shop.e2e.luau")
		expect((call(handle, "POST", "/api/results", "{}"))).toBe(400)
		expect((call(handle, "POST", "/api/results", "not json"))).toBe(500)
		local status, body = call(handle, "GET", "/nope")
		expect(status).toBe(404)
		expect(body.error).toContain("GET /nope")
	end)
end)
