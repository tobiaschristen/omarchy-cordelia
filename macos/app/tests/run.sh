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
    # With Cordelia's display on: the window again, with what `cordelia msg log --json` printed,
    # saved and made up by hand: fixtures/<name>.display.json. The dump never runs that command.
    [ -f "fixtures/$name.display.json" ] && check "$name-window-text" "$("$BIN" --dump-window "${logs[@]}" \
        ${status[@]+"${status[@]}"} --display-file "fixtures/$name.display.json" --now 2026-12-21T12:00:00Z --zone UTC)"
    # The same once the person opened the list of what they have read: with what `cordelia msg log
    # --read --json` printed, saved and made up by hand: fixtures/<name>.read.json.
    [ -f "fixtures/$name.read.json" ] && check "$name-window-read" "$("$BIN" --dump-window "${logs[@]}" \
        ${status[@]+"${status[@]}"} --display-file "fixtures/$name.display.json" --read-file "fixtures/$name.read.json" \
        --now 2026-12-21T12:00:00Z --zone UTC)"
done
# A read of a later form than this menu knows: the window shows no text from it, and says so.
check display-newer-window "$("$BIN" --dump-window --log-file fixtures/display-text.msglog.txt \
    --status-file fixtures/display-text.status.json --display-file fixtures/display-newer.display.json \
    --now 2026-12-21T12:00:00Z --zone UTC)"
# What the window runs for Cordelia's display: the read, a mark of each kind, and the switch.
# Nothing is run, and a value that is not one of the read's is never given to the command.
check display-commands "$("$BIN" --dump-display-commands)"
# One message waits in a shared channel, and this device has written there since. The status does
# not count what this device sent, so the one that waits is the other person's.
check answered-window "$("$BIN" --dump-window --log-file fixtures/answered.log.txt \
    --status-file fixtures/messages-markdown.status.json --now 2026-12-21T12:00:00Z --zone UTC)"
# The Messages window for the sample, which --show-sample-window opens.
check window-sample "$("$BIN" --dump-window --sample --now 2026-12-21T12:00:00Z --zone UTC)"
# When the window asks Cordelia, and when it lets an answer go: only while it is open.
check window-asks "$("$BIN" --dump-window-asks)"
# The script of the terminal that marks messages as read: from the window, it goes back there as it ends.
check terminal "$("$BIN" --dump-terminal)"
# How long a click's command may take. The first sync of a folder can take over three minutes.
check limits "$("$BIN" --dump-limits)"
# The keys that the windows take, such as Command-W for Close: the menus that the app is given,
# read back. No key is pressed.
check keys "$("$BIN" --dump-keys)"
# The colours of the Messages window, for a dark look and a light one, and how each label reads.
check colours "$("$BIN" --dump-colours)"
# A reply from a card: where it goes, which folders' agents may send it, and what the command is given.
check reply "$("$BIN" --dump-reply)"
# The same, run against stand-ins for the command: one that prints what it was given and what it
# read, one that refuses, and one that ends before it has read anything.
dir=$(mktemp -d)
printf '%s\n' '#!/bin/bash' 'printf "given:"; printf " [%s]" "$@"; printf "\nread: %s\n" "$(cat)"' > "$dir/prints"
printf '%s\n' '#!/bin/bash' 'cat > /dev/null' 'echo "work: this agent writes no more here until a person reads its messages." >&2' 'exit 1' > "$dir/refuses"
printf '%s\n' '#!/bin/bash' 'exit 3' > "$dir/ends"
chmod +x "$dir/prints" "$dir/refuses" "$dir/ends"
reply=(--folder /Users/alex/work --channel design-notes --id 33333333333333333333333333333333 --answers --ask
       --re owner/repo#7 --text "No objections.
The window first is right.")
check reply-run "$("$BIN" --dump-reply-run --command "$dir/prints" "${reply[@]}")
$("$BIN" --dump-reply-run --command "$dir/refuses" "${reply[@]}")
$("$BIN" --dump-reply-run --command "$dir/ends" "${reply[@]}")"
rm -rf "$dir"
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
