import { level, pct, plural, pts, ratio, short, when } from "../../lib/format.ts";
import { go, link, type Route } from "../../lib/route.ts";
import { covCtx, floor, metric, runFiles, type CovCtx, type CovFile } from "../../model/coverage.ts";
import type { Ctx } from "../../model/run.ts";
import { BarChart, Legend, LineChart } from "../../ui/charts.tsx";
import { Calm, Card, Delta, LEVEL_TEXT, Meter, More, Select, Stat, StatusIcon, cx } from "../../ui/kit.tsx";
import { ticker } from "../trends.tsx";
import { covFileHref } from "./shared.tsx";

const SERIES = [
	{ key: "l", name: "Lines", color: "var(--series-1)" },
	{ key: "f", name: "Functions", color: "var(--series-2)" },
	{ key: "b", name: "Branches", color: "var(--series-3)" },
] as const;

function Totals({ k }: { k: CovCtx }) {
	const cov = k.cov, b = k.before;
	const [min, setting] = floor(cov);
	const below = k.files.filter((f) => f.lp != null && f.lp + 1e-9 < min).length;
	const full = k.files.filter((f) => f.full).length;
	const tile = (label: string, key: "l" | "f" | "b", covered: number, total: number, unit: string, big?: boolean) => {
		const p = ratio(covered, total), l = level(cov.watermarks, p);
		return (
			<Stat
				big={big}
				label={label}
				value={<span class={LEVEL_TEXT[l]}>{pct(p)}</span>}
				sub={
					<>
						{b && p != null && <Delta now={p} before={metric(b, key)} upIsGood format={pts} />}
						<span>{total ? covered + " of " + total + " " + unit : "none to measure"}</span>
					</>
				}
			/>
		);
	};
	const m = cov.minimums;
	const checks: { name: string; p: number | null; min: number; setting: string }[] = [];
	if (cov.threshold > 0) checks.push({ name: "Lines", p: cov.percent, min: cov.threshold, setting: "lines" });
	if (m && m.functions > 0) checks.push({ name: "Functions", p: ratio(cov.functionsCovered, cov.functionsTotal), min: m.functions, setting: "functions" });
	if (m && m.branches > 0) checks.push({ name: "Branches", p: ratio(cov.branchesCovered, cov.branchesTotal), min: m.branches, setting: "branches" });
	return (
		<Card>
			<div class="grid grid-cols-2 gap-x-8 gap-y-5 md:grid-cols-4 xl:grid-cols-[1.4fr_1fr_1fr_1fr]">
				<div class="col-span-2 md:col-span-1">
					{tile("Lines", "l", cov.covered, cov.total, "lines run", true)}
					<Meter p={cov.percent} level={level(cov.watermarks, cov.percent)} label={pct(cov.percent) + " of lines run"} class="mt-3 max-w-xs" />
				</div>
				{tile("Functions", "f", cov.functionsCovered, cov.functionsTotal, "called")}
				{tile("Branches", "b", cov.branchesCovered, cov.branchesTotal, "arms taken")}
				{cov.html && (
					<Stat
						label="Files"
						value={<span class="num">{k.files.length}</span>}
						sub={
							<>
								<span>{full} fully covered</span>
								{below > 0 ? (
									<a href={link({ cv: "files", co: "lines", cq: "", cin: "" })} class="text-fail-text">
										{plural(below, "file")} below {min}%
									</a>
								) : (
									<span>none below {min}%</span>
								)}
							</>
						}
					/>
				)}
			</div>
			<div class="mt-5 flex flex-wrap items-center gap-x-4 gap-y-1.5 border-t border-line pt-3 text-xs text-muted">
				{checks.length === 0 && !(m && m.perFile > 0) ? (
					<span>
						No minimums are set, so coverage never fails the run. Set them under <code>[coverage]</code> in playthrough.toml.
					</span>
				) : (
					<>
						{checks.map((ch) => {
							const ok = (ch.p ?? 100) + 1e-9 >= ch.min;
							return (
								<span key={ch.name} class="inline-flex items-center gap-1.5">
									<StatusIcon status={ok ? "passed" : "failed"} size={13} />
									{ch.name} {pct(ch.p)} {ok ? "meets" : "is below"} {ch.min}% <code class="text-faint">{ch.setting}</code>
								</span>
							);
						})}
						{m && m.perFile > 0 && (
							<span class="inline-flex items-center gap-1.5">
								<StatusIcon status={setting === "perFile" && below ? "failed" : "passed"} size={13} />
								{below ? plural(below, "file") + " below " : "Every file reaches "}
								{m.perFile}% <code class="text-faint">perFile</code>
							</span>
						)}
					</>
				)}
				{!b && <span>The change since the last run shows from the next run with <code>--coverage</code>.</span>}
			</div>
		</Card>
	);
}

function Trend({ k }: { k: CovCtx }) {
	if (k.runs.length < 2)
		return (
			<Card title="Trend">
				<Calm>The trend starts with the second run with <code>--coverage</code>. Keep the report folder between runs, in CI too.</Calm>
			</Card>
		);
	const points = k.runs.map((r) => {
		const p: any = { at: r.at };
		for (const s of SERIES) p[s.key] = metric(r, s.key);
		p.tip = when(r.at) + (r.now ? " (this run)" : "") + "\n" + SERIES.map((s) => s.name + ": " + pct(p[s.key]) + " (" + (r[s.key][0] ?? 0) + "/" + (r[s.key][1] ?? 0) + ")").join("\n");
		return p;
	});
	return (
		<Card title="Trend" action={<span>{plural(k.runs.length, "run")}</span>}>
			<Legend items={SERIES.map((s) => ({ key: s.key, name: s.name, color: s.color }))} />
			<LineChart points={points} series={[...SERIES]} min={0} max={100} format={(v) => Math.round(v) + "%"} label="Coverage per run: lines, functions and branches" tick={ticker(k.runs)} />
			<details class="mt-2 text-xs">
				<summary class="cursor-pointer text-muted hover:text-fg">Show as a table</summary>
				<table class="num mt-2 w-full">
					<thead class="text-left text-muted">
						<tr>
							<th class="py-1 font-medium">Run</th>
							{SERIES.map((s) => (
								<th key={s.key} class="py-1 text-right font-medium">{s.name}</th>
							))}
						</tr>
					</thead>
					<tbody class="divide-y divide-line">
						{points
							.slice()
							.reverse()
							.map((p, i) => (
								<tr key={i}>
									<td class="py-1">{when(p.at)}</td>
									{SERIES.map((s) => (
										<td key={s.key} class="py-1 text-right">{pct(p[s.key])}</td>
									))}
								</tr>
							))}
					</tbody>
				</table>
			</details>
		</Card>
	);
}

/** How many files fall in each tenth of line coverage. */
function Spread({ k }: { k: CovCtx }) {
	const bins = Array.from({ length: 10 }, (_, i) => ({ i, files: [] as string[] }));
	for (const f of k.files) if (f.lp != null) bins[Math.min(9, Math.floor(f.lp / 10))].files.push(f.file);
	const most = Math.ceil(Math.max(1, ...bins.map((b) => b.files.length)) / 2) * 2;
	const color = (i: number) => {
		const l = level(k.cov.watermarks, i * 10 + 9.9);
		return l === "good" ? "var(--pass)" : l === "fair" ? "var(--flaky)" : "var(--fail)";
	};
	return (
		<Card title="Files by line coverage">
			<BarChart
				items={bins}
				keys={bins.map((b) => ({ key: String(b.i), color: color(b.i) }))}
				value={(b, key) => (String(b.i) === key ? b.files.length : 0)}
				max={most}
				format={(v) => String(Math.round(v))}
				tick={(b) => b.i * 10 + "%"}
				label="Files by line coverage, in tenths"
				tip={(b) => {
					const n = b.files.length;
					return b.i * 10 + "–" + (b.i === 9 ? 100 : b.i * 10 + 9) + "%: " + plural(n, "file") + (n ? "\n" + b.files.slice(0, 8).join("\n") + (n > 8 ? "\n… and " + (n - 8) + " more" : "") : "");
				}}
			/>
		</Card>
	);
}

function Gaps({ k }: { k: CovCtx }) {
	const gaps = k.files.filter((f) => f.unrun > 0).sort((a, b) => b.unrun - a.unrun || (a.file < b.file ? -1 : 1));
	return (
		<Card title="Biggest gaps" action={gaps.length > 8 && <More href={link({ cv: "files", co: "-unrun", cq: "", cin: "" })}>All {gaps.length}</More>}>
			{gaps.length ? (
				<ul class="divide-y divide-line">
					{gaps.slice(0, 8).map((f) => (
						<li key={f.file} class="flex items-center gap-3 py-2">
							<span class="min-w-0 flex-1">
								<a href={covFileHref(f.file)} class="block truncate text-fg hover:text-accent">{f.file}</a>
								<span class="block truncate font-mono text-2xs text-muted" title={f.ranges}>
									{f.ranges}
								</span>
							</span>
							<span class="num shrink-0 text-xs text-muted">{plural(f.unrun, "line")}</span>
							<span class={cx("num w-14 shrink-0 text-right text-xs font-medium", LEVEL_TEXT[level(k.cov.watermarks, f.lp)])}>{pct(f.lp)}</span>
						</li>
					))}
				</ul>
			) : (
				<Calm ok>Every measured line ran.</Calm>
			)}
		</Card>
	);
}

function Compare({ k, r }: { k: CovCtx; r: Route }) {
	const earlier = k.runs.slice(0, -1);
	if (!earlier.length)
		return (
			<Card title="Compare with an earlier run">
				<Calm>There is no earlier run with coverage to compare with yet.</Calm>
			</Card>
		);
	const then = earlier.find((e) => String(e.at) === r.ccmp) || earlier[earlier.length - 1];
	const old = runFiles(k, then);
	const down: { f: CovFile; a: number }[] = [], up: { f: CovFile; a: number }[] = [], added: CovFile[] = [], removed: string[] = [];
	for (const f of k.files) {
		const was = old[f.file];
		if (!was) {
			if (k.cov.html) added.push(f);
			continue;
		}
		const a = ratio(was[0], was[1]);
		if (a != null && f.lp != null && Math.abs(f.lp - a) >= 0.05) (f.lp < a ? down : up).push({ f, a });
	}
	for (const file of Object.keys(old)) if (!k.now.files![file] && k.cov.html) removed.push(file);
	down.sort((p, q) => p.f.lp! - p.a - (q.f.lp! - q.a));
	up.sort((p, q) => q.f.lp! - q.a - (p.f.lp! - p.a));
	const part = (title: string, items: any[], row: (o: any) => preact.ComponentChildren) =>
		items.length > 0 && (
			<div key={title}>
				<h4 class="mt-4 mb-1 text-xs font-medium text-muted">
					{title} <span class="num">({items.length})</span>
				</h4>
				<ul class="divide-y divide-line">
					{items.slice(0, 20).map(row)}
					{items.length > 20 && <li class="py-1.5 text-xs text-muted">… and {items.length - 20} more</li>}
				</ul>
			</div>
		);
	const moved = (o: { f: CovFile; a: number }) => (
		<li key={o.f.file} class="flex items-center gap-3 py-1.5">
			<a href={covFileHref(o.f.file)} class="min-w-0 flex-1 truncate text-fg hover:text-accent">{o.f.file}</a>
			<span class="num shrink-0 text-xs text-muted">
				{pct(o.a)} → {pct(o.f.lp)}
			</span>
			<span class="w-16 shrink-0 text-right">
				<Delta now={o.f.lp} before={o.a} upIsGood format={pts} title="Against the run compared with" />
			</span>
		</li>
	);
	const body = [
		part("Went down", down, moved),
		part("Went up", up, moved),
		part("New files", added, (f: CovFile) => (
			<li key={f.file} class="flex items-center gap-3 py-1.5">
				<a href={covFileHref(f.file)} class="min-w-0 flex-1 truncate">{f.file}</a>
				<span class="num text-xs text-muted">{pct(f.lp)}</span>
			</li>
		)),
		part("No longer measured", removed, (file: string) => (
			<li key={file} class="truncate py-1.5 text-muted">{file}</li>
		)),
	].filter(Boolean);
	return (
		<Card
			title="Compare with an earlier run"
			action={
				<Select
					label="With"
					value={String(then.at)}
					onChange={(v) => go({ ccmp: v }, true)}
					options={earlier
						.slice()
						.reverse()
						.map((e) => [String(e.at), short(e.at) + " · lines " + pct(metric(e, "l"))])}
				/>
			}
		>
			<table class="num w-full text-[13px]">
				<thead class="text-xs text-muted">
					<tr>
						<th class="py-1 text-left font-medium" />
						<th class="py-1 text-right font-medium">Then</th>
						<th class="py-1 text-right font-medium">Now</th>
						<th class="py-1 text-right font-medium">Change</th>
					</tr>
				</thead>
				<tbody class="divide-y divide-line">
					{SERIES.map((s) => {
						const a = metric(then, s.key), b = metric(k.now, s.key);
						return (
							<tr key={s.key}>
								<td class="py-1.5">{s.name}</td>
								<td class="py-1.5 text-right">{pct(a)}</td>
								<td class="py-1.5 text-right">{pct(b)}</td>
								<td class="py-1.5 text-right">{a != null && b != null && <Delta now={b} before={a} upIsGood format={pts} title="Against the run compared with" />}</td>
							</tr>
						);
					})}
				</tbody>
			</table>
			{body.length ? body : <p class="mt-3 text-muted">No file changed its line coverage.</p>}
		</Card>
	);
}

export function CoverageOverview({ c, r }: { c: Ctx; r: Route }) {
	const k = covCtx(c);
	if (!k.cov.html)
		return (
			<div class="space-y-4">
				<Totals k={k} />
				<Trend k={k} />
				<Calm>
					The files are not in this report: <code>formats</code> under <code>[coverage]</code> in playthrough.toml leaves out <code>"html"</code>. Add it to see each file, its source and its lines not run here.
				</Calm>
			</div>
		);
	return (
		<div class="space-y-4">
			<Totals k={k} />
			<div class="grid gap-4 xl:grid-cols-12">
				<div class="xl:col-span-7">
					<Trend k={k} />
				</div>
				<div class="xl:col-span-5">
					<Spread k={k} />
				</div>
			</div>
			<div class="grid gap-4 xl:grid-cols-2">
				<Gaps k={k} />
				<Compare k={k} r={r} />
			</div>
		</div>
	);
}
