import { History } from "lucide-preact";
import type { CoverageView } from "../../data/types.ts";
import { when } from "../../lib/format.ts";
import { link } from "../../lib/route.ts";

export const covFileHref = (file: string, line?: number) => link({ view: "coverage", cv: "files", file, cl: line ? String(line) : "" });

/** The label on coverage carried from an earlier run of the kind, which this run did not measure. */
export function Carried({ cov }: { cov: CoverageView }) {
	if (!cov.from) return null;
	return (
		<p class="flex items-start gap-2 rounded-md bg-flaky-wash px-3 py-2 text-xs leading-5 text-fg [&_code]:rounded [&_code]:bg-surface/60 [&_code]:px-1">
			<History size={14} class="mt-0.5 shrink-0 text-flaky-text" aria-hidden="true" />
			<span>
				From the run on {when(cov.from)}; this run didn't measure coverage. Run with <code>--coverage</code>, or set <code>[coverage] enabled = true</code>, to refresh it.
			</span>
		</p>
	);
}

/** What the coverage colours mean, from [coverage] watermarks. */
export function CovKey({ cov }: { cov: CoverageView }) {
	const lo = cov.watermarks[0] ?? 50, hi = cov.watermarks[1] ?? 80;
	const item = (color: string, text: string) => (
		<span class="inline-flex items-center gap-1.5">
			<span class={"size-2 rounded-full " + color} aria-hidden="true" />
			{text}
		</span>
	);
	return (
		<span class="inline-flex items-center gap-3 text-xs text-muted">
			{item("bg-fail", "below " + lo + "%")}
			{item("bg-flaky", lo + "–" + hi + "%")}
			{item("bg-pass", hi + "%+")}
		</span>
	);
}
