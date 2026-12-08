# mission-control

Every session at once, each as a live tile, on `alt+o`.

## What you see

A focusable pane named `mission-control`, a `switch` alternate of the
`center` slot: the agent pane stays the default until `alt+o` swaps it in.
Each tile shows the session's live terminal, its repository and agent, what
the agent last said and how long it has been in its state. `v` cycles three
layouts: a 3×2 grid, one large tile with a filmstrip, and 2×2 pages. While it
is open the session list folds away. A `Mission` pill in the action band runs
`alt+o`'s action.

## Interface

- Reads: `thurbox.sessions` (`id`, `name`, `status`, `status_since_ms`,
  `status_source`, `activity`, `notification`, `repo`, `place`, `host`,
  `agent`, `detected_agent`, `reports_as`),
  `thurbox.metrics.sessions[id].agent.context_used_percent` (number, 0 to
  100, for the context gauge), `thurbox.focused_surfaces` (`true` turns on
  typing into a tile), `thurbox.hover.id`, `store.selected`,
  `store["panels.sessions"]` and the `focus.pane` event (`from`, `to`). No
  setting and no file.
- Runs: nothing. It declares no capability.
- Exposes: no setting and no `user.*` event. It writes `store.selected` (a
  session id, when it opens one), `store["mission.hid_sessions"]` (`true`
  while it has hidden the session list, else `nil`) and
  `store["panels.sessions"]` (to hide and show the session list). Actions in
  the palette: `mission.toggle`, `mission.leave`, `mission.left`,
  `mission.right`, `mission.up`, `mission.down`, `mission.first`,
  `mission.last`, `mission.page_up`, `mission.page_down`, `mission.variant`,
  `mission.zoom`, `mission.next_blocked`, `mission.engage`,
  `mission.release`. Addressed actions `mission.select`,
  `mission.engage_session` and `mission.open` take a required string arg
  `session` (a session id).
- Keys: `alt+o` toggles the pane (global). While focused: `h`/`l` or
  `left`/`right`, `k`/`j` or `up`/`down`, `g`/`G`, `pageup`/`pagedown`, `n`
  (next blocked session), `v` (next layout), `enter` (open the session in the
  agent pane), `esc` (leave). Every key can be rebound with `F1`.

## Setup

1. Run `thurbox-cli mod check`.

It needs no layout line, program, setting or capability grant.

## Integration

This mod provides no topic and accepts none.

## Watch out

- A tile is the session's real terminal at the tile's size. Opening the pane
  resizes each shown session to its tile; anyone else attached sees that
  size until something shows the session again.
- After the pane closes, a session sometimes keeps its last tile size instead
  of the agent pane's. A resize race outside this mod causes it; it is not a
  broken install.
- Typing into a tile needs a thurbox that publishes
  `thurbox.focused_surfaces`. Without it a click only moves the cursor.
- It needs thurbox 3.38.0 or later. Another mod may claim `alt+o`;
  `mod check` names a clash.
- On thurbox 3.38.0, `mod check` warns that `on_click handles gestures that
  are not advertised as catalog actions`. That warning is expected.

## Remove

Close the pane (`esc`) before `mod remove`. Removed while open, it leaves the
session list hidden until the user shows it again or restarts thurbox.

## Done when

`thurbox-cli mod check` exits 0, and `alt+o` shows a tile per session.
