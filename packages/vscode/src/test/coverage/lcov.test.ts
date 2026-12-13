import test from "node:test";
import assert from "node:assert/strict";
import { parseLcov } from "../../coverage/lcov";

const SAMPLE = `TN:
SF:src/Shop.luau
FN:3,Shop.buy, with comma:3
FN:9,<anonymous>:9
FNDA:2,Shop.buy, with comma:3
FNDA:0,<anonymous>:9
BRDA:4,1,0,2
BRDA:4,1,1,0
BRDA:10,2,0,-
DA:3,2\r
DA:4,2
DA:10,0
end_of_record
SF:src/Other.luau
DA:1,1
end_of_record
`;

test("lines, functions and branches per file", () => {
	const files = parseLcov(SAMPLE);
	assert.deepEqual([...files.keys()], ["src/Shop.luau", "src/Other.luau"]);
	const shop = files.get("src/Shop.luau");
	assert.ok(shop);
	assert.deepEqual([...shop.lines], [[3, 2], [4, 2], [10, 0]]);
	assert.deepEqual([...shop.functions], [
		["Shop.buy, with comma:3", { line: 3, hits: 2 }],
		["<anonymous>:9", { line: 9, hits: 0 }],
	]);
	assert.deepEqual([...shop.branches.values()], [
		{ line: 4, label: "branch 1.0", taken: 2 },
		{ line: 4, label: "branch 1.1", taken: 0 },
		{ line: 10, label: "branch 2.0", taken: 0 },
	]);
});

test("parsing into the same map adds the hits up", () => {
	const files = parseLcov(SAMPLE, parseLcov(SAMPLE));
	const shop = files.get("src/Shop.luau");
	assert.ok(shop);
	assert.equal(shop.lines.get(3), 4);
	assert.equal(shop.functions.get("Shop.buy, with comma:3")?.hits, 4);
	assert.equal(shop.branches.get("4,1,0")?.taken, 4);
	assert.equal(files.get("src/Other.luau")?.lines.get(1), 2);
});
