-- Stands where a Wally install of Jest-Lua's JestGlobals would be. `playthrough test` never loads
-- it: a require of JestGlobals gets Playthrough's own Jest globals.
error("JestGlobals should have been replaced by playthrough test")
