# Contributing to JDM

## Setup

1. Install Jac 0.40.2 (the version pinned in `jac.toml`).
2. `jac install`
3. `jac check . && jac test -d .`
4. Optional: `pre-commit install` to run the same checks before each commit.

The desktop app needs WebKitGTK; `jac setup --toolchain desktop` installs its build dependencies.

**CPUs without AVX2:** the bun bundled with Jac crashes ("Illegal instruction") on these CPUs, which
breaks client and desktop builds. Swap in bun's baseline build inside the Jac runtime folder
(`~/.cache/jac/rt/<hash>/site/jaclang/client/_bun/bun`) after each Jac upgrade. Tracked as JI-002.

## Workflow

- `main` is protected. Work on short branches (`feat/...`, `fix/...`, `docs/...`, `chore/...`) and merge by squash PR.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`.
- A PR needs green CI and one review.

## Checks (what CI runs)

```bash
jac fmt . --check   # formatting
jac check .         # types and placement
jac test -d .          # all tests
```

Three Jac traps worth knowing:

- **Run `jac test -d .`, not bare `jac test` or `jac test .`.** In a workspace, bare `jac test` (and `jac test <app>`) runs only an app's entry module and its annex, silently skipping the rest; `jac test .` collects only `.test.jac` annexes, so standalone test files such as the canaries are skipped (JI-064).
- **Never run `jac fmt --lintfix`**, even though `jac fmt --check` suggests it: it can delete statements (JI-029). Use plain `jac fmt <files>` and read the diff.
- **Never name a test file `test_*.jac`.** Put tests in a `<module>.test.jac` annex beside the module.

## Definition of done

- Reviewed PR, green CI
- Tests for new logic, and an integration test when the change crosses the network, the disk or another process
- `jac check .` clean
- Docs or an ADR updated when a decision changed

## Found a problem in Jac itself?

That is half the point of this project, so don't route around it silently.

1. Reduce it to a minimal repro outside this repo.
2. Work around it here with a `# JI-NNN` comment at the workaround, and add a canary test in `tests/jac_canaries/` that passes while the bug exists.
3. The maintainers log it in the shared Jac issue log, check upstream for duplicates, verify it on the latest release, and report it to [jaseci-labs/jac](https://github.com/jaseci-labs/jac).

If you aren't a maintainer, open an issue here with the repro and we'll take it from there.

## Naming

Avoid names that Jac or JavaScript treat specially even when `jac check` accepts them, such as
`take` (JI-045) or `export` (JI-048).
