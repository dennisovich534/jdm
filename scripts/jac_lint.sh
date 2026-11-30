#!/usr/bin/env bash
# `jac check --lint` exits 0 even when it reports violations (JI-010), so fail
# ourselves when it prints a finding (⚠) or an error (✖).
# Usage: scripts/jac_lint.sh [paths...]   (defaults to the whole project)
set -uo pipefail
out="$(jac check --lint "${@:-.}" 2>&1)"; rc=$?
printf '%s\n' "$out"
if (( rc != 0 )) || grep -qE '^(⚠|✖|\[(WARNING|ERROR)\])' <<<"$out"; then
    echo "jac lint: violations found" >&2
    exit 1
fi
