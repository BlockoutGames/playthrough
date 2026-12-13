import { dur, level, pct, plural, ratio, short, split } from "../lib/format.ts";
import { link } from "../lib/route.ts";
import { covCtx } from "../model/coverage.ts";
import { RANK, failedOf, keptRuns, passRate, slowestOf, statusOf, unstableOf, type Ctx } from "../model/run.ts";
import { Calm, Card, Delta, LEVEL_TEXT, Meter, More, STATUS, Stat, StatusIcon, cx, type AnyStatus } from "../ui/kit.tsx";
import { BrokenItem, Rows, TestItem } from "../ui/tests.tsx";
import { Carried, covFileHref } from "./coverage/shared.tsx";
import { envRows } from "./Environment.tsx";
import { FIRST_RUN, PassRateChart, TimeChart } from "./trends.tsx";

const N = 5;

/** The split of a run by status as one thin bar, with each part named and counted below. */
export function StatusBar({ c }: { c: Ctx }) {
	const t = c.totals;
	const parts: [AnyStatus, number][] = [
		["passed", t.passed],
		["flaky", t.flaky],
		["failed", t.failed + t.broken],
		["skipped", t.skipped],
	];
	const all = parts.reduce((s, p) => s + p[1], 0);
	const label = parts.map((p) => p[1] + " " + STATUS[p[0]].label.toLowerCase()).join(", ");
	return (
		<div>
			{all > 0 && (
				<div role="img" aria-label={label} class="flex h-2 gap-[2px] overflow-hidden rounded-full">
					{parts
						.filter((p) => p[1] > 0)
						.map((p) => (
							<span key={p[0]} class={STATUS[p[0]].bg} style={{ flex: p[1] }} data-tip={STATUS[p[0]].label + ": " + p[1] + " (" + pct((p[1] / all) * 100) + ")"} />
						))}
				</div>
			)}
			<div class="mt-2.5 flex flex-wrap gap-x-5 gap-y-1 text-xs">
				{parts.map(([s, n]) => (
					<span key={s} class="inline-flex items-center gap-1.5 text-muted">
						<StatusIcon status={s} size={13} />
						{STATUS[s].label}
						<b class="num font-semibold text-fg">{n}</b>
						{s === "failed" && t.broken > 0 && <span>({plural(t.broken, "file")} did not run)</span>}
					</span>
				))}
			</div>
		</div>
	);
}

function Summary({ c }: { c: Ctx }) {
	const t = c.totals, b = c.before, rate = passRate(t), cov = c.run.coverage;
	const counts = { new: 0, still: 0, fixed: 0, added: 0 };
	c.tests.forEach((x) => x.change && counts[x.change]++);
	const bAll = b ? b.passed + b.failed + b.flaky + b.skipped : null;
	const rateLevel = rate == null ? "none" : rate >= 90 ? "good" : rate >= 60 ? "fair" : "poor";
	return (
		<Card>
			<div class="grid grid-cols-2 gap-x-8 gap-y-5 sm:grid-cols-4 xl:grid-cols-[1.6fr_repeat(6,1fr)]">
				<Stat
					big
					label="Pass rate"
					class="col-span-2 sm:col-span-4 xl:col-span-1"
					value={<span class={LEVEL_TEXT[rateLevel]}>{pct(rate)}</span>}
					sub={
						<>
							<Delta now={rate} before={b ? passRate(b) : null} upIsGood format={(d) => d.toFixed(1) + " pts"} />
							<span>{t.all ? plural(t.passed + t.flaky, "test") + " of " + (t.all - t.skipped) + " that ran passed" : "nothing ran"}</span>
						</>
					}
				/>
				<Stat label="Tests" value={<span class="num">{t.all}</span>} sub={<Delta now={t.all} before={bAll} upIsGood={null} format={String} />} />
				<Stat label="Failed" value={<span class={cx("num", t.failed + t.broken > 0 && "text-fail-text")}>{t.failed + t.broken}</span>} sub={b && <Delta now={t.failed + t.broken} before={failedOf(b)} upIsGood={false} format={String} />} />
				<Stat label="Flaky" value={<span class={cx("num", t.flaky > 0 && "text-flaky-text")}>{t.flaky}</span>} sub={b && <Delta now={t.flaky} before={b.flaky || 0} upIsGood={false} format={String} />} />
				<Stat label="Skipped" value={<span class="num">{t.skipped}</span>} sub={b && <Delta now={t.skipped} before={b.skipped || 0} upIsGood={null} format={String} />} />
				<Stat label="Duration" value={dur(c.run.seconds)} sub={b && <Delta now={c.run.seconds} before={b.seconds} upIsGood={false} format={dur} />} />
				{cov ? (
					<Stat
						label="Line coverage"
						value={<a href={link({ view: "coverage", cv: "overview" })} class={cx("hover:no-underline", LEVEL_TEXT[level(cov.watermarks, cov.percent)])}>{pct(cov.percent)}</a>}
						sub={<span>{cov.from ? "from " + short(cov.from) : cov.covered + " of " + cov.total + " lines"}</span>}
					/>
				) : (
					<Stat label="Line coverage" value={<span class="text-faint">–</span>} sub={<a href={link({ view: "coverage" })}>not measured</a>} />
				)}
			</div>
			<div class="mt-6">
				<StatusBar c={c} />
			</div>
			<div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-line pt-3 text-xs text-muted">
				{b ? (
					<>
						<span>Since the last run ({short(b.at)}):</span>
						{counts.new + counts.still + counts.fixed + counts.added === 0 && <span>no test changed its result.</span>}
						{counts.new > 0 && <a href={link({ view: "tests", test: "", s: "new" })} class="font-medium text-fail-text">{plural(counts.new, "new failure")}</a>}
						{counts.still > 0 && <a href={link({ view: "tests", test: "", s: "failed" })} class="text-fail-text">{counts.still} still failing</a>}
						{counts.fixed > 0 && <a href={link({ view: "tests", test: "", s: "fixed" })} class="text-pass-text">{counts.fixed} fixed</a>}
						{counts.added > 0 && <span>{plural(counts.added, "new test")}</span>}
					</>
				) : (
					<span>This is the first run kept for these tests. Run again, keeping the report folder, to see what changed.</span>
				)}
			</div>
		</Card>
	);
}

function Attention({ c }: { c: Ctx }) {
	const fresh = c.tests.filter((t) => t.change === "new");
	const failing = c.tests.filter((t) => t.status === "failed");
	const broken = c.run.results.filter((f) => f.error);
	const unstable = unstableOf(c);
	const lists = [];
	if (fresh.length)
		lists.push(
			<Card key="new" title={<>New failures <span class="num font-normal text-muted">{fresh.length}</span></>} action={<More href={link({ view: "tests", test: "", s: "new" })}>All</More>}>
				<Rows>{fresh.slice(0, N).map((t) => <TestItem key={t.key} t={t} right={dur(t.x.seconds)} />)}</Rows>
			</Card>,
		);
	if (failing.length + broken.length)
		lists.push(
			<Card key="failing" title={<>Failing <span class="num font-normal text-muted">{failing.length + broken.length}</span></>} action={<More href={link({ view: "failures" })}>Failures</More>}>
				<Rows>
					{broken.slice(0, N).map((f) => <BrokenItem key={f.file} f={f} />)}
					{failing.slice(0, Math.max(0, N - broken.length)).map((t) => <TestItem key={t.key} t={t} right={dur(t.x.seconds)} />)}
				</Rows>
			</Card>,
		);
	if (unstable.length)
		lists.push(
			<Card key="unstable" title={<>Most unstable <span class="num font-normal text-muted">{unstable.length}</span></>} action={<More href={link({ view: "flaky" })}>Flaky</More>}>
				<Rows>{unstable.slice(0, N).map((o) => <TestItem key={o.t.key} t={o.t} right={pct(o.st.rate) + " unstable"} />)}</Rows>
			</Card>,
		);
	if (!lists.length) {
		const runs = c.runs.length;
		return (
			<div class="flex items-center gap-2.5 rounded-lg border border-line bg-surface px-4 py-3">
				<StatusIcon status="passed" size={16} />
				<span>
					<b class="font-semibold">All clear.</b>{" "}
					<span class="text-muted">
						Nothing failed{runs > 1 ? ", and no test changed between passing and failing in the last " + plural(runs, "run") : ""}.
					</span>
				</span>
			</div>
		);
	}
	return <div class={cx("grid gap-4", lists.length === 1 ? "" : lists.length === 2 ? "lg:grid-cols-2" : "lg:grid-cols-3")}>{lists}</div>;
}

/** Each spec file as a cell marked with its worst result, worst first. */
function Health({ c }: { c: Ctx }) {
	const NAMES: AnyStatus[] = ["failed", "flaky", "skipped", "passed"];
	const files = c.run.results
		.map((f) => {
			const counts: Record<string, number> = {};
			let worst = f.error ? 0 : f.tests.length ? 3 : 2;
			for (const x of f.tests) {
				const s = statusOf(x);
				counts[s] = (counts[s] || 0) + 1;
				worst = Math.min(worst, RANK[s]);
			}
			const what = f.error ? "did not run" : NAMES.filter((s) => counts[s]).map((s) => counts[s] + " " + STATUS[s].label.toLowerCase()).join(", ") || "no tests";
			return { f, worst, text: f.file + "\n" + what + "\nTook " + dur(f.seconds) };
		})
		.sort((a, b) => a.worst - b.worst || a.f.file.localeCompare(b.f.file));
	if (!files.length) return <Calm>No spec files ran.</Calm>;
	const dense = files.length > 48;
	return (
		<div class={dense ? "flex flex-wrap gap-1" : "grid grid-cols-[repeat(auto-fill,minmax(200px,1fr))] gap-x-4"}>
			{files.map((o) => {
				const status = NAMES[o.worst];
				const href = link({ view: "tests", test: "", in: o.f.file });
				return dense ? (
					<a key={o.f.file} href={href} data-tip={o.text} aria-label={o.text.replace(/\n/g, ", ")} class={cx("flex size-6 items-center justify-center rounded hover:bg-hover", o.worst < 2 && (o.worst ? "bg-flaky-wash" : "bg-fail-wash"))}>
						<StatusIcon status={status} size={14} />
					</a>
				) : (
					<a key={o.f.file} href={href} data-tip={o.text} class="flex min-w-0 items-center gap-2 border-b border-line py-1.5 text-fg hover:text-accent hover:no-underline">
						<StatusIcon status={status} size={14} />
						<span class="min-w-0 flex-1 truncate">{split(o.f.file)[1]}</span>
						<span class="num text-xs text-faint">{o.f.tests.length}</span>
					</a>
				);
			})}
		</div>
	);
}

function CoverageSummary({ c }: { c: Ctx }) {
	const k = covCtx(c), cov = k.cov;
	const rows: [string, number, number][] = [
		["Lines", cov.covered, cov.total],
		["Functions", cov.functionsCovered, cov.functionsTotal],
		["Branches", cov.branchesCovered, cov.branchesTotal],
	];
	const gap = k.files.filter((f) => f.unrun > 0).sort((x, y) => y.unrun - x.unrun)[0];
	const meets = cov.percent + 1e-9 >= cov.threshold;
	return (
		<div class="space-y-3">
			<Carried cov={cov} />
			{rows.map(([name, covered, total]) => {
				const p = ratio(covered, total), l = level(cov.watermarks, p);
				return (
					<div key={name} class="grid grid-cols-[80px_1fr_56px] items-center gap-3">
						<span class="text-muted">{name}</span>
						<Meter p={p} level={l} label={pct(p) + " of " + name.toLowerCase()} />
						<span class={cx("num text-right font-medium", LEVEL_TEXT[l])} title={total ? covered + " of " + total : "none to measure"}>
							{pct(p)}
						</span>
					</div>
				);
			})}
			{cov.threshold > 0 && (
				<p class={cx("flex items-center gap-1.5 text-xs", meets ? "text-pass-text" : "text-fail-text")}>
					<StatusIcon status={meets ? "passed" : "failed"} size={13} />
					{meets ? "Meets" : "Below"} the minimum of {cov.threshold}% of lines
				</p>
			)}
			{gap && (
				<p class="text-xs text-muted">
					Biggest gap: <a href={covFileHref(gap.file)}>{split(gap.file)[1]}</a>, {plural(gap.unrun, "line")} not run
				</p>
			)}
		</div>
	);
}

export function Dashboard({ c }: { c: Ctx }) {
	const runs = keptRuns(c), slow = slowestOf(c), cov = c.run.coverage;
	const env = envRows(c);
	const runRows = env.run.slice(0, 4).concat(env.system.filter((p) => p[0] === "Branch" || p[0] === "Commit" || p[0] === "CI"));
	return (
		<div class="space-y-4">
			<Summary c={c} />
			<Attention c={c} />
			<div class="grid gap-4 xl:grid-cols-12">
				{runs.length < 2 ? (
					<Card title="Trends" class="xl:col-span-8">
						{FIRST_RUN}
					</Card>
				) : (
					<>
						<Card title="Pass rate" class="xl:col-span-4" action={<More href={link({ view: "history" })}>History</More>}>
							<PassRateChart runs={runs} />
						</Card>
						<Card title="Time per run" class="xl:col-span-4" action={<More href={link({ view: "performance" })}>Performance</More>}>
							<TimeChart runs={runs} />
						</Card>
					</>
				)}
				<Card title="Slowest tests" class="xl:col-span-4" action={slow.length > 0 && <More href={link({ view: "performance" })}>All</More>}>
					{slow.length ? <Rows>{slow.slice(0, N).map((t) => <TestItem key={t.key} t={t} right={dur(t.x.seconds)} />)}</Rows> : <Calm>No tests ran.</Calm>}
				</Card>
			</div>
			<div class="grid gap-4 xl:grid-cols-12">
				<Card title={<>Spec files <span class="num font-normal text-muted">{c.run.results.length}</span></>} class={cov ? "xl:col-span-6" : "xl:col-span-8"} action={<More href={link({ view: "tests", test: "" })}>Tests</More>}>
					<Health c={c} />
				</Card>
				{cov && (
					<Card title="Coverage" class="xl:col-span-3" action={<More href={link({ view: "coverage", cv: "overview" })}>Coverage</More>}>
						<CoverageSummary c={c} />
					</Card>
				)}
				<Card title="Run" class={cov ? "xl:col-span-3" : "xl:col-span-4"} action={<More href={link({ view: "environment" })}>Environment</More>}>
					<DlRows rows={runRows} />
				</Card>
			</div>
		</div>
	);
}

function DlRows({ rows }: { rows: [string, preact.ComponentChildren][] }) {
	return (
		<dl class="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1.5 text-[13px]">
			{rows.map(([k, v]) => (
				<div key={k} class="contents">
					<dt class="text-muted">{k}</dt>
					<dd class="min-w-0 truncate">{v}</dd>
				</div>
			))}
		</dl>
	);
}
