import { ArrowDown, ArrowUp } from "lucide-preact";
import { useEffect, useMemo, useRef, useState } from "preact/hooks";
import { fileDetail } from "../../data/load.ts";
import { editorHref } from "../../lib/errors.ts";
import { level, pct, plural, split } from "../../lib/format.ts";
import { highlight } from "../../lib/highlight.ts";
import { link, type Route } from "../../lib/route.ts";
import { fileLines, flatten, tree, type CovCtx } from "../../model/coverage.ts";
import { Button, Calm, Kbd, LEVEL_TEXT, LinkButton, Meter, cx } from "../../ui/kit.tsx";
import { DetailHead, say } from "../../app/frame.tsx";

/** One covered file: its numbers, its functions and its source with every line marked. */
export function FileView({ k, r }: { k: CovCtx; r: Route }) {
	const f = k.byFile[r.file];
	const d = useMemo(() => (f ? fileDetail(k.c.kind, f.file) : undefined), [k, f]);
	const order = useMemo(() => flatten(tree(k.files, r.cq, r.cin, r.co)), [k, r.cq, r.cin, r.co]);
	const close = link({ file: "" });
	if (!f || !d)
		return (
			<div class="p-6">
				<DetailHead close={close} title="Not in this report" />
				<Calm>
					This file is not in the report: the link may be from an older run. <a href={close}>See every file</a>.
				</Calm>
			</div>
		);
	const at = order.findIndex((o) => o.file === f.file);
	const [dir, name] = split(f.file);
	return (
		<div>
			<div class="px-5 pt-4 lg:px-6">
				<DetailHead
					close={close}
					crumbs={dir}
					title={name}
					pager={{ at, total: order.length, prev: at > 0 ? link({ file: order[at - 1].file, cl: "" }) : "", next: at >= 0 && at < order.length - 1 ? link({ file: order[at + 1].file, cl: "" }) : "" }}
					label="file"
				/>
				<div class="mt-4 grid grid-cols-3 gap-4">
					{(
						[
							["Lines", f.lp, f.covered, f.total],
							["Functions", f.fp, f.fc, f.ft],
							["Branches", f.bp, f.bc, f.bt],
						] as const
					).map(([label, p, covered, total]) => {
						const l = level(k.cov.watermarks, p);
						return (
							<div key={label}>
								<div class="text-xs text-muted">{label}</div>
								<div class={cx("num mt-0.5 text-lg font-semibold", LEVEL_TEXT[l])}>{pct(p)}</div>
								<Meter p={p} level={l} label={pct(p) + " of " + label.toLowerCase()} class="mt-1.5" />
								<div class="num mt-1 text-xs text-muted">{total ? covered + " of " + total : "none to measure"}</div>
							</div>
						);
					})}
				</div>
				<Functions fns={d.f} />
			</div>
			<Source k={k} r={r} d={d} file={f.file} unrun={f.unrun} key={f.file} />
		</div>
	);
}

function Functions({ fns }: { fns: { name: string; line: number; calls: number }[] }) {
	if (!fns.length) return null;
	const sorted = fns.slice().sort((a, b) => Number(a.calls > 0) - Number(b.calls > 0) || a.line - b.line);
	const uncalled = sorted.filter((fn) => !fn.calls).length;
	return (
		<details class="group mt-5 border-t border-line pt-3" open={uncalled > 0 && fns.length <= 12}>
			<summary class="flex cursor-pointer list-none items-center justify-between text-xs">
				<span class="font-semibold tracking-wide text-muted uppercase">Functions</span>
				<span class={uncalled ? "text-fail-text" : "text-muted"}>
					{fns.length - uncalled} of {fns.length} called
				</span>
			</summary>
			<ul class="mt-2 divide-y divide-line">
				{sorted.map((fn) => (
					<li key={fn.line + fn.name} class="flex items-center gap-3 py-1">
						<a href={link({ cl: String(fn.line) })} class="min-w-0 flex-1 truncate font-mono text-xs">
							{fn.name}
						</a>
						<span class="num text-xs text-faint">:{fn.line}</span>
						<span class={cx("num w-24 text-right text-xs", fn.calls ? "text-muted" : "text-fail-text")}>{fn.calls ? fn.calls + "×" : "never called"}</span>
					</li>
				))}
			</ul>
		</details>
	);
}

function Source({ k, r, d, file, unrun }: { k: CovCtx; r: Route; d: NonNullable<ReturnType<typeof fileDetail>>; file: string; unrun: number }) {
	const lines = useMemo(() => highlight(d.s.replace(/\r\n/g, "\n")), [d]);
	const marks = useMemo(() => fileLines(d), [d]);
	const [jump, setJump] = useState(-1);
	const body = useRef<HTMLTableSectionElement>(null);
	const ranges = marks.ranges;
	const reveal = (line: number) => {
		const row = body.current?.querySelector<HTMLElement>("#L" + line);
		row?.scrollIntoView({ block: "center" });
	};
	useEffect(() => {
		if (r.cl) reveal(+r.cl);
	}, [r.cl]);
	const step = (n: number) => {
		if (!ranges.length) return;
		const next = jump < 0 ? (n > 0 ? 0 : ranges.length - 1) : (jump + n + ranges.length) % ranges.length;
		setJump(next);
		const [a, b] = ranges[next];
		reveal(a);
		say("Not run " + (next + 1) + " of " + ranges.length + ": line" + (a === b ? " " + a : "s " + a + " to " + b));
	};
	const current = jump >= 0 ? ranges[jump] : null;
	const target = r.cl ? +r.cl : 0;
	const edit = editorHref(k.c.model.root, file, ranges[0]?.[0]);
	return (
		<section aria-label="Source" class="mt-5">
			<div class="sticky top-0 z-10 flex flex-wrap items-center gap-2 border-y border-line bg-surface/95 px-5 py-2 backdrop-blur lg:px-6">
				<span class="text-xs text-muted">
					{unrun ? plural(unrun, "line") + " not run" : "Every line ran"}
					{ranges.length > 0 && ", " + plural(ranges.length, "place") + " to look at"}
				</span>
				<span class="flex-1" />
				{ranges.length > 0 && (
					<>
						<Button data-jump="-1" onClick={() => step(-1)} title="Previous lines not run (p)">
							<ArrowUp size={13} aria-hidden="true" /> Previous <Kbd>p</Kbd>
						</Button>
						<Button data-jump="1" onClick={() => step(1)} title="Next lines not run (n)">
							<ArrowDown size={13} aria-hidden="true" /> Next <Kbd>n</Kbd>
						</Button>
					</>
				)}
				{edit && (
					<LinkButton href={edit} title="Open in VS Code">
						Open in editor
					</LinkButton>
				)}
			</div>
			{d.s ? (
				<div class="overflow-x-auto pb-4">
					<table class="w-full border-collapse font-mono text-[12px] leading-5">
						<tbody ref={body}>
							{lines.map((tokens, i) => {
								const n = i + 1, has = marks.counts.has(n), hits = marks.counts.get(n) ?? 0, arms = marks.arms.get(n) || [];
								const missed = arms.filter((b) => b[2] === 0).length;
								const cls = !has ? "" : hits === 0 ? "miss" : missed ? "part" : "hit";
								const here = (current && n >= current[0] && n <= current[1]) || n === target;
								return (
									<tr
										key={n}
										id={"L" + n}
										class={cx(cls === "miss" && "bg-fail-wash", cls === "part" && "bg-flaky-wash", here && "outline-2 -outline-offset-2 outline-accent")}
									>
										<td
											class={cx(
												"w-12 pr-3 pl-4 text-right align-top text-faint select-none",
												cls === "miss" && "shadow-[inset_2px_0_var(--fail)]",
												cls === "part" && "shadow-[inset_2px_0_var(--flaky)]",
											)}
										>
											{n}
										</td>
										<td class="w-12 pr-2 text-right align-top text-2xs text-faint select-none">
											{!has ? "" : hits === 0 ? (
												<>
													<span class="sr-only">not run</span>
													<span aria-hidden="true" class="text-fail-text">0</span>
												</>
											) : (
												hits + "×"
											)}
										</td>
										<td class="w-10 pr-2 align-top select-none">
											{arms.length > 0 && (
												<span
													tabIndex={0}
													data-tip={arms.map((b) => "arm " + b[1] + ": " + (b[2] ? "taken " + b[2] + "×" : "never taken")).join("\n")}
													class={cx("inline-block rounded px-1 text-2xs leading-4", missed ? "bg-flaky-wash text-flaky-text" : "bg-subtle text-faint")}
												>
													{arms.length - missed}/{arms.length}
												</span>
											)}
										</td>
										<td class="pr-6 whitespace-pre">
											{tokens.map(([text, c], j) => (c ? <span key={j} class={"t-" + c}>{text}</span> : text))}
										</td>
									</tr>
								);
							})}
						</tbody>
					</table>
				</div>
			) : (
				<div class="p-6">
					<Calm>The source of this file was not kept.</Calm>
				</div>
			)}
		</section>
	);
}
