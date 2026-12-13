import type { ComponentChildren } from "preact";
import { Page, Split } from "../../app/frame.tsx";
import { pct, plural } from "../../lib/format.ts";
import type { Route } from "../../lib/route.ts";
import { covCtx } from "../../model/coverage.ts";
import { kindLabel, type Ctx } from "../../model/run.ts";
import { Empty } from "../../ui/kit.tsx";
import { CoverageFiles } from "./Files.tsx";
import { FileView } from "./FileView.tsx";
import { CoverageOverview } from "./Overview.tsx";
import { Carried } from "./shared.tsx";

export function CoveragePage({ c, r, tools }: { c: Ctx; r: Route; tools: ComponentChildren }) {
	const cov = c.run.coverage;
	if (!cov)
		return (
			<Page title="Coverage" tools={tools}>
				<Empty>
					<p class="font-medium text-fg">No coverage measured for {kindLabel(c.kind)} tests yet.</p>
					<p class="mt-1">
						Run with <code>--coverage</code>, or set <code>enabled = true</code> under <code>[coverage]</code> in playthrough.toml to measure it on every run. The last coverage stays here until a run measures it again.
					</p>
				</Empty>
			</Page>
		);
	const k = covCtx(c);
	const meta = (
		<>
			<span>{r.cv === "files" && cov.html ? plural(k.files.length, "file") : "Overview"}</span>
			<span class="num">{pct(cov.percent)} of lines</span>
		</>
	);
	if (r.cv === "files" && cov.html)
		return (
			<Page title="Coverage files" meta={meta} tools={tools} flush>
				{cov.from && (
					<div class="shrink-0 border-b border-line px-4 py-2 lg:px-6">
						<Carried cov={cov} />
					</div>
				)}
				<Split list={<CoverageFiles k={k} r={r} />} detail={r.file ? <FileView key={r.file} k={k} r={r} /> : null} label="The open file" />
			</Page>
		);
	return (
		<Page title="Coverage" meta={meta} tools={tools}>
			{cov.from && (
				<div class="mb-4">
					<Carried cov={cov} />
				</div>
			)}
			<CoverageOverview c={c} r={r} />
		</Page>
	);
}
