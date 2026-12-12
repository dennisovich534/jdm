# Threat model (STRIDE)

- **Date:** 2026-12-12, for the 1.0 scope in the [PRD](../product/PRD.md)
- **Method:** STRIDE (spoofing, tampering, repudiation, information disclosure, denial of service,
  elevation of privilege) applied to each part of the data-flow diagram below.
- **Builds on:** [ADR-0001](../adr/0001-daemon-and-thin-clients.md) (daemon and thin clients),
  [ADR-0004](../adr/0004-local-api-security.md) (local API security), spikes S3 and S4.
- **Update it** when a feature adds a data flow (media capture, FTP, the site grabber, remote
  management), and before the beta.

## System and trust boundaries

```mermaid
flowchart LR
  subgraph WEB["Internet (untrusted)"]
    P["Web pages"]
    S["Download servers"]
  end
  subgraph BR["Browser (semi-trusted)"]
    X["JDM extension"]
  end
  subgraph US["User session (trusted: same OS user)"]
    H["Native host"]
    D["Daemon<br/>127.0.0.1 only"]
    W["Desktop window"]
    C["CLI"]
    K[("OS keyring")]
    G[("Graph store<br/>~/.local/share/jdm")]
    F[("Download folders")]
    CR[("credentials.json<br/>0600")]
  end
  P -- "links, page-triggered downloads" --> X
  X -- "native messaging (stdio)" --> H
  H -- "HTTP + token" --> D
  W -- "HTTP + SSE + token" --> D
  C -- "HTTP + token" --> D
  D -- "HTTP(S) fetch, via proxy if set" --> S
  S -- "headers, file bytes" --> D
  D --> F
  D --> G
  D --> K
  H -.reads.-> CR
  W -.reads.-> CR
  C -.reads.-> CR
```

The boundaries that matter:

1. **Web pages → extension.** Any page can trigger downloads and offer links. The extension decides
   what to hand over.
2. **Download servers → daemon.** Every header, file name, redirect and byte from a server is untrusted.
3. **Anything → the daemon's port.** Web pages, other local programs and other OS users can all
   reach `127.0.0.1`. Only the three clients hold the credentials.
4. **Daemon → file system.** The daemon writes where a server's file name and the user's settings
   point. This is where most damage could be done.

## What we protect

| Asset | Why it matters |
| --- | --- |
| The user's files outside the download folders | a write there (`~/.bashrc`, `~/.config/autostart`) runs code at next login |
| Site logins and cookies | they give access to the user's accounts |
| The local API | whoever can call it can fetch any URL and write files |
| `credentials.json` | it unlocks the local API |
| Download history | it is private browsing information |
| The downloaded files | the user trusts them to be what the server sent |
| Disk space and network | filling either makes the machine unusable |

## Assumptions and out of scope

- A program running as the same OS user is trusted. It can already read the user's files, the keyring
  (once unlocked) and `credentials.json`.
- root, physical access and a compromised browser are out of scope.
- Whether a downloaded file is malware is out of scope for 1.0. ClamAV scanning is a 1.x item, and
  JDM never runs a downloaded file.
- DRM: JDM never bypasses it (PRD, section 7).

## Threats and mitigations

**Status:**
- **decided:** settled by an ADR.
- **planned:** to be built in the named phase, with a test.
- **open:** needs a decision.

### Daemon API

| ID | STRIDE | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- |
| A1 | S | A web page calls the API (CSRF) | every endpoint needs a token; a request with `Authorization` needs a CORS preflight, which other origins fail; no `def:pub` endpoints, since a `text/plain` call to one runs without a preflight (tested) | decided (ADR-0004) |
| A2 | S | DNS rebinding: a page whose domain re-resolves to 127.0.0.1 is same-origin | Jac checks no `Host` header (tested). The token still stops it: the password is random and login has a lockout | decided (ADR-0004); a Host allow-list is a logged Jac candidate |
| A3 | S | Another OS user on the same machine calls the API over loopback | token required; `credentials.json` is `0600` in a `0700` folder | decided (ADR-0004) |
| A4 | S | The API is reachable from the LAN | top-level `[serve] host = "127.0.0.1"` (the per-app setting is ignored, S3); a CI test checks nothing listens on `0.0.0.0` | decided; test planned (Phase 3) |
| A5 | E | A protected function compiled into the desktop bundle runs without auth (JI-071) | endpoint modules keep a server anchor; CI checks that `jac explain placement` reports every endpoint as `server` | decided (ADR-0004); check planned (Phase 3) |
| A6 | D | A page floods `/user/login` and locks our clients out (10 failures per 15 min, shared by every local caller) | clients keep their token in memory for its 7-day life and sign in only on `401` | open: not tested; consider raising the lockout limit for loopback |
| A7 | S | A second account is registered during first run, while registration is briefly open | the window lasts seconds; a page can't register, since it needs a JSON body | open: decide whether endpoints check the caller is the local account |
| A8 | R | A bad download appears and the user can't tell which client added it | every download records its source (`extension`, `cli`, `desktop`) and, for captures, the page URL | planned (Phase 3 model) |

### Browser extension and native host

| ID | STRIDE | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- |
| B1 | S | Another extension or a page talks to the native host | the host manifest lists only our extension ids (`allowed_origins` / `allowed_extensions`); the extension declares no `externally_connectable` | planned (Phase 6) |
| B2 | T, D | A hostile page triggers many downloads, or large and odd ones, which the extension hands over | "ask before taking over" (configurable), per-site exceptions, capture only by file type; the daemon rate-limits captures per page | planned (Phase 6); rate limit open |
| B3 | T | The browser cancels its download and the handoff fails, so the download is lost | the extension cancels only after the daemon confirms (fixed in S4) | decided (S4) |
| B4 | D | A malformed native message (a huge length prefix) makes the host allocate gigabytes | the host caps the message length and closes on a bad frame | planned (Phase 6) |
| B5 | I | Cookies or `Authorization` headers forwarded for a captured download leak | forwarded only to the same origin as the link, never written to the graph or logs, dropped on a cross-origin redirect | planned (Phase 6) |
| B6 | E | Someone replaces the host binary or its manifest | installed in a folder only the user can write (or in the package); the manifest names an absolute path | planned (Phase 11) |

### Download engine and servers

| ID | STRIDE | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- |
| E1 | S, T | A machine-in-the-middle serves a different file | TLS verified (aiohttp's default); never turned off, even through a proxy; an option to allow an invalid certificate per download, off by default | planned (Phase 4) |
| E2 | T | On resume, the server sends a changed file, and the result splices two versions | resume only with a matching `ETag` or `Last-Modified` (`If-Range`); otherwise restart; checksum verification when the user gives one | planned (Phase 4) |
| E3 | T, E | A redirect or link points at `file://`, `ftp://` or a local service | only `http` and `https` (FTP in 1.x) are allowed, including after redirects; redirects are limited | planned (Phase 4) |
| E4 | D | A huge `Content-Length`, or a response that never ends | check free space before preallocating; stall and total timeouts; a size cap when the length is unknown | planned (Phase 4) |
| E5 | D | Many segments or connections against one host | a per-host connection limit | planned (Phase 4) |
| E6 | I | Signed URLs, tokens in query strings and proxy passwords appear in logs | a logger that redacts query strings, `Authorization`, `Cookie` and proxy credentials | planned (Phase 4) |
| E7 | I | Requests leak data the user didn't expect (`Referer`, a `User-Agent` naming JDM) | `Referer` only as the browser would send it for a capture; no extra headers by default | planned (Phase 4) |

### Files

| ID | STRIDE | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- |
| F1 | T, E | A file name from `Content-Disposition` or the URL contains `../`, an absolute path, a leading `.` or control characters (e.g. `../../.bashrc`) | one shared sanitizer (D10) keeps only the base name, removes control and path characters, refuses `.` and `..`, and limits length; the final path must stay inside the chosen folder | planned (Phase 4), with tests on hostile names |
| F2 | T, E | A symlink at the target path (pre-made by another user in a shared folder) redirects the write | write to a temporary file in the target folder opened with `O_NOFOLLOW` / `O_EXCL`, then rename into place | planned (Phase 4) |
| F3 | E | A downloaded file is executable or runs itself | never set the executable bit; "Open" uses the desktop's file handler (`xdg-open` / portal), never runs the file | planned (Phase 5) |
| F4 | T | An imported download list puts files outside the download folders or adds `file://` URLs | imports go through the same URL and path checks as new downloads | planned (Phase 7) |
| F5 | I | The download history is readable by others | the graph store lives in `~/.local/share/jdm` with user-only permissions (ADR-0003) | decided; permissions test planned (Phase 3) |

### Credentials, actions and helpers

| ID | STRIDE | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- |
| K1 | I | Site passwords are stored in the graph or in config | only in the OS keyring (D12) | planned (ADR-0005; no phase assigned yet) |
| K2 | I | `credentials.json` gets wrong permissions (created with umask, or copied in a backup) | created `0600` and checked at startup: the daemon and clients refuse a group- or world-readable file | planned (Phase 3) |
| Q1 | E | An after-queue action runs a command an attacker chose (through the API or an imported list) | shutdown and suspend go through logind's D-Bus API with no shell. "Run a user command" (plan, Phase 7) is set only in the desktop window, confirmed by the user each time it changes, run as an argument list with no shell, and never accepted from the extension or an import | planned (Phase 7) |
| M1 | E | A URL or file name starting with `-` is read as an option by yt-dlp or ffmpeg | yt-dlp as a library (D11); ffmpeg with an argument list and `--` before paths | planned (Phase 8) |
| M2 | E | A hostile media file exploits ffmpeg's parsers | run ffmpeg as a separate process with only the files it needs; keep it updated; sandboxing (bubblewrap) considered for 1.x | open (Phase 8) |
| U1 | T | A tampered yt-dlp update or app update | yt-dlp updated from PyPI with hashes pinned in `jac.lock`; app updates through the package manager; the opt-in update check only reads a version number | planned (Phase 8, Phase 11) |

## Open items

1. **A6:** the login lockout shared by every local caller. Test whether a page can lock out our
   clients, and whether `[serve.auth.lockout]` should be raised for loopback.
2. **A7:** whether endpoints should check that the caller is the local account. First find out how a
   `def:protect` function reads the caller's identity.
3. **B2:** a capture rate limit per page. Decide its numbers in Phase 6.
4. **Desktop credentials:** how the desktop window reads `credentials.json` (ADR-0004).
5. **M2:** sandboxing ffmpeg.
6. **K1:** site logins (ADR-0005) have no phase in the engineering plan yet.

## Tests this model asks for

Each "planned" row gets a test in its phase, and Phase 10 re-runs this model against the real code
and fuzzes the parsers (headers, file names, URL patterns, native-messaging JSON). The cross-cutting
tests, for Phase 3's CI:

- Nothing listens on a non-loopback address.
- Every daemon endpoint is `server` in `jac explain placement`, and a call without a token answers `401`.
- `credentials.json` and the store folder have user-only permissions, and a world-readable
  credentials file is refused.
