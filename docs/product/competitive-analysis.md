# Competitive analysis

What already exists for downloading on Linux, what users ask those tools for, and what JDM takes
from that. Figures were collected from GitHub on 2026-11-30.

## The field

| Tool | Platform | License | Engine | Activity (latest release) | Stars | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| Internet Download Manager | Windows only (Wine on Linux) | proprietary | own | maintained | n/a | the reference for features; no native Linux build |
| [Motrix](https://github.com/agalwood/Motrix) | Linux, macOS, Windows | MIT | aria2 | v2.4.8, 2026-11-27 | 59k | Electron UI over aria2; browser capture through a separate extension |
| [Gopeed](https://github.com/GopeedLab/gopeed) | Linux, macOS, Windows, Android, iOS | GPL-3.0 | own (Go) | v2.0.0, 2026-11-25 | 28k | Flutter UI, extension system, HTTP and BitTorrent |
| [Persepolis](https://github.com/persepolisdm/persepolis) | Linux, macOS, Windows | GPL-3.0 | aria2 + yt-dlp | 5.2.0, 2025-07-14 | 7.5k | Python/Qt; scheduler and queues; slowing down |
| [uGet](https://github.com/ugetdm/uget) | Linux, Windows | not stated on GitHub | own + aria2 plugin | no GitHub release; last push 2024-10 | 0.2k | GTK; long-standing Linux option, little recent activity |
| [aria2](https://github.com/aria2/aria2) | command line | GPL-2.0 | itself | 1.37.0, 2023-11-15 | 44k | the engine behind several GUIs; no release in three years |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | command line | Unlicense | itself | 2026.11.23 | 212k | the standard for media sites; JDM will use it as a library (ADR to come, D11) |

## What users ask for

The most-upvoted open requests on the three most active GUI projects (as of 2026-11-30):

| Request | Seen in | JDM |
| --- | --- | --- |
| Speed limit (global) | Gopeed [#879](https://github.com/GopeedLab/gopeed/issues/879), Persepolis [#508](https://github.com/persepolisdm/persepolis/issues/508) | Must |
| Confirm before taking over a browser download | Motrix [#995](https://github.com/agalwood/Motrix/issues/995) ("Critical") | Must |
| Notification when a download finishes | Gopeed [#571](https://github.com/GopeedLab/gopeed/issues/571) | Must |
| Sort downloads into folders by file type | Motrix [#1131](https://github.com/agalwood/Motrix/issues/1131) | Must |
| Use the system proxy | Motrix [#807](https://github.com/agalwood/Motrix/issues/807) | Must |
| Concurrent download limit per queue | Persepolis [#405](https://github.com/persepolisdm/persepolis/issues/405) | Must |
| Checksum verification | Persepolis [#346](https://github.com/persepolisdm/persepolis/issues/346) | Should |
| Downloads that stall without progress | Gopeed [#1288](https://github.com/GopeedLab/gopeed/issues/1288) | Must (the engine's stall detection and retry) |
| Remote management / aria2-compatible RPC | Gopeed [#594](https://github.com/GopeedLab/gopeed/issues/594), Persepolis [#244](https://github.com/persepolisdm/persepolis/issues/244), [#514](https://github.com/persepolisdm/persepolis/issues/514) | Could (the daemon's API makes it possible later) |
| Cloud file hosts (Google Drive, MEGA) | Persepolis [#559](https://github.com/persepolisdm/persepolis/issues/559), Motrix [#1257](https://github.com/agalwood/Motrix/issues/1257) | Could |
| RSS feeds | Motrix [#268](https://github.com/agalwood/Motrix/issues/268), Gopeed [#578](https://github.com/GopeedLab/gopeed/issues/578) | Could |
| BitTorrent v2, anti-leech peer blocking | Motrix [#1020](https://github.com/agalwood/Motrix/issues/1020), [#570](https://github.com/agalwood/Motrix/issues/570), Gopeed [#859](https://github.com/GopeedLab/gopeed/issues/859) | Won't (1.0); torrents are out of scope |
| Portable or mobile builds | Persepolis [#279](https://github.com/persepolisdm/persepolis/issues/279), Motrix [#1823](https://github.com/agalwood/Motrix/issues/1823) | Won't (1.0) |

## Where JDM can stand out

1. **Crash-safe resume as a guarantee, not a hope.** JDM tests it: kill the process at random points
   and require byte-identical results (NFR-2).
2. **A daemon that keeps working with the window closed,** with a CLI and a real API from day one
   (ADR-0001). Most GUIs here stop when their window closes or depend on an external aria2 process.
3. **Linux-first integration:** Flatpak, systemd user service, Secret Service for logins, logind for
   shutdown after a queue, XDG paths.
4. **Asking before taking over a browser download,** with per-site rules, which the most-requested
   Motrix issue asks for.

Not yet done: hands-on use of each tool. That needs a desktop session and goes into the beta-readiness
review (Phase 12) as a side-by-side test.
