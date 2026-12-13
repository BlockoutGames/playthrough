--!strict
-- The trace of each failed test (--trace) as one self-contained HTML page
-- (.playthrough/trace.html): the failure, then every command the test sent in order, with its
-- client, time, outcome and the player's screen after it. The failed command is open; the rest
-- open with a click. No scripts; it opens straight from disk.

local Protocol = require("../../../runtime/src/Shared/Protocol")
local icon = require("../util/icon")

local trace = {}

trace.FILE = ".playthrough/trace.html"

local function escape(text: string): string
	return (string.gsub(text, '[&<>"]', { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

local STYLE = [[
:root { color-scheme: light dark; --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de;
  --bad: #cf222e; --good: #1a7f37; --panel: #f6f8fa; --badbg: #ffebe9; }
@media (prefers-color-scheme: dark) { :root { --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d;
  --bad: #f85149; --good: #3fb950; --panel: #161b22; --badbg: #2d1214; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--fg); font: 14px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
header { padding: 24px 32px; border-bottom: 1px solid var(--line); background: var(--panel); }
h1 { margin: 0 0 4px; font-size: 20px; } h2 { font-size: 16px; margin: 32px 0 8px; }
.muted { color: var(--muted); }
main { padding: 8px 32px 32px; max-width: 1200px; }
pre { margin: 0; padding: 10px 12px; overflow-x: auto; font: 12px/1.5 ui-monospace, SFMono-Regular, Consolas, monospace; }
pre.error { background: var(--badbg); border-radius: 6px; white-space: pre-wrap; }
details { border: 1px solid var(--line); border-radius: 6px; margin: 0 0 6px; overflow: hidden; }
summary { cursor: pointer; padding: 6px 10px; background: var(--panel); font: 12px/1.6 ui-monospace, SFMono-Regular, Consolas, monospace; }
summary .time, summary .seconds { color: var(--muted); }
.ok { color: var(--good); } .failed { color: var(--bad); }
]]

local function entryHtml(entry: Protocol.TraceEntry): string
	local parts = {
		`<details{if entry.ok then "" else " open"}><summary>`,
		`<span class="time">{string.format("+%.2fs", entry.at)}</span> `,
		`<span class="{if entry.ok then "ok" else "failed"}">{if entry.ok then "✓" else "✗"}</span> `,
		`client {entry.client} · {escape(entry.detail)} `,
		`<span class="seconds">{string.format("(%.2fs)", entry.seconds)}</span></summary>`,
	}
	if entry.error then
		table.insert(parts, `<pre class="error">{escape(entry.error)}</pre>`)
	end
	table.insert(
		parts,
		if entry.screen
			then `<pre>{escape(entry.screen)}</pre>`
			else `<pre class="muted">(no screen for this command)</pre>`
	)
	table.insert(parts, "</details>")
	return table.concat(parts)
end

-- The page, or nil when no test has a trace.
function trace.html(results: { Protocol.FileResult }): string?
	local sections = {}
	local count = 0
	for _, file in results do
		for _, test in file.tests do
			local entries = test.trace
			if entries then
				count += 1
				local where = if test.line then `{file.file}:{test.line}` else file.file
				table.insert(sections, `<h2>{escape(where)} › {escape(test.name)}</h2>`)
				table.insert(sections, `<pre class="error">{escape(test.error or "failed")}</pre>`)
				table.insert(sections, `<p class="muted">{#entries} commands</p>`)
				for _, entry in entries do
					table.insert(sections, entryHtml(entry))
				end
				if test.traceDropped then
					table.insert(sections, `<p class="muted">… and {test.traceDropped} more commands not kept</p>`)
				end
			end
		end
	end
	if count == 0 then
		return nil
	end
	return table.concat({
		'<!doctype html><html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		icon.link,
		`<title>Playthrough trace</title><style>{STYLE}</style></head><body>`,
		`<header><h1>Playthrough trace</h1><div class="muted">{count} failed test{if count == 1 then "" else "s"} · each command, its client, its time and the screen after it</div></header>`,
		`<main>{table.concat(sections, "\n")}</main></body></html>`,
	}, "\n")
end

return trace
