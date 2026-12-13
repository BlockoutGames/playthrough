// Turns the output of `playthrough list` into the test tree: kind > file > describe blocks > test.

export type Kind = "unit" | "integration" | "e2e";

export const SEPARATOR = " › ";

export interface ListedTest {
	name: string;
	line?: number | null;
	skip?: boolean;
}

export interface ListedFile {
	file: string;
	kind: Kind;
	tests: ListedTest[];
	error?: string | null;
}

export interface Listing {
	version: number;
	files: ListedFile[];
}

export interface Node {
	id: string;
	label: string;
	kind: "group" | "file" | "describe" | "test";
	file?: string;
	/** A test's full name, or a block's names joined. */
	name?: string;
	line?: number;
	skip?: boolean;
	error?: string;
	children: Node[];
}

export const testId = (file: string, name: string) => `test:${file}:${name}`;
// Describe ids differ from test ids so a test and a block of the same name never collide.
const describeId = (file: string, prefix: string) => `describe:${file}:${prefix}`;
export const groupId = (kind: Kind) => `group:${kind}`;
export const groupKind = (id: string) => id.slice("group:".length) as Kind;

// Fastest level first, as `playthrough test` runs them.
const GROUPS: [Kind, string][] = [
	["unit", "Unit"],
	["integration", "Integration"],
	["e2e", "End-to-end"],
];

export function buildTree(list: Listing): Node[] {
	if (!list || typeof list.files !== "object") throw new Error("playthrough list printed no files");
	// Lune encodes an empty list as {}.
	const listed = Array.isArray(list.files) ? list.files : [];
	const groups: Node[] = [];
	for (const [kind, label] of GROUPS) {
		const files = listed.filter((file) => file.kind === kind);
		if (files.length === 0) continue;
		groups.push({ id: groupId(kind), label, kind: "group", children: files.map(fileNode) });
	}
	return groups;
}

function fileNode(listed: ListedFile): Node {
	const node: Node = { id: listed.file, label: listed.file, kind: "file", file: listed.file, children: [] };
	if (listed.error) node.error = listed.error;
	for (const test of Array.isArray(listed.tests) ? listed.tests : []) {
		const segments = test.name.split(SEPARATOR);
		let parent = node;
		for (let depth = 1; depth < segments.length; depth++) {
			const prefix = segments.slice(0, depth).join(SEPARATOR);
			const id = describeId(listed.file, prefix);
			let block = parent.children.find((child) => child.id === id);
			if (!block) {
				block = { id, label: segments[depth - 1], kind: "describe", file: listed.file, name: prefix, children: [] };
				parent.children.push(block);
			}
			if (test.line && (block.line === undefined || test.line < block.line)) block.line = test.line;
			parent = block;
		}
		parent.children.push({
			id: testId(listed.file, test.name),
			label: segments[segments.length - 1],
			kind: "test",
			file: listed.file,
			name: test.name,
			line: test.line ?? undefined,
			skip: test.skip === true,
			children: [],
		});
	}
	return node;
}

/** The test or block nearest above `line` (1-based) in a file node, else the file itself. */
export function nodeAt(file: Node, line: number): Node {
	let best = file;
	const visit = (node: Node) => {
		// Ties go to the deeper node: a block's line is its first test's.
		if (node.line && node.line <= line && node.line >= (best.line ?? 0)) best = node;
		node.children.forEach(visit);
	};
	file.children.forEach(visit);
	return best;
}
