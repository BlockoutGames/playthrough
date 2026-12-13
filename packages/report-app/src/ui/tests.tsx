import type { ComponentChildren } from "preact";
import type { FileResult } from "../data/types.ts";
import { dur, firstLine, plural, when } from "../lib/format.ts";
import { link } from "../lib/route.ts";
import { pastOf, streak, type Ctx, type Test } from "../model/run.ts";
import { Pill, STATUS, StatusIcon, cx, type AnyStatus } from "./kit.tsx";

export const testHref = (t: Test) => link({ view: "tests", test: t.key, lv: "all", ls: "", lq: "" });

/** The last runs of a test as small cells, oldest first. */
export function MiniStrip({ c, t, runs = 10 }: { c: Ctx; t: Test; runs?: number }) {
	const past = pastOf(c, t).slice(-runs);
	if (past.length < 2) return null;
	const n: Record<string, number> = {};
	past.forEach((p) => (n[p.status] = (n[p.status] || 0) + 1));
	const label = "Last " + past.length + " runs: " + Object.keys(n).map((k) => n[k] + " " + STATUS[k as AnyStatus].label.toLowerCase()).join(", ");
	return (
		<span role="img" aria-label={label} title={label} class="inline-flex shrink-0 items-end gap-[2px]">
			{past.map((p, i) => (
				<i key={i} class={cx("block w-[3px] rounded-[1px]", STATUS[p.status].bg, p.status === "passed" ? "h-2 opacity-60" : "h-3")} />
			))}
		</span>
	);
}

/** What changed for a test since the last run, its attempts and whether it has a trace. */
export function TestPills({ c, t, detail }: { c: Ctx; t: Test; detail?: boolean }) {
	const x = t.x, earlier = x.earlier || [];
	const s = t.change === "still" ? streak(pastOf(c, t)) : null;
	return (
		<>
			{t.change === "new" && <Pill tone="fail">new failure</Pill>}
			{s && <Pill>failing {s.all ? "every kept run" : plural(s.n, "run")}</Pill>}
			{t.change === "fixed" && <Pill tone="pass">fixed</Pill>}
			{t.change === "added" && detail && <Pill>new test</Pill>}
			{t.status === "flaky" && !detail && <Pill tone="flaky">flaky</Pill>}
			{earlier.length > 0 && <Pill>{earlier.length + 1} attempts</Pill>}
			{x.trace && x.trace.length > 0 && <Pill>trace</Pill>}
		</>
	);
}

/** A test in a short list: its icon, its name over its file and line, and a value at the right. */
export function TestItem({ t, right, status }: { t: Test; right?: ComponentChildren; status?: AnyStatus }) {
	return (
		<li class="flex items-start gap-2.5 py-2">
			<StatusIcon status={status || t.status} class="mt-0.5" />
			<span class="min-w-0 flex-1">
				<a href={testHref(t)} class="block truncate text-fg hover:text-accent" title={t.x.name}>
					{t.describe && <span class="text-muted">{t.describe} › </span>}
					{t.title}
				</a>
				<span class="block truncate text-xs text-muted">
					{t.f.file}
					{t.x.line ? ":" + t.x.line : ""}
					{t.change === "new" && <span class="text-fail-text"> · new failure</span>}
				</span>
			</span>
			{right != null && <span class="num shrink-0 text-xs text-muted">{right}</span>}
		</li>
	);
}

export function BrokenItem({ f }: { f: FileResult }) {
	return (
		<li class="flex items-start gap-2.5 py-2">
			<StatusIcon status="failed" class="mt-0.5" />
			<span class="min-w-0 flex-1">
				<a href={link({ view: "tests", test: "", in: f.file })} class="block truncate text-fg hover:text-accent">
					{f.file}
				</a>
				<span class="block truncate text-xs text-muted">did not run: {firstLine(f.error)}</span>
			</span>
		</li>
	);
}

export function Rows({ children }: { children: ComponentChildren }) {
	return <ul class="divide-y divide-line">{children}</ul>;
}

/** A run's history cells as a strip, the run itself marked. */
export function HistoryStrip({ c, t }: { c: Ctx; t: Test }) {
	const past = pastOf(c, t);
	return (
		<div role="list" aria-label={`Results of the last ${past.length} runs, oldest first`} class="flex flex-wrap gap-1">
			{past.map((p, i) => {
				const s = STATUS[p.status];
				const text = when(p.at) + (p.now ? " (this run)" : "") + "\n" + s.label + (p.status !== "missing" ? ", " + dur(p.ms / 1000) : "");
				return (
					<span
						key={i}
						role="listitem"
						tabIndex={0}
						data-tip={text}
						aria-label={when(p.at) + ": " + s.label}
						class={cx("flex size-5 items-center justify-center rounded", p.now && "ring-2 ring-fg/60 ring-offset-1 ring-offset-surface")}
					>
						<StatusIcon status={p.status} size={14} />
					</span>
				);
			})}
		</div>
	);
}
