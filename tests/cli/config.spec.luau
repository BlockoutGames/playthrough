--!strict
local Playthrough = require("../../packages/runtime/src")
local fs = require("@lune/fs")
local config = require("../../packages/cli/src/project/config")
local test, expect = Playthrough.test, Playthrough.expect

local FOLDER = "build/test-config"

local function write(text: string): string
	if not fs.isDir(FOLDER) then
		fs.writeDir(FOLDER)
	end
	local file = `{FOLDER}/playthrough.toml`
	fs.writeFile(file, text)
	return file
end

return Playthrough.spec(function()
	test("a project with no file gets the defaults", function()
		local loaded = config.load()
		expect(loaded.specs).toBe("e2e")
		expect(loaded.workers).toBe(1)
		expect(loaded.builder).toBe("rojo")
	end)

	test("keys in the file replace the defaults", function()
		local loaded = config.load(write('specs = "tests/e2e"\nworkers = 2\n'))
		expect(loaded.specs).toBe("tests/e2e")
		expect(loaded.workers).toBe(2)
		expect(loaded.project).toBe("default.project.json")
	end)

	test("unknown keys, wrong types and bad numbers are refused", function()
		expect(function()
			config.load(write('spec = "e2e"\n'))
		end).toThrow('unknown key "spec"')
		expect(function()
			config.load(write('workers = "2"\n'))
		end).toThrow("workers must be a number")
		expect(function()
			config.load(write("workers = 0\n"))
		end).toThrow("workers must be a whole number")
		expect(function()
			config.load(write("timeout = 0\n"))
		end).toThrow("timeout must be above 0")
		expect(function()
			config.load(write('builder = "make"' .. string.char(10)))
		end).toThrow('builder must be "rojo" or "argon"')
	end)

	test("a named file that does not exist is an error", function()
		expect(function()
			config.load(`{FOLDER}/missing.toml`)
		end).toThrow("does not exist")
	end)
end)
