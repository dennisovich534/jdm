# Spike S2: persistence load

- **Date:** 2026-12-02
- **Question:** how often can the daemon save download progress to the Jac graph without slowing
  the downloads?
- **Pass criterion:** saving every 2 s with 50 active downloads costs less than 5% throughput.
- **Result: pass, with a catch.** Saving every 2 s cost no measurable throughput on a
  rate-limited link. But each save (`commit()`) blocks the program for 150 to 570 ms, and its cost
  grows with the number of nodes changed. Feeds [ADR-0003](../adr/0003-persistence-checkpoints.md).

## Setup

Same machine, server and libraries as [S1](S1-engine-throughput.md) (2 cores, Jac 0.40.2,
aiohttp 3.14.5), plus Jac's embedded PostgreSQL 18, which `jac run` starts on its own.

| Part | What |
| --- | --- |
| Downloads | 50 at once, 4 segments each (200 connections), 16 MiB per file, 800 MiB in all |
| Graph | one `Download` node per file and one `Segment` node per segment, under `root`: 250 nodes |
| Live counters | a plain list, updated after every 64 KiB `os.pwrite` |
| Checkpoint | every N seconds: copy the counters into the 250 nodes, then `commit()` |
| Baseline | the same run with no checkpoints |
| Link "throttled" | 128 KiB/s per connection, 40 ms before each response: at most 25 MiB/s in all |
| Link "open" | no limit; client and server compete for the 2 cores |
| Event-loop lag | a task that sleeps 50 ms in a loop and records how late it wakes up |

## Results

Two rounds, run back to back. Every file's SHA-256 matched in every run.

**Throttled link** (the realistic case: the network is the limit):

| Checkpoint every | MiB/s (round 1, 2) | CPU (s) | `commit()` median / p95 (ms) | Worst event-loop lag (ms) |
| --- | --- | --- | --- | --- |
| never | 24.0, 24.4 | 4.3, 6.1 | n/a | 86, 129 |
| **2 s** | **25.1, 25.2** | 5.2, 4.6 | 334 / 567, 166 / 422 | 1,038, 446 |
| 0.5 s | 25.2, 25.1 | 8.0, 7.9 | 153 / 273, 148 / 228 | 497, 380 |
| 0.1 s | 24.9, 24.9 | 15.1, 15.3 | 148 / 203, 143 / 210 | 460, 363 |

**Open link:** CPU-bound and noisy. With no checkpoints the two rounds gave 86 and 125 MiB/s,
and timers already woke up 1.6 to 2.2 s late. Round 2 with 2 s checkpoints gave 122 MiB/s (2%
below its baseline), round 1 gave 71 against 86. These runs say little beyond "the machine was
saturated".

**`commit()` cost against the number of changed nodes** (1,000 nodes in the graph, median of 5;
`commitsize.jac`):

| Nodes changed | 0 | 1 | 10 | 50 | 250 | 1,000 |
| --- | --- | --- | --- | --- | --- | --- |
| `commit()` (ms) | 7 | 15 | 22 | 43 | 149 | 608 |

About 7 ms fixed plus 0.6 ms per changed node.

**Crash test:** a run with 2 s checkpoints was killed with `kill -9` mid-download, twice. A fresh
`jac run` then read the graph back:

| Killed at | Saved progress | Last checkpoint before the kill |
| --- | --- | --- |
| ~20 s | 47% (7 checkpoints) | 2.4 s |
| ~27 s | 75% (11 checkpoints) | 0.8 s |

In both, each download's total equalled the sum of its segments: no half-written checkpoint.

## What it means

- **2 s checkpoints pass the criterion.** On the throttled link, throughput with checkpoints was
  within noise of the baseline (if anything higher). Extra CPU was under 1 s per 32 s run.
- **`commit()` blocks.** It is synchronous, so while it runs nothing else in the daemon does:
  no API reply, no progress event, no reads from sockets. With 250 changed nodes that is about
  150 ms when idle and up to about 0.5 s when the CPU is busy. Every 2 s that is noticeable but
  tolerable; with many more downloads it would not be.
- **Cost scales with nodes changed,** not with data size. Writing fewer nodes is the lever: one
  node per active download instead of one per segment cuts 250 writes to 50, about 43 ms by the
  table above (projected, not run in the full benchmark).
- **A checkpoint that returned is on disk.** The embedded Postgres runs with
  `synchronous_commit = on`, and the crash tests lost at most the time since the last checkpoint.
- **Where the data lives.** By default Jac keeps every project's graph in one shared Postgres
  cluster under `~/.cache/jac/pg`. Jac's own cache cleanup doesn't touch it, but users and
  cleaning tools treat `~/.cache` as disposable. `JAC_PG_HOME` moves it (tested on 0.40.2: the
  graph was created and kept in the new folder, and `jac db stop` stops that server).

## Not tested

- Power loss. `kill -9` keeps the operating system's page cache, so file bytes written with
  `pwrite` survive. After a power cut they may not, while the checkpoint says they were written.
  The engine must `fdatasync` the files before committing a checkpoint; that cost is not measured.
- Running `commit()` off the event loop (a `flow` thread), and whether Jac allows it safely.
- More than 50 downloads, queues and settings in the same graph, and a slow disk.

## Jac issues found

- **Candidate (Medium, performance):** `commit()` costs about 0.6 ms per changed node and blocks
  the asyncio event loop while it runs. Logged in the shared issue log's candidates; it needs a
  minimal repro and a profile before it becomes a JI entry.
- Seen again: JI-068 (the aiohttp cast) and the "unmarked declarations … not served" warning on a
  plain script (candidate from S1).

## Reproduce

Spike code is outside the repository (`~/jdm-spikes/s2`): `bench.jac`, `commitsize.jac`,
`crash.sh`, and S1's `server.py`.

```bash
python server.py blob.bin --port 8083 --rate-kib 128 --latency-ms 40   # throttled
jac run bench.jac http://127.0.0.1:8083/file --interval 2 --sha256 <sha of first 16 MiB>
jac run bench.jac --verify          # read back what the graph holds
jac run commitsize.jac
```
