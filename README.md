# JDM

JDM is a download manager for Linux, built on the [Jaseci stack](https://www.jaseci.org/) (Jac).

> **Status: Phase 0 (foundations).** Nothing to install yet. The plan is in
> [docs/ENGINEERING_PLAN.md](docs/ENGINEERING_PLAN.md); design decisions are in [docs/adr/](docs/adr/).

## What it will do

- Segmented downloads that resume after a crash, a reboot or a dropped connection
- Browser integration for Chromium-based browsers and Firefox
- Queues, a scheduler, categories and speed limits
- A desktop app, a `jdm` command-line tool, and a background daemon that keeps working when the window is closed

## Why Jac

JDM has two goals of equal weight: to be a good download manager, and to put the Jaseci stack under
real load while it is still in development. Problems we find in Jac are reduced to a minimal
reproduction and reported upstream to [jaseci-labs/jac](https://github.com/jaseci-labs/jac).
Workarounds in this code cite the issue as `JI-NNN`.

## Layout

| Path | What it is |
| --- | --- |
| `apps/daemon` | the background service that owns every download (Jac `service` app) |
| `apps/desktop` | the desktop window (Jac `desktop` app, WebKitGTK) |
| `apps/cli` | the `jdm` command (Jac `cli` app) |
| `core/` | logic shared by every app |
| `tests/jac_canaries` | tests that pin known Jac bugs and fail once Jac fixes them |
| `docs/` | plan and architecture decision records |

## Build from source

Needs Linux x86_64 and [Jac 0.40.2](https://github.com/jaseci-labs/jac/releases/tag/v0.40.2).

```bash
jac install          # Python and npm dependencies, from jac.lock
jac check .          # type-check every app
jac test -d .        # every test in every app (CONTRIBUTING.md says why -d)
jac run daemon       # serve the daemon locally
jac run cli -- version
jac run desktop      # first run provisions WebKitGTK build dependencies
```

## License

[MIT](LICENSE)
