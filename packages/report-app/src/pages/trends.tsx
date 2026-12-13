import { clock, day, dur, pct, short, when } from "../lib/format.ts";
import { failedOf, passRate, type Kept } from "../model/run.ts";
import { BarChart, Legend, LineChart } from "../ui/charts.tsx";
import { Calm, STATUS } from "../ui/kit.tsx";

export const FIRST_RUN = (
	<Calm>
		The trends start with the second run. Keep the report folder (<code>.playthrough/</code>) between runs, in CI too, and each run adds a point.
	</Calm>
);

/** Ticks name the day, or the time when every run is on one day. */
export function ticker(runs: { at: number }[]) {
	const oneDay = runs.length > 0 && day(runs[0].at) === day(runs[runs.length - 1].at);
	return (at: number, wide?: boolean) => (wide ? short(at) : oneDay ? clock(at) : day(at));
}

export function PassRateChart({ runs }: { runs: Kept[] }) {
	const points = runs.map((r) => {
		const v = passRate(r);
		return { at: r.at, v, tip: when(r.at) + "\nPass rate " + pct(v) + "\n" + ((r.passed || 0) + (r.flaky || 0)) + " passed, " + failedOf(r) + " failed" };
	});
	const lowest = Math.min(100, ...points.filter((p) => p.v != null).map((p) => p.v as number));
	const min = Math.max(0, Math.min(90, Math.floor(lowest / 10) * 10));
	return <LineChart points={points} series={[{ key: "v", name: "Pass rate", color: "var(--series-1)" }]} min={min} max={100} format={(v) => Math.round(v) + "%"} label="Pass rate per run" tick={ticker(runs)} />;
}

const KEYS = [
	{ key: "passed", color: "var(--pass)" },
	{ key: "flaky", color: "var(--flaky)" },
	{ key: "failed", color: "var(--fail)" },
	{ key: "skipped", color: "var(--skip)" },
] as const;
const countOf = (r: Kept, k: string) => (k === "failed" ? failedOf(r) : (r as any)[k] || 0);

export function StatusChart({ runs }: { runs: Kept[] }) {
	let most = Math.max(1, ...runs.map((r) => KEYS.reduce((s, k) => s + countOf(r, k.key), 0)));
	most = Math.ceil(most / 2) * 2; // even, so the middle grid line is a whole number of tests
	const tick = ticker(runs);
	return (
		<>
			<Legend
				items={KEYS.map((k) => {
					const s = STATUS[k.key];
					return { key: k.key, color: k.color, name: s.label };
				})}
			/>
			<BarChart
				items={runs}
				keys={[...KEYS]}
				value={countOf}
				max={most}
				format={(v) => String(Math.round(v))}
				tick={(r) => tick(r.at)}
				label="Tests per run by status"
				tip={(r) => when(r.at) + "\n" + KEYS.map((k) => STATUS[k.key].label + ": " + countOf(r, k.key)).join("\n") + (r.broken ? "\n(" + r.broken + " files did not run)" : "") + "\nTook " + dur(r.seconds)}
				height={176}
			/>
		</>
	);
}

export function TimeChart({ runs, height }: { runs: Kept[]; height?: number }) {
	const slowest = Math.max(0.001, ...runs.map((r) => r.seconds));
	const tick = ticker(runs);
	return (
		<BarChart
			items={runs}
			keys={[{ key: "seconds", color: "var(--series-1)" }]}
			value={(r) => r.seconds}
			max={slowest}
			format={dur}
			tick={(r) => tick(r.at)}
			label="Time per run"
			tip={(r) => when(r.at) + "\nTook " + dur(r.seconds)}
			height={height}
		/>
	);
}
