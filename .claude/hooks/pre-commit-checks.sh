#!/bin/bash
# PreToolUse hook (Bash): runs `mix lint` and the full test suite before
# Claude runs `git commit`; blocks the commit (exit 2) and reports failures.
# Skipped when every changed file is docs, CI, container, or tooling config.

cmd=$(jq -r ".tool_input.command // empty")
grep -Eq '(^|[;&|(]|[[:space:]])git([[:space:]][^;&|]*)?[[:space:]]commit([[:space:]]|$)' <<<"$cmd" || exit 0

cd "$CLAUDE_PROJECT_DIR" || exit 0

# All changes, staged or not, since `git add && git commit` stages after this runs.
changed=$( (git diff HEAD --name-only; git ls-files --others --exclude-standard) | sort -u)
# Paths that cannot affect lint or the test suite.
skip='\.md$|^docs/|^\.claude/|^\.github/|^\.devcontainer/|^\.vscode/|^rel/'
skip+='|^\.gitignore$|^\.dockerignore$|^Dockerfile$|compose\.yaml$|^fly\.toml$'
if ! grep -Ev "$skip" <<<"$changed" | grep -q .; then
  exit 0
fi

if ! out=$(mix lint 2>&1); then
  { echo "Commit blocked: mix lint failed."; tail -n 60 <<<"$out"; } >&2
  exit 2
fi

if ! out=$(mix test 2>&1); then
  out=$(sed $'s/\x1b\\[[0-9;]*[A-Za-z]//g' <<<"$out")
  { echo "Commit blocked: tests failed."; grep -E -A 20 '^ +[0-9]+\) ' <<<"$out" | head -n 150; tail -n 5 <<<"$out"; } >&2
  exit 2
fi
