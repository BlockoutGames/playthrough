-- Stands where a Wally install of TestEZ would be. `playthrough test` never loads it: a require of
-- TestEZ gets Playthrough's own TestEZ adapter.
error("TestEZ should have been replaced by playthrough test")
