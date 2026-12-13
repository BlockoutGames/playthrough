--!strict
local Playthrough = require("../../../packages/runtime/src")
local args = require("../../../packages/cli/src/util/args")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a command, filters and flags in any order", function()
		local parsed = args.parse({ "run", "shop", "--workers", "2", "hud", "--keep", "--grep=buys" })
		expect(parsed.command).toBe("run")
		expect(parsed.positional).toEqual({ "shop", "hud" })
		expect(parsed.flags).toEqual({ workers = "2", keep = true, grep = "buys" })
	end)

	test("short forms and the lune run separator", function()
		expect(args.parse({ "-h" }).flags.help).toBe(true)
		expect(args.parse({ "-v" }).flags.version).toBe(true)
		expect(args.parse({ "--", "run" }).command).toBe("run")
	end)

	test("unknown flags, missing values and values on switches are refused", function()
		expect(function()
			args.parse({ "run", "--wokers", "2" })
		end).toThrow("unknown option --wokers")
		expect(function()
			args.parse({ "run", "--grep" })
		end).toThrow("--grep needs a value")
		expect(function()
			args.parse({ "run", "--keep=yes" })
		end).toThrow("--keep does not take a value")
	end)

	test("integer reads a bounded whole number or the default", function()
		expect(args.integer(args.parse({ "run" }), "workers", 3, 1, 8)).toBe(3)
		expect(args.integer(args.parse({ "run", "--workers", "4" }), "workers", 1, 1, 8)).toBe(4)
		for _, bad in { "0", "9", "2.5", "two" } do
			expect(function()
				args.integer(args.parse({ "run", "--workers", bad }), "workers", 1, 1, 8)
			end).toThrow("--workers must be a whole number from 1 to 8")
		end
	end)

	test("text reads a valued flag only", function()
		local parsed = args.parse({ "run", "--junit", "out.xml", "--keep" })
		expect(args.text(parsed, "junit")).toBe("out.xml")
		expect(args.text(parsed, "keep")).toBeNil()
		expect(args.text(parsed, "json")).toBeNil()
	end)
end)
