# ADR-0001: A background daemon owns every download

- **Status:** Accepted (2026-11-30)

## Context

A download manager has to keep working when its window is closed: a queue scheduled for 2 a.m.
must start, and links the browser extension hands over must be caught. A Jac `desktop` app runs its
server in the same process as the window by default (`[desktop] backend = "embedded"`), so the server
stops when the window does.

## Decision

The engine, queues, scheduler and state live in a Jac `service` app, `apps/daemon`, run by systemd
as a user unit and bound to 127.0.0.1. The desktop app points `[desktop] backend` at the daemon's
loopback URL. The `jdm` CLI and the browser extension's native messaging host are clients of the
same API.

## Consequences

- Downloads, schedules and browser capture work with the window closed.
- The daemon's API is the one contract every client uses; it gets tests of its own.
- Two processes to install and keep in step: packaging must ship and enable the systemd unit.
- The API must be protected even on loopback, since any web page can send requests to localhost
  (decision D7, still to be settled).
- Spike S3 (2026-12-02) confirmed the shape: the desktop window built, launched and streamed live
  progress from a separate daemon. Until upstream fixes JI-069 (the CORS preflight rejects the
  `X-Jac-Endpoint` header), the daemon's `jac.toml` sets that header through
  `[environments.response.headers]`; see the [S3 write-up](../spikes/S3-desktop-shell.md).
- Spike S4 (2026-12-12) confirmed the extension path: with the native host started when the
  browser starts, links reached the daemon in 57-294 ms on Chrome and Firefox. The host must stay
  connected (a cold start costs 1.4-2 s), the extension cancels the browser's download only after
  the daemon acknowledges the link, and Ubuntu's Firefox snap asks the user before it starts the
  host; see the [S4 write-up](../spikes/S4-browser-handoff.md).
