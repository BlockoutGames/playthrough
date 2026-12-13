// The colour theme: "system" follows the OS, or the reader picks light or dark. The page's head
// applies the saved choice before the first draw (THEME_SCRIPT, inlined by page.luau), so the page
// never flashes the other theme.
export type ThemePref = "system" | "light" | "dark";
const KEY = "playthrough-theme";
const dark = () => matchMedia("(prefers-color-scheme: dark)").matches;

export function themePref(): ThemePref {
	try {
		const t = localStorage.getItem(KEY);
		return t === "light" || t === "dark" ? t : "system";
	} catch {
		return "system"; // storage can be off for files opened from disk
	}
}

export function applyTheme(pref: ThemePref = themePref()) {
	const isDark = pref === "dark" || (pref === "system" && dark());
	document.documentElement.setAttribute("data-theme", isDark ? "dark" : "light");
}

export function setThemePref(pref: ThemePref) {
	try {
		if (pref === "system") localStorage.removeItem(KEY);
		else localStorage.setItem(KEY, pref);
	} catch {
		/* storage can be off for files */
	}
	applyTheme(pref);
}

export function followSystem() {
	matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => themePref() === "system" && applyTheme("system"));
}
