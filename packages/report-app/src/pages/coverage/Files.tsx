import { ChevronRight, FileCode, Folder } from "lucide-preact";
import { useState } from "preact/hooks";
import { level, pct, plural, ratio } from "../../lib/format.ts";
import { go, link, type Route } from "../../lib/route.ts";
import { SORTS, sortOf, tree, type CovCtx, type Node, type SortKey } from "../../model/coverage.ts";
import { Button, Empty, LEVEL_TEXT, Meter, SearchBox, Select, Token, cx } from "../../ui/kit.tsx";
import { CovKey } from "./shared.tsx";

const COLS = "grid grid-cols-[minmax(0,1fr)_76px_56px] @xl:grid-cols-[minmax(0,1fr)_56px_72px_72px_64px] @3xl:grid-cols-[minmax(0,1fr)_150px_84px_84px_72px] @[96rem]:grid-cols-[minmax(0,44rem)_200px_96px_96px_84px_1fr] items-center gap-x-3";

function Pct({ k, covered, total }: { k: CovCtx; covered: number; total: number }) {
	const p = ratio(covered, total);
	return (
		<span class={cx("num text-right text-xs", total ? LEVEL_TEXT[level(k.cov.watermarks, p)] : "text-faint")} title={total ? covered + " of " + total : "none to measure"}>
			{total ? pct(p) : "–"}
		</span>
	);
}

function Row({ k, n, depth, open, toggle, current }: { k: CovCtx; n: Node; depth: number; open: boolean; toggle: () => void; current: string }) {
	const p = ratio(n.covered, n.total), l = level(k.cov.watermarks, p);
	const lines = (
		<span class="flex items-center justify-end gap-2.5">
			<Meter p={p} level={l} label={pct(p) + " of lines run"} class="hidden w-16 @3xl:block" />
			<span class={cx("num w-12 text-right text-xs font-medium", n.total ? LEVEL_TEXT[l] : "text-faint")} title={n.total ? n.covered + " of " + n.total + " lines" : "no lines to measure"}>
				{n.total ? pct(p) : "–"}
			</span>
		</span>
	);
	const rest = (
		<>
			<span class="hidden justify-end @xl:flex">
				<Pct k={k} covered={n.fc} total={n.ft} />
			</span>
			<span class="hidden justify-end @xl:flex">
				<Pct k={k} covered={n.bc} total={n.bt} />
			</span>
			<span class={cx("num text-right text-xs", n.unrun ? "text-muted" : "text-faint")}>{n.unrun || "–"}</span>
		</>
	);
	// Indented inside the name cell, so every row keeps the same columns.
	const pad = { paddingLeft: depth * 16 + "px" };
	if (n.folder)
		return (
			<button type="button" onClick={toggle} aria-expanded={open} data-folder={n.path} class={cx(COLS, "h-8 w-full pr-3 pl-3 text-left hover:bg-hover")}>
				<span class="flex min-w-0 items-center gap-1.5" style={pad}>
					<ChevronRight size={14} class={cx("shrink-0 text-faint transition-transform", open && "rotate-90")} aria-hidden="true" />
					<Folder size={14} class="shrink-0 text-faint" aria-hidden="true" />
					<span class="truncate font-medium">{n.name}</span>
					<span class="num shrink-0 text-2xs text-faint">{n.count}</span>
				</span>
				{lines}
				{rest}
			</button>
		);
	const f = n.file!;
	return (
		<a
			href={link({ file: f.file, cl: "" })}
			data-row="file"
			data-file={f.file}
			aria-current={current === f.file ? "true" : undefined}
			title={f.file}
			class={cx(COLS, "h-8 pr-3 pl-3 text-fg hover:bg-hover hover:no-underline aria-[current]:bg-accent-wash")}
		>
			<span class="flex min-w-0 items-center gap-1.5" style={pad}>
				<span class="w-3.5 shrink-0" />
				<FileCode size={14} class="shrink-0 text-faint" aria-hidden="true" />
				<span class="truncate">{n.name}</span>
			</span>
			{lines}
			{rest}
		</a>
	);
}

/** Every file in one tree-table: folders as rows with their files' totals, files under them. */
export function CoverageFiles({ k, r }: { k: CovCtx; r: Route }) {
	const [closed, setClosed] = useState<Set<string>>(() => new Set());
	const root = tree(k.files, r.cq, r.cin, r.co);
	const [key, dir] = sortOf(r.co);
	const filtering = !!(r.cq || r.cin);
	const rows: preact.ComponentChildren[] = [];
	const walk = (n: Node, depth: number) => {
		for (const child of n.children) {
			const open = filtering || !closed.has(child.path);
			rows.push(<Row key={child.path} k={k} n={child} depth={depth} open={open} current={r.file} toggle={() => setClosed((s) => {
				const next = new Set(s);
				next.has(child.path) ? next.delete(child.path) : next.add(child.path);
				return next;
			})} />);
			if (child.folder && open) walk(child, depth + 1);
		}
	};
	walk(root, 0);
	const folders: string[] = [];
	const collect = (n: Node) => n.children.forEach((ch) => ch.folder && (folders.push(ch.path), collect(ch)));
	collect(root);
	const sortBy = (name: SortKey) => {
		// A column sorts its telling way first (worst first, or most lines not run), then the other.
		const first = name === "unrun" ? "-unrun" : name;
		go({ co: r.co === first ? (first.startsWith("-") ? name : "-" + name) : first }, true);
	};
	const head = (name: SortKey, extra = "") => (
		<span class={cx("flex", name === "name" ? "" : "justify-end", extra)}>
			<button type="button" data-sort={name} onClick={() => sortBy(name)} class={cx("inline-flex items-center gap-1 hover:text-fg", key === name && "text-fg")}>
				{SORTS[name]}
				{key === name && <span aria-hidden="true">{dir > 0 ? "↑" : "↓"}</span>}
				{key === name && <span class="sr-only">{dir > 0 ? ", sorted ascending" : ", sorted descending"}</span>}
			</button>
		</span>
	);
	return (
		<div class="@container flex min-h-0 flex-1 flex-col">
			<div class="flex shrink-0 flex-wrap items-center gap-2 border-b border-line px-4 py-2.5 lg:px-6">
				<SearchBox name="cq" value={r.cq} placeholder="Filter files  /" label="Filter files by path" onInput={(v) => go({ cq: v }, true)} class="w-64 max-w-full" />
				<Select
					label="Sort"
					value={r.co}
					onChange={(v) => go({ co: v }, true)}
					options={[
						["lines", "Lines, worst first"],
						["-unrun", "Most lines not run"],
						["functions", "Functions, worst first"],
						["branches", "Branches, worst first"],
						["name", "Name"],
						...(["lines", "-unrun", "functions", "branches", "name"].includes(r.co) ? [] : ([[r.co, "By the table"]] as [string, string][])),
					]}
				/>
				{r.cin && (
					<Token href={link({ cin: "" })} label="Show every folder">
						<span class="text-muted">in</span> {r.cin}
					</Token>
				)}
				<span class="flex-1" />
				<span class="hidden @3xl:inline-flex">
					<CovKey cov={k.cov} />
				</span>
				{!filtering && folders.length > 0 && (
					<>
						<Button onClick={() => setClosed(new Set())}>Expand all</Button>
						<Button onClick={() => setClosed(new Set(folders))}>Collapse all</Button>
					</>
				)}
			</div>
			<div class="min-h-0 flex-1 overflow-y-auto print-flow" data-scroll="list">
				<div aria-label="Covered files" class="min-w-0">
					<div class={cx(COLS, "sticky top-0 z-10 h-8 border-b border-line bg-bg/95 pr-3 pl-3 text-xs font-medium text-muted backdrop-blur")}>
						{head("name", "pl-5")}
						{head("lines")}
						{head("functions", "hidden @xl:flex")}
						{head("branches", "hidden @xl:flex")}
						{head("unrun")}
					</div>
					{rows.length ? (
						<div class="pb-6">{rows}</div>
					) : (
						<div class="p-6">
							<Empty>
								No file matches {r.cq ? "“" + r.cq + "”" : "the filters"}. <a href={link({ cq: "", cin: "" })}>Show every file</a>.
							</Empty>
						</div>
					)}
				</div>
				<p class="px-6 pb-6 text-xs text-muted" aria-live="polite">
					{filtering ? "Showing " + plural(root.count, "file") + " of " + k.files.length : plural(k.files.length, "file")}
				</p>
			</div>
		</div>
	);
}
