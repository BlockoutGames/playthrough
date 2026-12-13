import { Fragment, type AnchorHTMLAttributes, type ButtonHTMLAttributes, type ComponentChildren } from "preact";
import { CircleCheck, CircleDashed, CircleMinus, CircleX, RotateCw, Search, X } from "lucide-preact";
import type { Shown } from "../data/types.ts";
import type { Level } from "../lib/format.ts";

export type AnyStatus = Shown | "missing";
export const STATUS: Record<AnyStatus, { label: string; text: string; bg: string; Icon: typeof CircleCheck }> = {
	passed: { label: "Passed", text: "text-pass-text", bg: "bg-pass", Icon: CircleCheck },
	failed: { label: "Failed", text: "text-fail-text", bg: "bg-fail", Icon: CircleX },
	flaky: { label: "Flaky", text: "text-flaky-text", bg: "bg-flaky", Icon: RotateCw },
	skipped: { label: "Skipped", text: "text-skip-text", bg: "bg-skip", Icon: CircleMinus },
	missing: { label: "Not in this run", text: "text-faint", bg: "bg-line", Icon: CircleDashed },
};
export const LEVEL_TEXT: Record<Level, string> = { good: "text-pass-text", fair: "text-flaky-text", poor: "text-fail-text", none: "text-faint" };
export const LEVEL_BG: Record<Level, string> = { good: "bg-pass", fair: "bg-flaky", poor: "bg-fail", none: "bg-line" };

export const cx = (...parts: (string | false | null | undefined)[]) => parts.filter(Boolean).join(" ");

/** A status as an icon with its name for screen readers and on hover: never colour alone. */
export function StatusIcon({ status, size = 15, class: extra }: { status: AnyStatus; size?: number; class?: string }) {
	const s = STATUS[status];
	return (
		<span role="img" aria-label={s.label} title={s.label} class={cx("status-mark inline-flex shrink-0", s.text, extra)}>
			<s.Icon size={size} strokeWidth={2} aria-hidden="true" />
		</span>
	);
}

/** A status as an icon and a word. */
export function StatusBadge({ status, children }: { status: AnyStatus; children?: ComponentChildren }) {
	const s = STATUS[status];
	return (
		<span class={cx("inline-flex items-center gap-1 font-medium", s.text)}>
			<s.Icon size={14} strokeWidth={2} aria-hidden="true" />
			{children ?? s.label}
		</span>
	);
}

export function Pill({ tone = "muted", children, title }: { tone?: "muted" | "fail" | "pass" | "flaky" | "accent"; children: ComponentChildren; title?: string }) {
	const tones = {
		muted: "text-muted bg-subtle",
		fail: "text-fail-text bg-fail-wash",
		pass: "text-pass-text bg-pass/10",
		flaky: "text-flaky-text bg-flaky-wash",
		accent: "text-accent bg-accent-wash",
	};
	return (
		<span title={title} class={cx("inline-flex shrink-0 items-center rounded px-1.5 text-2xs font-medium whitespace-nowrap", tones[tone])}>
			{children}
		</span>
	);
}

export function Card({ title, action, children, class: extra, id, flush }: { title?: ComponentChildren; action?: ComponentChildren; children: ComponentChildren; class?: string; id?: string; flush?: boolean }) {
	return (
		<section id={id} class={cx("min-w-0 rounded-lg border border-line bg-surface", extra)}>
			{title != null && (
				<header class="flex min-h-11 items-center justify-between gap-3 px-4 pt-3 pb-2">
					<h3 class="text-[13px] font-semibold">{title}</h3>
					{action && <div class="flex items-center gap-2 text-xs text-muted">{action}</div>}
				</header>
			)}
			<div class={flush ? "" : cx("px-4 pb-4", title == null && "pt-4")}>{children}</div>
		</section>
	);
}

/** A link at the right of a card's head. */
export function More({ href, children }: { href: string; children: ComponentChildren }) {
	return (
		<a href={href} class="text-xs font-medium text-muted hover:text-accent hover:no-underline">
			{children} <span aria-hidden="true">→</span>
		</a>
	);
}

export function Meter({ p, level, label, class: extra }: { p: number | null; level: Level; label: string; class?: string }) {
	return (
		<span role="img" aria-label={label} class={cx("relative block h-1.5 overflow-hidden rounded-full bg-subtle", extra)}>
			<span class={cx("absolute inset-y-0 left-0 rounded-full", LEVEL_BG[level])} style={{ width: (p ?? 0).toFixed(1) + "%" }} />
		</span>
	);
}

/** A change against an earlier run: an arrow and the amount, coloured by whether up is good. */
export function Delta({ now, before, upIsGood, format, title = "Since the last run" }: { now: number | null | undefined; before: number | null | undefined; upIsGood: boolean | null; format: (n: number) => string; title?: string }) {
	if (now == null || before == null) return null;
	const d = now - before;
	if (Math.abs(d) < 1e-9) return <span class="text-xs text-faint">no change</span>;
	const up = d > 0;
	const tone = upIsGood == null ? "text-muted" : up === upIsGood ? "text-pass-text" : "text-fail-text";
	return (
		<span class={cx("num inline-flex items-center gap-0.5 text-xs font-medium whitespace-nowrap", tone)} title={title}>
			<span aria-hidden="true">{up ? "↑" : "↓"}</span>
			<span class="sr-only">{up ? "up" : "down"}</span>
			{format(Math.abs(d))}
		</span>
	);
}

export function Kbd({ children }: { children: ComponentChildren }) {
	return <kbd class="inline-flex min-w-[18px] items-center justify-center rounded border border-line bg-subtle px-1 text-2xs leading-4 text-muted">{children}</kbd>;
}

const BUTTON = "inline-flex h-7 items-center gap-1.5 rounded-md border border-line bg-surface px-2.5 text-xs font-medium text-fg hover:bg-hover hover:no-underline disabled:opacity-50";
export function Button(props: ButtonHTMLAttributes<HTMLButtonElement> & { children: ComponentChildren }) {
	const { class: extra, ...rest } = props;
	return <button type="button" {...rest} class={cx(BUTTON, extra as string)} />;
}
export function LinkButton(props: AnchorHTMLAttributes<HTMLAnchorElement> & { children: ComponentChildren }) {
	const { class: extra, ...rest } = props;
	return <a {...rest} class={cx(BUTTON, extra as string)} />;
}
export function IconButton(props: ButtonHTMLAttributes<HTMLButtonElement> & { label: string; children: ComponentChildren }) {
	const { label, class: extra, ...rest } = props;
	return <button type="button" aria-label={label} title={label} {...rest} class={cx("inline-flex size-7 items-center justify-center rounded-md text-muted hover:bg-hover hover:text-fg", extra as string)} />;
}

export function Select({ label, value, options, onChange }: { label: string; value: string; options: [string, string][]; onChange: (v: string) => void }) {
	return (
		<label class="inline-flex h-7 items-center gap-1.5 rounded-md border border-line bg-surface pl-2.5 text-xs text-muted hover:bg-hover">
			{label}
			<select
				aria-label={label}
				value={value}
				onChange={(e) => onChange((e.target as HTMLSelectElement).value)}
				class="h-full cursor-pointer appearance-none rounded-r-md bg-transparent pr-2.5 font-medium text-fg outline-none"
			>
				{options.map(([v, l]) => (
					<option value={v} key={v}>
						{l}
					</option>
				))}
			</select>
		</label>
	);
}

export function SearchBox({ value, placeholder, label, onInput, name = "search", class: extra }: { value: string; placeholder: string; label: string; onInput: (v: string) => void; name?: string; class?: string }) {
	return (
		<label class={cx("relative flex h-7 min-w-0 items-center", extra)}>
			<Search size={14} class="pointer-events-none absolute left-2 text-faint" aria-hidden="true" />
			<input
				type="search"
				data-search={name}
				value={value}
				placeholder={placeholder}
				aria-label={label}
				onInput={(e) => onInput((e.target as HTMLInputElement).value)}
				class="h-full w-full rounded-md border border-line bg-surface pr-2 pl-7 text-xs placeholder:text-faint focus:border-accent focus:outline-none"
			/>
		</label>
	);
}

/** One of a row of filter chips. */
export function Chip({ href, current, children, tone }: { href: string; current: boolean; children: ComponentChildren; tone?: string }) {
	return (
		<a
			href={href}
			aria-current={current ? "true" : undefined}
			class={cx(
				"inline-flex h-7 items-center gap-1.5 rounded-md px-2.5 text-xs font-medium whitespace-nowrap hover:no-underline",
				current ? "bg-fg text-bg" : cx("text-muted hover:bg-hover hover:text-fg", tone),
			)}
		>
			{children}
		</a>
	);
}

/** A removable filter, such as the folder the list is limited to. */
export function Token({ href, children, label }: { href: string; children: ComponentChildren; label: string }) {
	return (
		<span class="inline-flex h-7 items-center gap-1 rounded-md border border-line bg-subtle pr-1 pl-2.5 text-xs">
			{children}
			<a href={href} aria-label={label} title={label} class="inline-flex size-5 items-center justify-center rounded text-muted hover:bg-hover hover:text-fg">
				<X size={12} />
			</a>
		</span>
	);
}

/** The calm line an empty list or an all-clear state shows instead of a box. */
export function Calm({ children, ok }: { children: ComponentChildren; ok?: boolean }) {
	return (
		<p class="flex items-center gap-2 py-1 text-[13px] text-muted">
			{ok && <StatusIcon status="passed" />}
			<span>{children}</span>
		</p>
	);
}

export function Empty({ children }: { children: ComponentChildren }) {
	return <div class="rounded-lg border border-dashed border-line px-5 py-8 text-center text-muted [&_code]:rounded [&_code]:bg-subtle [&_code]:px-1">{children}</div>;
}

export function Dl({ rows }: { rows: [string, ComponentChildren][] }) {
	return (
		<dl class="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-6 gap-y-2">
			{rows.map(([k, v]) => (
				<Fragment key={k}>
					<dt class="text-muted">{k}</dt>
					<dd class="min-w-0 break-words [&_code]:text-[12px]">{v}</dd>
				</Fragment>
			))}
		</dl>
	);
}

/** A labelled number: the label over the value over an optional line. */
export function Stat({ label, value, sub, class: extra, big }: { label: string; value: ComponentChildren; sub?: ComponentChildren; class?: string; big?: boolean }) {
	return (
		<div class={cx("min-w-0", extra)}>
			<div class="text-xs text-muted">{label}</div>
			<div class={cx("mt-1 font-semibold tracking-tight", big ? "text-[40px] leading-[44px]" : "text-[22px] leading-7")}>{value}</div>
			{sub != null && <div class="mt-1 flex flex-wrap items-center gap-x-2 text-xs text-muted">{sub}</div>}
		</div>
	);
}

export function H3({ children, aside }: { children: ComponentChildren; aside?: ComponentChildren }) {
	return (
		<div class="mt-6 mb-2 flex items-center justify-between gap-3 first:mt-0">
			<h3 class="text-xs font-semibold tracking-wide text-muted uppercase">{children}</h3>
			{aside}
		</div>
	);
}

/** Pre-formatted text, such as an error or a screen, in a quiet block. */
export function Pre({ children, tone, class: extra }: { children: ComponentChildren; tone?: "fail"; class?: string }) {
	return (
		<pre class={cx("overflow-x-auto rounded-md px-3 py-2 leading-5 whitespace-pre-wrap break-words", tone === "fail" ? "bg-fail-wash text-fg" : "bg-subtle", extra)}>
			{children}
		</pre>
	);
}
