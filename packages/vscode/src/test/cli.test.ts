import test from "node:test";
import assert from "node:assert/strict";
import { splitCommand, runArgs, tomlString } from "../cli";

test("splitCommand splits on spaces and keeps quoted words together", () => {
	assert.deepEqual(splitCommand("playthrough"), ["playthrough"]);
	assert.deepEqual(splitCommand("  lune run packages/cli/src/main.luau --  "), ["lune", "run", "packages/cli/src/main.luau", "--"]);
	assert.deepEqual(splitCommand(`"C:\\Program Files\\pt.exe" 'a b' c""d ""`), ["C:\\Program Files\\pt.exe", "a b", "cd", ""]);
	assert.deepEqual(splitCommand("C:\\tools\\playthrough.exe"), ["C:\\tools\\playthrough.exe"]);
	assert.deepEqual(splitCommand(""), []);
	assert.throws(() => splitCommand('"open'), /unclosed/);
});

test("runArgs picks the command and passes the filters", () => {
	assert.deepEqual(runArgs({ kind: "unit", files: ["tests/A.spec.luau"], json: "r.json" }), ["test", "tests/A.spec.luau", "--json", "r.json"]);
	assert.deepEqual(runArgs({ kind: "e2e", files: ["e2e/Shop.e2e.luau"], test: "shop › buys", coverage: true, json: "r.json" }), [
		"run",
		"e2e/Shop.e2e.luau",
		"--test",
		"shop › buys",
		"--coverage",
		"--json",
		"r.json",
	]);
	assert.deepEqual(runArgs({ kind: "e2e", grep: "shop › ", lastFailed: true, json: "r.json" }), [
		"run",
		"--grep",
		"shop › ",
		"--last-failed",
		"--json",
		"r.json",
	]);
});

test("tomlString reads a top-level string key", () => {
	const text = 'unit = "tests"\n# coverageDir = "no"\n  coverageDir = "out/cov" # a comment\nreport = \'r\'\n';
	assert.equal(tomlString(text, "coverageDir"), "out/cov");
	assert.equal(tomlString(text, "report"), "r");
	assert.equal(tomlString(text, "specs"), undefined);
});
