# Jac canaries

Each canary pins one known Jac bug that JDM works around. It **passes while the bug exists** and
fails once a Jac release fixes it. A failing canary after a Jac upgrade is good news: re-verify the
issue, remove the workaround (find it by its `# JI-NNN` comment), then delete the canary.

One file per issue, named `ji_NNN_<slug>.jac` (never `test_*.jac`), with the entry's number and
the version it was last seen on in its docstring.
