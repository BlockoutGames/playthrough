--!strict
-- The coverage site's own stylesheet, written after the report's shared one
-- (report/style.luau) into _playthrough/coverage.css.

return [==[
h1 .logo { width: 36px; height: 36px; vertical-align: -10px; margin-right: 10px; border-radius: 8px; }
:root { --part: #fff8c5; --t-kw: #cf222e; --t-str: #0a3069; --t-num: #0550ae; --t-cm: #6e7781; --t-fn: #8250df;
  --s1: #257de0; --s2: #f47230; --s3: #00b894; }
@media (prefers-color-scheme: dark) { :root { --part: #2b2611; --t-kw: #ff7b72; --t-str: #a5d6ff; --t-num: #79c0ff;
  --t-cm: #8b949e; --t-fn: #d2a8ff; --s1: #338ced; --s2: #e76624; --s3: #00a888; } }
nav.sub { padding: 16px var(--gutter) 0; } nav.sub a { font-size: 13px; }
.crumbs { margin: 0 0 12px; font-size: 13px; } .crumbs [aria-current] { font-weight: 600; }
.card { min-width: 190px; flex: 1; max-width: 420px; } .card .meter { width: 100%; margin: 6px 0 4px; }
.delta { font-size: 12px; font-weight: 600; } .delta.up { color: var(--good-text); } .delta.down { color: var(--bad-text); }
.muted.meter, .meter.muted { color: var(--skip); }
.section { margin: 28px 0; } .section-head { display: flex; align-items: center; gap: 12px; flex-wrap: wrap; }
.section-head h3 { margin: 0; flex: 1; } .section > h3 { margin-top: 0; }
.grid2 { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 380px), 1fr)); gap: 0 32px; }
/* On a phone the wide tables scroll inside themselves instead of widening the page. */
@media (max-width: 700px) { table.list { display: block; overflow-x: auto; position: relative; } input[type=search] { min-width: 0; } }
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
