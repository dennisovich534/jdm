# JDM product requirements (1.0)

- **Status:** draft for review (2026-11-30). Scope freezes when this is approved; later changes go
  through an issue labelled `scope-change`.
- **Inputs:** [competitive analysis](competitive-analysis.md), the
  [engineering plan](../ENGINEERING_PLAN.md), [ADRs](../adr/).

## 1. Problem

Linux has no download manager that is both dependable and well integrated. IDM is Windows-only.
The open-source GUIs mostly wrap aria2, stop working when their window closes, and leave crash
safety, browser hand-off and desktop integration uneven. Users ask for the basics: speed limits,
asking before taking over a browser download, notifications, sorting by file type, the system proxy.

## 2. Goals

1. **A download manager people can rely on daily on Linux.** Measured by the NFRs below and the
   release criteria.
2. **A map of the Jaseci stack's rough edges.** Every Jac issue we hit is logged, verified and, where
   worth it, reported upstream (ADR-0017). Measured by issues logged, reported and fixed.

## 3. Users

| Persona | Who | Needs most |
| --- | --- | --- |
| **The power downloader** | downloads large files (ISOs, datasets, games) on an unreliable connection | resume that never loses progress, speed, queues, scheduling at night |
| **The everyday browser user** | clicks download links in Chrome or Firefox | JDM takes over downloads without fuss, asks when unsure, sorts files, notifies when done |
| **The terminal user** | developer or sysadmin | a `jdm` CLI and API to script downloads, same engine as the GUI |

## 4. Scope

User stories with acceptance criteria live in one GitHub issue per area:
[engine #2](https://github.com/dennisovich534/jdm/issues/2),
[files #3](https://github.com/dennisovich534/jdm/issues/3),
[queues #4](https://github.com/dennisovich534/jdm/issues/4),
[desktop UI #5](https://github.com/dennisovich534/jdm/issues/5),
[browser #6](https://github.com/dennisovich534/jdm/issues/6),
[CLI #7](https://github.com/dennisovich534/jdm/issues/7),
[data and privacy #8](https://github.com/dennisovich534/jdm/issues/8),
[media #9](https://github.com/dennisovich534/jdm/issues/9) (Should).

### Must (1.0)

| Area | Requirement |
| --- | --- |
| Engine | Segmented HTTP/HTTPS downloads with dynamic re-segmentation; resume after pause, crash or reboot; detect whether the server can resume; retries with backoff; stall detection |
| Engine | Global and per-download speed limits |
| Engine | Proxy: system settings, manual HTTP/SOCKS5 |
| Files | Categories with a folder each, chosen by file type; duplicate-name handling; atomic rename on completion |
| Queues | Queues with a concurrency limit; scheduler (start/stop times, days); after-queue actions (shutdown, suspend) through logind |
| Desktop UI | Download list (sort, filter, search); progress view with per-segment bar; add-download dialog; settings; light and dark theme; keyboard accessible |
| Desktop UI | Notification when a download finishes or fails |
| Browser | Extension for Chromium-based browsers and Firefox: capture by file type, context menu, per-site exceptions, **ask before taking over** (configurable) |
| Browser | Clipboard monitoring (off by default) |
| CLI | `jdm add`, `list`, `pause`, `resume`, `remove` against the daemon |
| Data | Import and export of the download list; site logins stored in the OS keyring |

### Should (1.x)

Media capture (HLS/DASH via yt-dlp) and audio/video merging (ffmpeg); expired-link refresh; batch
downloads from URL patterns; checksum verification (MD5, SHA-1, SHA-256); antivirus hook (ClamAV);
periodic sync of changed files; FTP.

### Could (2.x)

Site grabber; remote management (a web UI or aria2-compatible RPC over the daemon's API); cloud file
hosts; RSS feeds; themes; optional `by llm()` helpers on a local model (D15).

### Won't (1.0)

BitTorrent; Windows and macOS builds; portable and mobile builds; dial-up and Internet Explorer
features; anything that bypasses DRM.

## 5. Non-functional requirements

| ID | Requirement | How it's checked |
| --- | --- | --- |
| NFR-1 | Throughput: a single large file with 16 segments reaches at least 90% of `aria2c -x16` on the same link | nightly benchmark |
| NFR-2 | Crash safety: after `kill -9` at any point, a resumed download is byte-identical (SHA-256), losing at most 5 s of progress | nightly crash test, 1,000 random kill points |
| NFR-3 | Idle daemon: under 60 MB RSS and 1% CPU (to be confirmed by spike S2, which measures Jac's embedded store) | soak test |
| NFR-4 | The download list stays smooth (60 fps scrolling) with 10,000 entries | UI performance test |
| NFR-5 | The desktop window opens in under 2 s | startup timing |
| NFR-6 | Accessibility: WCAG 2.2 AA, usable by keyboard alone, works with the Orca screen reader | audit before beta |
| NFR-7 | Privacy: no network traffic except the user's downloads and an opt-in update check; no telemetry by default | traffic capture in CI |
| NFR-8 | Security: the daemon listens on 127.0.0.1 only and every client authenticates (ADR-0001, D7) | API tests |

## 6. Success metrics

| Goal | Metric | Target for 1.0 |
| --- | --- | --- |
| App | Crash-free sessions (opt-in reports) during beta | 99.5% or more |
| App | Release criteria met (no open P0/P1, all Must items verified) | yes |
| App | Beta users | 30 or more, across at least 3 distributions |
| Jac | Jac issues logged, each verified on the latest release | every one we hit |
| Jac | High-impact issues reported upstream, with a fix PR where we can | all of them |

## 7. Legal and policy

- **Name:** "JDM" needs a trademark search before the beta (owner: maintainer).
- **License:** MIT (ADR-0019). Each new dependency's license is checked in review.
- **Media sites:** respect site terms; never bypass DRM; detect DRM-protected streams and say they
  can't be downloaded.
- **Browser stores:** the Chrome Web Store may reject YouTube downloading. The media overlay will be
  opt-in, with Firefox first. Check the current policy before submitting.

## 8. Decisions

- **Beta distributions (decided 2026-11-30):** Ubuntu LTS, Fedora and Arch first.
- **Beta packages (decided 2026-11-30):** not Flatpak-only. The beta ships a Flatpak
  plus native packages (`.deb` for Ubuntu, `.rpm` for Fedora, an AUR package for Arch), so a tester
  whose browser hand-off fails in the sandbox can switch to a native install. Phase 6 confirms which
  browser setups work with the Flatpak.
