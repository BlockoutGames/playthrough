// Hand-drawn SVG charts, drawn at their box's width so text stays at its real size. Marks follow one
// spec: 2px lines, bars at most 24px with a 4px rounded end, a 2px surface gap between stacked
// parts, recessive hairline grids, and a tooltip on every mark (hover or keyboard focus).
import { useEffect, useLayoutEffect, useRef, useState } from "preact/hooks";
import { cx } from "./kit.tsx";

// ---------------------------------------------------------------- the one tooltip
let tipNode: HTMLDivElement | null = null;
export function showTip(text: string, x: number, y: number) {
	if (!tipNode) return;
	tipNode.textContent = text;
	tipNode.hidden = false;
	const w = tipNode.offsetWidth, h = tipNode.offsetHeight;
	tipNode.style.left = Math.max(8, Math.min(innerWidth - w - 8, x + 12)) + "px";
	tipNode.style.top = (y - h - 12 < 8 ? y + 16 : y - h - 12) + "px";
}
export function hideTip() {
	if (tipNode) tipNode.hidden = true;
}

/** The tooltip of every element with data-tip, on hover and on keyboard focus. */
export function Tooltip() {
	const ref = useRef<HTMLDivElement>(null);
	useEffect(() => {
		tipNode = ref.current;
		const at = (e: Event) => (e.target as Element)?.closest?.("[data-tip]") as HTMLElement | null;
		const over = (e: MouseEvent) => {
			const el = at(e);
			if (el) showTip(el.getAttribute("data-tip")!, e.clientX, e.clientY);
		};
		const out = (e: Event) => at(e) && hideTip();
		const focus = (e: FocusEvent) => {
			const el = at(e);
			if (!el) return;
			const r = el.getBoundingClientRect();
			showTip(el.getAttribute("data-tip")!, r.left + r.width / 2, r.top);
		};
		document.addEventListener("mousemove", over);
		document.addEventListener("mouseout", out);
		document.addEventListener("focusin", focus);
		document.addEventListener("focusout", out);
		document.addEventListener("scroll", hideTip, true);
		return () => {
			document.removeEventListener("mousemove", over);
			document.removeEventListener("mouseout", out);
			document.removeEventListener("focusin", focus);
			document.removeEventListener("focusout", out);
			document.removeEventListener("scroll", hideTip, true);
		};
	}, []);
	return (
		<div
			ref={ref}
			role="tooltip"
			hidden
			class="pointer-events-none fixed z-50 max-w-sm rounded-md border border-line bg-surface px-2.5 py-1.5 text-xs whitespace-pre-line shadow-lg shadow-black/10"
		/>
	);
}

// ---------------------------------------------------------------- sizing
function useWidth(): [preact.RefObject<HTMLDivElement | null>, number] {
	const ref = useRef<HTMLDivElement>(null);
	const [width, setWidth] = useState(0);
	useLayoutEffect(() => {
		const el = ref.current;
		if (!el) return;
		setWidth(Math.floor(el.clientWidth));
		const observer = new ResizeObserver(() => setWidth(Math.floor(el.clientWidth)));
		observer.observe(el);
		return () => observer.disconnect();
	}, []);
	return [ref, width];
}

function Box({ height, children }: { height: number; children: (width: number) => preact.ComponentChildren }) {
	const [ref, width] = useWidth();
	return (
		<div ref={ref} style={{ height }} class="w-full">
			{width > 0 && children(Math.max(240, width))}
		</div>
	);
}

function roundedTop(x: number, y: number, w: number, h: number, r: number): string {
	r = Math.min(r, w / 2, h);
	return `M${x},${y + h}V${y + r}Q${x},${y} ${x + r},${y}H${x + w - r}Q${x + w},${y} ${x + w},${y + r}V${y + h}Z`;
}

const PAD = { l: 44, r: 8, t: 8, b: 22 };

function Grid({ width, height, min, max, format, left = PAD.l, right = PAD.r }: { width: number; height: number; min: number; max: number; format: (v: number) => string; left?: number; right?: number }) {
	return (
		<>
			{[0, 0.5, 1].map((f) => {
				const y = PAD.t + (height - PAD.t - PAD.b) * (1 - f);
				return (
					<g key={f}>
						<line class="grid" x1={left} x2={width - right} y1={y} y2={y} />
						<text x={left - 6} y={y + 4} text-anchor="end">
							{format(min + (max - min) * f)}
						</text>
					</g>
				);
			})}
		</>
	);
}

// ---------------------------------------------------------------- line chart
export interface Series {
	key: string;
	name: string;
	color: string; // a CSS colour, such as var(--series-1)
}
export interface Point {
	at: number;
	tip: string;
	[key: string]: number | string | null | undefined;
}

/** Series over the runs as lines, with a crosshair that snaps to the nearest run. */
export function LineChart({ points, series, min, max, format, label, tick, height = 200 }: { points: Point[]; series: Series[]; min: number; max: number; format: (v: number) => string; label: string; tick: (at: number, wide: boolean) => string; height?: number }) {
	const [at, setAt] = useState<number | null>(null);
	const many = series.length > 1;
	return (
		<Box height={height}>
			{(W) => {
				const L = PAD.l, R = many ? 112 : 56, T = PAD.t, B = PAD.b, H = height;
				const x = (i: number) => L + (W - L - R) * (points.length === 1 ? 0.5 : i / (points.length - 1));
				const y = (v: number) => T + (H - T - B) * (1 - (v - min) / (max - min || 1));
				const ends: { s: Series; i: number; v: number }[] = [];
				const paths = series.map((s) => {
					let d = "", last = -1;
					points.forEach((p, i) => {
						const v = p[s.key];
						if (typeof v !== "number") return;
						d += (d ? "L" : "M") + x(i).toFixed(1) + " " + y(v).toFixed(1);
						last = i;
					});
					if (last >= 0) ends.push({ s, i: last, v: points[last][s.key] as number });
					return d && <path key={s.key} d={d} fill="none" stroke={s.color} stroke-width="2" stroke-linejoin="round" stroke-linecap="round" />;
				});
				ends.sort((a, b) => y(a.v) - y(b.v));
				let below = -Infinity;
				const pick = (clientX: number, box: DOMRect) => {
					const px = ((clientX - box.left) / box.width) * W;
					return Math.max(0, Math.min(points.length - 1, Math.round(((px - L) / (W - L - R)) * (points.length - 1))));
				};
				const show = (i: number, svg: SVGSVGElement, cy?: number) => {
					setAt(i);
					const box = svg.getBoundingClientRect();
					showTip(points[i].tip, box.left + (x(i) / W) * box.width, cy ?? box.top + 40);
				};
				return (
					<svg class="chart block" width={W} height={H} viewBox={`0 0 ${W} ${H}`} role="img" aria-label={label}>
						<Grid width={W} height={H} min={min} max={max} format={format} right={R} />
						{[0, points.length - 1].map((i, n) => (
							<text key={n} x={x(i)} y={H - 6} text-anchor={n ? "end" : "start"}>
								{tick(points[i].at, W - L - R >= 300)}
							</text>
						))}
						{at !== null && <line x1={x(at)} x2={x(at)} y1={T} y2={H - B} stroke="var(--line-strong)" />}
						{paths}
						{ends.map((e) => {
							const ly = Math.max(y(e.v) + 4, below + 14);
							below = ly;
							return (
								<g key={e.s.key}>
									<circle cx={x(e.i)} cy={y(e.v)} r="4" fill={e.s.color} stroke="var(--surface)" stroke-width="2" />
									<text x={x(e.i) + 9} y={ly} style={{ fill: "var(--fg)" }}>
										{many ? e.s.name + " " + format(e.v) : format(e.v)}
									</text>
								</g>
							);
						})}
						<rect
							x={L}
							y={T}
							width={W - L - R}
							height={H - T - B}
							fill="transparent"
							tabIndex={0}
							aria-label={label + ": move along the runs with the arrow keys"}
							onMouseMove={(e) => show(pick(e.clientX, (e.currentTarget.ownerSVGElement as SVGSVGElement).getBoundingClientRect()), e.currentTarget.ownerSVGElement!, e.clientY)}
							onMouseLeave={() => (setAt(null), hideTip())}
							onBlur={() => (setAt(null), hideTip())}
							onFocus={(e) => show(at ?? points.length - 1, e.currentTarget.ownerSVGElement!)}
							onKeyDown={(e) => {
								if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
								e.preventDefault();
								const i = Math.max(0, Math.min(points.length - 1, (at ?? points.length - 1) + (e.key === "ArrowRight" ? 1 : -1)));
								show(i, e.currentTarget.ownerSVGElement!);
							}}
						/>
					</svg>
				);
			}}
		</Box>
	);
}

// ---------------------------------------------------------------- bar chart
/** Bars per item, each stacked from `keys` (bottom first), with a tooltip per bar. */
export function BarChart<T>({ items, keys, value, max, format, tip, tick, label, height = 200 }: { items: T[]; keys: { key: string; color: string }[]; value: (item: T, key: string) => number; max: number; format: (v: number) => string; tip: (item: T) => string; tick: (item: T, i: number) => string; label: string; height?: number }) {
	return (
		<Box height={height}>
			{(W) => {
				const H = height, plotW = W - PAD.l - PAD.r, plotH = H - PAD.t - PAD.b;
				const band = plotW / Math.max(items.length, 1), bw = Math.max(3, Math.min(24, band * 0.7));
				const y = (v: number) => PAD.t + plotH * (1 - v / (max || 1));
				const every = Math.ceil(items.length / Math.max(2, Math.floor(plotW / 70)));
				return (
					<svg class="chart block" width={W} height={H} viewBox={`0 0 ${W} ${H}`} role="img" aria-label={label}>
						<Grid width={W} height={H} min={0} max={max} format={format} />
						{items.map((item, i) => {
							const x = PAD.l + band * i + (band - bw) / 2;
							const shown = keys.filter((k) => value(item, k.key) > 0);
							let acc = 0;
							const text = tip(item);
							return (
								<g key={i}>
									{shown.map((k, j) => {
										const v = value(item, k.key), top = y(acc + v), bottom = y(acc);
										const h = Math.max(1, bottom - top - (j > 0 ? 2 : 0));
										acc += v;
										return j === shown.length - 1 ? <path key={k.key} d={roundedTop(x, top, bw, h, 4)} fill={k.color} /> : <rect key={k.key} x={x} y={top} width={bw} height={h} fill={k.color} />;
									})}
									{((i % every === 0 && items.length - 1 - i >= every) || i === items.length - 1) && (
										// The last label ends at its bar, so it stays inside the chart.
										<text x={i === items.length - 1 ? x + bw : x + bw / 2} y={H - 6} text-anchor={i === items.length - 1 ? "end" : "middle"}>
											{tick(item, i)}
										</text>
									)}
									<rect class="hit" tabIndex={0} x={PAD.l + band * i} y={PAD.t} width={band} height={plotH} data-tip={text} aria-label={text.replace(/\n/g, ", ")} />
								</g>
							);
						})}
					</svg>
				);
			}}
		</Box>
	);
}

// ---------------------------------------------------------------- legend
export function Legend({ items }: { items: { name: preact.ComponentChildren; color: string; key?: string }[] }) {
	return (
		<div class="mb-2 flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted">
			{items.map((it, i) => (
				<span key={it.key ?? i} class="inline-flex items-center gap-1.5">
					<span class="size-2 rounded-sm" style={{ background: it.color }} aria-hidden="true" />
					{it.name}
				</span>
			))}
		</div>
	);
}

/** A horizontal bar inside a table cell, its length the row's share of the longest. */
export function Bar({ share, class: extra }: { share: number; class?: string }) {
	return (
		<span class={cx("block h-1.5 rounded-full bg-accent-mark/70", extra)} style={{ width: Math.max(1, Math.min(100, share * 100)).toFixed(1) + "%" }} />
	);
}
