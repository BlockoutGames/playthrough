--!strict
-- What `lune run bundle` builds into the executable: the runtime's source files, so the CLI works
-- in a project that has not installed the Wally package, the agent skill
-- (skills/playthrough/SKILL.md) that `init` installs, and the git hooks (packages/git/hooks) that
-- `hooks install` writes. Empty in the repository; the bundler replaces this module.

return {
	runtime = nil :: { [string]: string }?,
	version = "dev",
	skill = nil :: string?,
	hooks = nil :: { [string]: string }?,
}
