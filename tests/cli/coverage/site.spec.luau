--!strict
local Playthrough = require("../../../packages/runtime/src")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local cobertura = require("../../../packages/cli/src/coverage/formats/cobertura")
local istanbul = require("../../../packages/cli/src/coverage/formats/istanbul")
local site = require("../../../packages/cli/src/coverage/site")
local summary = require("../../../packages/cli/src/coverage/summary")
local test, expect = Playthrough.test, Playthrough.expect

local FOLDER = ".playthrough/work/test-coverage-site"

local SOURCES: { [string]: string } = {
	["src/shop/Buy.luau"] = "local a = '<b>' -- note\nif a then\n\tprint(a)\nend\n\nreturn a",
	["src/Top.luau"] = "return 1",
}

local function result(hits: { [number]: number }): summary.Summary
	return summary.build(
		{ ["src/shop/Buy.luau"] = { 1, 2, 3, 6 }, ["src/Top.luau"] = { 1 } },
		{ ["src/shop/Buy.luau"] = hits, ["src/Top.luau"] = { [1] = 1 } },
		{ ["src/shop/Buy.luau"] = { { name = "buy", line = 2 } } },
		{ ["src/shop/Buy.luau"] = { { line = 2, block = 1, arm = 1 }, { line = 2, block = 1, arm = 2 } } }
	)
end

local function write(hits: { [number]: number }, at: number): (site.Run, site.Run?)
	return site.write(result(hits), {
		folder = FOLDER,
		project = "Game",
		kind = "unit",
		at = at,
		threshold = 90,
		source = function(file)
			return SOURCES[file]
		end,
	})
end

return Playthrough.spec({}, function()
	test("the site has an overview, a files page, and a page per folder and per file", function()
		if fs.isDir(FOLDER) then
			fs.removeDir(FOLDER)
		end
		local _, previous = write({ [1] = 2, [2] = 2, [6] = 2 }, 1000)
		expect(previous).toBeNil()
		for _, page in
			{
				"index.html",
				"files.html",
				"src/index.html",
				"src/shop/index.html",
				"src/shop/Buy.luau.html",
				"src/Top.luau.html",
			}
		do
			expect(fs.isFile(`{FOLDER}/{page}`)).toBe(true)
		end
		for _, asset in { "coverage.css", "coverage.js", "icon.png", "history.json", "pages.json" } do
			expect(fs.isFile(`{FOLDER}/_playthrough/{asset}`)).toBe(true)
		end
		local file = fs.readFile(`{FOLDER}/src/shop/Buy.luau.html`)
		-- Escaped, highlighted, every line marked, and the assets two folders up.
		expect(file).toContain("&lt;b&gt;")
		expect(file).never.toContain("'<b>'")
		expect(file).toContain('<span class="t-cm">--</span>')
		expect(file).toContain('<span class="t-kw">local</span>')
		expect(file).toContain('id="L3" class="miss"')
		expect(file).toContain('id="L2" class="part"')
		expect(file).toContain('href="../../_playthrough/coverage.css"')
		expect(file).toContain('href="../../index.html"')
		expect(file).toContain("never called")
		local overview = fs.readFile(`{FOLDER}/index.html`)
		expect(overview).toContain('id="coverage-data"')
		expect(overview).toContain('href="src/index.html"')
		expect(overview).toContain("✗ missed")
	end)

	test("a second run compares with the first, and a deleted file's page goes", function()
		SOURCES["src/Top.luau"] = nil
		local now, previous = site.write(
			summary.build(
				{ ["src/shop/Buy.luau"] = { 1, 2, 3, 6 } },
				{ ["src/shop/Buy.luau"] = { [1] = 1, [2] = 1, [3] = 1, [6] = 1 } }
			),
			{
				folder = FOLDER,
				project = "Game",
				kind = "unit",
				at = 2000,
				threshold = 0,
				report = "../index.html",
				source = function(file)
					return SOURCES[file]
				end,
			}
		)
		expect(previous).never.toBeNil()
		expect((previous :: site.Run).at).toBe(1000)
		expect(fs.isFile(`{FOLDER}/src/Top.luau.html`)).toBe(false)
		expect(fs.isFile(`{FOLDER}/src/shop/Buy.luau.html`)).toBe(true)
		local history = serde.decode("json", fs.readFile(`{FOLDER}/_playthrough/history.json`))
		expect(#history.runs).toBe(2)
		local markdown = site.changes(now, previous)
		expect(markdown).toContain("Since the last run")
		expect(markdown).toContain("| Lines | 80.0% | 100.0% | +20.0 pts |")
		expect(markdown).toContain("`src/shop/Buy.luau` | 75.0% → 100.0%")
		local files = fs.readFile(`{FOLDER}/files.html`)
		expect(files).toContain("▲ 25.0 pts")
		-- The report's pages around this site's, and no width cap on either.
		expect(files).toContain('href="../index.html#kind=unit&amp;view=dashboard"')
		expect(files).toContain('href="../index.html#kind=unit&amp;view=failures"')
		expect(files).toContain('href="index.html" aria-current="page">Coverage</a>')
		expect(fs.readFile(`{FOLDER}/_playthrough/coverage.css`)).never.toContain("max-width: 1280px")
	end)

	test("the history keeps the last runs and ignores a broken file", function()
		local runs = {}
		for index = 1, site.KEEP do
			table.insert(runs, { at = index, kind = "unit", l = { 1, 1 }, f = { 0, 0 }, b = { 0, 0 }, files = {} })
		end
		fs.writeFile(`{FOLDER}/_playthrough/history.json`, serde.encode("json", { version = 1, runs = runs }))
		write({ [1] = 1 }, 3000)
		local kept = site.history(`{FOLDER}/_playthrough/history.json`)
		expect(#kept).toBe(site.KEEP)
		expect(kept[#kept].at).toBe(3000)
		expect(site.previous(kept, "end-to-end")).toBeNil()
		fs.writeFile(`{FOLDER}/_playthrough/history.json`, "not json")
		expect(site.history(`{FOLDER}/_playthrough/history.json`)).toEqual({})
	end)

	test("cobertura and istanbul carry the same totals", function()
		local built = result({ [1] = 2, [2] = 2, [6] = 2 })
		local xml = cobertura.write(built, 10)
		expect(xml).toContain('lines-covered="4" lines-valid="5"')
		expect(xml).toContain('<package name="src.shop"')
		expect(xml).toContain('<class name="Buy" filename="src/shop/Buy.luau"')
		expect(xml).toContain('<line number="2" hits="2" branch="true" condition-coverage="0% (0/2)"/>')
		expect(xml).toContain('<method name="buy"')
		local json = serde.decode("json", istanbul.write(built))
		expect(json.total.lines).toEqual({ total = 5, covered = 4, skipped = 0, pct = 80 })
		expect(json["src/Top.luau"].branches.pct).toBe(100)
	end)
end)
