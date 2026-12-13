import test from "node:test";
import assert from "node:assert/strict";
import * as path from "path";
import { tomlString, coverageFolder } from "../../config/toml";

test("tomlString reads a string setting from its section", () => {
	const text = [
		'project = "default.project.json"',
		"[report]",
		"folder = 'r'",
		"[coverage]",
		'# folder = "no"',
		'  folder = "out/cov" # a comment',
		"[unit]",
		'specs = "tests"',
	].join("\n");
	assert.equal(tomlString(text, "coverage", "folder"), "out/cov");
	assert.equal(tomlString(text, "report", "folder"), "r");
	assert.equal(tomlString(text, "", "project"), "default.project.json");
	assert.equal(tomlString(text, "", "folder"), undefined);
	assert.equal(tomlString(text, "run", "specs"), undefined);
});

test("coverageFolder is [coverage] folder, else coverage/ inside the report folder", () => {
	assert.equal(coverageFolder(""), path.join(".playthrough", "coverage"));
	assert.equal(coverageFolder('[report]\nfolder = "out"'), path.join("out", "coverage"));
	assert.equal(coverageFolder('[report]\nfolder = "out"\n[coverage]\nfolder = "cov"'), "cov");
	// An empty setting counts as unset.
	assert.equal(coverageFolder('[coverage]\nfolder = ""'), path.join(".playthrough", "coverage"));
});
