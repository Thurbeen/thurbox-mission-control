# Agent rules

Mission control is a thurbox interface pane (Lua) that tiles every session.
Read README.md first.

- For an issue, first write an end-to-end test that reproduces it, and see it
  fail for the intended reason. New behaviour starts with a failing test.
- Never give estimates of time, effort or completion.
- Keep it simple. Prefer a diagram to a long explanation.
- Check versions in registries and release pages; never guess one.
- Write no comments in code.

## Boundaries

- The pane declares no capability. It reads the snapshot and writes only the
  selection, the focus and whether the session list is shown.
- Theme roles only, no colours. Every key is declared in the pane; `alt+o` is
  its only global key.
- Typing into a tile is gated on `thurbox.focused_surfaces`. On a thurbox
  without it the pane claims every key, so none reaches a session.
- The mod VM has no `os`, `io` or clock. `selene .` checks the sandbox
  against the vendored `thurbox.yml`, which must match CI's `THURBOX_TAG`.
- No GIF or video is committed. Demo media are release assets, and
  `[gallery] media` in `mod.toml` and the README link them by URL.

## Tests

| Command | Proves |
| --- | --- |
| `selene . && stylua --check .` | The Lua is sound and stays in the sandbox |
| `tests/e2e/mission_control.sh` | The pane in a real thurbox against a real Fleet |
| `tests/independence.sh` | No other mod is named or reached; README documents the Interface |
| `tests/recipe.sh` | mod.toml's `[agent]` and RECIPE.md follow thurbox's recipe contract |

The e2e runs under a throwaway HOME and refuses an interface outside it. Keep
that guard.

## Publishing

Publishing uses the `publish` skill and `.publish.yaml`. Squash merge only,
with a conventional PR title.
