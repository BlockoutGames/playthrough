import { CornerDownLeft, FileCode, FlaskConical, LayoutDashboard, Search } from "lucide-preact";
import { useMemo, useState } from "preact/hooks";
import { PAGES, link } from "../lib/route.ts";
import { search } from "../lib/search.ts";
import { covCtx } from "../model/coverage.ts";
import type { Ctx } from "../model/run.ts";
import { StatusIcon, cx } from "../ui/kit.tsx";
import { testHref } from "../ui/tests.tsx";
import { Dialog } from "./Help.tsx";

interface Item {
	kind: "Page" | "Test" | "Spec file" | "Covered file";
	label: string;
	sub: string;
	href: string;
	hay: string;
	icon: preact.ComponentChildren;
}

function items(c: Ctx): Item[] {
	const out: Item[] = PAGES.map(([view, name]) => ({ kind: "Page", label: name, sub: "", href: link({ view, test: "", file: "" }), hay: name.toLowerCase(), icon: <LayoutDashboard size={14} /> }));
	if (c.run.coverage?.html) out.splice(3, 0, { kind: "Page", label: "Coverage files", sub: "", href: link({ view: "coverage", cv: "files", file: "" }), hay: "coverage files", icon: <LayoutDashboard size={14} /> });
	for (const f of c.run.results) out.push({ kind: "Spec file", label: f.file, sub: f.tests.length + " tests", href: link({ view: "tests", test: "", in: f.file, s: "all", q: "" }), hay: f.file.toLowerCase(), icon: <FlaskConical size={14} /> });
	for (const t of c.tests) out.push({ kind: "Test", label: t.x.name, sub: t.f.file, href: testHref(t), hay: (t.x.name + " " + t.f.file).toLowerCase(), icon: <StatusIcon status={t.status} size={14} /> });
	if (c.run.coverage?.html) for (const f of covCtx(c).files) out.push({ kind: "Covered file", label: f.file, sub: "", href: link({ view: "coverage", cv: "files", file: f.file, cl: "" }), hay: f.file.toLowerCase(), icon: <FileCode size={14} /> });
	return out;
}


/** Jump to any page, test, spec file or covered file. */
export function Palette({ c, onClose }: { c: Ctx; onClose: () => void }) {
	const all = useMemo(() => items(c), [c]);
	const [q, setQ] = useState("");
	const [at, setAt] = useState(0);
	const found = search(all, q);
	const open = (it?: Item) => {
		if (!it) return;
		onClose();
		location.hash = it.href;
	};
	return (
		<Dialog label="Search the report" onClose={onClose} top>
			<div class="flex items-center gap-2 border-b border-line px-4">
				<Search size={16} class="text-faint" aria-hidden="true" />
				<input
					value={q}
					placeholder="Search tests, spec files, covered files and pages"
					aria-label="Search the report"
					aria-controls="palette-results"
					aria-activedescendant={found[at] ? "palette-" + at : undefined}
					role="combobox"
					aria-expanded="true"
					onInput={(e) => (setQ((e.target as HTMLInputElement).value), setAt(0))}
					onKeyDown={(e) => {
						if (e.key === "ArrowDown" || e.key === "ArrowUp") {
							e.preventDefault();
							setAt((a) => Math.max(0, Math.min(found.length - 1, a + (e.key === "ArrowDown" ? 1 : -1))));
						} else if (e.key === "Enter") open(found[at]);
					}}
					class="h-12 flex-1 bg-transparent text-[14px] outline-none placeholder:text-faint"
				/>
			</div>
			<ul id="palette-results" role="listbox" aria-label="Results" class="max-h-[50vh] overflow-y-auto p-1.5">
				{found.length === 0 && <li class="px-3 py-6 text-center text-muted">Nothing matches “{q}”.</li>}
				{found.map((it, i) => (
					<li
						key={it.kind + it.href}
						id={"palette-" + i}
						role="option"
						aria-selected={i === at}
						onMouseMove={() => setAt(i)}
						onClick={() => open(it)}
						class={cx("flex cursor-pointer items-center gap-3 rounded-md px-3 py-2", i === at && "bg-hover")}
					>
						<span class="flex w-4 shrink-0 justify-center text-faint">{it.icon}</span>
						<span class="min-w-0 flex-1">
							<span class="block truncate">{it.label}</span>
							{it.sub && <span class="block truncate text-xs text-muted">{it.sub}</span>}
						</span>
						<span class="shrink-0 text-2xs text-faint">{it.kind}</span>
						{i === at && <CornerDownLeft size={13} class="shrink-0 text-faint" aria-hidden="true" />}
					</li>
				))}
			</ul>
		</Dialog>
	);
}
