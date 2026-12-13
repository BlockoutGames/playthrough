import { ChevronRight } from "lucide-preact";
import { useState } from "preact/hooks";
import type { ComponentChildren } from "preact";
import { Page, Split, useMedia } from "../app/frame.tsx";
import { dur, firstLine, plural } from "../lib/format.ts";
import { go, link, type Route } from "../lib/route.ts";
import { brokenShown, fileRanks, ordered, statusOf, type Ctx, type Test } from "../model/run.ts";
import { Button, Chip, Empty, Pill, Pre, STATUS, SearchBox, Select, StatusIcon, cx, type AnyStatus } from "../ui/kit.tsx";
import { MiniStrip, TestPills } from "../ui/tests.tsx";
import { TestDetail } from "./TestDetail.tsx";

const CHUNK = 300;

function Row({ c, t, r, mode, depth = 0 }: { c: Ctx; t: Test; r: Route; mode: "file" | "describe" | "none"; depth?: number }) {
	const x = t.x;
	return (
		<a
			href={link({ test: t.key, lv: "all", ls: "", lq: "" })}
			data-row="test"
			data-key={t.key}
			aria-current={r.test === t.key ? "true" : undefined}
			class="@container/row group flex h-8 items-center gap-2.5 pr-4 text-fg hover:bg-hover hover:no-underline aria-[current]:bg-accent-wash"
			style={{ paddingLeft: 16 + depth * 16 + "px" }}
		>
			<StatusIcon status={t.status} size={14} />
			<span class="flex min-w-0 flex-1 items-baseline gap-2">
				<span class="truncate">
					{mode !== "describe" && t.describe && <span class="text-muted">{t.describe} › </span>}
					{t.title}
				</span>
				{mode === "none" && <span class="hidden shrink-0 truncate text-xs text-faint @2xl/row:inline">{t.f.file}</span>}
				{x.status === "failed" && x.error && <span class="hidden min-w-0 flex-1 truncate font-mono text-2xs text-fail-text/90 @xl/row:inline">{firstLine(x.error)}</span>}
			</span>
			<span class="hidden items-center gap-1.5 @lg/row:flex">
				<TestPills c={c} t={t} />
			</span>
			<span class="hidden @3xl/row:inline-flex">
				<MiniStrip c={c} t={t} />
			</span>
			<span class="num w-14 shrink-0 text-right text-xs text-muted">{dur(x.seconds)}</span>
		</a>
	);
}

/** A file's tests under describe headings. */
function DescribeRows({ c, r, tests }: { c: Ctx; r: Route; tests: Test[] }) {
	const out: ComponentChildren[] = [];
	let stack: string[] = [];
	for (const t of tests) {
		const parts = t.parts.slice(0, -1);
		let same = 0;
		while (same < stack.length && same < parts.length && stack[same] === parts[same]) same++;
		stack = stack.slice(0, same);
		for (let i = same; i < parts.length; i++) {
			stack.push(parts[i]);
			out.push(
				<div key={t.key + "|" + i} class="flex h-7 items-center text-xs font-medium text-muted" style={{ paddingLeft: 40 + i * 16 + "px" }}>
					{parts[i]}
				</div>,
			);
		}
		out.push(<Row key={t.key} c={c} t={t} r={r} mode="describe" depth={parts.length + 1} />);
	}
	return <>{out}</>;
}

function counts(tests: { status: AnyStatus }[]) {
	const n: Partial<Record<AnyStatus, number>> = {};
	tests.forEach((t) => (n[t.status] = (n[t.status] || 0) + 1));
	return n;
}

function List({ c, r }: { c: Ctx; r: Route }) {
	const items = ordered(r, c);
	// Small lists open whole; long ones open only the files with failures. A click wins either way.
	const [toggled, setToggled] = useState<Record<number, boolean>>({});
	const [shown, setShown] = useState(CHUNK);
	// A printed report shows every test.
	const printing = useMedia("print");
	const openAll = items.length <= 400 || printing;
	const broken = c.run.results.map((f, fi) => ({ f, fi })).filter((o) => brokenShown(r, o.f));
	let body: ComponentChildren, files = 0, expand = (_open: boolean) => {};
	if (r.g === "none") {
		files = broken.length;
		body = (
			<>
				{broken.map(({ f }) => (
					<div key={f.file} class="border-b border-line px-4 py-3">
						<div class="flex items-center gap-2.5">
							<StatusIcon status="failed" size={14} />
							<span class="font-medium">{f.file}</span>
							<span class="text-xs text-muted">did not run</span>
						</div>
						<Pre tone="fail" class="mt-2">{f.error}</Pre>
					</div>
				))}
				{items.slice(0, printing ? items.length : shown).map((t) => (
					<Row key={t.key} c={c} t={t} r={r} mode="none" />
				))}
				{items.length > shown && (
					<div class="px-4 py-3">
						<Button onClick={() => setShown(shown + CHUNK)}>
							Show {Math.min(CHUNK, items.length - shown)} more of {items.length - shown}
						</Button>
					</div>
				)}
			</>
		);
	} else {
		const byFile = new Map<number, Test[]>();
		for (const t of items) {
			if (!byFile.has(t.fi)) byFile.set(t.fi, []);
			byFile.get(t.fi)!.push(t);
		}
		for (const o of broken) if (!byFile.has(o.fi)) byFile.set(o.fi, []);
		const rank = fileRanks(r, c);
		const order = [...byFile.keys()].sort((a, b) => rank[a] - rank[b]);
		files = order.length;
		const anyFailed = items.some((t) => t.status === "failed");
		body = order.map((fi, i) => {
			const f = c.run.results[fi], tests = byFile.get(fi)!;
			const auto = openAll || !!f.error || tests.some((t) => t.status === "failed" || t.status === "flaky") || (i < 3 && !anyFailed);
			const open = printing || (toggled[fi] ?? auto);
			const n = counts(f.tests.map((x) => ({ status: statusOf(x) })));
			const [dir, name] = [f.file.slice(0, f.file.lastIndexOf("/") + 1), f.file.slice(f.file.lastIndexOf("/") + 1)];
			return (
				<section key={fi} aria-label={f.file}>
					<button
						type="button"
						aria-expanded={open}
						data-group={fi}
						onClick={() => setToggled({ ...toggled, [fi]: !open })}
						class="sticky top-0 z-[5] flex h-9 w-full items-center gap-2 border-b border-line bg-bg/95 pr-4 pl-3 text-left backdrop-blur hover:bg-hover"
					>
						<ChevronRight size={14} class={cx("shrink-0 text-faint transition-transform", open && "rotate-90")} aria-hidden="true" />
						<span class="min-w-0 flex-1 truncate">
							<span class="text-muted">{dir}</span>
							<span class="font-medium">{name}</span>
						</span>
						{f.error && <Pill tone="fail">did not run</Pill>}
						{f.attempts && <Pill tone="flaky">ran {f.attempts} times</Pill>}
						<span class="flex shrink-0 items-center gap-2.5 text-xs">
							{(["failed", "flaky", "passed", "skipped"] as AnyStatus[])
								.filter((s) => n[s])
								.map((s) => (
									<span key={s} class={cx("num inline-flex items-center gap-1", STATUS[s].text)} title={n[s] + " " + STATUS[s].label.toLowerCase()}>
										<StatusIcon status={s} size={12} />
										{n[s]}
									</span>
								))}
						</span>
						<span class="num w-14 shrink-0 text-right text-xs text-muted">{dur(f.seconds)}</span>
					</button>
					{open && (
						<div class="border-b border-line py-1">
							{f.error && <Pre tone="fail" class="mx-4 my-2">{f.error}</Pre>}
							{r.g === "describe" ? <DescribeRows c={c} r={r} tests={tests} /> : tests.map((t) => <Row key={t.key} c={c} t={t} r={r} mode="file" depth={1} />)}
						</div>
					)}
				</section>
			);
		});
		expand = (open: boolean) => setToggled(Object.fromEntries(order.map((fi) => [fi, open])));
	}
	const filtered = r.s !== "all" || r.q || r.in;
	const count = filtered ? "Showing " + plural(items.length, "test") + " of " + c.totals.all + (files ? " in " + plural(files, "file") : "") : plural(c.totals.all, "test") + " in " + plural(c.run.results.length, "file");
	const none = !items.length && !files;
	return (
		<>
			<Toolbar c={c} r={r} onExpand={expand} grouped={r.g !== "none"} />
			<div class="min-h-0 flex-1 overflow-y-auto print-flow" data-scroll="list">
				{none ? (
					<div class="p-6">
						{!c.tests.length && !c.run.results.length ? (
							<Empty>
								This run has no spec files. Add a spec (<code>*.spec.luau</code> for <code>playthrough test</code>, <code>*.e2e.luau</code> for <code>playthrough run</code>) and run again.
							</Empty>
						) : (
							<Empty>
								No test matches {r.q ? "“" + r.q + "”" : "the filters"}. <a href={link({ s: "all", q: "", in: "" })}>Clear the filters</a> or try another search; search covers names, errors and logs.
							</Empty>
						)}
					</div>
				) : (
					body
				)}
				<p class="px-4 py-3 text-xs text-muted" aria-live="polite">
					{count}
				</p>
			</div>
		</>
	);
}

/** The spec folders and files as a tree in one list, each with its number of tests. */
function places(c: Ctx): [string, string][] {
	const count = new Map<string, number>();
	for (const f of c.run.results) {
		const segs = f.file.split("/");
		for (let i = 1; i <= segs.length; i++) {
			const path = segs.slice(0, i).join("/");
			count.set(path, (count.get(path) || 0) + f.tests.length);
		}
	}
	const out: [string, string][] = [["", "Every spec file"]];
	for (const path of [...count.keys()].sort()) {
		const depth = path.split("/").length - 1;
		out.push([path, "  ".repeat(depth) + path.slice(path.lastIndexOf("/") + 1) + " (" + count.get(path) + ")"]);
	}
	return out;
}

function Toolbar({ c, r, onExpand, grouped }: { c: Ctx; r: Route; onExpand: (open: boolean) => void; grouped: boolean }) {
	const t = c.totals;
	const n = { new: 0, fixed: 0 };
	c.tests.forEach((x) => (x.change === "new" || x.change === "fixed") && n[x.change]++);
	const chips: [string, ComponentChildren, number][] = [
		["all", "All", t.all],
		["failed", <><StatusIcon status="failed" size={13} />Failed</>, t.failed + t.broken],
		["flaky", <><StatusIcon status="flaky" size={13} />Flaky</>, t.flaky],
		["passed", <><StatusIcon status="passed" size={13} />Passed</>, t.passed],
		["skipped", <><StatusIcon status="skipped" size={13} />Skipped</>, t.skipped],
	];
	if (c.before && (n.new || r.s === "new")) chips.push(["new", "New failures", n.new]);
	if (c.before && (n.fixed || r.s === "fixed")) chips.push(["fixed", "Fixed", n.fixed]);
	return (
		<div class="flex shrink-0 flex-wrap items-center gap-2 border-b border-line px-4 py-2.5 lg:px-6">
			<nav aria-label="Filter by status" class="flex flex-wrap items-center gap-0.5">
				{chips.map(([s, label, count]) => (
					<Chip key={s} href={link({ s })} current={r.s === s}>
						{label}
						<span class="num opacity-70">{count}</span>
					</Chip>
				))}
			</nav>
			<SearchBox value={r.q} placeholder="Search names, errors, logs  /" label="Search names, errors and logs" onInput={(v) => go({ q: v }, true)} class="w-64 max-w-full" />
			<span class="flex-1" />
			<Select label="In" value={r.in} onChange={(v) => go({ in: v, test: "" })} options={places(c)} />
			<Select label="Group" value={r.g} onChange={(v) => go({ g: v }, true)} options={[["file", "By file"], ["describe", "By describe"], ["none", "None"]]} />
			<Select label="Sort" value={r.o} onChange={(v) => go({ o: v }, true)} options={[["run", "Run order"], ["status", "Failures first"], ["duration", "Slowest first"], ["name", "Name"]]} />
			{grouped && (
				<>
					<Button data-expand="1" onClick={() => onExpand(true)}>Expand all</Button>
					<Button data-expand="0" onClick={() => onExpand(false)}>Collapse all</Button>
				</>
			)}
		</div>
	);
}

export function TestsPage({ c, r, tools }: { c: Ctx; r: Route; tools: ComponentChildren }) {
	const t = c.totals;
	const meta = (
		<>
			<span class="num">{plural(t.all, "test")}</span>
			{t.failed + t.broken > 0 && <span class="num text-fail-text">{t.failed + t.broken} failed</span>}
			{t.flaky > 0 && <span class="num text-flaky-text">{t.flaky} flaky</span>}
		</>
	);
	return (
		<Page title="Tests" meta={meta} tools={tools} flush>
			<Split list={<List c={c} r={r} />} detail={r.test ? <TestDetail key={r.test} c={c} r={r} /> : null} label="The open test" />
		</Page>
	);
}
