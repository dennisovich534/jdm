# ADR-0003: Durable state in the Jac graph, progress checkpointed every 2 s

- **Status:** Accepted (2026-12-02)

## Context

The daemon must remember downloads, queues and settings across restarts, and must resume a
download after a crash without starting over. Live progress changes many times a second per
connection. Jac persists nodes reachable from `root` to its embedded PostgreSQL when `commit()`
is called. Spike S2 measured the cost ([write-up](../spikes/S2-persistence-load.md)):
`commit()` takes about 7 ms plus 0.6 ms per changed node, blocks the event loop while it runs,
and is durable once it returns.

## Decision

1. **Durable state lives in the Jac graph:** downloads, queues, categories, settings.
2. **Live byte counters live in memory.** They are never written per chunk.
3. **A checkpoint every 2 s** copies the counters into the graph and calls `commit()`. Extra
   checkpoints happen when a download changes state (paused, finished, failed) and at shutdown.
4. **Write as few nodes as possible.** Segment offsets are a field on the `Download` node, not a
   node per segment, and a checkpoint touches only downloads whose progress changed. 50 active
   downloads then cost one commit of about 50 nodes (about 43 ms) instead of 250 (about 150 ms).
5. **File data reaches the disk before the checkpoint that describes it:** `fdatasync` each
   active file, then `commit()`. A saved offset never runs ahead of the bytes on disk.
6. **The daemon keeps its own data folder:** it sets `JAC_PG_HOME` to `$XDG_DATA_HOME/jdm`
   (normally `~/.local/share/jdm`), so its graph is not under `~/.cache` and not in the cluster
   shared with the user's other Jac projects.

## Consequences

- A crash or `kill -9` loses at most about 2 s of progress; resuming re-downloads that much.
- Every checkpoint pauses the daemon for tens of milliseconds (more under load), during which API
  replies and progress events wait. Acceptable at 50 downloads. If it hurts the UI, the options
  are: checkpoint less often when many downloads run, move `commit()` off the event loop (not yet
  tested), or an upstream fix for the per-node cost (logged as a Jac candidate).
- The daemon runs its own Postgres server (one more process, and its own copy of the Postgres
  distribution, about 100 MB). Packaging (ADR-0008) must account for it.
- The `fdatasync` cost per checkpoint is not measured yet; Phase 4 measures it with the real
  engine.
- Spike S2's model had a `Segment` node per segment; the real model in `core/model` puts segment
  offsets on `Download` instead.
