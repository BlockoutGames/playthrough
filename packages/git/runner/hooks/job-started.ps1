# Playthrough's runner hook, run before each job (and after it: job-completed.ps1 runs this file).
#
# setup.ps1 copies it into the runner folder's hooks\ and wires it in: GitHub's runner runs it from
# its .env (ACTIONS_RUNNER_HOOK_JOB_STARTED), GitLab Runner from config.toml (pre_build_script).
#
# It closes the Roblox Studio processes a crashed or cancelled job left open, and deletes
# .playthrough\work folders nothing has touched for a day in the job's workspace. Playthrough starts
# Studio with --localPlaceFile <project>\.playthrough\work\..., so only a Studio whose command line
# names both this runner's folder and a .playthrough\work folder is closed: never Studio opened by a
# person, nor one another runner on this machine started. Quiet when there is nothing to do, and it
# never fails the job.

$ErrorActionPreference = "Continue"

function Test-Contains([string] $Text, [string] $Part) {
	return $Text.IndexOf($Part, [StringComparison]::OrdinalIgnoreCase) -ge 0
}

function Test-Link($Item) {
	return [bool]($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

# Every <folder>\.playthrough\work up to $Depth folders below $Folder, never through a link.
function Find-Work([string] $Folder, [int] $Depth) {
	$playthrough = Get-Item -LiteralPath (Join-Path $Folder ".playthrough") -Force -ErrorAction SilentlyContinue
	if ($playthrough -and -not (Test-Link $playthrough)) {
		$work = Get-Item -LiteralPath (Join-Path $playthrough.FullName "work") -Force -ErrorAction SilentlyContinue
		if ($work -and $work.PSIsContainer -and -not (Test-Link $work)) {
			$work
		}
	}
	if ($Depth -gt 0) {
		Get-ChildItem -LiteralPath $Folder -Directory -Force -ErrorAction SilentlyContinue |
			Where-Object { -not (Test-Link $_) -and @(".git", ".playthrough", "node_modules") -notcontains $_.Name } |
			ForEach-Object { Find-Work $_.FullName ($Depth - 1) }
	}
}

try {
	# This file is <runner folder>\hooks\job-started.ps1.
	$root = Split-Path -Parent $PSScriptRoot

	Get-CimInstance Win32_Process -Filter "Name='RobloxStudioBeta.exe'" -ErrorAction SilentlyContinue |
		Where-Object { $_.CommandLine -and (Test-Contains $_.CommandLine "$root\") -and (Test-Contains $_.CommandLine "\.playthrough\work\") } |
		ForEach-Object {
			Write-Host "playthrough: closing Roblox Studio (process $($_.ProcessId)), left open by a job"
			taskkill /PID $_.ProcessId /T /F | Out-Null
		}

	$workspace = if ($env:GITHUB_WORKSPACE) { $env:GITHUB_WORKSPACE } else { $env:CI_PROJECT_DIR }
	if ($workspace -and (Test-Path -LiteralPath $workspace -PathType Container)) {
		$workspace = [IO.Path]::GetFullPath($workspace)
		# Only ever deletes inside this runner's own folder.
		if ($workspace.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
			$dayAgo = (Get-Date).AddDays(-1)
			foreach ($work in @(Find-Work $workspace 3)) {
				# Playthrough rewrites the files directly in work\ on every run.
				$newest = @($work) + @(Get-ChildItem -LiteralPath $work.FullName -Force -ErrorAction SilentlyContinue) |
					Sort-Object LastWriteTime -Descending | Select-Object -First 1
				if ($newest.LastWriteTime -lt $dayAgo) {
					# Directory.Delete removes links inside without following them.
					[IO.Directory]::Delete($work.FullName, $true)
					Write-Host "playthrough: deleted $($work.FullName), unused for a day"
				}
			}
		}
	}
} catch {
	Write-Host "playthrough: runner cleanup stopped: $_"
}
exit 0
