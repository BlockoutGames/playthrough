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
local lexer = require("./instrument/lexer")
local paths = require("../util/paths")
local reportStyle = require("../report/style")
local script = require("@self/script")
local style = require("@self/style")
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
	report: string?, -- the HTML report's index.html from this folder, for the report's page tabs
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

local REPORT_PAGES = {
	{ "dashboard", "Dashboard" },
	{ "tests", "Tests" },
	{ "failures", "Failures" },
	{ "flaky", "Flaky" },
	{ "performance", "Performance" },
	{ "history", "History" },
	{ "coverage", "Coverage" },
	{ "environment", "Environment" },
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
		-- The report's pages, in the report's order, with this site in Coverage's place.
		local report = `{prefix}{url(options.report)}#kind={url(options.kind)}`
		local tabs = {}
		for _, page in REPORT_PAGES do
			table.insert(
				tabs,
				if page[1] == "coverage" then views else `<a href="{report}&amp;view={page[1]}">{page[2]}</a>`
			)
		end
		views = table.concat(tabs)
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
	fs.writeFile(paths.join(assets, "coverage.css"), reportStyle.SHARED .. style)
	fs.writeFile(paths.join(assets, "coverage.js"), script)
	fs.writeFile(paths.join(assets, "icon.png"), icon.png())
	fs.writeFile(historyFile, serde.encode("json", { version = 1, runs = runs }))
	fs.writeFile(manifestFile, serde.encode("json", written))
	return now, previous
end

return site
