# ADR-0017: Jac issues go in the shared jac-issues log

- **Status:** Accepted (2026-11-30)

## Context

Finding and reporting Jac issues is one of JDM's two goals. An issue log already existed inside
another project (AfriCinemas), with 63 entries and tooling that verifies, de-duplicates and
reviews entries before they are reported upstream.

## Decision

All Jac issues found in JDM go in the shared log, the private repository `dennisovich534/jac-issues`,
continuing its numbering (JI-064 onward), each with a `Found in: JDM` line. Repros live outside this
repo, in `~/jiNNN-repro`.

In this repo, each workaround carries a `# JI-NNN` comment, and each known bug we depend on has a
canary test in `tests/jac_canaries/`.

## Consequences

- One numbering and one place to search, whichever project finds the issue.
- The log is private, so a public reader of this repo sees JI numbers without the entries. Upstream
  reports on jaseci-labs/jac are public and carry the details once reported.
- Unreported security issues stay private until they are reported.
