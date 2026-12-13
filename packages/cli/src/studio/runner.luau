--!strict
-- What `playthrough doctor --runner` checks about a CI runner machine that a job can see from the
-- inside: that it has a desktop session for Studio's windows, and that Rokit is there for the
-- project's tools. Pure, given the system and its environment, so specs check every case.

local runner = {}

-- Whether this process can open windows: Studio cannot run in Windows' session 0, where a runner
-- installed as a service lives, nor outside a Mac's desktop session (`manager` is what
-- `launchctl managername` prints: Aqua in the desktop, System or Background in a daemon or SSH).
function runner.session(os: string, env: { [string]: string? }, manager: string?): (boolean, string)
	if os == "windows" then
		local session = env.SESSIONNAME
		if session == nil or session == "Services" then
			return false,
				"no desktop session: the runner runs as a Windows service (session 0), where Studio cannot open; start the runner from a scheduled task at log on instead (the Playthrough runner kit's setup.ps1 does)"
		end
		return true, `desktop session ({session})`
	elseif os == "macos" then
		if manager == "Aqua" then
			return true, "desktop session (Aqua)"
		end
		return false,
			`no desktop session ({manager or "unknown"}): the runner runs as a launch daemon or over SSH, where Studio cannot open; start it from a LaunchAgent in the signed-in user's session instead (the Playthrough runner kit's setup.sh does)`
	end
	return false, `Roblox Studio does not run on {os}; end-to-end specs need a Windows or macOS runner`
end

return runner
