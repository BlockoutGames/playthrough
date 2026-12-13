import type { ComponentChildren } from "preact";
import { useEffect, useRef } from "preact/hooks";
import { Kbd } from "../ui/kit.tsx";

/** A modal dialog: it takes focus, keeps Tab inside, closes on Esc or a click outside, and gives focus back. */
export function Dialog({ label, onClose, children, top }: { label: string; onClose: () => void; children: ComponentChildren; top?: boolean }) {
	const box = useRef<HTMLDivElement>(null);
	useEffect(() => {
		const back = document.activeElement as HTMLElement | null;
		const first = box.current?.querySelector<HTMLElement>("input, button, [href]");
		first?.focus();
		const onKey = (e: KeyboardEvent) => {
			if (e.key === "Escape") {
				e.preventDefault();
				onClose();
			} else if (e.key === "Tab" && box.current) {
				const items = [...box.current.querySelectorAll<HTMLElement>("input, button, [href]")];
				const at = items.indexOf(document.activeElement as HTMLElement);
				const next = items[(at + (e.shiftKey ? -1 : 1) + items.length) % items.length];
				if (next) {
					e.preventDefault();
					next.focus();
				}
			}
		};
		document.addEventListener("keydown", onKey);
		return () => {
			document.removeEventListener("keydown", onKey);
			back?.focus?.();
		};
	}, []);
	return (
		<div class={"no-print fixed inset-0 z-50 flex justify-center bg-black/40 p-4 " + (top ? "items-start pt-[12vh]" : "items-center")} onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
			<div ref={box} role="dialog" aria-modal="true" aria-label={label} class="w-full max-w-xl overflow-hidden rounded-xl border border-line bg-surface shadow-2xl">
				{children}
			</div>
		</div>
	);
}

const KEYS: [ComponentChildren, string][] = [
	[<Kbd>Ctrl K</Kbd>, "Search the tests, spec files, covered files and pages"],
	[<Kbd>/</Kbd>, "Search the tests, the logs of the open test, or filter the covered files"],
	[<><Kbd>1</Kbd> … <Kbd>8</Kbd></>, "Go to a page: Dashboard, Tests, Coverage, Failures and on down the side"],
	[<><Kbd>j</Kbd> <Kbd>k</Kbd></>, "Next and previous test or covered file, in the list or when one is open"],
	[<><Kbd>n</Kbd> <Kbd>p</Kbd></>, "Next and previous lines not run, in a covered file"],
	[<Kbd>f</Kbd>, "Show only the failures, or everything again"],
	[<Kbd>Esc</Kbd>, "Close the open test or file; leave a search box; close this"],
	[<Kbd>?</Kbd>, "Show these shortcuts"],
	[<><Kbd>←</Kbd> <Kbd>→</Kbd></>, "Along a trend chart, when it has focus"],
	[<><Kbd>↑</Kbd> <Kbd>↓</Kbd></>, "Through a trace's commands"],
];

export function Help({ onClose }: { onClose: () => void }) {
	return (
		<Dialog label="Keyboard shortcuts" onClose={onClose}>
			<div id="help" class="flex items-center justify-between border-b border-line px-5 py-3">
				<h2 class="font-semibold">Keyboard shortcuts</h2>
				<button type="button" data-close onClick={onClose} class="rounded px-2 py-1 text-xs text-muted hover:bg-hover hover:text-fg">
					Close <Kbd>Esc</Kbd>
				</button>
			</div>
			<dl class="divide-y divide-line px-5 py-2">
				{KEYS.map(([keys, what], i) => (
					<div key={i} class="grid grid-cols-[120px_1fr] items-center gap-4 py-2">
						<dt class="whitespace-nowrap">{keys}</dt>
						<dd class="text-muted">{what}</dd>
					</div>
				))}
			</dl>
		</Dialog>
	);
}
