import { pct, plural } from "../lib/format.ts";
import { unstableOf, type Ctx } from "../model/run.ts";
import { Calm, Card, StatusIcon } from "../ui/kit.tsx";
import { MiniStrip, Rows, TestItem, testHref } from "../ui/tests.tsx";

export function Flaky({ c }: { c: Ctx }) {
	const retried = c.tests.filter((t) => t.status === "flaky"), unstable = unstableOf(c), env = c.run.environment || {};
	return (
		<div class="grid items-start gap-4 xl:grid-cols-12">
			<Card class="xl:col-span-4" title={<>Passed only on a retry <span class="num font-normal text-muted">{retried.length}</span></>}>
				{retried.length ? (
					<Rows>
						{retried.map((t) => (
							<TestItem key={t.key} t={t} status="flaky" right={plural((t.x.earlier || []).length + 1, "attempt")} />
						))}
					</Rows>
				) : (
					<Calm ok>
						No test needed a retry in this run.{!env.retries && <> Run with <code>--retries 1</code> to catch tests that pass only on a second try.</>}
					</Calm>
				)}
			</Card>
			<Card class="xl:col-span-8" title={<>Changed between passing and failing across the kept runs <span class="num font-normal text-muted">{unstable.length}</span></>} flush>
				{unstable.length ? (
					<div class="overflow-x-auto">
						<table class="num w-full text-[13px]">
							<thead class="border-b border-line text-xs text-muted">
								<tr>
									<th class="py-2 pl-4 text-left font-medium">Test</th>
									<th class="px-3 py-2 text-right font-medium">Unstable</th>
									<th class="px-3 py-2 text-right font-medium">Flaky</th>
									<th class="px-3 py-2 text-right font-medium">Failed</th>
									<th class="px-3 py-2 text-right font-medium">Runs</th>
									<th class="py-2 pr-4 pl-3 text-left font-medium">Last runs</th>
								</tr>
							</thead>
							<tbody class="divide-y divide-line">
								{unstable.slice(0, 50).map((o) => (
									<tr key={o.t.key} class="hover:bg-hover">
										<td class="max-w-0 py-2 pl-4">
											<span class="flex min-w-0 items-center gap-2">
												<StatusIcon status={o.t.status} size={14} />
												<span class="min-w-0">
													<a href={testHref(o.t)} class="block truncate text-fg hover:text-accent">{o.t.x.name}</a>
													<span class="block truncate text-xs text-muted">{o.t.f.file}</span>
												</span>
											</span>
										</td>
										<td class="px-3 text-right">{pct(o.st.rate)}</td>
										<td class="px-3 text-right">{o.st.flaky}</td>
										<td class="px-3 text-right">{o.st.failed}</td>
										<td class="px-3 text-right">{o.st.seen}</td>
										<td class="py-2 pr-4 pl-3">
											<MiniStrip c={c} t={o.t} />
										</td>
									</tr>
								))}
							</tbody>
						</table>
						{unstable.length > 50 && <p class="px-4 pt-2 text-xs text-muted">… and {unstable.length - 50} more.</p>}
						<p class="px-4 py-3 text-xs text-muted">Unstable: how often a test was flaky, or the opposite of its run before, in the runs it ran in.</p>
					</div>
				) : (
					<div class="px-4 pb-4">
						{c.runs.length > 1 ? <Calm ok>No test changed between passing and failing in the last {plural(c.runs.length, "run")}.</Calm> : <Calm>This needs two kept runs or more. Keep the report folder between runs.</Calm>}
					</div>
				)}
			</Card>
		</div>
	);
}
