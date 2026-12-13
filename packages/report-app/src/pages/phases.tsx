import type { FileResult } from "../data/types.ts";
import { dur, plural } from "../lib/format.ts";
import { link } from "../lib/route.ts";
import { kindLabel, type Ctx } from "../model/run.ts";
import { Legend } from "../ui/charts.tsx";
import { Calm, Card } from "../ui/kit.tsx";

// The phases of a Studio run in order; the tests are the work, the rest is what it costs to get there.
export const PHASES = [
	["launch", "Launch", "var(--series-4)"],
	["wait", "Wait", "var(--faint)"],
	["start", "Start", "var(--series-3)"],
	["join", "Join", "var(--series-2)"],
	["tests", "Tests", "var(--series-1)"],
	["teardown", "Teardown", "var(--series-5)"],
] as const;

const SHOWN = 20;

/** Each phase's seconds across the runs that measured it, and their mean per run. */
export function phaseTotals(files: FileResult[]) {
	const timed = files.filter((f) => f.timings && Object.keys(f.timings).length);
	const average: Record<string, number> = {};
	for (const [key] of PHASES) {
		const sum = timed.reduce((s, f) => s + (f.timings![key] || 0), 0);
		// A phase no run spent time in (an integration session's join: it has no players) is left out.
		if (sum > 0) average[key] = sum / timed.length;
	}
	return { timed, average };
}

const total = (t: Record<string, number>) => PHASES.reduce((s, [key]) => s + (t[key] || 0), 0);
const breakdown = (t: Record<string, number>) =>
	PHASES.filter(([key]) => t[key] != null)
		.map(([key, name]) => name + " " + dur(t[key]))
		.join("\n");

function Stack({ t, max, label }: { t: Record<string, number>; max: number; label: string }) {
	const all = total(t);
	const text = label + ", " + dur(all) + "\n" + breakdown(t);
	return (
		<div class="flex h-2.5 min-w-0 flex-1 items-center" tabIndex={0} data-tip={text} aria-label={text.replace(/\n/g, ", ")}>
			<div class="flex h-full gap-px overflow-hidden rounded-sm" style={{ width: Math.max(0.5, (all / (max || 1)) * 100).toFixed(2) + "%" }}>
				{PHASES.filter(([key]) => (t[key] || 0) > 0).map(([key, , color]) => (
					<span key={key} class="h-full" style={{ flexGrow: t[key], flexBasis: 0, background: color }} />
				))}
			</div>
		</div>
	);
}

/** Where a Studio level's time goes: each phase on average, then a bar per spec file or session. */
export function Phases({ c }: { c: Ctx }) {
	const { timed, average } = phaseTotals(c.run.results);
	const build = c.run.environment?.placeBuild;
	if (!timed.length && build == null) return null;
	const rows = timed.slice().sort((a, b) => total(b.timings!) - total(a.timings!));
	const max = rows.length ? total(rows[0].timings!) : 0;
	const avg = total(average);
	const overhead = avg - (average.tests || 0);
	const integration = c.kind === "integration";
	return (
		<Card title="Where the time goes" action={build != null && <span>Place build {dur(build)}, once</span>}>
			{timed.length ? (
				<>
					<div class="mb-4 grid grid-cols-2 gap-x-6 gap-y-3 sm:grid-cols-3 xl:grid-cols-7">
						{PHASES.filter(([key]) => average[key] != null).map(([key, name, color]) => (
							<div key={key}>
								<div class="flex items-center gap-1.5 text-xs text-muted">
									<span class="size-2 rounded-sm" style={{ background: color }} aria-hidden="true" />
									{name}
								</div>
								<div class="num text-[15px] font-medium">{dur(average[key])}</div>
								<div class="num text-xs text-faint">{avg ? Math.round((average[key] / avg) * 100) : 0}%</div>
							</div>
						))}
						<div>
							<div class="text-xs text-muted">Studio time per {integration ? "session" : "file"}</div>
							<div class="num text-[15px] font-medium">{dur(avg)}</div>
							<div class="num text-xs text-faint">{dur(overhead)} before and after the tests</div>
						</div>
					</div>
					<div class="flex items-center gap-3 pb-1">
						<span class="w-[min(40%,28rem)] shrink-0 truncate text-xs text-muted">Average</span>
						<Stack t={average} max={max} label="Average" />
						<span class="num w-14 shrink-0 text-right text-xs text-muted">{dur(avg)}</span>
					</div>
					<div class="mt-3 border-t border-line pt-3">
						<Legend items={PHASES.filter(([key]) => average[key] != null).map(([key, name, color]) => ({ key, name, color }))} />
						<ul class="space-y-1.5">
							{rows.slice(0, SHOWN).map((f) => (
								<li key={f.file} class="flex items-center gap-3">
									<a href={link({ view: "tests", test: "", in: f.file })} class="w-[min(40%,28rem)] shrink-0 truncate text-[13px] text-fg hover:text-accent" title={f.file}>
										{f.file}
									</a>
									<Stack t={f.timings!} max={max} label={f.file} />
									<span class="num w-14 shrink-0 text-right text-xs">{dur(total(f.timings!))}</span>
								</li>
							))}
						</ul>
						<p class="mt-3 text-xs text-muted">
							{rows.length > SHOWN && "The " + SHOWN + " slowest of " + plural(rows.length, integration ? "session" : "spec file") + ". "}
							{integration
								? "An integration session runs a worker's files in one Studio; its phases are on its first file."
								: "Each spec file gets its own test session; a reused Studio skips most of launch and teardown. Hover or tab to a bar for its phases."}
						</p>
					</div>
				</>
			) : (
				<Calm>No phase timings in this {kindLabel(c.kind).toLowerCase()} run.</Calm>
			)}
		</Card>
	);
}
