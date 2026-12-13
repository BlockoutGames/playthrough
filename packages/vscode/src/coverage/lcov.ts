// Parses lcov.info. Parsing into the same map again adds the hits up, so the coverage of a unit
// run and an end-to-end run merge.

export interface FileCoverage {
	lines: Map<number, number>;
	functions: Map<string, { line: number; hits: number }>;
	branches: Map<string, { line: number; label: string; taken: number }>;
}

export function parseLcov(text: string, into = new Map<string, FileCoverage>()): Map<string, FileCoverage> {
	let file: FileCoverage | undefined;
	for (const raw of text.split(/\r?\n/)) {
		const line = raw.trim();
		const colon = line.indexOf(":");
		const tag = colon < 0 ? line : line.slice(0, colon);
		const value = line.slice(colon + 1);
		if (tag === "SF") {
			file = into.get(value);
			if (!file) {
				file = { lines: new Map(), functions: new Map(), branches: new Map() };
				into.set(value, file);
			}
		} else if (tag === "end_of_record") {
			file = undefined;
		} else if (!file) {
			continue;
		} else if (tag === "DA") {
			const [lineNumber, hits] = value.split(",").map(Number);
			file.lines.set(lineNumber, (file.lines.get(lineNumber) ?? 0) + hits);
		} else if (tag === "FN") {
			// The name may hold commas; only the first one separates.
			const comma = value.indexOf(",");
			const name = value.slice(comma + 1);
			if (!file.functions.has(name)) file.functions.set(name, { line: Number(value.slice(0, comma)), hits: 0 });
		} else if (tag === "FNDA") {
			const comma = value.indexOf(",");
			const entry = file.functions.get(value.slice(comma + 1));
			if (entry) entry.hits += Number(value.slice(0, comma));
		} else if (tag === "BRDA") {
			const [lineText, block, arm, taken] = value.split(",");
			const key = `${lineText},${block},${arm}`;
			const entry = file.branches.get(key) ?? { line: Number(lineText), label: `branch ${block}.${arm}`, taken: 0 };
			// "-" means the branch's line never ran.
			entry.taken += taken === "-" ? 0 : Number(taken);
			file.branches.set(key, entry);
		}
	}
	return into;
}
