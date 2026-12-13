import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";

// One script and one stylesheet with fixed names, which scripts/bundle.ts writes into the CLI.
export default defineConfig({
	plugins: [tailwindcss()],
	build: {
		outDir: "dist",
		emptyOutDir: true,
		cssCodeSplit: false,
		modulePreload: false,
		assetsInlineLimit: 0,
		rollupOptions: {
			input: "src/main.tsx",
			output: { entryFileNames: "app.js", assetFileNames: "app[extname]", codeSplitting: false },
		},
	},
});
