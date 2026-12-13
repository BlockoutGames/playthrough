/** Every word of the query in the item, best when it starts the name. */
export function search<T extends { hay: string; label: string }>(all: T[], query: string, limit = 50): T[] {
	const words = query.toLowerCase().split(/\s+/).filter(Boolean);
	if (!words.length) return all.slice(0, limit);
	const scored: [number, T][] = [];
	for (const it of all) {
		if (!words.every((w) => it.hay.includes(w))) continue;
		const name = it.label.toLowerCase();
		scored.push([(name.startsWith(words[0]) ? 0 : name.includes(words[0]) ? 1 : 2) * 1000 + name.length, it]);
	}
	return scored.sort((a, b) => a[0] - b[0]).slice(0, limit).map((s) => s[1]);
}
