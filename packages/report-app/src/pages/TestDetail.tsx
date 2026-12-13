import { ChevronLeft, ChevronRight, Copy, ExternalLink, ChartPie } from "lucide-preact";
import { useMemo, useState } from "preact/hooks";
import type { ComponentChildren } from "preact";
import type { TraceEntry } from "../data/types.ts";
import { DetailHead, say } from "../app/frame.tsx";
import { editorHref, marked, parseError, rerun, type Diff } from "../lib/errors.ts";
import { dur, pct, plural, when } from "../lib/format.ts";
import { go, link, type Route } from "../lib/route.ts";
import { ordered, pastOf, stability, streak, type Ctx, type Test } from "../model/run.ts";
import { BarChart } from "../ui/charts.tsx";
import { Button, Calm, Chip, H3, Kbd, LinkButton, Pre, SearchBox, Select, StatusBadge, StatusIcon, cx } from "../ui/kit.tsx";
import { HistoryStrip, TestPills } from "../ui/tests.tsx";
import { covFileHref } from "./coverage/shared.tsx";
import { ticker } from "./trends.tsx";

export function DiffBlock({ d }: { d: Diff }) {
	const [a, b] = marked(d.expected, d.received);
	const row = (sign: string, name: string, parts: string[], tone: string) => (
		<div class="grid grid-cols-[14px_72px_1fr] items-baseline gap-2 px-3 py-1">
			<span aria-hidden="true" class={tone}>{sign}</span>
			<span class="text-xs text-muted">{name}</span>
			<code class="break-all whitespace-pre-wrap">
				{parts[0]}
				{parts[1] && <mark class={cx("rounded-sm px-0.5 text-fg", sign === "−" ? "bg-fail/20" : "bg-pass/20")}>{parts[1]}</mark>}
				{parts[2]}
			</code>
		</div>
	);
	return (
		<div class="mb-3 rounded-md border border-line">
			{d.label && <div class="border-b border-line px-3 py-1 text-xs text-muted">{d.label}</div>}
			{row("−", "Expected", a, "text-pass-text")}
			{row("+", "Received", b, "text-fail-text")}
		</div>
	);
}

export function Snippet({ c, file, line }: { c: Ctx; file: string; line: number }) {
	const sn = c.run.snippets[file + ":" + line];
	if (!sn) return null;
	return (
		<div class="overflow-x-auto rounded-md border border-line">
			<table class="w-full font-mono text-[12px] leading-5">
				<tbody>
					{sn.lines.map((text, i) => {
						const n = sn.start + i, here = n === line;
						return (
							<tr key={n} class={here ? "bg-fail-wash" : ""}>
								<td class={cx("w-12 pr-3 pl-3 text-right text-faint select-none", here && "shadow-[inset_2px_0_var(--fail)]")}>{n}</td>
								<td class="pr-4 whitespace-pre">
									{here && <span class="sr-only">Failing line: </span>}
									{text}
								</td>
							</tr>
						);
					})}
				</tbody>
			</table>
		</div>
	);
}

/** Where a failure points: the file and line, a link to open it, and to its coverage when it has some. */
export function Where({ c, file, line, fn }: { c: Ctx; file: string; line: number; fn?: string }) {
	const edit = editorHref(c.model.root, file, line);
	const covered = c.run.coverage?.files.some((f) => f.file === file);
	return (
		<div class="mb-1.5 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs">
			<span class="font-mono text-fg">
				{file}:{line}
			</span>
			{fn && <span class="text-muted">{fn}</span>}
			<span class="flex-1" />
			{covered && (
				<a href={covFileHref(file, line)} class="inline-flex items-center gap-1">
					<ChartPie size={12} aria-hidden="true" /> Coverage
				</a>
			)}
			{edit && (
				<a href={edit} title="Open in VS Code" class="inline-flex items-center gap-1">
					<ExternalLink size={12} aria-hidden="true" /> Open in editor
				</a>
			)}
		</div>
	);
}

function ErrorBlock({ c, t }: { c: Ctx; t: Test }) {
	const e = useMemo(() => parseError(t.x.error), [t]);
	const where = t.x.line ? t.f.file + ":" + t.x.line : null;
	const frames = e.frames.filter((fr) => fr.file + ":" + fr.line !== where);
	return (
		<>
			{e.diffs.map((d, i) => (
				<DiffBlock key={i} d={d} />
			))}
			{e.snapshot && e.snapshot.length > 0 && (
				<div class="mb-3 rounded-md border border-line" aria-label="Snapshot difference">
					<div class="border-b border-line px-3 py-1 text-xs text-muted">− snapshot · + received</div>
					<pre class="overflow-x-auto px-3 py-2">
						{e.snapshot.map((l, i) => (
							<div key={i} class={l[0] === "-" ? "bg-pass/10 text-pass-text" : l[0] === "+" ? "bg-fail-wash text-fail-text" : ""}>
								{l}
							</div>
						))}
					</pre>
				</div>
			)}
			<Pre tone="fail">{e.message.join("\n").replace(/\s+$/, "")}</Pre>
			{where && (
				<div class="mt-3">
					<Where c={c} file={t.f.file} line={t.x.line!} />
					<Snippet c={c} file={t.f.file} line={t.x.line!} />
				</div>
			)}
			{frames.length > 0 && (
				<details class="mt-3" open={!where}>
					<summary class="cursor-pointer text-xs text-muted hover:text-fg">
						Stack <span class="num">({frames.length})</span>
					</summary>
					<ol class="mt-2 space-y-3">
						{frames.map((fr, i) => (
							<li key={i}>
								<Where c={c} file={fr.file} line={fr.line} fn={fr.fn} />
								<Snippet c={c} file={fr.file} line={fr.line} />
							</li>
						))}
					</ol>
				</details>
			)}
		</>
	);
}

function Attempts({ t }: { t: Test }) {
	const earlier = t.x.earlier || [];
	if (!earlier.length) return null;
	return (
		<Section title="Attempts">
			<ol class="divide-y divide-line">
				{earlier.map((a, i) => (
					<li key={i} class="py-2">
						<div class="flex items-center gap-3">
							<span class="w-20 text-xs text-muted">Attempt {i + 1}</span>
							{a.status === "missing" ? <StatusBadge status="failed">Its file did not run</StatusBadge> : <StatusBadge status={a.status} />}
							<span class="flex-1" />
							<span class="num text-xs text-muted">{dur(a.seconds)}</span>
						</div>
						{a.error && (
							<details class="mt-1 ml-23">
								<summary class="cursor-pointer text-xs text-muted hover:text-fg">Its error</summary>
								<Pre tone="fail" class="mt-1">{a.error}</Pre>
							</details>
						)}
					</li>
				))}
				<li class="flex items-center gap-3 py-2">
					<span class="w-20 text-xs text-muted">Attempt {earlier.length + 1}</span>
					<StatusBadge status={t.x.status} />
					<span class="text-xs text-muted">last, counted</span>
					<span class="flex-1" />
					<span class="num text-xs text-muted">{dur(t.x.seconds)}</span>
				</li>
			</ol>
		</Section>
	);
}

function Trace({ x }: { x: { trace?: TraceEntry[]; traceDropped?: number } }) {
	const entries = x.trace || [];
	const failed = entries.findIndex((e) => !e.ok);
	const [at, setAt] = useState(failed >= 0 ? failed : entries.length - 1);
	const e = entries[at];
	const select = (i: number, focus?: HTMLElement | null) => {
		const next = Math.max(0, Math.min(entries.length - 1, i));
		setAt(next);
		const button = focus?.parentElement?.parentElement?.querySelectorAll<HTMLElement>("[data-step]")[next];
		button?.focus();
		button?.scrollIntoView({ block: "nearest" });
	};
	return (
		<Section title="Trace" aside={<span class="text-xs text-muted">each command and the screen after it</span>}>
			<div class="grid gap-3 @2xl:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]" data-trace>
				<ol aria-label="Commands" class="max-h-96 overflow-y-auto rounded-md border border-line">
					{entries.map((en, i) => (
						<li key={i}>
							<button
								type="button"
								data-step={i}
								aria-current={i === at ? "true" : undefined}
								onClick={() => setAt(i)}
								onKeyDown={(ev) => {
									if (ev.key === "ArrowDown" || ev.key === "ArrowUp") {
										ev.preventDefault();
										select(at + (ev.key === "ArrowDown" ? 1 : -1), ev.currentTarget);
									}
								}}
								class="flex w-full items-start gap-2 border-b border-line px-2.5 py-1.5 text-left text-xs last:border-0 hover:bg-hover aria-[current]:bg-accent-wash"
							>
								<StatusIcon status={en.ok ? "passed" : "failed"} size={13} class="mt-0.5" />
								<span class="min-w-0 flex-1">
									<code class="block break-all">{en.detail}</code>
									<span class="num text-2xs text-muted">
										+{en.at.toFixed(2)}s · client {en.client}
									</span>
								</span>
							</button>
						</li>
					))}
				</ol>
				<div class="min-w-0">
					<div class="mb-2 flex items-center gap-1.5">
						<Button onClick={() => setAt(Math.max(0, at - 1))} aria-label="Previous command">
							<ChevronLeft size={13} />
						</Button>
						<Button onClick={() => setAt(Math.min(entries.length - 1, at + 1))} aria-label="Next command">
							<ChevronRight size={13} />
						</Button>
						<span class="num text-xs text-muted">
							Command {at + 1} of {entries.length} · took {dur(e?.seconds)}
						</span>
					</div>
					{e?.error && <Pre tone="fail" class="mb-2">{e.error}</Pre>}
					{e?.screen ? <Pre>{e.screen}</Pre> : <Calm>No screen was kept for this command.</Calm>}
				</div>
			</div>
			{x.traceDropped ? <p class="mt-2 text-xs text-muted">… and {x.traceDropped} more commands not kept</p> : null}
		</Section>
	);
}

function Steps({ t }: { t: Test }) {
	const steps = t.x.steps;
	if (!steps.length) return null;
	const sum = steps.reduce((s, x) => s + (x.seconds || 0), 0), total = Math.max(sum, t.x.seconds || 0) || 1;
	let at = 0;
	return (
		<Section title="Steps">
			<div role="list" aria-label="Steps, each from its start to its end" class="space-y-1">
				{steps.map((s, i) => {
					const left = (at / total) * 100, width = Math.max(0.4, ((s.seconds || 0) / total) * 100);
					const tip = s.name + "\nStarts at +" + dur(at) + ", takes " + dur(s.seconds);
					at += s.seconds || 0;
					return (
						<div role="listitem" key={i} class="grid grid-cols-[minmax(0,180px)_1fr_56px] items-center gap-3">
							<span class="truncate text-xs" title={s.name}>
								{s.name}
							</span>
							<span class="relative h-3">
								<span tabIndex={0} data-tip={tip} class="absolute inset-y-0 rounded-sm bg-accent-mark" style={{ left: left.toFixed(2) + "%", width: Math.min(width, 100 - left).toFixed(2) + "%" }} />
							</span>
							<span class="num text-right text-xs text-muted">{dur(s.seconds)}</span>
						</div>
					);
				})}
				<div aria-hidden="true" class="num grid grid-cols-[minmax(0,180px)_1fr_56px] gap-3 text-2xs text-faint">
					<span />
					<span class="flex justify-between border-t border-line pt-0.5">
						<span>0</span>
						<span>{dur(total / 2)}</span>
						<span>{dur(total)}</span>
					</span>
				</div>
			</div>
			{sum < (t.x.seconds || 0) - 0.05 && (
				<p class="mt-2 text-xs text-muted">
					The steps take {dur(sum)} of the test's {dur(t.x.seconds)}; the rest is outside any step.
				</p>
			)}
		</Section>
	);
}

function Logs({ t, r }: { t: Test; r: Route }) {
	const logs = t.x.logs;
	if (!logs.length) return null;
	const levels: Record<string, number> = {};
	const sources = new Set<string>();
	logs.forEach((l) => ((levels[l.level] = (levels[l.level] || 0) + 1), sources.add(l.source)));
	const q = r.lq.toLowerCase();
	const shown = logs.filter((l) => (r.lv === "all" || l.level === r.lv) && (!r.ls || l.source === r.ls) && (!q || String(l.message).toLowerCase().includes(q)));
	return (
		<Section title="What the game logged">
			<div class="mb-2 flex flex-wrap items-center gap-1.5">
				<Chip href={link({ lv: "all" })} current={r.lv === "all"}>
					All <span class="num opacity-70">{logs.length}</span>
				</Chip>
				<Chip href={link({ lv: "error" })} current={r.lv === "error"}>
					Errors <span class="num opacity-70">{levels.error || 0}</span>
				</Chip>
				<Chip href={link({ lv: "warning" })} current={r.lv === "warning"}>
					Warnings <span class="num opacity-70">{levels.warning || 0}</span>
				</Chip>
				{sources.size > 1 && <Select label="From" value={r.ls} onChange={(v) => go({ ls: v }, true)} options={[["", "Every source"], ...[...sources].sort().map((s) => [s, s] as [string, string])]} />}
				<SearchBox name="lq" value={r.lq} placeholder="Search the logs" label="Search the logs" onInput={(v) => go({ lq: v }, true)} class="w-48" />
			</div>
			{shown.length ? (
				<ul class="divide-y divide-line rounded-md border border-line">
					{shown.map((l, i) => (
						<li key={i} class={cx("px-3 py-1.5", l.level === "error" && "bg-fail-wash")}>
							<div class="flex items-center gap-2 text-xs">
								<StatusIcon status={l.level === "error" ? "failed" : "flaky"} size={12} />
								<span class={l.level === "error" ? "text-fail-text" : "text-flaky-text"}>{l.level}</span>
								<span class="text-muted">
									{l.source}
									{typeof l.at === "number" ? " · +" + l.at.toFixed(2) + "s" : ""}
								</span>
							</div>
							<pre class="mt-0.5 break-words whitespace-pre-wrap">{l.message}</pre>
						</li>
					))}
				</ul>
			) : (
				<Calm>
					No log line matches. <a href={link({ lv: "all", ls: "", lq: "" })}>Show every line</a>.
				</Calm>
			)}
			{shown.length > 0 && shown.length < logs.length && (
				<p class="mt-1.5 text-xs text-muted">
					{shown.length} of {logs.length} lines shown.
				</p>
			)}
		</Section>
	);
}

function HistoryBlock({ c, t }: { c: Ctx; t: Test }) {
	const past = pastOf(c, t);
	if (past.length < 2)
		return (
			<Section title="History">
				<Calm>This is the first kept run of this test. Its last results show here after the next run, as long as the report folder is kept.</Calm>
			</Section>
		);
	const st = stability(past), sk = streak(past), notes: ComponentChildren[] = [];
	if (t.status === "failed") {
		if (sk.all) notes.push("Failed in every one of the " + past.length + " kept runs.");
		else if (sk.n === 1) notes.push(<><b>First failed in this run.</b> It {past[past.length - 2].status === "missing" ? "was not in the run before." : "passed in the run before."}</>);
		else notes.push(<><b>First failed in the run of {when(sk.since!.at)}</b>; failing in {plural(sk.n, "run")} in a row, this one included.</>);
	} else if (t.change === "fixed") notes.push(<><b>Fixed in this run:</b> it failed in the run before.</>);
	notes.push("Unstable in " + pct(st.rate) + " of the " + plural(st.seen, "run") + " it ran in (flaky, or the opposite of its run before)" + (st.flaky ? "; passed only on a retry " + plural(st.flaky, "time") : "") + ".");
	if (st.seen > 1) notes.push("Average time " + dur(st.average / 1000) + "; this run " + dur(t.x.seconds) + ".");
	const ran = past.filter((p) => p.status !== "missing");
	const slowest = Math.max(0, ...ran.map((p) => p.ms)) / 1000;
	const tick = ticker(ran);
	return (
		<Section title="History">
			<HistoryStrip c={c} t={t} />
			<ul class="mt-3 list-disc space-y-1 pl-5 text-[13px] marker:text-faint">
				{notes.map((n, i) => (
					<li key={i}>{n}</li>
				))}
			</ul>
			{ran.length > 2 && slowest > 0 && (
				<div class="mt-4">
					<div class="mb-1 text-xs text-muted">Time per run</div>
					<BarChart
						items={ran}
						keys={[{ key: "ms", color: "var(--series-1)" }]}
						value={(p) => p.ms / 1000}
						max={slowest}
						format={dur}
						tick={(p) => tick(p.at)}
						tip={(p) => when(p.at) + "\n" + (p.status === "missing" ? "" : p.status[0].toUpperCase() + p.status.slice(1)) + ", took " + dur(p.ms / 1000)}
						label="Time of this test per run"
						height={140}
					/>
				</div>
			)}
		</Section>
	);
}

function Section({ title, children, aside }: { title: string; children: ComponentChildren; aside?: ComponentChildren }) {
	return (
		<section class="border-t border-line px-5 py-5 lg:px-6">
			<H3 aside={aside}>{title}</H3>
			{children}
		</section>
	);
}

function copy(text: string, done: () => void) {
	const fallback = () => {
		const area = document.createElement("textarea");
		area.value = text;
		area.style.position = "fixed";
		area.style.opacity = "0";
		document.body.appendChild(area);
		area.select();
		try {
			document.execCommand("copy");
			done();
		} catch {
			prompt("Copy the command:", text);
		}
		area.remove();
	};
	if (navigator.clipboard?.writeText) navigator.clipboard.writeText(text).then(done, fallback);
	else fallback();
}

function CopyButton({ text, children }: { text: string; children: ComponentChildren }) {
	const [copied, setCopied] = useState(false);
	return (
		<Button
			data-copy={text}
			title={text}
			onClick={() =>
				copy(text, () => {
					setCopied(true);
					say("Copied: " + text);
					setTimeout(() => setCopied(false), 1500);
				})
			}
		>
			<Copy size={13} aria-hidden="true" /> {copied ? "Copied" : children}
		</Button>
	);
}

export function TestDetail({ c, r }: { c: Ctx; r: Route }) {
	const t = c.byKey[r.test];
	const order = useMemo(() => ordered(r, c), [c, r.s, r.q, r.in, r.g, r.o]);
	const close = link({ test: "" });
	if (!t)
		return (
			<div class="p-6">
				<DetailHead close={close} title="Not in this report" />
				<Calm>
					This test is not in the report: the link may be from an older run. <a href={close}>See every test</a>.
				</Calm>
			</div>
		);
	const x = t.x;
	const at = order.findIndex((o) => o.key === t.key);
	const to = (o?: Test) => (o ? link({ test: o.key, lv: "all", ls: "", lq: "" }) : "");
	const cmd = rerun(c.kind, t.f.file, x.name);
	const edit = editorHref(c.model.root, t.f.file, x.line);
	return (
		<div class="@container">
			<div class="px-5 pt-4 pb-5 lg:px-6">
				<DetailHead close={close} crumbs={t.describe || undefined} title={t.title} pager={{ at, total: order.length, prev: to(order[at - 1]), next: to(at >= 0 ? order[at + 1] : undefined) }} />
				<div class="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1.5 text-xs">
					<StatusBadge status={t.status} />
					<TestPills c={c} t={t} detail />
					<span class="text-muted">
						<a href={link({ test: "", in: t.f.file })}>{t.f.file}</a>
						{x.line ? ":" + x.line : ""} · {dur(x.seconds)}
						{t.f.attempts ? " · its file ran " + t.f.attempts + " times" : ""}
					</span>
				</div>
				<div class="mt-4 flex flex-wrap gap-2">
					{cmd && <CopyButton text={cmd}>Copy the command to run it again</CopyButton>}
					{edit && (
						<LinkButton href={edit} title="Open in VS Code">
							<ExternalLink size={13} aria-hidden="true" /> Open in editor
						</LinkButton>
					)}
				</div>
			</div>
			{x.error && (
				<Section title="Error">
					<ErrorBlock c={c} t={t} />
				</Section>
			)}
			<Attempts t={t} />
			{x.snapshot && (
				<Section title="The player's screen when it failed">
					<Pre>{x.snapshot}</Pre>
				</Section>
			)}
			{x.trace && x.trace.length > 0 && <Trace x={x} />}
			<Steps t={t} />
			<Logs t={t} r={r} />
			<HistoryBlock c={c} t={t} />
			<p class="px-5 pb-6 text-2xs text-faint lg:px-6">
				<Kbd>j</Kbd> <Kbd>k</Kbd> next and previous test · <Kbd>Esc</Kbd> close
			</p>
		</div>
	);
}
