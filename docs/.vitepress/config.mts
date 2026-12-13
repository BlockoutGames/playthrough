import { defineConfig } from "vitepress";

const repo = "https://github.com/BlockoutGames/playthrough";

export default defineConfig({
	title: "Playthrough",
	description: "Unit, integration and end-to-end tests for Roblox games.",
	base: "/playthrough/",
	cleanUrls: true,
	lastUpdated: true,
	// README.md is the folder's index on GitHub; the site has its own home page.
	srcExclude: ["README.md"],
	head: [["link", { rel: "icon", href: "/playthrough/logo.png" }]],
	markdown: {
		config(md) {
			// Links out of docs/ (../packages/...) point at the file on GitHub.
			const open = md.renderer.rules.link_open ?? ((t, i, o, _e, s) => s.renderToken(t, i, o));
			md.renderer.rules.link_open = (tokens, i, options, env, self) => {
				const href = tokens[i].attrGet("href");
				if (href?.startsWith("../")) {
					const kind = /\.[a-z]+(#.*)?$/.test(href) ? "blob" : "tree";
					tokens[i].attrSet("href", `${repo}/${kind}/main/${href.slice(3)}`);
				}
				return open(tokens, i, options, env, self);
			};
		},
	},
	themeConfig: {
		// The play button and gear are white in logo.png, for dark backgrounds.
		logo: { light: "/logo-light.png", dark: "/logo.png", alt: "Playthrough" },
		search: { provider: "local" },
		editLink: { pattern: `${repo}/edit/main/docs/:path`, text: "Edit this page on GitHub" },
		socialLinks: [{ icon: "github", link: repo }],
		footer: { message: "Released under the MIT License.", copyright: "Blockout Games" },
		nav: [
			{ text: "Guide", link: "/getting-started" },
			{ text: "API", link: "/api" },
			{ text: "CLI", link: "/cli" },
			{ text: "Live report", link: "https://blockoutgames.github.io/playthrough/report/", target: "_self" },
			{ text: "Changelog", link: `${repo}/blob/main/CHANGELOG.md` },
		],
		sidebar: [
			{
				text: "Guide",
				items: [
					{ text: "Getting started", link: "/getting-started" },
					{ text: "Test levels", link: "/levels" },
					{ text: "Writing tests", link: "/writing-tests" },
					{ text: "Generating tests", link: "/generating-tests" },
					{ text: "Packages", link: "/packages" },
				],
			},
			{
				text: "Reference",
				items: [
					{ text: "API", link: "/api" },
					{ text: "Command line", link: "/cli" },
					{ text: "Configuration", link: "/configuration" },
				],
			},
			{
				text: "Tools",
				items: [
					{ text: "Studio plugin", link: "/plugin" },
					{ text: "VS Code extension", link: "/vscode" },
					{ text: "AI agents", link: "/ai" },
					{ text: "Coverage", link: "/coverage" },
					{ text: "HTML report", link: "/report" },
					{ text: "Continuous integration", link: "/ci" },
					{ text: "Git hooks", link: "/git" },
				],
			},
			{
				text: "Coming from",
				items: [
					{ text: "Jest-Lua", link: "/jest" },
					{ text: "TestEZ", link: "/testez" },
				],
			},
			{
				text: "More",
				items: [
					{ text: "How it works", link: "/how-it-works" },
					{ text: "Troubleshooting", link: "/troubleshooting" },
					{ text: "Roadmap", link: "/roadmap" },
				],
			},
		],
	},
});
