import { ChevronRight } from "lucide-preact";
import { parseError } from "../lib/errors.ts";
import { dur, plural } from "../lib/format.ts";
import { link } from "../lib/route.ts";
import { failureGroups, type Ctx, type Group } from "../model/run.ts";
import { Pre, StatusIcon } from "../ui/kit.tsx";
import { BrokenItem, Rows, TestItem } from "../ui/tests.tsx";
import { DiffBlock, Snippet, Where } from "./TestDetail.tsx";

function GroupCard({ c, g, open }: { c: Ctx; g: Group; open: boolean }) {
	const n = g.tests.length + g.files.length, first = g.tests[0];
	const e = parseError(first ? first.x.error : g.files[0].error);
	return (
		<details open={open} class="group rounded-lg border border-line bg-surface">
			<summary class="flex cursor-pointer list-none items-center gap-3 px-4 py-3 hover:bg-hover [&::-webkit-details-marker]:hidden">
				<ChevronRight size={14} class="shrink-0 text-faint transition-transform group-open:rotate-90" aria-hidden="true" />
				<span class="num inline-flex h-5 min-w-6 items-center justify-center rounded bg-fail-wash px-1.5 text-xs font-semibold text-fail-text">{n}</span>
				<code class="min-w-0 flex-1 truncate">{g.key}</code>
			</summary>
			<div class="border-t border-line px-4 py-4">
				{e.diffs.slice(0, 1).map((d, i) => (
					<DiffBlock key={i} d={d} />
				))}
				<Pre tone="fail">
					{e.message.slice(0, 6).join("\n").replace(/\s+$/, "")}
					{e.message.length > 6 ? "\n…" : ""}
				</Pre>
				{first && first.x.line && (
					<div class="mt-3">
						<Where c={c} file={first.f.file} line={first.x.line} />
						<Snippet c={c} file={first.f.file} line={first.x.line} />
					</div>
				)}
				<h4 class="mt-4 text-xs font-medium text-muted">{n === 1 ? "Where it failed" : "The " + n + " that failed this way"}</h4>
				<Rows>
					{g.tests.slice(0, 25).map((t) => (
						<TestItem key={t.key} t={t} right={dur(t.x.seconds)} />
					))}
					{g.files.map((f) => (
						<BrokenItem key={f.file} f={f} />
					))}
					{g.tests.length > 25 && <li class="py-2 text-xs text-muted">… and {g.tests.length - 25} more</li>}
				</Rows>
			</div>
		</details>
	);
}

export function Failures({ c }: { c: Ctx }) {
	const groups = failureGroups(c), t = c.totals;
	if (!groups.length)
		return (
			<div class="flex items-start gap-3 rounded-lg border border-line bg-surface px-5 py-4">
				<StatusIcon status="passed" size={18} />
				<div>
					<p class="font-semibold">Nothing failed in this run</p>
					<p class="mt-0.5 text-muted">
						{t.all - t.skipped ? "All " + plural(t.all - t.skipped, "test") + " that ran passed" : "No tests ran"}
						{t.flaky > 0 && (
							<>
								; <a href={link({ view: "flaky" })}>{plural(t.flaky, "test")}</a> passed only on a retry
							</>
						)}
						{t.skipped ? "; " + t.skipped + " skipped" : ""}.
					</p>
				</div>
			</div>
		);
	return (
		<>
			<p class="mb-4 text-muted">
				{plural(t.failed + t.broken, "failure")} in {plural(groups.length, "group")}. Failures whose first line matches, numbers and paths aside, are one group.
			</p>
			<div class="grid items-start gap-3 2xl:grid-cols-2">
				{groups.map((g, i) => (
					<GroupCard key={g.key} c={c} g={g} open={i < 8} />
				))}
			</div>
		</>
	);
}
