--!strict
-- The runtime's source files, built into the executable by `lune run bundle` so the CLI works in
-- a project that has not installed the Wally package. Empty in the repository; the bundler
-- replaces this module.

return {
	runtime = nil :: { [string]: string }?,
	version = "dev",
}
