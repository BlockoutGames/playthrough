import type { Details, FileDetail, Model } from "./types.ts";

// Lune encodes an empty table as {}, so a list may arrive as an object.
export function list<T>(value: unknown): T[] {
	return Array.isArray(value) ? value : [];
}
function map<T>(value: unknown): Record<string, T> {
	return value && typeof value === "object" && !Array.isArray(value) ? (value as Record<string, T>) : {};
}

/** The decoded data with every list an array, ready for the typed views. */
export function normalize(raw: any): Model {
	const runs: Model["runs"] = {};
	for (const [kind, run] of Object.entries(map<any>(raw?.runs))) {
		const coverage = run.coverage
			? { ...run.coverage, files: list(run.coverage.files), watermarks: list(run.coverage.watermarks), html: run.coverage.html !== false }
			: undefined;
		runs[kind] = {
			...run,
			results: list<any>(run.results).map((f) => ({
				...f,
				logs: list(f.logs),
				tests: list<any>(f.tests).map((t) => ({ ...t, steps: list(t.steps), logs: list(t.logs), earlier: t.earlier && list(t.earlier), trace: t.trace && list(t.trace) })),
			})),
			snippets: map(run.snippets),
			coverage,
		};
	}
	const history: Model["history"] = {};
	for (const [kind, h] of Object.entries(map<any>(raw?.history))) {
		history[kind] = { ids: list(h.ids), files: list(h.files), runs: list<any>(h.runs).map((r) => ({ ...r, d: list(r.d) })) };
	}
	return { ...raw, project: String(raw?.project ?? ""), runs, history };
}

function block(id: string): unknown {
	const node = document.getElementById(id);
	return node ? JSON.parse(node.textContent || "null") : null;
}

export function readModel(): Model {
	return normalize(block("playthrough-data"));
}

// Each file's source and counts sit in their own block, parsed only when a file first opens.
let details: Details | null = null;
export function fileDetail(kind: string, file: string): FileDetail | undefined {
	if (details === null) {
		try {
			details = (block("playthrough-coverage") as Details) || {};
		} catch {
			details = {};
		}
	}
	const d = details[kind]?.[file];
	return d && { c: list(d.c), f: list(d.f), b: list(d.b), s: String(d.s ?? "") };
}
