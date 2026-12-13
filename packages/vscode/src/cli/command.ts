// Builds the playthrough command lines. No vscode import, so the tests run in plain Node.

import { SEPARATOR, type Kind, type Node } from "../testing/tree";

/**
 * Splits a command setting into words. Quotes group words; backslashes stay literal so that
 * Windows paths such as C:\tools\playthrough.exe work unquoted.
 */
export function splitCommand(text: string): string[] {
	const words: string[] = [];
	let word = "";
	let started = false;
	let quote: string | null = null;
	for (const char of text) {
		if (quote) {
			if (char === quote) quote = null;
			else word += char;
		} else if (char === '"' || char === "'") {
			quote = char;
			started = true;
		} else if (/\s/.test(char)) {
			if (started) words.push(word);
			word = "";
			started = false;
		} else {
			word += char;
			started = true;
		}
	}
	if (quote) throw new Error(`unclosed ${quote} in the command: ${text}`);
	if (started) words.push(word);
	return words;
}

export interface RunOptions {
	kind: Kind;
	files?: string[];
	test?: string;
	grep?: string;
	lastFailed?: boolean;
	coverage?: boolean;
	json: string;
}

/** The arguments of one test run, after the command's own words. */
export function runArgs(options: RunOptions): string[] {
	// `test` alone runs every level, so name the one this run is for.
	const level = { unit: ["test", "--unit"], integration: ["test", "--integration"], e2e: ["run"] }[options.kind];
	const args = [...level, ...(options.files ?? [])];
	if (options.test) args.push("--test", options.test);
	if (options.grep) args.push("--grep", options.grep);
	if (options.lastFailed) args.push("--last-failed");
	if (options.coverage) args.push("--coverage");
	args.push("--json", options.json);
	return args;
}

/** How a run profile or command runs the tests. */
export interface Mode {
	coverage?: boolean;
	lastFailed?: boolean;
}

/** The arguments that run the chosen nodes of one kind. */
export function requestArgs(kind: Kind, nodes: Node[], mode: Mode, json: string): string[] {
	const single = nodes.length === 1 ? nodes[0] : undefined;
	// A group, or the last failed tests, runs every file of its kind.
	const files =
		mode.lastFailed || nodes.some((node) => node.kind === "group") ? [] : [...new Set(nodes.map((node) => node.file ?? ""))];
	return runArgs({
		kind,
		files,
		test: single?.kind === "test" ? single.name : undefined,
		// A block's tests are the names that start with its own.
		grep: single?.kind === "describe" ? single.name + SEPARATOR : undefined,
		lastFailed: mode.lastFailed,
		coverage: mode.coverage,
		json,
	});
}
