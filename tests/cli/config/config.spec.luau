--!strict
local Playthrough = require("../../../packages/runtime/src")
local fs = require("@lune/fs")
local config = require("../../../packages/cli/src/config/config")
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
		local loaded = config.load(nil, {})
		expect(loaded.run.specs).toBe("tests/e2e")
		expect(loaded.studio.workers).toBe(1)
		expect(loaded.builder).toBe("rojo")
		expect(loaded.report.folder).toBe(".playthrough")
	end)

	test("settings in the file replace the defaults, section by section", function()
		local loaded = config.load(
			write('builder = "argon"\n[run]\nspecs = "tests/e2e"\n[studio]\nworkers = 2\n[coverage]\nlines = 80\n'),
			{}
		)
		expect(loaded.builder).toBe("argon")
		expect(loaded.run.specs).toBe("tests/e2e")
		expect(loaded.studio.workers).toBe(2)
		expect(loaded.run.timeout).toBe(300)
		expect(loaded.coverage.lines).toBe(80)
		expect(loaded.project).toBe("default.project.json")
		expect(loaded.sources["studio.workers"]).toBe(`{FOLDER}/playthrough.toml`)
	end)

	test("the environment goes over the file", function()
		local loaded = config.load(write("[studio]\nworkers = 2\n"), { PLAYTHROUGH_STUDIO_WORKERS = "3" } :: any)
		expect(loaded.studio.workers).toBe(3)
		expect(loaded.sources["studio.workers"]).toBe("PLAYTHROUGH_STUDIO_WORKERS")
	end)

	test("unknown settings, wrong types, bad numbers and old keys are refused", function()
		expect(function()
			config.load(write("[run]\nspec = 1\n"), {})
		end).toThrow("unknown setting [run] spec")
		expect(function()
			config.load(write('[studio]\nworkers = "2"\n'), {})
		end).toThrow("[studio] workers must be a number")
		expect(function()
			config.load(write("[studio]\nworkers = 0\n"), {})
		end).toThrow("[studio] workers must be at least 1")
		expect(function()
			config.load(write('builder = "make"\n'), {})
		end).toThrow("builder must be one of rojo, argon")
		expect(function()
			config.load(write("timeout = 60\n"), {})
		end).toThrow("timeout moved to [run] timeout")
		expect(function()
			config.load(write("[run\n"), {})
		end).toThrow("is not valid TOML")
	end)

	test("a named file that does not exist is an error", function()
		expect(function()
			config.load(`{FOLDER}/missing.toml`, {})
		end).toThrow("does not exist")
	end)
end)
