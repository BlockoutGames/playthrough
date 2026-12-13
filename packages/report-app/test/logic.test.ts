import { test } from "node:test";
import assert from "node:assert/strict";
import type { CoverageView, Model, Run } from "../src/data/types.ts";
import { rerun, parseError, signature, editorHref } from "../src/lib/errors.ts";
import { dur, pct, level } from "../src/lib/format.ts";
import { link, read, setKinds } from "../src/lib/route.ts";
import { search } from "../src/lib/search.ts";
import { covCtx, fileLines, flatten, tree, type CovFile } from "../src/model/coverage.ts";
import { ctx, kindsOf } from "../src/model/run.ts";

const run = (kind: string, startedAt: number, coverage?: CoverageView): Run => ({ kind, startedAt, seconds: 1, shards: 1, results: [], snippets: {}, coverage });

test("percentages never round up to 100 short of everything", () => {
	assert.equal(pct(99.96), "99.9%");
	assert.equal(pct(100), "100.0%");
	assert.equal(pct(null), "–");
	assert.equal(dur(0.25), "250ms");
	assert.equal(dur(75), "1m 15s");
	assert.equal(level([50, 80], 79.9), "fair");
	assert.equal(level([50, 80], null), "none");
});

test("kinds come unit, integration, end-to-end, then unknown ones by name", () => {
	const model = { project: "p", history: {}, runs: { zeta: run("zeta", 1), "end-to-end": run("end-to-end", 1), unit: run("unit", 1), integration: run("integration", 1) } } as Model;
	assert.deepEqual(kindsOf(model), ["unit", "integration", "end-to-end", "zeta"]);
});

test("the command to run a test again names its level", () => {
	assert.equal(rerun("unit", "a.spec.luau", "x"), "playthrough test --unit 'a.spec.luau' --test 'x'");
	assert.equal(rerun("integration", "a.spec.luau", "x"), "playthrough test --integration 'a.spec.luau' --test 'x'");
	assert.equal(rerun("end-to-end", "shop/a.e2e.luau", "shop › buys (x2), at 10:00"), "playthrough run 'shop/a.e2e.luau' --test 'shop › buys (x2), at 10:00'");
	// Anything a shell could read: POSIX and PowerShell expansion, cmd metacharacters, fish escapes.
	for (const bad of ["$(hi)", "`x`", 'say "hi"', "a & b", "a | b", "%PATH%", "a^b", "a!b", "a\\b", "a;b", "a<b"]) {
		assert.equal(rerun("unit", "a.spec.luau", bad), "", bad);
	}
	assert.equal(rerun("unit", "a.spec.luau", "it's"), "");
	assert.equal(rerun("unit", "a.spec.luau", "a\nb"), "");
	assert.equal(rerun("unit", "a.spec.luau", "it\u2019s"), "");
	assert.equal(rerun("unit", "a.spec.luau", "a\u2028b"), "");
	assert.equal(rerun("unit", "a.spec.luau", "a\u0085b"), "");
	assert.equal(rerun("unit", "a.spec.luau", "café"), "playthrough test --unit 'a.spec.luau' --test 'café'");
});

test("errors read back into diffs and frames; signatures drop what varies", () => {
	const e = parseError("expected 40 to be 50\nstack traceback:\ntests/Economy.spec.luau:12 function x");
	assert.deepEqual(e.diffs[0], { label: "", expected: "50", received: "40" });
	assert.deepEqual(e.frames[0], { file: "tests/Economy.spec.luau", line: 12, fn: "x" });
	assert.equal(signature("src/a.luau:3: got 12"), signature("src/b.luau:9: got 7"));
	assert.equal(editorHref("C:/p", "../x.luau"), "");
	assert.equal(editorHref("C:/p", "src/a.luau", 4), "vscode://file/C:/p/src/a.luau:4");
});

test("links keep the old keys, drop defaults and clear what belongs to a closed test or file", () => {
	setKinds(["unit", "end-to-end"]);
	const r = read("#kind=end-to-end&view=tests&test=0.1&lv=error");
	assert.equal(r.kind, "end-to-end");
	assert.equal(r.lv, "error");
	assert.equal(read("#kind=nope&view=insights").kind, "unit");
	assert.equal(read("#view=insights").view, "dashboard");
	assert.equal(link({ test: "" }, r), "#kind=end-to-end&view=tests");
	assert.equal(link({ view: "coverage", cv: "files", cl: "12" }, read("#kind=unit")), "#kind=unit&view=coverage&cv=files");
});

test("the palette needs every word and puts names that start with the first one first", () => {
	const items = ["shop buys", "buys the shop", "inventory"].map((label) => ({ label, hay: label }));
	assert.deepEqual(search(items, "shop").map((i) => i.label), ["shop buys", "buys the shop"]);
	assert.deepEqual(search(items, "shop inv"), []);
});

const covFile = (file: string, covered: number, total: number): CovFile => ({ file, covered, total, fc: 0, ft: 0, bc: 0, bt: 0, unrun: total - covered, ranges: "", lp: (covered / total) * 100, fp: null, bp: null, full: false });

test("the files tree rolls folders up and joins single-folder chains", () => {
	const root = tree([covFile("src/a/x.luau", 1, 4), covFile("src/a/y.luau", 4, 4), covFile("lib/z.luau", 0, 2)], "", "", "lines");
	assert.equal(root.total, 10);
	const src = root.children.find((n) => n.path === "src/a")!;
	assert.equal(src.name, "src/a");
	assert.equal(src.covered, 5);
	// worst first: lib (0%) before src/a (50%)
	assert.deepEqual(flatten(root).map((f) => f.file), ["lib/z.luau", "src/a/x.luau", "src/a/y.luau"]);
	assert.equal(tree([covFile("src/a/x.luau", 1, 4)], "nothing", "", "lines").count, 0);
});

test("carried coverage is the earlier run's point on the trend, never charted twice", () => {
	const cov: CoverageView = { percent: 50, covered: 1, total: 2, functionsCovered: 0, functionsTotal: 0, branchesCovered: 0, branchesTotal: 0, threshold: 0, watermarks: [50, 80], html: true, files: [], from: 500 };
	const c = { l: [1, 2], f: [0, 0], b: [0, 0], n: [] };
	const h = (at: number) => ({ at, seconds: 1, passed: 0, failed: 0, flaky: 0, skipped: 0, broken: 0, s: "", d: [] });
	const model: Model = { project: "p", runs: { unit: run("unit", 900, cov) }, history: { unit: { ids: [], files: [], runs: [{ ...h(400), c }, { ...h(500), c }, h(900)] } } };
	const k = covCtx(ctx(model, "unit"));
	assert.deepEqual(k.runs.map((r) => r.at), [400, 500]);
	assert.equal(k.now.at, 500);
});

test("a file's lines: counts, arms and the unrun ranges to jump between", () => {
	const lines = fileLines({ c: [1, 3, 2, 0, 3, 0, 4, 2, 5, 1], f: [], b: [[5, 1, 0], [5, 2, 4]], s: "a\nb\nc\nd\ne" });
	assert.equal(lines.counts.get(1), 3);
	assert.equal(lines.counts.get(2), 0);
	// line 5 ran, but one of its arms never did
	assert.deepEqual(lines.ranges, [[2, 3], [5, 5]]);
	assert.equal(lines.arms.get(5)!.length, 2);
});
