import { dur, plural, split } from "../lib/format.ts";
import { link } from "../lib/route.ts";
import { keptRuns, pastOf, slowestOf, stability, type Ctx } from "../model/run.ts";
import { Bar } from "../ui/charts.tsx";
import { Calm, Card, Delta, Stat } from "../ui/kit.tsx";
import { testHref } from "../ui/tests.tsx";
import { Phases } from "./phases.tsx";
import { FIRST_RUN, TimeChart } from "./trends.tsx";

const TH = "py-2 font-medium";

export function Performance({ c }: { c: Ctx }) {
	const slow = slowestOf(c), runs = keptRuns(c), b = c.before;
	const sum = slow.reduce((s, t) => s + (t.x.seconds || 0), 0);
	const median = slow.length ? slow[Math.floor((slow.length - 1) / 2)].x.seconds : 0;
	const files = c.run.results.slice().sort((x, y) => y.seconds - x.seconds).slice(0, 20);
	const topFile = files[0]?.seconds || 1, top = slow[0]?.x.seconds || 1;
	return (
		<div class="space-y-4">
			<Card>
				<div class="grid grid-cols-2 gap-x-8 gap-y-5 md:grid-cols-3 xl:grid-cols-6">
					<Stat label="Run took" value={dur(c.run.seconds)} sub={b && <Delta now={c.run.seconds} before={b.seconds} upIsGood={false} format={dur} />} />
					<Stat label="Time in tests" value={dur(sum)} sub={plural(slow.length, "test") + " that ran"} />
					<Stat label="Average test" value={dur(slow.length ? sum / slow.length : 0)} />
					<Stat label="Median test" value={dur(median)} />
					{slow.length > 0 && <Stat label="Slowest test" value={dur(slow[0].x.seconds)} sub={<a href={testHref(slow[0])} class="truncate">{slow[0].title}</a>} />}
					{files.length > 0 && <Stat label="Slowest spec file" value={dur(files[0].seconds)} sub={<a href={link({ view: "tests", test: "", in: files[0].file })} class="truncate">{split(files[0].file)[1]}</a>} />}
				</div>
			</Card>
			<Phases c={c} />
			<Card title="Time per run">{runs.length < 2 ? FIRST_RUN : <TimeChart runs={runs} />}</Card>
			<div class="grid items-start gap-4 xl:grid-cols-2">
				<Card title="Slowest tests" flush>
					{slow.length ? (
						<>
							<table class="num w-full table-fixed text-[13px]">
								<thead class="border-b border-line text-xs text-muted">
									<tr>
										<th class={TH + " pl-4 text-left"}>Test</th>
										<th class={TH + " w-20 text-right"}>Time</th>
										<th class={TH + " hidden w-32 sm:table-cell"} />
										<th class={TH + " w-20 text-right"}>Average</th>
										<th class={TH + " w-24 pr-4 text-right"}>Change</th>
									</tr>
								</thead>
								<tbody class="divide-y divide-line">
									{slow.slice(0, 20).map((t) => {
										const st = stability(pastOf(c, t).slice(0, -1)), avg = st.seen ? st.average / 1000 : null;
										return (
											<tr key={t.key} class="hover:bg-hover">
												<td class="py-2 pl-4">
													<a href={testHref(t)} class="block truncate text-fg hover:text-accent" title={t.x.name}>{t.x.name}</a>
													<span class="block truncate text-xs text-muted">{t.f.file}</span>
												</td>
												<td class="text-right">{dur(t.x.seconds)}</td>
												<td class="hidden pl-4 sm:table-cell">
													<Bar share={t.x.seconds / top} />
												</td>
												<td class="text-right text-muted">{avg == null ? "–" : dur(avg)}</td>
												<td class="pr-4 text-right">
													{!avg ? "" : Math.abs(t.x.seconds - avg) < avg * 0.1 ? <span class="text-xs text-faint">about the same</span> : <Delta now={t.x.seconds} before={avg} upIsGood={false} format={dur} title="Against its average" />}
												</td>
											</tr>
										);
									})}
								</tbody>
							</table>
							<p class="px-4 py-3 text-xs text-muted">Average and change are against the test's earlier kept runs.</p>
						</>
					) : (
						<div class="px-4 pb-4"><Calm>No tests ran.</Calm></div>
					)}
				</Card>
				<Card title="Slowest spec files" flush>
					{files.length ? (
						<table class="num w-full table-fixed text-[13px]">
							<thead class="border-b border-line text-xs text-muted">
								<tr>
									<th class={TH + " pl-4 text-left"}>File</th>
									<th class={TH + " w-16 text-right"}>Tests</th>
									<th class={TH + " w-20 text-right"}>Time</th>
									<th class={TH + " hidden w-40 pr-4 sm:table-cell"} />
								</tr>
							</thead>
							<tbody class="divide-y divide-line">
								{files.map((f) => (
									<tr key={f.file} class="hover:bg-hover">
										<td class="py-2 pl-4">
											<a href={link({ view: "tests", test: "", in: f.file })} class="block truncate text-fg hover:text-accent" title={f.file}>{f.file}</a>
										</td>
										<td class="text-right text-muted">{f.tests.length}</td>
										<td class="text-right">{dur(f.seconds)}</td>
										<td class="hidden pr-4 pl-4 sm:table-cell">
											<Bar share={f.seconds / topFile} />
										</td>
									</tr>
								))}
							</tbody>
						</table>
					) : (
						<div class="px-4 pb-4"><Calm>No spec files ran.</Calm></div>
					)}
				</Card>
			</div>
		</div>
	);
}
