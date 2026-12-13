# Architecture decision records

One file per decision: context, decision, consequences. ADR-0001 to ADR-0008 follow the list in
the engineering plan (section 2.2), and each names the decision (D1 to D19) in the plan review doc that
it settles. Decisions outside that list use their D number (ADR-0017; the license, listed there as ADR-0007, is ADR-0019). A decision gets its ADR when it is settled;
the rest are still "proposed" and are settled phase by phase.

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-daemon-and-thin-clients.md) | A background daemon owns every download; the desktop app, CLI and extension are thin clients | Accepted |
| [0002](0002-http-client-aiohttp.md) | The engine uses aiohttp for HTTP (spike S1) | Accepted |
| [0003](0003-persistence-checkpoints.md) | Durable state in the Jac graph; progress checkpointed every 2 s (spike S2) | Accepted |
| [0004](0004-local-api-security.md) | Loopback only, one local account made at first run, every endpoint needs a token (D7) | Proposed |
| [0017](0017-shared-jac-issue-log.md) | Jac issues go in the shared jac-issues log | Accepted |
| [0019](0019-mit-license.md) | MIT license | Accepted |
