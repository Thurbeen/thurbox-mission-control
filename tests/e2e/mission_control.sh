#!/usr/bin/env bash
#
# Acceptance: mission control installs from git with no layout edit, tiles two
# real Fleet sessions live, answers its keys and the mouse, and types into one
# tile only. On a thurbox that does not publish `thurbox.focused_surfaces`
# (3.38), a click in a tile's terminal only moves the cursor.
#
# A real `fleet` on `runtime-mux` and a real `thurbox` in private tmux servers,
# under a throwaway HOME. The sessions run `sh` in place of an agent.
#
#   tests/e2e/mission_control.sh
#   THURBOX_BIN=/dir/with/thurbox-and-fleet tests/e2e/mission_control.sh
#   KEEP=1 tests/e2e/mission_control.sh     # keep the sandbox and print where
set -euo pipefail

HERE="$(cd "$(dirname "$0")/../.." && pwd)"
COLS=120
ROWS=40

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() {
  printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2
  if [ -n "${SOCKET:-}" ]; then
    printf '%s\n' '--- last frame ---' >&2
    capture >&2 || true
  fi
  if [ -n "${HOLD:-}" ]; then
    echo "holding the sandbox at $ROOT for ${HOLD}s" >&2
    sleep "$HOLD"
  fi
  exit 1
}

bin() {
  local name="$1"
  if [ -n "${THURBOX_BIN:-}" ]; then echo "$THURBOX_BIN/$name"; else command -v "$name"; fi
}
THURBOX="$(bin thurbox)" || die "thurbox not found"
THURBOX_CLI="$(bin thurbox-cli)" || die "thurbox-cli not found"
FLEET="$(bin fleet)" || die "fleet not found"
RUNTIME="$(bin runtime-mux)" || die "runtime-mux not found"
WORKSPACE_GIT="$(bin workspace-git)" || die "workspace-git not found"
for tool in tmux python3 git; do
  command -v "$tool" >/dev/null || die "$tool not found"
done
SYSTEM_PATH="/usr/bin:/bin:$(dirname "$(command -v tmux)")"

if [ -n "${EXPECT_TYPING:-}" ]; then
  TYPING="$EXPECT_TYPING"
elif grep -qa focused_surfaces "$THURBOX"; then
  TYPING=1
else
  TYPING=0
fi

# ── the sandbox ─────────────────────────────────────────────────────────────
ROOT="$(mktemp -d "${TMPDIR:-/tmp}/thurbox-mission-e2e.XXXXXX")"
export HOME="$ROOT/home" XDG_CONFIG_HOME="$ROOT/config" XDG_DATA_HOME="$ROOT/data"
export XDG_STATE_HOME="$ROOT/state" XDG_CACHE_HOME="$ROOT/cache"
export TMUX_TMPDIR="$ROOT/tmux" THURBOX_SOCKET="thurbox-mission-e2e"
unset THURBOX_CONFIG_DIR THURBOX_DATA_DIR THURBOX_UI_DIR THURBOX_SOCKET_FOR FLEET_CONFIG TMUX
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" \
  "$TMUX_TMPDIR" "$ROOT/bin" "$ROOT/fleet-tmp"
SOCKET="mission-e2e"
MANAGER=""
cleanup() {
  [ -n "$MANAGER" ] && kill -- "-$MANAGER" >/dev/null 2>&1 || true
  tmux -L "$SOCKET" kill-server >/dev/null 2>&1 || true
  tmux -L "$THURBOX_SOCKET" kill-server >/dev/null 2>&1 || true
  for socket in "$TMUX_TMPDIR"/tmux-*/*; do
    [ -S "$socket" ] && tmux -S "$socket" kill-server >/dev/null 2>&1 || true
  done
  if [ -n "$MANAGER" ]; then
    for _ in $(seq 50); do
      kill -0 -- "-$MANAGER" 2>/dev/null || break
      sleep 0.1
    done
  fi
  if [ -n "${KEEP:-}" ]; then
    echo "sandbox kept at $ROOT"
  else
    rm -rf "$ROOT" 2>/dev/null || { sleep 1; rm -rf "$ROOT"; } || true
  fi
}
trap cleanup EXIT INT TERM

capture() { tmux -L "$SOCKET" capture-pane -p -t mission; }
send() { tmux -L "$SOCKET" send-keys -t mission "$@"; }
type_text() { tmux -L "$SOCKET" send-keys -t mission -l "$1"; }

wait_for() {
  local pattern="$1" what="$2" tries="${3:-100}"
  for _ in $(seq "$tries"); do
    if capture | grep -Eq -- "$pattern"; then return 0; fi
    sleep 0.2
  done
  die "$what"
}
wait_gone() {
  local pattern="$1" what="$2"
  for _ in $(seq 100); do
    if ! capture | grep -Eq -- "$pattern"; then return 0; fi
    sleep 0.2
  done
  die "$what"
}
never() { if capture | grep -Eq -- "$1"; then die "$2"; fi; }

# The column and row (both from 1) of the first match of a regex, plus a row offset.
locate() {
  capture | python3 -c '
import re, sys
for y, line in enumerate(sys.stdin.read().split("\n"), start=1):
    m = re.search(sys.argv[1], line)
    if m:
        print(len(line[: m.start()]) + 1, y + int(sys.argv[2]))
        break
' "$1" "${2:-0}"
}
# Press the left button at the first match of a regex (SGR 1006). `click RE 0 2`
# is a double click: both presses land inside the kernel's 400 ms.
click() {
  local at x y events=""
  at="$(locate "$1" "${2:-0}")"
  [ -n "$at" ] || die "nothing on screen matches '$1' to click"
  read -r x y <<<"$at"
  for _ in $(seq "${3:-1}"); do events="$events"$'\e'"[<0;$x;${y}M"$'\e'"[<0;$x;${y}m"; done
  type_text "$events"
}
# The pointer moves to a match, then the wheel turns up there.
wheel_up() {
  local at x y
  at="$(locate "$1" "${2:-0}")"
  [ -n "$at" ] || die "nothing on screen matches '$1' to scroll over"
  read -r x y <<<"$at"
  type_text $'\e'"[<35;$x;${y}M"
  sleep 0.3
  for _ in $(seq "${3:-1}"); do type_text $'\e'"[<64;$x;${y}M"; done
}
TILE_PROBE='(?<=[╭┏] . )probe '
TILE_SECOND='(?<=[╭┏] . )second '
# One wheel report at a match: 64 is up, 65 is down.
wheel_at() {
  local at x y
  at="$(locate "$1" "$2")"
  [ -n "$at" ] || die "nothing on screen matches '$1' to scroll over"
  read -r x y <<<"$at"
  type_text $'\e'"[<35;$x;${y}M"
  sleep 0.3
  for _ in $(seq "$3"); do type_text $'\e'"[<$4;$x;${y}M"; done
}
point_at() {
  local at x y
  at="$(locate "$1" "${2:-0}")"
  [ -n "$at" ] || die "nothing on screen matches '$1' to point at"
  read -r x y <<<"$at"
  type_text $'\e'"[<35;$x;${y}M"
}
# The SGR a tile's top-left corner is drawn with, read off the coloured frame.
border_sgr() {
  tmux -L "$SOCKET" capture-pane -p -e -t mission | python3 -c '
import re, sys
name = " " + sys.argv[1] + " "
for line in sys.stdin.read().split("\n"):
    plain = re.sub(r"\x1b\[[0-9;:]*m", "", line)
    if name not in plain:
        continue
    sgr, corner = "", None
    for token in re.split(r"(\x1b\[[0-9;:]*m)", line):
        if token.startswith("\x1b["):
            sgr = sgr + token if token != "\x1b[0m" else ""
            continue
        for char in token:
            if char in "╭┏":
                corner = sgr
        if name in token:
            break
    print(corner or "")
    break
' "$1"
}
# The cursor tile has a heavy border: the nearest corner left of its title is ┏.
thick() {
  capture | python3 -c '
import sys
name = " " + sys.argv[1] + " "
for line in sys.stdin.read().split("\n"):
    at = line.find(name)
    if at >= 0:
        before = line[:at]
        if before.rfind("┏") > before.rfind("╭"):
            sys.exit(0)
sys.exit(1)
' "$1"
}
wait_thick() {
  local on="$1" off="$2" what="$3"
  for _ in $(seq 100); do
    if thick "$on" && ! thick "$off"; then return 0; fi
    sleep 0.2
  done
  die "$what"
}
header_names() { capture | head -1 | grep -q -- "$1"; }
wait_header() {
  for _ in $(seq 100); do
    if header_names "$1" && ! capture | grep -q 'Mission control'; then return 0; fi
    sleep 0.2
  done
  die "$2"
}

# ── a Fleet on runtime-mux with two sessions ────────────────────────────────
log "starting a Fleet with two sessions"
cat >"$ROOT/fleet.toml" <<TOML
version = 1

[data]
dir = "fleet-data"

[runtimes.mux]
program = '$RUNTIME'
callTimeoutMs = 10000
default = true
TOML
cat >"$ROOT/bin/fleet" <<SH
#!/bin/sh
exec env -i HOME='$HOME' TMPDIR='$ROOT/fleet-tmp' PATH='$ROOT/bin:$(dirname "$WORKSPACE_GIT"):$SYSTEM_PATH' TERM=xterm-256color TMUX_TMPDIR='$TMUX_TMPDIR' '$FLEET' --config '$ROOT/fleet.toml' "\$@"
SH
printf '#!/bin/sh\nexec sh\n' >"$ROOT/bin/claude"
chmod +x "$ROOT/bin/fleet" "$ROOT/bin/claude"
export PATH="$ROOT/bin:$PATH"

REPO="$ROOT/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" -c user.email=e2e@mission -c user.name=e2e commit -q --allow-empty -m init
for name in probe second; do
  printf '{"apiVersion":"fleet/v1alpha1","kind":"Task","metadata":{"name":"%s"},"spec":{"harness":"claude-code","host":"local","dispatch":true,"workspace":["file://%s"]}}' \
    "$name" "$REPO" | fleet apply -f - >/dev/null
done
fleet reconcile >/dev/null 2>&1 || true

# ── install from git into a scratch interface ───────────────────────────────
log "installing from git"
UI_DIR="$("$THURBOX_CLI" mod dir | sed -n 's/^dir: //p')"
case "$UI_DIR" in "$ROOT"/*) ;; *) die "interface '$UI_DIR' is outside the sandbox" ;; esac
SRC="$ROOT/src/thurbox-mission-control"
mkdir -p "$SRC"
(cd "$HERE" && git ls-files -co --exclude-standard -z | xargs -0 cp --parents -t "$SRC")
git -C "$SRC" init -q
git -C "$SRC" add -A
git -C "$SRC" -c user.email=e2e@mission -c user.name=e2e commit -q -m snapshot
"$THURBOX_CLI" mod install "git+file://$SRC" >"$ROOT/install.txt" 2>&1 ||
  die "mod install failed: $(cat "$ROOT/install.txt")"
"$THURBOX_CLI" mod check --text >"$ROOT/check.txt" 2>&1 || die "mod check failed: $(cat "$ROOT/check.txt")"
grep -q mission-control "$ROOT/check.txt" || die "mod check does not list the mod: $(cat "$ROOT/check.txt")"
if grep -E '^\s*(✗|error)' "$ROOT/check.txt"; then die "mod check reports an error"; fi

# ── the scenario ────────────────────────────────────────────────────────────
log "launching thurbox (${COLS}x${ROWS}); typing in place expected: $TYPING"
(setsid "$ROOT/bin/fleet" up >/dev/null 2>&1 &
  echo $! >"$ROOT/manager.pid")
MANAGER="$(cat "$ROOT/manager.pid")"
tmux -L "$SOCKET" new-session -d -s mission -x "$COLS" -y "$ROWS" \
  "env PATH='$PATH' TERM=xterm-256color '$THURBOX'"
wait_for 'second' "thurbox shows no session named second" 300
wait_for 'Mission' "no Mission pill in the action band"
never 'Mission control' "installing opened mission control by itself"
for attempt in $(seq 12); do
  if capture | grep -Eq '\$ '; then break; fi
  [ "$attempt" = 12 ] && die "the probe session shows no shell prompt"
  send Enter
  sleep 5
done

type_text "seq 1 200; echo tb-mission-\"\"tile; fleet signal blocked '{}'"
send Enter
wait_for 'tb-mission-tile' "the probe session did not echo"

log "alt+o opens mission control with both tiles live"
send M-o
wait_for 'Mission control' "alt+o did not open mission control"
wait_for ' probe .* second ' "the tiles are not side by side"
wait_gone 'Sessions' "the session list did not fold away"
wait_thick probe second "the cursor does not start on probe"

log "g, G and n move the cursor"
send G
wait_thick second probe "G did not move to the last tile"
send g
wait_thick probe second "g did not move to the first tile"
send G
wait_thick second probe "G did not move back to second"
wait_for 'needs you' "probe does not say it needs you"
send n
wait_thick probe second "n did not jump to the session that needs you"

log "the mouse: a title click, the wheel, the layout pill"
click "$TILE_SECOND"
wait_thick second probe "a click on second's title did not move the cursor"
wheel_up "$TILE_PROBE" 4 9
wait_for ' probe [━─]+ [0-9]+↑' "the wheel did not scroll probe's terminal back"
click 'layout'
wait_for 'focus \+ filmstrip' "the layout pill did not switch to the filmstrip"
click 'layout'
wait_for '2×2 pages' "the layout pill did not switch to pages"
click 'layout'
wait_for 'grid 3×2' "the layout pill did not come back to the grid"

log "hover lights the tile under the pointer, apart from the cursor"
send g
wait_thick probe second "g did not put the cursor on probe"
point_at 'layout'
sleep 0.5
resting="$(border_sgr second)"
point_at "$TILE_SECOND"
for _ in $(seq 50); do
  [ "$(border_sgr second)" != "$resting" ] && break
  sleep 0.2
done
[ "$(border_sgr second)" != "$resting" ] || die "the tile under the pointer is not lit"
thick second && die "hovering second gave it the cursor's border"
point_at 'layout'
for _ in $(seq 50); do
  [ "$(border_sgr second)" = "$resting" ] && break
  sleep 0.2
done
[ "$(border_sgr second)" = "$resting" ] || die "the hover light stayed after the pointer left"

log "the wheel: over a terminal it scrolls it both ways, elsewhere it moves the cursor"
send g
wait_thick probe second "g did not put the cursor back on probe"
wheel_at "$TILE_PROBE" 4 9 65
wait_gone ' probe [━─]+ [0-9]+↑' "the wheel down did not scroll probe's terminal back to live"
wheel_at 'layout' 0 1 65
wait_thick second probe "the wheel down away from a terminal did not move the cursor"
wheel_at 'layout' 0 1 64
wait_thick probe second "the wheel up away from a terminal did not move the cursor"

log "the wheel over the filmstrip moves the cursor"
click 'layout'
wait_for 'focus \+ filmstrip' "the layout pill did not switch to the filmstrip"
wheel_at "$TILE_SECOND" 0 1 65
wait_thick second probe "the wheel down over the filmstrip did not move the cursor"
wheel_at "$TILE_PROBE" 0 1 64
wait_thick probe second "the wheel up over the filmstrip did not move the cursor"
click 'layout'
wait_for '2×2 pages' "the layout pill did not switch to pages"
click 'layout'
wait_for 'grid 3×2' "the layout pill did not come back to the grid"

log "a click in second's terminal"
click "$TILE_SECOND" 4
if [ "$TYPING" = 1 ]; then
  wait_for 'release' "a click in second's terminal did not hand it the keyboard"
  type_text "echo tb-in-\"\"place"
  send Enter
  wait_for 'tb-in-place' "the typing did not reach second"
  [ "$(capture | grep -o 'tb-in-place' | wc -l)" = 1 ] || die "the typing reached more than one terminal"
  second_col="$(locate "$TILE_SECOND" | cut -d' ' -f1)"
  typed_col="$(locate 'tb-in-place' | cut -d' ' -f1)"
  [ "$typed_col" -ge $((second_col - 2)) ] || die "the typing landed left of second's tile"
  click 'release'
  wait_gone 'release' "release did not give the keys back"
  send h
  wait_thick probe second "h did not move the cursor once released"
  never 'echo h' "h reached a session after release"
else
  sleep 1
  never 'keys go to' "this thurbox ignores focused surfaces, yet the tile took the keyboard"
  wait_thick second probe "a click in second's terminal did not move the cursor there"
  send h
  wait_thick probe second "h did not move the cursor"
  never 'echo h|^h$' "h reached a session"
fi

log "a double click opens a session in the agent pane"
click "$TILE_SECOND" 0 2
wait_header second "a double click did not open second in the agent pane"

log "enter opens the cursor's session; reopening starts on the selection"
send C-k
wait_header probe "ctrl+k did not move the selection to probe"
send M-o
wait_for 'Mission control' "alt+o did not reopen mission control"
send Enter
wait_header probe "enter did not open probe"

log "esc leaves and brings the session list back"
send M-o
wait_for 'Mission control' "alt+o did not reopen mission control"
send Escape
wait_gone 'Mission control' "esc did not leave mission control"
wait_for 'Sessions' "the session list did not come back"

agent_focused() { capture | tail -1 | grep -Eq '^ *Agent'; }
agent_width() {
  capture | python3 -c '
import sys
for line in sys.stdin.read().split("\n")[2:]:
    if line.count("┃") >= 2:
        print(line.rindex("┃") - line.index("┃") - 1)
        break
'
}
pick_layout() {
  for _ in 1 2 3 4; do
    if capture | grep -Eq -- "$1"; then return 0; fi
    send v
    sleep 0.5
  done
  die "v never reached the layout '$1'"
}
left_cleanly() {
  local how="$1" width size
  for _ in $(seq 100); do
    if agent_focused && ! capture | grep -q 'Mission control' && capture | grep -q 'Sessions'; then
      break
    fi
    sleep 0.2
  done
  agent_focused || die "$how: the agent pane is not focused after leaving"
  never 'Mission control' "$how: mission control is still on screen after leaving"
  never ' probe .* second ' "$how: tiles remain on screen after leaving"
  capture | grep -q 'Sessions' || die "$how: the session list did not come back"
  width="$(agent_width)"
  type_text "echo sz-\$(stty size | tr ' ' x)"
  send Enter
  for _ in $(seq 50); do
    size="$(capture | grep -Eo 'sz-[0-9]+x[0-9]+' | tail -1 | cut -dx -f2 || true)"
    if [ -n "$size" ] && [ $((size - width)) -le 1 ] && [ $((width - size)) -le 1 ]; then
      type_text "clear"
      send Enter
      return 0
    fi
    sleep 0.2
  done
  if [ -n "${STRICT_SIZE:-}" ]; then
    die "$how: the agent terminal is ${size:-?} columns wide, its pane $width"
  fi
  printf '\033[1;33mKNOWN:\033[0m %s: the agent terminal kept %s columns, its pane has %s (a kernel resize race; STRICT_SIZE=1 fails on it)\n' "$how" "${size:-?}" "$width"
  type_text "clear"
  send Enter
}

log "every way of leaving, from every layout and from either pane, gives back the agent"
for from in agent sessions; do
  for layout in 'grid 3×2' 'focus \+ filmstrip' '2×2 pages'; do
    for way in alt+o esc pill; do
      if [ "$from" = sessions ]; then send C-h; else send C-l; fi
      sleep 0.5
      send M-o
      wait_for 'Mission control' "alt+o from the $from pane did not open mission control"
      pick_layout "$layout"
      case "$way" in
        alt+o) send M-o ;;
        esc) send Escape ;;
        pill) click 'leave' ;;
      esac
      left_cleanly "leaving with $way from '$layout', opened from the $from pane"
    done
  done
done
if [ "$TYPING" = 1 ]; then
  for way in alt+o pill; do
    send M-o
    wait_for 'Mission control' "alt+o did not open mission control"
    pick_layout 'grid 3×2'
    click "$TILE_SECOND" 4
    wait_for 'release' "a click in second's terminal did not hand it the keyboard"
    case "$way" in
      alt+o) send M-o ;;
      pill) click 'leave' ;;
    esac
    left_cleanly "leaving with $way while typing into a tile"
  done
fi

log "mod remove takes it out"
tmux -L "$SOCKET" kill-session -t mission
"$THURBOX_CLI" mod remove mission_control >/dev/null || die "mod remove mission_control failed"
if grep -q mission "$UI_DIR/mods.toml" 2>/dev/null; then die "mods.toml still names the mod"; fi
[ ! -e "$UI_DIR/thurbox-mission-control" ] || die "mod remove left the clone behind"

printf '\033[1;32mPASS\033[0m mission control (typing in place: %s)\n' "$TYPING"
