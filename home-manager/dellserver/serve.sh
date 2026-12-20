# serve — servers that outlive an agent's turn, as systemd user units.
#
#   serve <name> <port> [--hours N] -- <command...>
#                       run <command> in this directory as the unit serve-<name>
#   serve list          what runs, for which thread, from which checkout, how long it has left
#   serve logs <name> [-f]
#   serve stop <name>
#
# Whatever an agent starts itself lives in T3's cgroup and dies with the
# turn, the session, a T3 restart or the 2 h background limit, `setsid` and
# `nohup` included. A user unit lives outside it. It ends on its own after
# --hours (12 by default) and wakes no agent when it does.
#
# Starting a name that runs already replaces it. The unit keeps the
# caller's environment and records the thread, directory, branch and commit;
# `serve list` flags a server whose checkout has moved on since it started.

# T3 runs without XDG_RUNTIME_DIR on purpose (nixos/dellserver/agent.nix);
# systemctl --user needs it.
XDG_RUNTIME_DIR="/run/user/$(id -u)"
export XDG_RUNTIME_DIR
state="${XDG_STATE_HOME:-$HOME/.local/state}/serve"
mkdir -p "$state"

usage() {
  cat <<'EOF'
serve <name> <port> [--hours N] -- <command...>
    run <command> in this directory as the user unit serve-<name>, outside
    T3: it outlives your turn, your session and T3 restarts, and ends by
    itself after N hours (12). The same name again replaces it.
serve list            what runs, for which thread, from which checkout, how long it has left
serve logs <name> [-f]
serve stop <name>     do this when the work the server was for is done
EOF
}

die() { echo "serve: $*" >&2; exit 1; }

check_name() {
  case "$1" in
    ""|*[!A-Za-z0-9_-]*) die "bad name '$1'" ;;
  esac
}

running() { systemctl --user is-active -q "serve-$1"; }

# meta <name> <key>: a value recorded at start
meta() { sed -n "s/^$2=//p" "$state/$1.meta" 2>/dev/null; }

owner() {
  local thread dir branch started
  thread="$(meta "$1" thread)"; dir="$(meta "$1" dir)"
  branch="$(meta "$1" branch)"; started="$(meta "$1" started)"
  printf 'thread %s, %s%s, started %s min ago' "${thread:-?}" "$dir" \
    "${branch:+ ($branch)}" "$(( ($(date +%s) - ${started:-0}) / 60 ))"
}

url() {
  if [ "$1" -ge 4300 ] && [ "$1" -le 4319 ]; then
    echo "http://localhost:$1 (Evelyn's laptop forwards it)"
  else
    echo "port $1"
  fi
}

start() {
  local name="$1" port="$2" hours=12 u log
  shift 2
  if [ "${1:-}" = --hours ]; then hours="${2:-}"; shift 2; fi
  [ "${1:-}" = -- ] || die "usage: serve <name> <port> [--hours N] -- <command...>"
  shift
  [ $# -gt 0 ] || die "no command given"
  check_name "$name"
  case "$port" in ""|*[!0-9]*) die "bad port '$port'" ;; esac
  case "$hours" in ""|*[!0-9]*) die "bad --hours '$hours'" ;; esac
  u="serve-$name"

  if running "$name"; then
    echo "serve: replacing $name ($(owner "$name"))" >&2
    systemctl --user stop "$u"
  fi
  systemctl --user reset-failed "$u" 2>/dev/null || true
  if ss -ltnH "sport = :$port" | grep -q .; then
    for m in "$state"/*.meta; do
      [ -e "$m" ] || continue
      other="$(basename "$m" .meta)"
      if [ "$(meta "$other" port)" = "$port" ] && running "$other"; then
        die "port $port is taken by $other ($(owner "$other")); serve stop $other"
      fi
    done
    die "port $port is taken, not by a serve unit"
  fi

  # The same environment as here: PATH, DOCKER_HOST and whatever else the
  # command expects.
  export -p | grep -E '^declare -x ' \
    | grep -v -E '^declare -x (PWD|OLDPWD|SHLVL|_)(=|$)' > "$state/$name.env"
  {
    echo "port=$port"
    echo "dir=$PWD"
    echo "commit=$(git rev-parse HEAD 2>/dev/null || true)"
    echo "branch=$(git symbolic-ref --short -q HEAD 2>/dev/null || true)"
    echo "thread=${T3CODE_THREAD_ID:-}"
    echo "started=$(date +%s)"
    echo "hours=$hours"
  } > "$state/$name.meta"
  log="$state/$name.log"

  # shellcheck disable=SC2016
  systemd-run --user --quiet --collect --unit="$u" \
    --description="serve $name on port $port" \
    --working-directory="$PWD" \
    --property=RuntimeMaxSec="${hours}h" \
    --property=StandardOutput="truncate:$log" \
    "$BASH" -c '. "$0"; exec "$@"' "$state/$name.env" "$@"

  # Up when the port listens; a unit that stops first failed.
  for _ in $(seq 1 120); do
    if ss -ltnH "sport = :$port" | grep -q .; then
      echo "serve: $name is up for $hours h: $(url "$port")"
      return 0
    fi
    if ! running "$name"; then
      echo "serve: $name stopped before it listened on $port:" >&2
      tail -n 20 "$log" >&2
      exit 1
    fi
    sleep 1
  done
  echo "serve: $name runs but does not listen on $port yet; serve logs $name"
}

list() {
  local any=0 name dir commit head port left
  for m in "$state"/*.meta; do
    [ -e "$m" ] || continue
    name="$(basename "$m" .meta)"
    if ! running "$name"; then
      rm -f "$m" "$state/$name.env"
      continue
    fi
    any=1
    port="$(meta "$name" port)"; dir="$(meta "$name" dir)"; commit="$(meta "$name" commit)"
    left=$(( ($(meta "$name" started) + $(meta "$name" hours) * 3600 - $(date +%s)) / 60 ))
    printf '%s  %s  %d h %02d min left\n  %s\n' "$name" "$(url "$port")" \
      $((left / 60)) $((left % 60)) "$(owner "$name")"
    if [ -n "$commit" ]; then
      head="$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)"
      if [ "$head" != "$commit" ]; then
        echo "  runs ${commit:0:9}, but the checkout is at ${head:0:9} now: restart it for the new code"
      fi
    fi
  done
  [ "$any" = 1 ] || echo "no servers"
}

case "${1:-}" in
  list) list ;;
  logs)
    check_name "${2:-}"
    if [ "${3:-}" = -f ]; then
      exec tail -n 100 -f "$state/$2.log"
    fi
    tail -n 100 "$state/$2.log"
    ;;
  stop)
    check_name "${2:-}"
    systemctl --user stop "serve-$2" 2>/dev/null || true
    rm -f "$state/$2.meta" "$state/$2.env"
    echo "serve: $2 stopped"
    ;;
  ""|-h|--help|help) usage ;;
  *)
    [ $# -ge 2 ] || die "usage: serve <name> <port> [--hours N] -- <command...>"
    start "$@"
    ;;
esac
