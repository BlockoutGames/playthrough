# <img src="../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/plugin

**Playthrough** is a test explorer for the Studio you have open. The panel lists every spec file
and test in your project and runs them against the game as it is, synced from disk by Rojo or
Argon: no place to build and no second Studio, so a run starts in seconds. Each test shows as
passed, failed, flaky or skipped, and a failure opens the spec line or the game script it points
at. Rerun the failures, watch for saves, keep traces and open the HTML report. It also finds the
best locator for any GUI element and records a play session as a ready-to-run spec. It works with
the `playthrough serve` command ([docs/tools/plugin.md](../../docs/tools/plugin.md)).

## Developing

Build it with `rojo build packages/plugin/default.project.json --output build/Playthrough.rbxm`; releases
attach that file.

```text
src/
  init.server.luau  Entry: the toolbar button, the dock widget, the app (or, in a play client,
                    the recorder), cleanup on unload
  App.luau          State and what the buttons do: connect, run, rerun failed, watch, coverage,
                    the picker for the Explorer's selection, loading and saving a recording
  PlayApp.luau      The recorder and the picker in a play session's client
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
    Picker.luau     The locators that find one element alone, best first, on a plain GUI tree
    Recorder.luau   A play session's events in, a spec file's source out
  Record/
    Pick.luau       Reads PlayerGui or StarterGui into Picker's tree; the element under the mouse
    Hooks.luau      The live hooks in a play client: buttons, boxes, prompts, ClickDetectors
  Ui/
    Theme.luau      Colours from Studio's theme (repainted when it changes), fonts, sizes
    Create.luau     Instance.new with properties and children
    Panel.luau      Composes the components and passes clicks to the app
    PlayPanel.luau  The Playthrough Recorder window in a play client
    Components/     AddressBar, Toolbar, Tabs, Label, Button, LinkButton, Page,
                    SpecList, SpecCard, TestRow, Failure, CoverageView,
                    CodeBox, PickerView, RecorderView
```

`lune run plugincheck` runs the modules (not the widget) in a Studio the check starts itself,
against `playthrough serve` in `fixtures/demo`, and builds the panel from the results.
