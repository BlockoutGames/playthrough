--!strict
-- playthrough merge-reports <paths...>: joins the reports of several runs into one, such as the
-- shards of a CI job. Each path is a report folder, a folder of downloaded report folders, or a
-- data file; runs of the same kind are merged, and the result is written as a report of its own.

local args = require("../util/args")
local coverageReport = require("../coverage/report")
local config = require("../project/config")
local document = require("../report/document")
local history = require("../report/history")
local site = require("../report/site")

return {
	name = "merge-reports",
	usage = "merge-reports <paths...>",
	summary = "Join the reports of several runs (CI shards) into one",
	options = { "report", "config" },
	run = function(parsed: args.Parsed): number
		if #parsed.positional == 0 then
			error("name the reports to merge: playthrough merge-reports shard-1 shard-2", 0)
		end
		local settings = config.load(args.text(parsed, "config"))
		site.configure(settings.report)
		local folder = args.text(parsed, "report") or settings.report.folder
		local byKind: { [string]: { document.Document } } = {}
		local kinds = {}
		for _, path in parsed.positional do
			for _, doc in site.find(path) do
				if not byKind[doc.kind] then
					byKind[doc.kind] = {}
					table.insert(kinds, doc.kind)
				end
				table.insert(byKind[doc.kind], doc)
			end
		end
		if #kinds == 0 then
			error(
				`no report data in {table.concat(parsed.positional, ", ")} (look for data/*.json in each report folder)`,
				0
			)
		end
		table.sort(kinds)
		local index = ""
		for _, kind in kinds do
			local merged = document.merge(byKind[kind])
			-- The merged coverage gets a coverage report of its own, from the sources the runs kept.
			local result = document.summary(merged)
			if result and merged.coverage then
				local sources = merged.coverage.sources
				merged.coverageSite = coverageReport.files(
					result,
					settings.coverage,
					folder,
					kind,
					merged.startedAt,
					function(file)
						return sources[file]
					end,
					settings.report.title
				)
			else
				merged.coverageSite = nil
			end
			index = site.write(folder, merged)
			local entry = history.entry(merged.startedAt, merged.seconds, merged.results)
			print(
				`{kind}: {#byKind[kind]} report{if #byKind[kind] == 1 then "" else "s"}, {entry.passed} passed, {entry.flaky} flaky, {entry.failed} failed, {entry.skipped} skipped`
					.. if entry.broken > 0
						then `, {entry.broken} spec file{if entry.broken == 1 then "" else "s"} did not run`
						else ""
			)
		end
		print(`\n  Wrote {index}; open it with playthrough show-report {folder}`)
		return 0
	end,
}
