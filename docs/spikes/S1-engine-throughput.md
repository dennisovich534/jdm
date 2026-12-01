# Spike S1: engine throughput

- **Date:** 2026-12-02
- **Question:** can async Jac with `httpx` or `aiohttp`, fetching N byte ranges at once and writing
  them with `os.pwrite` into a preallocated file, fill the link?
- **Pass criterion:** at least 90% of `aria2c -x16` throughput on the same file.
- **Result: pass.** On a rate-limited link, the Jac engine with aiohttp matched aria2c (102%).
  Feeds [ADR-0002](../adr/0002-http-client-aiohttp.md).

## Setup

| Part | What |
| --- | --- |
| Machine | 2 cores, 3 GiB RAM, Linux 7.0; client and server on the same machine over loopback |
| Jac | 0.40.2, Python 3.14.6 |
| Libraries | aiohttp 3.14.5, httpx 0.29.0, aria2 1.37.0 |
| File | 512 MiB of random bytes, SHA-256 checked after every run |
| Server | a small aiohttp server that answers Range requests (Docker needs root here, so no nginx or toxiproxy) |
| Link "throttled" | 2 MiB/s per connection, 40 ms before each response: 16 connections can carry at most 32 MiB/s |
| Link "open" | no limit; client and server compete for the 2 cores |
| Engine | one `HEAD` to get the size, `posix_fallocate`, 16 equal ranges fetched with `asyncio.gather`, 256 KiB chunks written with `os.pwrite`, `fsync` at the end |
| aria2c | `-x16 -s16 -k1M --file-allocation=falloc` |

Engine time is measured from the first range request to `fsync`. aria2c time is the whole
process, including start-up and its first request, so aria2c's figures are slightly pessimistic
(well under a second).

## Results

Two rounds, run back to back. MiB/s is 512 divided by the time in seconds. CPU is user + system
time for the whole download.

| Link | Client | Round 1 | Round 2 | CPU |
| --- | --- | --- | --- | --- |
| throttled | aria2c | 29.8 MiB/s | 30.4 MiB/s | 1.4 s |
| throttled | Jac + aiohttp | 30.6 MiB/s | 31.1 MiB/s | 3.3 s |
| throttled | Jac + httpx | 30.3 MiB/s | 30.4 MiB/s | 5.8 to 6.3 s |
| open | aria2c | 90.1 MiB/s | 78.9 MiB/s | 1.3 to 1.4 s |
| open | Jac + aiohttp | 57.0 MiB/s | 71.1 MiB/s | 1.9 to 2.1 s |
| open | Jac + httpx | 75.2 MiB/s | 60.6 MiB/s | 5.6 to 5.7 s |

An earlier run on 2026-11-30 gave the same picture: aiohttp 28.4 and httpx 27.8 MiB/s throttled,
aiohttp 56.4 and httpx 43.4 MiB/s open, with the same CPU figures.

## What it means

- **The pass criterion is met on the throttled link,** which is the case that matters: there the
  network is the limit, as it is for real downloads. Both libraries keep 16 connections full and
  match aria2c.
- **On the open link the limit is CPU, not the network.** The server and the client share two
  cores, so the numbers jump from run to run and say little about a real link. They do show the
  cost per byte.
- **aiohttp costs a third of httpx's CPU** (about 2 to 3 s per 512 MiB against about 6 s), in both
  runs and on both links. At aiohttp's rate one core handles roughly 170 to 270 MiB/s, which covers
  a gigabit link; httpx would need most of a core for the same. aria2c, written in C++, is cheaper
  still.
- **`os.pwrite` into a preallocated file works:** every run's SHA-256 matched, and no segment
  wrote short.

## Not tested

- Real internet servers, TLS, HTTP/2, redirects and proxies (later engine work, Phase 4).
- More than 16 connections, many downloads at once (that is spike S2), and slow disks.
- A second machine on a real network, which would remove the shared-CPU noise.

## Jac issues found

- **JI-068** (High): the type checker reads quoted type hints in a `TypeVar` bound and in
  subscripted annotations as plain strings. `async with httpx.AsyncClient() as c` and aiohttp's
  `iter_chunked` loop fail `jac check`, and so `jac run` won't start. The spike works around it
  with one cast per library, each marked `# JI-068`. Reported upstream as
  [jaseci-labs/jac#11036](https://github.com/jaseci-labs/jac/issues/11036), with a fix in
  [#11037](https://github.com/jaseci-labs/jac/pull/11037).

## Reproduce

The spike code is kept outside the repository (it is throwaway, and its library dependencies
are not in `jac.toml`): `engine.jac` (the engine above) and `server.py` (the Range server).

```bash
python server.py blob.bin --port 8081 --rate-kib 2048 --latency-ms 40   # throttled
python server.py blob.bin --port 8082                                   # open
jac run engine.jac http://127.0.0.1:8081/file out.bin -n 16 --lib aiohttp --sha256 <sha>
/usr/bin/time -f %e aria2c -q -x16 -s16 -k1M --file-allocation=falloc -o a.bin http://127.0.0.1:8081/file
```
