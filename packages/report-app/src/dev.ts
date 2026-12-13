// npm run dev only: puts a sample's data where page.luau puts a report's, then starts the app.
export {};
const sampleName = new URLSearchParams(location.search).get("sample") || "fixture";
const sample = await (await fetch(`/samples/${sampleName}.json`)).json();
for (const [id, value] of [
	["playthrough-data", sample.data],
	["playthrough-coverage", sample.coverage],
] as const) {
	if (value == null) continue;
	const node = document.createElement("script");
	node.type = "application/json";
	node.id = id;
	node.textContent = JSON.stringify(value);
	document.body.appendChild(node);
}
await import("./main.tsx");
