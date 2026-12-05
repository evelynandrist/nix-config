# rice-vm — nixpad as a VM on dellserver, to work on its look.
#
# The VM is the flake package nixpad-vm (nixos/nixpad/rice-vm.nix), built
# from the worktree rice-vm is run in. How to use it: the skill
# .claude/skills/rice-vm in nix-config. Packaged in agent.nix next to it.
#
# One VM at a time, on fixed ports on localhost only (the VM has the
# throwaway password `vm` and must not be reachable from the LAN):
#   2222  ssh into the VM, as Evelyn's user there, with the agent's key
#   5901  VNC (display :1), for the live view
#   5701  the same over a websocket, for noVNC
#   5700  noVNC's page (`rice-vm view`)
#
# QEMU runs as a child of whoever started it, so a T3 restart, the 04:00
# upgrade included, stops the VM. That is on purpose: it takes 4 of
# dellserver's 15 GB, and a forgotten VM goes away by itself.
#
# Screenshots are taken inside the VM, not over VNC: QEMU's VNC server
# stops at 2160 rows and cuts off the bottom of the 3840x2400 panel. In
# the session it is grim from dellserver's store (the VM shares it, and
# nixpad has no grim), at the greeter the console's framebuffer. By default
# `shot` gives the logical size, because the agent sees images shrunk
# anyway and a full-size one costs tokens; a region comes at full density.
#
# Every start boots a fresh disk, so the VM is exactly the worktree's
# config. `apply` changes a running VM: it builds one ~/.config directory
# from the worktree, links it in over home-manager's links, and restarts
# the program.

S="${XDG_STATE_HOME:-$HOME/.local/state}/rice-vm"
VM_USER=evelyn # userConfig.username in nixos/nixpad/userconfig.nix
SSH_PORT=2222
VNC_DISPLAY=1 # port 5901
WS_PORT=5701
PAGE_PORT=5700
# dellserver's Intel iGPU; QEMU renders the VM's GL through it (virgl)
RENDER=/dev/dri/by-path/pci-0000:00:02.0-render

die() { echo "rice-vm: $*" >&2; exit 1; }

# The screens Evelyn's nixpad drives (home-manager/nixpad/hyprland.nix):
# its panel, the monitor at home, the one at work.
screen_spec() {
  case "$1" in
    laptop) echo "3840x2400 2.5" ;;
    home) echo "2560x1440 1.25" ;;
    work) echo "1920x1200 1" ;;
    *) return 1 ;;
  esac
}

# Scale belonging to a framebuffer width. The greeter has no scale of its
# own; it is shown as on the panel.
scale_for_width() {
  case "$1" in
    3840) echo 2.5 ;;
    2560) echo 1.25 ;;
    *) echo 1 ;;
  esac
}

running() {
  [ -f "$S/pid" ] && kill -0 "$(cat "$S/pid")" 2>/dev/null
}

need_running() {
  running || die "the VM is not running: rice-vm start"
}

# The nix-config checkout we are in, which `start` and `apply` build from.
worktree() {
  local top
  top="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || die "not in a git checkout of nix-config"
  [ -e "$top/nixos/nixpad/rice-vm.nix" ] \
    || die "$top has no nixos/nixpad/rice-vm.nix: not nix-config, or too old"
  echo "$top"
}

vm_ssh() {
  ssh -p "$SSH_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR -o ConnectTimeout=5 "$VM_USER@127.0.0.1" "$@"
}

# Runs the shell script on stdin in the VM, with the variables of the
# Wayland session set.
in_session() {
  # shellcheck disable=SC2016 # expanded in the VM
  vm_ssh 'export XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-1
    export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
    HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -n 1)
    export HYPRLAND_INSTANCE_SIGNATURE
    sh -s'
}

logged_in() {
  vm_ssh 'pgrep -x Hyprland >/dev/null'
}

# Key presses through QEMU's monitor, as from a keyboard: sendkeys ret,
# sendkeys meta_l-d. Not over VNC: vncdotool hangs on modifier keys once
# QEMU's extended key events are on.
sendkeys() {
  local k
  for k in "$@"; do
    echo "sendkey $k"
    sleep 0.1
  done | socat -t 0.5 - "UNIX-CONNECT:$S/mon" >/dev/null
}

# hyprctl dispatch takes a Lua expression since Hyprland 0.55
hypr_exec() {
  printf '%s\n' "hyprctl dispatch 'hl.dsp.exec_cmd(\"$1\")' >/dev/null"
}

wait_for() {
  local what="$1" tries="$2"
  shift 2
  for _ in $(seq "$tries"); do
    "$@" 2>/dev/null && return 0
    running || die "the VM stopped; see $S/qemu.log and $S/serial.log"
    sleep 1
  done
  die "timed out waiting for $what"
}

waybar_up() {
  in_session <<<'hyprctl layers | grep -q "namespace: waybar"'
}

wofi_up() {
  in_session <<<'hyprctl clients | grep -q "class: wofi"'
}

set_screen() {
  local name="$1" mode scale
  read -r mode scale <<<"$(screen_spec "$name")"
  in_session <<EOF
hyprctl eval 'hl.monitor({ output = "Virtual-1", mode = "$mode@60", position = "0x0", scale = $scale })' >/dev/null
EOF
}

cmd_start() {
  running && die "already running (rice-vm status)"
  local top
  top="$(worktree)"
  mkdir -p "$S"
  rm -rf "$S/run" "$S/shots" "$S/disk.qcow2" "$S"/apply-*
  mkdir -p "$S/run" "$S/shots"
  echo "building nixpad-vm from $top"
  nix build --out-link "$S/vm" "$top#nixpad-vm"
  echo "$top" >"$S/worktree"
  echo laptop >"$S/screen"

  # virtio-vga-gl at the panel's size, so the greeter's console has the
  # panel's proportions; egl-headless renders without a window.
  local opts="-vga none -device virtio-vga-gl,xres=3840,yres=2400"
  opts+=" -display egl-headless,rendernode=$RENDER"
  opts+=" -vnc 127.0.0.1:$VNC_DISPLAY,websocket=127.0.0.1:$WS_PORT"
  opts+=" -monitor unix:$S/mon,server,nowait"
  opts+=" -serial file:$S/serial.log"
  # setsid: the VM's own process group, which `stop` kills as a whole
  # (QEMU and the virtiofsd behind its shared /nix/store).
  (
    cd "$S/run"
    USE_TMPDIR=1 TMPDIR="$S/run" NIX_DISK_IMAGE="$S/disk.qcow2" \
      QEMU_NET_OPTS="hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" QEMU_OPTS="$opts" \
      setsid "$S"/vm/bin/run-*-vm >"$S/qemu.log" 2>&1 </dev/null &
    echo $! >"$S/pid"
  )
  echo "booting"
  wait_for "ssh into the VM" 180 vm_ssh true
  wait_for "the greeter" 60 vm_ssh 'systemctl is-active -q greetd'
  sleep 2 # tuigreet draws a moment after greetd is up
  echo "at the greeter. rice-vm login to log in."
}

cmd_stop() {
  if [ -f "$S/view.pid" ]; then
    kill "$(cat "$S/view.pid")" 2>/dev/null || true
    rm -f "$S/view.pid"
  fi
  if running; then
    local pid
    pid="$(cat "$S/pid")"
    kill -- "-$pid" 2>/dev/null || true
    for _ in $(seq 10); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
    kill -9 -- "-$pid" 2>/dev/null || true
    echo "stopped"
  else
    echo "not running"
  fi
  rm -rf "$S/pid" "$S/run" "$S/disk.qcow2"
}

cmd_status() {
  if ! running; then
    echo "not running"
    return
  fi
  local pid
  pid="$(cat "$S/pid")"
  echo "running since $(ps -o lstart= -p "$pid" | sed 's/  */ /g'), built from $(cat "$S/worktree")"
  echo "screen: $(cat "$S/screen")"
  if logged_in; then
    if vm_ssh 'pgrep -x hyprlock >/dev/null'; then
      echo "session: logged in, hyprlock is up"
    else
      echo "session: logged in"
    fi
  else
    echo "session: at the greeter"
  fi
  if [ -f "$S/view.pid" ] && kill -0 "$(cat "$S/view.pid")" 2>/dev/null; then
    echo "view: serving on 127.0.0.1:$PAGE_PORT"
  fi
  local failed
  failed="$(vm_ssh 'systemctl --failed --no-legend --plain' | cut -d' ' -f1 | xargs)"
  echo "failed units: ${failed:-none}"
}

cmd_login() {
  need_running
  if logged_in; then
    echo "already logged in"
    return
  fi
  # tuigreet --user-menu: Enter opens the user list, Enter picks the only
  # user, then the password.
  sendkeys ret
  sleep 0.5
  sendkeys ret
  sleep 0.5
  sendkeys v m ret
  wait_for "Hyprland" 30 logged_in
  wait_for "waybar" 30 waybar_up
  local screen
  screen="$(cat "$S/screen")"
  [ "$screen" = laptop ] || set_screen "$screen"
  sleep 1
  echo "logged in"
}

cmd_shot() {
  need_running
  local out="" region=""
  while [ $# -gt 0 ]; do
    case "$1" in
      -o) out="$2"; shift 2 ;;
      *,*,*,*) region="$1"; shift ;;
      *) die "usage: rice-vm shot [-o file.png] [x,y,w,h]" ;;
    esac
  done
  [ -n "$out" ] || out="$S/shots/$(date +%H%M%S-%N | cut -c1-10).png"
  local x y rw rh w h
  [ -z "$region" ] || IFS=, read -r x y rw rh <<<"$region"
  if logged_in; then
    # grim in the session (hyprlock included), from dellserver's store
    if [ -n "$region" ]; then
      in_session <<<"$GRIM -g '$x,$y ${rw}x$rh' -" >"$out"
    else
      in_session <<<"$GRIM -s 1 -" >"$out"
    fi
  else
    # The greeter: the console's framebuffer, XRGB at the panel's size
    # (the VM's user is in the group video).
    local raw="$S/run/fb.png" scale
    IFS=, read -r w h <<<"$(vm_ssh cat /sys/class/graphics/fb0/virtual_size)"
    vm_ssh cat /dev/fb0 | magick -size "${w}x$h" -depth 8 bgra:- -alpha off "$raw"
    scale="$(scale_for_width "$w")"
    if [ -n "$region" ]; then
      magick "$raw" -crop "$(awk -v s="$scale" -v x="$x" -v y="$y" -v w="$rw" -v h="$rh" \
        'BEGIN { printf "%dx%d+%d+%d", w*s+0.5, h*s+0.5, x*s+0.5, y*s+0.5 }')" +repage "$out"
    else
      magick "$raw" -resize "$(awk -v s="$scale" -v w="$w" -v h="$h" \
        'BEGIN { printf "%dx%d!", w/s+0.5, h/s+0.5 }')" "$out"
    fi
  fi
  read -r w h <<<"$(magick identify -format '%w %h' "$out")"
  if [ -n "$region" ]; then
    echo "$out (${w}x$h: logical $region at full density)"
  else
    echo "$out (${w}x$h, logical size)"
  fi
}

cmd_sh() {
  need_running
  [ $# -gt 0 ] || die "usage: rice-vm sh '<command>'"
  in_session <<<"$*"
}

cmd_apply() {
  need_running
  local prog="${1:-}" dir top out
  case "$prog" in
    "") die "usage: rice-vm apply waybar|wofi|hyprland|hyprlock|<~/.config dir>" ;;
    hyprland | hyprlock) dir=hypr ;;
    *) dir="$prog" ;;
  esac
  top="$(worktree)"
  out="$(nix build --print-out-paths --out-link "$S/apply-$dir" "$top#nixpad-vm.files.$dir")" \
    || die "could not build ~/.config/$dir from $top (is it a file nixpad's home-manager writes?)"
  # Link every file over home-manager's link to the old one.
  vm_ssh sh -s -- "$out" <<'EOF'
cd "$1" && find . -type l | while read -r l; do
  t="$HOME/${l#./}"
  mkdir -p "$(dirname "$t")"
  ln -sfnT "$(readlink "$l")" "$t"
done
EOF
  logged_in || { echo "linked; not logged in, so nothing restarted"; return; }
  case "$prog" in
    waybar)
      in_session <<<"pkill waybar; $(hypr_exec waybar)"
      sleep 0.5
      wait_for "waybar" 15 waybar_up
      sleep 0.5 # its first frame
      echo "waybar restarted"
      ;;
    wofi)
      # Pressed, not started: the launcher exactly as Evelyn's binding
      # (SUPER + D, home-manager/common/keymap.nix) opens it. Its process
      # is .wofi-wrapped, so no pkill -x.
      in_session <<<'pkill wofi' || true
      sendkeys meta_l-d
      wait_for "wofi" 10 wofi_up
      sleep 0.5 # its first frame
      echo "wofi open. Close it: rice-vm sh 'pkill wofi'"
      ;;
    hyprland)
      # reloading runs the config.reloaded hook, which restarts waybar
      local errors screen
      errors="$(in_session <<<'hyprctl reload >/dev/null; sleep 1; hyprctl configerrors' | sed '/^\s*$/d')"
      screen="$(cat "$S/screen")"
      [ "$screen" = laptop ] || set_screen "$screen"
      wait_for "waybar" 15 waybar_up
      sleep 0.5
      if [ -n "$errors" ]; then
        printf 'Hyprland reloaded, with config errors:\n%s\n' "$errors"
      else
        echo "Hyprland reloaded, no config errors"
      fi
      ;;
    hyprlock)
      in_session <<<"pkill -x hyprlock; $(hypr_exec hyprlock)"
      sleep 1.5
      echo "hyprlock up. Unlock: rice-vm sh 'pkill -USR1 hyprlock'"
      ;;
    *)
      echo "linked ~/.config/$dir. Restart the program yourself: rice-vm sh '<command>'"
      ;;
  esac
}

cmd_screen() {
  need_running
  local name="${1:-}" mode scale
  screen_spec "$name" >/dev/null || die "usage: rice-vm screen laptop|home|work"
  echo "$name" >"$S/screen"
  read -r mode scale <<<"$(screen_spec "$name")"
  if logged_in; then
    set_screen "$name"
    sleep 1
    echo "Virtual-1 at $mode, scale $scale"
  else
    echo "set for the session after login; the greeter stays at the panel's size"
  fi
}

cmd_view() {
  need_running
  if ! { [ -f "$S/view.pid" ] && kill -0 "$(cat "$S/view.pid")" 2>/dev/null; }; then
    setsid python3 -m http.server "$PAGE_PORT" --bind 127.0.0.1 --directory "$NOVNC" \
      >/dev/null 2>&1 </dev/null &
    echo $! >"$S/view.pid"
    sleep 0.5
  fi
  local page="http://127.0.0.1:$PAGE_PORT/vnc_lite.html?host=127.0.0.1&port=$WS_PORT&path=&scale=true"
  cat <<EOF
Live view (keyboard and mouse work too):
  $page
From another machine, first:
  ssh -N -L $PAGE_PORT:127.0.0.1:$PAGE_PORT -L $WS_PORT:127.0.0.1:$WS_PORT dellserver
or a VNC viewer on localhost:5901 after:
  ssh -N -L 5901:127.0.0.1:5901 dellserver
EOF
}

cmd_rebuild() {
  local was_in=false viewing=false screen=laptop
  if running; then
    logged_in && was_in=true
    [ -f "$S/view.pid" ] && viewing=true
    screen="$(cat "$S/screen")"
    cmd_stop
  fi
  cmd_start
  if $was_in; then
    echo "$screen" >"$S/screen"
    cmd_login
  fi
  if $viewing; then
    cmd_view >/dev/null
    echo "view: serving again; reload the page"
  fi
}

usage() {
  cat >&2 <<'EOF'
rice-vm — nixpad as a VM on dellserver, to work on its look

  rice-vm start         build nixpad-vm from this worktree, boot it on a
                        fresh disk, wait for the greeter
  rice-vm login         log in at the greeter (password vm)
  rice-vm status        running?, logged in?, screen, failed units
  rice-vm shot [-o f.png] [x,y,w,h]
                        screenshot, shrunk to the logical size; with a
                        region (logical pixels) a crop at full density.
                        Works at the greeter and under hyprlock too.
  rice-vm apply waybar|wofi|hyprland|hyprlock|<dir>
                        build ~/.config/<dir> from this worktree, link it
                        into the running VM, restart the program
  rice-vm sh '<command>'
                        run a shell command in the VM's Wayland session
  rice-vm screen laptop|home|work
                        3840x2400 at 2.5 (default), 2560x1440 at 1.25,
                        1920x1200 at 1
  rice-vm view          serve the live view page, print its address
  rice-vm rebuild       stop, start from this worktree, log in again if
                        it was logged in
  rice-vm stop          stop the VM (4 GB of RAM): always when done

Builds see only files git knows: git add -N a new file first.
EOF
  exit 1
}

case "${1:-}" in
  start | stop | status | login | shot | sh | apply | screen | view | rebuild)
    c="$1"
    shift
    "cmd_$c" "$@"
    ;;
  *) usage ;;
esac
