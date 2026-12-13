import test from "node:test";
import assert from "node:assert/strict";
import { splitCommand, runArgs, requestArgs } from "../../cli/command";
import { buildTree } from "../../testing/tree";

test("splitCommand splits on spaces and keeps quoted words together", () => {
	assert.deepEqual(splitCommand("playthrough"), ["playthrough"]);
	assert.deepEqual(splitCommand("  lune run packages/cli/src/main.luau --  "), ["lune", "run", "packages/cli/src/main.luau", "--"]);
	assert.deepEqual(splitCommand(`"C:\\Program Files\\pt.exe" 'a b' c""d ""`), ["C:\\Program Files\\pt.exe", "a b", "cd", ""]);
	assert.deepEqual(splitCommand("C:\\tools\\playthrough.exe"), ["C:\\tools\\playthrough.exe"]);
	assert.deepEqual(splitCommand(""), []);
	assert.throws(() => splitCommand('"open'), /unclosed/);
});

test("runArgs picks the command and passes the filters", () => {
	assert.deepEqual(runArgs({ kind: "unit", files: ["tests/A.spec.luau"], json: "r.json" }), ["test", "--unit", "tests/A.spec.luau", "--json", "r.json"]);
	assert.deepEqual(runArgs({ kind: "integration", json: "r.json" }), ["test", "--integration", "--json", "r.json"]);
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

test("requestArgs runs a test by name, a block by prefix, and files or groups whole", () => {
	const [unit] = buildTree({
		version: 1,
		files: [
			{ file: "tests/A.spec.luau", kind: "unit", tests: [{ name: "shop › buys", line: 3 }, { name: "top", line: 9 }] },
			{ file: "tests/B.spec.luau", kind: "unit", tests: [{ name: "b", line: 1 }] },
		],
	});
	const [a, b] = unit.children;
	const [shop, top] = a.children;
	const buys = shop.children[0];

	assert.deepEqual(requestArgs("unit", [buys], {}, "r.json"), ["test", "--unit", "tests/A.spec.luau", "--test", "shop › buys", "--json", "r.json"]);
	assert.deepEqual(requestArgs("unit", [shop], {}, "r.json"), ["test", "--unit", "tests/A.spec.luau", "--grep", "shop › ", "--json", "r.json"]);
	// Several nodes run their files, once each; the results pick out the chosen tests.
	assert.deepEqual(requestArgs("unit", [buys, top, b], {}, "r.json"), ["test", "--unit", "tests/A.spec.luau", "tests/B.spec.luau", "--json", "r.json"]);
	assert.deepEqual(requestArgs("unit", [a], { coverage: true }, "r.json"), ["test", "--unit", "tests/A.spec.luau", "--coverage", "--json", "r.json"]);
	assert.deepEqual(requestArgs("unit", [unit], {}, "r.json"), ["test", "--unit", "--json", "r.json"]);
	assert.deepEqual(requestArgs("e2e", [unit], { lastFailed: true }, "r.json"), ["run", "--last-failed", "--json", "r.json"]);
});
