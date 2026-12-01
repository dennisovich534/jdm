# ADR-0002: aiohttp is the engine's HTTP client

- **Status:** Accepted (2026-12-02)

## Context

The download engine fetches byte ranges of a file over several connections at once, on
asyncio. Jac has no HTTP client of its own, so the engine uses a Python library. The candidates were
`httpx` (async, optional HTTP/2) and `aiohttp`. Spike S1 measured both from Jac against
`aria2c -x16` on the same 512 MiB file ([write-up](../spikes/S1-engine-throughput.md)).

## Decision

The engine uses **aiohttp** for HTTP and HTTPS.

## Why

- **Both are fast enough.** On a rate-limited link both kept 16 connections full and matched
  aria2c (30 to 31 MiB/s against 30), so speed alone does not decide it.
- **aiohttp uses a third of the CPU:** about 2 to 3 s per 512 MiB against about 6 s for httpx, in
  every run. The daemon runs all day next to the user's other programs, and on fast links or many
  downloads at once, CPU per byte is what limits it.
- **HTTP/2 brings little here.** A segmented download wants several separate connections; HTTP/2
  multiplexes requests over one connection, so it does not add bandwidth for this use.

## Consequences

- `aiohttp` becomes a dependency of the daemon (`jac install --pypi aiohttp`). Its license
  (Apache-2.0 and MIT) fits ours (ADR-0019).
- Until upstream fixes JI-068 ([jaseci-labs/jac#11036](https://github.com/jaseci-labs/jac/issues/11036)),
  the `iter_chunked` loop needs one cast, `data = chunk as bytes;`, marked `# JI-068`, with a canary
  test that fails once the cast is no longer needed.
- If HTTP/2 becomes worth having later (for example, many small files from one host), we revisit
  this ADR rather than mix two clients.
- FTP is out of scope for this decision; it gets its own library choice when FTP support is built.
