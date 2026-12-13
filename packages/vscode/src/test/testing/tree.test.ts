import test from "node:test";
import assert from "node:assert/strict";
import { buildTree, groupKind, nodeAt, testId, type Listing, type Node } from "../../testing/tree";

const shape = (node: Node): unknown => [node.label, node.kind, node.line, ...node.children.map(shape)];

test("files go under their kind, tests under their describe blocks", () => {
	const groups = buildTree({
		version: 1,
		files: [
			{ file: "tests/Shop.spec.luau", kind: "unit", tests: [
				{ name: "shop › buying › takes the coins", line: 12, skip: false },
				{ name: "shop › buying › refuses when poor", line: 9, skip: true },
				{ name: "shop › lists", line: 4, skip: false },
				{ name: "top", line: 2, skip: false },
			] },
			{ file: "e2e/Shop.e2e.luau", kind: "e2e", tests: [{ name: "opens", line: 10, skip: false }] },
			{ file: "tests/integration/Saves.spec.luau", kind: "integration", tests: [{ name: "loads", line: 3, skip: false }] },
		],
	});
	assert.deepEqual(groups.map(shape), [
		["Unit", "group", undefined, ["tests/Shop.spec.luau", "file", undefined,
			["shop", "describe", 4,
				["buying", "describe", 9, ["takes the coins", "test", 12], ["refuses when poor", "test", 9]],
				["lists", "test", 4]],
			["top", "test", 2]]],
		["Integration", "group", undefined, ["tests/integration/Saves.spec.luau", "file", undefined, ["loads", "test", 3]]],
		["End-to-end", "group", undefined, ["e2e/Shop.e2e.luau", "file", undefined, ["opens", "test", 10]]],
	]);
	assert.equal(groupKind(groups[1].id), "integration");
	const buying = groups[0].children[0].children[0].children[0];
	assert.equal(buying.children[0].id, testId("tests/Shop.spec.luau", "shop › buying › takes the coins"));
	assert.equal(buying.children[1].skip, true);
	assert.equal(buying.name, "shop › buying");
});

test("a test and a block of the same name get different ids", () => {
	const [unit] = buildTree({ version: 1, files: [{ file: "t.spec.luau", kind: "unit", tests: [{ name: "a", line: 1 }, { name: "a › b", line: 2 }] }] });
	const ids = unit.children[0].children.map((node) => node.id);
	assert.equal(new Set(ids).size, 2);
});

test("a file that failed to load keeps its error, and Lune's {} is an empty list", () => {
	const groups = buildTree({
		version: 1,
		// Lune writes an empty list as an object.
		files: [{ file: "e2e/Broken.e2e.luau", kind: "e2e", tests: {}, error: "the spec failed to load" }],
	} as unknown as Listing);
	assert.equal(groups[0].children[0].error, "the spec failed to load");
	assert.deepEqual(groups[0].children[0].children, []);
	assert.deepEqual(buildTree({ version: 1, files: {} } as unknown as Listing), []);
	assert.throws(() => buildTree({} as Listing), /no files/);
});

test("nodeAt picks the test or block nearest above the line, the deeper one on a tie", () => {
	const [unit] = buildTree({
		version: 1,
		files: [{ file: "t.spec.luau", kind: "unit", tests: [
			{ name: "shop › buys", line: 4 },
			{ name: "shop › sells", line: 8 },
			{ name: "top", line: 12 },
			{ name: "nowhere" },
		] }],
	});
	const file = unit.children[0];
	const name = (line: number) => nodeAt(file, line).name ?? nodeAt(file, line).id;
	assert.equal(name(1), "t.spec.luau");
	// The block starts at its first test's line, so the test wins.
	assert.equal(name(4), "shop › buys");
	assert.equal(name(7), "shop › buys");
	assert.equal(name(9), "shop › sells");
	assert.equal(name(100), "top");
});
