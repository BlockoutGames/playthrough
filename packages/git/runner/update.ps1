<#
.SYNOPSIS
Updates the runner setup.ps1 installed to the latest release.

.DESCRIPTION
Run it in a PowerShell window opened with "Run as administrator", signed in as the runner's user.

GitLab Runner: downloads the latest gitlab-runner.exe into -RunnerFolder, checks it against
GitLab's release.sha256 as setup.ps1 does, and when it differs from the one installed, stops the
scheduled task (a running job ends), replaces it and starts the task again.

GitHub's runner updates itself when GitHub releases a new version, so there is nothing to do;
-Force downloads it again anyway, over the one installed, keeping its registration.

To update the job hooks, run setup.ps1 again. -DryRun prints every step without changing
anything.

.EXAMPLE
.\update.ps1 -Provider gitlab
#>
param(
	[ValidateSet("github", "gitlab")] [string] $Provider = "github",
	# Default: C:\actions-runner for GitHub, C:\gitlab-runner for GitLab.
	[string] $RunnerFolder = "",
	[string] $TaskName = "Playthrough runner",
	# GitHub only: download the runner again, though it updates itself.
	[switch] $Force,
	[switch] $DryRun
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$gitlab = $Provider -eq "gitlab"
if (-not $gitlab -and -not $Force) {
	Write-Host "GitHub's runner updates itself when GitHub releases a new version: nothing to do. Pass -Force to download it again anyway."
	exit 0
}
if (-not $RunnerFolder) {
	$RunnerFolder = if ($gitlab) { "C:\gitlab-runner" } else { "C:\actions-runner" }
}
if ($RunnerFolder.Length -gt 3) {
	$RunnerFolder = $RunnerFolder.TrimEnd("\", "/")
}

function Write-Step([string] $Text) {
	Write-Host "==> $Text" -ForegroundColor Cyan
}

# Runs $Action, or with -DryRun only says what it would do.
function Invoke-Change([string] $Description, [scriptblock] $Action) {
	if ($DryRun) {
		Write-Host "    would $Description"
	} else {
		Write-Host "    $Description"
		& $Action
	}
}

# The download URL of the newest release asset of a GitHub repository whose name matches $Pattern.
function Get-LatestAsset([string] $Repository, [string] $Pattern) {
	$release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repository/releases/latest" -Headers @{ "User-Agent" = "playthrough-runner-setup" }
	$asset = $release.assets | Where-Object { $_.name -match $Pattern } | Select-Object -First 1
	if (-not $asset) {
		throw "no release asset of $Repository matches $Pattern"
	}
	return $asset.browser_download_url
}

$gitlabRunner = Join-Path $RunnerFolder "gitlab-runner.exe"
$program = if ($gitlab) { $gitlabRunner } else { Join-Path $RunnerFolder "run.cmd" }
$marker = if ($gitlab) { Join-Path $RunnerFolder "config.toml" } else { Join-Path $RunnerFolder ".runner" }

Write-Step "Runner folder $RunnerFolder"
if (-not (Test-Path -LiteralPath $program -PathType Leaf) -or -not (Test-Path -LiteralPath $marker -PathType Leaf)) {
	throw "$RunnerFolder holds no registered runner ($(Split-Path -Leaf $marker) and $(Split-Path -Leaf $program)). Check -RunnerFolder and -Provider, or run setup.ps1."
}
# The same rule as setup.ps1: the new runner goes where the scheduled task starts it, so only into
# a folder no other account can have changed.
$trusted = @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, "S-1-5-18", "S-1-5-32-544")
$item = Get-Item -LiteralPath $RunnerFolder -Force
$locked = -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
if ($locked) {
	$current = Get-Acl -LiteralPath $RunnerFolder
	$others = $current.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) |
		Where-Object { $trusted -notcontains $_.IdentityReference.Value }
	$locked = $current.AreAccessRulesProtected -and -not $others -and
		($trusted -contains $current.GetOwner([Security.Principal.SecurityIdentifier]).Value)
}
if (-not $locked) {
	throw "other accounts can change $RunnerFolder, so this script will not update it. Run remove.ps1, then setup.ps1 with a new folder."
}
Write-Host "    open only to this user, SYSTEM and Administrators"

# Stops the task, then whatever still runs from the folder, so its files can be replaced.
function Stop-Runner {
	Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
	$prefix = [IO.Path]::GetFullPath($RunnerFolder) + "\"
	$deadline = (Get-Date).AddSeconds(30)
	do {
		$left = @(Get-CimInstance Win32_Process |
			Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) })
		if ($left.Count -gt 0) {
			Start-Sleep -Seconds 1
		}
	} while ($left.Count -gt 0 -and (Get-Date) -lt $deadline)
	$left | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

if ($gitlab) {
	Write-Step "GitLab Runner"
	$downloads = "https://gitlab-runner-downloads.s3.amazonaws.com/latest"
	$name = "gitlab-runner-windows-amd64.exe"
	# Straight into the locked folder, so nobody can swap the file between download and check.
	$partial = Join-Path $RunnerFolder "$name.download"
	Invoke-Change "download the latest GitLab Runner for Windows x64 and check its SHA-256" {
		Invoke-WebRequest -Uri "$downloads/binaries/$name" -OutFile $partial
		# release.sha256 lists "<sha256>  binaries/<name>" for every build of the release.
		$listed = (Invoke-WebRequest -Uri "$downloads/release.sha256" -UseBasicParsing).Content
		if ($listed -is [byte[]]) {
			$listed = [Text.Encoding]::ASCII.GetString($listed)
		}
		$expected = $null
		foreach ($line in ($listed -split "`n")) {
			$fields = $line.Trim() -split '\s+'
			if ($fields.Count -eq 2 -and $fields[1].TrimStart("*") -eq "binaries/$name") {
				$expected = $fields[0]
			}
		}
		$actual = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash
		if (-not $expected -or $actual -ne $expected) {
			Remove-Item -LiteralPath $partial -Force
			throw "the downloaded $name does not match GitLab's release.sha256 (a new release may have landed mid-download: run this again)"
		}
	}
	if (-not $DryRun -and (Get-FileHash -LiteralPath $partial).Hash -eq (Get-FileHash -LiteralPath $gitlabRunner).Hash) {
		Remove-Item -LiteralPath $partial -Force
		Write-Host "    already the latest: nothing to do"
		exit 0
	}
	Invoke-Change "stop the scheduled task '$TaskName' (a running job ends)" { Stop-Runner }
	Invoke-Change "replace gitlab-runner.exe" {
		Move-Item -LiteralPath $partial -Destination $gitlabRunner -Force
	}
} else {
	Write-Step "GitHub Actions runner"
	Invoke-Change "stop the scheduled task '$TaskName' (a running job ends)" { Stop-Runner }
	Invoke-Change "download the latest runner for Windows x64 over the one in $RunnerFolder" {
		$zip = Join-Path $env:TEMP "actions-runner.zip"
		Invoke-WebRequest -Uri (Get-LatestAsset "actions/runner" "^actions-runner-win-x64-[\d.]+\.zip$") -OutFile $zip
		Expand-Archive -Path $zip -DestinationPath $RunnerFolder -Force
	}
}

Invoke-Change "start the scheduled task '$TaskName'" {
	Start-ScheduledTask -TaskName $TaskName
}

Write-Host ""
Write-Host "Done." -ForegroundColor Green
