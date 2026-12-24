#!/bin/bash
# Compares the menu the app would draw for each saved status with the menu it
# drew when the fixture was written. `run.sh --update` rewrites the expected
# files after a deliberate change; read the diff before committing it.
#
# A fixture is tests/fixtures/<name>.status.json. Beside it, if the case needs
# them: <name>.config.json for settings, and <name>.args for anything the
# status cannot say (--node-agent needs-approval, --stored-bytes N). The home
# directory is /Users/alex, unless <name>.args gives another with --home: the
# node-*.status.json cases are a real node's answers, made under the temporary
# home directory that its tests gave it.
set -uo pipefail
cd "$(dirname "$0")"
BIN=../build/Cordelia.app/Contents/MacOS/Cordelia
[ -x "$BIN" ] || { echo "build first: ../build.sh" >&2; exit 2; }
update=0; [ "${1:-}" = "--update" ] && update=1
fail=0; n=0
check() {   # a case's name, and what the app printed for it
    n=$((n + 1))
    if [ "$update" = 1 ]; then
        printf '%s\n' "$2" > "expected/$1.txt"
    elif ! diff -u "expected/$1.txt" <(printf '%s\n' "$2") > /dev/null 2>&1; then
        echo "FAIL $1"; diff -u "expected/$1.txt" <(printf '%s\n' "$2") | sed 's/^/    /'; fail=$((fail + 1))
    else
        echo "ok   $1"
    fi
}
for status in fixtures/*.status.json; do
    name=$(basename "$status" .status.json)
    config="fixtures/$name.config.json"; [ -f "$config" ] || config=/nonexistent/menubar.json
    extra=(); [ -f "fixtures/$name.args" ] && read -r -a extra < "fixtures/$name.args"
    # A case's own arguments come first: the app takes the first --home it is given.
    # A fixed clock, so that "Last change 4 days ago" reads the same on every run.
    got=$("$BIN" --dump-menu --status-file "$status" --config "$config" ${extra[@]+"${extra[@]}"} \
        --home /Users/alex --now 2026-12-21T12:00:00Z)
    check "$name" "$got"
done
# The page that "Read Messages as Markdown" opens, from what `cordelia msg log` printed with no
# terminal, saved: fixtures/<name>.msglog.txt, with <name>.msglog2.txt for a second folder, and
# <name>.status.json, where there is one, for the shared channels. The dump never runs
# `msg log`. A fixed clock and time zone, so that "As of" reads the same on every run.
for log in fixtures/*.msglog.txt; do
    name=$(basename "$log" .msglog.txt)
    logs=(--log-file "$log"); [ -f "fixtures/$name.msglog2.txt" ] && logs+=(--log-file "fixtures/$name.msglog2.txt")
    status=(); [ -f "fixtures/$name.status.json" ] && status=(--status-file "fixtures/$name.status.json")
    check "$name-page" "$("$BIN" --dump-messages "${logs[@]}" ${status[@]+"${status[@]}"} \
        --now 2026-12-21T12:00:00Z --zone UTC)"
    # The same answers in the Messages window, as text: what each card says.
    check "$name-window" "$("$BIN" --dump-window "${logs[@]}" ${status[@]+"${status[@]}"} \
        --now 2026-12-21T12:00:00Z --zone UTC)"
done
# The Messages window for the sample, and for each saved answer of the display read that
# seed-drill/cordelia-node#429 proposes: fixtures/<name>.display.json. No node has that read yet.
check window-sample "$("$BIN" --dump-window --sample --now 2026-12-21T12:00:00Z --zone UTC)"
for read in fixtures/*.display.json; do
    name=$(basename "$read" .display.json)
    check "$name-window" "$("$BIN" --dump-window --display-file "$read" --now 2026-12-21T12:00:00Z --zone UTC)"
done
# The window of release notes, for a saved answer of GitHub's list of releases, written by hand with
# made-up releases: fixtures/<name>.releases.json. The dump asks GitHub nothing. Once with a version
# that is among them, and once with one that is not.
for list in fixtures/*.releases.json; do
    name=$(basename "$list" .releases.json)
    check "$name-release-notes" "$("$BIN" --dump-release-notes --releases-file "$list" --installed 0.9.1 --zone UTC)"
    check "$name-release-notes-other" "$("$BIN" --dump-release-notes --releases-file "$list" --installed 0.8.0 --zone UTC)"
done
# "Add a Device" copies a command and runs nothing. The other device's key goes in only
# where the clipboard holds a key and nothing else, and never this device's own.
OTHER=cordelia_pk1studioqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq
OWN=cordelia_pk1thismacqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq
check add-device-key "$("$BIN" --dump-add-device --clipboard "  $OTHER
" --own "$OWN")"
check add-device-own "$("$BIN" --dump-add-device --clipboard "$OWN" --own "$OWN")"
check add-device-words "$("$BIN" --dump-add-device --clipboard "run this: $OTHER; rm -rf ~" --own "$OWN")"
check add-device-empty "$("$BIN" --dump-add-device --clipboard "" --own "$OWN")"
# The About window, which no saved status reaches: with a node to ask, and with none.
check about "$("$BIN" --dump-about --cli-version 0.2.0-alpha.10)"
check about-no-cli "$("$BIN" --dump-about --cli-version "")"
[ "$update" = 1 ] && { echo "wrote $n expected files"; exit 0; }
echo "$((n - fail)) of $n passed"
[ "$fail" = 0 ]
