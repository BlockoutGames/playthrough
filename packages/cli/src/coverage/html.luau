--!strict
-- The coverage report as one self-contained HTML page (coverage/index.html): the totals, a table
-- of files sorted worst first, and each file's source with every statement line marked run or
-- missed and how many times it ran. No scripts from elsewhere; it opens straight from disk.

local summary = require("./summary")
local icon = require("../util/icon")

local html = {}

local function escape(text: string): string
	return (string.gsub(text, '[&<>"]', { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

local function anchor(file: string): string
	return "f-" .. string.gsub(file, "[^%w]", "-")
end

local function grade(percent: number): string
	return if percent >= 90 then "good" elseif percent >= 60 then "fair" else "poor"
end

local STYLE = [[
:root { color-scheme: light dark; --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de;
  --hit: #dafbe1; --miss: #ffebe9; --good: #1a7f37; --fair: #9a6700; --poor: #cf222e; --panel: #f6f8fa; }
@media (prefers-color-scheme: dark) { :root { --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d;
  --hit: #12261e; --miss: #2d1214; --good: #3fb950; --fair: #d29922; --poor: #f85149; --panel: #161b22; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--fg); font: 14px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
header { padding: 24px 32px; border-bottom: 1px solid var(--line); background: var(--panel); }
h1 { margin: 0 0 4px; font-size: 20px; }
.muted { color: var(--muted); }
main { padding: 24px 32px; max-width: 1200px; }
.total { font-size: 32px; font-weight: 600; }
.good { color: var(--good); } .fair { color: var(--fair); } .poor { color: var(--poor); }
input { padding: 6px 10px; width: 320px; max-width: 100%; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); }
table.files { border-collapse: collapse; width: 100%; margin: 16px 0 32px; }
table.files th, table.files td { text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--line); }
table.files td.number { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
.bar { width: 160px; height: 8px; border-radius: 4px; background: var(--miss); overflow: hidden; }
.bar > span { display: block; height: 100%; background: currentColor; }
a { color: inherit; }
details { border: 1px solid var(--line); border-radius: 8px; margin: 0 0 12px; overflow: hidden; }
summary { cursor: pointer; padding: 8px 12px; background: var(--panel); font-weight: 600; }
table.code { border-collapse: collapse; width: 100%; font: 12px/1.6 ui-monospace, SFMono-Regular, Consolas, monospace; }
table.code td { padding: 0 10px; white-space: pre; vertical-align: top; }
table.code td.n, table.code td.c { color: var(--muted); text-align: right; user-select: none; width: 1%; }
tr.hit { background: var(--hit); } tr.miss { background: var(--miss); }
]]

local SCRIPT = [[
document.getElementById("filter").addEventListener("input", function (event) {
  var text = event.target.value.toLowerCase();
  document.querySelectorAll("[data-file]").forEach(function (element) {
    element.style.display = element.getAttribute("data-file").toLowerCase().indexOf(text) >= 0 ? "" : "none";
  });
});
]]

-- `source` reads a measured file's text by its path.
function html.write(result: summary.Summary, source: (file: string) -> string?, title: string?): string
	local out = {
		"<!DOCTYPE html>",
		'<html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		icon,
		`<title>Coverage · {escape(title or "Playthrough")}</title>`,
		`<style>{STYLE}</style></head><body>`,
		"<header>",
		`<h1>Coverage{if title then ` · {escape(title)}` else ""}</h1>`,
		`<div class="total {grade(result.percent)}">{string.format("%.1f", result.percent)}%</div>`,
		`<div class="muted">{result.covered} of {result.total} statement lines run · {result.functionsCovered} of {result.functionsTotal} functions called · {result.branchesCovered} of {result.branchesTotal} branches taken · {#result.files} files · made by Playthrough</div>`,
		"</header><main>",
		'<input id="filter" type="search" placeholder="Filter files" aria-label="Filter files">',
		'<table class="files"><thead><tr><th>File</th><th>Lines</th><th></th><th>Covered</th></tr></thead><tbody>',
	}
	local ordered = table.clone(result.files)
	table.sort(ordered, function(a, b)
		if a.percent ~= b.percent then
			return a.percent < b.percent
		end
		return a.file < b.file
	end)
	for _, file in ordered do
		local level = grade(file.percent)
		table.insert(
			out,
			`<tr data-file="{escape(file.file)}"><td><a href="#{anchor(file.file)}">{escape(file.file)}</a></td>`
				.. `<td class="number {level}">{string.format("%.1f", file.percent)}%</td>`
				.. `<td><div class="bar {level}"><span style="width:{string.format("%.1f", file.percent)}%"></span></div></td>`
				.. `<td class="number">{file.covered}/{file.total}</td></tr>`
		)
	end
	table.insert(out, "</tbody></table>")

	for _, file in result.files do
		local text = source(file.file)
		local statementLines = {}
		for _, line in file.lines do
			statementLines[line] = true
		end
		table.insert(
			out,
			`<details id="{anchor(file.file)}" data-file="{escape(file.file)}"{if file.percent < 100
				then " open"
				else ""}>`
				.. `<summary>{escape(file.file)} <span class="{grade(file.percent)}">{string.format(
					"%.1f",
					file.percent
				)}%</span></summary>`
				.. '<table class="code"><tbody>'
		)
		if text then
			local number = 0
			for line in string.gmatch(string.gsub(text, "\r\n", "\n") .. "\n", "([^\n]*)\n") do
				number += 1
				local count = file.hits[number] or 0
				local class = if not statementLines[number] then "" elseif count > 0 then "hit" else "miss"
				local shown = if statementLines[number] then `{count}×` else ""
				table.insert(
					out,
					`<tr class="{class}"><td class="n">{number}</td><td class="c">{shown}</td><td>{escape(line)}</td></tr>`
				)
			end
		else
			table.insert(out, '<tr><td class="muted">The source could not be read.</td></tr>')
		end
		table.insert(out, "</tbody></table></details>")
	end
	table.insert(out, `</main><script>{SCRIPT}</script></body></html>`)
	return table.concat(out, "\n")
end

return html
