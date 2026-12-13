import type { CoverageFile, CoverageView, FileDetail } from "../data/types.ts";
import { ratio } from "../lib/format.ts";
import { inFolder, type Ctx } from "./run.ts";

export interface CovFile extends CoverageFile {
	lp: number | null;
	fp: number | null;
	bp: number | null;
	full: boolean;
}
/** A run's coverage totals, this one or a kept one; files unpacked from the history when needed. */
export interface CovRun {
	at: number;
	l: number[];
	f: number[];
	b: number[];
	n?: number[];
	files?: Record<string, [number, number]>;
	now?: boolean;
}
export interface CovCtx {
	c: Ctx;
	cov: CoverageView;
	files: CovFile[];
	byFile: Record<string, CovFile>;
	runs: CovRun[]; // the kept runs that measured coverage, oldest first, ending with this one
	names: string[];
	before: CovRun | null;
	now: CovRun;
}

export function covCtx(c: Ctx): CovCtx {
	if (c.cache.cov) return c.cache.cov;
	const cov = c.run.coverage!;
	const files: CovFile[] = cov.files.map((f) => ({
		...f,
		lp: ratio(f.covered, f.total),
		fp: ratio(f.fc, f.ft),
		bp: ratio(f.bc, f.bt),
		full: f.covered === f.total && f.fc === f.ft && f.bc === f.bt,
	}));
	// Coverage carried from an earlier run is that run's point, so the trend never charts it twice.
	const at = cov.from || c.run.startedAt;
	const now: CovRun = { at, l: [cov.covered, cov.total], f: [cov.functionsCovered, cov.functionsTotal], b: [cov.branchesCovered, cov.branchesTotal], files: {}, now: true };
	for (const f of files) now.files![f.file] = [f.covered, f.total];
	const runs: CovRun[] = [];
	c.runs.forEach((r, i) => {
		if (!r.c || i === c.cur || r.at === at) return;
		runs.push({ at: r.at, l: r.c.l || [], f: r.c.f || [], b: r.c.b || [], n: r.c.n || [] });
	});
	runs.push(now);
	const byFile: Record<string, CovFile> = {};
	for (const f of files) byFile[f.file] = f;
	const names = c.model.history[c.kind]?.files || [];
	return (c.cache.cov = { c, cov, files, byFile, runs, names, before: runs.length > 1 ? runs[runs.length - 2] : null, now });
}

/** An earlier run's files as file -> [covered, total]. */
export function runFiles(k: CovCtx, r: CovRun): Record<string, [number, number]> {
	if (r.files) return r.files;
	const files: Record<string, [number, number]> = {};
	const n = r.n || [];
	k.names.forEach((name, i) => {
		if (n[i * 2] >= 0) files[name] = [n[i * 2], n[i * 2 + 1]];
	});
	return (r.files = files);
}

export const metric = (r: CovRun, key: "l" | "f" | "b") => ratio(r[key][0] || 0, r[key][1] || 0);

/** The line coverage a file counts as below: [coverage] perFile, else lines, else the low watermark. */
export function floor(cov: CoverageView): [number, string] {
	const m = cov.minimums;
	if (m && m.perFile > 0) return [m.perFile, "perFile"];
	if (cov.threshold > 0) return [cov.threshold, "lines"];
	return [cov.watermarks[0] ?? 50, "watermark"];
}

export const SORTS = { name: "File", lines: "Lines", functions: "Functions", branches: "Branches", unrun: "Not run" } as const;
export type SortKey = keyof typeof SORTS;
const VALUE = { lines: "lp", functions: "fp", branches: "bp", unrun: "unrun" } as const;

/** The order key of the files: "lines" worst first, "-unrun" most first, and so on. */
export function sortOf(co: string): [SortKey, 1 | -1] {
	const key = co.replace(/^-/, "") as SortKey;
	return key in SORTS ? [key, co.startsWith("-") ? -1 : 1] : ["lines", 1];
}

export interface Node {
	name: string; // shown: a folder holding only one folder shows as one row, "src/client"
	path: string;
	folder: boolean;
	file?: CovFile;
	children: Node[];
	covered: number;
	total: number;
	fc: number;
	ft: number;
	bc: number;
	bt: number;
	unrun: number;
	count: number; // files under it
}

function compare(key: SortKey, dir: number) {
	const value = (n: Node): number | null =>
		key === "name" ? null : key === "unrun" ? n.unrun : key === "lines" ? ratio(n.covered, n.total) : key === "functions" ? ratio(n.fc, n.ft) : ratio(n.bc, n.bt);
	return (a: Node, b: Node) => {
		if (key === "name") return (a.folder === b.folder ? 0 : a.folder ? -1 : 1) || a.name.localeCompare(b.name) * dir;
		const x = value(a), y = value(b);
		// Rows with nothing to measure sort after the rest either way.
		if ((x == null) !== (y == null)) return x == null ? 1 : -1;
		return (x != null && y != null ? (x - y) * dir : 0) || a.path.localeCompare(b.path);
	};
}

/** The files as a tree of folders, each with its files' totals, filtered and sorted. */
export function tree(files: CovFile[], query: string, folder: string, co: string): Node {
	const q = query.toLowerCase();
	const root: Node = { name: "", path: "", folder: true, children: [], covered: 0, total: 0, fc: 0, ft: 0, bc: 0, bt: 0, unrun: 0, count: 0 };
	const add = (n: Node, f: CovFile) => {
		n.covered += f.covered;
		n.total += f.total;
		n.fc += f.fc;
		n.ft += f.ft;
		n.bc += f.bc;
		n.bt += f.bt;
		n.unrun += f.unrun;
		n.count++;
	};
	for (const f of files) {
		if ((q && !f.file.toLowerCase().includes(q)) || !inFolder(folder, f.file)) continue;
		const segs = f.file.split("/");
		let node = root;
		add(root, f);
		for (let i = 0; i < segs.length - 1; i++) {
			const path = segs.slice(0, i + 1).join("/");
			let next = node.children.find((n) => n.folder && n.path === path);
			if (!next) node.children.push((next = { name: segs[i], path, folder: true, children: [], covered: 0, total: 0, fc: 0, ft: 0, bc: 0, bt: 0, unrun: 0, count: 0 }));
			add(next, f);
			node = next;
		}
		const leaf: Node = { name: segs[segs.length - 1], path: f.file, folder: false, file: f, children: [], covered: 0, total: 0, fc: 0, ft: 0, bc: 0, bt: 0, unrun: 0, count: 0 };
		add(leaf, f);
		node.children.push(leaf);
	}
	const [key, dir] = sortOf(co);
	const by = compare(key, dir);
	const tidy = (n: Node) => {
		for (const child of n.children) {
			while (child.folder && child.children.length === 1 && child.children[0].folder) {
				const only = child.children[0];
				child.name += "/" + only.name;
				child.path = only.path;
				child.children = only.children;
			}
			tidy(child);
		}
		n.children.sort(by);
	};
	tidy(root);
	return root;
}

/** The files in the tree's order, for j/k and the pager. */
export function flatten(n: Node, out: CovFile[] = []): CovFile[] {
	for (const child of n.children) child.file ? out.push(child.file) : flatten(child, out);
	return out;
}

export interface FileLines {
	counts: Map<number, number>;
	arms: Map<number, [number, number, number][]>;
	/** Runs of lines to look at: statement lines not run, or run with a branch arm never taken. */
	ranges: [number, number][];
}
export function fileLines(d: FileDetail): FileLines {
	const counts = new Map<number, number>();
	for (let j = 0; j + 1 < d.c.length; j += 2) counts.set(d.c[j], d.c[j + 1]);
	const arms = new Map<number, [number, number, number][]>();
	for (const b of d.b) {
		if (!arms.has(b[0])) arms.set(b[0], []);
		arms.get(b[0])!.push(b);
	}
	const ranges: [number, number][] = [];
	let open: [number, number] | null = null;
	for (const n of [...counts.keys()].sort((a, b) => a - b)) {
		const bad = counts.get(n) === 0 || (arms.get(n) || []).some((b) => b[2] === 0);
		if (bad && !open) ranges.push((open = [n, n]));
		else if (bad) open![1] = n;
		else open = null;
	}
	return { counts, arms, ranges };
}
