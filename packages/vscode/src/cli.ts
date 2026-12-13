// Builds the playthrough command lines. No vscode import, so the tests run in plain Node.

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

export type Kind = "unit" | "e2e";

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
	const args = [options.kind === "unit" ? "test" : "run", ...(options.files ?? [])];
	if (options.test) args.push("--test", options.test);
	if (options.grep) args.push("--grep", options.grep);
	if (options.lastFailed) args.push("--last-failed");
	if (options.coverage) args.push("--coverage");
	args.push("--json", options.json);
	return args;
}

/**
 * A top-level string key of playthrough.toml, or undefined.
 * shortcut: reads `key = "value"` lines only, not full TOML; enough for the flat config file.
 */
export function tomlString(text: string, key: string): string | undefined {
	const match = new RegExp(`^\\s*${key}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`, "m").exec(text);
	return match ? (match[1] ?? match[2]) : undefined;
}
