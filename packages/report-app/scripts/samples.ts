// npm run samples -- <name>=<report index.html> ...
//
// Copies the data out of rendered reports into samples/<name>.json, for `npm run dev` and the
// contract test. The data is what packages/cli/src/report/page.luau writes, so a sample is
// refreshed by rendering a report and running this again. With no arguments it reads the fixture
// report the CLI's specs write (`lune run test`) and the demo's self-test report.
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const repo = join(root, "..", "..");
const sources = process.argv.slice(2).length
	? process.argv.slice(2)
	: [
			`fixture=${join(repo, ".playthrough/work/report-fixture/index.html")}`,
			`demo=${join(repo, "fixtures/demo/.playthrough/index.html")}`,
		];

function block(html: string, id: string): unknown {
	const match = new RegExp(`<script id="${id}" type="application/json">([\\s\\S]*?)</script>`).exec(html);
	return match ? JSON.parse(match[1]) : null;
}

mkdirSync(join(root, "samples"), { recursive: true });
for (const source of sources) {
	const at = source.indexOf("=");
	const name = source.slice(0, at), file = source.slice(at + 1);
	const html = readFileSync(file, "utf8");
	const data = block(html, "playthrough-data");
	if (!data) throw new Error(`${file} holds no report data`);
	const out = join(root, "samples", `${name}.json`);
	// Samples are committed: the project's folder on this machine becomes a neutral one.
	const local = (data as { root?: string }).root;
	let text = JSON.stringify({ data, coverage: block(html, "playthrough-coverage") });
	if (local) text = text.split(JSON.stringify(local).slice(1, -1)).join("/project/");
	// and stack traces through this checkout of Playthrough, in either kind of slash
	const checkout = resolve(repo);
	for (const form of [checkout, checkout.replaceAll("\\", "/")]) text = text.split(JSON.stringify(form).slice(1, -1)).join("playthrough");
	writeFileSync(out, text);
	console.log(`wrote ${out}`);
}
