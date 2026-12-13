import type { ComponentChildren } from "preact";
import { dur, pct, plural, short, when } from "../lib/format.ts";
import { go, type Route } from "../lib/route.ts";
import { failedOf, keptRuns, passRate, wasIn, type Ctx, type Test } from "../model/run.ts";
import { Calm, Card, Delta, Pill, Select, StatusIcon } from "../ui/kit.tsx";
import { testHref } from "../ui/tests.tsx";
import { FIRST_RUN, PassRateChart, StatusChart, TimeChart } from "./trends.tsx";

const TD = "px-3 py-2 text-right";

function TestLink({ t }: { t: Test }) {
	return (
		<span class="flex min-w-0 items-center gap-2">
			<StatusIcon status={t.status} size={14} />
			<a href={testHref(t)} class="min-w-0 truncate text-fg hover:text-accent" title={t.id}>
				{t.x.name}
			</a>
			<span class="hidden min-w-0 shrink truncate text-xs text-muted 2xl:inline">{t.f.file}</span>
		</span>
	);
}

function Compare({ c, r }: { c: Ctx; r: Route }) {
	const choices = c.runs.map((_, i) => i).filter((i) => i !== c.cur);
	if (!choices.length)
		return (
			<Card title="Compare with an earlier run">
				<Calm>There is no earlier run to compare with yet. Run again, keeping the report folder: the last runs are kept in <code>data/history.json</code>.</Calm>
			</Card>
		);
	const ri = choices.find((i) => String(c.runs[i].at) === r.cmp) ?? choices[choices.length - 1];
	const then = c.runs[ri], now = c.totals;
	const groups = { failing: [] as Test[], fixed: [] as Test[], added: [] as Test[], slower: [] as { t: Test; a: number; b: number }[], faster: [] as { t: Test; a: number; b: number }[] };
	const current = new Set<string>();
	for (const t of c.tests) {
		current.add(t.id);
		const was = wasIn(c, ri, t.id), i = c.index[t.id];
		if (was === ".") {
			groups.added.push(t);
			continue;
		}
		if (t.status === "failed" && was !== "f") groups.failing.push(t);
		if (was === "f" && (t.status === "passed" || t.status === "flaky")) groups.fixed.push(t);
		if (t.status !== "skipped" && was !== "s") {
			const a = then.d[i] || 0, b = Math.round(t.x.seconds * 1000);
			if (b - a >= 50 && b >= a * 1.2) groups.slower.push({ t, a, b });
			if (a - b >= 50 && a >= b * 1.2) groups.faster.push({ t, a, b });
		}
	}
	const removed = Object.keys(c.index).filter((id) => !current.has(id) && wasIn(c, ri, id) !== ".");
	groups.slower.sort((p, q) => q.b - q.a - (p.b - p.a));
	groups.faster.sort((p, q) => q.a - q.b - (p.a - p.b));
	const thenAll = then.passed + then.failed + then.flaky + then.skipped;
	const rows: [string, number | null, number | null, boolean | null, (v: number) => string][] = [
		["Tests", thenAll, now.all, null, String],
		["Pass rate", passRate(then), passRate(now), true, pct],
		["Failed", failedOf(then), now.failed + now.broken, false, String],
		["Flaky", then.flaky, now.flaky, false, String],
		["Skipped", then.skipped, now.skipped, null, String],
		["Time", then.seconds, c.run.seconds, false, dur],
	];
	const part = <T,>(title: string, items: T[], render: (o: T) => ComponentChildren) =>
		items.length > 0 && (
			<div key={title} class="min-w-0">
				<h4 class="mb-1 text-xs font-medium text-muted">
					{title} <span class="num">({items.length})</span>
				</h4>
				<ul class="divide-y divide-line">
					{items.slice(0, 30).map((o, i) => (
						<li key={i} class="flex min-w-0 items-center gap-3 py-1.5">
							{render(o)}
						</li>
					))}
					{items.length > 30 && <li class="py-1.5 text-xs text-muted">… and {items.length - 30} more</li>}
				</ul>
			</div>
		);
	const moved = (o: { t: Test; a: number; b: number }) => (
		<>
			<span class="min-w-0 flex-1">
				<TestLink t={o.t} />
			</span>
			<span class="num shrink-0 text-xs text-muted">
				{dur(o.a / 1000)} → {dur(o.b / 1000)}
			</span>
			<Delta now={o.b} before={o.a} upIsGood={false} format={(d) => dur(d / 1000)} title="Against the run compared with" />
		</>
	);
	const test = (t: Test) => <TestLink t={t} />;
	const body = [
		part("Newly failing", groups.failing, test),
		part("Fixed", groups.fixed, test),
		part("Added", groups.added, test),
		part("Removed", removed, (id) => <span class="truncate text-muted">{id}</span>),
		part("Slower", groups.slower, moved),
		part("Faster", groups.faster, moved),
	].filter(Boolean);
	return (
		<Card
			title="Compare with an earlier run"
			action={
				<Select
					label="With"
					value={String(then.at)}
					onChange={(v) => go({ cmp: v }, true)}
					options={choices
						.slice()
						.reverse()
						.map((i) => {
							const x = c.runs[i];
							return [String(x.at), short(x.at) + " · " + x.passed + " passed, " + failedOf(x) + " failed"] as [string, string];
						})}
				/>
			}
		>
			<div class="grid gap-6 xl:grid-cols-[minmax(280px,360px)_1fr]">
				<table class="num w-full self-start text-[13px]">
					<thead class="text-xs text-muted">
						<tr>
							<th class="py-1 text-left font-medium" />
							<th class="py-1 text-right font-medium">Then</th>
							<th class="py-1 text-right font-medium">Now</th>
							<th class="py-1 text-right font-medium">Change</th>
						</tr>
					</thead>
					<tbody class="divide-y divide-line">
						{rows.map(([name, a, b, up, f]) => (
							<tr key={name}>
								<td class="py-1.5">{name}</td>
								<td class="py-1.5 text-right">{a == null ? "–" : f(a)}</td>
								<td class="py-1.5 text-right">{b == null ? "–" : f(b)}</td>
								<td class="py-1.5 text-right">
									<Delta now={b} before={a} upIsGood={up} format={name === "Pass rate" ? (d) => d.toFixed(1) + " pts" : f} title="Against the run compared with" />
								</td>
							</tr>
						))}
					</tbody>
				</table>
				{body.length ? <div class="grid gap-x-8 gap-y-5 lg:grid-cols-2">{body}</div> : <Calm>No test was added, removed, newly failing, fixed, or much slower or faster.</Calm>}
			</div>
		</Card>
	);
}

export function History({ c, r }: { c: Ctx; r: Route }) {
	const runs = keptRuns(c);
	return (
		<div class="space-y-4">
			{runs.length < 2 ? (
				<Card title="Trends">{FIRST_RUN}</Card>
			) : (
				<div class="grid gap-4 xl:grid-cols-3">
					<Card title="Pass rate">
						<PassRateChart runs={runs} />
					</Card>
					<Card title="Tests per run">
						<StatusChart runs={runs} />
					</Card>
					<Card title="Time per run">
						<TimeChart runs={runs} />
					</Card>
				</div>
			)}
			<Compare c={c} r={r} />
			<Card title={<>Kept runs <span class="num font-normal text-muted">{runs.length}</span></>} flush>
				<div class="overflow-x-auto">
					<table class="num w-full text-[13px] whitespace-nowrap">
						<thead class="border-b border-line text-xs text-muted">
							<tr>
								<th class="py-2 pl-4 text-left font-medium">Run</th>
								{["Pass rate", "Passed", "Flaky", "Failed", "Skipped", "Did not run", "Time"].map((h) => (
									<th key={h} class={TD + " font-medium last:pr-4"}>
										{h}
									</th>
								))}
							</tr>
						</thead>
						<tbody class="divide-y divide-line">
							{runs
								.slice()
								.reverse()
								.map((x) => {
									const now = x.at === c.run.startedAt;
									return (
										<tr key={x.at} class={now ? "bg-accent-wash" : "hover:bg-hover"}>
											<td class="py-2 pl-4">
												{when(x.at)} {now && <Pill tone="accent">this run</Pill>}
											</td>
											<td class={TD}>{pct(passRate(x))}</td>
											<td class={TD}>{x.passed || 0}</td>
											<td class={TD}>{x.flaky || 0}</td>
											<td class={TD + (x.failed ? " text-fail-text" : "")}>{x.failed || 0}</td>
											<td class={TD}>{x.skipped || 0}</td>
											<td class={TD}>{x.broken || 0}</td>
											<td class={TD + " pr-4"}>{dur(x.seconds)}</td>
										</tr>
									);
								})}
						</tbody>
					</table>
				</div>
				<p class="px-4 py-3 text-xs text-muted">{plural(runs.length, "run")} kept. "Did not run" counts spec files that failed before their tests.</p>
			</Card>
		</div>
	);
}
