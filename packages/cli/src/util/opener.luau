--!strict
-- Opens things outside Playthrough: a file with the system's default app (the HTML report), or a
-- project file at a line in the code editor.

local process = require("@lune/process")

local opener = {}

-- The program and arguments that open a file with the system's default app.
function opener.command(file: string): (string, { string })
	if process.os == "windows" then
		-- Unlike `start`, this takes the path as one argument, spaces and all.
		return "rundll32", { "url.dll,FileProtocolHandler", file }
	elseif process.os == "macos" then
		return "open", { file }
	end
	return "xdg-open", { file }
end

function opener.file(file: string): (boolean, string?)
	local program, arguments = opener.command(file)
	local ok, result = pcall(process.exec, program, arguments)
	if not ok then
		return false, tostring(result)
	end
	return true, nil
end

-- The editor command: PLAYTHROUGH_EDITOR (code, cursor, codium...), or VS Code's `code`. Each of
-- these takes `-g file:line`.
function opener.editor(): string
	local chosen = process.env.PLAYTHROUGH_EDITOR
	return if chosen and chosen ~= "" then chosen else "code"
end

-- Opens `file` (absolute) at `line` in the editor. The path must already be checked as plain
-- (server.safePath): on Windows the editor is a .cmd script, which only a shell can start.
function opener.atLine(file: string, line: number?): (boolean, string?)
	local target = if line then `{file}:{line}` else file
	local ok, result = pcall(process.exec, opener.editor(), { "-g", target }, { shell = process.os == "windows" })
	if not ok then
		return false, `could not start {opener.editor()}: {result} (set PLAYTHROUGH_EDITOR to your editor's command)`
	end
	if not result.ok then
		return false, `{opener.editor()} exited with {result.code}: {result.stderr}`
	end
	return true, nil
end

-- Opens the report when a run ends, as [report] open asks: "always", "on-failure" (when
-- `failed`), or "never". Never inside CI, where there is no one to look at it.
function opener.report(index: string, setting: string, failed: boolean)
	local ci = process.env.CI
	if ci ~= nil and ci ~= "" and ci ~= "false" then
		return
	end
	if setting == "always" or (setting == "on-failure" and failed) then
		opener.file(index)
	end
end

return opener
