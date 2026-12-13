# <img src="https://raw.githubusercontent.com/BlockoutGames/playthrough/main/docs/assets/icon-128.png" width="32" align="top" alt=""> packages/plugin

The Playthrough Studio plugin: a panel that runs a project's spec files in the open Studio,
through `playthrough serve` ([docs/plugin.md](../../docs/plugin.md)). Build it with
`rojo build packages/plugin/default.project.json --output build/Playthrough.rbxm`; releases
attach that file.

```text
src/
  init.server.luau  The toolbar button, the dock widget and what its buttons do
  Panel.luau        The panel's instances: address, Connect, Run all, each spec and its results
  Connection.luau   HTTP to `playthrough serve`: spec files, the harness, results
  Harness.luau      Putting the harness in the open place and taking it out, tagged
  Run.luau          Running one spec file as the CLI's boot script does, and running a list
```

`lune run plugincheck` runs the modules (not the widget) in a Studio the check starts itself,
against `playthrough serve` in `fixtures/demo`, and builds the panel from the results.
