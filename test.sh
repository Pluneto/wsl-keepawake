#!/usr/bin/env bash
# check() evals its test string, so the variables and functions it names are used there.
# shellcheck disable=SC2016,SC2034,SC2329
# Automated checks for `awake`. Exits 0 when all pass.
set -u
cd "$(dirname "$(readlink -f "$0")")" || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
ok()   { echo "PASS  $1"; }
bad()  { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

alive() { tasklist.exe /FI "PID eq $1" /NH 2>/dev/null | tr -d '\r' | grep -qw "$1"; }
gone_within_5s() {
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do alive "$1" || return 0; sleep 0.5; done
  return 1
}
helper_pid() {  # wait up to 15 s for the debug line in file $1, print the pid
  local i
  for _ in $(seq 30); do
    grep -ao 'helper pid [0-9]*' "$1" 2>/dev/null | awk '{print $3; exit}' | grep . && return 0
    sleep 0.5
  done
  return 1
}

# Exit codes and arguments
./awake true;                 check "exit code 0"          '[[ $? -eq 0 ]]'
./awake bash -c 'exit 7';     check "exit code 7"          '[[ $? -eq 7 ]]'
out=$(./awake printf '%s\n' "a b"); check "arguments unchanged" '[[ $out == "a b" ]]'

# Helper holds during the command and is gone after it finishes
AWAKE_DEBUG=1 ./awake sleep 5 2>"$tmp/d1" &
p=$(helper_pid "$tmp/d1")
check "helper alive while command runs" 'alive "$p"'
wait
check "helper gone after command finishes" 'gone_within_5s "$p"'

# Wrapper killed with SIGKILL while its child lives on
AWAKE_DEBUG=1 ./awake sleep 600 2>"$tmp/d2" &
w=$!
p=$(helper_pid "$tmp/d2")
child=$(pgrep -P "$w" -x sleep)
kill -9 "$w"
check "helper gone after wrapper SIGKILL" 'gone_within_5s "$p"'
check "child survived the wrapper kill (so the test is real)" 'kill -0 "$child" 2>/dev/null'
kill "$child" 2>/dev/null

# Ctrl+C and typed input through a real pseudo-terminal. The pty runs in the
# foreground (background jobs start with SIGINT ignored); the key feeder notes
# whether the helper is alive just before the keys and 3 s after them.
pty() {  # pty <logfile> <command> <keys...>
  local log=$1 cmd=$2; shift 2
  { sleep 4
    hp=$(helper_pid "$log") && alive "$hp" && echo before >> "$log.alive"
    # shellcheck disable=SC2059  # the keys are printf escapes such as '\003' (Ctrl+C)
    for k in "$@"; do printf "$k"; sleep 1; done
    sleep 2
    [[ -n ${hp:-} ]] && alive "$hp" && echo after >> "$log.alive"
    sleep 2
  } | script -qfec "$cmd" "$log" >/dev/null 2>&1
}
was() { grep -qx "$2" "$1.alive" 2>/dev/null; }

pty "$tmp/p1" "AWAKE_DEBUG=1 ./awake sleep 600" '\003'
p=$(helper_pid "$tmp/p1")
check "before Ctrl+C on a command: helper alive" 'was "$tmp/p1" before'
check "Ctrl+C on a command: helper gone" '! was "$tmp/p1" after && gone_within_5s "$p"'

pty "$tmp/p2" "AWAKE_DEBUG=1 ./awake" '\003'
p=$(helper_pid "$tmp/p2")
check "before Ctrl+C on bare awake: helper alive" 'was "$tmp/p2" before'
check "Ctrl+C on bare awake: helper gone" '! was "$tmp/p2" after && gone_within_5s "$p"'

# A command that survives Ctrl+C (as Claude Code does when cancelling a turn)
# must keep the hold until it really exits.
pty "$tmp/p4" "AWAKE_DEBUG=1 ./awake bash -c \"trap '' INT; sleep 10\"" '\003'
p=$(helper_pid "$tmp/p4")
check "Ctrl+C inside a command that ignores it: hold kept" 'was "$tmp/p4" before && was "$tmp/p4" after'
check "...and released when that command exits" 'gone_within_5s "$p"'

pty "$tmp/p3" "./awake bash -c 'read -r x; echo \"got \$x\"'" 'hi\r'
check "typed input reaches the command" 'grep -aq "got hi" "$tmp/p3"'

echo
(( fails == 0 )) && echo "ALL PASS" || echo "$fails FAILED"
exit $(( fails > 0 ))
