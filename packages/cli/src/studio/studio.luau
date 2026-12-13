--!strict
-- Finds Roblox Studio and runs one spec file in it: `--task RunScript` opens the test place,
-- runs the boot script and quits. Studio's window and the test clients' windows are visible
-- while it runs. A run past its timeout is stopped with its whole process tree (the clients
-- are child processes), found by the test place's path in its command line, so no other
-- Studio window is touched.
--
-- The result comes back through Studio's own session log: current Studio builds accept
-- --outputFile but do not write it, while every print of the RunScript session lands in the
-- log under Roblox/logs, whose header repeats the command line (with our unique boot file).

local datetime = require("@lune/datetime")
local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")
local paths = require("../util/paths")

local studio = {}

-- The newest installed Studio, or `configured` / PLAYTHROUGH_STUDIO when set.
function studio.find(configured: string?): string
	local override = configured or process.env.PLAYTHROUGH_STUDIO
	if override then
		if not fs.isFile(override) then
			error(`Roblox Studio is not at {override}`, 0)
		end
		return override
	end
	if process.os == "windows" then
		local localAppData = process.env.LOCALAPPDATA
		local versions = if localAppData then paths.join(localAppData, "Roblox", "Versions") else nil
		local best: string? = nil
		local newest = -math.huge
		if versions and fs.isDir(versions) then
			for _, name in fs.readDir(versions) do
				local candidate = paths.join(versions, name, "RobloxStudioBeta.exe")
				if fs.isFile(candidate) then
					local modified = fs.metadata(candidate).modifiedAt
					local stamp = if modified then modified.unixTimestampMillis else 0
					if stamp > newest then
						newest = stamp
						best = candidate
					end
				end
			end
		end
		if best then
			return best
		end
	elseif process.os == "macos" then
		for _, candidate in
			{
				"/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio",
				"/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudioBeta",
			}
		do
			if fs.isFile(candidate) then
				return candidate
			end
		end
	else
		error("Roblox Studio runs on Windows and macOS only; run Playthrough there", 0)
	end
	error(
		"Roblox Studio was not found; install it, or set studio under [run] in playthrough.toml, or PLAYTHROUGH_STUDIO",
		0
	)
end

-- Ends every Studio process whose command line names `placeFile`, with its children.
local function stopTree(placeFile: string)
	local native = paths.native(placeFile)
	if process.os == "windows" then
		local needle = string.gsub(native, "'", "''")
		local command = "Get-CimInstance Win32_Process -Filter \"Name='RobloxStudioBeta.exe'\" | "
			.. `Where-Object \{ $_.CommandLine -like '*{needle}*' } | `
			.. "ForEach-Object { taskkill /PID $_.ProcessId /T /F | Out-Null }"
		pcall(process.exec, "powershell", { "-NoProfile", "-NonInteractive", "-Command", command })
	else
		local listed = process.exec("pgrep", { "-f", native })
		for pid in string.gmatch(listed.stdout, "%d+") do
			pcall(process.exec, "pkill", { "-TERM", "-P", pid })
			pcall(process.exec, "kill", { "-TERM", pid })
		end
	end
end

-- launchedAt and exitedAt are Unix milliseconds, for the phase timings (boot.timings).
export type Run = { timedOut: boolean, code: number, log: string, launchedAt: number, exitedAt: number }

-- Where Studio writes its session logs.
local function logFolder(): string?
	if process.os == "windows" then
		local localAppData = process.env.LOCALAPPDATA
		return if localAppData then paths.join(localAppData, "Roblox", "logs") else nil
	end
	local home = process.env.HOME
	return if home then paths.join(home, "Library", "Logs", "Roblox") else nil
end

-- The session log of the Studio launched with `bootFile`, written at or after `since`
-- (Unix seconds). Only the first lines are read to match: the header holds the command line.
function studio.sessionLog(bootFile: string, since: number): string?
	local folder = logFolder()
	if not folder or not fs.isDir(folder) then
		return nil
	end
	local needle = paths.native(bootFile)
	for _, name in fs.readDir(folder) do
		if string.find(name, "Studio", 1, true) and string.match(name, "%.log$") then
			local file = paths.join(folder, name)
			local modified = fs.metadata(file).modifiedAt
			if modified and modified.unixTimestamp >= since - 5 then
				local ok, text = pcall(fs.readFile, file)
				if ok and string.find(string.sub(text, 1, 4000), needle, 1, true) then
					return text
				end
			end
		end
	end
	return nil
end

-- A Studio started with studio.launch: `finished` turns true when it quits.
export type Launched = {
	finished: boolean,
	code: number,
	launchedAt: number,
	launched: number, -- Unix seconds, to find its session log
	placeFile: string,
	bootFile: string,
	logFile: string,
	child: any,
}

-- Starts Studio on `placeFile` with `bootFile`, writing its log to `logFile`, without waiting.
function studio.launch(executable: string, placeFile: string, bootFile: string, logFile: string): Launched
	if fs.isFile(logFile) then
		fs.removeFile(logFile)
	end
	local launchedAt = datetime.now().unixTimestampMillis
	local child = process.create(executable, {
		"--task",
		"RunScript",
		"--localPlaceFile",
		paths.native(placeFile),
		"--runScriptFile",
		paths.native(bootFile),
		"--outputFile",
		paths.native(logFile),
		"--quitAfterExecution",
	})
	local launched: Launched = {
		finished = false,
		code = 0,
		launchedAt = launchedAt,
		launched = os.time(),
		placeFile = placeFile,
		bootFile = bootFile,
		logFile = logFile,
		child = child,
	}
	task.spawn(function()
		launched.code = child:status().code
		launched.finished = true
	end)
	return launched
end

-- Stops a launched Studio with its test clients and waits (a few seconds at most) for it to go.
-- Run on one that has quit too: a session Studio ended early can leave its clients open.
function studio.stop(launched: Launched)
	stopTree(launched.placeFile)
	pcall(launched.child.kill, launched.child)
	local grace = os.clock() + 10
	while not launched.finished and os.clock() < grace do
		task.wait(0.1)
	end
end

-- The log of a Studio that has quit.
function studio.log(launched: Launched): string
	local log = if fs.isFile(launched.logFile)
		then fs.readFile(launched.logFile)
		else studio.sessionLog(launched.bootFile, launched.launched)
	return log or ""
end

-- Runs Studio on `placeFile` with `bootFile`, writing its log to `logFile`. Yields until Studio
-- quits or `timeout` seconds pass.
function studio.run(executable: string, placeFile: string, bootFile: string, logFile: string, timeout: number): Run
	local launched = studio.launch(executable, placeFile, bootFile, logFile)
	local deadline = os.clock() + timeout
	while not launched.finished and os.clock() < deadline do
		task.wait(0.1)
	end
	local timedOut = not launched.finished
	if timedOut then
		studio.stop(launched)
	end
	return {
		timedOut = timedOut,
		code = launched.code,
		log = studio.log(launched),
		launchedAt = launched.launchedAt,
		exitedAt = datetime.now().unixTimestampMillis,
	}
end

return studio
