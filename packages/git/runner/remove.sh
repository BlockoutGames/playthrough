#!/usr/bin/env bash
# Removes a runner setup.sh made: unregisters it, removes its LaunchAgent and, with --force, its
# folder.
#
# Run it as the runner's user, from Terminal in that user's desktop session, without sudo. It:
#
#   1. stops and removes the LaunchAgent --task-name (a running job ends);
#   2. unregisters the runner: GitHub's with a removal token, GitLab's with gitlab-runner
#      unregister, which needs no token;
#   3. with --force, deletes --runner-folder, only when it holds a runner: .runner and run.sh for
#      GitHub, config.toml and gitlab-runner for GitLab. Any other folder is refused.
#
# --dry-run prints every step without changing anything.
#
# Options:
#   --provider <name>       github or gitlab. Default: github
#   --token <token>         GitHub only: a removal token, from the repository's Settings > Actions
#                           > Runners > the runner > Remove. Better left out: the script then reads
#                           it from PLAYTHROUGH_RUNNER_TOKEN, or asks for it without echoing.
#   --runner-folder <path>  Default: ~/actions-runner, or ~/gitlab-runner
#   --task-name <label>     The LaunchAgent's label. Default: com.playthrough.runner
#   --force                 Also delete --runner-folder.
#   --dry-run               Print every step without changing anything.
#
# Examples:
#   bash remove.sh
#   bash remove.sh --provider gitlab --force

set -euo pipefail

provider="github"
token=""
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

while [ $# -gt 0 ]; do
	case $1 in
		--provider | --token | --runner-folder | --task-name)
			[ $# -ge 2 ] || fail "$1 needs a value"
			case $1 in
				--provider) provider=$2 ;;
				--token) token=$2 ;;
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
		runner_folder=${runner_folder:-$HOME/actions-runner}
		marker=.runner
		program=run.sh
		elsewhere="in GitHub (Settings > Actions > Runners)"
		;;
	gitlab)
		runner_folder=${runner_folder:-$HOME/gitlab-runner}
		marker=config.toml
		program=gitlab-runner
		elsewhere="in GitLab (Settings > CI/CD > Runners)"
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

[ "$(uname -s)" = Darwin ] || fail "this script is for macOS; on Windows, run remove.ps1"
uid=$(id -u)
user=$(id -un)
[ "$uid" != 0 ] || fail "run this as the runner's user, without sudo"
plist="$HOME/Library/LaunchAgents/$task_name.plist"

# Decided before anything changes: unregistering deletes .runner.
exists=0
is_runner=0
if [ -d "$runner_folder" ] && [ ! -L "$runner_folder" ]; then
	exists=1
	[ -f "$runner_folder/$marker" ] && [ -f "$runner_folder/$program" ] && is_runner=1
elif [ -e "$runner_folder" ] || [ -L "$runner_folder" ]; then
	exists=1
fi
if [ "$force" = 1 ] && [ "$exists" = 1 ] && [ "$is_runner" = 0 ]; then
	fail "$runner_folder does not look like a runner folder (it needs $marker and $program, and must not be a symbolic link), so --force will not delete it. Check --runner-folder and --provider."
fi

# The same rule as setup.sh: this script runs the runner's own programs (config.sh,
# gitlab-runner), so only from a folder no other account can have changed.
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

# Why other accounts could have changed the runner folder, or nothing when only this user can.
folder_problem() {
	local owner mode
	owner=$(stat -f %u "$runner_folder")
	mode=$(stat -f %Lp "$runner_folder")
	if [ "$owner" != "$uid" ] && [ "$owner" != 0 ]; then
		echo "it belongs to $(stat -f %Su "$runner_folder"), not $user"
	elif [ $((8#$mode & 8#077)) -ne 0 ]; then
		echo "its mode is $mode, so other accounts have access"
	elif [ -n "$(ls -led "$runner_folder" | tail -n +2)" ]; then
		echo "it has access control entries"
	else
		check_parents
	fi
}

if [ -z "$token" ]; then
	token=${PLAYTHROUGH_RUNNER_TOKEN:-}
fi
problem=""
if [ "$is_runner" = 1 ]; then
	problem=$(folder_problem)
	if [ -z "$problem" ] && [ "$provider" = github ]; then
		if [ -z "$token" ] && [ -t 0 ]; then
			read -rsp "Removal token (Settings > Actions > Runners > the runner > Remove): " token
			echo
		fi
		[ -n "$token" ] || fail "a removal token is required: set PLAYTHROUGH_RUNNER_TOKEN, or run this in a terminal to be asked for it"
		[[ $token =~ ^[A-Za-z0-9_-]+$ ]] || fail "--token must be letters and digits only, as GitHub gives it"
	fi
fi

stop_agent() {
	local tries=0
	launchctl bootout "gui/$uid/$task_name" 2>/dev/null || true
	# bootout returns before the job is gone, so wait for it.
	while launchctl print "gui/$uid/$task_name" >/dev/null 2>&1 && [ "$tries" -lt 10 ]; do
		sleep 1
		tries=$((tries + 1))
	done
	rm -f -- "$plist"
}

step "Stop the runner"
if [ -f "$plist" ] || launchctl print "gui/$uid/$task_name" >/dev/null 2>&1; then
	change "stop and remove the LaunchAgent $task_name ($plist)" stop_agent
else
	note "no LaunchAgent $task_name"
fi

unregister_github() {
	# The token goes through the environment, as in setup.sh, so it never shows in the process list.
	(cd "$runner_folder" && ACTIONS_RUNNER_INPUT_TOKEN="$token" ./config.sh remove --unattended) ||
		note "config.sh remove failed: remove the runner $elsewhere"
}

unregister_gitlab() {
	"$runner_folder/gitlab-runner" unregister --all-runners --config "$runner_folder/config.toml" ||
		note "gitlab-runner unregister failed: remove the runner $elsewhere"
}

step "Unregister the runner"
if [ "$exists" = 0 ]; then
	note "$runner_folder does not exist; if the runner is still listed $elsewhere, remove it there"
elif [ "$is_runner" = 0 ]; then
	note "$runner_folder does not look like a runner folder: nothing to unregister"
elif [ -n "$problem" ]; then
	note "this script will not run programs from $runner_folder ($problem): remove the runner $elsewhere"
elif [ "$provider" = gitlab ]; then
	change "unregister it from GitLab (gitlab-runner unregister --all-runners)" unregister_gitlab
else
	change "unregister it from GitHub (config.sh remove)" unregister_github
fi

step "Runner folder $runner_folder"
if [ "$exists" = 0 ]; then
	note "already gone"
elif [ "$force" = 0 ]; then
	note "kept; pass --force to delete it"
else
	# rm does not follow symbolic links inside it.
	change "delete $runner_folder" rm -rf -- "$runner_folder"
fi

printf '\n%s\n' "Done. Power and lock settings are as you left them; automatic login too."
