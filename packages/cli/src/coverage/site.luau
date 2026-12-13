--!strict
-- The coverage report as a site in the coverage folder, styled like the HTML report:
--   index.html                 the overview: totals and their change, the trend over runs, a
--                              comparison with any earlier run, the spread of files, the biggest
--                              gaps and the top folders
--   files.html                 every file in one sortable table
--   <folder>/index.html        each folder: its totals and what is in it
--   <folder>/<file>.html       each file: its functions and its source, every line marked
--   _playthrough/              the shared style, script and icon, the run history, and the list
--                              of pages written (so the next run removes pages of deleted files)
-- Every page opens straight from disk; only the overview's charts need its script.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local icon = require("../util/icon")
local lexer = require("./lexer")
local page = require("../report/page")
local paths = require("../util/paths")
local summary = require("./summary")

local site = {}

site.ASSETS = "_playthrough"
site.KEEP = 30 -- runs kept in the history

-- One run's totals: lines, functions and branches as { covered, total }, and per file
-- { lines covered, lines total, functions covered, functions total, branches covered, branches total }.
export type Run = {
	at: number,
	kind: string,
	l: { number },
	f: { number },
	b: { number },
	files: { [string]: { number } },
}

export type Options = {
	folder: string,
	project: string,
	kind: string, -- "unit" or "end-to-end"
	at: number, -- os.time() of the run
	threshold: number,
	keep: number?, -- runs kept in the history; site.KEEP when nil
	watermarks: { number }?, -- where the colors change; 50 and 80 when nil
	report: string?, -- the HTML report's index.html from this folder, for the Tests and Insights tabs
	source: (file: string) -> string?,
}

type Folder = {
	path: string, -- "" for the root
	name: string,
	folders: { [string]: Folder },
	files: { summary.FileSummary },
	totals: { number },
}

local function escape(text: string): string
	return (
		string.gsub(text, '[<>&"]', {
			["<"] = "&lt;",
			[">"] = "&gt;",
			["&"] = "&amp;",
			['"'] = "&quot;",
		})
	)
end

local function percent(covered: number, total: number): number?
	return if total == 0 then nil else covered / total * 100
end

-- One decimal; anything short of 100 never shows as 100.
local function shown(value: number?): string
	if value == nil then
		return "–"
	end
	local text = string.format("%.1f", value)
	if text == "100.0" and value < 100 then
		text = "99.9"
	end
	return text .. "%"
end

-- Below the first is poor, from the second on good: [coverage] watermarks, set by site.write.
local watermarks = { 50, 80 }

local function grade(value: number?): string
	if value == nil then
		return "muted"
	end
	return if value >= watermarks[2] then "good" elseif value >= watermarks[1] then "fair" else "poor"
end

-- A path for an href, each segment percent-encoded.
local function url(path: string): string
	local parts = {}
	for _, segment in string.split(path, "/") do
		table.insert(parts, (string.gsub(segment, "[^%w%-%._~]", function(char)
			return string.format("%%%02X", string.byte(char))
		end)))
	end
	return table.concat(parts, "/")
end

local function counts(file: summary.FileSummary): { number }
	return { file.covered, file.total, file.functionsCovered, #file.functions, file.branchesCovered, #file.branches }
end

local function add(into: { number }, values: { number })
	for index = 1, 6 do
		into[index] += values[index]
	end
end

local function tree(files: { summary.FileSummary }): Folder
	local root: Folder = { path = "", name = "", folders = {}, files = {}, totals = { 0, 0, 0, 0, 0, 0 } }
	for _, file in files do
		local segments = string.split(file.file, "/")
		local current = root
		add(current.totals, counts(file))
		for index = 1, #segments - 1 do
			local name = segments[index]
			local child = current.folders[name]
			if not child then
				local path = if current.path == "" then name else `{current.path}/{name}`
				child = { path = path, name = name, folders = {}, files = {}, totals = { 0, 0, 0, 0, 0, 0 } }
				current.folders[name] = child
			end
			current = child :: Folder
			add(current.totals, counts(file))
		end
		table.insert(current.files, file)
	end
	return root
end

-- The totals an earlier run had under a folder ("" for everything), or nil with no earlier run.
local function before(previous: Run?, folder: string): { number }?
	if not previous then
		return nil
	end
	local totals = { 0, 0, 0, 0, 0, 0 }
	local prefix = folder .. "/"
	for file, values in previous.files do
		if folder == "" or string.sub(file, 1, #prefix) == prefix then
			add(totals, values)
		end
	end
	return totals
end

-- The change in percentage points, as a marked span; empty with nothing to compare.
local function change(now: number?, earlier: number?): string
	if now == nil or earlier == nil then
		return ""
	end
	local points = now - earlier
	if math.abs(points) < 0.05 then
		return '<span class="delta muted">no change</span>'
	end
	local up = points > 0
	return `<span class="delta {if up then "up" else "down"}">{if up then "▲" else "▼"} {string.format(
		"%.1f",
		math.abs(points)
	)} pts</span>`
end

local METRICS: { { any } } =
	{ { "Lines", 1, "lines run" }, { "Functions", 3, "functions called" }, { "Branches", 5, "branch arms taken" } }

local function tiles(totals: { number }, earlier: { number }?, extra: string?): string
	local out = { '<div class="cards">' }
	for _, metric in METRICS do
		local label, index, unit = metric[1], metric[2], metric[3]
		local value = percent(totals[index], totals[index + 1])
		local was = if earlier then percent(earlier[index], earlier[index + 1]) else nil
		table.insert(
			out,
			`<div class="card"><div class="label">{label}</div><div class="value {grade(value)}">{shown(value)}</div>`
				.. `<div class="meter {grade(value)}" role="img" aria-label="{shown(value)} of {unit}"><span style="width:{string.format(
					"%.1f",
					value or 0
				)}%"></span></div>`
				.. `<div class="label">{totals[index]} of {totals[index + 1]} {unit}</div>{change(value, was)}</div>`
		)
	end
	table.insert(out, (extra or "") .. "</div>")
	return table.concat(out)
end

local function meterCell(covered: number, total: number): string
	local value = percent(covered, total)
	return `<td class="num" data-v="{if value then string.format("%.3f", value) else "-1"}"><span class="cell-meter"><span class="meter {grade(
		value
	)}"><span style="width:{string.format("%.1f", value or 0)}%"></span></span><span class="{grade(value)}">{shown(
		value
	)}</span></span><span class="sub">{covered}/{total}</span></td>`
end

local function changeCell(now: { number }, earlier: { number }?): string
	if not earlier or earlier[2] == 0 then
		return `<td class="num" data-v="0">{if earlier then '<span class="delta muted">new</span>' else ""}</td>`
	end
	local a, b = percent(now[1], now[2]), percent(earlier[1], earlier[2])
	local points = if a and b then a - b else 0
	return `<td class="num" data-v="{string.format("%.3f", points)}">{change(a, b)}</td>`
end

local HEAD =
	'<tr><th><button type="button">Name</button></th><th class="num"><button type="button">Lines</button></th><th class="num"><button type="button">Functions</button></th><th class="num"><button type="button">Branches</button></th><th class="num"><button type="button">Missed lines</button></th><th class="num"><button type="button">Change</button></th></tr>'

-- The rows of a folder's table: its folders, then its files, each linked relative to `base`.
local function rows(folder: Folder, base: string, previous: Run?): string
	local out = {}
	local names = {}
	for name in folder.folders do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local child = folder.folders[name]
		local t = child.totals
		table.insert(
			out,
			`<tr data-filter="{escape(child.path)}"><td data-v="{escape(name)}"><a class="folder" href="{base}{url(name)}/index.html">{escape(
				name
			)}/</a></td>{meterCell(t[1], t[2])}{meterCell(t[3], t[4])}{meterCell(t[5], t[6])}<td class="num" data-v="{t[2] - t[1]}">{t[2] - t[1]}</td>{changeCell(
				t,
				before(previous, child.path)
			)}</tr>`
		)
	end
	local files = table.clone(folder.files)
	table.sort(files, function(a, b)
		return a.file < b.file
	end)
	for _, file in files do
		local name = string.match(file.file, "([^/]+)$") or file.file
		local t = counts(file)
		local earlier = if previous then previous.files[file.file] else nil
		table.insert(
			out,
			`<tr data-filter="{escape(file.file)}"><td data-v="{escape(name)}"><a href="{base}{url(name)}.html">{escape(
				name
			)}</a></td>{meterCell(t[1], t[2])}{meterCell(t[3], t[4])}{meterCell(t[5], t[6])}<td class="num" data-v="{#file.missed}">{#file.missed}</td>{changeCell(
				t,
				if previous then (earlier or { 0, 0 }) else nil
			)}</tr>`
		)
	end
	return table.concat(out)
end

local function listing(id: string, body: string, empty: string): string
	if body == "" then
		return `<div class="empty">{empty}</div>`
	end
	return `<div class="bar-row"><input type="search" placeholder="Filter" aria-label="Filter the table" data-filter-for="{id}"></div>`
		.. `<table class="list sortable" id="{id}"><thead>{HEAD}</thead><tbody>{body}</tbody></table>`
end

-- Source as highlighted HTML, one string per line. Comments are what the lexer skips between
-- tokens; a file the lexer cannot read is shown plain.
local function highlight(source: string): { string }
	source = string.gsub(source, "\r\n", "\n")
	local segments: { { any } } = {}
	local ok, tokens = pcall(lexer.tokenize, source)
	if ok then
		local position = 1
		for index, token in tokens do
			if token.kind == "eof" then
				break
			end
			local gap = string.sub(source, position, token.start - 1)
			for space, text in string.gmatch(gap, "(%s*)(%S*)") do
				table.insert(segments, { space })
				if text ~= "" then
					table.insert(segments, { text, "cm" })
				end
			end
			local class = if token.kind == "keyword"
				then "kw"
				elseif token.kind == "string" then "str"
				elseif token.kind == "number" then "num"
				elseif token.kind == "name" and tokens[index + 1] and tokens[index + 1].value == "(" then "fn"
				else nil
			table.insert(segments, { token.value, class :: any })
			position = token.start + #token.value
		end
		local rest = string.sub(source, position)
		for space, text in string.gmatch(rest, "(%s*)(%S*)") do
			table.insert(segments, { space })
			if text ~= "" then
				table.insert(segments, { text, "cm" })
			end
		end
	else
		segments = { { source } }
	end
	local lines, current = {}, {}
	for _, segment in segments do
		local text, class = segment[1], segment[2]
		local pieces = string.split(text, "\n")
		for index, piece in pieces do
			if index > 1 then
				table.insert(lines, table.concat(current))
				current = {}
			end
			if piece ~= "" then
				table.insert(current, if class then `<span class="t-{class}">{escape(piece)}</span>` else escape(piece))
			end
		end
	end
	table.insert(lines, table.concat(current))
	return lines
end

type Shell = {
	options: Options,
	depth: number,
	title: string,
	view: string?, -- "overview" or "files": the tab shown as current
	crumbs: { { string } }?, -- { name, href } pairs; the last is the page itself
	body: string,
	data: string?, -- JSON for the overview's script
}

local function shell(spec: Shell): string
	local prefix = string.rep("../", spec.depth)
	local options = spec.options
	local crumbs = ""
	if spec.crumbs then
		local parts = {}
		for index, crumb in spec.crumbs do
			table.insert(
				parts,
				if index == #spec.crumbs
					then `<span aria-current="page">{escape(crumb[1])}</span>`
					else `<a href="{crumb[2]}">{escape(crumb[1])}</a>`
			)
		end
		crumbs =
			`<nav class="crumbs" aria-label="Folders">{table.concat(parts, ' <span class="muted">/</span> ')}</nav>`
	end
	local function tab(name: string, href: string, label: string): string
		return `<a href="{prefix}{href}"{if spec.view == name then ' aria-current="page"' else ""}>{label}</a>`
	end
	local views = `<a href="{prefix}index.html" aria-current="page">Coverage</a>`
	if options.report then
		local report = url(options.report)
		local kind = `kind={url(options.kind)}`
		views =
			`<a href="{prefix}{report}#{kind}">Tests</a>{views}<a href="{prefix}{report}#{kind}&amp;view=insights">Insights</a>`
	end
	return table.concat({
		"<!DOCTYPE html>",
		'<html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		`<link rel="icon" type="image/png" href="{prefix}{site.ASSETS}/icon.png">`,
		`<link rel="stylesheet" href="{prefix}{site.ASSETS}/coverage.css">`,
		`<title>{escape(spec.title)} · Coverage · {escape(options.project)}</title></head><body>`,
		`<header><div class="top"><h1><img class="logo" src="{prefix}{site.ASSETS}/icon.png" alt="">{escape(
			options.project
		)} <span class="muted">· Coverage</span></h1></div>`,
		`<p class="meta muted">{escape(options.kind)} tests · {os.date("%Y-%m-%d %H:%M", options.at)} · made by Playthrough</p>`,
		`<nav class="views" aria-label="Views">{views}</nav></header>`,
		`<nav class="kinds sub" aria-label="Coverage pages">{tab("overview", "index.html", "Overview")}{tab(
			"files",
			"files.html",
			"All files"
		)}</nav>`,
		`<main>{crumbs}{spec.body}</main><div id="tip" role="tooltip" hidden></div>`,
		if spec.data
			then `<script id="coverage-data" type="application/json">{string.gsub(spec.data, "<", "\\u003c")}</script>`
			else "",
		`<script src="{prefix}{site.ASSETS}/coverage.js"></script></body></html>`,
	}, "\n")
end

-- The crumbs from the overview down to `path` (a folder or a file), for a page at `depth`.
local function crumbsTo(path: string, depth: number, isFile: boolean): { { string } }
	local out = { { "All files", string.rep("../", depth) .. "index.html" } }
	local segments = string.split(path, "/")
	for index, segment in segments do
		local up = depth - index
		if index == #segments then
			table.insert(out, { segment, "" })
		else
			table.insert(out, { segment, string.rep("../", if isFile then up else up) .. "index.html" })
		end
	end
	return out
end

local function threshold(totals: { number }, options: Options): string
	if options.threshold <= 0 then
		return ""
	end
	local value = percent(totals[1], totals[2]) or 100
	local met = value + 1e-9 >= options.threshold
	return `<div class="card"><div class="label">Threshold</div><div class="value {if met then "good" else "poor"}">{if met
		then "✓ met"
		else "✗ missed"}</div><div class="label">lines must reach {options.threshold}%</div></div>`
end

local function filePage(file: summary.FileSummary, options: Options, previous: Run?): string
	local segments = string.split(file.file, "/")
	local depth = #segments - 1
	local text = options.source(file.file)
	local statement: { [number]: boolean } = {}
	for _, line in file.lines do
		statement[line] = true
	end
	local arms: { [number]: { summary.BranchSummary } } = {}
	for _, branch in file.branches do
		arms[branch.line] = arms[branch.line] or {}
		table.insert(arms[branch.line], branch)
	end
	local out = {
		tiles(counts(file), if previous then previous.files[file.file] else nil),
	}
	if #file.functions > 0 then
		local fnRows = {}
		for _, fn in file.functions do
			table.insert(
				fnRows,
				`<tr><td data-v="{escape(fn.name)}"><a href="#L{fn.line}" class="mono">{escape(fn.name)}</a></td><td class="num" data-v="{fn.line}">{fn.line}</td><td class="num {if fn.calls
						== 0
					then "poor"
					else ""}" data-v="{fn.calls}">{if fn.calls == 0 then "never called" else `{fn.calls}×`}</td></tr>`
			)
		end
		table.insert(
			out,
			`<details class="file"{if file.functionsCovered < #file.functions and #file.functions <= 12
				then " open"
				else ""}><summary><span class="name">Functions</span><span class="num">{file.functionsCovered} of {#file.functions} called</span></summary>`
				.. `<table class="list sortable"><thead><tr><th><button type="button">Function</button></th><th class="num"><button type="button">Line</button></th><th class="num"><button type="button">Calls</button></th></tr></thead><tbody>{table.concat(
					fnRows
				)}</tbody></table></details>`
		)
	end
	table.insert(
		out,
		`<div class="controls source-tools"><span class="muted">{#file.missed} line{if #file.missed == 1
			then ""
			else "s"} not run</span>`
			.. (if #file.missed > 0
				then '<button type="button" class="small" data-jump="-1" title="Previous line not run (p)">↑ Previous</button><button type="button" class="small" data-jump="1" title="Next line not run (n)">↓ Next</button>'
				else "")
			.. '<span class="legend"><span style="--swatch: var(--hit)">run</span><span style="--swatch: var(--miss)">not run</span><span style="--swatch: var(--part)">run, a branch arm never taken</span></span></div>'
	)
	if not text then
		table.insert(out, '<div class="empty">The source could not be read.</div>')
	else
		local lines = highlight(text)
		local code = { '<div class="code-wrap"><table class="code"><tbody>' }
		for number, html in lines do
			local count = file.hits[number] or 0
			local lineArms = arms[number]
			local untaken = 0
			if lineArms then
				for _, arm in lineArms do
					if arm.taken == 0 then
						untaken += 1
					end
				end
			end
			local class = if not statement[number]
				then ""
				elseif count == 0 then "miss"
				elseif untaken > 0 then "part"
				else "hit"
			local hits = if not statement[number]
				then ""
				elseif count == 0 then '<b class="poor">0×</b>'
				else `{count}×`
			local branch = ""
			if lineArms then
				local tips = {}
				for _, arm in lineArms do
					table.insert(
						tips,
						`arm {arm.arm}: {if arm.taken > 0 then `taken {arm.taken}×` else "never taken"}`
					)
				end
				branch = `<span class="arm{if untaken > 0 then "" else " ok"}" data-tip="{escape(
					table.concat(tips, "\n")
				)}" tabindex="0">{#lineArms - untaken}/{#lineArms}</span>`
			end
			table.insert(
				code,
				`<tr id="L{number}" class="{class}"><td class="n"><a href="#L{number}">{number}</a></td><td class="c">{hits}</td><td class="b">{branch}</td><td>{html}</td></tr>`
			)
		end
		table.insert(code, "</tbody></table></div>")
		table.insert(out, table.concat(code))
	end
	return shell({
		options = options,
		depth = depth,
		title = file.file,
		crumbs = crumbsTo(file.file, depth, true),
		body = table.concat(out),
	})
end

local function folderPage(folder: Folder, options: Options, previous: Run?): string
	local depth = #string.split(folder.path, "/")
	return shell({
		options = options,
		depth = depth,
		title = folder.path,
		crumbs = crumbsTo(folder.path, depth, false),
		body = tiles(folder.totals, before(previous, folder.path))
			.. "<h3>In this folder</h3>"
			.. listing("children", rows(folder, "", previous), "Nothing measured here."),
	})
end

local function filesPage(result: summary.Summary, options: Options, previous: Run?): string
	local body = {}
	for _, file in result.files do
		local t = counts(file)
		local earlier = if previous then previous.files[file.file] else nil
		table.insert(
			body,
			`<tr data-filter="{escape(file.file)}"><td data-v="{escape(file.file)}"><a href="{url(file.file)}.html">{escape(
				file.file
			)}</a></td>{meterCell(t[1], t[2])}{meterCell(t[3], t[4])}{meterCell(t[5], t[6])}<td class="num" data-v="{#file.missed}">{#file.missed}</td>{changeCell(
				t,
				if previous then (earlier or { 0, 0 }) else nil
			)}</tr>`
		)
	end
	return shell({
		options = options,
		depth = 0,
		title = "All files",
		view = "files",
		body = `<h2>All files <span class="muted">({#result.files})</span></h2>`
			.. listing("all-files", table.concat(body), "No files were measured."),
	})
end

local function overview(result: summary.Summary, root: Folder, options: Options, runs: { Run }, previous: Run?): string
	local fullyCovered = 0
	for _, file in result.files do
		if
			file.covered == file.total
			and file.functionsCovered == #file.functions
			and file.branchesCovered == #file.branches
		then
			fullyCovered += 1
		end
	end
	local filesCard =
		`<div class="card"><div class="label">Files</div><div class="value">{#result.files}</div><div class="label">{fullyCovered} fully covered</div></div>`
	local gaps = table.clone(result.files)
	table.sort(gaps, function(a, b)
		if #a.missed ~= #b.missed then
			return #a.missed > #b.missed
		end
		return a.file < b.file
	end)
	local gapRows = {}
	for index = 1, math.min(10, #gaps) do
		local file = gaps[index]
		if #file.missed == 0 then
			break
		end
		table.insert(
			gapRows,
			`<tr><td><a href="{url(file.file)}.html">{escape(file.file)}</a></td><td class="num">{#file.missed}</td>{meterCell(
				file.covered,
				file.total
			)}<td class="mono muted">{escape(summary.ranges(file.missed, file.lines))}</td></tr>`
		)
	end
	local body = {
		tiles(root.totals, before(previous, ""), filesCard .. threshold(root.totals, options)),
		'<section class="section"><div class="section-head"><h3>Trend</h3><button type="button" class="small" data-toggle="trend">Show as a table</button></div><div id="trend"></div></section>',
		'<section class="section"><div class="section-head"><h3>Compare runs</h3><label class="muted">with <select id="compare-with" aria-label="The run to compare with"></select></label></div><div id="compare"></div></section>',
		'<div class="grid2"><section class="section"><h3>Files by line coverage</h3><div id="spread"></div></section>',
		`<section class="section"><h3>Biggest gaps</h3>{if #gapRows == 0
			then '<div class="empty">Every measured line ran.</div>'
			else `<table class="list"><thead><tr><th>File</th><th class="num">Not run</th><th class="num">Lines</th><th>Lines not run</th></tr></thead><tbody>{table.concat(
				gapRows
			)}</tbody></table>`}</section></div>`,
		'<section class="section"><h3>Folders and files</h3>',
		listing("children", rows(root, "", previous), "No files were measured."),
		"</section>",
	}
	local hrefs = {}
	for _, file in result.files do
		hrefs[file.file] = url(file.file) .. ".html"
	end
	return shell({
		options = options,
		depth = 0,
		title = "Overview",
		view = "overview",
		body = table.concat(body),
		data = serde.encode("json", { kind = options.kind, runs = runs, hrefs = hrefs }),
	})
end

function site.run(result: summary.Summary, kind: string, at: number): Run
	local files = {}
	for _, file in result.files do
		files[file.file] = counts(file)
	end
	return {
		at = at,
		kind = kind,
		l = { result.covered, result.total },
		f = { result.functionsCovered, result.functionsTotal },
		b = { result.branchesCovered, result.branchesTotal },
		files = files,
	}
end

-- The runs a history file holds, oldest first; an empty list when it is missing or not one.
function site.history(file: string): { Run }
	if not fs.isFile(file) then
		return {}
	end
	local ok, value = pcall(serde.decode, "json" :: "json", fs.readFile(file))
	if not ok or type(value) ~= "table" or value.version ~= 1 or type(value.runs) ~= "table" then
		return {}
	end
	return value.runs
end

-- The latest earlier run of the same kind, else nil.
function site.previous(runs: { Run }, kind: string): Run?
	for index = #runs, 1, -1 do
		if runs[index].kind == kind then
			return runs[index]
		end
	end
	return nil
end

-- What changed since the earlier run, as Markdown for summary.md and pull request comments.
function site.changes(now: Run, previous: Run?): string
	if not previous then
		return ""
	end
	local lines = { "", "**Since the last run**", "", "| | Before | Now | Change |", "| --- | ---: | ---: | ---: |" }
	for _, metric in { { "Lines", "l" }, { "Functions", "f" }, { "Branches", "b" } } do
		local a: { number } = (now :: any)[metric[2]]
		local b: { number } = (previous :: any)[metric[2]]
		local x, y = percent(a[1], a[2]), percent(b[1], b[2])
		local points = if x and y then string.format("%+.1f pts", x - y) else "–"
		table.insert(lines, `| {metric[1]} | {shown(y)} | {shown(x)} | {points} |`)
	end
	local moved = {}
	for file, values in now.files do
		local earlier = previous.files[file]
		local x = percent(values[1], values[2])
		local y = if earlier then percent(earlier[1], earlier[2]) else nil
		if not earlier then
			table.insert(moved, { file = file, text = `new, {shown(x)}`, size = 1000 })
		elseif x and y and math.abs(x - y) >= 0.05 then
			table.insert(moved, { file = file, text = `{shown(y)} → {shown(x)}`, size = math.abs(x - y) })
		end
	end
	table.sort(moved, function(a, b)
		if a.size ~= b.size then
			return a.size > b.size
		end
		return a.file < b.file
	end)
	if #moved > 0 then
		table.insert(lines, "")
		table.insert(lines, "| Changed file | Lines |")
		table.insert(lines, "| --- | ---: |")
		for index = 1, math.min(15, #moved) do
			table.insert(lines, `| \`{moved[index].file}\` | {moved[index].text} |`)
		end
		if #moved > 15 then
			table.insert(lines, `| … and {#moved - 15} more | |`)
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

local function ensureFolder(path: string)
	local current = ""
	for _, segment in paths.segments(path) do
		current = if current == "" then segment else `{current}/{segment}`
		if string.match(current, "^%a:$") == nil and not fs.isDir(current) then
			fs.writeDir(current)
		end
	end
end

-- Writes the site and returns the run it recorded and the one before it of the same kind.
function site.write(result: summary.Summary, options: Options): (Run, Run?)
	local folder = options.folder
	watermarks = options.watermarks or { 50, 80 }
	local assets = paths.join(folder, site.ASSETS)
	ensureFolder(assets)
	local manifestFile = paths.join(assets, "pages.json")
	-- Pages the last run wrote: removed first, so a deleted file's page goes with it.
	if fs.isFile(manifestFile) then
		local ok, old = pcall(serde.decode, "json" :: "json", fs.readFile(manifestFile))
		if ok and type(old) == "table" then
			for _, relative in old do
				local target = paths.join(folder, relative)
				-- Only pages this module could have written, inside the folder.
				if
					type(relative) == "string"
					and string.match(relative, "%.html$")
					and not string.find(relative, "..", 1, true)
					and fs.isFile(target)
				then
					fs.removeFile(target)
				end
			end
		end
	end
	local historyFile = paths.join(assets, "history.json")
	local runs = site.history(historyFile)
	local previous = site.previous(runs, options.kind)
	local now = site.run(result, options.kind, options.at)
	table.insert(runs, now)
	while #runs > (options.keep or site.KEEP) do
		table.remove(runs, 1)
	end

	local written = {}
	local function emit(relative: string, html: string)
		local target = paths.join(folder, relative)
		local parent = string.match(target, "^(.*)/[^/]+$")
		if parent then
			ensureFolder(parent)
		end
		fs.writeFile(target, html)
		table.insert(written, relative)
	end
	local root = tree(result.files)
	emit("index.html", overview(result, root, options, runs, previous))
	emit("files.html", filesPage(result, options, previous))
	local function walk(node: Folder)
		for _, child in node.folders do
			emit(`{child.path}/index.html`, folderPage(child, options, previous))
			walk(child)
		end
		for _, file in node.files do
			emit(`{file.file}.html`, filePage(file, options, previous))
		end
	end
	walk(root)
	fs.writeFile(paths.join(assets, "coverage.css"), page.STYLE .. site.STYLE)
	fs.writeFile(paths.join(assets, "coverage.js"), site.SCRIPT)
	fs.writeFile(paths.join(assets, "icon.png"), icon.png())
	fs.writeFile(historyFile, serde.encode("json", { version = 1, runs = runs }))
	fs.writeFile(manifestFile, serde.encode("json", written))
	return now, previous
end

site.STYLE = [==[
h1 .logo { width: 36px; height: 36px; vertical-align: -10px; margin-right: 10px; border-radius: 8px; }
:root { --part: #fff8c5; --t-kw: #cf222e; --t-str: #0a3069; --t-num: #0550ae; --t-cm: #6e7781; --t-fn: #8250df;
  --s1: #257de0; --s2: #f47230; --s3: #00b894; }
@media (prefers-color-scheme: dark) { :root { --part: #2b2611; --t-kw: #ff7b72; --t-str: #a5d6ff; --t-num: #79c0ff;
  --t-cm: #8b949e; --t-fn: #d2a8ff; --s1: #338ced; --s2: #e76624; --s3: #00a888; } }
nav.sub { padding: 16px 32px 0; } nav.sub a { font-size: 13px; }
.crumbs { margin: 0 0 12px; font-size: 13px; } .crumbs [aria-current] { font-weight: 600; }
.card { min-width: 190px; flex: 1; max-width: 260px; } .card .meter { width: 100%; margin: 6px 0 4px; }
.delta { font-size: 12px; font-weight: 600; } .delta.up { color: var(--good-text); } .delta.down { color: var(--bad-text); }
.muted.meter, .meter.muted { color: var(--skip); }
.section { margin: 28px 0; } .section-head { display: flex; align-items: center; gap: 12px; flex-wrap: wrap; }
.section-head h3 { margin: 0; flex: 1; } .section > h3 { margin-top: 0; }
.grid2 { display: grid; grid-template-columns: repeat(auto-fit, minmax(380px, 1fr)); gap: 0 32px; }
select { padding: 4px 8px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); font: inherit; }
.cell-meter { display: inline-flex; align-items: center; gap: 8px; } .cell-meter .meter { width: 72px; }
td .sub { display: block; font-size: 11px; color: var(--muted); }
table.sortable th button { all: unset; cursor: pointer; } table.sortable th button:focus-visible { outline: 2px solid var(--accent); }
table.sortable th[aria-sort=ascending] button::after { content: " ▲"; font-size: 10px; }
table.sortable th[aria-sort=descending] button::after { content: " ▼"; font-size: 10px; }
a.folder { font-weight: 600; }
tr.part { background: var(--part); }
.code-wrap { border: 1px solid var(--line); border-radius: 8px; overflow-x: auto; }
table.code td.n a { color: var(--muted); } tr:target { box-shadow: inset 3px 0 0 var(--accent); }
.arm.ok { border-color: var(--good-text); color: var(--good-text); }
.t-kw { color: var(--t-kw); } .t-str { color: var(--t-str); } .t-num { color: var(--t-num); } .t-cm { color: var(--t-cm); font-style: italic; } .t-fn { color: var(--t-fn); }
.source-tools { flex-wrap: wrap; } .source-tools .legend { margin: 0 0 0 auto; }
.chart .s1 { stroke: var(--s1); } .chart .s2 { stroke: var(--s2); } .chart .s3 { stroke: var(--s3); }
.chart path.line { fill: none; stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
.chart .dot { stroke: var(--surface); stroke-width: 2; } .chart .dot.s1 { fill: var(--s1); } .chart .dot.s2 { fill: var(--s2); } .chart .dot.s3 { fill: var(--s3); }
.chart .bar { fill: var(--series); } .chart .cross { stroke: var(--muted); stroke-dasharray: 3 3; }
.chart text.label { fill: var(--fg); font-weight: 600; }
table.compare td { white-space: nowrap; }
]==]

site.SCRIPT = [==[
(function () {
  "use strict";
  var tip = document.getElementById("tip");
  function showTip(text, x, y) {
    tip.textContent = text; tip.hidden = false;
    var w = tip.offsetWidth, h = tip.offsetHeight;
    tip.style.left = Math.min(window.innerWidth - w - 8, x + 12) + "px";
    tip.style.top = Math.max(8, y - h - 12) + "px";
  }
  function hideTip() { tip.hidden = true; }
  document.addEventListener("mouseover", function (e) {
    var el = e.target.closest && e.target.closest("[data-tip]");
    if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left, r.top); }
  });
  document.addEventListener("mouseout", function (e) { if (e.target.closest && e.target.closest("[data-tip]")) hideTip(); });
  document.addEventListener("focusin", function (e) {
    var el = e.target.closest && e.target.closest("[data-tip]");
    if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left, r.top); }
  });
  document.addEventListener("focusout", hideTip);

  // Sortable tables: each header button sorts by its column's data-v, numbers as numbers.
  document.querySelectorAll("table.sortable").forEach(function (table) {
    var heads = table.querySelectorAll("thead th");
    heads.forEach(function (th, column) {
      var button = th.querySelector("button");
      if (!button) return;
      button.addEventListener("click", function () {
        var ascending = th.getAttribute("aria-sort") !== "ascending";
        heads.forEach(function (other) { other.removeAttribute("aria-sort"); });
        th.setAttribute("aria-sort", ascending ? "ascending" : "descending");
        var body = table.tBodies[0];
        var rows = Array.prototype.slice.call(body.rows);
        rows.sort(function (a, b) {
          var x = a.cells[column].getAttribute("data-v"), y = b.cells[column].getAttribute("data-v");
          var nx = parseFloat(x), ny = parseFloat(y);
          var order = (!isNaN(nx) && !isNaN(ny)) ? nx - ny : String(x).localeCompare(String(y));
          return ascending ? order : -order;
        });
        rows.forEach(function (row) { body.appendChild(row); });
      });
    });
  });
  document.querySelectorAll("[data-filter-for]").forEach(function (input) {
    var table = document.getElementById(input.getAttribute("data-filter-for"));
    input.addEventListener("input", function () {
      var text = input.value.toLowerCase();
      Array.prototype.forEach.call(table.tBodies[0].rows, function (row) {
        row.hidden = (row.getAttribute("data-filter") || "").toLowerCase().indexOf(text) < 0;
      });
    });
  });

  // Lines not run: the buttons and n / p step through them.
  var missed = Array.prototype.slice.call(document.querySelectorAll("tr.miss, tr.part"));
  var at = -1;
  function jump(step) {
    if (!missed.length) return;
    at = (at + step + missed.length) % missed.length;
    var row = missed[at];
    history.replaceState(null, "", "#" + row.id);
    row.scrollIntoView({ block: "center" });
    row.querySelector("a").focus({ preventScroll: true });
  }
  document.querySelectorAll("[data-jump]").forEach(function (button) {
    button.addEventListener("click", function () { jump(parseInt(button.getAttribute("data-jump"), 10)); });
  });
  document.addEventListener("keydown", function (e) {
    if (e.target.closest("input, select, textarea") || e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === "n") jump(1); else if (e.key === "p") jump(-1);
  });

  var dataNode = document.getElementById("coverage-data");
  if (!dataNode) return;
  var DATA = JSON.parse(dataNode.textContent);
  var runs = DATA.runs, now = runs[runs.length - 1];
  var NS = "http://www.w3.org/2000/svg";
  function pct(pair) { return pair[1] ? pair[0] / pair[1] * 100 : null; }
  function shown(v) {
    if (v === null || v === undefined) return "–";
    var t = v.toFixed(1); if (t === "100.0" && v < 100) t = "99.9"; return t + "%";
  }
  function el(name, attrs, parent) {
    var node = document.createElementNS(NS, name);
    for (var key in attrs) node.setAttribute(key, attrs[key]);
    if (parent) parent.appendChild(node);
    return node;
  }
  function date(at) { var d = new Date(at * 1000); return d.toLocaleString(undefined, { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" }); }
  function esc(text) { return String(text).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }

  // The trend: lines, functions and branches over this kind's runs, with a crosshair tooltip.
  var SERIES = [["Lines", "l", "s1"], ["Functions", "f", "s2"], ["Branches", "b", "s3"]];
  var kindRuns = runs.filter(function (r) { return r.kind === DATA.kind; });
  var trend = document.getElementById("trend");
  function drawTrend() {
    trend.innerHTML = "";
    if (kindRuns.length < 2) {
      trend.innerHTML = '<div class="empty">The trend starts with the next run with --coverage.</div>';
      return;
    }
    var legend = document.createElement("div"); legend.className = "legend";
    SERIES.forEach(function (s) { legend.innerHTML += '<span style="--swatch: var(--' + s[2] + ')">' + s[0] + "</span>"; });
    trend.appendChild(legend);
    var W = 860, H = 260, L = 44, R = 96, T = 12, B = 28;
    var svg = el("svg", { viewBox: "0 0 " + W + " " + H, class: "chart", role: "img", "aria-label": "Coverage over the last " + kindRuns.length + " runs" }, trend);
    var x = function (i) { return L + (W - L - R) * (kindRuns.length === 1 ? 0.5 : i / (kindRuns.length - 1)); };
    var y = function (v) { return T + (H - T - B) * (1 - v / 100); };
    [0, 25, 50, 75, 100].forEach(function (v) {
      el("line", { x1: L, x2: W - R, y1: y(v), y2: y(v), class: "grid" }, svg);
      el("text", { x: L - 8, y: y(v) + 4, "text-anchor": "end" }, svg).textContent = v + "%";
    });
    [0, kindRuns.length - 1].forEach(function (i) {
      el("text", { x: x(i), y: H - 8, "text-anchor": i === 0 ? "start" : "end" }, svg).textContent = date(kindRuns[i].at);
    });
    var ends = [];
    SERIES.forEach(function (s) {
      var d = "", last = null;
      kindRuns.forEach(function (r, i) {
        var v = pct(r[s[1]]); if (v === null) return;
        d += (d ? "L" : "M") + x(i).toFixed(1) + " " + y(v).toFixed(1); last = [i, v];
      });
      if (!d) return;
      el("path", { d: d, class: "line " + s[2] }, svg);
      ends.push({ s: s, i: last[0], v: last[1] });
    });
    // Direct labels at the line ends, nudged apart so they never overlap.
    ends.sort(function (a, b) { return y(a.v) - y(b.v); });
    var lastY = -Infinity;
    ends.forEach(function (e) {
      var ly = Math.max(y(e.v) + 4, lastY + 14); lastY = ly;
      el("circle", { cx: x(e.i), cy: y(e.v), r: 4, class: "dot " + e.s[2] }, svg);
      el("text", { x: x(e.i) + 8, y: ly, class: "label" }, svg).textContent = e.s[0] + " " + shown(e.v);
    });
    var cross = el("line", { y1: T, y2: H - B, class: "cross", visibility: "hidden" }, svg);
    var hit = el("rect", { x: L, y: T, width: W - L - R, height: H - T - B, fill: "transparent", tabindex: "0", "aria-label": "Move along the runs with the arrow keys" }, svg);
    var focusIndex = kindRuns.length - 1;
    function show(i, cx, cy) {
      var r = kindRuns[i];
      cross.setAttribute("x1", x(i)); cross.setAttribute("x2", x(i)); cross.setAttribute("visibility", "visible");
      showTip(date(r.at) + "\n" + SERIES.map(function (s) { return s[0] + ": " + shown(pct(r[s[1]])) + " (" + r[s[1]][0] + "/" + r[s[1]][1] + ")"; }).join("\n"), cx, cy);
    }
    hit.addEventListener("mousemove", function (e) {
      var box = svg.getBoundingClientRect();
      var px = (e.clientX - box.left) / box.width * W;
      var i = Math.round((px - L) / (W - L - R) * (kindRuns.length - 1));
      focusIndex = Math.max(0, Math.min(kindRuns.length - 1, i));
      show(focusIndex, e.clientX, e.clientY);
    });
    hit.addEventListener("mouseleave", function () { cross.setAttribute("visibility", "hidden"); hideTip(); });
    hit.addEventListener("keydown", function (e) {
      if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
      e.preventDefault();
      focusIndex = Math.max(0, Math.min(kindRuns.length - 1, focusIndex + (e.key === "ArrowRight" ? 1 : -1)));
      var box = svg.getBoundingClientRect();
      show(focusIndex, box.left + x(focusIndex) / W * box.width, box.top + 40);
    });
    hit.addEventListener("blur", function () { cross.setAttribute("visibility", "hidden"); hideTip(); });
  }
  function trendTable() {
    var html = '<table class="list"><thead><tr><th>Run</th>' + SERIES.map(function (s) { return '<th class="num">' + s[0] + "</th>"; }).join("") + "</tr></thead><tbody>";
    kindRuns.slice().reverse().forEach(function (r) {
      html += "<tr><td>" + esc(date(r.at)) + "</td>" + SERIES.map(function (s) { return '<td class="num">' + shown(pct(r[s[1]])) + "</td>"; }).join("") + "</tr>";
    });
    trend.innerHTML = html + "</tbody></table>";
  }
  var asTable = false;
  var toggle = document.querySelector('[data-toggle="trend"]');
  toggle.addEventListener("click", function () {
    asTable = !asTable; toggle.textContent = asTable ? "Show as a chart" : "Show as a table";
    if (asTable) trendTable(); else drawTrend();
  });
  if (kindRuns.length < 2) toggle.hidden = true;
  drawTrend();

  // Compare: the current run against any earlier one, by metric and by file.
  var select = document.getElementById("compare-with");
  var compare = document.getElementById("compare");
  var earlier = runs.slice(0, -1);
  if (!earlier.length) {
    select.parentNode.hidden = true;
    compare.innerHTML = '<div class="empty">Run with --coverage again to compare runs.</div>';
  } else {
    var preferred = -1;
    earlier.forEach(function (r, i) {
      var option = document.createElement("option");
      option.value = i;
      option.textContent = date(r.at) + " · " + r.kind + " · lines " + shown(pct(r.l));
      select.insertBefore(option, select.firstChild);
      if (r.kind === DATA.kind) preferred = i;
    });
    select.value = preferred >= 0 ? preferred : earlier.length - 1;
    var drawCompare = function () {
      var then = earlier[parseInt(select.value, 10)];
      var html = '<table class="list compare"><thead><tr><th></th><th class="num">Then</th><th class="num">Now</th><th class="num">Change</th></tr></thead><tbody>';
      SERIES.forEach(function (s) {
        var a = pct(then[s[1]]), b = pct(now[s[1]]);
        html += "<tr><td>" + s[0] + '</td><td class="num">' + shown(a) + '</td><td class="num">' + shown(b) + '</td><td class="num">' + delta(a, b) + "</td></tr>";
      });
      html += "</tbody></table>";
      var down = [], up = [], added = [], removed = [];
      Object.keys(now.files).forEach(function (file) {
        var b = pct(now.files[file]), old = then.files[file];
        if (!old) { added.push([file, b]); return; }
        var a = pct(old);
        if (a !== null && b !== null && Math.abs(b - a) >= 0.05) (b < a ? down : up).push([file, b, a]);
      });
      Object.keys(then.files).forEach(function (file) { if (!now.files[file]) removed.push([file, pct(then.files[file])]); });
      down.sort(function (p, q) { return (p[1] - p[2]) - (q[1] - q[2]); });
      up.sort(function (p, q) { return (q[1] - q[2]) - (p[1] - p[2]); });
      function list(title, items, moved) {
        if (!items.length) return "";
        var out = "<h3>" + title + ' <span class="muted">(' + items.length + ')</span></h3><table class="list"><tbody>';
        items.slice(0, 50).forEach(function (item) {
          var href = DATA.hrefs[item[0]];
          out += "<tr><td>" + (href ? '<a href="' + href + '">' + esc(item[0]) + "</a>" : esc(item[0])) + '</td><td class="num">' +
            (moved ? shown(item[2]) + " → " + shown(item[1]) + " " + delta(item[2], item[1]) : shown(item[1])) + "</td></tr>";
        });
        return out + "</tbody></table>" + (items.length > 50 ? '<p class="muted">… and ' + (items.length - 50) + " more</p>" : "");
      }
      html += list("Coverage went down", down, true) + list("Coverage went up", up, true) + list("New files", added) + list("Files no longer measured", removed);
      if (!down.length && !up.length && !added.length && !removed.length) html += '<p class="muted">No file changed its line coverage.</p>';
      compare.innerHTML = html;
    };
    select.addEventListener("change", drawCompare);
    drawCompare();
  }
  function delta(a, b) {
    if (a === null || b === null) return "";
    var d = b - a;
    if (Math.abs(d) < 0.05) return '<span class="delta muted">no change</span>';
    return '<span class="delta ' + (d > 0 ? "up" : "down") + '">' + (d > 0 ? "▲ " : "▼ ") + Math.abs(d).toFixed(1) + " pts</span>";
  }

  // The spread: how many files fall in each tenth of line coverage, with each bar's files on hover.
  var spread = document.getElementById("spread");
  var bins = [], names = [];
  for (var b = 0; b < 10; b++) { bins.push(0); names.push([]); }
  Object.keys(now.files).forEach(function (file) {
    var v = pct(now.files[file]); if (v === null) return;
    var i = Math.min(9, Math.floor(v / 10)); bins[i]++; names[i].push(file);
  });
  var max = Math.max.apply(null, bins.concat([1]));
  if (max % 2) max++;
  var W = 420, H = 220, L = 32, T = 10, B = 34, gap = 2, bw = (W - L) / 10;
  var svg = el("svg", { viewBox: "0 0 " + W + " " + H, class: "chart", style: "max-width:" + W + "px", role: "img", "aria-label": "Files by line coverage, in tenths" }, spread);
  [0, max / 2, max].forEach(function (v) {
    var yy = T + (H - T - B) * (1 - v / max);
    el("line", { x1: L, x2: W, y1: yy, y2: yy, class: "grid" }, svg);
    el("text", { x: L - 6, y: yy + 4, "text-anchor": "end" }, svg).textContent = v;
  });
  bins.forEach(function (count, i) {
    var h = (H - T - B) * count / max, x0 = L + i * bw + gap / 2, top = H - B - h;
    if (count) {
      var r = Math.min(4, h, (bw - gap) / 2), w = bw - gap;
      el("path", { class: "bar", d: "M" + x0 + " " + (H - B) + "V" + (top + r) + "Q" + x0 + " " + top + " " + (x0 + r) + " " + top + "H" + (x0 + w - r) + "Q" + (x0 + w) + " " + top + " " + (x0 + w) + " " + (top + r) + "V" + (H - B) + "Z" }, svg);
    }
    var label = i * 10 + (i === 9 ? "–100%" : "–" + (i * 10 + 9) + "%");
    var hit = el("rect", { x: L + i * bw, y: T, width: bw, height: H - T - B, class: "hit", tabindex: "0", "aria-label": label + ": " + count + " files" }, svg);
    var text = label + ": " + count + " file" + (count === 1 ? "" : "s") + (count ? "\n" + names[i].slice(0, 8).join("\n") + (count > 8 ? "\n…" : "") : "");
    hit.setAttribute("data-tip", text);
    if (i % 2 === 0 || i === 9) el("text", { x: L + i * bw + bw / 2, y: H - B + 16, "text-anchor": "middle" }, svg).textContent = i * 10 + "%";
  });
})();
]==]

return site
