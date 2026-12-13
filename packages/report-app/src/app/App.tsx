import type { ComponentChildren } from "preact";
import { ChartPie, CircleX, Download, FlaskConical, History as HistoryIcon, Keyboard, LayoutDashboard, Menu, Monitor, Moon, RotateCw, Search, Server, Sun, Timer, X } from "lucide-preact";
import { useEffect, useState } from "preact/hooks";
import type { Model } from "../data/types.ts";
import { dur, pct, plural, short } from "../lib/format.ts";
import { PAGES, go, link, read, type Route, type View } from "../lib/route.ts";
import { setThemePref, themePref, type ThemePref } from "../lib/theme.ts";
import { ctx, kindLabel, type Ctx } from "../model/run.ts";
import { CoveragePage } from "../pages/coverage/Coverage.tsx";
import { Dashboard } from "../pages/Dashboard.tsx";
import { Environment } from "../pages/Environment.tsx";
import { Failures } from "../pages/Failures.tsx";
import { Flaky } from "../pages/Flaky.tsx";
import { History } from "../pages/History.tsx";
import { Performance } from "../pages/Performance.tsx";
import { TestsPage } from "../pages/Tests.tsx";
import { Tooltip } from "../ui/charts.tsx";
import { IconButton, Kbd, StatusIcon, cx } from "../ui/kit.tsx";
import { Page, say, useMedia } from "./frame.tsx";
import { Help } from "./Help.tsx";
import { Palette } from "./Palette.tsx";

const ICONS: Record<View, typeof Search> = {
	dashboard: LayoutDashboard,
	tests: FlaskConical,
	coverage: ChartPie,
	failures: CircleX,
	flaky: RotateCw,
	performance: Timer,
	history: HistoryIcon,
	environment: Server,
};
const GROUPS: [string, View[]][] = [
	["", ["dashboard"]],
	["Results", ["tests", "coverage", "failures", "flaky"]],
	["Insights", ["performance", "history"]],
	["Run", ["environment"]],
];
const TITLE = Object.fromEntries(PAGES) as Record<View, string>;

function NavItem({ href, current, icon: Icon, children, count, tone, nested }: { href: string; current: boolean; icon?: typeof Search; children: ComponentChildren; count?: ComponentChildren; tone?: string; nested?: boolean }) {
	return (
		<a
			href={href}
			aria-current={current ? "page" : undefined}
			class={cx(
				"flex h-8 items-center gap-2.5 rounded-md px-2.5 text-[13px] hover:no-underline",
				nested && "ml-[22px] h-7 pl-2.5 text-xs",
				current ? "bg-hover font-medium text-fg" : "text-muted hover:bg-hover hover:text-fg",
			)}
		>
			{Icon && <Icon size={15} strokeWidth={1.75} aria-hidden="true" class={current ? "text-fg" : "text-faint"} />}
			<span class="flex-1 truncate">{children}</span>
			{count != null && <span class={cx("num text-xs", tone || "text-faint")}>{count}</span>}
		</a>
	);
}

function Sidebar({ model, kinds, c, r, onSearch }: { model: Model; kinds: string[]; c: Ctx; r: Route; onSearch: () => void }) {
	const t = c.totals, cov = c.run.coverage, bad = t.failed + t.broken;
	const counts: Partial<Record<View, [ComponentChildren, string?]>> = {
		tests: [t.all],
		failures: bad ? [bad, "text-fail-text"] : undefined,
		flaky: t.flaky ? [t.flaky, "text-flaky-text"] : undefined,
		coverage: cov ? [pct(cov.percent)] : undefined,
	};
	const logo = (document.querySelector('link[rel="icon"]') as HTMLLinkElement | null)?.href;
	return (
		<div class="flex h-full flex-col">
			<div class="px-3 pt-4">
				<div class="flex items-center gap-2 px-1.5">
					{logo && <img src={logo} alt="" class="size-5 rounded" />}
					<span class="truncate text-[14px] font-semibold" title={model.project}>
						{model.project || "Playthrough"}
					</span>
				</div>
				{kinds.length > 1 && (
					<nav aria-label="Kind of tests" class="mt-3 flex rounded-md bg-subtle p-0.5">
						{kinds.map((k) => (
							<a
								key={k}
								href={link({ kind: k, test: "", file: "", in: "", cin: "", cmp: "", ccmp: "" })}
								aria-current={k === r.kind ? "page" : undefined}
								class={cx("flex-auto truncate rounded px-1.5 py-1 text-center text-xs hover:no-underline", k === r.kind ? "bg-surface font-medium text-fg shadow-sm" : "text-muted hover:text-fg")}
							>
								{kindLabel(k)}
							</a>
						))}
					</nav>
				)}
				<div class="mt-3 px-1.5 text-xs">
					<div class="flex items-center gap-1.5 font-medium">
						{bad ? <StatusIcon status="failed" size={13} /> : <StatusIcon status={t.all ? "passed" : "skipped"} size={13} />}
						<span class={bad ? "text-fail-text" : t.all ? "text-pass-text" : "text-muted"}>{bad ? bad + " failed" : t.all ? "All passed" : "No tests ran"}</span>
						{kinds.length < 2 && <span class="font-normal text-muted">· {kindLabel(r.kind)}</span>}
					</div>
					<div class="mt-0.5 text-muted">
						{short(c.run.startedAt)} · {dur(c.run.seconds)}
						{c.run.shards > 1 ? " · " + c.run.shards + " shards" : ""}
					</div>
				</div>
				<button type="button" onClick={onSearch} class="mt-3 flex h-8 w-full items-center gap-2 rounded-md border border-line bg-surface px-2.5 text-xs text-faint hover:bg-hover">
					<Search size={14} aria-hidden="true" />
					<span class="flex-1 text-left">Search</span>
					<Kbd>Ctrl K</Kbd>
				</button>
			</div>
			<nav aria-label="Pages" class="mt-3 flex-1 overflow-y-auto px-3 pb-3">
				{GROUPS.map(([group, views]) => (
					<div key={group} class="mt-3 first:mt-0">
						{group && <div class="px-2.5 pb-1 text-2xs font-medium tracking-wide text-faint uppercase">{group}</div>}
						{views.map((v) => {
							const n = counts[v];
							return (
								<div key={v}>
									<NavItem href={link({ view: v, test: "", file: "" })} current={r.view === v && !(v === "coverage" && cov?.html)} icon={ICONS[v]} count={n?.[0]} tone={n?.[1]}>
										{TITLE[v]}
									</NavItem>
									{v === "coverage" && cov?.html && (
										<>
											<NavItem nested href={link({ view: "coverage", cv: "overview", file: "" })} current={r.view === "coverage" && r.cv !== "files"}>
												Overview
											</NavItem>
											<NavItem nested href={link({ view: "coverage", cv: "files" })} current={r.view === "coverage" && r.cv === "files"} count={cov.files.length}>
												Files
											</NavItem>
										</>
									)}
								</div>
							);
						})}
					</div>
				))}
			</nav>
		</div>
	);
}

function download(model: Model, kind: string) {
	const run = model.runs[kind];
	const blob = new Blob([JSON.stringify({ project: model.project, run, history: model.history[kind] }, null, 2)], { type: "application/json" });
	const a = document.createElement("a");
	a.href = URL.createObjectURL(blob);
	a.download = "playthrough-" + kind + "-" + new Date(run.startedAt * 1000).toISOString().slice(0, 19).replace(/[:T]/g, "-") + ".json";
	document.body.appendChild(a);
	a.click();
	a.remove();
	setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

const THEMES: ThemePref[] = ["system", "light", "dark"];
const THEME_ICON = { system: Monitor, light: Sun, dark: Moon };

function Tools({ model, kind, onHelp }: { model: Model; kind: string; onHelp: () => void }) {
	const [theme, setTheme] = useState(themePref);
	const ThemeIcon = THEME_ICON[theme];
	return (
		<div class="no-print flex items-center gap-0.5">
			<IconButton label="Download this run as JSON" data-download onClick={() => download(model, kind)}>
				<Download size={15} />
			</IconButton>
			<IconButton
				label={"Colour theme: " + theme + ". Change it"}
				data-theme-toggle
				onClick={() => {
					const next = THEMES[(THEMES.indexOf(theme) + 1) % THEMES.length];
					setThemePref(next);
					setTheme(next);
					say("Theme: " + next);
				}}
			>
				<ThemeIcon size={15} />
			</IconButton>
			<IconButton label="Keyboard shortcuts (?)" data-help onClick={onHelp}>
				<Keyboard size={15} />
			</IconButton>
		</div>
	);
}

function body(c: Ctx, r: Route, tools: ComponentChildren) {
	const page = (title: string, children: ComponentChildren, meta?: ComponentChildren) => (
		<Page title={title} meta={meta} tools={tools}>
			{children}
		</Page>
	);
	switch (r.view as View) {
		case "tests":
			return <TestsPage c={c} r={r} tools={tools} />;
		case "coverage":
			return <CoveragePage c={c} r={r} tools={tools} />;
		case "failures":
			return page("Failures", <Failures c={c} />);
		case "flaky":
			return page("Flaky", <Flaky c={c} />);
		case "performance":
			return page("Performance", <Performance c={c} />);
		case "history":
			return page("History", <History c={c} r={r} />, <span>{plural(c.runs.length || 1, "run")} kept</span>);
		case "environment":
			return page("Environment", <Environment c={c} />);
		default:
			return page("Dashboard", <Dashboard c={c} />, <span>{kindLabel(c.kind)} tests</span>);
	}
}

function title(c: Ctx, r: Route): string {
	let name: string = TITLE[r.view as View];
	if (r.view === "tests" && r.test && c.byKey[r.test]) name = c.byKey[r.test].x.name;
	if (r.view === "coverage" && r.cv === "files" && r.file) name = r.file.split("/").pop() + " · Coverage";
	return name + " · " + (c.model.project ? c.model.project + " · " : "") + "Playthrough report";
}

/** Moves focus along the rows of the list on screen: the tests or the covered files. */
function moveFocus(step: number) {
	const rows = [...document.querySelectorAll<HTMLElement>("[data-row]")];
	if (!rows.length) return;
	const at = rows.indexOf(document.activeElement as HTMLElement);
	const next = rows[Math.max(0, Math.min(rows.length - 1, at < 0 ? (step > 0 ? 0 : rows.length - 1) : at + step))];
	next.focus();
	next.scrollIntoView({ block: "nearest" });
}

export function App({ model, kinds, r }: { model: Model; kinds: string[]; r: Route }) {
	const [help, setHelp] = useState(false);
	const [palette, setPalette] = useState(false);
	const [menu, setMenu] = useState(false);
	const desktop = useMedia("(min-width: 1024px)");
	const c = kinds.length ? ctx(model, r.kind) : null;
	useEffect(() => {
		if (c) document.title = title(c, r);
		setMenu(false);
	}, [c, r]);
	useEffect(() => {
		const onKey = (e: KeyboardEvent) => {
			if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
				e.preventDefault();
				setPalette((p) => !p);
				return;
			}
			if (help || palette) return; // the dialogs handle their own keys
			const target = e.target as HTMLElement;
			const typing = target.closest?.("input, select, textarea");
			if (e.key === "Escape") {
				if (typing) return (target as HTMLInputElement).blur();
				const s = read();
				if (s.view === "tests" && s.test) go({ test: "" });
				else if (s.view === "coverage" && s.file) go({ file: "" });
				return;
			}
			if (e.ctrlKey || e.metaKey || e.altKey || typing || !kinds.length) return;
			const s = read();
			if (e.key === "/") {
				const input = document.querySelector<HTMLInputElement>("[data-search]");
				if (input) {
					input.focus();
					input.select();
					e.preventDefault();
				}
			} else if (e.key === "?") {
				setHelp(true);
				e.preventDefault();
			} else if (e.key === "j" || e.key === "k") {
				const open = (s.view === "tests" && s.test) || (s.view === "coverage" && s.cv === "files" && s.file);
				if (open) {
					const to = document.querySelector<HTMLAnchorElement>(e.key === "j" ? "[data-next]" : "[data-prev]");
					if (to) location.hash = to.getAttribute("href")!;
				} else moveFocus(e.key === "j" ? 1 : -1);
			} else if (e.key === "n" || e.key === "p") {
				const b = document.querySelector<HTMLButtonElement>(`[data-jump="${e.key === "n" ? 1 : -1}"]`);
				if (b) {
					b.click();
					e.preventDefault();
				}
			} else if (e.key === "f") go({ view: "tests", test: "", s: s.s === "failed" ? "all" : "failed" });
			else if (/^[1-8]$/.test(e.key)) go({ view: PAGES[+e.key - 1][0], test: "", file: "" });
		};
		document.addEventListener("keydown", onKey);
		return () => document.removeEventListener("keydown", onKey);
	}, [help, palette, kinds]);

	if (!c)
		return (
			<main id="main" class="mx-auto max-w-xl p-10 text-muted">
				This report has no runs yet. Run <code>playthrough test</code> for every level, or <code>playthrough run</code> for the end-to-end specs, then open the report again with <code>playthrough show-report</code>.
			</main>
		);
	const tools = <Tools model={model} kind={r.kind} onHelp={() => setHelp(true)} />;
	const sidebar = <Sidebar model={model} kinds={kinds} c={c} r={r} onSearch={() => setPalette(true)} />;
	return (
		<div class="flex h-full print-flow">
			<a href="#main" onClick={(e) => (e.preventDefault(), document.getElementById("main")?.focus())} class="sr-only z-50 rounded bg-surface px-3 py-2 focus:not-sr-only focus:fixed focus:top-2 focus:left-2">
				Skip to the content
			</a>
			{desktop ? (
				<aside class="no-print w-60 shrink-0 border-r border-line">{sidebar}</aside>
			) : (
				menu && (
					<div class="no-print fixed inset-0 z-40 flex" role="dialog" aria-modal="true" aria-label="Pages">
						<div class="w-72 max-w-[85%] border-r border-line bg-bg shadow-xl">{sidebar}</div>
						<button type="button" aria-label="Close the menu" class="flex-1 bg-black/30" onClick={() => setMenu(false)} />
					</div>
				)
			)}
			<div class="flex min-w-0 flex-1 flex-col print-flow">
				{!desktop && (
					<div class="no-print flex h-12 shrink-0 items-center gap-2 border-b border-line px-2">
						<IconButton label="Menu" onClick={() => setMenu(!menu)} aria-expanded={menu}>
							{menu ? <X size={18} /> : <Menu size={18} />}
						</IconButton>
						<span class="min-w-0 flex-1 truncate font-semibold">{model.project}</span>
						<IconButton label="Search (Ctrl K)" onClick={() => setPalette(true)}>
							<Search size={16} />
						</IconButton>
					</div>
				)}
				{body(c, r, tools)}
			</div>
			{help && <Help onClose={() => setHelp(false)} />}
			{palette && <Palette c={c} onClose={() => setPalette(false)} />}
			<Tooltip />
		</div>
	);
}
