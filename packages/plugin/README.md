# <img src="../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/plugin

The Playthrough Studio plugin: a panel that runs a project's spec files in the open Studio,
through `playthrough serve` ([docs/plugin.md](../../docs/plugin.md)). Build it with
`rojo build packages/plugin/default.project.json --output build/Playthrough.rbxm`; releases
attach that file.

```text
src/
  init.server.luau  Entry: the toolbar button, the dock widget, the app, cleanup on unload
  App.luau          State and what the buttons do: connect, run, rerun failed, watch, coverage
  Locations.luau    Script locations in failure text, and where each is in the edit place
  Net/
    Connection.luau HTTP to `playthrough serve`: spec files, the harness, results
  Run/
    Run.luau        Running one spec file as the CLI's boot script does, and running a list
    Harness.luau    Putting the harness in the open place and taking it out, tagged
  Model/            Pure (no instances), tested in Lune under tests/plugin
    Types.luau      The shapes serve and a run hand the plugin
    Results.luau    Test states, failure counts, what "Rerun failed" runs
    Format.luau     Durations, counts, summary lines, marks, the coverage heading
    Watch.luau      What a batch of saved files means in watch mode
  Ui/
    Theme.luau      Colours from Studio's theme (repainted when it changes), fonts, sizes
    Create.luau     Instance.new with properties and children
    Panel.luau      Composes the components and passes clicks to the app
    Components/     AddressBar, Toolbar, Tabs, Label, Button, LinkButton, Page,
                    SpecList, SpecCard, TestRow, Failure, CoverageView
```

`lune run plugincheck` runs the modules (not the widget) in a Studio the check starts itself,
against `playthrough serve` in `fixtures/demo`, and builds the panel from the results.
