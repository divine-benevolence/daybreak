#!/bin/bash
# Shows why Daybreak can't read your usage. Prints no email, token or key,
# and saves the same text to build/diagnose.txt.
cd "$(dirname "$0")" || exit 1
mkdir -p build
exec > >(tee build/diagnose.txt) 2>&1

ask() { "$@" -p "/usage" --output-format json --no-session-persistence </dev/null 2>&1 | head -c 3000; echo; }

date
echo "== claude on your PATH"
which -a claude
CLAUDE="$(command -v claude)"
[ -n "$CLAUDE" ] || { echo "none"; exit 1; }
"$CLAUDE" --version

echo "== settings (names only, no values)"
env | cut -d= -f1 | grep -E '^(ANTHROPIC|CLAUDE)' || echo "none"
echo "CLAUDE_CONFIG_DIR is ${CLAUDE_CONFIG_DIR:-not set}"

echo "== sign-in"
"$CLAUDE" auth status 2>&1 | grep -E '"(loggedIn|authMethod|apiProvider|subscriptionType)"'

echo "== /usage as Terminal sees it"
ask "$CLAUDE"

echo "== /usage as an app sees it"
ask env -i HOME="$HOME" USER="$USER" LOGNAME="$USER" SHELL="$SHELL" TMPDIR="$TMPDIR" \
  PATH="$(dirname "$CLAUDE"):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" "$CLAUDE"

echo "== /usage from Daybreak's own folder"
mkdir -p "$HOME/Library/Application Support/Daybreak"
(cd "$HOME/Library/Application Support/Daybreak" && ask "$CLAUDE")

echo "== what Daybreak reads from your shell (it waits 10 seconds at most)"
SECONDS=0
"$SHELL" -ilc 'printf "\nclaude is %s\nCLAUDE_CONFIG_DIR is %s\n" "$(command -v claude)" "${CLAUDE_CONFIG_DIR:-not set}"' </dev/null 2>/dev/null | grep -E '^(claude|CLAUDE_CONFIG_DIR) is '
echo "took $SECONDS seconds"

echo "== Daybreak"
pgrep -x Daybreak >/dev/null && echo "running" || echo "not running"
