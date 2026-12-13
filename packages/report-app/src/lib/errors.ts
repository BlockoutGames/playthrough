import { firstLine } from "./format.ts";

export interface Diff {
	label: string;
	expected: string;
	received: string;
}
export interface Frame {
	file: string;
	line: number;
	fn: string;
}
export interface ParsedError {
	message: string[];
	diffs: Diff[];
	snapshot: string[] | null;
	frames: Frame[];
}

// The matcher messages of Expect.luau and the locator matchers, read back into what was expected
// and what was received.
export function parseLine(line: string): Diff | null {
	let m: RegExpExecArray | null;
	if ((m = /^expect\((.*)\)(\.never)?\.(\w+)\((.*)\): got (.*) after ([\d.]+)s$/.exec(line)))
		return m[2] ? null : { label: m[3] + " on " + m[1], expected: m[4], received: m[5] };
	if ((m = /(?:^|: )((?:\.[^\s:]*)|value): got (.*), expected (.*)$/.exec(line)))
		return { label: m[1] === "value" ? "" : "at " + m[1], expected: m[3], received: m[2] };
	if ((m = /^expected length (.*), got (.*)$/.exec(line))) return { label: "length", expected: m[1], received: m[2] };
	if ((m = /^expected an error containing (.*), got (.*)$/.exec(line)))
		return { label: "error message", expected: "containing " + m[1], received: m[2] };
	if ((m = /^expected the mock to have been called (\d+) times, it was called (\d+) times$/.exec(line)))
		return { label: "calls", expected: m[1], received: m[2] };
	if ((m = /^expected (?:a call|the last call to be|call \d+ to be) with (.*); calls: (.*)$/.exec(line)))
		return { label: "calls", expected: m[1], received: m[2] };
	if ((m = /^expected (.*) to be (.*), got (.*)$/.exec(line))) return { label: m[1], expected: m[2], received: m[3] };
	if (/^expected (.*) not to /.test(line)) return null;
	if ((m = /^expected (.*) to be (truthy|falsy|nil)$/.exec(line))) return { label: "", expected: m[2], received: m[1] };
	if ((m = /^expected (.*) to be (.*)$/.exec(line))) return { label: "", expected: m[2], received: m[1] };
	if ((m = /^expected (.*) (>=|<=|>|<) (.*)$/.exec(line))) return { label: "", expected: m[2] + " " + m[3], received: m[1] };
	if ((m = /^expected (.*) to (contain|match) (.*)$/.exec(line))) return { label: "", expected: m[2] + "s " + m[3], received: m[1] };
	return null;
}

const FRAME = /^\s*(?:\[string "(.+?)"\]|([^\s:"][^:"]*?)):(\d+)(?::\s*|\s+|$)(?:function\s+)?(.*)$/;

export function parseError(text: string | undefined): ParsedError {
	const lines = String(text || "").replace(/\r\n/g, "\n").split("\n");
	const out: ParsedError = { message: [], diffs: [], snapshot: null, frames: [] };
	for (let i = 0; i < lines.length; i++) {
		const line = lines[i];
		if (/^snapshot ".*" does not match \(- snapshot, \+ received\):$/.test(line)) {
			out.message.push(line);
			const diff: string[] = [];
			for (i++; i < lines.length && /^( {2}|- |\+ )/.test(lines[i]); i++) diff.push(lines[i]);
			out.snapshot = diff;
			i--;
			continue;
		}
		if (/^stack traceback:?$/i.test(line.trim())) continue;
		const f = FRAME.exec(line);
		const path = f && (f[1] || f[2]);
		if (f && path && i > 0 && /[/.]/.test(path)) {
			out.frames.push({ file: path.replace(/\\/g, "/"), line: +f[3], fn: f[4] });
			continue;
		}
		if (f && path && i === 0 && /\.luau?$/.test(path)) out.frames.push({ file: path.replace(/\\/g, "/"), line: +f[3], fn: "" });
		const d = parseLine(line.trim());
		if (d && out.diffs.length < 5) out.diffs.push(d);
		out.message.push(line);
	}
	return out;
}

/** Expected and received split where they differ: [same start, the difference, same end]. */
export function marked(a: string, b: string): [[string, string, string], [string, string, string]] {
	let start = 0, end = 0;
	while (start < a.length && start < b.length && a[start] === b[start]) start++;
	while (end < a.length - start && end < b.length - start && a[a.length - 1 - end] === b[b.length - 1 - end]) end++;
	const part = (s: string): [string, string, string] => [s.slice(0, start), s.slice(start, s.length - end), s.slice(s.length - end)];
	return [part(a), part(b)];
}

/** The first line of an error with what varies between tests taken out: numbers, paths, addresses. */
export function signature(text: string | undefined): string {
	return (
		firstLine(text)
			.replace(/(?:[A-Za-z]:)?[\w./\\-]*[/\\][\w./\\-]+(?::\d+)*/g, "‹path›")
			.replace(/[\w.-]+\.luau?(?::\d+)*/g, "‹file›")
			.replace(/0x[0-9a-f]+/gi, "#")
			.replace(/-?\d+(?:\.\d+)?(?:e[+-]?\d+)?/gi, "#")
			.replace(/\s+/g, " ")
			.trim() || "(no message)"
	);
}

/** A link that opens a project file at a line in VS Code, or "" for a path outside the project. */
export function editorHref(root: string | undefined, file: string, line?: number): string {
	if (!root || !/\.luau?$/.test(file) || /^[a-z]+:/i.test(file) || file.includes("..")) return "";
	return "vscode://file/" + encodeURI((root + "/" + file).replace(/\\/g, "/")) + ":" + (line || 1);
}

/**
 * The command that runs one test again, or "" when it cannot be quoted safely. Single quotes are
 * literal in POSIX shells and PowerShell alike; a quote (PowerShell also ends a string at the curly
 * ones), a control character or a line break has no escape both share, and the names come from the
 * report's data, so those get no command rather than a risky one.
 */
export function rerun(kind: string, file: string, name: string): string {
	if (/['\u2018-\u201b\x00-\x1f\x7f-\x9f\u2028\u2029]/.test(file + name)) return "";
	const command = kind === "unit" ? "test --unit" : kind === "integration" ? "test --integration" : "run";
	return "playthrough " + command + " '" + file + "' --test '" + name + "'";
}
