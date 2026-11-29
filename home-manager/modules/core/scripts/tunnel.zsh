#!/usr/bin/env zsh
# Background SSH port forwards, one control socket each so they can be listed
# and closed by name instead of hunting PIDs.
#   tunnel <host> <port> [local-port]   forward localhost:<local-port> to <host>'s 127.0.0.1:<port>
#   tunnel ls                           list open tunnels
#   tunnel off [<host> [<port>]]        close matching tunnels (all by default)
set -euo pipefail

state=${XDG_STATE_HOME:-$HOME/.local/state}/tunnel
mkdir -p -m 700 "$state"

# Socket names encode host and ports: <host>_<local>_<remote>.sock. Split
# from the right, since a host alias may itself contain _.
parse() {
  local n=${${1:t}%.sock}
  host=${n%_*_*}
  lport=${${n#${host}_}%_*}
  rport=${n##*_}
}

case "${1:-}" in
  ""|-h|--help)
    sed -n '2,6s/^# \{0,1\}//p' "$0"
    exit 0
    ;;
  ls)
    for s in "$state"/*.sock(N); do
      parse "$s"
      if ssh -S "$s" -O check "$host" 2>/dev/null; then
        print -r -- "${host}  localhost:${lport} -> ${rport}"
      else
        rm -f "$s"
      fi
    done
    exit 0
    ;;
  off)
    for s in "$state"/*.sock(N); do
      parse "$s"
      [[ -n "${2:-}" && "$host" != "$2" ]] && continue
      [[ -n "${3:-}" && "$rport" != "$3" ]] && continue
      ssh -S "$s" -O exit "$host" 2>/dev/null || true
      rm -f "$s"
      print -r -- "closed ${host} localhost:${lport} -> ${rport}"
    done
    exit 0
    ;;
esac

host=$1
rport=${2:?usage: tunnel <host> <port> [local-port]}
lport=${3:-$rport}
sock="$state/${host}_${lport}_${rport}.sock"

if [[ -S "$sock" ]] && ssh -S "$sock" -O check "$host" 2>/dev/null; then
  print -r -- "already open: localhost:${lport} -> ${host}:${rport}"
  exit 0
fi

# ExitOnForwardFailure: fail now if the local port is taken, rather than
# backgrounding a master that forwards nothing.
ssh -f -N -M -S "$sock" \
  -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
  -L "127.0.0.1:${lport}:127.0.0.1:${rport}" "$host"
print -r -- "open: http://localhost:${lport} -> ${host}:${rport}  (tunnel off ${host} ${rport})"
