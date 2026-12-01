# Engineering Plan: A Linux Download Manager Built on the Jaseci Stack

> **Working name:** `JDM` (Jac Download Manager). This is a placeholder. Choose a final name in Phase 1. Do not use "IDM", "Internet Download Manager", or anything close to it, and do not copy IDM's icons or UI layout. We are building a product in the same category, not a clone.
>
> **Baseline:** Jac 0.40.2 (Python 3.12 runtime), target Linux x86_64 first.
> **Status:** Draft v0.2. Review and update this plan at every phase gate.
>
> **Two equal goals:** (1) ship a working app; (2) find, log and report every Jaseci stack issue hit along the way. The architecture decisions (D1–D19), the Jac issue track and the coverage map are under review in the doc "JDM engineering plan: a Linux download manager on Jaseci" (https://claude.ai/artifact/TNvBE2HbpCmjJvqG3ZUfdQ). Where this file and the doc disagree, the doc wins until the ADRs are written. Notably: the extension's popup/options are Jac client code (D8), the native messaging host is a Jac native binary (D9), and core/ logic is differential-tested across Python, JS and native (D10).

---

## 0. How to read this plan

Each phase has the same structure, the way most product teams run work:

- **Goal:** why this phase exists.
- **Activities:** what gets done.
- **Deliverables:** files and artifacts that must exist when the phase ends.
- **Exit gate:** checks that must pass before the next phase starts. Gates exist so problems surface early, when they are cheap to fix.

Phases 0–3 happen once. Phases 4–9 are feature phases, run as 2-week sprints. Phases 10–13 take the product to release and keep it running.

| # | Phase | Rough duration (1–2 engineers) |
|---|---|---|
| 0 | Environment and repository foundations | 1 week |
| 1 | Product discovery and requirements | 1–2 weeks |
| 2 | Architecture, ADRs and technical spikes | 2 weeks |
| 3 | Walking skeleton (end-to-end, ugly, deployable) | 1–2 weeks |
| 4 | Download engine MVP | 4 weeks |
| 5 | Desktop UI MVP | 3 weeks |
| 6 | Browser integration | 3 weeks |
| 7 | Queues, scheduler, categories | 2 weeks |
| 8 | Media (video/audio) capture | 3 weeks |
| 9 | Site grabber | 2 weeks |
| 10 | Hardening: security, performance, accessibility, i18n | 3 weeks |
| 11 | Packaging and release engineering | 2 weeks |
| 12 | Private and public beta | 4–6 weeks |
| 13 | General availability (1.0) and operations | ongoing |

These are estimates, not commitments. Re-estimate at the end of Phase 2, when the spikes have reduced the unknowns.

---

## Phase 0 — Environment and repository foundations

**Goal:** every engineer can clone, build, test and run the project with one command, and every change goes through the same checks.

### 0.1 Workstation setup

| Tool | Why | Install / check |
|---|---|---|
| `jac` 0.40.2 | compiler, runtime, test runner, LSP, desktop builder | already installed: `jac --version` |
| Git + GitHub CLI | version control, PRs, releases | `sudo apt install git gh` then `gh auth login` |
| VS Code + Jac extension | editing, LSP diagnostics (`jac lsp`) | install the Jac extension from the Marketplace |
| WebKitGTK + C toolchain | the desktop target embeds the OS webview | `jac setup --toolchain desktop` (it prints the `apt` command it needs) |
| Node.js LTS + pnpm | browser extension build | via `fnm` or `nvm`; pin the version in `.nvmrc` |
| ffmpeg | merging separate audio/video streams | `sudo apt install ffmpeg` |
| ClamAV (optional) | post-download virus scan feature | `sudo apt install clamav clamav-daemon` |
| Docker | reproducible test servers (HTTP/FTP/proxy fault injection) | you are already in the `docker` group |
| pre-commit | runs formatters/linters before each commit | `pipx install pre-commit` |

**Python environments:** deactivate any other project's virtualenv before working here. Jac manages this project's own environment in `.jac/venv`. Never `pip install` into it by hand; use `jac install --pypi <pkg>` so the dependency lands in `jac.toml` and `jac.lock`.

### 0.2 Repository and conventions

1. `git init`, create the **public** GitHub repository `dennisovich534/jdm` (public from day one, so upstream Jac issues can link to real code), and set `main` as the protected default branch.
2. **Branch protection on `main`:** require a PR, one approving review, green CI, linear history (squash merge), and no force-push.
3. **Branching model:** trunk-based development. Use short-lived `feat/…`, `fix/…`, `chore/…` branches (under ~2 days) and hide unfinished features behind feature flags.
4. **Commits:** [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`). These drive automatic changelogs and version bumps later.
5. **Versioning:** SemVer. `0.x` until GA.
6. **License:** MIT (decided 2026-11-30, D19). Keep ffmpeg as a separate program we call, not linked in, and check each new dependency's license in review. Record it as ADR-0007.
7. Repository hygiene files:
   - `README.md`: what it is, screenshot, install, build from source
   - `CONTRIBUTING.md`: setup, branching, commit style, how to run tests
   - `CODE_OF_CONDUCT.md`: Contributor Covenant
   - `SECURITY.md`: how to report vulnerabilities privately
   - `LICENSE`
   - `CHANGELOG.md`: generated, never hand-edited
   - `.github/ISSUE_TEMPLATE/` (bug, feature), `.github/pull_request_template.md`, `CODEOWNERS`
   - `.editorconfig`, `.gitignore` (include `.jac/`, `dist/`, `node_modules/`)
8. **Project tracking:** GitHub Projects board with columns Backlog → Ready → In progress → In review → Done, one milestone per phase, and labels for `type/*`, `area/*` and `priority/*`.

### 0.3 Scaffold the Jac workspace

```bash
cd ~/idm
jac create --kind service          # base project; becomes the daemon app
jac create --app desktop --kind desktop
jac create --app cli --kind cli
```

Then restructure into the layout in §2.3 and run `jac check .` and `jac test` until both are green on the empty project.

### 0.4 Continuous integration (GitHub Actions)

Run on every PR and on every push to `main`:

| Job | Command | Fails the build when |
|---|---|---|
| Format | `jac fmt . --check` | any file is unformatted |
| Type check | `jac check .` (or `jac build --check_only`) | any type or placement error |
| Unit + integration tests | `jac test -j 4` | any test fails |
| Extension lint/test | `pnpm lint && pnpm test` in `extension/` | ESLint/Vitest failures |
| Dependency audit | `pip-audit` on `jac.lock` deps, `pnpm audit` | known CVE at high severity |
| Secret scan | `gitleaks` | committed secrets |
| SAST | Semgrep (Python rules apply to generated code poorly, so focus it on `extension/` and shell scripts); CodeQL for JS/TS | high-severity finding |
| Build | `jac build --all` | any app fails to build |

Plus **Renovate** or **Dependabot** for weekly dependency PRs, and a **pinned Jac version** in CI. Jac is moving fast (0.40 already shipped migrations like `jac fix placement`), so upgrade Jac on purpose in its own PR, never by accident.

### 0.5 Definition of Done (applies to every ticket from now on)

- [ ] Code merged through a reviewed PR with green CI
- [ ] Unit tests for new logic; integration test if it crosses a boundary (network, disk, IPC)
- [ ] `jac check` clean, no new warnings
- [ ] User-facing text goes through the i18n layer (from Phase 5)
- [ ] Docs updated (user docs or ADR if a decision was made)
- [ ] No new telemetry, network call or permission without a privacy review

**Exit gate:** a new engineer goes from `git clone` to a passing `jac test` in under 15 minutes by following `CONTRIBUTING.md`.

---

## Phase 1 — Product discovery and requirements

**Goal:** decide exactly what 1.0 is and, just as importantly, what it is not.

### 1.1 Activities

1. **Competitive analysis.** Install and use IDM (under Wine), Motrix, Persepolis, uGet, Gopeed, KGet, and `aria2c`/`yt-dlp` on the command line. For each, note strengths, weaknesses, and what Linux users complain about (Reddit, GitHub issues, Flathub reviews).
2. **Personas.** For example:
   - *Power downloader:* large files, flaky connection, wants resume and scheduling.
   - *Media collector:* saves videos and podcasts from many sites.
   - *Sysadmin/developer:* wants a CLI and scriptable API.
3. **User stories with acceptance criteria** (Given/When/Then), grouped into epics: Engine, Desktop UI, Browser, Queues & Scheduler, Media, Grabber, CLI, Settings.
4. **Feature prioritization (MoSCoW)** against the IDM feature inventory:

| Priority | Features |
|---|---|
| **Must (1.0)** | Segmented HTTP/HTTPS downloads with dynamic re-segmentation; pause/resume across restarts; resume-capability detection; retry with backoff; global and per-download speed limits; categories with auto-sort folders; duplicate-file handling; main download list (sort/filter/search); progress view with per-segment bar; browser extension for Chromium and Firefox (link capture, context menu, file-type rules, exceptions); clipboard monitoring; queues with concurrency limits; scheduler (start/stop times, days); after-queue actions (shutdown/suspend via logind); notifications; CLI (`jdm add/list/pause/resume`); import/export download list; site logins (stored in the OS keyring); proxy support (system and manual, HTTP/SOCKS) |
| **Should (1.x)** | Media panel and stream grabbing (HLS/DASH via `yt-dlp`), audio/video merging (ffmpeg); expired-link refresh; batch download with URL patterns; checksum verification (MD5/SHA-1/SHA-256); antivirus scan hook (ClamAV); periodic sync queue; FTP |
| **Could (2.x)** | Site grabber (spidering with depth/type/size filters); themes; tray speed indicator; `by llm()` assist features (e.g. "name and categorize this download", natural-language scheduling) |
| **Won't** | Windows/macOS builds for 1.0, dial-up disconnect, Internet Explorer support, registry-based settings, DRM circumvention of any kind |

5. **Non-functional requirements (NFRs)**, written as measurable numbers:
   - Saturates a 1 Gbit/s link on a single large file with 16 segments.
   - Survives `kill -9` at any moment with no corrupted completed bytes, and resumes with at most 5 s of lost progress.
   - Idle daemon: under 60 MB RSS and under 1% CPU.
   - UI shows 10,000 entries in the download list without dropping below 60 fps scrolling.
   - Cold start of the desktop window under 2 s.
   - Accessibility: WCAG 2.2 AA in the UI and fully usable by keyboard.
   - Privacy: no network calls except the user's downloads and an opt-in update check.
6. **Legal and policy review:**
   - Naming and trademark search for the final name.
   - Media downloading: respect site terms, never bypass DRM, put a clear disclaimer in the docs, and follow browser-store policies (the Chrome Web Store rejects extensions that download from YouTube, so the media panel may need to be Firefox-only or opt-in there; verify current policy).
   - Licenses of every dependency are compatible with your chosen license.

### 1.2 Deliverables

- `docs/product/PRD.md`: problem, personas, scope, NFRs, success metrics
- `docs/product/user-stories.md`, or the stories as GitHub issues
- Prioritized backlog on the project board, with Phase 4–9 milestones populated

**Exit gate:** the PRD is reviewed and the MVP scope is frozen. Changes after this point go through a lightweight change request (an issue labelled `scope-change`).

---

## Phase 2 — Architecture, ADRs and technical spikes

**Goal:** choose an architecture you can defend, and prove the risky parts work before building on them.

### 2.1 Architecture overview

A download manager must keep working when its window is closed: the scheduler fires at 2 a.m., and the browser extension hands off links at any time. So the engine runs in a **background daemon**, and the UI and CLI are clients of it.

```
┌────────────────┐   ┌────────────────┐   ┌─────────────────────────┐
│ Desktop app    │   │ CLI (jdm)      │   │ Browser extension (MV3) │
│ Jac desktop    │   │ Jac cli app    │   │ TypeScript              │
│ kind, WebKitGTK│   │                │   │ Chromium + Firefox      │
└──────┬─────────┘   └──────┬─────────┘   └──────────┬──────────────┘
       │ HTTP + SSE         │ HTTP                   │ Native messaging
       │ (loopback, token)  │ (loopback, token)      │ host → loopback
       └─────────────┬──────┴────────────────────────┘
                     ▼
        ┌──────────────────────────────────┐
        │ jdm-daemon  (Jac service app)    │  systemd --user unit
        │  ├─ API layer: def:protect/      │  binds 127.0.0.1 only
        │  │   walker:protect endpoints    │
        │  ├─ Scheduler & queue manager    │
        │  ├─ Download engine (asyncio)    │
        │  │   segments · ranges · retries │
        │  ├─ Media adapter (yt-dlp lib)   │
        │  ├─ Post-processing: ffmpeg,     │
        │  │   hashes, ClamAV, move/rename │
        │  └─ Persistence: Jac graph       │
        └──────────────────────────────────┘
```

Why each Jaseci piece:

| Component | Jac feature used | Why it fits |
|---|---|---|
| Daemon API | `service` app; `def:protect`/`walker:protect` become HTTP endpoints | typed endpoints and Swagger at `/docs` for free |
| Live progress | streaming endpoints (a reported generator becomes SSE frames) | one push channel for the UI, no polling |
| State model | nodes and edges (`Download`, `Queue`, `Category`, `SiteLogin`) persisted from `root`; segment offsets are a field on `Download`, not nodes (ADR-0003) | the domain is a graph: queues contain downloads, categories own them, grabber projects spawn trees of links |
| Queue/scheduler logic | walkers traversing the queue graph | "start the next N eligible downloads in queue Q" is a traversal |
| Desktop UI | `desktop` app kind: Jac client components (React) in WebKitGTK, one native binary | one language for UI and server; no Electron |
| OS integration | `@jac/desktop` plugins: `dialog`, `notification`, `fs`, `clipboard`, `path` | folder pickers, notifications, clipboard monitoring |
| CLI | `cli` app in the same workspace, importing the daemon's endpoints through generated bridges | type-checked together with the daemon by `jac check` |
| AI extras (2.x) | `by llm()` | optional, off by default, local model via `jac model` for privacy |

### 2.2 Architecture Decision Records (ADRs)

Write one short ADR (`docs/adr/NNNN-title.md`: Context, Decision, Consequences) for each of these:

1. **ADR-0001:** daemon + thin clients rather than an engine embedded in the desktop app. The desktop kind's default `backend = "embedded"` runs the server only while the window is open, which breaks scheduling and browser capture. The desktop app instead points `[desktop] backend` at the daemon's loopback URL.
2. **ADR-0002:** HTTP client library. Candidates: `httpx` (async, HTTP/2) vs `aiohttp`. Decide with the Spike S1 benchmark.
3. **ADR-0003:** persistence strategy. Durable state (downloads, queues, settings) lives in the Jac graph. Hot progress counters are kept in memory and checkpointed every ~2 s, never written per chunk. Decided with Spike S2: segment offsets live on the `Download` node, and the daemon keeps its own Postgres folder (`JAC_PG_HOME`).
4. **ADR-0004:** IPC security model: loopback-only bind, per-install random token, and browser handoff through a native messaging host (no open port for web pages to probe).
5. **ADR-0005:** credentials go in the Secret Service (GNOME Keyring/KWallet via the `keyring` library), never in the graph or config files.
6. **ADR-0006:** media extraction delegates to `yt-dlp` as a library dependency rather than reimplementing site extractors.
7. **ADR-0007:** license choice (from Phase 0).
8. **ADR-0008:** packaging targets (Flatpak primary, AppImage and `.deb` secondary).

### 2.3 Repository layout

```
idm/
├── jac.toml                 # workspace: [apps.daemon], [apps.desktop], [apps.cli]
├── jac.lock
├── core/                    # shared domain code, no UI
│   ├── model/               # node/edge declarations (Download, Queue, Category…)
│   ├── engine/              # segmenter, range fetcher, writer, retry policy
│   ├── protocols/           # http, ftp, media (yt-dlp adapter)
│   ├── scheduler/
│   ├── postprocess/         # merge, checksum, antivirus, move
│   └── platform/            # keyring, logind (shutdown/suspend), xdg paths
├── apps/
│   ├── daemon/              # service entry-point + endpoints
│   ├── desktop/             # client components, pages, routing
│   └── cli/
├── extension/               # MV3 WebExtension (TypeScript, Vite)
├── native-host/             # native messaging host manifest + small bridge
├── packaging/               # flatpak/, appimage/, deb/, systemd/
├── tests/                   # cross-app integration + e2e
│   └── fixtures/servers/    # docker-compose: nginx, vsftpd, toxiproxy
└── docs/                    # PRD, ADRs, user guide, runbooks
```

Adopt `jac arch` (`archwire.jac`) to declare allowed module dependencies, for example `core/` may never import `apps/`, so the compiler enforces the layering.

### 2.4 Technical spikes (time-boxed: 1–3 days each, throwaway code)

| Spike | Question | Pass criterion |
|---|---|---|
| S1 Engine throughput | Can async Jac + `httpx`/`aiohttp` with N range requests writing via `os.pwrite` to a preallocated file saturate the link? | ≥ 90% of `aria2c -x16` throughput on the same file |
| S2 Persistence load | How often can we checkpoint segment state to the Jac graph without hurting throughput? | checkpoint every 2 s with 50 active downloads costs < 5% throughput |
| S3 Desktop shell | Does a `desktop` app with `backend` set to a loopback daemon URL build, launch and stream SSE on this machine (WebKitGTK)? | window shows live counter from the daemon |
| S4 Browser handoff | MV3 extension → native messaging host → daemon, on both Chrome and Firefox | a captured link appears in the daemon within 300 ms |
| S5 yt-dlp | Call `yt-dlp` as a library from Jac, list formats, and download with progress hooks | progress events arrive in the daemon |
| S6 Packaging | Can the relocatable `.jac/client/desktop/` output be wrapped into a Flatpak (GNOME runtime provides WebKitGTK) and an AppImage? | installs and runs on a clean VM |

For each spike: a one-page write-up, and an ADR update if it changes a decision. **Every Jac problem you hit goes through the Jac issue track** (see the decision review doc): minimal repro in `~/jiNNN-repro`, a JI entry, a `# JI-NNN` workaround comment plus a canary test, then jac-upstream-dupcheck, jac-issue-verifier, jac-issue-reviewer, and a report to `jaseci-labs/jac`.

### 2.5 Threat model (STRIDE, one session)

Key threats to design against from the start:

- **Spoofing:** a malicious web page or local process calls the daemon API. *Mitigations:* loopback bind, token auth, a CORS allow-list that only includes the desktop origin, native messaging for the extension.
- **Tampering:** a hostile server sends a path traversal in `Content-Disposition` (`../../.bashrc`). *Mitigation:* sanitize file names, and never write outside the chosen folder.
- **Information disclosure:** credentials or cookies leaking into logs. *Mitigation:* redaction in the logger, and secrets kept only in the keyring.
- **Denial of service:** a server that never ends a response or sends a huge `Content-Length` that fills the disk. *Mitigation:* check free space before preallocating, and use timeouts.
- **Elevation:** after-queue "run program" executes arbitrary commands. *Mitigation:* explicit user confirmation, no shell interpolation.

**Exit gate:** all ADRs accepted, all spikes passed (or failing ones have an accepted alternative), threat model reviewed, backlog re-estimated.

---

## Phase 3 — Walking skeleton

**Goal:** a thin slice through every layer, built, tested and packaged by CI, before any real feature work. Every later feature then plugs into a working pipeline.

Scope:
- Daemon: `add_download(url)` performs a **single-connection** download, and `list_downloads()` returns it.
- Desktop: one page with a URL box and a list that updates over SSE.
- CLI: `jdm add <url>` and `jdm list`.
- Extension: right-click "Download with JDM" sends the URL through the native host.
- systemd user unit starts the daemon at login.
- CI builds a nightly Flatpak or AppImage artifact.
- An end-to-end test does this: start the daemon, add a URL served by the test nginx container, and assert the file's SHA-256.

**Exit gate:** a nightly artifact can be installed on a clean VM and downloads a file from the browser. The result is ugly, but it is real.

---

## Phase 4 — Download engine MVP

**Goal:** the core of the product. Correct first, then fast.

### 4.1 Design

- **Probe:** a `HEAD` request, falling back to `GET` with `Range: bytes=0-0`, to learn the size, `Accept-Ranges`, `ETag`/`Last-Modified` (for resume validation) and the file name (`Content-Disposition` → URL path → MIME type).
- **Preallocate** `name.jdm-part` with `os.posix_fallocate` after checking free space.
- **Dynamic segmentation:** start with K segments. When a worker finishes, split the largest remaining segment in half and hand the second half to the idle worker. Keep a minimum segment size (for example 1 MiB) so work isn't split too fine.
- **Workers:** one asyncio task per connection, streaming chunks and writing with `os.pwrite` at the segment offset. Disk writes go through a bounded thread pool so they don't block the event loop.
- **Durability:** checkpoint segment progress (offset written and `fsync`ed) to the graph every ~2 s and on pause. On resume, revalidate with `If-Range: <ETag>`. If the file changed on the server, restart with a warning.
- **Retry policy:** exponential backoff with jitter. Retryable: timeouts, 5xx, connection resets. Fatal: 404/410, or 403 after a refresh attempt.
- **Rate limiting:** a token bucket, both global and per download, shared by all workers.
- **Completion:** verify the size (and the hash if one was provided), rename `.jdm-part` to the final name atomically, then run the post-processing pipeline.
- **Proxy and authentication:** system proxy from the environment and GNOME settings, manual HTTP/SOCKS5 proxies, and Basic/Digest authentication. NTLM/Kerberos are behind a "Should" flag.

### 4.2 Testing (follow the test pyramid)

- **Unit tests (`jac test`):** segment splitting math, file-name sanitization (including a fuzz corpus of hostile names), the retry state machine, the token bucket, Content-Disposition parsing (RFC 6266 test vectors).
- **Property-based tests (Hypothesis via Python interop):** for any sequence of splits, pauses and resumes, the segments cover `[0, size)` exactly once.
- **Integration tests against Docker fixtures:**
  - nginx with ranges, without ranges, and with a changing `ETag`
  - a server that drops connections at random (toxiproxy: latency, bandwidth limits, resets)
  - redirects, a slow-loris server, wrong `Content-Length`, HTTP/2
- **Crash-consistency test:** `kill -9` the daemon at 1,000 random points during a download, restart, and resume. The final SHA-256 must match every time. This test proves the core promise of the product. Run it nightly.
- **Benchmarks:** a throughput regression suite in CI (nightly, on a dedicated runner) compared with `aria2c`, failing if throughput drops more than 10% from the last release.

**Exit gate:** all NFRs for throughput and crash safety met, crash-consistency test green for 7 consecutive nights.

---

## Phase 5 — Desktop UI MVP

**Goal:** a polished, accessible main window.

- **Design first:** wireframes, then a clickable prototype (Figma or a Jac web page), then a usability test with 3–5 people from your personas before building.
- Use **jac-shadcn** (`jac create --use jac-shadcn` patterns, `jac retheme`) for consistent, accessible components, light and dark themes following the system preference, and Tailwind tokens.
- **Screens:** main list (virtualized table with columns, sort, filter, search, and a category sidebar), add-download dialog, per-download progress panel (segment visualization bar), completion toast, settings (General, Connection, Proxy, Categories, Site logins, Browser, Scheduler, Advanced), and an about page with licenses.
- **State:** a single client store fed by one SSE stream from the daemon, sending diff events instead of the full list, so the UI scales to 10,000 rows.
- **OS integration** through `@jac/desktop`: `dialog.open_file` for folders, `notification.send`, `clipboard.read` for clipboard monitoring, and `path.data`. Keep `[desktop.plugins]` locked down to least privilege: `shell` stays deny-all, and `fs` is limited to the download folders.
- **Tray icon:** check what the desktop kind supports. If there's no support, run a small StatusNotifierItem helper (a D-Bus tray item), and record the decision in an ADR.
- **i18n:** externalize every string from day one (English first, and the structure ready for community translations through Weblate).
- **Accessibility:** keyboard navigation for everything, visible focus, ARIA roles on the table, screen-reader test with Orca, and contrast checked in both themes.
- **Tests:** component tests, plus E2E UI tests that drive the web build with Playwright against a test daemon. The same client code runs in the desktop shell, so this covers most of it. Add a manual smoke checklist for the real WebKitGTK window.

**Exit gate:** usability test tasks are completed without help by at least 4 of 5 participants, the accessibility audit passes, and the 10,000-row performance NFR is met.

---

## Phase 6 — Browser integration

- **Extension (Manifest V3, TypeScript, one codebase):** built for Chromium and Firefox, using `webextension-polyfill`.
  - Capture downloads with `chrome.downloads.onDeterminingFilename`/`onCreated`: cancel the browser's download and hand it to the daemon with the URL, referrer, cookies for that URL (with the `cookies` permission, requested only when needed), user agent and file name.
  - Context menus: "Download with JDM" and "Download all links with JDM" (a content script collects links, and a picker dialog filters them by type).
  - Rules for which file types to capture, a site exception list, and modifier-key overrides (hold Alt to skip capture).
  - Request only the permissions you need, and explain each one in the store listing.
- **Native messaging host:** a small executable (it can be a Jac `cli` or native binary) registered through manifests in `~/.config/google-chrome/NativeMessagingHosts/`, `~/.mozilla/native-messaging-hosts/` and the Chromium/Brave/Vivaldi equivalents. The installer and Flatpak need special handling here: Flatpak browsers require extra portal work, so document the supported setups.
- **Tests:** extension unit tests (Vitest), plus E2E tests that load the unpacked extension in Playwright (Chromium) and web-ext (Firefox) against fixture pages.
- **Store submission prep:** listing, screenshots and privacy policy. Start review early, because store review can take weeks.

**Exit gate:** capture works in Chrome, Firefox, Brave and Edge on Linux, and the extensions are submitted for review.

---

## Phase 7 — Queues, scheduler, categories

- **Graph model:** `Queue` nodes with ordered `InQueue` edges to `Download` nodes, `Category` nodes with match rules (extensions and MIME types) and target folders, and a `Schedule` node attached to each queue.
- **Scheduler:** a single daemon task that wakes at the next due time (no polling). It must handle the time-zone and DST changes and the system resuming from suspend (listen for logind `PrepareForSleep`).
- **After-queue actions:** shutdown, suspend or hibernate through `org.freedesktop.login1` over D-Bus (no root needed), quit, or run a user command after explicit confirmation.
- **Sync queue:** periodically re-check `ETag`/`Last-Modified` and redownload a file if it changed.
- **Batch download:** URL patterns such as `file_[001-100].zip`, with a preview of the generated URLs before adding.
- **Import/export:** a plain list of URLs, plus a JSON format with all metadata.
- **Tests:** scheduler logic with an injectable clock (no real waiting in tests), DST boundary tests, and suspend/resume simulation.

---

## Phase 8 — Media capture

- **`yt-dlp` adapter:** list formats, pick by quality, download with progress hooks mapped onto JDM's progress events, and merge with ffmpeg. Because `yt-dlp` updates often when sites change, ship it as an **updatable component**, separate from app releases (with checksum verification).
- **Browser side:** a content script detects `<video>`/`<audio>` elements and media requests (`webRequest` observation of m3u8/mpd/media MIME types), and shows a small "Download" overlay. This is **opt-in per site**, and limited by store policy (see Phase 1 legal notes).
- **Explicitly out of scope:** DRM-protected streams (Widevine and similar). Detect them and tell the user the stream can't be downloaded.
- **Tests:** recorded fixture manifests (HLS/DASH) served locally. Never run CI against live sites, because they are flaky and may violate terms of service.

---

## Phase 9 — Site grabber (can move to 2.x)

- Grabber projects are a graph: `GrabProject` → `Page` → `Link` nodes, and walkers do the crawl (depth limit, same-host rule, include/exclude patterns, size filters).
- Respect `robots.txt` by default, use polite per-host concurrency, and set a clear user agent.
- Rewrite links for offline browsing as a post-processing step.

---

## Phase 10 — Hardening

| Area | Activities |
|---|---|
| **Security** | Re-run the threat model against the real code; fuzz the parsers (headers, file names, URL patterns, native-messaging JSON); check that the API rejects requests without a token, from other origins, and with oversized bodies; make sure license and advisory checks pass (`pip-licenses`, `pip-audit`, `pnpm audit`); get an external review of the extension and the IPC if budget allows |
| **Performance** | Profile the daemon (py-spy) under 50 concurrent downloads; memory soak test (24 h, no growth); UI profiling at 10,000 rows. Only if profiling proves a hot path (for example, hashing very large files) consider moving it to a Jac `--native` module |
| **Reliability** | Run chaos tests nightly (network partitions, full disk, permission denied, file deleted mid-download); every failure must end in a clear user-facing error state, never a crash |
| **Observability (local)** | Structured JSON logs with rotation in `$XDG_STATE_HOME/jdm/logs`; a "Copy diagnostics" button that bundles logs with secrets redacted; optional, opt-in crash reporting (for example, self-hosted Sentry/GlitchTip) and no telemetry by default |
| **Accessibility/i18n** | Full audit, pseudo-localization test (long strings, RTL) |
| **Data migration** | Jac graph schema evolution tests: open a store from every previous release and upgrade it. Never lose a user's download history |

**Exit gate:** zero open P0/P1 bugs; security findings fixed or accepted with an explicit sign-off.

---

## Phase 11 — Packaging and release engineering

The Jac desktop build produces a **relocatable directory** (`.jac/client/desktop/`: binary, `dist/`, `app.jab`, `libwebview.so`). Per-OS packaging and signing in Jac itself is still in progress upstream, so wrap that directory yourself:

| Format | Notes |
|---|---|
| **Flatpak (primary)** | On the GNOME runtime, which includes WebKitGTK; the manifest lives in `packaging/flatpak/`; publish to Flathub; sandbox permissions: network, the download folder (`xdg-download`) via portals, notifications, and `org.freedesktop.login1` talk access for shutdown/suspend |
| **AppImage** | For users without Flatpak; bundles WebKitGTK carefully, or relies on the system copy and documents that |
| **.deb / .rpm** | Built with `nfpm`; declare dependencies on `libwebkit2gtk`, `ffmpeg` and `python3.12` according to what the build embeds; host an APT repo later |
| **systemd user unit** | `jdm-daemon.service`, enabled on first run and restarted on failure |
| **Desktop integration** | `.desktop` file, AppStream `metainfo.xml` (needed for software centers), icons at all sizes, and `x-scheme-handler` if you add a `jdm://` URL scheme |

Release pipeline (GitHub Actions, triggered by a tag):

1. **release-please** opens a release PR from Conventional Commits (version bump + CHANGELOG).
2. When it merges: build on a clean runner for each format → run the smoke E2E tests against the packaged artifact → generate an **SBOM** (`syft`) → **sign** artifacts (`cosign` or GPG) and publish checksums → create a GitHub Release → submit to Flathub → upload extension builds to the Chrome Web Store and AMO.
3. **Reproducible builds:** pinned Jac version, `jac install --frozen`, pinned base images, so the same tag produces the same artifact.
4. **Update channel:** Flatpak and distro packages update themselves. The AppImage uses `zsync` update information. In-app, offer only "a new version is available" (opt-in check), never silent self-replacement.

**Exit gate:** a release candidate installed from each package format passes the smoke checklist on fresh Ubuntu LTS, Fedora and Arch VMs, plus a GNOME and a KDE session.

---

## Phase 12 — Beta

1. **Private beta (2–3 weeks):** 10–30 invited users, a feedback form, a weekly bug triage meeting, and a beta Flatpak branch.
2. **Public beta (2–4 weeks):** announce on r/linux, Fediverse, Hacker News "Show HN" and relevant forums; GitHub Discussions for support.
3. **Triage rules:** P0 = data loss, security or crash on start, fixed within 24 h with a hotfix release; P1 = core feature broken, fixed in the next beta; P2+ = backlog.
4. **Release criteria for 1.0:** no open P0/P1, crash-free sessions above 99.5% (from opt-in reports), all Must features verified, and documentation complete.

---

## Phase 13 — GA (1.0) and ongoing operations

- **Launch:** release notes, website (static site, can be a Jac `web-static` app), docs site (user guide, FAQ, troubleshooting, CLI reference), store listings live.
- **Cadence:** a minor release every 6–8 weeks, patch releases as needed, and `yt-dlp` component updates whenever sites change.
- **Support:** GitHub issue templates, a `needs-repro` label, saved replies, and a public roadmap.
- **Security:** a private advisory process (GitHub Security Advisories), a target of fixing critical issues within 7 days, and CVE requests when needed.
- **Maintenance:** Renovate PRs reviewed weekly; a Jac upgrade every minor release, in its own PR with `jac fix` migrations, the full test suite and a crash-consistency run; dependency license review every quarter.
- **Retrospectives:** after every phase and every incident (blameless format), with action items tracked as issues.
- **Roadmap after 1.0:** FTP/SFTP, the site grabber (if deferred), BitTorrent/magnet links through an `aria2`/libtorrent adapter, Windows/macOS builds (the Jac desktop target supports both, but must be built natively on each OS), sync of settings between machines, and optional `by llm()` features running on a local model.

---

## Appendix A — Key risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Jac is pre-1.0 and changes fast (breaking changes, new migrations) | High | Medium | pin the version; upgrade in dedicated PRs; keep `core/` engine logic thin and testable; log and report upstream bugs with minimal repros |
| Desktop target packaging/signing still in progress upstream | High | Medium | Spike S6 early; wrap the relocatable output ourselves |
| Throughput of async Python under Jac falls short | Medium | High | Spike S1 before committing; fall back to a native module or embedded `aria2` RPC for the transfer layer only |
| Graph persistence too slow for frequent checkpoints | Medium | Medium | Spike S2; in-memory progress with periodic checkpoints; separate append-only journal if needed |
| Browser store rejects media features | High | Medium | media overlay opt-in, Firefox-first, core link capture kept separate |
| Site extractors break | Certain | Medium | `yt-dlp` as an independently updatable component |
| Flatpak sandbox blocks native messaging | Medium | High | document supported browser setups; test early in Phase 6; ship `.deb`/AppImage alternatives |

## Appendix B — Command cheat-sheet

```bash
jac check .                 # type-check the whole workspace
jac fmt . --check           # formatting gate (CI)
jac fmt .                   # format (never --lintfix: it deletes statements, JI-029)
jac test                    # all tests;  jac test daemon  → one app
jac test -x --resume        # fix-and-continue from the last failure
jac run daemon              # run the daemon locally
jac run --dev desktop       # desktop window with hot reload
jac build --all             # build every app
jac install --pypi httpx    # add a Python dependency (recorded in jac.toml/jac.lock)
jac install --frozen        # CI: install exactly what jac.lock says
jac guide <topic>           # bundled docs (jac-desktop-app, jac-testing, jac-sv-streaming…)
```

## Appendix C — First two weeks, concretely

1. Deactivate the stray virtualenv; run `jac setup --toolchain desktop`; install Node, ffmpeg, Docker, pre-commit.
2. `git init`, push to GitHub, set branch protection, add the hygiene files.
3. Scaffold the workspace (§0.3), make `jac check` and `jac test` pass, and add the CI workflow.
4. Write ADR-0001 (daemon architecture) and ADR-0007 (license).
5. Start the Phase 1 competitive analysis while running Spikes S1 and S3 in parallel. They carry the most risk, so get answers early.
