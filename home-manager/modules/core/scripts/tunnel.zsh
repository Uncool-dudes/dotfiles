#!/usr/bin/env zsh
# Background SSH port forwards that reconnect after sleep or network changes.
#   tunnel <host>                        the host's LocalForward lines from ssh config
#   tunnel <host> [lport:][rhost:]rport  localhost:lport -> rhost:rport, as reached from host
#                                        (rhost defaults to host itself, lport to rport)
#   tunnel ls                            list tunnels and whether each is bound
#   tunnel off [<host> [<lport>]]        close matching tunnels (all by default)
set -euo pipefail

state=${XDG_STATE_HOME:-$HOME/.local/state}/tunnel
mkdir -p -m 700 "$state"

# One tunnel per <host>_<first local port>, as files beside each other:
# .pid (autossh, written by it), .ports, .desc, .log.
die() { print -u2 -- "tunnel: $1"; exit 1 }
bound() { lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1 }
alive() { [[ -f $1.pid ]] && kill -0 "$(<$1.pid)" 2>/dev/null }
forget() { rm -f "$1".{pid,ports,desc,log} }

case "${1:-}" in
  ""|-h|--help)
    sed -n '2,7s/^# \{0,1\}//p' "$0"
    exit 0
    ;;
  ls)
    for d in "$state"/*.desc(N); do
      base=${d%.desc}
      alive "$base" || { forget "$base"; continue; }
      st=up
      for port in $(<$base.ports); do bound "$port" || st=reconnecting; done
      print -r -- "$(<$d)  [${st}]"
    done
    exit 0
    ;;
  off)
    for d in "$state"/*.desc(N); do
      base=${d%.desc} name=${${d:t}%.desc}
      [[ -n "${2:-}" && "${name%_*}" != "$2" ]] && continue
      [[ -n "${3:-}" && "${name##*_}" != "$3" ]] && continue
      # autossh kills its ssh child on TERM.
      alive "$base" && kill "$(<$base.pid)"
      print -r -- "closed: $(<$d)"
      forget "$base"
    done
    exit 0
    ;;
esac

host=$1
spec=${2:-}
fwd=()
ports=()
if [[ -z $spec ]]; then
  # ssh applies the host's LocalForward itself; only the ports are needed here,
  # to wait for them to bind. ssh -G prints "localforward [127.0.0.1]:5432 [10.8.87.2]:5432".
  for lf in ${(f)"$(ssh -G "$host" 2>/dev/null | awk '$1=="localforward"{print $2}')"}; do
    ports+=(${${lf##*:}//[\[\]]/})
  done
  (( ${#ports} )) || die "no LocalForward for ${host} in ssh config; give a port"
  desc="${host}  localhost:${(j:,:)ports} (ssh config)"
else
  parts=(${(s.:.)spec})
  case ${#parts} in
    1) lport=$parts[1] rhost=127.0.0.1 rport=$parts[1] ;;
    2) if [[ $parts[1] == <-> ]]; then
         lport=$parts[1] rhost=127.0.0.1 rport=$parts[2]
       else
         lport=$parts[2] rhost=$parts[1] rport=$parts[2]
       fi ;;
    3) lport=$parts[1] rhost=$parts[2] rport=$parts[3] ;;
    *) die "bad forward: ${spec}" ;;
  esac
  [[ $lport == <-> && $rport == <-> ]] || die "bad forward: ${spec}"
  ports=($lport)
  fwd=(-L "127.0.0.1:${lport}:${rhost}:${rport}")
  [[ $rhost == 127.0.0.1 ]] && target="${host}:${rport}" || target="${rhost}:${rport} via ${host}"
  desc="localhost:${lport} -> ${target}"
fi

base="$state/${host}_${ports[1]}"
if alive "$base"; then
  print -r -- "already open: $(<$base.desc)"
  exit 0
fi
for port in "${ports[@]}"; do
  bound "$port" && die "localhost:${port} is already in use: $(lsof -nP -iTCP:"$port" -sTCP:LISTEN | awk 'NR==2{print $1" pid "$2}')"
done
print -r -- "$desc" >|"$base.desc"
print -r -- "${ports[*]}" >|"$base.ports"

# Not autossh -f: it forces AUTOSSH_GATETIME=0, so a failing first connect
# retries forever in silence. GATETIME=30 gives up instead if ssh dies within
# 30s of starting; after that autossh restarts it on every drop.
# ControlMaster=no: a shared master keeps the forward bound after the tunnel's
# ssh exits, so autossh restarts fail with "Address already in use", and
# ControlPersist would close the master on its own timer.
# BatchMode: nothing can answer a prompt in the background.
AUTOSSH_GATETIME=30 AUTOSSH_PIDFILE="$base.pid" autossh -M 0 -N \
  -o BatchMode=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=10 \
  -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
  -o ControlMaster=no -o ControlPath=none \
  "${fwd[@]}" "$host" >|"$base.log" 2>&1 </dev/null &!
pid=$!

for _ in {1..30}; do
  up=true
  for port in "${ports[@]}"; do bound "$port" || up=false; done
  if $up; then
    print -r -- "open: ${desc}  (tunnel off ${host} ${ports[1]})"
    exit 0
  fi
  kill -0 $pid 2>/dev/null || break
  sleep 0.5
done

if kill $pid 2>/dev/null; then
  print -u2 -- "tunnel: ${host} not up after 15s"
else
  print -u2 -- "tunnel: ${host} failed to connect"
fi
tail -n 5 "$base.log" >&2
forget "$base"
exit 1
