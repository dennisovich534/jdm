# ADR-0019: MIT license

- **Status:** Accepted (2026-11-30)

## Context

The license decides who may reuse JDM's code and on what terms, and which dependencies we may take.

## Decision

JDM is released under the MIT license.

## Consequences

- Anyone may reuse the code, including in closed-source products.
- Dependencies must have licenses compatible with distributing an MIT-licensed app. `yt-dlp`
  (Unlicense) is compatible. ffmpeg is run as a separate program, not linked in, so its GPL/LGPL
  terms don't extend to JDM.
- Each new dependency's license is checked in review.
