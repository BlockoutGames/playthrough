--!strict
-- What `playthrough doctor --runner` checks about a CI runner machine that a job can see from the
-- inside: that it has a desktop session for Studio's windows, and that Rokit is there for the
-- project's tools. Pure, given the system and its environment, so specs check every case.

local runner = {}

-- Whether this process can open windows: Studio cannot run in Windows' session 0, where a runner
-- installed as a service lives.
function runner.session(os: string, env: { [string]: string? }): (boolean, string)
	if os == "windows" then
		local session = env.SESSIONNAME
		if session == nil or session == "Services" then
			return false,
				"no desktop session: the runner runs as a Windows service (session 0), where Studio cannot open; start run.cmd at log on instead (runner/setup.ps1 does)"
		end
		return true, `desktop session ({session})`
	elseif os == "macos" then
		return true, "desktop session (macOS: keep the runner in the signed-in user's session, not a launch daemon)"
	end
	return false, `Roblox Studio does not run on {os}; end-to-end specs need a Windows or macOS runner`
end

return runner
