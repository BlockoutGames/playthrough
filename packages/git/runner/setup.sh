#!/usr/bin/env bash
# Turns this Mac into a GitHub Actions or GitLab CI runner for Playthrough's end-to-end specs.
#
# Run it once, signed in to this Mac's desktop as the user the runner will run as (the one
# signed in to Roblox Studio), from Terminal in that session. It needs no admin rights and
# never uses sudo. It:
#
#   1. checks that Roblox Studio is installed in /Applications (install it and sign in first);
#   2. installs Rokit for this user when it is missing;
#   3. downloads the runner into --runner-folder (GitHub's runner, or GitLab Runner with
#      --provider gitlab) and registers it with --url and --token, NOT as a launch daemon: a
#      daemon runs outside the desktop session, where Studio cannot open its windows;
#   4. adds a LaunchAgent, --task-name, that starts the runner whenever this user logs in, under
#      caffeinate so the Mac stays awake while it runs, and starts it now;
#   5. prints the power and lock settings to change by hand: it does not change them itself;
#   6. copies the job hooks (hooks/job-started.sh and job-completed.sh) into --runner-folder and
#      has the runner run them around each job: they close a Studio a crashed job left open.
#
# Automatic login after a restart stores the password, so it is left to you: see docs/ci.md.
# --dry-run prints every step without changing anything.
#
# Options:
#   --provider <name>       github or gitlab. Default: github
#   --url <url>             GitHub: the repository (or organization) the runner serves. GitLab:
#                           the instance, such as https://gitlab.com. Required.
#   --token <token>         GitHub: a registration token, from the repository's Settings > Actions
#                           > Runners > New self-hosted runner. GitLab: the runner's authentication
#                           token (glrt-...), from Settings > CI/CD > Runners > New project runner.
#                           Better left out: the script then reads it from
#                           PLAYTHROUGH_RUNNER_TOKEN, or asks for it without echoing, so it stays
#                           out of your shell history.
#   --labels <a,b>          GitHub only: labels a workflow selects the runner by. Default: studio
#                           (a GitLab runner's tags are set in GitLab when you create it)
#   --runner-folder <path>  Where the runner goes. Default: ~/actions-runner, or ~/gitlab-runner
#   --task-name <label>     The LaunchAgent's label. Default: com.playthrough.runner
#   --dry-run               Print every step without changing anything.
#
# Examples:
#   bash setup.sh --url https://github.com/you/your-game
#   bash setup.sh --url https://github.com/you/your-game --labels studio,gpu --dry-run
#   bash setup.sh --provider gitlab --url https://gitlab.com

set -euo pipefail

provider="github"
url=""
token=""
# Labels a workflow selects the runner by: runs-on: [self-hosted, studio]
labels="studio"
labels_given=0
runner_folder=""
task_name="com.playthrough.runner"
dry_run=0

fail() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

step() {
	printf '==> %s\n' "$*"
}

note() {
	printf '    %s\n' "$*"
}

# Runs the command after the description, or with --dry-run only says what it would do.
change() {
	local description=$1
	shift
	if [ "$dry_run" = 1 ]; then
		note "would $description"
	else
		note "$description"
		"$@"
	fi
}

# The download URL of the newest release asset of a GitHub repository whose URL matches $2.
latest_asset() {
	local release found
	release=$(curl -fsSL -H "User-Agent: playthrough-runner-setup" "https://api.github.com/repos/$1/releases/latest") ||
		fail "could not read the latest release of $1 from GitHub"
	found=$(printf '%s\n' "$release" | grep -o '"browser_download_url": *"[^"]*"' |
		sed 's/^.*"\(https:[^"]*\)"$/\1/' | grep -E "$2" | head -n 1) || true
	[ -n "$found" ] || fail "no release asset of $1 matches $2"
	printf '%s\n' "$found"
}

while [ $# -gt 0 ]; do
	case $1 in
		--provider | --url | --token | --labels | --runner-folder | --task-name)
			[ $# -ge 2 ] || fail "$1 needs a value"
			case $1 in
				--provider) provider=$2 ;;
				--url) url=$2 ;;
				--token) token=$2 ;;
				--labels)
					labels=$2
					labels_given=1
					;;
				--runner-folder) runner_folder=$2 ;;
				--task-name) task_name=$2 ;;
			esac
			shift 2
			;;
		--dry-run)
			dry_run=1
			shift
			;;
		-h | --help)
			sed -n '2,/^$/p' "$0" | sed 's/^#//; s/^ //'
			exit 0
			;;
		*) fail "unknown option $1 (see --help)" ;;
	esac
done

# Checked here, before anything changes, so a bad value never leaves a half-made runner.
case $provider in
	github)
		url_pattern='^https://[^/[:space:]]+/[^/[:space:]]+(/[^/[:space:]]+)?/?$'
		url_example=https://github.com/you/your-game
		token_pattern='^[A-Za-z0-9_-]+$'
		token_rule="letters and digits only, as GitHub gives it"
		token_prompt="Registration token (Settings > Actions > Runners > New self-hosted runner): "
		runner_folder=${runner_folder:-$HOME/actions-runner}
		;;
	gitlab)
		# A GitLab URL is the instance itself, not a project.
		# shortcut: a GitLab served under a path (https://host/gitlab) is refused; allow a path if anyone needs it.
		url_pattern='^https://[^/[:space:]]+/?$'
		url_example=https://gitlab.com
		# GitLab's newer tokens have dots in them.
		token_pattern='^glrt-[A-Za-z0-9._-]+$'
		token_rule="the runner's authentication token, which starts with glrt-: create the runner in GitLab (Settings > CI/CD > Runners > New project runner) to get one"
		token_prompt="Runner authentication token (Settings > CI/CD > Runners > New project runner): "
		runner_folder=${runner_folder:-$HOME/gitlab-runner}
		[ "$labels_given" = 0 ] ||
			note "--labels does not apply to GitLab: give the runner the tag studio in GitLab, where you create it"
		;;
	*) fail "--provider must be github or gitlab, not $provider" ;;
esac
labels_pattern='^[A-Za-z0-9._-]+(,[A-Za-z0-9._-]+)*$'
name_pattern='^[A-Za-z0-9._-]+$'
[ -n "$url" ] || fail "--url is required: $url_example"
token=${token:-${PLAYTHROUGH_RUNNER_TOKEN:-}}
if [ -z "$token" ] && [ -t 0 ]; then
	read -rsp "$token_prompt" token
	echo
fi
[ -n "$token" ] || fail "a token is required: set PLAYTHROUGH_RUNNER_TOKEN, or run this in a terminal to be asked for it"
[[ $url =~ $url_pattern ]] || fail "--url must look like $url_example, not $url"
[[ $token =~ $token_pattern ]] || fail "--token must be $token_rule"
[[ $labels =~ $labels_pattern ]] || fail "--labels must be names separated by commas, such as studio,gpu"
[[ $task_name =~ $name_pattern ]] || fail "--task-name must be letters, digits, dots, dashes or underscores, such as com.playthrough.runner"
while [ "$runner_folder" != "/" ] && [ "${runner_folder%/}" != "$runner_folder" ]; do
	runner_folder=${runner_folder%/}
done
case $runner_folder in
	/*) ;;
	*) fail "--runner-folder must be a full path, such as $HOME/$provider-runner" ;;
esac
# The folder goes into the LaunchAgent's XML as is, and in single quotes into GitLab's hook commands.
case $runner_folder in
	*[\&\<\']*) fail "--runner-folder must not contain &, < or '" ;;
esac

[ "$(uname -s)" = Darwin ] || fail "this script is for macOS; on Windows, run setup.ps1"
uid=$(id -u)
user=$(id -un)
[ "$uid" != 0 ] || fail "run this as the user the runner will run as, without sudo: a runner run as root has no desktop session"
# Studio needs the desktop: the LaunchAgent can only load into the session of the user at the screen.
console_user=$(stat -f %Su /dev/console)
[ "$console_user" = "$user" ] ||
	fail "$user is not signed in at this Mac's screen ($console_user is). Sign in to the desktop as $user and run this from Terminal there."

# Apple silicon reports x86_64 under Rosetta, so ask the hardware, not uname -m.
if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then
	runner_arch=arm64
	gitlab_arch=arm64
	rokit_arch=aarch64
else
	runner_arch=x64
	gitlab_arch=amd64
	rokit_arch=x86_64
fi
runner_name=$(scutil --get LocalHostName 2>/dev/null || hostname -s)
plist="$HOME/Library/LaunchAgents/$task_name.plist"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

step "Roblox Studio for $user"
studio=""
for candidate in /Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio /Applications/RobloxStudio.app/Contents/MacOS/RobloxStudioBeta; do
	if [ -x "$candidate" ]; then
		studio=$candidate
		break
	fi
done
[ -n "$studio" ] ||
	fail "Roblox Studio is not installed in /Applications. Install it from https://create.roblox.com, sign in with the CI account, then run this again."
note "found $studio"
note "sign in to Studio with the CI account if you have not: Playthrough cannot check it"

install_rokit() {
	local asset
	asset=$(latest_asset rojo-rbx/rokit "macos-$rokit_arch[.]zip\$")
	curl -fsSL -o "$tmp/rokit.zip" "$asset"
	unzip -q -o "$tmp/rokit.zip" -d "$tmp/rokit"
	"$tmp/rokit/rokit" self-install
}

step "Rokit"
if command -v rokit >/dev/null 2>&1 || [ -x "$HOME/.rokit/bin/rokit" ]; then
	note "already installed"
else
	change "download Rokit's latest release and run rokit self-install" install_rokit
fi
# launchd starts the runner with a bare PATH. GitHub's config.sh saves this PATH in the runner's
# .path, and GitLab's register writes it to config.toml (--env), so jobs get it and find rokit and
# the tools it installs.
case ":$PATH:" in
	*":$HOME/.rokit/bin:"*) ;;
	*) PATH="$HOME/.rokit/bin:$PATH" ;;
esac
export PATH

create_runner_folder() {
	(umask 077 && mkdir -p -- "$runner_folder") ||
		fail "could not create $runner_folder. Pass --runner-folder with a folder $user can create (the default is ~/$provider-runner); this script does not use sudo."
}

# Only this user (and root) can have put anything inside a folder that passes, so nobody else
# can change what the LaunchAgent starts (run.sh, gitlab-runner) or read config.toml's token.
# The folder is never repaired: an open one is refused, because someone may already have changed
# what is in it.
# Each folder above it too: another account that can rename entries in a parent could swap the
# runner folder for its own. A parent passes when it is owned by this user or root and nobody else
# can write to it, or it is sticky (like /tmp, where only an entry's owner may rename it).
check_parents() {
	local dir parent_owner parent_mode
	dir=$(dirname -- "$runner_folder")
	while :; do
		if [ -L "$dir" ]; then
			echo "the folder above it, $dir, is a symbolic link"
			return
		fi
		parent_owner=$(stat -f %u "$dir")
		parent_mode=$(stat -f %Lp "$dir")
		if [ "$parent_owner" != "$uid" ] && [ "$parent_owner" != 0 ]; then
			echo "the folder above it, $dir, belongs to $(stat -f %Su "$dir")"
			return
		fi
		if [ $((8#$parent_mode & 8#022)) -ne 0 ] && [ $((8#$parent_mode & 8#1000)) -eq 0 ]; then
			echo "other accounts can write to the folder above it, $dir (mode $parent_mode)"
			return
		fi
		# Any entry that lets another account do more than read: deny entries are fine (macOS gives
		# every home folder "group:everyone deny delete"), and so is anything for this user.
		# Fails closed: an allow entry that does not read exactly as expected is refused too.
		if ls -led "$dir" | tail -n +2 | awk -v me="user:$user" '
			/allow/ {
				if ($0 !~ /^ *[0-9]+: (user|group):[^ ]+ (inherited )?allow [a-z_,]+$/) { bad = 1; next }
				if ($2 == me) next
				n = split($NF, rights, ",")
				for (i = 1; i <= n; i++) {
					if (rights[i] !~ /^(read|list|search|execute|readattr|readextattr|readsecurity|file_inherit|directory_inherit|limit_inherit|only_inherit)$/) { bad = 1 }
				}
			}
			END { exit bad ? 0 : 1 }'; then
			echo "the folder above it, $dir, has an access control entry that lets others change it (ls -led shows it)"
			return
		fi
		[ "$dir" = / ] && return
		dir=$(dirname -- "$dir")
	done
}

check_runner_folder() {
	local why="" owner mode
	if [ -L "$runner_folder" ]; then
		why="it is a symbolic link"
	elif [ ! -d "$runner_folder" ]; then
		why="it is not a folder"
	else
		owner=$(stat -f %u "$runner_folder")
		mode=$(stat -f %Lp "$runner_folder")
		if [ "$owner" != "$uid" ] && [ "$owner" != 0 ]; then
			why="it belongs to $(stat -f %Su "$runner_folder"), not $user"
		elif [ $((8#$mode & 8#077)) -ne 0 ]; then
			why="its mode is $mode, so other accounts have access (it must be 700)"
		elif [ -n "$(ls -led "$runner_folder" | tail -n +2)" ]; then
			why="it has access control entries (ls -led shows them)"
		else
			why=$(check_parents)
		fi
	fi
	[ -z "$why" ] ||
		fail "$runner_folder cannot be used: $why. Delete it, or pass --runner-folder with a new folder, then run this again."
	note "$runner_folder is open only to $user"
}

step "Runner folder $runner_folder"
if [ -e "$runner_folder" ] || [ -L "$runner_folder" ]; then
	check_runner_folder
else
	change "create $runner_folder, open only to $user (mode 700)" create_runner_folder
	# Also catches another account making the folder first.
	if [ "$dry_run" != 1 ]; then
		check_runner_folder
	fi
fi

hooks="$runner_folder/hooks"

copy_hooks() {
	local name
	mkdir -p -- "$hooks"
	for name in job-started.sh job-completed.sh; do
		cp -f -- "$(dirname -- "$0")/hooks/$name" "$hooks/$name"
		chmod 700 "$hooks/$name"
	done
}

step "Job hooks in $hooks"
# Copied into the runner folder, open only to this user, so the runner never runs a hook from a
# folder others can change.
change "copy job-started.sh and job-completed.sh there" copy_hooks

# GitHub's runner reads the hooks from its .env file when it starts.
wire_github_hooks() {
	local env="$runner_folder/.env"
	{
		if [ -f "$env" ]; then
			grep -Ev '^ACTIONS_RUNNER_HOOK_JOB_(STARTED|COMPLETED)=' "$env" || true
		fi
		printf 'ACTIONS_RUNNER_HOOK_JOB_STARTED=%s\n' "$hooks/job-started.sh"
		printf 'ACTIONS_RUNNER_HOOK_JOB_COMPLETED=%s\n' "$hooks/job-completed.sh"
	} >"$env.new"
	mv -f "$env.new" "$env"
}

install_runner() {
	local asset
	asset=$(latest_asset actions/runner "/actions-runner-osx-$runner_arch-[0-9.]+[.]tar[.]gz\$")
	curl -fsSL -o "$tmp/actions-runner.tar.gz" "$asset"
	tar -xzf "$tmp/actions-runner.tar.gz" -C "$runner_folder"
}

register_runner() {
	# The token goes through the environment, which config.sh reads its options from too, so it
	# never shows in the process list.
	(cd "$runner_folder" && ACTIONS_RUNNER_INPUT_TOKEN="$token" ./config.sh --unattended --url "$url" \
		--labels "$labels" --name "$runner_name" --work _work --replace) ||
		fail "config.sh failed; its output above says why"
}

install_gitlab_runner() {
	local downloads=https://gitlab-runner-downloads.s3.amazonaws.com/latest
	local name="gitlab-runner-darwin-$gitlab_arch" expected actual
	# Straight into the runner folder, open only to this user, so nobody can swap the file
	# between download and check.
	curl -fsSL -o "$runner_folder/gitlab-runner.download" "$downloads/binaries/$name"
	# release.sha256 lists "<sha256>  binaries/<name>" for every build of the release.
	expected=$(curl -fsSL "$downloads/release.sha256" |
		awk -v want="binaries/$name" '{ sub(/^\*/, "", $2) } NF == 2 && $2 == want { print $1 }')
	actual=$(shasum -a 256 "$runner_folder/gitlab-runner.download" | awk '{ print $1 }')
	if [ -z "$expected" ] || [ "$actual" != "$expected" ]; then
		rm -f "$runner_folder/gitlab-runner.download"
		fail "the downloaded $name does not match GitLab's release.sha256 (a new release may have landed mid-download: run this again)"
	fi
	chmod 700 "$runner_folder/gitlab-runner.download"
	mv -f "$runner_folder/gitlab-runner.download" "$runner_folder/gitlab-runner"
}

register_gitlab_runner() {
	# The token goes through the environment, which gitlab-runner reads --token from
	# (CI_SERVER_TOKEN), so it never shows in the process list. The shell executor runs jobs as
	# this user, in this session, with bash. pre_build_script and post_build_script are commands run
	# in the job's shell.
	CI_SERVER_TOKEN="$token" "$runner_folder/gitlab-runner" register --non-interactive \
		--config "$runner_folder/config.toml" --url "$url" --executor shell --shell bash \
		--builds-dir "$runner_folder/builds" --cache-dir "$runner_folder/cache" \
		--description "$runner_name" --env "PATH=$PATH" \
		--pre-build-script "bash '$hooks/job-started.sh'" \
		--post-build-script "bash '$hooks/job-completed.sh'" ||
		fail "gitlab-runner register failed; its output above says why"
}

if [ "$provider" = gitlab ]; then
	step "GitLab Runner in $runner_folder"
	if [ -f "$runner_folder/config.toml" ]; then
		note "already registered; to register again, run ./gitlab-runner unregister --all-runners --config config.toml there and delete config.toml"
		grep -q pre_build_script "$runner_folder/config.toml" ||
			note "it has no job hooks: register it again as above to add them"
	else
		change "download the latest GitLab Runner for macOS $gitlab_arch and check its SHA-256" install_gitlab_runner
		# Not gitlab-runner install: that makes a launch daemon. The LaunchAgent below runs it.
		change "register it with $url as $runner_name, with the job hooks" register_gitlab_runner
	fi
	program=("$runner_folder/gitlab-runner" run --config "$runner_folder/config.toml" --working-directory "$runner_folder")
else
	step "GitHub Actions runner in $runner_folder"
	if [ -f "$runner_folder/.runner" ]; then
		note "already registered; to register again, run ./config.sh remove there first"
	else
		change "download the latest runner for macOS $runner_arch" install_runner
		# Not ./svc.sh install: the LaunchAgent below starts it, wrapped in caffeinate.
		change "register it with $url as $runner_name, labelled $labels" register_runner
	fi
	change "have the runner run the job hooks (its .env file)" wire_github_hooks
	program=("$runner_folder/run.sh")
fi

# A LaunchAgent, not a LaunchDaemon: only an agent runs in the user's desktop (Aqua) session.
# caffeinate keeps the Mac and its display awake for as long as the runner runs
# (-s holds only on mains power). KeepAlive starts the runner again if it stops, once a minute.
load_agent() {
	local tries=0 argument arguments=""
	for argument in "${program[@]}"; do
		arguments+="		<string>$argument</string>"$'\n'
	done
	mkdir -p "$HOME/Library/LaunchAgents"
	cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$task_name</string>
	<key>ProgramArguments</key>
	<array>
		<string>/usr/bin/caffeinate</string>
		<string>-dis</string>
$arguments	</array>
	<key>WorkingDirectory</key>
	<string>$runner_folder</string>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ThrottleInterval</key>
	<integer>60</integer>
	<key>StandardOutPath</key>
	<string>$runner_folder/launchd.log</string>
	<key>StandardErrorPath</key>
	<string>$runner_folder/launchd.log</string>
</dict>
</plist>
EOF
	plutil -lint -s "$plist" || fail "$plist is not a valid property list"
	# Unload an older copy first; bootout returns before the job is gone, so wait for it.
	launchctl bootout "gui/$uid/$task_name" 2>/dev/null || true
	while launchctl print "gui/$uid/$task_name" >/dev/null 2>&1 && [ "$tries" -lt 10 ]; do
		sleep 1
		tries=$((tries + 1))
	done
	launchctl enable "gui/$uid/$task_name"
	launchctl bootstrap "gui/$uid" "$plist" || fail "launchctl could not load $plist"
}

step "Start the runner at log in"
change "add the LaunchAgent $task_name for $user ($plist), and start it" load_agent

step "Keep the session open"
note "the runner runs under caffeinate -dis: no idle sleep and no display sleep while it runs"
note "this script does not change power or lock settings; set these yourself:"
note "  sudo pmset -c sleep 0 displaysleep 0   (never sleep on mains power, even before the runner starts)"
note "  sudo pmset -a autorestart 1            (start up again after a power failure)"
note "  System Settings > Lock Screen: Start Screen Saver when inactive: Never"
note "  System Settings > Lock Screen: Require password after screen saver begins or display is turned off: Never"

printf '\n%s\n' "Done. Left to you:"
printf '%s\n' "  - Automatic login, so the session (and the runner) comes back after a restart: docs/ci.md."
printf '%s\n' "  - In the e2e job, a first step: playthrough doctor --runner"
if [ "$provider" = gitlab ]; then
	printf '%s\n' "  - In GitLab, the runner has the tag studio (set where you created it), so the e2e job (tags: [studio]) runs on it."
fi
printf '%s\n' "  - Nobody uses this Mac's mouse or keyboard while jobs run: tests move the real pointer."
printf '%s\n' "  - Watch the first job: if macOS asks to allow Roblox Studio anything, allow it, as nobody will be there to answer later."
printf '%s\n' "  - The runner's output is in $runner_folder/launchd.log; to stop it: launchctl bootout gui/$uid/$task_name"
