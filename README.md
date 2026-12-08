# thurbox-mission-control

A [thurbox](https://github.com/Thurbeen/thurbox) pane that shows every session
at once, each as a live tile, on `alt+o`.

![Six sessions as live tiles: alt+o opens the grid, v cycles three layouts, a click types into one tile, enter opens it](https://github.com/Thurbeen/thurbox-mission-control/releases/download/v0.1.0/demo.gif)

[The same demo as a video](https://github.com/Thurbeen/thurbox-mission-control/releases/download/v0.1.0/demo.mp4)

Each tile shows the session's live terminal, its repository and agent, what
the agent last said, and how long it has been in its state. The border takes
the colour of that state. A tile at least 26 columns wide adds a context gauge
when the agent reports context use. A blocked tile pulses and names what it
waits for. A tile too short for 3 rows of terminal, and every filmstrip tile,
shows no terminal.

## Install

```sh
thurbox-cli mod install git+https://github.com/Thurbeen/thurbox-mission-control
thurbox-cli mod check
```

`thurbox-cli mod update` fetches a newer version. `RECIPE.md` tells the agent
that installs the mod what it needs and offers.

It needs no layout edit. The pane is a switch alternate of the `center` slot,
so the agent pane stays the default until you press `alt+o`. A `Mission` pill in the
action band names the key. While mission control is open, the session list
folds away; it comes back when you leave.

## Keys and palette actions

| Key | Palette action | What it does |
| --- | --- | --- |
| `alt+o` | `mission.toggle` | Open mission control, or go back (global) |
| `esc` | `mission.leave` | Leave mission control |
| `h` `l` or `left` `right` | `mission.left` `mission.right` | Previous or next tile |
| `k` `j` or `up` `down` | `mission.up` `mission.down` | Tile above or below |
| `g` `G` | `mission.first` `mission.last` | First or last tile |
| `pageup` `pagedown` | `mission.page_up` `mission.page_down` | Previous or next page; one tile in the filmstrip |
| `n` | `mission.next_blocked` | Next session that needs you |
| `v` | `mission.variant` | Next layout: 3×2 grid, one large tile with a filmstrip, 2×2 pages |
| `enter` | `mission.zoom` | Open the selected session in the agent pane |
| none | `mission.engage` | Type into the selected tile's session |
| none | `mission.release` | Give the keys back to tile navigation |

Every key is declared in the pane, so you can rebind it with `F1`, which saves
to `ui.json`. thurbox's `Ctrl+P` palette lists every action above. The footer
shows the keys that work now, and each footer pill is a button.

Mouse:

| Gesture | What it does |
| --- | --- |
| Click a tile's title | Move the cursor to it |
| Click inside a tile's terminal | Type into that session (see below) |
| Double-click a tile | Open its session in the agent pane |
| Point at a tile | Light its border, unless it has the cursor |
| Wheel over a tile that shows a terminal | Scroll that terminal; a `N↑` count shows how far |
| Wheel anywhere else | Move the cursor, as `up` and `down` do |
| Click a footer pill | Run it |

Typing into a tile: the border turns bright, a `keys go to <name>` band
replaces the last line, and every key goes to that session, `esc` included.
The tile is the session's real terminal, so you can answer a blocked prompt
there as in the agent pane. Click `release` in the footer or run
`mission.release` to stop. `alt+o` still leaves. On a thurbox without
`thurbox.focused_surfaces`, such as 3.38.0, a click in the terminal only moves
the cursor, so no key reaches the wrong session.

## Settings

None. Only the key bindings can change.

## Remove

```sh
thurbox-cli mod remove git+https://github.com/Thurbeen/thurbox-mission-control
```

## Requirements

- thurbox 3.38.0 or later. Typing into a tile also needs a thurbox that
  publishes `thurbox.focused_surfaces`; no release up to 3.40.0 does.
- Linux or macOS.
- No capability. The pane reads sessions, metrics and the theme from the
  snapshot, and writes only the selection, the focus and whether the session
  list is shown.
- No other program.

## Interface

The pane knows no other mod. This is everything it reads and offers, for
anyone wiring it to something else.

Reads:

| Input | Shape |
| --- | --- |
| `thurbox.sessions` | the session list: `id`, `name`, `status`, `status_since_ms`, `status_source`, `activity`, `notification`, `repo`, `place`, `host`, `agent`, `detected_agent`, `reports_as` |
| `thurbox.metrics.sessions[id].agent.context_used_percent` | number, 0 to 100, for the context gauge |
| `thurbox.focused_surfaces` | `true` when thurbox can route keys to a tile; anything else turns typing in place off |
| `thurbox.hover.id` | the element under the pointer: the wheel scrolls that tile's terminal, and the tile's border lights up |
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

## Limits

- A tile is the session's real terminal at the tile's size. Opening mission
  control resizes each shown session to its tile; `enter` resizes the opened
  one back. The others keep their tile size until something shows them again,
  and anyone else attached sees that size.
- After you leave, a session sometimes keeps its last tile size instead of
  the agent pane's. A resize race outside this mod causes it; the e2e script
  reports each case as `KNOWN`.
- It conflicts with any other mod that takes `alt+o`.
- On 3.38.0, `thurbox-cli mod check` prints one warning: `on_click handles
  gestures that are not advertised as catalog actions`. It gives that warning
  for any mod that handles clicks. 3.40.0 prints none.

## Develop

```sh
selene . && stylua --check .
tests/independence.sh
tests/recipe.sh
tests/e2e/mission_control.sh
```

`tests/independence.sh` fails if a tracked file links to another mod's
repository or `require`s one, or if this README has no `## Interface` section.
`tests/recipe.sh` checks that mod.toml's `[agent]` and RECIPE.md follow
thurbox's recipe contract.

The e2e installs the mod from git into a real thurbox with two Fleet sessions,
under a throwaway HOME. It needs tmux, python3, git and the thurbox release
binaries (`thurbox`, `thurbox-cli`, `fleet`, `runtime-mux`, `workspace-git`)
on `PATH`, or `THURBOX_BIN` naming their directory.

## License

MIT
