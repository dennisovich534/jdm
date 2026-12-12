# Threat model (STRIDE)

- **Date:** 2026-12-12, for the 1.0 scope in the [PRD](../product/PRD.md). Revised the same day
  after an adversarial review.
- **Method:** STRIDE (spoofing, tampering, repudiation, information disclosure, denial of service,
  elevation of privilege) applied to each part of the data-flow diagram below.
- **Builds on:** [ADR-0001](../adr/0001-daemon-and-thin-clients.md) (daemon and thin clients),
  [ADR-0004](../adr/0004-local-api-security.md) (local API security, proposed), spikes S3 and S4.
- **Update it** when a feature adds a data flow (media capture, FTP, the site grabber, remote
  management), after a Jac upgrade (defaults change), when a `[desktop.plugins]` grant or an
  unauthenticated route is added, and before the beta.

## System and trust boundaries

```mermaid
flowchart LR
  subgraph WEB["Internet and LAN (untrusted)"]
    P["Web pages"]
    S["Download servers"]
    L["LAN hosts"]
    UP["Update / PyPI / yt-dlp sources"]
  end
  subgraph BR["Browser (semi-trusted)"]
    X["JDM extension"]
  end
  OU["Other OS users"]
  subgraph US["User session (same OS user)"]
    USR(["The user"])
    H["Native host"]
    D["Daemon<br/>127.0.0.1"]
    W["Desktop window<br/>+ its loopback broker /__jac"]
    C["CLI"]
    PG[("Embedded Postgres<br/>socket in /tmp")]
    K[("OS keyring")]
    F[("Download folders")]
    CR[("credentials.json")]
    MF["yt-dlp, ffmpeg"]
    SYS["logind, notifications,<br/>xdg-open, clipboard"]
  end
  P -- "links, page-triggered downloads" --> X
  X -- "native messaging" --> H
  H -- "HTTP + token" --> D
  W -- "HTTP + SSE + token<br/>(the CORS-allowed origin)" --> D
  C -- "HTTP + token" --> D
  USR --> W
  USR --> C
  D -- "HTTP(S), proxy" --> S
  D -.->|"captured links can point here"| L
  D --> F
  D --> PG
  D --> K
  D --> MF
  D --> SYS
  D -- "update check" --> UP
  OU -.->|"loopback ports, /tmp sockets, shared folders"| D
  OU -.-> PG
  OU -.-> W
```

The boundaries that matter:

1. **Web pages → extension.** Any page can trigger downloads and offer links.
2. **Download servers → daemon.** Every header, file name, redirect and byte is untrusted.
3. **Anything → local ports and sockets.** Web pages, other OS users and other programs can reach
   `127.0.0.1` and world-accessible sockets in `/tmp`. That covers the daemon, the window's broker and Postgres.
4. **Daemon → file system.** The daemon writes where a server's file name and the user's settings
   point.

## What we protect

| Asset | Why it matters |
| --- | --- |
| The user's files outside the download folders | a write there (`~/.bashrc`, `~/.config/autostart`) runs code at next login |
| The graph store (embedded Postgres) | history, settings and target paths; superuser access to it means code execution as the user |
| `credentials.json`, the JWT signing secret, the window's session store | any of them unlocks or forges access to the local API |
| Site logins, proxy passwords, captured cookies | they give access to the user's accounts |
| The local API | whoever can call it can fetch any URL and write files |
| Download history | private browsing information |
| The downloaded files | the user trusts them to be what the server sent |
| The yt-dlp component | it is updated separately and runs with the daemon's rights |
| Disk space and network | filling either makes the machine unusable |

## Assumptions and scope

- **Trusted:** unsandboxed programs running as the same OS user. They can already read the user's
  files and the unlocked keyring.
- **Not trusted:** Flatpak and snap apps of the same user, our own extension (a store-account
  takeover or a bad update can ship hostile code), other extensions, and other OS users.
- **In scope:** multi-user machines. The native packages (`.deb`, `.rpm`, AUR) share `/tmp` with other
  users; the Flatpak has a private `/tmp`.
- **Out of scope:** root, physical access, a compromised browser, Flatpak browsers (unsupported in 1.0),
  and judging whether a file is malware (ClamAV scanning is a 1.x item).
- **DRM:** JDM never bypasses it (PRD, section 7).

## Threats and mitigations

- **Severity:** H, M or L, by likely impact on the user. Every H row must be closed before the beta.
- **Status:**
  - **decided:** settled by an ADR (ADR-0004 is still proposed);
  - **planned:** to be built in the named phase, with a test;
  - **open:** needs a decision;
  - **accepted:** a risk we keep.

### Jac framework defaults

These come from Jac 0.40.3's defaults. Each goes through the Jac issue track (dupcheck, verifier,
report); JDM works around it in the meantime.

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| J1 | I, T, E | H | **Embedded Postgres is open to every OS user.** The cluster is initialised with `-A trust`, and `pg_hba.conf` trusts every local connection. The socket sits in `$TMPDIR/jacpg-<hash>` (folder `775`, socket `777`). A passwordless connection as `jac` is superuser (tested, same user). So another OS user can read history, change target paths, and run commands with `COPY … TO PROGRAM` (not tested). The folder name is predictable, so it can also be created first | run the daemon with `TMPDIR=$XDG_RUNTIME_DIR/jdm` (`0700`), so the socket lives there; a CI test that the socket folder is user-only; report upstream (socket folder in the data folder, `unix_socket_permissions = 0700`, password auth) | planned (Phase 3); Jac candidate |
| J2 | I, E | H | **The desktop window's loopback broker serves `/__jac/session` (the stored session token), `/__jac/invoke` (plugin calls such as `fs` and clipboard) and `/__jac/backend` to anyone on the machine.** Its guard rejects only a foreign `Origin` or `Sec-Fetch-Site`, so a request with neither (another user's `curl`) passes. Web pages are blocked (read in source, not run) | keep the daemon token in the window's memory, never in the broker's session store; grant only the plugins the window needs, with `fs` scoped; report upstream (a per-launch secret on `/__jac/*`); test once Phase 5 builds the window | planned (Phase 5); Jac candidate |
| J3 | S | M | **The JWT signing secret** is written to `<project>/.jac/data/jwt_secret` when `[serve.auth] secret` is unset. For a packaged daemon that is the install folder: read-only, or, if a build's `.jac/data` is shipped, one key shared by every install | give the daemon a per-install secret under `$XDG_STATE_HOME/jdm` (`0600`); CI checks packages contain no `.jac/data` | planned (Phase 3, Phase 11) |
| J4 | I | M | **Built-in routes need no token:** `/docs`, `/openapi.json`, `/healthz` and parts of `/user/*`, so a rebinding page or another user can list every endpoint | turn off the docs routes; a test lists every route that answers without a token and compares it with an allow-list | planned (Phase 3) |
| J5 | S | M | **No `Host` check** (tested), so DNS rebinding reaches the daemon and the broker's routes | token on every daemon endpoint (A1); J2's per-launch secret; logged Jac candidate | decided (ADR-0004) |

### Daemon API

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| A1 | S | H | A web page calls the API (CSRF) | every endpoint needs a token; a request with `Authorization` needs a CORS preflight, which other origins fail; no `def:pub` endpoints, since a `text/plain` call to one runs without a preflight (tested) | decided (ADR-0004) |
| A2 | S | M | DNS rebinding makes a page same-origin | the token: the password is random and login has a lockout | decided (ADR-0004) |
| A3 | S | H | Another OS user calls the API over loopback | token required; `credentials.json` `0600` in a `0700` folder. J1 and J2 are other routes in and are tracked there | decided (ADR-0004) |
| A4 | S | H | The API is reachable from the LAN | top-level `[serve] host = "127.0.0.1"` (the per-app setting is ignored, S3); a CI test that nothing listens on a non-loopback address | decided; test planned (Phase 3) |
| A5 | E | H | A protected function compiled into the desktop bundle runs without auth (JI-071) | endpoint modules keep a server anchor; CI checks `jac explain placement` reports every endpoint as `server` | decided (ADR-0004); check planned (Phase 3) |
| A6 | D | M | A page floods `/user/login` and locks our clients out (10 failures per 15 min, shared by every local caller) | clients keep their token for its 7-day life and sign in only on `401` | open: not tested; consider a higher loopback limit |
| A7 | S | L | A second account is registered while registration is open during `jdm init` (seconds). A rebinding page is same-origin and could try | the window is short; open: whether endpoints check that the caller is the local account. Also open: recovery when `credentials.json` is lost but the account exists | open |
| A8 | R | L | The user can't tell which client added a bad download | every download records the client's stated source and page URL. This is diagnostic provenance only: any token holder can claim any source. Settings changes (folders, post-actions, certificate overrides) are logged with time and source | planned (Phase 3, Phase 7) |
| A9 | I | M | The progress stream (SSE) carries every URL and file name; `EventSource` can't send headers, which tempts `?token=` | stream read with `fetch` and an `Authorization` header (as in S3); a test that it answers `401` without a token; never a token in a query string | planned (Phase 3) |

### Desktop window

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| W1 | E | H | **Script injection in the window.** File names, URLs, page titles and server error text reach the UI; script running there holds the token and the native plugins | a strict content security policy (`script-src 'self'`); never render raw HTML; links only `http(s)`; a corpus of hostile names in UI tests | planned (Phase 5) |
| W2 | E | H | The window navigates to a remote page, which may get the native plugin bridge (not checked for Jac's webview) | block navigation away from the app's origin; open external links with `xdg-open` or the OpenURI portal; deny `window.open` | planned (Phase 5) |
| W3 | D, S | L | Another program binds the window's pinned port first: the window fails to start (or, unpinned, takes another port and CORS breaks) | a clear error; choose the port at install time | planned (Phase 5) |
| W4 | I | M | Clipboard monitoring reads everything, including copied passwords | off by default (PRD); match only URLs, never store or log other content; skip entries marked by password managers; always confirm before adding | planned (Phase 6) |
| W5 | S, T | L | Notification text rendered as markup, an "Open" action launching a hostile file in one click, file names on the lock screen | escape markup; no one-click open of the file; an option to hide names | planned (Phase 5) |

### Browser extension and native host

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| B1 | S | H | Another extension sends our extension links to hand over. In Chrome, if `externally_connectable` is absent, every other extension can connect | declare `"externally_connectable": {"ids": []}` and register no external message listeners; the host manifest lists only our extension ids | planned (Phase 6) |
| B2 | E | H | The host relays anything, so whoever controls the extension controls the daemon (settings, post-actions) | the host accepts a fixed set of messages (`capture`, `status`) checked against a schema, and checks the caller id the browser passes it; captures can't set folders, certificate overrides, post-actions or headers other than cookie, referer and user agent | planned (Phase 6) |
| B3 | T, E | H | **Captures skip the browser's protections:** Safe Browsing and dangerous-file warnings, Private Network Access (a page triggers a download of `http://192.168.1.1/…` or `http://127.0.0.1:<port>/…`), HSTS | for captures, refuse loopback, link-local and private addresses, checked on the resolved IP at every connect and redirect, unless the page itself is on that network; refuse https → http redirects; the "ask" dialog says the browser's warnings don't apply | planned (Phase 4, Phase 6) |
| B4 | T, D | M | A hostile page triggers many downloads | "ask before taking over" (configurable), per-site exceptions, capture by file type, a capture rate limit | planned (Phase 6); limit open |
| B5 | T | M | The browser cancels its download and the handoff fails, so it is lost | cancel only after the daemon confirms (S4) | decided (S4) |
| B6 | D | M | A malformed native message (huge length prefix) | cap the message length (about 1 MB is enough); close on a bad frame; fuzz the parser (Phase 10) | planned (Phase 6) |
| B7 | I | H | Captured cookies leak, or are kept longer than needed. Resume after reboot needs them stored | cookie-jar rules (domain, path, `Secure`, expiry); never sent on a downgrade or to another site; stored in the keyring, not the graph, and deleted with the download; `cookies` and host permissions requested at run time | planned (Phase 6); storage open |
| B8 | E | M | The host is started through a wrapper that looks up `jac` on `PATH` (as in S4), or a manifest is written in the wrong place for a browser | absolute paths in the wrapper and manifests; one manifest per supported browser folder (Chrome, Chromium, Brave, Edge, Firefox; snap browsers go through the portal, S4) | planned (Phase 6, Phase 11) |
| B9 | E | M | A content script trusts the page: hidden links, link text unlike the href, page `postMessage` | the content script accepts no page messages; the link picker shows real URLs, deduplicates and caps the count | planned (Phase 6) |

### Download engine and servers

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| E1 | S, T | H | A machine-in-the-middle serves a different file | TLS verified (aiohttp's default), also through a proxy. An invalid-certificate override per download can be set only in the desktop window, never by capture, import or the host | planned (Phase 4) |
| E2 | T | M | On resume or across segments, the server sends a different version, and the file splices two | resume only with a matching `ETag` or `Last-Modified` (`If-Range`); require `206` and an exact `Content-Range` for every segment; checksum verification when given | planned (Phase 4) |
| E3 | T, E | H | A link or redirect points at `file://` or another scheme | only `http` and `https` (FTP in 1.x), after every redirect; at most 10 redirects (aiohttp's default). Private addresses: B3 | planned (Phase 4) |
| E4 | D | M | Huge `Content-Length`, an endless response, several downloads filling the disk together, a compression bomb | reserve space across running downloads with a free-space floor; stall and total timeouts; a size cap when the length is unknown; `Accept-Encoding: identity` and `auto_decompress=False`, so bytes are stored as sent | planned (Phase 4) |
| E5 | D | L | Many connections against one host | a per-host connection limit | planned (Phase 4) |
| E6 | I | M | Signed URLs, query tokens, cookies and proxy passwords in logs, in Postgres's `server.log`, the diagnostics bundle or crash reports | a logger that redacts query strings, `Authorization`, `Cookie` and proxy credentials; logs `0600` under `$XDG_STATE_HOME/jdm`; the diagnostics bundle redacted and shown before sharing; crash reports without local variables | planned (Phase 4, Phase 10) |
| E7 | I | L | Requests identify JDM or leak the page (`Referer`, aiohttp's default `User-Agent`) | for captures, the browser's user agent and referer; otherwise a neutral user agent | planned (Phase 4) |
| E8 | S, I | M | A proxy auto-config (WPAD/PAC) from the network routes downloads through an attacker; under the systemd unit the proxy settings differ from the user's shell, so downloads bypass the proxy or VPN the user expects; SOCKS5 resolves names locally | no WPAD discovery by default; proxy settings through the ProxyResolver portal or libproxy; `socks5h`; the effective proxy shown in the UI; proxy passwords in the keyring | planned (Phase 4) |

### Files

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| F1 | T, E | H | A file name contains `../`, an absolute path, control characters, a leading `.`, bidi overrides (`invoice‮fdp.exe` shows as `invoiceexe.pdf`), zero-width or confusable characters, or is too long | one sanitizer (D10): base name only; no control, bidi or zero-width characters; NFC; not `.` or `..`; truncated to 255 bytes at a UTF-8 boundary; the final path must stay inside the chosen folder; mixed-script host names shown as punycode in the ask dialog; a fuzz corpus | planned (Phase 4) |
| F2 | T, E | H | Symlink or race tricks by another user in a shared folder: a symlinked parent folder, a planted partial file on resume, a file planted under the final name | open beneath a folder handle with `openat2(RESOLVE_BENEATH \| RESOLVE_NO_SYMLINKS)`; new partial files with `O_EXCL`; on resume check owner and link count; finish with `renameat2(RENAME_NOREPLACE)` | planned (Phase 4) |
| F3 | I | M | Partial files readable by other users while they download (perhaps from a logged-in site) | partial files `0600`; the user's umask applied on completion | planned (Phase 4) |
| F4 | T | M | Folders on exFAT, NTFS, SMB or case-folding ext4: case-insensitive duplicates, reserved names (`CON`), forbidden characters | duplicate checks done by the filesystem (`O_EXCL`, `RENAME_NOREPLACE`), not by comparing strings; a portable-name rule when the folder is on such a filesystem | planned (Phase 4) |
| F5 | E | H | A download lands where it runs: `.desktop` files, `~/.config/autostart`, `~/.local/share/applications`, shell startup files | never set the executable bit; those folders are refused as download or category folders; captures and imports can't choose a folder; "Open" uses `xdg-open` or the portal, never runs the file; tests with `.desktop`, `.sh`, `.jar` and `.AppImage` | planned (Phase 4, Phase 5) |
| F6 | T | M | An imported download list adds `file://` URLs, folders or post-actions | imports go through the same checks as new downloads, and can't set folders or post-actions | planned (Phase 7) |
| F7 | I | M | History stays after "clear history" (Postgres keeps old rows until vacuum), or leaks through thumbnails and recent-files lists | vacuum after clearing; no thumbnails of our own in 1.0; decide on the `user.xdg.origin.url` attribute (useful provenance, a privacy cost) | planned (Phase 5); attribute open |

### Credentials, actions and helpers

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| K1 | I | H | Site passwords, proxy passwords or cookies end up in the graph or in config | only in the OS keyring (D12); never a plaintext fallback when the keyring is locked or missing: say so instead | planned (ADR-0005; no phase yet) |
| K2 | I | M | `credentials.json` or the signing secret gets wrong permissions (umask, backups) | created `0600`; the daemon and clients refuse a group- or world-readable file | planned (Phase 3) |
| Q1 | E | H | An after-queue action runs a command an attacker chose | shutdown and suspend go through logind's D-Bus API with no shell. "Run a user command" (plan, Phase 7) is enforced by the daemon: it can be set only through a confirmation shown outside the webview, never by capture, import or the host. It runs as an argument list with no shell | planned (Phase 7) |
| M1 | E | M | Option injection into ffmpeg (a path starting with `-`); yt-dlp's own past issues (output names, cookie leaks) | ffmpeg with an argument list and `--` before paths; yt-dlp as a library, kept current, with fixed output templates | planned (Phase 8) |
| M2 | E | M | A hostile media file exploits ffmpeg's parsers | ffmpeg as a separate process with only the files it needs; kept updated; sandboxing considered for 1.x | open (Phase 8) |

### Release and packaging

| ID | STRIDE | Sev | Threat | Mitigation | Status |
| --- | --- | --- | --- | --- | --- |
| R1 | T | H | A tampered release, extension update or dependency: store accounts, signing keys, CI secrets, npm, PyPI, the Jac toolchain | two-factor auth on store and PyPI accounts; signed releases; pinned CI actions and lockfiles with hashes; `pip-audit` and `pnpm audit` (Phase 10) | planned (Phase 11) |
| R2 | T | M | yt-dlp updates: the plan ships it as a component updated apart from app releases (Phase 8) | updates only from PyPI over TLS, hash-checked, with rollback; the opt-in update check reads only a version number and never opens a URL from the answer | open (Phase 8): how the component is updated |
| R3 | E | M | The systemd unit runs with defaults | `UMask=0077`, `NoNewPrivileges=yes`, `RestrictAddressFamilies`, `LockPersonality`; `PrivateTmp` where available (it also contains J1) | planned (Phase 3) |
| R4 | E | M | The Flatpak needs write access to browser folders for host manifests, which weakens its sandbox | the Flatpak keeps only `xdg-download`; a host-side install step writes the manifests | planned (Phase 11) |

## Accepted risks

- Unsandboxed programs running as the same user can use the API and read the unlocked keyring.
- Captures skip the browser's malware and dangerous-file warnings. JDM says so, and B3 limits the
  rest.
- Flatpak browsers are not supported in 1.0.
- A8's source field is not proof of which client acted.

## Open items

1. **J1 and J2:** run both through the Jac issue track. Both look High, so each qualifies for a fix PR.
2. **A6:** whether a page can lock our clients out through the shared login lockout.
3. **A7:** whether endpoints check the caller is the local account, and how to recover from a lost
   `credentials.json`.
4. **B4:** the capture rate limit's numbers.
5. **B7:** where captured cookies are kept for resume.
6. **K1:** site logins (ADR-0005) have no phase in the engineering plan yet.
7. **M2:** sandboxing ffmpeg.
8. **R2:** how the yt-dlp component is updated.

## Tests this model asks for

Each "planned" row gets a test in its phase. Phase 10 re-runs this model against the real code and
fuzzes the parsers (headers, file names, URL patterns, native-messaging JSON). The cross-cutting
tests, for Phase 3's CI:

- Nothing listens on a non-loopback address, and the Postgres socket folder is user-only (J1, A4).
- Every daemon endpoint is `server` in `jac explain placement` and answers `401` without a token;
  every route that answers without a token is on an allow-list (A5, J4).
- `credentials.json`, the signing secret and the store folder are user-only, and a world-readable
  credentials file is refused (K2, J3).
- Packages contain no `.jac/data` folder (J3).
