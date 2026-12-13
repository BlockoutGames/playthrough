--!strict
local Playthrough = require("../../packages/runtime/src")
local runner = require("../../packages/cli/src/studio/runner")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a Windows runner needs a desktop session, not session 0", function()
		local ok, text = runner.session("windows", { SESSIONNAME = "Console" })
		expect(ok).toBe(true)
		expect(text).toContain("Console")
		expect((runner.session("windows", { SESSIONNAME = "RDP-Tcp#3" }))).toBe(true)
		local service, reason = runner.session("windows", { SESSIONNAME = "Services" })
		expect(service).toBe(false)
		expect(reason).toContain("session 0")
		expect((runner.session("windows", {}))).toBe(false)
	end)

	test("macOS passes with advice; Linux cannot run Studio", function()
		expect((runner.session("macos", {}))).toBe(true)
		local ok, reason = runner.session("linux", {})
		expect(ok).toBe(false)
		expect(reason).toContain("Windows or macOS")
	end)
end)
