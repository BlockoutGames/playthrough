import { useEffect, useState } from "preact/hooks";

// Everything that changes the view lives in the address, so any view is a link. The keys are the
// old report's, so links to it keep working.
export const KEYS = {
	kind: "",
	view: "dashboard",
	s: "all", // the tests' status filter: all, failed, flaky, passed, skipped, new, fixed
	q: "", // the tests' search
	test: "", // the open test, "<file index>.<test index>"
	g: "file", // group: file, describe, none
	o: "run", // order: run, status, duration, name
	in: "", // the folder or spec file the tests are limited to
	cmp: "", // the run History compares with
	lv: "all", // the open test's log level, source and search
	ls: "",
	lq: "",
	cv: "overview", // Coverage: overview or files
	file: "", // the open covered file
	cl: "", // a line to show in it
	cq: "", // the files' filter, order and folder
	co: "lines",
	cin: "",
	ccmp: "", // the run Coverage compares with
};
export type Route = { [K in keyof typeof KEYS]: string };

export const PAGES = [
	["dashboard", "Dashboard"],
	["tests", "Tests"],
	["coverage", "Coverage"],
	["failures", "Failures"],
	["flaky", "Flaky"],
	["performance", "Performance"],
	["history", "History"],
	["environment", "Environment"],
] as const;
export type View = (typeof PAGES)[number][0];

let kinds: string[] = [];
export function setKinds(all: string[]) {
	kinds = all;
}

export function read(hash = location.hash): Route {
	const p = new URLSearchParams(hash.replace(/^#/, ""));
	const r = { ...KEYS };
	for (const k of Object.keys(KEYS) as (keyof Route)[]) {
		const v = p.get(k);
		if (v !== null) r[k] = v;
	}
	if (!kinds.includes(r.kind)) r.kind = kinds[0] || "";
	// Old links to Insights, and any page this report lacks, land on the dashboard.
	if (!PAGES.some((pg) => pg[0] === r.view)) r.view = "dashboard";
	return r;
}

export function link(changes: Partial<Route>, from: Route = read()): string {
	const s = { ...from, ...changes };
	if (!s.test) Object.assign(s, { lv: KEYS.lv, ls: KEYS.ls, lq: KEYS.lq }); // the log filters belong to the open test
	if (!s.file) s.cl = "";
	const p = new URLSearchParams();
	p.set("kind", s.kind);
	for (const k of Object.keys(KEYS) as (keyof Route)[]) if (k !== "kind" && s[k] !== KEYS[k]) p.set(k, s[k]);
	return "#" + p.toString();
}

const listeners = new Set<() => void>();
/** Changes the address; `replace` keeps the browser's history as it is, as typing in a filter does. */
export function go(changes: Partial<Route>, replace = false) {
	const href = link(changes);
	if (replace) {
		history.replaceState(null, "", href);
		listeners.forEach((f) => f());
	} else location.hash = href;
}

export function useRoute(): Route {
	const [route, setRoute] = useState(read);
	useEffect(() => {
		const update = () => setRoute(read());
		listeners.add(update);
		addEventListener("hashchange", update);
		return () => {
			listeners.delete(update);
			removeEventListener("hashchange", update);
		};
	}, []);
	return route;
}
