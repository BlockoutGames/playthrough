--!strict
local Playthrough = require("../../packages/runtime/src")
local options = require("../../packages/cli/src/project/options")
local test, expect = Playthrough.test, Playthrough.expect

local function load(decoded: any, env: any?): ({ [string]: any }, { [string]: string })
	local settings = options.defaults()
	local sources = {}
	options.apply(decoded, "playthrough.toml", settings, sources)
	options.applyEnv(env or {}, settings, sources)
	return settings, sources
end

local function failure(decoded: any, env: any?): string
	local ok, problem = pcall(load, decoded, env)
	expect(ok).toBe(false)
	return tostring(problem)
end

return Playthrough.spec(function()
	test("the defaults fill every section", function()
		local settings = options.defaults()
		expect(settings.project).toBe("default.project.json")
		expect(settings.run.workers).toBe(1)
		expect(settings.unit.specs).toBe("tests")
		expect(settings.coverage.include).toEqual({ "src" })
		expect(settings.report.folder).toBe(".playthrough")
		expect(settings.terminal.reporter).toBe("list")
		expect(settings.run.studio).toBe(nil)
	end)

	test("the defaults are copies, never shared", function()
		options.defaults().coverage.include[1] = "changed"
		expect(options.defaults().coverage.include).toEqual({ "src" })
	end)

	test("sections and top-level keys are applied and their source kept", function()
		local settings, sources = load({ builder = "argon", run = { workers = 3, order = "random" } })
		expect(settings.builder).toBe("argon")
		expect(settings.run.workers).toBe(3)
		expect(settings.run.order).toBe("random")
		expect(settings.run.timeout).toBe(300)
		expect(sources["run.workers"]).toBe("playthrough.toml")
		expect(sources["run.timeout"]).toBe(nil)
	end)

	test("bad values say which setting and why", function()
		expect(failure({ run = { workers = 0 } })).toContain("[run] workers must be at least 1")
		expect(failure({ run = { workers = 1.5 } })).toContain("whole number")
		expect(failure({ terminal = { reporter = "fancy" } })).toContain("must be one of list, dots")
		expect(failure({ coverage = { formats = { "pdf" } } })).toContain("can only hold html")
		expect(failure({ coverage = { watermarks = { 90, 10 } } })).toContain("low then high")
		expect(failure({ run = { colour = 1 } })).toContain("unknown setting [run] colour")
		expect(failure({ nonsense = true })).toContain("unknown setting nonsense")
	end)

	test("keys from before the sections point to where they went", function()
		expect(failure({ timeout = 60 })).toContain("timeout moved to [run] timeout")
		expect(failure({ coverage = { "src" } })).toContain("put this under [coverage] include")
		expect(failure({ report = "out" })).toContain("[report] folder")
	end)

	test("the environment overrides the file", function()
		local settings, sources = load({ run = { workers = 2 } }, {
			PLAYTHROUGH_RUN_WORKERS = "4",
			PLAYTHROUGH_RUN_MAX_FAILURES = "3",
			PLAYTHROUGH_CI_FORBID_ONLY = "false",
			PLAYTHROUGH_COVERAGE_INCLUDE = "src, lib",
			PLAYTHROUGH_BUILDER = "argon",
		})
		expect(settings.run.workers).toBe(4)
		expect(settings.run.maxFailures).toBe(3)
		expect(settings.ci.forbidOnly).toBe(false)
		expect(settings.coverage.include).toEqual({ "src", "lib" })
		expect(settings.builder).toBe("argon")
		expect(sources["run.workers"]).toBe("PLAYTHROUGH_RUN_WORKERS")
		expect(failure({}, { PLAYTHROUGH_RUN_WORKERS = "many" })).toContain("PLAYTHROUGH_RUN_WORKERS must be a number")
	end)

	test("environment names are snake case", function()
		expect(options.envName("run", "maxFailures")).toBe("PLAYTHROUGH_RUN_MAX_FAILURES")
		expect(options.envName("", "project")).toBe("PLAYTHROUGH_PROJECT")
	end)

	test("the schema has a section object per section, closed to unknown keys", function()
		local schema = options.schema()
		expect(schema.additionalProperties).toBe(false)
		expect(schema.properties.run.additionalProperties).toBe(false)
		expect(schema.properties.run.properties.workers.type).toBe("integer")
		expect(schema.properties.terminal.properties.reporter.enum).toEqual({ "list", "dots", "summary", "quiet" })
		expect(schema.properties.builder.default).toBe("rojo")
	end)
end)
