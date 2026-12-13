export function dur(seconds: number | null | undefined): string {
	const s = seconds || 0;
	if (s < 1) return Math.round(s * 1000) + "ms";
	if (s < 60) return s.toFixed(1) + "s";
	const m = Math.floor(s / 60), r = Math.round(s - m * 60);
	return m + "m " + (r < 10 ? "0" : "") + r + "s";
}

export const when = (t: number) => new Date(t * 1000).toLocaleString();
export const short = (t: number) =>
	new Date(t * 1000).toLocaleString(undefined, { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" });
export const day = (t: number) => {
	const d = new Date(t * 1000);
	return d.getMonth() + 1 + "/" + d.getDate();
};
export const clock = (t: number) => new Date(t * 1000).toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" });

/** Rounded as the terminal rounds, except that nothing short of everything shows as 100%. */
export function pct(n: number | null | undefined): string {
	if (n == null || Number.isNaN(n)) return "–";
	let r = Math.round(n * 10) / 10;
	if (r >= 100 && n < 100) r = 99.9;
	return r.toFixed(1) + "%";
}

export const plural = (n: number, one: string, many?: string) => n + " " + (n === 1 ? one : many || one + "s");
export const firstLine = (text: string | undefined) => String(text || "").split("\n")[0];
export const ratio = (covered: number, total: number): number | null => (total ? (covered / total) * 100 : null);
export const pts = (d: number) => d.toFixed(1) + " pts";

export type Level = "good" | "fair" | "poor" | "none";
/** A coverage percentage against [coverage] watermarks: below the first poor, from the second good. */
export function level(watermarks: number[], p: number | null | undefined): Level {
	if (p == null) return "none";
	const lo = watermarks[0] ?? 50, hi = watermarks[1] ?? 80;
	return p >= hi ? "good" : p >= lo ? "fair" : "poor";
}

/** The base name and the folder of a path. */
export function split(path: string): [dir: string, name: string] {
	const at = path.lastIndexOf("/");
	return at < 0 ? ["", path] : [path.slice(0, at), path.slice(at + 1)];
}
