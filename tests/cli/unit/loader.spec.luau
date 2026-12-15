--!strict
local Playthrough = require("../../../packages/runtime/src")
local fs = require("@lune/fs")
local loader = require("../../../packages/cli/src/unit/loader")
local test, expect = Playthrough.test, Playthrough.expect

-- A small project on disk, rebuilt before each test.
local ROOT = "build/loader-fixture"

local FILES: { [string]: string } = {
	["src/Shop/init.luau"] = 'return { price = require("@self/Price").price, sibling = require("./Other").name }',
	["src/Shop/Price.luau"] = "return { price = 10 }",
	["src/Boot/init.server.luau"] = 'return { price = require("@self/Price").price, sibling = require("./Other").name }',
	["src/Boot/Price.luau"] = "return { price = 20 }",
	["src/Other.luau"] = 'return { name = "other" }',
	["src/Counter.luau"] = "local count = 0\nreturn function() count += 1 return count end",
	["src/Uses.luau"] = 'local a = require("./Counter")\nlocal b = require("./Counter")\nreturn a == b',
	["src/Cycle.luau"] = 'return require("./CycleBack")',
	["src/CycleBack.luau"] = 'return require("./Cycle")',
	["src/Aliased.luau"] = 'return require("@game/Thing")',
	["src/Global.luau"] = "_G.seen = (_G.seen or 0) + 1\nreturn _G.seen",
	["src/Lune.luau"] = 'return require("@lune/serde").encode("json", { 1 })',
	["src/Clock.luau"] = "return { task = task, os = os, length = Vector3.new(3, 4, 0).Magnitude }",
	["DevPackages/Playthrough.lua"] = 'return require(script.Parent._Index["x"]["playthrough"])',
	["tests/Uses.spec.luau"] = 'return require("../DevPackages/Playthrough").marker',
	-- Aliases: tests/.luaurc names @src and @Runtime; the deeper .luaurc names @src again.
	["tests/.luaurc"] = '{ "aliases": { "src": "../src", "Runtime": "../DevPackages/Playthrough" } }',
	["tests/deep/.luaurc"] = '{ "aliases": { "src": "../../src/Shop" } }',
	["tests/Alias.spec.luau"] = 'return { require("@src/Other").name, require("@runtime").marker }',
	["tests/deep/Near.spec.luau"] = 'return require("@src/Price").price',
}

local function make(): any
	if fs.isDir(ROOT) then
		fs.removeDir(ROOT)
	end
	for path, source in FILES do
		local file = `{ROOT}/{path}`
		local folder = string.match(file, "^(.*)/[^/]*$") :: string
		fs.writeDir(folder)
		fs.writeFile(file, source)
	end
	return loader.new({
		runtime = `{ROOT}/DevPackages/Playthrough`,
		runtimeFiles = {
			["init.luau"] = 'return { marker = require("@self/Shared/Marker") }',
			["Shared/Marker.luau"] = 'return "built-in"',
			["Shared/Clock.luau"] = "return task",
		},
		globals = {},
		timers = function()
			return { task = "fake task", os = "fake os" }
		end,
	})
end

return Playthrough.spec(function()
	test(
		"an init module, or Rojo's init.server script, reaches its children with @self and its siblings with ./",
		function()
			local shop = make().require(`{ROOT}/src/Shop/init.luau`)
			expect(shop.price).toBe(10)
			expect(shop.sibling).toBe("other")
			local boot = make().require(`{ROOT}/src/Boot/init.server.luau`)
			expect(boot.price).toBe(20)
			expect(boot.sibling).toBe("other")
		end
	)

	test("a module loads once and is shared", function()
		expect(make().require(`{ROOT}/src/Uses.luau`)).toBe(true)
	end)

	test("the runtime's path loads the built-in runtime, not Wally's link file", function()
		expect(make().require(`{ROOT}/tests/Uses.spec.luau`)).toBe("built-in")
	end)

	test("an alias comes from the nearest .luaurc that names it, any case, from its folder", function()
		local modules = make()
		expect(modules.require(`{ROOT}/tests/Alias.spec.luau`)).toEqual({ "other", "built-in" })
		expect(modules.require(`{ROOT}/tests/deep/Near.spec.luau`)).toBe(10)
	end)

	test("every module shares one _G, and @lune libraries load", function()
		local modules = make()
		expect(modules.require(`{ROOT}/src/Global.luau`)).toBe(1)
		expect(modules.require(`{ROOT}/src/Lune.luau`)).toBe("[1]")
	end)

	test("a cycle, an unknown alias and a missing file are named", function()
		local modules = make()
		expect(function()
			modules.require(`{ROOT}/src/Cycle.luau`)
		end).toThrow("requires itself through a cycle")
		expect(function()
			modules.require(`{ROOT}/src/Aliased.luau`)
		end).toThrow('cannot require "@game/Thing"')
		expect(function()
			modules.require(`{ROOT}/src/Missing.luau`)
		end).toThrow("no file at")
	end)

	test("modules get Roblox's datatypes and the timers' task and os; the runtime keeps the real ones", function()
		local modules = make()
		local clock = modules.require(`{ROOT}/src/Clock.luau`)
		expect(clock.task).toBe("fake task")
		expect(clock.os).toBe("fake os")
		expect(clock.length).toBe(5)
		expect(modules.require(`{ROOT}/DevPackages/Playthrough/Shared/Clock.luau`)).toBe(require("@lune/task"))
	end)

	test("a replaced source is loaded in place of the file", function()
		local modules = loader.new({
			runtime = "DevPackages/Playthrough",
			replace = { [`{ROOT}/src/Other.luau`] = 'return { name = "replaced" }' },
		})
		make()
		expect(modules.require(`{ROOT}/src/Other.luau`).name).toBe("replaced")
	end)

	test("hands a spec the replaced source to load itself, or the file's", function()
		local globals = {}
		loader.new({
			runtime = "DevPackages/Playthrough",
			replace = { [`{ROOT}/src/Other.luau`] = "return 1" },
			globals = globals,
		})
		make()
		local read = globals.__PT_SOURCE
		expect(read(`{ROOT}/src/Other.luau`)).toBe("return 1")
		expect(read(`{ROOT}/src/./Counter.luau`)).toBe(fs.readFile(`{ROOT}/src/Counter.luau`))
		expect(function()
			read(`{ROOT}/src/Missing.luau`)
		end).toThrow("no file at")
	end)
end)
