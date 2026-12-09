#!/usr/bin/env bash
# port-check.sh - is a TCP port on this machine reachable from the internet?
#
# Asks a free open port checker to connect back to the public IP this script
# runs from, and prints open / closed / filtered for each port, with what to
# check. It can only test the machine it runs on: the checker never tests any
# other address. --self-test lists the ports this machine listens on, locally,
# without any network request.
#
#   curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- 22 443
#   ./port-check.sh 22 80 443
#   ./port-check.sh --self-test
#
# by VeloRDP (velordp.cloud) - MIT licence
# https://github.com/sexfrance/open-port-checker

set -uo pipefail
set -f # no globbing: nothing here needs it, and ports or addresses must never expand

VERSION="1.0.0"
API="${PORT_CHECK_API:-https://velordp.cloud/api/tools/port-check}"
MAX_PORTS=5
UA="port-check.sh/${VERSION} (+https://github.com/sexfrance/open-port-checker)"

# ----------------------------------------------------------------------------
# Output
# ----------------------------------------------------------------------------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m' C_RED=$'\033[31m' C_DIM=$'\033[2m' C_BOLD=$'\033[1m' C_OFF=$'\033[0m'
else
  C_GREEN="" C_YELLOW="" C_RED="" C_DIM="" C_BOLD="" C_OFF=""
fi

QUIET=0
say() { [[ $QUIET == 1 ]] || printf '%s\n' "$*"; }
err() { printf 'port-check: %s\n' "$*" >&2; }

usage() {
  cat <<EOF
port-check.sh ${VERSION} - check whether TCP ports on this machine are reachable from the internet

Usage:
  port-check.sh [options] PORT [PORT...]     test up to ${MAX_PORTS} TCP ports (22 80 443, or 22,80,443)
  port-check.sh --listening                  test the ports this machine listens on publicly
  port-check.sh --self-test                  list listening TCP ports on this machine (no network)

Options:
  -p, --ports LIST   ports to test, comma separated
  -l, --listening    test the ports this machine listens on (all or public addresses, up to ${MAX_PORTS})
  -s, --self-test    list listening TCP ports with ss (or netstat / lsof); sends nothing anywhere
  -6, --ipv6         test this machine's IPv6 address instead of IPv4
  -j, --json         print the checker's JSON answer
  -q, --quiet        print nothing; use the exit code
  -h, --help         show this help
  -V, --version      show the version

Exit codes:
  0  every tested port is open
  1  at least one port is closed, filtered or unreachable
  2  usage error
  3  the checker could not be reached, or could not test this machine

The remote test connects back to the public IP this script runs from, and to
no other address. Set PORT_CHECK_API to use your own instance of the checker.

by VeloRDP (velordp.cloud) - https://github.com/sexfrance/open-port-checker
EOF
}

# ----------------------------------------------------------------------------
# Ports
# ----------------------------------------------------------------------------
PORTS=()

# add_ports "22,80 443" -> PORTS (validated, de-duplicated)
add_ports() {
  local list token p
  list=${1//,/ }
  for token in $list; do
    if ! [[ $token =~ ^[0-9]{1,5}$ ]] || ((10#$token < 1 || 10#$token > 65535)); then
      err "\"$token\" is not a port. Use whole numbers from 1 to 65535, such as 22 or 443."
      exit 2
    fi
    token=$((10#$token))
    for p in "${PORTS[@]+"${PORTS[@]}"}"; do
      [[ $p == "$token" ]] && continue 2
    done
    PORTS+=("$token")
  done
}

# ----------------------------------------------------------------------------
# HTTP: curl, else wget
# ----------------------------------------------------------------------------
FAMILY="-4"

# http_get URL -> body on stdout; returns non-zero when nothing came back
http_get() {
  local url=$1
  if command -v curl >/dev/null 2>&1; then
    curl -sS "$FAMILY" --max-time 25 -A "$UA" "$url"
  elif command -v wget >/dev/null 2>&1; then
    if wget --help 2>&1 | grep -q BusyBox; then
      # BusyBox wget (Alpine): no -4/-6 and no --content-on-error.
      wget -q -T 25 -U "$UA" -O - "$url"
    else
      wget -q "$FAMILY" --timeout=25 --tries=1 --content-on-error -U "$UA" -O - "$url"
    fi
  else
    err "needs curl or wget. Install one, for example: sudo apt install curl"
    return 127
  fi
}

# ----------------------------------------------------------------------------
# Remote check
# ----------------------------------------------------------------------------
colorize() {
  if [[ -z $C_OFF ]]; then
    cat
    return
  fi
  sed -E \
    -e "s/^([0-9]+\/tcp +)(open)/\1${C_GREEN}\2${C_OFF}/" \
    -e "s/^([0-9]+\/tcp +)(closed)/\1${C_YELLOW}\2${C_OFF}/" \
    -e "s/^([0-9]+\/tcp +)(filtered|unreachable|error)/\1${C_RED}\2${C_OFF}/" \
    -e "s/^(PORT .*)$/${C_BOLD}\1${C_OFF}/"
}

remote_check() {
  local joined body status total open
  if ((${#PORTS[@]} == 0)); then
    err "no ports given. Example: port-check.sh 22 443   (or --self-test to list listening ports)"
    exit 2
  fi
  if ((${#PORTS[@]} > MAX_PORTS)); then
    err "${#PORTS[@]} ports given; the checker tests up to ${MAX_PORTS} per run. Run it again for the rest."
    exit 2
  fi
  joined=$(IFS=,; printf '%s' "${PORTS[*]}")

  if [[ ${JSON:-0} == 1 ]]; then
    body=$(http_get "${API}?ports=${joined}&format=json") || true
    if [[ -z $body ]]; then
      err "could not reach the checker at ${API}. Check this machine's internet connection."
      exit 3
    fi
    [[ $QUIET == 1 ]] || printf '%s\n' "$body"
    total=$(printf '%s' "$body" | grep -o '"state":"[a-z]*"' | wc -l | tr -d ' ')
    open=$(printf '%s' "$body" | grep -o '"state":"open"' | wc -l | tr -d ' ')
  else
    body=$(http_get "${API}?ports=${joined}&format=text") || true
    if [[ -z $body ]]; then
      err "could not reach the checker at ${API}. Check this machine's internet connection."
      exit 3
    fi
    [[ $QUIET == 1 ]] || printf '%s\n' "$body" | colorize
    total=$(printf '%s\n' "$body" | grep -cE '^[0-9]+/tcp ' || true)
    open=$(printf '%s\n' "$body" | grep -cE '^[0-9]+/tcp +open ' || true)
  fi

  if ((total == 0)); then
    status=3
  elif ((open == total)); then
    status=0
  else
    status=1
  fi
  exit "$status"
}

# ----------------------------------------------------------------------------
# Local: listening ports (ss, else netstat, else lsof)
# ----------------------------------------------------------------------------

# The tool that lists listening sockets here: ss, else netstat, else lsof.
listen_tool() {
  if command -v ss >/dev/null 2>&1; then
    echo ss
  elif command -v netstat >/dev/null 2>&1 && netstat -ltn >/dev/null 2>&1; then
    echo netstat
  elif command -v lsof >/dev/null 2>&1; then
    echo lsof
  else
    err "needs ss, netstat or lsof to list listening ports (ss is in the iproute2 package)."
    return 1
  fi
}

# listeners TOOL -> "ADDRESS PORT PROCESS" lines, one per listening TCP socket.
listeners() {
  local tool=$1 local_addr local_port addr proc
  if [[ $tool == ss ]]; then
    ss -ltnp 2>/dev/null | awk 'NR > 1 {
      proc = "-"
      if (match($0, /users:\(\("[^"]+"/)) { proc = substr($0, RSTART + 9, RLENGTH - 10) }
      print $4, proc
    }'
  elif [[ $tool == netstat ]]; then
    netstat -ltnp 2>/dev/null | awk '$1 ~ /^tcp/ && $6 == "LISTEN" {
      proc = $7; sub(/^[0-9]+\//, "", proc); if (proc == "" || proc == "-") proc = "-"
      print $4, proc
    }'
  else
    lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR > 1 { print $(NF - 1), $1 }'
  fi | while read -r local_addr proc; do
    # "0.0.0.0:22", "*:22", "[::]:22", ":::22", "127.0.0.53%lo:53", "[fe80::1%eth0]:123"
    local_port=${local_addr##*:}
    addr=${local_addr%:*}
    addr=${addr#\[}
    addr=${addr%\]}
    addr=${addr%%\%*}
    [[ $local_port =~ ^[0-9]+$ ]] || continue
    printf '%s %s %s\n' "${addr:-*}" "$local_port" "${proc:--}"
  done
}

# What an address means for reachability.
scope_of() {
  case $1 in
    '*' | 0.0.0.0 | :: | '') echo "all" ;;
    127.* | ::1 | localhost) echo "local" ;;
    10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].* | 100.6[4-9].* | 100.[7-9][0-9].* | 100.1[01][0-9].* | 100.12[0-7].* | fe80:* | fc* | fd*) echo "private" ;;
    *) echo "public" ;;
  esac
}

scope_words() {
  case $1 in
    all) printf '%s' "all addresses" ;;
    local) printf '%s' "this machine only" ;;
    private) printf '%s' "private network" ;;
    *) printf '%s' "public address" ;;
  esac
}

self_test() {
  local tool lines addr port proc scope reachable=0 noproc=0
  tool=$(listen_tool) || exit 3
  lines=$(listeners "$tool" | sort -t' ' -k2,2n -k1,1 | uniq)

  say "${C_BOLD}Listening TCP ports on this machine${C_OFF} ${C_DIM}(from ${tool}; nothing was sent anywhere)${C_OFF}"
  say ""
  if [[ -z ${lines//[[:space:]]/} ]]; then
    say "No program is listening on a TCP port."
    exit 0
  fi
  [[ $QUIET == 1 ]] || printf '%-7s %-28s %-19s %s\n' "PORT" "ADDRESS" "REACHABLE FROM" "PROCESS"
  while read -r addr port proc; do
    [[ -n $port ]] || continue
    scope=$(scope_of "$addr")
    [[ $scope == all || $scope == public ]] && reachable=$((reachable + 1))
    [[ $proc == "-" ]] && noproc=1
    [[ $QUIET == 1 ]] || printf '%-7s %-28s %-19s %s\n' "$port" "$addr" "$(scope_words "$scope")" "$proc"
  done <<<"$lines"
  say ""
  if ((reachable > 0)); then
    say "Ports on \"all addresses\" or a public address can be reached from the internet,"
    say "unless a firewall blocks them. Test them from outside:  port-check.sh --listening"
  else
    say "Nothing listens on a public address: from the internet, every port here looks closed or filtered."
  fi
  if ((noproc == 1)) && ((EUID != 0)); then
    say "${C_DIM}Run with sudo to see which program owns each port.${C_OFF}"
  fi
  exit 0
}

listening_check() {
  local tool lines addr port proc scope count=0 skipped=0
  tool=$(listen_tool) || exit 3
  lines=$(listeners "$tool")
  while read -r addr port proc; do
    [[ -n $port ]] || continue
    scope=$(scope_of "$addr")
    [[ $scope == all || $scope == public ]] || continue
    case " ${PORTS[*]-} " in *" $port "*) continue ;; esac
    if ((count >= MAX_PORTS)); then
      skipped=$((skipped + 1))
      continue
    fi
    PORTS+=("$port")
    count=$((count + 1))
  done <<<"$(printf '%s\n' "$lines" | sort -t' ' -k2,2n | uniq)"
  if ((count == 0)); then
    say "Nothing listens on a public address, so there is nothing to test from outside."
    exit 0
  fi
  if ((skipped > 0)); then
    say "${C_DIM}Testing the first ${MAX_PORTS} listening ports; ${skipped} more not tested. Name them to test them: port-check.sh PORT...${C_OFF}"
  fi
  remote_check
}

# ----------------------------------------------------------------------------
# Arguments
# ----------------------------------------------------------------------------
MODE="remote"
JSON=0
while (($# > 0)); do
  case $1 in
    -h | --help) usage; exit 0 ;;
    -V | --version) printf 'port-check.sh %s\n' "$VERSION"; exit 0 ;;
    -s | --self-test) MODE="self" ;;
    -l | --listening) MODE="listening" ;;
    -6 | --ipv6) FAMILY="-6" ;;
    -4 | --ipv4) FAMILY="-4" ;;
    -j | --json) JSON=1 ;;
    -q | --quiet) QUIET=1 ;;
    -p | --ports)
      if (($# < 2)); then err "$1 needs a list of ports, such as 22,443"; exit 2; fi
      add_ports "$2"
      shift
      ;;
    --ports=*) add_ports "${1#*=}" ;;
    --) shift; while (($# > 0)); do add_ports "$1"; shift; done; break ;;
    -*) err "unknown option $1 (see --help)"; exit 2 ;;
    *) add_ports "$1" ;;
  esac
  shift
done

case $MODE in
  self) self_test ;;
  listening) listening_check ;;
  *) remote_check ;;
esac
