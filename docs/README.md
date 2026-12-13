# Playthrough documentation

The pages of the [docs site](https://blockoutgames.github.io/playthrough/), in the same groups.
`assets/` holds the images the pages and the README use.

## Guide

| Page | Read it to |
| ---- | ---------- |
| [Getting started](guide/getting-started.md) | Install, write a first test and run it |
| [Test levels](guide/levels.md) | Choose unit, integration or end-to-end, and lay out specs |
| [Writing tests](guide/writing-tests.md) | Use sessions, locators, actions and assertions well |
| [Generating tests](guide/generating-tests.md) | Write a module's tests from its code with `inspect` and `generate` |
| [Packages](guide/packages.md) | Test games built on Charm, Promise, ProfileStore and Fusion |

## Recipes

| Page | Read it to |
| ---- | ---------- |
| [A fast feedback loop](recipes/fast-loop.md) | Rerun only what a change touches, while you edit and before you push |
| [Lock down your remotes](recipes/exploits.md) | Find remotes that trust a modified client, and fix them |
| [Hunt down leaks](recipes/leaks.md) | Find instances a menu, a round or a tool leaves behind |
| [Test saves](recipes/saves.md) | Test returning players, new players, saving on leave and old save shapes |
| [Generated inputs](recipes/properties.md) | Check a rule against a hundred inputs, and get the smallest that breaks it |

## Reference

| Page | Read it to |
| ---- | ---------- |
| [API overview](reference/api/index.md) | Find the page for any function, option or matcher |
| [Specs and tests](reference/api/spec.md) | Declare specs, tests, fixtures, fake timers and property-based tests |
| [Sessions and players](reference/api/players.md) | Drive the session, its players, the world and the network |
| [Locators](reference/api/locators.md) | Find what a player sees and act on it |
| [Assertions](reference/api/expect.md) | Check values and screens, perf budgets and leaks |
| [Remotes and saves](reference/api/remotes.md) | Read and fire remotes, test for exploits, seed DataStores |
| [Command line](reference/cli.md) | Know every command, option and exit code |
| [Configuration](reference/configuration.md) | Set up `playthrough.toml` |

## Tools

| Page | Read it to |
| ---- | ---------- |
| [Studio plugin](tools/plugin.md) | Run specs from the Playthrough panel in the Studio you have open |
| [VS Code extension](tools/vscode.md) | Run tests from VS Code's Testing view, with failures and coverage in the editor |
| [AI agents](tools/ai.md) | Let coding agents write, run and fix your tests |
| [Coverage](tools/coverage.md) | Measure which lines your tests run, in Lune and in Studio |
| [HTML report](tools/report.md) | Read each run's results, coverage and trends in one page |
| [Continuous integration](tools/ci.md) | Run tests on every push with a self-hosted Studio runner |
| [Git hooks](tools/git.md) | Run the unit specs you changed before each commit or push |

## Coming from another framework

| Page | Read it to |
| ---- | ---------- |
| [Jest-Lua](migrating/jest.md) | Run an existing Jest-Lua suite with `playthrough test` |
| [TestEZ](migrating/testez.md) | Run an existing TestEZ suite with `playthrough test` |

## More

| Page | Read it to |
| ---- | ---------- |
| [Questions](faq.md) | Find out what Playthrough can test, where it runs and what it needs |
| [How it works](how-it-works.md) | Understand the build, the session and the protocol |
| [Troubleshooting](troubleshooting.md) | Fix a test that will not start, click or pass |
| [Roadmap](roadmap.md) | See what is coming |
