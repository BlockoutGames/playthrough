#!/bin/sh
# Playthrough's runner hook, run after each job: the same cleanup as before one (job-started.sh).
# GitHub's runner runs it from its .env (ACTIONS_RUNNER_HOOK_JOB_COMPLETED), GitLab Runner from
# config.toml (post_build_script, which GitLab skips when the job fails: job-started.sh then
# cleans up before the next job).
. "$(dirname -- "$0")/job-started.sh"
