// What the editor's test generation needs from `playthrough inspect --json` and
// `playthrough generate --json`, and the reading of spec files around it. No vscode import, so
// the tests run in plain Node.

import * as path from "path";
import { start } from "../cli/process";

export interface TestRef {
	file: string;
	line: number;
	name: string;
}

export interface Member {
	name: string;
	kind: "function" | "method" | "constructor";
	line: number;
	params: { name: string; type?: string; optional: boolean }[];
	returns?: string;
	tests: TestRef[];
}

/** `playthrough inspect <module> --json`. */
export interface Report {
	version: number;
	module: string;
	name: string;
	members: Member[];
	specs: string[];
}

export interface GeneratedTest {
	name: string;
	member: string;
	kind: "main" | "edge";
	code: string;
	snippet: string;
}

/** `playthrough generate <module> --json`. */
export interface Generated {
	version: number;
	module: string;
	file: string;
	alias: string;
	exists: boolean;
	specs: string[];
	written: boolean;
	tests: GeneratedTest[];
	text?: string;
	problem?: string;
}

const SPEC = /\.(spec|test|unit|integration|e2e)\.luau?$/;

/** Whether a file is a spec by its name (a .spec/.test file, or one with a level's suffix). */
export const isSpec = (file: string) => SPEC.test(file);

/** Paths from the project root use forward slashes, as the CLI prints them. */
export const toProjectPath = (root: string, file: string) => path.relative(root, file).split(path.sep).join("/");

/** The modules a spec requires by path, with the local each is assigned to; the runtime is left out. */
export function requiredModules(text: string): { alias: string; target: string }[] {
	const out: { alias: string; target: string }[] = [];
	for (const match of text.matchAll(/local\s+([A-Za-z_]\w*)\s*=\s*require\s*\(?\s*["']([^"']+)["']/g)) {
		const [, alias, target] = match;
		if (alias === "Playthrough" || target.startsWith("@") || /(^|\/)DevPackages\//.test(target)) continue;
		out.push({ alias, target });
	}
	return out;
}

/** The module file a require path names from a spec, as Luau resolves it: X.luau, X.lua, X/init.luau. */
export function resolveRequire(specFile: string, target: string, isFile: (file: string) => boolean): string | undefined {
	const base = path.join(path.dirname(specFile), target);
	return [".luau", ".lua", "/init.luau", "/init.lua"].map((ending) => base + ending).find(isFile);
}

/** A generated test's snippet with the module named as this spec names it. */
export function renameAlias(snippet: string, from: string, to: string): string {
	if (from === to) return snippet;
	return snippet.replace(new RegExp(`\\b${from}([.:])`, "g"), `${to}$1`);
}

export const testsLabel = (count: number) => (count === 1 ? "1 test" : `${count} tests`);

/** Results kept per file and version, so an unchanged file never runs the CLI again. */
export class VersionCache<T> {
	private entries = new Map<string, { version: number; value: Promise<T> }>();

	get(key: string, version: number, compute: () => Promise<T>): Promise<T> {
		const found = this.entries.get(key);
		if (found && found.version === version) return found.value;
		const value = compute();
		this.entries.set(key, { version, value });
		// A failure is not kept: the next request tries again.
		value.catch(() => this.entries.get(key)?.value === value && this.entries.delete(key));
		return value;
	}

	clear() {
		this.entries.clear();
	}
}

/** Runs a playthrough command that prints JSON, and parses it; its stderr when it prints none. */
export async function runJson<T>(argv: string[], args: string[], options: { cwd: string; env: NodeJS.ProcessEnv }): Promise<T> {
	const { code, stdout, stderr } = await start([...argv, ...args], options).done;
	const text = stdout.trim();
	if (text.startsWith("{")) return JSON.parse(text) as T;
	throw new Error(stderr.trim() || `playthrough ${args[0]} exited with code ${code}`);
}
