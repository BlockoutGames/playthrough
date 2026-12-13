#!/usr/bin/env bash
# Updates the runner setup.sh installed to the latest release.
#
# Run it as the runner's user, from Terminal in that user's desktop session, without sudo.
#
# GitLab Runner: downloads the latest gitlab-runner into --runner-folder, checks it against
# GitLab's release.sha256 as setup.sh does, and when it differs from the one installed, stops the
# LaunchAgent (a running job ends), replaces it and starts the LaunchAgent again.
#
# GitHub's runner updates itself when GitHub releases a new version, so there is nothing to do;
# --force downloads it again anyway, over the one installed, keeping its registration.
#
# To update the job hooks, run setup.sh again. --dry-run prints every step without changing
# anything.
#
# Options:
#   --provider <name>       github or gitlab. Default: github
#   --runner-folder <path>  Default: ~/actions-runner, or ~/gitlab-runner
#   --task-name <label>     The LaunchAgent's label. Default: com.playthrough.runner
#   --force                 GitHub only: download the runner again, though it updates itself.
#   --dry-run               Print every step without changing anything.
#
# Examples:
#   bash update.sh --provider gitlab

set -euo pipefail

provider="github"
runner_folder=""
task_name="com.playthrough.runner"
force=0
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
		--provider | --runner-folder | --task-name)
			[ $# -ge 2 ] || fail "$1 needs a value"
			case $1 in
				--provider) provider=$2 ;;
				--runner-folder) runner_folder=$2 ;;
				--task-name) task_name=$2 ;;
			esac
			shift 2
			;;
		--force)
			force=1
			shift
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

case $provider in
	github)
		if [ "$force" = 0 ]; then
			echo "GitHub's runner updates itself when GitHub releases a new version: nothing to do. Pass --force to download it again anyway."
			exit 0
		fi
		runner_folder=${runner_folder:-$HOME/actions-runner}
		marker=.runner
		program=run.sh
		;;
	gitlab)
		runner_folder=${runner_folder:-$HOME/gitlab-runner}
		marker=config.toml
		program=gitlab-runner
		;;
	*) fail "--provider must be github or gitlab, not $provider" ;;
esac
[[ $task_name =~ ^[A-Za-z0-9._-]+$ ]] || fail "--task-name must be letters, digits, dots, dashes or underscores, such as com.playthrough.runner"
while [ "$runner_folder" != "/" ] && [ "${runner_folder%/}" != "$runner_folder" ]; do
	runner_folder=${runner_folder%/}
done
case $runner_folder in
	/*) ;;
	*) fail "--runner-folder must be a full path, such as $HOME/$provider-runner" ;;
esac

[ "$(uname -s)" = Darwin ] || fail "this script is for macOS; on Windows, run update.ps1"
uid=$(id -u)
user=$(id -un)
[ "$uid" != 0 ] || fail "run this as the runner's user, without sudo"
plist="$HOME/Library/LaunchAgents/$task_name.plist"
if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then
	runner_arch=arm64
	gitlab_arch=arm64
else
	runner_arch=x64
	gitlab_arch=amd64
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The same rule as setup.sh: the new runner goes where the LaunchAgent starts it, so only into a
# folder no other account can have changed.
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

step "Runner folder $runner_folder"
if [ -L "$runner_folder" ] || [ ! -d "$runner_folder" ] || [ ! -f "$runner_folder/$marker" ] || [ ! -f "$runner_folder/$program" ]; then
	fail "$runner_folder holds no registered runner ($marker and $program). Check --runner-folder and --provider, or run setup.sh."
fi
owner=$(stat -f %u "$runner_folder")
mode=$(stat -f %Lp "$runner_folder")
why=""
if [ "$owner" != "$uid" ] && [ "$owner" != 0 ]; then
	why="it belongs to $(stat -f %Su "$runner_folder"), not $user"
elif [ $((8#$mode & 8#077)) -ne 0 ]; then
	why="its mode is $mode, so other accounts have access"
elif [ -n "$(ls -led "$runner_folder" | tail -n +2)" ]; then
	why="it has access control entries"
else
	why=$(check_parents)
fi
[ -z "$why" ] || fail "this script will not update $runner_folder: $why. Run remove.sh, then setup.sh with a new folder."
note "$runner_folder is open only to $user"

stop_agent() {
	local tries=0
	launchctl bootout "gui/$uid/$task_name" 2>/dev/null || true
	# bootout returns before the job is gone, so wait for it.
	while launchctl print "gui/$uid/$task_name" >/dev/null 2>&1 && [ "$tries" -lt 10 ]; do
		sleep 1
		tries=$((tries + 1))
	done
}

start_agent() {
	[ -f "$plist" ] || fail "$plist is missing: run setup.sh to add it"
	launchctl bootstrap "gui/$uid" "$plist" || fail "launchctl could not load $plist"
}

download_gitlab_runner() {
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
}

replace_gitlab_runner() {
	mv -f "$runner_folder/gitlab-runner.download" "$runner_folder/gitlab-runner"
}

download_runner() {
	local asset
	asset=$(latest_asset actions/runner "/actions-runner-osx-$runner_arch-[0-9.]+[.]tar[.]gz\$")
	curl -fsSL -o "$tmp/actions-runner.tar.gz" "$asset"
	tar -xzf "$tmp/actions-runner.tar.gz" -C "$runner_folder"
}

if [ "$provider" = gitlab ]; then
	step "GitLab Runner"
	change "download the latest GitLab Runner for macOS $gitlab_arch and check its SHA-256" download_gitlab_runner
	if [ "$dry_run" = 0 ] && cmp -s "$runner_folder/gitlab-runner.download" "$runner_folder/gitlab-runner"; then
		rm -f "$runner_folder/gitlab-runner.download"
		note "already the latest: nothing to do"
		exit 0
	fi
	change "stop the LaunchAgent $task_name (a running job ends)" stop_agent
	change "replace gitlab-runner" replace_gitlab_runner
else
	step "GitHub Actions runner"
	change "stop the LaunchAgent $task_name (a running job ends)" stop_agent
	change "download the latest runner for macOS $runner_arch over the one in $runner_folder" download_runner
fi
change "start the LaunchAgent $task_name" start_agent

printf '\n%s\n' "Done."
