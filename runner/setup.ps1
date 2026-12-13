<#
.SYNOPSIS
Turns this Windows machine into a GitHub Actions runner for Playthrough's end-to-end specs.

.DESCRIPTION
Run it once, signed in as the Windows user the runner will run as (the one signed in to Roblox
Studio), in a PowerShell window opened with "Run as administrator". It:

  1. checks that Roblox Studio is installed for this user (install it and sign in first);
  2. installs Rokit for this user when it is missing;
  3. downloads the GitHub Actions runner into -RunnerFolder and registers it with -Url and
     -Token, labelled -Labels, NOT as a service: a service runs in session 0, where Studio has
     no desktop and hangs;
  4. adds a scheduled task that starts the runner whenever this user logs on, and starts it now;
  5. turns off sleep, hibernation and the screen saver's lock, so the session stays open.

Automatic sign-in after a reboot stores the password, so it is left to you: see docs/ci.md.
-DryRun prints every step without changing anything.

.EXAMPLE
.\setup.ps1 -Url https://github.com/you/your-game -Token AAAA...

.EXAMPLE
.\setup.ps1 -Url https://github.com/you/your-game -Token AAAA... -Labels studio,gpu -DryRun
#>
param(
	# The repository (or organization) the runner serves: https://github.com/you/your-game
	[Parameter(Mandatory = $true)] [string] $Url,
	# A registration token: the repository's Settings > Actions > Runners > New self-hosted runner.
	[Parameter(Mandatory = $true)] [string] $Token,
	# Labels a workflow selects the runner by: runs-on: [self-hosted, studio]
	[string] $Labels = "studio",
	[string] $RunnerFolder = "C:\actions-runner",
	[string] $TaskName = "Playthrough runner",
	[switch] $DryRun
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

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

# Refuses links and items another account owns: an owner can always open an item up again.
function Assert-Trusted([string] $Path, [switch] $Shallow) {
	$item = Get-Item -LiteralPath $Path -Force
	if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
		throw "$Path is a link or junction. Remove it, then run this again."
	}
	$owner = (Get-Acl -LiteralPath $Path).GetOwner([Security.Principal.SecurityIdentifier]).Value
	if ($trusted -notcontains $owner) {
		throw "$Path belongs to another account ($owner). Remove it, then run this again."
	}
	if ($item.PSIsContainer -and -not $Shallow) {
		Get-ChildItem -LiteralPath $Path -Force | ForEach-Object { Assert-Trusted $_.FullName }
	}
}

# Folders under C:\ inherit Modify for every signed-in user, who could then replace run.cmd.
Invoke-Change "limit $RunnerFolder to $user, SYSTEM and Administrators" {
	$acl = New-Object Security.AccessControl.DirectorySecurity
	$acl.SetAccessRuleProtection($true, $false)
	foreach ($sid in $trusted) {
		$acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule(
			(New-Object Security.Principal.SecurityIdentifier $sid), "FullControl",
			"ContainerInherit, ObjectInherit", "None", "Allow")))
	}
	# Sets $acl only on a folder it creates, and does nothing when the folder exists.
	[IO.Directory]::CreateDirectory($RunnerFolder, $acl) | Out-Null
	Assert-Trusted $RunnerFolder -Shallow
	(Get-Item -LiteralPath $RunnerFolder -Force).SetAccessControl($acl)
	# Locked now, so nothing inside can change during this check; a swapped folder fails it too.
	Assert-Trusted $RunnerFolder
	# Anything already inside takes only those three entries from the folder.
	if (Get-ChildItem -LiteralPath $RunnerFolder -Force) {
		icacls (Join-Path $RunnerFolder "*") /reset /T /C /Q | Out-Null
		if ($LASTEXITCODE -ne 0) {
			throw "icacls failed with exit code $LASTEXITCODE"
		}
	}
}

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
			& .\config.cmd --unattended --url $Url --token $Token --labels $Labels --name $env:COMPUTERNAME --work _work --replace
			if ($LASTEXITCODE -ne 0) {
				throw "config.cmd failed with exit code $LASTEXITCODE"
			}
		} finally {
			Pop-Location
		}
	}
}

Write-Step "Start the runner at log on"
Invoke-Change "add the scheduled task '$TaskName' for $user, and start it" {
	$action = New-ScheduledTaskAction -Execute (Join-Path $RunnerFolder "run.cmd") -WorkingDirectory $RunnerFolder
	$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
	$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
	$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries `
		-DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
	Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal `
		-Settings $settings -Force | Out-Null
	Start-ScheduledTask -TaskName $TaskName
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
Write-Host "  - In the e2e workflow, a first step: playthrough doctor --runner"
Write-Host "  - Nobody uses this machine's mouse or keyboard while jobs run: tests move the real pointer."
