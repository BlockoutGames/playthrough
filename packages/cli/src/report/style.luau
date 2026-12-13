--!strict
-- The HTML report's stylesheet: SHARED, the base, and REPORT, the cards and pages built on it.

local style = {}

-- The colours of each theme. Dark follows the system unless the page sets data-theme (the
-- report's theme button does), so both are written twice: for the system and for the choice.
local LIGHT = [[
  --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de; --panel: #f6f8fa; --accent: #0969da;
  --good-text: #1a7f37; --flaky-text: #9a6700; --bad-text: #cf222e; --skip-text: #656d76;
  --good: #0aac23; --flaky: #fbb315; --bad: #dc3c3d; --skip: #b1b8c0; --series: #257de0;
  --hit: #dafbe1; --miss: #ffebe9; --badbg: #ffebe9; --goodbg: #dafbe1; --surface: #ffffff; --page: #f6f8fa;
  --series-2: #f47230; --series-3: #00b894; --part: #fff8c5;
  --t-kw: #cf222e; --t-str: #0a3069; --t-num: #0550ae; --t-cm: #6e7781; --t-fn: #8250df;]]
local DARK = [[
  --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d; --panel: #161b22; --accent: #4493f8;
  --good-text: #3fb950; --flaky-text: #d29922; --bad-text: #f85149; --skip-text: #8d96a0;
  --skip: #59636e; --series: #338ced; --hit: #12261e; --miss: #2d1214; --badbg: #2d1214; --goodbg: #12261e; --surface: #0d1117; --page: #010409;
  --series-2: #e76624; --series-3: #00a888; --part: #2b2611;
  --t-kw: #ff7b72; --t-str: #a5d6ff; --t-num: #79c0ff; --t-cm: #8b949e; --t-fn: #d2a8ff;]]

style.SHARED = table.concat({
	`:root \{ color-scheme: light dark; --gutter: clamp(16px, 2.4vw, 48px);{LIGHT} }`,
	":root[data-theme=light] { color-scheme: light; }",
	`@media (prefers-color-scheme: dark) \{ :root:not([data-theme=light]) \{{DARK} } }`,
	`:root[data-theme=dark] \{ color-scheme: dark;{DARK} }`,
	"",
}, "\n") .. [==[
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--fg); font: 14px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
a { color: var(--accent); text-decoration: none; } a:hover { text-decoration: underline; }
:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
code, pre, .mono { font: 12px/1.5 ui-monospace, SFMono-Regular, Consolas, monospace; }
header { padding: 20px var(--gutter) 0; border-bottom: 1px solid var(--line); background: var(--panel); }
header .top { display: flex; flex-wrap: wrap; align-items: center; gap: 12px 24px; }
h1 { margin: 0; font-size: 20px; } h1 .logo { width: 36px; height: 36px; vertical-align: -10px; margin-right: 10px; border-radius: 8px; } h2 { font-size: 18px; margin: 16px 0 6px; } h3 { font-size: 15px; margin: 28px 0 8px; }
.muted { color: var(--muted); } .meta { margin: 4px 0 0; }
nav.kinds, nav.views { display: flex; gap: 4px; }
nav.kinds a { padding: 3px 12px; border: 1px solid var(--line); border-radius: 999px; color: var(--fg); }
nav.kinds a[aria-current] { background: var(--fg); color: var(--bg); border-color: var(--fg); }
nav.views { margin-top: 12px; overflow-x: auto; scrollbar-width: thin; }
nav.views a { padding: 8px 14px; color: var(--muted); border-bottom: 2px solid transparent; white-space: nowrap; }
nav.views a[aria-current] { color: var(--fg); border-bottom-color: var(--accent); font-weight: 600; }
main { padding: 20px var(--gutter) 48px; }
/* The layout is fluid; only running text is kept to a readable line length. */
main p, ul.notes { max-width: 100ch; }
.bar-row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin: 0 0 16px; }
.chip { display: inline-flex; gap: 6px; align-items: center; padding: 4px 12px; border: 1px solid var(--line); border-radius: 999px; color: var(--fg); }
.chip[aria-current] { border-color: var(--accent); box-shadow: inset 0 0 0 1px var(--accent); }
.chip.passed { color: var(--good-text); } .chip.failed { color: var(--bad-text); } .chip.flaky { color: var(--flaky-text); } .chip.skipped { color: var(--skip-text); }
input[type=search] { padding: 6px 10px; min-width: 280px; flex: 1; max-width: 420px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); }
details.file { border: 1px solid var(--line); border-radius: 8px; margin: 0 0 12px; overflow: hidden; }
details.file > summary { cursor: pointer; padding: 8px 12px; background: var(--panel); display: flex; gap: 12px; align-items: baseline; flex-wrap: wrap; }
details.file > summary .name { font-weight: 600; flex: 1; }
a.test { display: flex; gap: 10px; align-items: baseline; padding: 6px 12px 6px 16px; border-top: 1px solid var(--line); color: var(--fg); }
a.test:hover { background: var(--panel); text-decoration: none; }
a.test .name { flex: 1; } a.test .why { display: block; color: var(--bad-text); font-size: 12px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
.icon { display: inline-block; width: 1.2em; text-align: center; font-weight: 700; }
.icon.passed, .status.passed { color: var(--good-text); } .icon.failed, .status.failed { color: var(--bad-text); }
.icon.flaky, .status.flaky { color: var(--flaky-text); } .icon.skipped, .status.skipped { color: var(--skip-text); }
.status { font-weight: 600; }
.pill { font-size: 12px; padding: 0 8px; border-radius: 999px; border: 1px solid currentColor; }
.pill.flaky { color: var(--flaky-text); } .pill.failed { color: var(--bad-text); }
.time, .num { color: var(--muted); font-variant-numeric: tabular-nums; white-space: nowrap; }
pre { margin: 0; padding: 10px 12px; overflow-x: auto; background: var(--panel); border-radius: 6px; }
pre.error { background: var(--badbg); white-space: pre-wrap; }
.cards { display: flex; flex-wrap: wrap; gap: 12px; margin: 8px 0 20px; }
.card { border: 1px solid var(--line); border-radius: 8px; padding: 10px 16px; min-width: 150px; }
.card .value { font-size: 26px; font-weight: 600; } .card .label { color: var(--muted); font-size: 12px; }
.good { color: var(--good-text); } .fair { color: var(--flaky-text); } .poor { color: var(--bad-text); }
table.list { border-collapse: collapse; width: 100%; margin: 4px 0 8px; }
table.list th, table.list td { text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--line); vertical-align: top; }
table.list th { font-weight: 600; color: var(--muted); font-size: 12px; }
table.list td.num, table.list th.num { text-align: right; }
.meter { width: 140px; height: 8px; border-radius: 4px; background: var(--miss); overflow: hidden; }
.meter > span { display: block; height: 100%; background: currentColor; border-radius: 4px; }
table.steps { border-collapse: collapse; width: 100%; } table.steps td { padding: 3px 8px; }
table.steps td.barcell { width: 50%; } .hbar { display: block; height: 10px; background: var(--series); border-radius: 0 4px 4px 0; min-width: 2px; }
ul.logs { list-style: none; padding: 0; margin: 0; } ul.logs li { padding: 4px 0; border-bottom: 1px solid var(--line); }
ul.logs li.error code { color: var(--bad-text); } ul.logs li.warning code { color: var(--flaky-text); }
.strip { display: flex; flex-wrap: wrap; gap: 3px; }
.strip .cell { width: 20px; height: 20px; border-radius: 4px; display: inline-flex; align-items: center; justify-content: center; font-size: 11px; font-weight: 700; color: #fff; }
.cell.passed { background: var(--good); } .cell.failed { background: var(--bad); } .cell.flaky { background: var(--flaky); color: #1f2328; } .cell.skipped { background: var(--skip); }
.trace { display: grid; grid-template-columns: minmax(260px, 2fr) 3fr; gap: 12px; }
@media (max-width: 900px) { .trace { grid-template-columns: 1fr; } }
ol.commands { list-style: none; margin: 0; padding: 0; max-height: 560px; overflow-y: auto; border: 1px solid var(--line); border-radius: 6px; }
ol.commands button { all: unset; box-sizing: border-box; display: block; width: 100%; padding: 4px 8px; cursor: pointer; font: 12px/1.5 ui-monospace, SFMono-Regular, Consolas, monospace; border-bottom: 1px solid var(--line); }
ol.commands button:hover { background: var(--panel); }
ol.commands button[aria-current] { background: var(--panel); box-shadow: inset 3px 0 0 var(--accent); }
ol.commands button:focus-visible { outline: 2px solid var(--accent); outline-offset: -2px; }
.controls { display: flex; gap: 8px; align-items: center; margin: 0 0 8px; }
button.small { padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); cursor: pointer; font: inherit; }
.chart { width: 100%; height: auto; display: block; }
.chart text { fill: var(--muted); font-size: 11px; font-family: system-ui, sans-serif; }
.chart .grid { stroke: var(--line); stroke-width: 1; }
.chart .hit { fill: transparent; cursor: default; } .chart .hit:hover, .chart .hit:focus { fill: var(--fg); fill-opacity: 0.06; outline: none; }
.legend { display: flex; flex-wrap: wrap; gap: 16px; margin: 4px 0 8px; font-size: 12px; }
.legend span::before { content: ""; display: inline-block; width: 10px; height: 10px; border-radius: 2px; margin-right: 6px; vertical-align: -1px; background: var(--swatch); }
#tip { position: fixed; z-index: 10; pointer-events: none; background: var(--fg); color: var(--bg); padding: 6px 10px; border-radius: 6px; font-size: 12px; white-space: pre; box-shadow: 0 4px 12px rgba(0,0,0,.2); }
table.code { border-collapse: collapse; width: 100%; tab-size: 4; }
table.code td { padding: 0 10px; white-space: pre; vertical-align: top; font: 12px/1.6 ui-monospace, SFMono-Regular, Consolas, monospace; }
table.code td.n, table.code td.c { color: var(--muted); text-align: right; user-select: none; width: 1%; }
table.code td.b { width: 1%; white-space: nowrap; }
tr.hit { background: var(--hit); } tr.miss { background: var(--miss); }
.arm { font-size: 11px; padding: 0 6px; border-radius: 999px; border: 1px solid var(--bad-text); color: var(--bad-text); }
.empty { padding: 24px; text-align: center; color: var(--muted); border: 1px dashed var(--line); border-radius: 8px; }
.back { display: inline-block; margin: 0 0 4px; }
]==]

-- The report page's cards, pages and the rest built on SHARED.
style.REPORT = [==[
/* One spacing scale (4, 8, 12, 16, 24, 32) and one card: the page is cards on a slightly darker ground. */
:root { --radius: 10px; --gap: 16px; }
body { background: var(--page); }
main:focus { outline: none; }
.sr-only { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; border: 0; }
.skip { position: absolute; left: 8px; top: -40px; padding: 6px 12px; background: var(--fg); color: var(--bg); border-radius: 6px; z-index: 20; }
.skip:focus { top: 8px; }
button.small, a.button { display: inline-flex; align-items: center; gap: 6px; padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); cursor: pointer; font: inherit; font-size: 13px; text-decoration: none; white-space: nowrap; }
button.small:hover, a.button:hover { background: var(--panel); text-decoration: none; }
kbd { font: 11px/1 ui-monospace, SFMono-Regular, Consolas, monospace; padding: 2px 5px; border: 1px solid var(--line); border-bottom-width: 2px; border-radius: 4px; background: var(--panel); color: var(--fg); }
select { padding: 4px 8px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); font: inherit; font-size: 13px; }
.field { display: inline-flex; align-items: center; gap: 6px; color: var(--muted); font-size: 13px; }
.small { font-size: 12px; }
h4 { font-size: 13px; margin: 16px 0 8px; color: var(--muted); font-weight: 600; }
.block { margin: 24px 0; }
.block-head { display: flex; align-items: center; gap: 12px; flex-wrap: wrap; margin: 0 0 8px; }
.block-head h3 { margin: 0; flex: 1; }
.empty { padding: 16px 24px; text-align: left; line-height: 1.6; }
.empty.first { margin: 48px auto; max-width: 640px; }

/* The header: the project and the run on one line, the pages under it. */
header.app { padding: 12px var(--gutter) 0; background: var(--bg); }
header.app .top { gap: 8px 16px; }
header.app h1 { font-size: 17px; white-space: nowrap; }
header.app h1 .logo { width: 28px; height: 28px; vertical-align: -8px; margin-right: 8px; }
header.app .meta { margin: 0; font-size: 13px; }
header .tools { display: flex; gap: 6px; margin-left: auto; }
nav.kinds a { padding: 2px 10px; font-size: 13px; }
nav.views { margin-top: 8px; gap: 0; }
nav.views a { display: inline-flex; align-items: center; gap: 6px; padding: 8px 12px; white-space: nowrap; }
nav.views a:hover { color: var(--fg); text-decoration: none; }
.tab-n { font-size: 11px; font-weight: 600; line-height: 18px; padding: 0 6px; border-radius: 999px; background: var(--panel); color: var(--muted); font-variant-numeric: tabular-nums; }
.tab-n.bad { background: var(--badbg); color: var(--bad-text); }
.tab-n.warn { background: var(--panel); background: color-mix(in srgb, var(--flaky) 22%, var(--bg)); color: var(--flaky-text); }

/* The pages' grid: 12 columns from 1600px, 2 from 900px, 1 below. */
.grid { display: grid; grid-template-columns: repeat(12, minmax(0, 1fr)); gap: var(--gap); }
.grid > * { grid-column: span 12; min-width: 0; }
@media (min-width: 900px) { .grid > .c-3, .grid > .c-4, .grid > .c-6, .grid > .c-8 { grid-column: span 6; } .grid > .m-12 { grid-column: span 12; } }
@media (min-width: 1600px) { .grid > .c-3 { grid-column: span 3; } .grid > .c-4 { grid-column: span 4; } .grid > .c-8 { grid-column: span 8; } .grid > .c-6.m-12 { grid-column: span 6; } }
.cols { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 560px), 1fr)); gap: var(--gap); align-items: start; }
.cols.tight { grid-template-columns: repeat(auto-fill, minmax(min(100%, 320px), 1fr)); gap: 0 24px; }
.panel { background: var(--bg); border: 1px solid var(--line); border-radius: var(--radius); padding: 16px 20px; min-width: 0; }
.panel-head { display: flex; align-items: baseline; gap: 8px 12px; flex-wrap: wrap; margin: 0 0 12px; }
.panel-head h3 { margin: 0; font-size: 14px; flex: 1; }
.head-link { font-size: 13px; white-space: nowrap; }
.panel > .empty { border: 0; padding: 0; color: var(--muted); }
.panel > table.list:last-child, .panel > .scroll-x:last-child table { margin-bottom: 0; }
p.none { margin: 0; color: var(--muted); }
p.lead { margin: 0 0 16px; }
.scroll-x { overflow-x: auto; }
/* Scroll boxes hold their screen-reader text, which is positioned and would widen the page. */
.scroll-x, .code-wrap, .block, .panel > table.list { position: relative; }
.chart-box { width: 100%; }

/* The run's numbers: the pass rate leads, the rest line up beside it. */
.kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr)); gap: 16px 24px; align-items: end; }
.kpis.two { grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); }
.kpi .label { color: var(--muted); font-size: 12px; }
.kpi .value { font-size: 26px; font-weight: 600; line-height: 1.2; }
.kpi .sub { font-size: 12px; min-height: 18px; }
.kpi.hero { grid-column: span 2; }
.kpi.hero .value { font-size: 48px; line-height: 1.05; }
.delta { font-size: 12px; font-weight: 600; white-space: nowrap; }
.delta.good { color: var(--good-text); } .delta.bad { color: var(--bad-text); } .delta.same { color: var(--muted); font-weight: 400; }
.seg { display: flex; gap: 2px; height: 8px; margin: 16px 0 8px; border-radius: 999px; overflow: hidden; }
.seg > span { display: block; min-width: 3px; }
.seg .passed, .seg-legend .passed .swatch { background: var(--good); } .seg .failed, .seg-legend .failed .swatch { background: var(--bad); }
.seg .flaky, .seg-legend .flaky .swatch { background: var(--flaky); } .seg .skipped, .seg-legend .skipped .swatch { background: var(--skip); }
.seg-legend { display: flex; flex-wrap: wrap; gap: 4px 20px; font-size: 13px; }
.seg-legend .swatch { display: inline-block; width: 10px; height: 10px; border-radius: 2px; margin-right: 6px; vertical-align: -1px; }
.changes { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin: 12px 0 0; font-size: 13px; }
.changes .chip { padding: 2px 10px; }

/* Short lists of tests: icon, name over file, a number at the right. */
ul.rows { list-style: none; margin: 0; padding: 0; }
ul.rows li { display: flex; gap: 8px; align-items: baseline; padding: 6px 0; border-top: 1px solid var(--line); }
ul.rows li:first-child { border-top: 0; padding-top: 0; }
ul.rows .grow { flex: 1; min-width: 0; }
ul.rows .grow > a, ul.rows .sub { display: block; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
ul.rows .sub { font-size: 12px; color: var(--muted); }
ul.rows .num { font-size: 13px; }

/* Each spec file as a tile, tinted by its worst result. */
.health { display: grid; grid-template-columns: repeat(auto-fill, minmax(180px, 1fr)); gap: 6px; }
.health a { display: flex; gap: 6px; align-items: center; min-width: 0; padding: 6px 10px; border-radius: 6px; color: var(--fg); font-size: 12px;
  background: var(--panel); background: color-mix(in srgb, var(--tone) 14%, var(--bg)); box-shadow: inset 3px 0 0 var(--tone); }
.health a:hover { text-decoration: none; background: color-mix(in srgb, var(--tone) 26%, var(--bg)); }
.health a:focus-visible { outline-offset: 1px; }
.health .label { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.health .n { color: var(--muted); font-variant-numeric: tabular-nums; }
.health .passed { --tone: var(--good); } .health .failed { --tone: var(--bad); } .health .flaky { --tone: var(--flaky); } .health .skipped { --tone: var(--skip); }
.health.dense { grid-template-columns: repeat(auto-fill, 28px); gap: 4px; }
.health.dense a { width: 28px; height: 28px; padding: 0; justify-content: center; box-shadow: none; }
.health.dense .label, .health.dense .n { display: none; }
.legend-row { display: flex; flex-wrap: wrap; gap: 4px 16px; margin-top: 12px; font-size: 12px; }
.cov-row { display: grid; grid-template-columns: 80px minmax(60px, 1fr) 56px auto; gap: 10px; align-items: center; padding: 4px 0; font-size: 13px; }
.cov-row .meter { width: 100%; }
.cov-row b { text-align: right; font-variant-numeric: tabular-nums; }
.all-clear { text-align: center; padding: 40px 20px; }
.all-clear .big { font-size: 40px; line-height: 1; color: var(--good-text); }
.all-clear h3 { margin: 12px 0 4px; font-size: 18px; }
.all-clear p { margin: 0 auto; }

/* The tests: a file tree, the list, and on a wide screen the open test beside them. */
.layout { display: grid; grid-template-columns: 260px minmax(0, 1fr); gap: var(--gap); align-items: start; }
.layout.three { grid-template-columns: 280px minmax(0, 1fr) minmax(0, 1.15fr); }
.side, .pane { position: sticky; top: 12px; max-height: calc(100vh - 24px); overflow: auto; background: var(--bg); border: 1px solid var(--line); border-radius: var(--radius); }
.side { padding: 8px 0; }
.pane { padding: 16px 20px; overscroll-behavior: contain; }
.pane:focus { outline: none; }
.pane .block:first-of-type { margin-top: 16px; }
.pane-empty { padding: 24px 8px; color: var(--muted); }
.pane-empty p { margin: 0 0 8px; }
.pane-empty .seg { margin-top: 24px; }
.aside-title { font-size: 12px; color: var(--muted); margin: 0 12px 6px; font-weight: 600; text-transform: uppercase; letter-spacing: .04em; }
.tree-list { list-style: none; margin: 0; padding: 0; font-size: 13px; }
.tree-list a { display: flex; gap: 6px; align-items: baseline; padding: 2px 10px 2px calc(12px + var(--d) * 14px); color: var(--fg); }
.tree-list a:hover { background: var(--panel); text-decoration: none; }
.tree-list a[aria-current] { background: var(--panel); box-shadow: inset 3px 0 0 var(--accent); font-weight: 600; }
.tree-list a.folder .label { color: var(--muted); }
.tree-list .label { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.tree-list .n { color: var(--muted); font-variant-numeric: tabular-nums; font-size: 12px; }
.tree-list .bad { color: var(--bad-text); font-size: 12px; font-weight: 600; white-space: nowrap; }
.toolbar { display: flex; flex-wrap: wrap; gap: 8px 12px; align-items: center; margin: 0 0 8px; }
.toolbar.small-gap { gap: 6px 8px; }
.chip-row { display: flex; flex-wrap: wrap; gap: 6px; }
.chip { padding: 3px 10px; font-size: 13px; background: var(--bg); }
.chip:hover { text-decoration: none; background: var(--panel); }
.toolbar input[type=search] { min-width: 220px; max-width: 360px; }
.toolbar .buttons { display: inline-flex; gap: 6px; }
.count { margin: 0 0 8px; font-size: 12px; }
details.file { background: var(--bg); }
details.file > summary .time { margin-left: auto; }
a.test { flex-wrap: wrap; row-gap: 2px; }
a.test .name { min-width: 0; }
a.test .path { color: var(--muted); }
a.test .where { display: block; color: var(--muted); font-size: 12px; }
a.test:focus-visible { outline-offset: -2px; }
a.test[aria-current] { background: var(--panel); box-shadow: inset 3px 0 0 var(--accent); }
.pill { white-space: nowrap; align-self: center; }
.meta .pill { margin-right: 4px; }
.pill.good { color: var(--good-text); } .pill.muted { color: var(--muted); }
.mini { display: inline-flex; gap: 1px; align-self: center; }
.mini i { display: block; width: 5px; height: 14px; border-radius: 1px; background: var(--skip); }
.mini i.passed { background: var(--good); } .mini i.failed { background: var(--bad); } .mini i.flaky { background: var(--flaky); }
.mini i.missing { background: transparent; box-shadow: inset 0 0 0 1px var(--line); }
details.desc { margin: 0; }
details.desc > summary { cursor: pointer; padding: 4px 12px 4px calc(16px + var(--d) * 16px); border-top: 1px solid var(--line); color: var(--muted); font-size: 13px; font-weight: 600; }
details.desc a.test { padding-left: calc(28px + var(--d) * 16px); }
details.desc details.desc a.test { padding-left: calc(44px + var(--d) * 16px); }
.flat { border: 1px solid var(--line); border-radius: 8px; overflow: hidden; background: var(--bg); }
.flat a.test:first-child { border-top: 0; }
.more { margin: 10px 0; }
.broken { margin: 0 0 12px; }

/* One test, on its own page or in the pane. */
.detail-top { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 16px; justify-content: space-between; }
.pager { display: flex; gap: 8px; align-items: center; font-size: 13px; }
.crumbs { font-size: 13px; margin-top: 8px; }
.test-title { margin-top: 2px; overflow-wrap: anywhere; }
.actions { display: flex; flex-wrap: wrap; gap: 8px; margin: 12px 0 0; align-items: center; }
a.editor { font-size: 13px; margin-left: 8px; }
.actions a.editor { margin-left: 0; display: inline-flex; padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; color: var(--fg); }
.diff { border: 1px solid var(--line); border-radius: 6px; margin: 0 0 8px; overflow: hidden; }
.diff-label { padding: 4px 10px; font-size: 12px; background: var(--panel); border-bottom: 1px solid var(--line); }
.diff-row { display: grid; grid-template-columns: 18px 76px minmax(0, 1fr); gap: 4px; padding: 4px 10px; align-items: baseline; }
.diff-row code { white-space: pre-wrap; overflow-wrap: anywhere; }
.diff-row .key { font-size: 12px; font-weight: 600; }
.diff-row.exp .sign, .diff-row.exp .key { color: var(--good-text); } .diff-row.rec .sign, .diff-row.rec .key { color: var(--bad-text); }
mark { color: inherit; border-radius: 2px; padding: 0 1px; }
mark.del { background: var(--goodbg); box-shadow: inset 0 -2px 0 var(--good-text); } mark.ins { background: var(--badbg); box-shadow: inset 0 -2px 0 var(--bad-text); }
.snapdiff { margin: 0 0 8px; border: 1px solid var(--line); border-radius: 6px; overflow: hidden; }
.snapdiff pre { border-radius: 0; }
.snapdiff .del { color: var(--good-text); } .snapdiff .ins { color: var(--bad-text); }
.source-head { display: flex; align-items: baseline; gap: 8px; margin: 12px 0 4px; }
.code-wrap { border: 1px solid var(--line); border-radius: 6px; overflow-x: auto; }
table.snippet tr.here { background: var(--badbg); box-shadow: inset 3px 0 0 var(--bad-text); }
details.stack { margin-top: 12px; } details.stack > summary { cursor: pointer; font-weight: 600; }
ol.frames { margin: 6px 0 0; padding-left: 24px; } ol.frames li { margin: 4px 0; } ol.frames details { margin: 4px 0; }
ol.attempts { margin: 0; padding-left: 20px; } ol.attempts li { margin: 6px 0; }
ul.plain { list-style: none; margin: 0; padding: 0; } ul.plain li { padding: 3px 0; }
ul.notes { margin: 10px 0 0; padding-left: 20px; } ul.notes li { margin: 2px 0; }
.strip .cell { cursor: default; } .strip .cell.missing { background: transparent; color: var(--muted); box-shadow: inset 0 0 0 1px var(--line); }
.strip .cell.now { box-shadow: 0 0 0 2px var(--surface), 0 0 0 4px var(--fg); }
.waterfall { display: grid; gap: 2px; }
.wf-row { display: grid; grid-template-columns: minmax(120px, 30%) minmax(0, 1fr) 64px; gap: 10px; align-items: center; font-size: 13px; }
.wf-name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.wf-track { position: relative; height: 18px; border-left: 1px solid var(--line); }
.wf-bar { position: absolute; top: 4px; height: 10px; min-width: 3px; background: var(--series); border-radius: 2px; }
.wf-bar:hover, .wf-bar:focus { outline: 2px solid var(--fg); outline-offset: 1px; }
.wf-row .time { text-align: right; }
.wf-axis .wf-track { border-left: 0; border-top: 1px solid var(--line); height: 16px; }
.wf-axis .wf-track span { position: absolute; top: 0; font-size: 11px; color: var(--muted); }
.wf-axis .wf-track span:nth-child(2) { transform: translateX(-50%); }
ul.logs li { display: block; }
ul.logs li pre { margin-top: 4px; white-space: pre-wrap; overflow-wrap: anywhere; }
.lv { font-size: 12px; font-weight: 600; } .lv.error { color: var(--bad-text); } .lv.warning { color: var(--flaky-text); }

/* Charts and the other pages. */
.legend span span::before { content: none; }
.chart path.line { fill: none; stroke: var(--series); stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
.chart .dot { fill: var(--series); stroke: var(--surface); stroke-width: 2; }
.chart .cross { stroke: var(--muted); stroke-width: 1; }
.chart text.label { fill: var(--fg); font-weight: 600; }
.chart .hitarea:focus { outline: none; stroke: var(--accent); stroke-width: 1; }
details.group > summary { cursor: pointer; display: flex; gap: 10px; align-items: baseline; margin: -4px 0 12px; }
details.group:not([open]) > summary { margin-bottom: -4px; }
details.group pre { margin: 0 0 8px; }
.count-badge { min-width: 28px; text-align: center; padding: 0 6px; border-radius: 999px; background: var(--badbg); color: var(--bad-text); font-weight: 700; font-variant-numeric: tabular-nums; }
code.sig { overflow-wrap: anywhere; }
th.barcol, td.barcol { width: 22%; } td.barcol .hbar { height: 8px; }
tr.now td { background: var(--panel); }
.compare-grid { display: grid; grid-template-columns: minmax(280px, 420px) minmax(0, 1fr); gap: 24px; align-items: start; }
dl.env { display: grid; grid-template-columns: max-content 1fr; gap: 6px 24px; margin: 0; }
dl.env dt { color: var(--muted); } dl.env dd { margin: 0; overflow-wrap: anywhere; }

/* Coverage. The trend's three series are the palette's first three slots, checked for colour
   blindness in both themes; each line is named at its end, and there is a table view. */
.chart path.line.s2 { stroke: var(--series-2); } .chart path.line.s3 { stroke: var(--series-3); }
.chart .dot.s2 { fill: var(--series-2); } .chart .dot.s3 { fill: var(--series-3); }
.chart .bar { fill: var(--series); }
nav.kinds.sub { margin: 0 0 var(--gap); }
nav.kinds.sub a { display: inline-flex; align-items: center; gap: 6px; padding: 4px 14px; font-size: 13px; }
nav.kinds.sub a[aria-current] .tab-n { background: var(--bg); color: var(--fg); }
.meter.none { color: var(--skip); }
.panel .meter, .kpi .meter { display: block; }
.cell-meter .meter { display: inline-block; }
.kpi .meter { width: 100%; max-width: 220px; margin: 6px 0 4px; }
.kpis.cov-kpis { grid-template-columns: repeat(auto-fit, minmax(140px, 1fr)); }
/* A file's three numbers stay side by side, even on a phone. */
.kpis.file-kpis { grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px 24px; margin: 16px 0 0; }
.kpis.file-kpis .value { font-size: 22px; }
.kpis.cov-kpis .kpi.hero { grid-column: span 1; }
.changes .chip { gap: 4px; }
details.as-table { margin-top: 8px; font-size: 13px; }
details.as-table > summary { cursor: pointer; color: var(--muted); }
.panel.flush { padding: 0; overflow: hidden; }
.panel.flush > .empty { padding: 16px 20px; }
table.cov { margin: 0; }
table.cov th, table.cov td { padding: 6px 12px; vertical-align: middle; }
table.cov tbody tr:last-child td { border-bottom: 0; }
table.cov th button { all: unset; cursor: pointer; border-radius: 4px; }
table.cov th button:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
table.cov th[aria-sort] { color: var(--fg); }
table.cov th[aria-sort=ascending] button::after { content: " ▲"; font-size: 9px; }
table.cov th[aria-sort=descending] button::after { content: " ▼"; font-size: 9px; }
table.cov td .sub { display: block; font-size: 11px; color: var(--muted); font-weight: 400; }
table.cov td.name { min-width: 160px; }
table.cov a.cov-file { font-weight: 600; overflow-wrap: anywhere; }
table.cov tr:hover td { background: var(--panel); }
table.cov tr[aria-current] td { background: var(--panel); }
table.cov tr[aria-current] td:first-child { box-shadow: inset 3px 0 0 var(--accent); }
.pv { font-weight: 600; font-variant-numeric: tabular-nums; }
.cell-meter { display: inline-flex; align-items: center; gap: 8px; } .cell-meter .meter { width: 56px; height: 6px; }
.ranges { display: block; max-width: 32ch; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--muted); }
.layout.three .col-ranges { display: none; }
.layout.cov.three { grid-template-columns: 260px minmax(0, 1fr) minmax(0, 1.35fr); }
.cov-key { display: inline-flex; gap: 10px; margin-left: auto; font-weight: 600; }
.src-tools { display: flex; flex-wrap: wrap; gap: 8px 12px; align-items: center; margin: 0 0 8px; font-size: 13px; }
.src-tools .legend { margin: 0 0 0 auto; }
.src-tools .legend span::before { box-shadow: inset 0 0 0 1px var(--line); }
details.fns { margin: 16px 0; }
details.fns > summary { cursor: pointer; display: flex; align-items: baseline; gap: 8px; }
details.fns > summary::before { content: "▸"; color: var(--muted); } details.fns[open] > summary::before { content: "▾"; }
details.fns > summary h3 { margin: 0; display: inline; }
table.code td.c b { font-weight: 600; }
tr.part { background: var(--part); }
tr.at td:first-child { box-shadow: inset 3px 0 0 var(--accent); }
.arm { white-space: nowrap; cursor: default; } .arm.ok { border-color: var(--good-text); color: var(--good-text); }
.t-kw { color: var(--t-kw); } .t-str { color: var(--t-str); } .t-num { color: var(--t-num); } .t-cm { color: var(--t-cm); font-style: italic; } .t-fn { color: var(--t-fn); }

/* The shortcuts. */
.overlay { position: fixed; inset: 0; background: rgba(0, 0, 0, .45); display: flex; align-items: center; justify-content: center; z-index: 30; padding: 16px; }
.overlay[hidden] { display: none; }
.dialog { background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 10px; padding: 16px 20px; max-width: 560px; width: 100%; box-shadow: 0 12px 40px rgba(0, 0, 0, .3); }
.dialog-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; }
.dialog-head h2 { margin: 0; }
table.keys td:first-child { white-space: nowrap; width: 1%; }

@media (max-width: 1100px) { .compare-grid { grid-template-columns: minmax(0, 1fr); } }
@media (max-width: 900px) {
  :root { --gap: 12px; }
  .layout { grid-template-columns: minmax(0, 1fr); }
  .block { overflow-x: auto; }
  .side { position: static; max-height: 220px; }
  .toolbar input[type=search] { min-width: 0; max-width: none; width: 100%; flex-basis: 100%; }
  .wf-row { grid-template-columns: minmax(80px, 34%) minmax(0, 1fr) 52px; }
  .kpi.hero .value { font-size: 40px; }
  header .tools { margin-left: 0; }
  a.test .mini { display: none; }
  .panel { padding: 12px 14px; }
  .panel > table.list, .panel > .scroll-x { display: block; overflow-x: auto; }
  .cov-row { grid-template-columns: 72px minmax(40px, 1fr) 52px; } .cov-row .small { display: none; }
  .col-ranges { display: none; }
  .cov-key { margin-left: 0; }
  .src-tools .legend { margin: 0; }
}
@media (prefers-reduced-motion: reduce) { * { transition: none !important; animation: none !important; scroll-behavior: auto !important; } }
@media print {
  header nav.kinds, header .tools, nav.views, .side, .toolbar, .skip, .pager, .actions, .controls, button, #tip { display: none !important; }
  body { background: #fff; }
  .layout, .layout.three { display: block; }
  .pane { position: static; max-height: none; overflow: visible; border: 0; padding: 0; margin-top: 24px; }
  .grid { display: block; } .grid > * { margin: 0 0 12px; }
  details.file, .panel, .diff, details.group { break-inside: avoid; }
  a { color: inherit; }
  main { padding: 0; }
}
]==] .. `@media print \{ html:root, html:root:not([data-theme=light]), html:root[data-theme] \{ color-scheme: light;{LIGHT} } }\n`

return style
