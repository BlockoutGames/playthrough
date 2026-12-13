import type { CompactRun, FileResult, Model, Run, Shown, TestResult } from "../data/types.ts";
import { signature } from "../lib/errors.ts";
import type { Route } from "../lib/route.ts";

export const KIND_ORDER = ["unit", "integration", "end-to-end"];
export const KIND_LABEL: Record<string, string> = { unit: "Unit", integration: "Integration", "end-to-end": "End-to-end" };
export const kindLabel = (k: string) => KIND_LABEL[k] || k;
/** The kinds in a report, in their fixed order with unknown ones after. */
export function kindsOf(model: Model): string[] {
	const rank = (k: string) => KIND_ORDER.indexOf(k) + 1 || 99;
	return Object.keys(model.runs).sort((a, b) => rank(a) - rank(b) || (a < b ? -1 : 1));
}

const CODE: Record<string, Shown | "missing"> = { p: "passed", f: "failed", k: "flaky", s: "skipped", ".": "missing" };
export const RANK: Record<Shown, number> = { failed: 0, flaky: 1, skipped: 2, passed: 3 };
export type Change = "" | "new" | "still" | "fixed" | "added";

export interface Test {
	key: string; // "<file index>.<test index>", the address's test=
	fi: number;
	f: FileResult;
	x: TestResult;
	id: string; // "<file> › <name>", the history's id
	status: Shown;
	parts: string[]; // the name split at " › ": describe blocks, then the title
	title: string;
	describe: string;
	change: Change;
	hay?: string;
	past?: Past[];
}
export interface Past {
	at: number;
	status: Shown | "missing";
	ms: number;
	now?: boolean;
}
export interface Totals {
	all: number;
	passed: number;
	failed: number;
	flaky: number;
	skipped: number;
	broken: number;
}
/** A kept run's totals, as History and the trends chart them. */
export type Kept = Pick<CompactRun, "at" | "seconds" | "passed" | "failed" | "flaky" | "skipped" | "broken">;

export interface Ctx {
	kind: string;
	model: Model;
	run: Run;
	tests: Test[];
	byKey: Record<string, Test>;
	runs: CompactRun[]; // the history, oldest first
	index: Record<string, number>; // history id -> its place in each run's letters
	cur: number; // this run's place in the history, -1 when it is not there
	before: CompactRun | null; // the run before this one
	totals: Totals;
	cache: Record<string, any>;
}

export const statusOf = (x: TestResult): Shown => (x.flaky ? "flaky" : x.status);

export function totals(run: Run): Totals {
	const t: Totals = { all: 0, passed: 0, failed: 0, flaky: 0, skipped: 0, broken: 0 };
	for (const f of run.results) {
		if (f.error) t.broken++;
		for (const x of f.tests) {
			t.all++;
			t[statusOf(x)]++;
		}
	}
	return t;
}

/** Of the tests that ran (not skipped), how many passed; null when none ran. */
export function passRate(r: { passed?: number; failed?: number; flaky?: number }): number | null {
	const ran = (r.passed || 0) + (r.flaky || 0) + (r.failed || 0);
	return ran ? (((r.passed || 0) + (r.flaky || 0)) / ran) * 100 : null;
}

function letter(c: Ctx, ri: number, id: string): string {
	const r = c.runs[ri], i = c.index[id];
	return r && i !== undefined && typeof r.s === "string" ? r.s.charAt(i) || "." : ".";
}

const contexts = new Map<string, Ctx>();
export function ctx(model: Model, kind: string): Ctx {
	const known = contexts.get(kind);
	if (known && known.model === model) return known;
	const run = model.runs[kind];
	const tests: Test[] = [];
	run.results.forEach((f, fi) =>
		f.tests.forEach((x, ti) => {
			const parts = String(x.name).split(" › ");
			tests.push({ key: fi + "." + ti, fi, f, x, id: f.file + " › " + x.name, status: statusOf(x), parts, title: parts[parts.length - 1], describe: parts.slice(0, -1).join(" › "), change: "" });
		}),
	);
	const h = model.history[kind] || { ids: [], files: [], runs: [] };
	const index: Record<string, number> = {};
	h.ids.forEach((id, i) => (index[id] = i));
	let cur = -1;
	for (let i = h.runs.length - 1; i >= 0; i--)
		if (h.runs[i].at === run.startedAt) {
			cur = i;
			break;
		}
	const prev = cur >= 0 ? cur - 1 : h.runs.length - 1;
	const c: Ctx = { kind, model, run, tests, byKey: {}, runs: h.runs, index, cur, before: prev >= 0 ? h.runs[prev] : null, totals: totals(run), cache: {} };
	for (const t of tests) {
		c.byKey[t.key] = t;
		if (!c.before) continue;
		const was = letter(c, prev, t.id);
		if (t.status === "failed") t.change = was === "f" ? "still" : "new";
		else if (was === "f" && t.status !== "skipped") t.change = "fixed";
		else if (was === ".") t.change = "added";
	}
	contexts.set(kind, c);
	return c;
}

export const wasIn = (c: Ctx, ri: number, id: string) => letter(c, ri, id);

/** A test's outcome in each kept run, oldest first, ending with this run. */
export function pastOf(c: Ctx, t: Test): Past[] {
	if (t.past) return t.past;
	const i = c.index[t.id];
	const out: Past[] = [];
	c.runs.forEach((r, ri) => {
		if (ri === c.cur) return;
		const ch = i === undefined || typeof r.s !== "string" ? "." : r.s.charAt(i) || ".";
		out.push({ at: r.at, status: CODE[ch] || "missing", ms: i === undefined ? 0 : r.d[i] || 0 });
	});
	out.push({ at: c.run.startedAt, status: t.status, ms: Math.round((t.x.seconds || 0) * 1000), now: true });
	return (t.past = out);
}

/** How often a test's outcome was unstable: flaky, or the opposite of its run before. */
export function stability(past: Past[]) {
	let seen = 0, unstable = 0, flaky = 0, failed = 0, total = 0, last: boolean | null = null;
	for (const p of past) {
		if (p.status === "missing" || p.status === "skipped") continue;
		seen++;
		total += p.ms;
		const ok = p.status !== "failed";
		if (p.status === "flaky") flaky++;
		if (!ok) failed++;
		if (p.status === "flaky" || (last !== null && last !== ok)) unstable++;
		last = ok;
	}
	return { seen, unstable, flaky, failed, rate: seen ? (unstable / seen) * 100 : 0, average: seen ? total / seen : 0 };
}

/** The failing streak that ends with this run. */
export function streak(past: Past[]) {
	let n = 0;
	for (let i = past.length - 1; i >= 0 && past[i].status === "failed"; i--) n++;
	return { n, since: n ? past[past.length - n] : null, all: n === past.length };
}

function hay(t: Test): string {
	return (t.hay ??= (t.f.file + "\n" + t.x.name + "\n" + (t.x.error || "") + "\n" + t.x.logs.map((l) => l.message).join("\n")).toLowerCase());
}
export const inFolder = (folder: string, file: string) => !folder || file === folder || file.startsWith(folder + "/");

export function matches(r: Route, t: Test): boolean {
	if (r.s === "new" || r.s === "fixed") {
		if (t.change !== r.s) return false;
	} else if (r.s !== "all" && t.status !== r.s) return false;
	if (!inFolder(r.in, t.f.file)) return false;
	return !r.q || hay(t).includes(r.q.toLowerCase());
}
/** Whether a spec file that did not run shows under the filters. */
export function brokenShown(r: Route, f: FileResult): boolean {
	return !!f.error && (r.s === "all" || r.s === "failed") && inFolder(r.in, f.file) && (!r.q || (f.file + "\n" + f.error).toLowerCase().includes(r.q.toLowerCase()));
}

export function fileRanks(r: Route, c: Ctx): Record<number, number> {
	const files = c.run.results.map((f, fi) => ({ f, fi, worst: f.tests.reduce((w, x) => Math.min(w, RANK[statusOf(x)]), f.error ? 0 : 3) }));
	if (r.o === "duration") files.sort((a, b) => b.f.seconds - a.f.seconds || a.fi - b.fi);
	else if (r.o === "name") files.sort((a, b) => a.f.file.localeCompare(b.f.file));
	else if (r.o === "status") files.sort((a, b) => a.worst - b.worst || a.fi - b.fi);
	const rank: Record<number, number> = {};
	files.forEach((o, i) => (rank[o.fi] = i));
	return rank;
}

/** The tests the filters let through, in the order the list shows them. */
export function ordered(r: Route, c: Ctx): Test[] {
	const items = c.tests.filter((t) => matches(r, t));
	const by: ((a: Test, b: Test) => number) | undefined = {
		name: (a: Test, b: Test) => a.x.name.localeCompare(b.x.name),
		duration: (a: Test, b: Test) => b.x.seconds - a.x.seconds,
		status: (a: Test, b: Test) => RANK[a.status] - RANK[b.status],
	}[r.o];
	const within = (a: Test, b: Test) => (by ? by(a, b) : 0) || a.fi - b.fi || a.key.localeCompare(b.key, undefined, { numeric: true });
	if (r.g === "none") return items.sort(within);
	const rank = fileRanks(r, c), block: Record<string, number> = {};
	if (r.g === "describe") c.tests.forEach((t, i) => (block[t.fi + "|" + t.describe] ??= i));
	return items.sort(
		(a, b) => rank[a.fi] - rank[b.fi] || (r.g === "describe" ? block[a.fi + "|" + a.describe] - block[b.fi + "|" + b.describe] : 0) || within(a, b),
	);
}

/** Tests that changed between passing and failing across the kept runs, the most unstable first. */
export function unstableOf(c: Ctx) {
	return (c.cache.unstable ??= c.tests
		.map((t) => ({ t, past: pastOf(c, t) }))
		.filter((o) => o.past.length > 1)
		.map((o) => ({ t: o.t, st: stability(o.past) }))
		.filter((o) => o.st.unstable > 0)
		.sort((a, b) => b.st.rate - a.st.rate || b.st.unstable - a.st.unstable)) as { t: Test; st: ReturnType<typeof stability> }[];
}

export function slowestOf(c: Ctx): Test[] {
	return (c.cache.slowest ??= c.tests.filter((t) => t.status !== "skipped").sort((a, b) => b.x.seconds - a.x.seconds));
}

export interface Group {
	key: string;
	tests: Test[];
	files: FileResult[];
}
/** Failures with the same signature are one group; spec files that did not run join by their error. */
export function failureGroups(c: Ctx): Group[] {
	if (c.cache.groups) return c.cache.groups;
	const groups = new Map<string, Group>();
	const add = (text?: string) => {
		const k = signature(text);
		if (!groups.has(k)) groups.set(k, { key: k, tests: [], files: [] });
		return groups.get(k)!;
	};
	c.tests.forEach((t) => t.status === "failed" && add(t.x.error).tests.push(t));
	c.run.results.forEach((f) => f.error && add(f.error).files.push(f));
	return (c.cache.groups = [...groups.values()].sort((a, b) => b.tests.length + b.files.length - (a.tests.length + a.files.length)));
}

/** The kept runs, oldest first, ending with this one. */
export function keptRuns(c: Ctx): Kept[] {
	const runs: Kept[] = c.runs.slice();
	if (c.cur < 0) runs.push({ at: c.run.startedAt, seconds: c.run.seconds, ...c.totals });
	return runs;
}
export const failedOf = (r: { failed?: number; broken?: number }) => (r.failed || 0) + (r.broken || 0);
