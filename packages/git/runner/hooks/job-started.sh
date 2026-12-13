#!/bin/sh
# Playthrough's runner hook, run before each job (and after it: job-completed.sh runs this file).
#
# setup.sh copies it into the runner folder's hooks/ and wires it in: GitHub's runner runs it from
# its .env (ACTIONS_RUNNER_HOOK_JOB_STARTED), GitLab Runner from config.toml (pre_build_script).
#
# It closes the Roblox Studio processes a crashed or cancelled job left open, and deletes
# .playthrough/work folders nothing has touched for a day in the job's workspace. Playthrough starts
# Studio with --localPlaceFile <project>/.playthrough/work/..., so only a Studio whose command line
# names both this runner's folder and a .playthrough/work folder is closed: never Studio opened by a
# person, nor one another runner on this Mac started. Quiet when there is nothing to do, and it
# never fails the job.

# GitHub's runner runs hooks with bash -e: nothing here may fail the job.
set +e

# This file is <runner folder>/hooks/job-started.sh.
root=$(cd "$(dirname -- "$0")/.." && pwd -P) || exit 0

studios() {
	# The root goes through the environment: awk -v would read backslashes in it as escapes.
	ps -axo pid=,command= 2>/dev/null | ROOT="$root/" awk '
		index($0, "/RobloxStudio.app/Contents/MacOS/") && index($0, ENVIRON["ROOT"]) && index($0, "/.playthrough/work/") { print $1 }'
}

pids=$(studios)
if [ -n "$pids" ]; then
	for pid in $pids; do
		echo "playthrough: closing Roblox Studio (process $pid), left open by a job"
		pkill -TERM -P "$pid" 2>/dev/null
		kill -TERM "$pid" 2>/dev/null
	done
	sleep 3
	for pid in $(studios); do
		pkill -KILL -P "$pid" 2>/dev/null
		kill -KILL "$pid" 2>/dev/null
	done
fi

workspace=${GITHUB_WORKSPACE:-${CI_PROJECT_DIR:-}}
[ -n "$workspace" ] && workspace=$(cd "$workspace" 2>/dev/null && pwd -P)
# Only ever deletes inside this runner's own folder.
case $workspace in
	"$root"/*) ;;
	*) exit 0 ;;
esac

# find does not follow links, so every folder it reports, and those above it, are real folders.
find "$workspace" -maxdepth 5 \( -name .git -o -name node_modules \) -prune -o \
	-type d -path '*/.playthrough/work' -prune -print 2>/dev/null |
	while IFS= read -r work; do
		# Playthrough rewrites the files directly in work/ on every run.
		[ -z "$(find "$work" -maxdepth 1 -mtime -1 2>/dev/null | head -n 1)" ] || continue
		rm -rf -- "$work" && echo "playthrough: deleted $work, unused for a day"
	done
exit 0
