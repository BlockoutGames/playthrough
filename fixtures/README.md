# fixtures

Small games Playthrough tests itself against.

`demo/` is a Rojo project with a few screens (a shop with a scrolling list, a name form, a
counter only the server changes) and the specs in `demo/e2e/` that drive them. `lune run
selftest` builds the executable and runs them in Studio. Rename
`demo/e2e/Failing.e2e.luau.example` to see what a failure report looks like.

Add a screen here when a new feature needs one, with a spec that uses the feature.
