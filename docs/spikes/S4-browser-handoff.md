# Spike S4: browser handoff

- **Date:** 2026-12-03 (first runs), 2026-12-12 (idle tests, fixes, write-up)
- **Question:** can an MV3 extension hand a captured download link to the daemon through a
  native messaging host, on both Chrome and Firefox?
- **Pass criterion:** a captured link appears in the daemon within 300 ms.
- **Result: pass for the normal path, with conditions.** With the host already running, which is
  the normal case because the extension starts it when the browser starts, every link reached
  the daemon within 300 ms in both browsers (60 warm captures, 57 to 294 ms). Six of seven
  captures after 45 s to 10 min idle did too; one took 466 ms. Starting the host cold takes
  1.4 to 2 s, almost all of it the Jac runtime starting. The spike also found two ways to lose a
  link, both fixed in the spike, and a permission prompt on Ubuntu's Firefox that the product
  has to handle. ADR-0001 stands.

## Setup

A throwaway workspace (`~/jdm-spikes/s4`) with the shape we plan to ship:

| Part | What |
| --- | --- |
| Extension | MV3, `nativeMessaging` + `downloads`; one `bg.js` for both browsers. On `downloads.onCreated` it sends `{url, source, t_capture}` to the host and cancels the browser's own download |
| Native host | a Jac `cli` app (`apps/host`), started by the browser through a shell wrapper (`jac run host`). Reads length-prefixed JSON on stdin, signs in to the daemon once, forwards each link as `POST /function/capture` over one keep-alive connection, replies on stdout |
| Daemon | a Jac `service` app (`apps/daemon`) on `127.0.0.1:8000`; `def:protect capture` stores a `Capture` node and logs the delay since `t_capture` |
| Drivers | Chrome loaded over the DevTools pipe (`Extensions.loadUnpacked`); Firefox installed as a temporary add-on over its remote debugging protocol; a local server on `:8010` serves the downloads |
| Machine | Ubuntu 26.04 (Wayland), Celeron N4020 (2 cores), Jac 0.40.3, Chrome 156, Firefox 162 (snap) |

The delay is measured from the extension's `Date.now()` when the download starts to the daemon's
clock when `capture` runs, on the same machine.

## Results

| Path | Chrome | Firefox | Under 300 ms? |
| --- | --- | --- | --- |
| Warm, 2026-12-03 (15 each) | 57-116 ms, median 73 | 65-174 ms, median 84 | ✔ |
| Warm, 2026-12-12 (15 each) | 63-294 ms, median 112 | 75-268 ms, median 122 | ✔ |
| After 45 s idle | 72 ms, 81 ms | 207 ms | ✔ |
| After 5 min idle (before the fix below) | **lost** | not run | ✖ |
| After 5 min idle | 89 ms | **466 ms** | Chrome ✔, Firefox ✖ |
| After 10 min idle | 90 ms | 127 ms | ✔ |
| Cold: host started for the link | 1.5 s, 1.8 s, 2.1 s | 1.4 s, 2.0 s (5.3 s once, with Firefox still starting) | ✖ |
| Links caught while the host is still starting | queued, arrived 0.6-4.8 s late, none lost | same (1.2-2.6 s) | ✖ |

Both browsers kept the extension and its open host connection alive through 10 minutes idle. The
host was the same process throughout.

**Where the time goes**

- Warm: the browser and the stdio hop take a median of 30 ms (9 to 150 ms); the rest is the
  host's HTTP call to the daemon (`host_ms` median 127 ms, 58 to 239 ms for 9 in 10, on this CPU).
- After a long idle, the first call is slower (105-406 ms in the host), because it reconnects
  (see below). The 466 ms case was 406 ms in the host and about 150 ms in Firefox.
- Cold: `jac --version` alone takes 0.87 s on this machine and a one-line `jac run` about 1.5 s,
  against 0.13 s for Python to import the same modules. The host then signs in (110-400 ms; 1.9 s once,
  with Firefox starting) and makes a warm-up call (80-420 ms; 2.0 s that time) before it reads
  its first link.

## Problems found, and the spike's fix

| Problem | Cause | Fix in the spike |
| --- | --- | --- |
| A link captured after 5 min idle was lost; the host crashed with `BrokenPipeError` | the daemon closes idle keep-alive connections after `[serve.timeouts] keepalive` (65 s default); Python's `http.client` only notices on the next send | on a broken or reset connection the host reconnects and retries once (logged as `reconnect after BrokenPipeError`) |
| A failed handoff lost the download completely | the extension cancelled the browser's download right after sending, before the daemon confirmed | each message carries an id; the host echoes it; the extension cancels only on `ok: true`, and leaves the download to the browser on an error, a host disconnect or 5 s without an answer |
| On Ubuntu, Firefox never started the host | the Firefox snap starts native hosts through the desktop's WebExtensions portal, which asks the user. With no stored answer the request timed out after about 26 s, and the extension saw only a disconnect | for the spike, the permission was granted in the portal's permission store (`webextensions` / `dev.jdm.s4` / `snap.firefox` = `yes`). The product needs the first-run step below |

## What it means

- **ADR-0001 stands.** The extension is a thin client: it hands links to the daemon through the
  host, and the daemon owns the download.
- **The host must be started when the browser starts, not per link.** `connectNative` at
  extension start keeps it warm, and both browsers keep it alive while idle. A host started per
  link (`sendNativeMessage`) costs 1.4-2 s each time on this machine.
- **The handoff needs an acknowledgement.** The browser's download is cancelled only after the
  daemon has the link; anything else falls back to the browser downloading it. This goes into
  the extension's design.
- **The host must survive the daemon closing idle connections.** Reconnect-and-retry works.
  Not tested: a ping every 50 s, or a new connection per link, which may also remove the slow
  first call after idle (the one 466 ms result).
- **Firefox on Ubuntu needs a first-run step.** Ubuntu ships Firefox as a snap, so most Ubuntu
  users get a portal prompt the first time the extension starts the host, and a dismissed or
  missed prompt looks like a host that won't start. The extension should detect a host that
  disconnects without answering, tell the user, and offer to retry; the installer could
  pre-grant the permission. This needs a product decision (PRD, browser section).
- **Cold start stays slow while the host runs on the Jac runtime.** It only affects links caught
  in the first seconds after the browser opens, or after the host restarts, and those links
  queue rather than get lost. A host built ahead of time is blocked by JI-072 (below); pinning the entry to `server` works around it.
  Writing the host in another language would need an ADR; not proposed yet.
- **Signing in:** the host reads a username and password from `~/.config/jdm-s4` and calls
  `/user/login`. The real design belongs to ADR-0004 (per-install token, decision D7), which
  also has to deal with the missing way to create the daemon's user (below).

## Not tested

- Chromium, Edge, Brave and other Chromium browsers; Firefox from a `.deb` or Flatpak; X11.
- The real portal prompt's wording and what a denied answer looks like to the extension.
- Browser restart with downloads in flight, a daemon that is down or restarting, and a host
  crash mid-message.
- Large bursts (many links at once), cookies and headers needed to resume a captured download,
  and context-menu capture.
- A faster machine: all numbers are from a 2-core Celeron.

## Jac issues found

- **JI-072** (High, reported as [jaseci-labs/jac#11134](https://github.com/jaseci-labs/jac/issues/11134)):
  `jac build` compiles an app's entry to native whenever a quick scan allows it, and aborts the
  whole build when that compile fails, so the host can't be packaged as a `.jab` or a binary.
  `--no-native` doesn't help. Workaround: `[placement.pins] "main" = "server"`.
- JI-071 (`def:protect` compiled into the browser) does not affect this setup: the daemon has no
  client code, and its module has a Python import.
- Candidates (Low, logged):
  - With registration and the admin portal off, there is no supported way to create a user
    (confirmed 2026-12-12). ADR-0004 works around it at first run.
  - A dangling symlink in the project, here a Firefox profile lock left in the spike folder,
    makes `jac build` crash with a Python traceback.
- The daemon's keep-alive timeout is documented (`[serve.timeouts] keepalive`); not a Jac issue.

## Reproduce

In `~/jdm-spikes/s4`:

1. Start the daemon and the download server: `jac run daemon -p 8000` and
   `python3 tools/fixture_server.py`.
2. The host manifests point at `./jdm-s4-host`: `~/.mozilla/native-messaging-hosts/dev.jdm.s4.json`
   for Firefox; the Chrome driver writes its own into a throwaway profile.
3. Chrome: `node tools/chrome_drive.mjs ext ./jdm-s4-host <url>... [wait=<ms>]...`, with URLs on
   `http://127.0.0.1:8010/dl/`; a name containing `cold` is sent through a newly started host.
4. Firefox (snap; the portal permission must be granted first):
   `node tools/firefox_drive.mjs /snap/bin/firefox ext ~/jdm-spikes/s4/ffprof <wait ms> "http://127.0.0.1:8010/run?n=15&idle=45000,300000,600000"`,
   then `node tools/firefox_quit.mjs` (the snap's confinement blocks signals, so the driver
   can't kill it).
5. The daemon log prints `CAPTURE source=… lag_ms=… url=…`; `host.log` has the host's side
   (`login_ms`, `warm_ms`, `host_ms`, reconnects).
