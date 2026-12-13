import type { ComponentChildren } from "preact";
import { dur, when } from "../lib/format.ts";
import { kindLabel, type Ctx } from "../model/run.ts";
import { Calm, Card, Dl } from "../ui/kit.tsx";

type Rows = [string, ComponentChildren][];

export function envRows(c: Ctx): { run: Rows; system: Rows } {
	const run = c.run, env = run.environment || {}, out = { run: [] as Rows, system: [] as Rows };
	const add = (part: "run" | "system", label: string, value: ComponentChildren) => {
		if (value !== undefined && value !== null && value !== "") out[part].push([label, value]);
	};
	add("run", "Started", when(run.startedAt));
	add("run", "Took", dur(run.seconds));
	add("run", "Spec files", run.results.length);
	add("run", "Tests", c.totals.all);
	add("run", "Workers", env.workers);
	add("run", "Retries", env.retries);
	add("run", "Place build", env.placeBuild != null ? dur(env.placeBuild) : "");
	add("run", "Kind", kindLabel(c.kind));
	if (run.shards > 1) add("run", "Shards merged", run.shards);
	add("run", "Shard", env.shard);
	add("run", "Limited to", env.filter ? <code>{env.filter}</code> : "");
	add("run", "Coverage minimum", run.coverage?.threshold ? run.coverage.threshold + "% of lines" : "");
	add("system", "Branch", env.branch ? <code>{env.branch}</code> : "");
	add("system", "Commit", env.commit ? <code>{env.commit}</code> : "");
	add(
		"system",
		"CI",
		env.ci ? (
			<>
				{env.ci}
				{/^https?:\/\//.test(env.job || "") && (
					<>
						{" · "}
						<a href={env.job}>the job</a>
					</>
				)}
			</>
		) : (
			""
		),
	);
	add("system", "Playthrough", env.playthrough);
	add("system", "Lune", env.lune);
	add("system", "System", env.os ? env.os + (env.arch ? " " + env.arch : "") : "");
	add("system", "Report written", c.model.generatedAt ? when(c.model.generatedAt) : "");
	return out;
}

export function Environment({ c }: { c: Ctx }) {
	const r = envRows(c);
	return (
		<div class="grid gap-4 lg:grid-cols-2">
			<Card title="This run">
				<Dl rows={r.run} />
			</Card>
			<Card title="Source, versions and system">{r.system.length ? <Dl rows={r.system} /> : <Calm>Nothing was recorded.</Calm>}</Card>
		</div>
	);
}
