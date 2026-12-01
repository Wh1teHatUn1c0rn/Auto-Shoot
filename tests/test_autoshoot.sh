#!/usr/bin/env bash
# Tests for autoshoot.sh: drives the menu with scripted answers through every option that
# needs neither sudo nor network services, then checks the output and the audit report.
# Run from the repository root: bash tests/test_autoshoot.sh
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/autoshoot.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK" || exit 1
pass=0; fail=0
check() {   # check NAME CONDITION...
    local name=$1; shift
    if "$@"; then pass=$((pass + 1)); echo "  ok    $name"; else fail=$((fail + 1)); echo "  FAIL  $name"; fi
}
contains() { grep -q -- "$1" "$WORK/out.txt"; }

# 2 uptime, 3 disk, 4 network, 10 processes, 11 remote (localhost), 12 report, 99 invalid, 9 repair declined, 0 exit
printf '2\n\n3\n\n4\n\n10\n\n11\nlocalhost\n\n12\n\n99\n\n9\nno\n\n0\n' \
    | TERM=dumb timeout 120 bash "$SCRIPT" > "$WORK/out.txt" 2> "$WORK/err.txt"
code=$?

echo "autoshoot.sh tests (bash $BASH_VERSION)"
check "menu exits with code 0 on option 0"         test "$code" -eq 0
check "no shell errors"                             bash -c "! grep -E 'command not found|syntax error|unbound variable' '$WORK/err.txt'"
check "uptime and load average"                     contains "Load average (1, 5, 15 min):"
check "disk usage table"                            contains "Filesystem"
check "network check reports a result"              bash -c "grep -E 'Internet \(IP\): (reachable|unreachable)' '$WORK/out.txt' >/dev/null"
check "top processes listed"                        contains "Top 10 processes by CPU usage:"
check "remote access test gives a verdict"          bash -c "grep -E 'TCP 22 on localhost: (open|not reachable)' '$WORK/out.txt' >/dev/null"
check "invalid choice rejected"                     contains "Invalid choice. Pick a number from the menu."
check "repair cancelled without YES"                contains "Cancelled."
check "audit report written"                        bash -c "ls '$WORK'/audit_report_*.txt >/dev/null 2>&1"
check "report has sections, no literal \\n"         bash -c "grep -q 'Disk usage:' '$WORK'/audit_report_*.txt && ! grep -q '\\\\n' '$WORK'/audit_report_*.txt"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
