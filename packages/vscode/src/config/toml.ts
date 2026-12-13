// Reads the few playthrough.toml settings the extension needs. No vscode import.

import * as path from "path";

/**
 * A string setting of playthrough.toml in `section` ("" for the top level), or undefined.
 * shortcut: reads `[section]` headers and `key = "value"` lines only, not full TOML, and not the
 * PLAYTHROUGH_* environment overrides; enough to find the coverage folder.
 */
export function tomlString(text: string, section: string, key: string): string | undefined {
	let current = "";
	const setting = new RegExp(`^\\s*${key}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`);
	for (const line of text.split(/\r?\n/)) {
		const header = /^\s*\[([^\]]+)\]/.exec(line);
		if (header) {
			current = header[1].trim();
			continue;
		}
		if (current !== section) continue;
		const match = setting.exec(line);
		if (match) return match[1] ?? match[2];
	}
	return undefined;
}

/** The coverage folder, relative to the project; as the CLI does, coverage/ inside the report folder by default. */
export function coverageFolder(toml: string): string {
	return tomlString(toml, "coverage", "folder") || path.join(tomlString(toml, "report", "folder") || ".playthrough", "coverage");
}
