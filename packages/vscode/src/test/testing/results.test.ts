import test from "node:test";
import assert from "node:assert/strict";
import { mapResults } from "../../testing/results";
import { testId } from "../../testing/tree";

test("each test becomes an outcome with its time in milliseconds", () => {
	const { tests, fileErrors } = mapResults([
		{ file: "tests/Fail.spec.luau", seconds: 0.01, tests: [
			{ name: "shop › adds", status: "failed", seconds: 0.0125, error: "expected 2 to be 3", line: 7 },
			{ name: "shop › lists", status: "passed", seconds: 0.5, flaky: true },
			{ name: "later", status: "skipped", seconds: 0 },
		] },
	]);
	assert.deepEqual(fileErrors, []);
	assert.deepEqual(tests, [
		{ id: testId("tests/Fail.spec.luau", "shop › adds"), file: "tests/Fail.spec.luau", status: "failed", duration: 13, error: "expected 2 to be 3", line: 7, flaky: false },
		{ id: testId("tests/Fail.spec.luau", "shop › lists"), file: "tests/Fail.spec.luau", status: "passed", duration: 500, error: undefined, line: undefined, flaky: true },
		{ id: testId("tests/Fail.spec.luau", "later"), file: "tests/Fail.spec.luau", status: "skipped", duration: 0, error: undefined, line: undefined, flaky: false },
	]);
});

test("a file that failed to load is a file error, and Lune's {} is an empty list", () => {
	// Lune writes an empty list as an object.
	const { tests, fileErrors } = mapResults([{ file: "e2e/Broken.e2e.luau", tests: {}, error: "the spec failed to load" }]);
	assert.deepEqual(tests, []);
	assert.deepEqual(fileErrors, [{ file: "e2e/Broken.e2e.luau", error: "the spec failed to load" }]);
	assert.deepEqual(mapResults({}), { tests: [], fileErrors: [] });
	assert.throws(() => mapResults({ file: "x" }), /list of files/);
});
