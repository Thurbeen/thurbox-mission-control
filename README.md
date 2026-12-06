# thurbox-mission-control

Every thurbox session at once, each as a live tile. Press `alt+o` and the
centre of the screen turns into a wall of tiles. The session list folds away
while it is open and comes back when you leave.

![Six sessions as live tiles: alt+o opens the grid, v cycles three layouts, a click types into one tile, enter opens it](https://github.com/Thurbeen/thurbox-mission-control/releases/download/v0.1.0/demo.gif)

[The same demo as a video](https://github.com/Thurbeen/thurbox-mission-control/releases/download/v0.1.0/demo.mp4)

## Install and remove

```bash
thurbox-cli mod install git+https://github.com/Thurbeen/thurbox-mission-control
thurbox-cli mod remove mission_control
```

The install needs no `layout.lua` edit. The pane shares the `center` slot with
the agent pane as a switch alternate. The agent stays the default, so the screen
looks the same until you press `alt+o`. A `Mission` pill in the action band
names the key.

## Requirements

- thurbox 3.38.0 or later, on Linux or macOS.
- Typing into a tile needs a thurbox that publishes `thurbox.focused_surfaces`.
  3.38.0 does not; on it, a click in a tile's terminal only moves the cursor,
  so no keystroke can reach the wrong session. Everything else works.
- It conflicts with any other mod that takes `alt+o`.

## What a tile shows

- the session's terminal, painted live;
- its repository and agent, and a context gauge on a tile at least 32 columns
  wide once the agent reports context use;
- what the agent last said about itself;
- a border in the colour of the session's state, and how long it has been in
  that state.

A blocked tile names what it waits for on a tinted band, and the band and its
border pulse while the interface animates. A tile too short for three rows of
terminal goes compact: its title, repository and last line, no terminal. The
filmstrip's small tiles are always compact.

## Keys

All of them are declared in the mod, so `ui.json` `bindings` or `F1` can rebind
them, and thurbox's `Ctrl+P` palette lists them.

| Key | What it does |
|---|---|
| `alt+o` | open mission control, or go back to where you were |
| `esc` | leave mission control |
| `h` `j` `k` `l` or the arrows | move between tiles |
| `g` `G` | the first or last tile |
| `pageup` `pagedown` | the previous or next page of tiles; one tile in the filmstrip |
| `n` | the next session that needs you |
| `v` | next layout: a 3×2 grid, one large tile with a filmstrip of the others, 2×2 pages for small terminals |
| `enter` | open the selected session in the agent pane |

The footer shows the keys that work at that moment, and each of its pills is a
button.

## Mouse, and typing into a tile

- Click a tile's title to put the cursor on it.
- Click inside a tile's terminal to type into that session without leaving
  mission control. The tile's border turns bright, a `keys go to <name>` band
  replaces its last line, and the caret moves into it. Every key goes to that
  session, `esc` included. The other tiles stay live around it.
- Click `release` in the footer, or run `mission.release` from the `Ctrl+P` palette, to
  give the keys back to the tiles. `alt+o` still leaves.
- Double-click a tile to open its session in the agent pane.
- The tile under the pointer is lit, apart from the cursor's tile.
- The wheel over a tile's terminal scrolls that terminal back and forward. A
  `N↑` count in its corner says how far.
- The wheel anywhere else, such as the filmstrip's small tiles, the header or
  the footer, moves the cursor, as `up` and `down` do.
- Click `layout`, `page` or any other footer pill to run it.

The `Ctrl+P` palette also offers `mission.engage`, which types into the tile under the
cursor. The shared keymap gives no key to it or to `mission.release`. Bind one in
`ui.json` if you want one.

## Capabilities

It declares none: no `run`, no `files`, no `sessions`, no `program`. It reads
sessions, metrics and the theme from the snapshot, and writes only the
selection, the focus and whether the session list is shown.

`thurbox-cli mod check` on 3.38 prints one warning for it: `on_click handles
gestures that are not advertised as catalog actions`. 3.38 gives that warning
for any installed mod that handles clicks. Later versions check the mouse
baseline instead (hover, click, wheel), and report nothing for this mod.

## What to know before you install it

- A live tile is the session's real terminal at the tile's size. Opening mission
  control resizes each shown session to its tile, and `enter` resizes the zoomed
  one back to the agent pane. The others keep their tile size until something
  shows them again, and anyone else attached to those sessions sees that size.
  Agents redraw on each resize, as they do when you resize the window.
- Known issue in thurbox's resize path, not in this mod: after you leave, a
  session sometimes keeps the size of its last tile instead of the agent
  pane's. The end-to-end script reports each case as `KNOWN`.
- The context gauge appears only for agents that report context use.
- A tile you type into is the session's real terminal. Answer a blocked prompt
  there the way you would in the agent pane.

## Interface

The pane knows no other mod. This is everything it reads and offers, for
anyone wiring it to something else.

Reads:

| Input | Shape |
| --- | --- |
| `thurbox.sessions` | the session list: `id`, `name`, `status`, `status_since_ms`, `status_source`, `activity`, `notification`, `repo`, `place`, `host`, `agent`, `detected_agent`, `reports_as` |
| `thurbox.metrics.sessions[id].agent.context_used_percent` | number, 0 to 100, for the context gauge |
| `thurbox.focused_surfaces` | `true` when thurbox can route keys to a tile; anything else turns typing in place off |
| `thurbox.hover.id` | the element under the pointer, for the wheel |
| `store.selected` | the selected session id, where the cursor starts |
| Event `focus.pane` | `from` and `to` pane names, to know when it opens and closes |

Offers:

| Output | Shape |
| --- | --- |
| Pane | `mission-control`, a `switch` alternate of the `center` slot |
| Actions | `mission.toggle`, `mission.leave`, `mission.left`, `mission.right`, `mission.up`, `mission.down`, `mission.first`, `mission.last`, `mission.page_up`, `mission.page_down`, `mission.variant`, `mission.zoom`, `mission.next_blocked`, `mission.engage`, `mission.release`, all in the command palette |
| Addressed actions | `mission.select`, `mission.engage_session`, `mission.open`, each with a required string arg `session` (a session id) |
| Key | `alt+o`, global, runs `mission.toggle`; the others work only in the pane |
| Pill | **Mission**, runs `mission.toggle` |

Writes:

| Output | Shape |
| --- | --- |
| `store.selected` | thurbox's own selection key, set to a session id when `enter`, a double click or `mission.open` opens it |
| `store["mission.hid_sessions"]` | `true` while it has hidden the session list, `nil` after it shows it again |
| Focus | `command("focus", { text = "mission-control" })` to open, `{ text = "agent" }` to leave or open a session |
| Session list | hides the `sessions` panel when it opens, shows it again when it closes, only if it was shown |

Its other state lives in its own `state`. It runs no program, declares no
capability and exposes no file or CLI.

## Tests

| Command | Proves |
|---|---|
| `selene . && stylua --check .` | The Lua is sound and stays inside the mod sandbox |
| `tests/e2e/mission_control.sh` | Installed from git into a real thurbox with two real Fleet sessions: the tiles, every key, the mouse, typing into one tile only (or, on 3.38.0, a click that only moves the cursor), and `mod remove` |

The end-to-end script needs tmux, python3, git and the binaries of a thurbox
release (`thurbox`, `thurbox-cli`, `fleet`, `runtime-mux`, `workspace-git`) on
`PATH`, or `THURBOX_BIN` naming their directory. It runs under a throwaway HOME.

## License

MIT
