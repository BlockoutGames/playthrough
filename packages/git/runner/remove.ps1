<#
.SYNOPSIS
Removes a runner setup.ps1 made: unregisters it, deletes its scheduled task and, with -Force, its
folder.

.DESCRIPTION
Run it in a PowerShell window opened with "Run as administrator", signed in as the runner's user.
It:

  1. stops the scheduled task and the programs running from -RunnerFolder (a running job ends);
  2. unregisters the runner: GitHub's with a removal token, GitLab's with gitlab-runner
     unregister, which needs no token;
  3. deletes the scheduled task;
  4. with -Force, deletes -RunnerFolder, only when it holds a runner: .runner and run.cmd for
     GitHub, config.toml and gitlab-runner.exe for GitLab. Any other folder is refused.

Sleep, hibernation and the screen saver stay as setup.ps1 left them. -DryRun prints every step
without changing anything.

.EXAMPLE
.\remove.ps1

.EXAMPLE
.\remove.ps1 -Provider gitlab -Force
#>
param(
	[ValidateSet("github", "gitlab")] [string] $Provider = "github",
	# GitHub only: a removal token, from the repository's Settings > Actions > Runners > the runner >
	# Remove. Better left out: the script then asks for it without echoing, so it stays out of the
	# history.
	[string] $Token = "",
	# Default: C:\actions-runner for GitHub, C:\gitlab-runner for GitLab.
	[string] $RunnerFolder = "",
	[string] $TaskName = "Playthrough runner",
	# Also delete -RunnerFolder.
	[switch] $Force,
	[switch] $DryRun
)

$ErrorActionPreference = "Stop"

$gitlab = $Provider -eq "gitlab"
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

$user = "$env:USERDOMAIN\$env:USERNAME"
$gitlabRunner = Join-Path $RunnerFolder "gitlab-runner.exe"
$gitlabConfig = Join-Path $RunnerFolder "config.toml"
$exists = Test-Path -LiteralPath $RunnerFolder -PathType Container
$item = if ($exists) { Get-Item -LiteralPath $RunnerFolder -Force }
$link = $exists -and [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)

# Decided before anything changes: unregistering deletes .runner.
$isRunner = $exists -and -not $link -and $(if ($gitlab) {
	(Test-Path -LiteralPath $gitlabConfig -PathType Leaf) -and (Test-Path -LiteralPath $gitlabRunner -PathType Leaf)
} else {
	(Test-Path -LiteralPath (Join-Path $RunnerFolder ".runner") -PathType Leaf) -and
		(Test-Path -LiteralPath (Join-Path $RunnerFolder "run.cmd") -PathType Leaf)
})
if ($Force -and $exists -and -not $isRunner) {
	$expected = if ($gitlab) { "config.toml and gitlab-runner.exe" } else { ".runner and run.cmd" }
	throw "$RunnerFolder does not look like a runner folder (it needs $expected, and must not be a link), so -Force will not delete it. Check -RunnerFolder and -Provider."
}

# The same rule as setup.ps1: this script runs the runner's own programs (config.cmd,
# gitlab-runner.exe), so only from a folder no other account can have changed.
$trusted = @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, "S-1-5-18", "S-1-5-32-544")
$locked = $isRunner
if ($locked) {
	$current = Get-Acl -LiteralPath $RunnerFolder
	$others = $current.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) |
		Where-Object { $trusted -notcontains $_.IdentityReference.Value }
	$locked = $current.AreAccessRulesProtected -and -not $others -and
		($trusted -contains $current.GetOwner([Security.Principal.SecurityIdentifier]).Value)
}

if ($isRunner -and $locked -and -not $gitlab -and -not $Token) {
	$secure = Read-Host -AsSecureString "Removal token (Settings > Actions > Runners > the runner > Remove)"
	$Token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}
if ($Token -and $Token -notmatch '^[A-Za-z0-9_-]+$') {
	throw "A removal token is required: letters and digits, as GitHub gives it"
}

Write-Step "Stop the runner"
$task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($task) {
	Invoke-Change "stop the scheduled task '$TaskName'" {
		Stop-ScheduledTask -TaskName $TaskName
	}
} else {
	Write-Host "    no scheduled task '$TaskName'"
}
# Only in a runner folder: a mistyped -RunnerFolder must not stop unrelated programs.
if ($isRunner) {
	Invoke-Change "stop the programs running from $RunnerFolder" {
		$prefix = [IO.Path]::GetFullPath($RunnerFolder) + "\"
		Get-CimInstance Win32_Process |
			Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) } |
			ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
	}
}

Write-Step "Unregister the runner"
$elsewhere = if ($gitlab) { "in GitLab (Settings > CI/CD > Runners)" } else { "in GitHub (Settings > Actions > Runners)" }
if (-not $exists) {
	Write-Host "    $RunnerFolder does not exist; if the runner is still listed $elsewhere, remove it there"
} elseif (-not $isRunner) {
	Write-Host "    $RunnerFolder does not look like a runner folder: nothing to unregister"
} elseif (-not $locked) {
	Write-Host "    other accounts can change $RunnerFolder, so this script will not run its programs: remove the runner $elsewhere" -ForegroundColor Yellow
} elseif ($gitlab) {
	Invoke-Change "unregister it from GitLab (gitlab-runner unregister --all-runners)" {
		& $gitlabRunner unregister --all-runners --config $gitlabConfig
		if ($LASTEXITCODE -ne 0) {
			Write-Host "    gitlab-runner unregister failed with exit code ${LASTEXITCODE}: remove the runner $elsewhere" -ForegroundColor Yellow
		}
	}
} else {
	Invoke-Change "unregister it from GitHub (config.cmd remove)" {
		Push-Location $RunnerFolder
		try {
			# The token goes through the environment, as in setup.ps1, so it never shows in the
			# process list.
			$env:ACTIONS_RUNNER_INPUT_TOKEN = $Token
			try {
				& .\config.cmd remove --unattended
			} finally {
				Remove-Item Env:ACTIONS_RUNNER_INPUT_TOKEN -ErrorAction SilentlyContinue
			}
			if ($LASTEXITCODE -ne 0) {
				Write-Host "    config.cmd remove failed with exit code ${LASTEXITCODE}: remove the runner $elsewhere" -ForegroundColor Yellow
			}
		} finally {
			Pop-Location
		}
	}
}

Write-Step "Remove the scheduled task"
if ($task) {
	Invoke-Change "delete the scheduled task '$TaskName'" {
		Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
	}
} else {
	Write-Host "    no scheduled task '$TaskName'"
}

Write-Step "Runner folder $RunnerFolder"
if (-not $exists) {
	Write-Host "    already gone"
} elseif (-not $Force) {
	Write-Host "    kept; pass -Force to delete it"
} else {
	Invoke-Change "delete $RunnerFolder" {
		# Directory.Delete removes links inside without following them.
		[IO.Directory]::Delete([IO.Path]::GetFullPath($RunnerFolder), $true)
	}
}

Write-Host ""
Write-Host "Done. Sleep, hibernation and the screen saver are as setup.ps1 left them; automatic sign-in too." -ForegroundColor Green
