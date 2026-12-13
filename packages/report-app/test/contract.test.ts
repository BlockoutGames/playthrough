// The data page.luau writes must be what src/data/types.ts says, once load.ts normalises it. The
// samples are taken from reports the CLI rendered (npm run samples), so a change on either side
// that the other misses fails here.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { normalize } from "../src/data/load.ts";

type Shape = "string" | "number" | "boolean" | "array" | "object";
type Fields = Record<string, Shape | `${Shape}?`>;

function check(where: string, value: any, fields: Fields) {
	assert.equal(typeof value, "object", where);
	for (const [key, want] of Object.entries(fields)) {
		const optional = want.endsWith("?");
		const shape = want.replace("?", "");
		const v = value[key];
		if (v === undefined || v === null) {
			assert.ok(optional, `${where}.${key} is missing`);
			continue;
		}
		const got = Array.isArray(v) ? "array" : typeof v;
		assert.equal(got, shape, `${where}.${key}`);
	}
}

const RUN: Fields = { kind: "string", startedAt: "number", seconds: "number", shards: "number", results: "array", coverage: "object?", snippets: "object", environment: "object?" };
const FILE: Fields = { file: "string", tests: "array", error: "string?", logs: "array", seconds: "number", attempts: "number?", timings: "object?" };
const TEST: Fields = { name: "string", status: "string", seconds: "number", error: "string?", line: "number?", snapshot: "string?", steps: "array", logs: "array", flaky: "boolean?", earlier: "array?", trace: "array?" };
const COVERAGE: Fields = {
	percent: "number",
	covered: "number",
	total: "number",
	functionsCovered: "number",
	functionsTotal: "number",
	branchesCovered: "number",
	branchesTotal: "number",
	threshold: "number",
	watermarks: "array",
	html: "boolean",
	files: "array",
	from: "number?",
};
const COV_FILE: Fields = { file: "string", covered: "number", total: "number", fc: "number", ft: "number", bc: "number", bt: "number", unrun: "number", ranges: "string" };
const HISTORY_RUN: Fields = { at: "number", seconds: "number", passed: "number", failed: "number", flaky: "number", skipped: "number", broken: "number", s: "string", d: "array", c: "object?" };

const folder = new URL("../samples/", import.meta.url);
const samples = readdirSync(folder).filter((name) => name.endsWith(".json"));

test("there are samples to check", () => assert.ok(samples.length > 0));

for (const name of samples) {
	test(`${name} matches the types`, () => {
		const raw = JSON.parse(readFileSync(new URL(name, folder), "utf8"));
		const model = normalize(raw.data);
		check("model", model, { project: "string", root: "string?", generatedAt: "number?", runs: "object", history: "object" });
		assert.ok(Object.keys(model.runs).length > 0, "a report has a run");
		for (const [kind, run] of Object.entries(model.runs)) {
			check(`runs.${kind}`, run, RUN);
			if (run.environment) check(`runs.${kind}.environment`, run.environment, { workers: "number?", placeBuild: "number?" });
			assert.equal(run.kind, kind);
			for (const f of run.results) {
				check(`${kind} ${f.file}`, f, FILE);
				for (const [phase, seconds] of Object.entries(f.timings || {})) assert.equal(typeof seconds, "number", `${f.file} ${phase}`);
				for (const t of f.tests) {
					check(`${kind} ${f.file} › ${t.name}`, t, TEST);
					assert.ok(["passed", "failed", "skipped"].includes(t.status), t.status);
				}
			}
			if (run.coverage) {
				check(`runs.${kind}.coverage`, run.coverage, COVERAGE);
				for (const f of run.coverage.files) check(`coverage ${f.file}`, f, COV_FILE);
			}
		}
		for (const [kind, h] of Object.entries(model.history)) {
			check(`history.${kind}`, h, { ids: "array", files: "array", runs: "array" });
			for (const r of h.runs) {
				check(`history.${kind} run`, r, HISTORY_RUN);
				assert.ok(r.s.length <= h.ids.length, "a letter per id at most");
			}
		}
		for (const [kind, files] of Object.entries<any>(raw.coverage || {})) {
			for (const [file, d] of Object.entries<any>(files)) check(`detail ${kind} ${file}`, d, { c: "array", f: Array.isArray(d.f) ? "array" : "object", b: Array.isArray(d.b) ? "array" : "object", s: "string" });
		}
	});
}

test("normalize turns Lune's empty-table {} into lists", () => {
	const model = normalize({
		project: "p",
		runs: { unit: { kind: "unit", startedAt: 1, seconds: 0, shards: 1, results: [{ file: "a", tests: {}, logs: {}, seconds: 0 }], snippets: {} } },
		history: { unit: { ids: {}, files: {}, runs: {} } },
	});
	assert.deepEqual(model.runs.unit.results[0].tests, []);
	assert.deepEqual(model.runs.unit.results[0].logs, []);
	assert.deepEqual(model.history.unit.runs, []);
});
