# Spike S3: desktop shell

- **Date:** 2026-12-02
- **Question:** does a Jac `desktop` app with `backend` set to a separate daemon's loopback URL
  build, launch and stream live data on this machine (WebKitGTK)?
- **Pass criterion:** the window shows a live counter from the daemon.
- **Result: pass with a workaround.** The window built, launched and showed a live counter
  streamed from the daemon, 1 to 6 ms behind it. But out of the box every ordinary call from the
  window to the daemon is blocked by a Jac bug (**JI-069**, CORS rejects one header). A one-table
  setting in the daemon's `jac.toml` works around it. ADR-0001 stands.

## Setup

A throwaway workspace shaped like ours (`~/jdm-spikes/s3`): a `service` app `daemon` and a
`desktop` app whose `[apps.desktop.desktop] backend = "http://127.0.0.1:8000"`.

| Part | What |
| --- | --- |
| Daemon | `def:pub health` (plain call) and `def:pub ticker`, which reports a generator: one SSE frame every 0.5 s with a counter and a timestamp |
| Window | on mount, awaits `health()` through the normal cross-app import; reads `ticker` with `fetch` and a stream reader; shows the counter and the delay of each frame |
| Proof | every 10th frame, the window calls `seen(count, delay, origin)` on the daemon, which logs it (no screenshot tool works on this Wayland session) |
| Machine | Ubuntu, GNOME on Wayland, Jac 0.40.2 |

## Results

| Step | Result |
| --- | --- |
| `jac build desktop` | built in about a minute with no `sudo`: a 2 MB native host, `libwebview.so`, the web bundle; the backend URL is compiled into the bundle |
| Window launches | yes; its page is served from `http://127.0.0.1:61058`, a port derived from the app name (pinnable with `JAC_DESKTOP_BROKER_PORT`) |
| `health()` from the window | **blocked** by the browser: the CORS preflight doesn't allow the `X-Jac-Endpoint` header the Jac client sends (JI-069) |
| SSE stream with raw `fetch` | connects; the first frame arrived 8 ms after it was sent |
| Same window, daemon behind a proxy that adds `X-Jac-Endpoint` to the allowed headers | everything works: `health()` answers, the counter ticks, `seen` logs counts 0 to 90 with 1 to 6 ms delay, from the window's origin, with the headless test browser closed |
| A long stream blocks other calls? | no: `health` answered in 0.07 s while a stream ran |

## Daemon security settings we tested (inputs to ADR-0004)

| Setting | Result |
| --- | --- |
| Default bind | `0.0.0.0`: the API is reachable from the LAN |
| `[serve] host = "127.0.0.1"` | binds loopback only ✔ |
| `[apps.daemon.serve] host = "127.0.0.1"` | **ignored**, still `0.0.0.0` |
| `jac run daemon --host 127.0.0.1` | **ignored**, still `0.0.0.0`; `jac run --host 127.0.0.1 daemon` works |
| Default CORS | `Access-Control-Allow-Origin: *` for any origin |
| `[serve] cors_origins = ["http://127.0.0.1:61058"]` | that origin is allowed; a hostile origin gets no `Allow-Origin` ✔ |
| Cross-site "simple" request (`text/plain`, no preflight) to a function with arguments | rejected (the body isn't parsed) |
| The same to a function with **no** arguments | **runs**: CORS stops a page from reading the answer, not from triggering the call |

So CORS alone doesn't protect the daemon. ADR-0004's per-install token is required: a request
carrying an `Authorization` header always needs a preflight, which a hostile origin fails.

## What it means

- **The desktop shell works on this machine:** build, WebKitGTK window, live SSE with
  millisecond delay. ADR-0001 (daemon plus thin clients) stands.
- **JI-069 needs a workaround until upstream fixes it.** The verifier found a config-only one
  (tested): the daemon's `jac.toml` gets

  ```toml
  [environments.response.headers]
  "Access-Control-Allow-Headers" = "Content-Type, Authorization, X-Request-Id, X-Jac-Endpoint"
  ```

  It qualifies for a fix PR (High); the fix is adding the header to the server's list.
- **Bind and origin settings must go in the top-level `[serve]` table**, and the daemon must be
  started as `jac run --host … daemon` if a flag is used. Per-app `[apps.daemon.serve]` is
  silently ignored.
- **Raw `fetch` streams need the daemon's URL,** and client code has no public way to read it.
  The spike imported the internal `__getApiBaseUrl` from `@jac/runtime`.

## Not tested

- Packaging the window (that is S6), the CEF engine, and X11 sessions.
- `[desktop] backends` (user-chosen backend) and desktop profiles.
- How the window behaves when the daemon is down or restarts mid-stream.

## Jac issues found

- **JI-069** (High): every cross-origin client call fails the CORS preflight (`X-Jac-Endpoint`),
  for desktop apps with a remote `backend` and web apps with `[client.api] base_url`. Verified on
  0.40.2 and main; nothing upstream reports or fixes it.
- Candidates (logged, need their own repros): per-app `[apps.<name>.serve] host` ignored (High,
  silent LAN exposure); `--host` after the app name ignored; no public API base URL for client
  streams; the deploy guide says CORS has "no knob" though `[serve] cors_origins` works; a false
  E1042 on `globalThis` calls; the default `min_width` breaking a smaller window.
- Seen again: JI-066 (`Run with: .//<absolute path>` after a build).

## Reproduce

`~/jdm-spikes/s3`: `jac run --port 8001 daemon`, `python proxy/cors_proxy.py` (port 8000),
`jac build desktop`, then `(cd .jac/client/desktop/desktop && ./s3-desktop-launch.sh)`; the
daemon log prints `SEEN count=… lag_ms=…`. Without the proxy (daemon on 8000), `jac browse open`
on the window's URL shows the CORS error in `jac browse console`.
