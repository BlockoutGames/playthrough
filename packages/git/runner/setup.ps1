<#
.SYNOPSIS
Turns this Windows machine into a GitHub Actions or GitLab CI runner for Playthrough's end-to-end
specs.

.DESCRIPTION
Run it once, signed in as the Windows user the runner will run as (the one signed in to Roblox
Studio), in a PowerShell window opened with "Run as administrator". It:

  1. checks that Roblox Studio is installed for this user (install it and sign in first);
  2. installs Rokit for this user when it is missing;
  3. downloads the runner into -RunnerFolder (GitHub's runner, or GitLab Runner with
     -Provider gitlab) and registers it with -Url and -Token, NOT as a service: a service runs
     in session 0, where Studio has no desktop and hangs;
  4. adds a scheduled task that starts the runner whenever this user logs on, and starts it now;
  5. turns off sleep, hibernation and the screen saver's lock, so the session stays open;
  6. copies the job hooks (hooks\job-started.ps1 and job-completed.ps1) into -RunnerFolder and has
     the runner run them around each job: they close a Studio a crashed job left open.

Automatic sign-in after a reboot stores the password, so it is left to you: see docs/ci.md.
-DryRun prints every step without changing anything.

.EXAMPLE
.\setup.ps1 -Url https://github.com/you/your-game

.EXAMPLE
.\setup.ps1 -Url https://github.com/you/your-game -Labels studio,gpu -DryRun

.EXAMPLE
.\setup.ps1 -Provider gitlab -Url https://gitlab.com
#>
param(
	# GitHub: the repository (or organization) the runner serves, https://github.com/you/your-game.
	# GitLab: the instance, https://gitlab.com or your own GitLab's address.
	[Parameter(Mandatory = $true)] [string] $Url,
	# GitHub: a registration token, from the repository's Settings > Actions > Runners > New
	# self-hosted runner. GitLab: the runner's authentication token (glrt-...), from Settings >
	# CI/CD > Runners > New project runner. Better left out: the script then asks for it without
	# echoing, so it stays out of the history.
	[string] $Token = "",
	[ValidateSet("github", "gitlab")] [string] $Provider = "github",
	# GitHub only: labels a workflow selects the runner by, runs-on: [self-hosted, studio].
	# A GitLab runner's tags are set in GitLab when you create it: give it the tag studio there.
	[string] $Labels = "studio",
	# Default: C:\actions-runner for GitHub, C:\gitlab-runner for GitLab.
	[string] $RunnerFolder = "",
	[string] $TaskName = "Playthrough runner",
	[switch] $DryRun
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$gitlab = $Provider -eq "gitlab"
if (-not $RunnerFolder) {
	$RunnerFolder = if ($gitlab) { "C:\gitlab-runner" } else { "C:\actions-runner" }
}
# A trailing \ would escape the closing quote around the folder in the scheduled task's arguments.
if ($RunnerFolder.Length -gt 3) {
	$RunnerFolder = $RunnerFolder.TrimEnd("\", "/")
}
# Checked before anything changes. A GitLab URL is the instance itself, not a project.
# shortcut: a GitLab served under a path (https://host/gitlab) is refused; allow a path if anyone needs it.
if ($gitlab -and $Url -notmatch '^https://[^/\s]+/?$') {
	throw "-Url must be your GitLab's address, such as https://gitlab.com, not a project's: $Url"
}
if ($gitlab -and $PSBoundParameters.ContainsKey("Labels")) {
	Write-Host "-Labels does not apply to GitLab: give the runner the tag studio in GitLab, where you create it." -ForegroundColor Yellow
}

if (-not $Token) {
	$prompt = if ($gitlab) { "Runner authentication token (Settings > CI/CD > Runners > New project runner)" }
		else { "Registration token (Settings > Actions > Runners > New self-hosted runner)" }
	$secure = Read-Host -AsSecureString $prompt
	$Token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}
if ($gitlab) {
	# GitLab's newer tokens have dots in them.
	if ($Token -notmatch '^glrt-[A-Za-z0-9._-]+$') {
		throw "A runner authentication token is required: it starts with glrt-. Create the runner in GitLab (Settings > CI/CD > Runners > New project runner) to get one."
	}
} elseif ($Token -notmatch '^[A-Za-z0-9_-]+$') {
	throw "A registration token is required: letters and digits, as GitHub gives it"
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

$user = "$env:USERDOMAIN\$env:USERNAME"

Write-Step "Roblox Studio for $user"
$versions = Join-Path $env:LOCALAPPDATA "Roblox\Versions"
$studio = Get-ChildItem -Path $versions -Filter "RobloxStudioBeta.exe" -Recurse -ErrorAction SilentlyContinue |
	Sort-Object LastWriteTime -Descending |
	Select-Object -First 1
if (-not $studio) {
	throw "Roblox Studio is not installed for $user. Install it from https://create.roblox.com, sign in with the CI account, then run this again."
}
Write-Host "    found $($studio.FullName)"
Write-Host "    sign in to Studio with the CI account if you have not: Playthrough cannot check it"

Write-Step "Rokit"
if (Get-Command rokit -ErrorAction SilentlyContinue) {
	Write-Host "    already installed"
} else {
	Invoke-Change "download Rokit's latest release and run rokit self-install" {
		$zip = Join-Path $env:TEMP "rokit.zip"
		$folder = Join-Path $env:TEMP "rokit"
		Invoke-WebRequest -Uri (Get-LatestAsset "rojo-rbx/rokit" "windows-x86_64\.zip$") -OutFile $zip
		Expand-Archive -Path $zip -DestinationPath $folder -Force
		& (Join-Path $folder "rokit.exe") self-install
	}
}

# This user, SYSTEM and Administrators: the only accounts that may own or change the runner folder.
$trusted = @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, "S-1-5-18", "S-1-5-32-544")

# Folders under C:\ inherit Modify for every signed-in user, who could then replace what the
# scheduled task starts (run.cmd, gitlab-runner.exe) or read config.toml's runner token. So the
# folder is created locked, and an existing one is used only if it is locked the same way already.
Invoke-Change "limit $RunnerFolder to $user, SYSTEM and Administrators" {
	if (-not (Test-Path -LiteralPath $RunnerFolder)) {
		$acl = New-Object Security.AccessControl.DirectorySecurity
		$acl.SetAccessRuleProtection($true, $false)
		foreach ($sid in $trusted) {
			$acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule(
				(New-Object Security.Principal.SecurityIdentifier $sid), "FullControl",
				"ContainerInherit, ObjectInherit", "None", "Allow")))
		}
		# Does nothing if another account made the folder first: the check below catches that.
		[IO.Directory]::CreateDirectory($RunnerFolder, $acl) | Out-Null
	}
	# Only these three accounts can have put anything inside a folder that passes.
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
		throw "$RunnerFolder already exists and other accounts can change it. Delete it, or pass -RunnerFolder with a new folder, then run this again."
	}
}

$gitlabRunner = Join-Path $RunnerFolder "gitlab-runner.exe"
$gitlabConfig = Join-Path $RunnerFolder "config.toml"
$hooks = Join-Path $RunnerFolder "hooks"

Write-Step "Job hooks in $hooks"
# Copied into the locked folder, so the runner never runs a hook from a folder others can change.
Invoke-Change "copy job-started.ps1 and job-completed.ps1 there" {
	New-Item -ItemType Directory -Force -Path $hooks | Out-Null
	foreach ($name in "job-started.ps1", "job-completed.ps1") {
		Copy-Item -LiteralPath (Join-Path $PSScriptRoot "hooks\$name") -Destination (Join-Path $hooks $name) -Force
		# A downloaded copy carries the internet mark, which RemoteSigned refuses to run.
		Unblock-File -LiteralPath (Join-Path $hooks $name)
	}
}

if ($gitlab) {
	Write-Step "GitLab Runner in $RunnerFolder"
	if (Test-Path -LiteralPath $gitlabConfig) {
		Write-Host "    already registered; to register again, run gitlab-runner.exe unregister --all-runners --config config.toml there and delete config.toml"
		if (-not (Select-String -LiteralPath $gitlabConfig -Pattern "pre_build_script" -SimpleMatch -Quiet)) {
			Write-Host "    it has no job hooks: register it again as above to add them" -ForegroundColor Yellow
		}
	} else {
		Invoke-Change "download the latest GitLab Runner for Windows x64 and check its SHA-256" {
			$downloads = "https://gitlab-runner-downloads.s3.amazonaws.com/latest"
			$name = "gitlab-runner-windows-amd64.exe"
			# Straight into the locked folder, so nobody can swap the file between download and check.
			$partial = Join-Path $RunnerFolder "$name.download"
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
			Move-Item -LiteralPath $partial -Destination $gitlabRunner -Force
		}
		# The shell executor runs jobs as this user, in this session, in pwsh (PowerShell 7, GitLab's
		# default) when it is installed: Windows PowerShell 5.1 can fail a step when a tool writes to
		# stderr. Without pwsh, Windows PowerShell, which every Windows has.
		$shell = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
		# pre_build_script and post_build_script are commands run in the job's shell, which GitLab
		# Runner starts with -ExecutionPolicy Bypass. Single quotes: no double quote survives
		# Windows PowerShell's native argument passing.
		$started = "& '" + (Join-Path $hooks "job-started.ps1").Replace("'", "''") + "'"
		$completed = "& '" + (Join-Path $hooks "job-completed.ps1").Replace("'", "''") + "'"
		Invoke-Change "register it with $Url as $env:COMPUTERNAME, running jobs in $shell, with the job hooks" {
			# The token goes through the environment, which gitlab-runner reads --token from
			# (CI_SERVER_TOKEN), so it never shows in the process list.
			$env:CI_SERVER_TOKEN = $Token
			try {
				& $gitlabRunner register --non-interactive --config $gitlabConfig --url $Url --executor shell `
					--shell $shell --builds-dir (Join-Path $RunnerFolder "builds") `
					--cache-dir (Join-Path $RunnerFolder "cache") --description $env:COMPUTERNAME `
					--pre-build-script $started --post-build-script $completed
			} finally {
				Remove-Item Env:CI_SERVER_TOKEN -ErrorAction SilentlyContinue
			}
			if ($LASTEXITCODE -ne 0) {
				throw "gitlab-runner register failed with exit code $LASTEXITCODE"
			}
		}
	}
} else {
	Write-Step "GitHub Actions runner in $RunnerFolder"
	if (Test-Path (Join-Path $RunnerFolder ".runner")) {
		Write-Host "    already registered; to register again, run config.cmd remove there first"
	} else {
		Invoke-Change "download the latest runner for Windows x64" {
			New-Item -ItemType Directory -Force -Path $RunnerFolder | Out-Null
			$zip = Join-Path $env:TEMP "actions-runner.zip"
			Invoke-WebRequest -Uri (Get-LatestAsset "actions/runner" "^actions-runner-win-x64-[\d.]+\.zip$") -OutFile $zip
			Expand-Archive -Path $zip -DestinationPath $RunnerFolder -Force
		}
		# No --runasservice: the runner must run in this user's desktop session.
		Invoke-Change "register it with $Url, labelled $Labels" {
			Push-Location $RunnerFolder
			try {
				# The token goes through the environment, which config.cmd reads its options from too, so
				# it never shows in the process list.
				$env:ACTIONS_RUNNER_INPUT_TOKEN = $Token
				try {
					& .\config.cmd --unattended --url $Url --labels $Labels --name $env:COMPUTERNAME --work _work --replace
				} finally {
					Remove-Item Env:ACTIONS_RUNNER_INPUT_TOKEN -ErrorAction SilentlyContinue
				}
				if ($LASTEXITCODE -ne 0) {
					throw "config.cmd failed with exit code $LASTEXITCODE"
				}
			} finally {
				Pop-Location
			}
		}
	}

	# GitHub's runner runs a .ps1 hook with pwsh (or powershell) -command ". '<file>'", without
	# -ExecutionPolicy, so a policy that refuses local scripts would fail every job: check it first,
	# in a fresh process, without this one's -ExecutionPolicy.
	$hookShell = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
	$saved = $env:PSExecutionPolicyPreference
	Remove-Item Env:PSExecutionPolicyPreference -ErrorAction SilentlyContinue
	try {
		$policy = "$(& $hookShell -NoProfile -NonInteractive -Command Get-ExecutionPolicy)".Trim()
	} finally {
		if ($saved) {
			$env:PSExecutionPolicyPreference = $saved
		}
	}
	if (@("Restricted", "AllSigned") -contains $policy) {
		Write-Host "    $hookShell's execution policy for $user is $policy, so the runner could not run the job hooks: left out." -ForegroundColor Yellow
		Write-Host "    To add them: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned, then run this again." -ForegroundColor Yellow
	} else {
		Invoke-Change "have the runner run the job hooks (its .env file)" {
			$envFile = Join-Path $RunnerFolder ".env"
			$lines = @(if (Test-Path -LiteralPath $envFile) {
				Get-Content -LiteralPath $envFile | Where-Object { $_ -notmatch '^ACTIONS_RUNNER_HOOK_JOB_(STARTED|COMPLETED)=' }
			})
			$lines += "ACTIONS_RUNNER_HOOK_JOB_STARTED=" + (Join-Path $hooks "job-started.ps1")
			$lines += "ACTIONS_RUNNER_HOOK_JOB_COMPLETED=" + (Join-Path $hooks "job-completed.ps1")
			# UTF-8 without a byte order mark, which would become part of the first name.
			[IO.File]::WriteAllLines($envFile, [string[]] $lines)
		}
	}
}

Write-Step "Start the runner at log on"
Invoke-Change "add the scheduled task '$TaskName' for $user, and start it" {
	# gitlab-runner run, never gitlab-runner install: install makes a Windows service, in session 0.
	$action = if ($gitlab) {
		New-ScheduledTaskAction -Execute $gitlabRunner -WorkingDirectory $RunnerFolder `
			-Argument "run --config `"$gitlabConfig`" --working-directory `"$RunnerFolder`""
	} else {
		New-ScheduledTaskAction -Execute (Join-Path $RunnerFolder "run.cmd") -WorkingDirectory $RunnerFolder
	}
	$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
	$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
	$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries `
		-DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
	$running = (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue).State -eq "Running"
	Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal `
		-Settings $settings -Force | Out-Null
	Start-ScheduledTask -TaskName $TaskName
	if ($running) {
		Write-Host "    it was already running: restart it (sign out and in again) so it reads its new job hooks" -ForegroundColor Yellow
	}
}

Write-Step "Keep the session open"
Invoke-Change "turn off sleep and hibernation on mains power" {
	powercfg /change standby-timeout-ac 0
	powercfg /change hibernate-timeout-ac 0
}
Invoke-Change "turn off the screen saver and its lock for $user" {
	Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name ScreenSaveActive -Value "0"
	Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name ScreenSaverIsSecure -Value "0"
}

Write-Host ""
Write-Host "Done. Left to you:" -ForegroundColor Green
Write-Host "  - Automatic sign-in, so the session (and the runner) comes back after a reboot: docs/ci.md."
Write-Host "  - In the e2e job, a first step: playthrough doctor --runner"
if ($gitlab) {
	Write-Host "  - In GitLab, the runner has the tag studio (set where you created it), so the e2e job (tags: [studio]) runs on it."
}
Write-Host "  - Nobody uses this machine's mouse or keyboard while jobs run: tests move the real pointer."
