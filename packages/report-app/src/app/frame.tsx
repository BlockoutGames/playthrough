import type { ComponentChildren } from "preact";
import { ChevronLeft, ChevronRight, X } from "lucide-preact";
import { useEffect, useRef, useState } from "preact/hooks";
import { Kbd, LinkButton, cx } from "../ui/kit.tsx";

/** Announces text to screen readers through the page's live region. */
export function say(text: string) {
	const live = document.getElementById("live");
	if (!live) return;
	live.textContent = "";
	setTimeout(() => (live.textContent = text), 30);
}

export function useMedia(query: string): boolean {
	const [on, setOn] = useState(() => matchMedia(query).matches);
	useEffect(() => {
		const m = matchMedia(query), update = () => setOn(m.matches);
		m.addEventListener("change", update);
		return () => m.removeEventListener("change", update);
	}, [query]);
	return on;
}
/** From this width an open test or file shows in a panel beside its list. */
export const WIDE = "(min-width: 1200px)";

/** A page: its title and tools on top, its body scrolling below them to its very end. */
export function Page({ title, meta, tools, children, flush }: { title: ComponentChildren; meta?: ComponentChildren; tools?: ComponentChildren; children: ComponentChildren; flush?: boolean }) {
	return (
		<div class="flex min-h-0 flex-1 flex-col print-flow">
			<header class="flex shrink-0 flex-wrap items-center gap-x-4 gap-y-2 border-b border-line px-4 py-3 lg:px-6">
				<h1 class="text-[15px] font-semibold">{title}</h1>
				{meta && <div class="flex min-w-0 flex-wrap items-center gap-x-3 text-xs text-muted">{meta}</div>}
				<div class="flex-1" />
				{tools}
			</header>
			{flush ? (
				children
			) : (
				<main id="main" tabIndex={-1} data-scroll="page" class="min-h-0 flex-1 overflow-y-auto px-4 py-5 outline-none lg:px-6 print-flow">
					{children}
				</main>
			)}
		</div>
	);
}

/** A list with, once something is picked, its detail: beside it on a wide screen, in its place otherwise. */
export function Split({ list, detail, label }: { list: ComponentChildren; detail: ComponentChildren | null; label: string }) {
	const wide = useMedia(WIDE);
	const pane = useRef<HTMLElement>(null);
	useEffect(() => {
		pane.current?.scrollTo(0, 0);
	}, [detail && (detail as any).key]);
	if (!wide && detail)
		return (
			<main id="main" tabIndex={-1} ref={pane} data-scroll="detail" class="min-h-0 flex-1 overflow-y-auto bg-surface outline-none print-flow">
				{detail}
			</main>
		);
	return (
		<div id="main" class="flex min-h-0 flex-1 print-flow">
			<div class="flex min-w-0 flex-1 flex-col print-flow">{list}</div>
			{detail && (
				<aside
					ref={pane}
					aria-label={label}
					tabIndex={-1}
					data-scroll="detail"
					class="w-[min(52%,920px)] min-w-[520px] shrink-0 overflow-y-auto border-l border-line bg-surface outline-none print-flow"
				>
					{detail}
				</aside>
			)}
		</div>
	);
}

/** The head of an open test or file: close, the pager to its neighbours, its path and its name. */
export function DetailHead({ close, crumbs, title, pager, label = "test" }: { close: string; crumbs?: ComponentChildren; title: ComponentChildren; pager?: { at: number; total: number; prev: string; next: string }; label?: string }) {
	const wide = useMedia(WIDE);
	return (
		<div>
			<div class="flex items-center gap-2">
				<a href={close} aria-label={"Close the " + label} title="Close (Esc)" class="inline-flex h-7 items-center gap-1 rounded-md px-1.5 text-xs text-muted hover:bg-hover hover:text-fg hover:no-underline">
					{wide ? <X size={15} aria-hidden="true" /> : <ChevronLeft size={15} aria-hidden="true" />}
					{wide ? <Kbd>Esc</Kbd> : <span>All</span>}
				</a>
				<div class="flex-1" />
				{pager && pager.at >= 0 && (
					<nav aria-label={"Other " + label + "s"} class="flex items-center gap-1">
						<span class="num mr-1 text-xs text-muted">
							{pager.at + 1} of {pager.total}
						</span>
						<PagerLink href={pager.prev} rel="prev" label={"Previous " + label}>
							<ChevronLeft size={14} aria-hidden="true" />
							<Kbd>k</Kbd>
						</PagerLink>
						<PagerLink href={pager.next} rel="next" label={"Next " + label}>
							<Kbd>j</Kbd>
							<ChevronRight size={14} aria-hidden="true" />
						</PagerLink>
					</nav>
				)}
			</div>
			{crumbs && <div class="mt-3 truncate text-xs text-muted">{crumbs}</div>}
			<h2 class={cx("text-lg leading-6 font-semibold tracking-tight break-words", crumbs ? "mt-0.5" : "mt-3")}>{title}</h2>
		</div>
	);
}

function PagerLink({ href, rel, label, children }: { href: string; rel: "prev" | "next"; label: string; children: ComponentChildren }) {
	if (!href)
		return (
			<span aria-hidden="true" class="inline-flex h-7 items-center gap-1 rounded-md border border-line px-2 opacity-40">
				{children}
			</span>
		);
	return (
		<LinkButton href={href} aria-label={label} title={label} {...{ [rel === "prev" ? "data-prev" : "data-next"]: "" }} class="px-2">
			{children}
		</LinkButton>
	);
}
