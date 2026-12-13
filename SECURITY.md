# Security policy

## Supported versions

Security fixes go into the latest release. Before 1.0.0, only the latest minor version is
supported.

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through GitHub:
**[Report a vulnerability](https://github.com/BlockoutGames/playthrough/security/advisories/new)**
(the **Security** tab, then **Report a vulnerability**). Include what you found, how to reproduce
it, and what an attacker could do with it.

You will get an answer within five working days. We will agree a fix and a date to disclose with
you, and credit you in the advisory unless you would rather we did not.

## What is in scope

Playthrough runs on developers' machines and CI runners, so these matter most:

- The `playthrough` command doing anything outside the project folder and `.playthrough/`,
  other than starting Roblox Studio and Rojo.
- The runtime, which is meant only for Studio test sessions, doing anything in a live game.
- The release pipeline: anything that could change the executables, the extension or the
  container image we publish.

Running a spec runs its code with Studio's permissions, just as running any script in Studio
does. Only run specs you trust, and never let pull requests from forks run on a self-hosted
runner (see [Continuous integration](docs/tools/ci.md)).
