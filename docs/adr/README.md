# Architecture decision records

One file per decision: context, decision, consequences. ADR numbers match the decision numbers
(D1 to D19) in the plan review doc, so ADR-0001 is D1. A decision gets its ADR when it is settled;
the rest are still "proposed" and are settled phase by phase.

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-daemon-and-thin-clients.md) | A background daemon owns every download; the desktop app, CLI and extension are thin clients | Accepted |
| [0002](0002-http-client-aiohttp.md) | The engine uses aiohttp for HTTP (spike S1) | Accepted |
| [0003](0003-persistence-checkpoints.md) | Durable state in the Jac graph; progress checkpointed every 2 s (spike S2) | Accepted |
| [0017](0017-shared-jac-issue-log.md) | Jac issues go in the shared jac-issues log | Accepted |
| [0019](0019-mit-license.md) | MIT license | Accepted |
