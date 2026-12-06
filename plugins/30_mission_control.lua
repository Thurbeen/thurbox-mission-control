local panels = require("lib.panels")
local hover = require("lib.hover")
local theme = require("lib.theme")
local ui = require("lib.ui")
local widgets = require("lib.widgets")

local NAME = "mission-control"

local VARIANTS = { "grid", "film", "pages" }

local VARIANT_LABELS = {
  grid = "grid 3×2",
  film = "focus + filmstrip",
  pages = "2×2 pages",
}

local PAGE_SHAPES = {
  grid = { cols = 3, rows = 2 },
  pages = { cols = 2, rows = 2 },
}

local FILMSTRIP_COLS = 32
local GAUGE_COLS = 8
local GAUGE_MIN_TILE_COLS = 24
local CONTEXT_WARN_RATIO = 0.7
local TILE_CHROME_ROWS = 4
local MIN_SURFACE_ROWS = 3
local FULL_TILE_MIN_ROWS = TILE_CHROME_ROWS + MIN_SURFACE_ROWS
local COMPACT_TILE_ROWS = 5
local SPACER_MIN_TILE_ROWS = 12
local BLOCKED_PULSE_HZ = 2
local UNFOCUSED_BORDER_TINT = 0.55
local BAND_TINT_LOW = 0.2
local BAND_TINT_HIGH = 0.4
local PILL_TINT = 0.22
local HIDDEN_SESSIONS_KEY = "mission.hid_sessions"
local TILE_ID_PREFIX = "mission-tile:"
local CHIP_ID_PREFIX = "mission-chip:"
local SCROLL_LINES = 3
local SCROLL_MAX = 2000

local function sessions()
  return (thurbox and thurbox.sessions) or {}
end

local function variant()
  return state.variant or VARIANTS[1]
end

local function cursor_index(list)
  return widgets.index_of(list, state.cursor) or widgets.index_of(list, store.selected) or 1
end

local function page_size(shape)
  return shape.cols * shape.rows
end

local function tint(colour, amount)
  return theme.tint(colour, amount) or colour
end

local function session_metrics(session)
  local metrics = thurbox.metrics and thurbox.metrics.sessions
  return metrics and metrics[session.id]
end

local function context_ratio(session)
  local sample = session_metrics(session)
  local percent = sample and sample.agent and sample.agent.context_used_percent
  return percent and percent / 100 or nil
end

local function pulse_on(ctx)
  return math.floor(ctx.elapsed * BLOCKED_PULSE_HZ) % 2 == 0
end

local function short_age(since_ms)
  local seconds = math.floor(math.max(0, widgets.now_ms() - since_ms) / 1000)
  if seconds < 60 then
    return seconds .. "s"
  elseif seconds < 3600 then
    return math.floor(seconds / 60) .. "m"
  elseif seconds < 86400 then
    return math.floor(seconds / 3600) .. "h"
  end
  return math.floor(seconds / 86400) .. "d"
end

local function border_colour(status, focused, blocked)
  if focused then
    return theme.border_focused
  elseif blocked then
    return status.color
  end
  return tint(status.color, UNFOCUSED_BORDER_TINT)
end

local function tile_id(session)
  return TILE_ID_PREFIX .. session.id
end

local function chip_id(session)
  return CHIP_ID_PREFIX .. session.id
end

local function after_prefix(id, prefix)
  return id and id:sub(1, #prefix) == prefix and id:sub(#prefix + 1) or nil
end

local function live_session_of_id(id)
  return after_prefix(id, TILE_ID_PREFIX)
end

local function session_of_tile_id(id)
  return after_prefix(id, TILE_ID_PREFIX) or after_prefix(id, CHIP_ID_PREFIX)
end

local function hovered(session)
  return hover.id(tile_id(session)) or hover.id(chip_id(session))
end

local function scroll_of(id)
  return state["scroll:" .. id] or 0
end

local function engaged(session)
  return state.engaged ~= nil and state.engaged == session.id
end

local function tile_frame(session, focused, ctx)
  local status = theme.status(session.status)
  local glyph =
    ui.status(session.status, ctx.elapsed, ui.printing(session.id), session.status_source)
  local blocked = session.status == "blocked"
  local thick = focused or (blocked and pulse_on(ctx))
  local frame = {
    title = {
      { text = " " .. glyph.glyph .. " ", style = { fg = status.color } },
      { text = session.name .. " ", style = { fg = status.color, bold = true } },
    },
    border_type = thick and "thick" or "rounded",
    border_style = {
      fg = engaged(session) and theme.accent_bright
        or (not focused and hovered(session) and theme.text)
        or border_colour(status, focused, blocked),
    },
  }
  local corner = {}
  local scroll = scroll_of(session.id)
  if scroll > 0 then
    corner[#corner + 1] = { text = " " .. scroll .. "↑ ", style = { fg = theme.accent } }
  end
  if session.status_since_ms then
    corner[#corner + 1] =
      { text = " " .. short_age(session.status_since_ms) .. " ", style = { fg = theme.muted } }
  end
  if #corner > 0 then
    frame.overlay = { top_right = corner }
  end
  return frame
end

local function last_path_segment(path)
  return path and path:match("([^/\\]+)[/\\]*$") or path
end

local function detail_line(session, width)
  local agent = last_path_segment(session.reports_as or session.detected_agent or session.agent)
    or ""
  local where = (last_path_segment(session.repo) or session.place or "") .. " · " .. agent
  local ratio = width >= GAUGE_MIN_TILE_COLS and context_ratio(session)
  if not ratio then
    return {
      type = "text",
      len = 1,
      text = { { theme.dim(" " .. widgets.truncate(where, width - 1)) } },
    }
  end
  local role = ratio < CONTEXT_WARN_RATIO and theme.info or theme.warn
  local gauge = widgets.gauge(ratio, { width = GAUGE_COLS - 1, style = { fg = role } })
  return {
    type = "box",
    axis = "horizontal",
    len = 1,
    children = {
      {
        type = "text",
        fill = 1,
        text = { { theme.dim(" " .. widgets.truncate(where, width - GAUGE_COLS - 2)) } },
      },
      { type = "text", len = GAUGE_COLS, text = gauge.text },
    },
  }
end

local function said_line(session, width)
  local said = session.activity or session.status
  return {
    type = "text",
    len = 1,
    text = { { theme.dim(" " .. widgets.truncate(said, width - 1)) } },
  }
end

local function blocked_band(session, ctx)
  local blocked = theme.status("blocked")
  local why = session.notification or session.activity or "needs you"
  local chord = ui.chord("mission.zoom")
  local how = chord and (" · " .. ui.short_chord(chord) .. " to answer") or ""
  local strength = pulse_on(ctx) and BAND_TINT_HIGH or BAND_TINT_LOW
  return {
    type = "text",
    len = 1,
    style = { fg = blocked.color, bg = tint(blocked.color, strength), bold = true },
    text = { { { text = " " .. blocked.glyph .. " " .. why .. how } } },
  }
end

local function typing_band(session)
  return {
    type = "text",
    len = 1,
    style = { fg = theme.accent_bright, bg = tint(theme.accent, BAND_TINT_HIGH), bold = true },
    text = { { { text = " ⌨ keys go to " .. session.name } } },
  }
end

local function bottom_row(session, ctx, width)
  if engaged(session) then
    return typing_band(session)
  elseif session.status == "blocked" then
    return blocked_band(session, ctx)
  end
  return said_line(session, width)
end

local function tile_rows(session, ctx, width, with_surface, height)
  local rows = { detail_line(session, width) }
  if with_surface and height >= SPACER_MIN_TILE_ROWS then
    rows[#rows + 1] = { type = "text", len = 1, text = "" }
  end
  if with_surface then
    rows[#rows + 1] = {
      type = "box",
      axis = "horizontal",
      fill = 1,
      children = {
        { type = "text", len = 1, text = "" },
        {
          type = "surface",
          session = session.id,
          fill = 1,
          scroll = scroll_of(session.id),
          focused = engaged(session),
        },
      },
    }
  else
    rows[#rows + 1] = { type = "text", fill = 1, text = "" }
  end
  rows[#rows + 1] = bottom_row(session, ctx, width)
  return rows
end

local function tile(session, focused, ctx, size, live)
  local frame = tile_frame(session, focused, ctx)
  local inner = size.cols - 2
  if size.rows < COMPACT_TILE_ROWS then
    return {
      type = "box",
      id = chip_id(session),
      fill = 1,
      frame = frame,
      children = { said_line(session, inner) },
    }
  end
  local with_surface = live and size.rows >= FULL_TILE_MIN_ROWS
  return {
    type = "box",
    id = with_surface and tile_id(session) or chip_id(session),
    fill = 1,
    frame = frame,
    children = tile_rows(session, ctx, inner, with_surface, size.rows),
  }
end

local function page_of(list, index, shape)
  local per_page = page_size(shape)
  local page = math.floor((index - 1) / per_page)
  return page, math.floor((#list - 1) / per_page) + 1
end

local function grid(list, index, shape, ctx, width, height)
  local page = page_of(list, index, shape)
  local first = page * page_size(shape) + 1
  local size = { cols = math.floor(width / shape.cols), rows = math.floor(height / shape.rows) }
  local rows = {}
  for r = 0, shape.rows - 1 do
    local cells = {}
    for c = 0, shape.cols - 1 do
      local at = first + r * shape.cols + c
      local session = list[at]
      cells[#cells + 1] = session and tile(session, at == index, ctx, size, true)
        or { type = "text", fill = 1, text = "" }
    end
    rows[#rows + 1] = { type = "box", axis = "horizontal", fill = 1, children = cells }
  end
  return { type = "box", fill = 1, children = rows }
end

local function filmstrip_window(list, index, slots)
  local others = {}
  for at, session in ipairs(list) do
    if at ~= index then
      others[#others + 1] = session
    end
  end
  local start = math.max(1, math.min(index - math.floor(slots / 2), #others - slots + 1))
  local shown = {}
  for at = start, math.min(#others, start + slots - 1) do
    shown[#shown + 1] = others[at]
  end
  return shown
end

local function film(list, index, ctx, width, height)
  if #list == 1 then
    local whole = tile(list[index], true, ctx, { cols = width, rows = height }, true)
    return { type = "box", fill = 1, children = { whole } }
  end
  local main = { cols = width - FILMSTRIP_COLS, rows = height }
  local strip_tile = { cols = FILMSTRIP_COLS, rows = COMPACT_TILE_ROWS }
  local slots = math.max(1, math.floor(height / COMPACT_TILE_ROWS))
  local strip = {}
  for _, session in ipairs(filmstrip_window(list, index, slots)) do
    strip[#strip + 1] = tile(session, false, ctx, strip_tile, false)
  end
  return {
    type = "box",
    axis = "horizontal",
    fill = 1,
    children = {
      tile(list[index], true, ctx, main, true),
      { type = "box", len = FILMSTRIP_COLS, children = strip },
    },
  }
end

local SUMMARY_ORDER = { "working", "blocked", "background", "done", "idle" }

local function host_count(list)
  local seen, count = {}, 0
  for _, session in ipairs(list) do
    local host = session.host or "local"
    if not seen[host] then
      seen[host] = true
      count = count + 1
    end
  end
  return count
end

local function counts_spans(list)
  local by_status = {}
  for _, session in ipairs(list) do
    by_status[session.status] = (by_status[session.status] or 0) + 1
  end
  local spans = {}
  for _, status in ipairs(SUMMARY_ORDER) do
    local count = by_status[status]
    if count then
      local look = theme.status(status)
      spans[#spans + 1] = {
        text = look.glyph .. " " .. count .. "  ",
        style = { fg = look.color, bold = true },
      }
    end
  end
  local hosts = host_count(list)
  local where = hosts == 1 and "1 host" or (hosts .. " hosts")
  spans[#spans + 1] = theme.dim(#list .. " sessions · " .. where .. " ")
  return spans
end

local function spans_width(spans)
  local width = 0
  for _, span in ipairs(spans) do
    width = width + widgets.len(span.text)
  end
  return width
end

local function variant_label(list, index)
  local mode = variant()
  local label = VARIANT_LABELS[mode]
  local shape = PAGE_SHAPES[mode]
  if shape then
    local page, pages = page_of(list, index, shape)
    if pages > 1 then
      label = label .. " · page " .. (page + 1) .. "/" .. pages
    end
  end
  return label
end

local function right_aligned(left, right)
  return {
    type = "box",
    axis = "horizontal",
    len = 1,
    children = {
      { type = "text", fill = 1, text = { left } },
      { type = "text", len = spans_width(right), text = { right } },
    },
  }
end

local function summary(list, index)
  return right_aligned({
    {
      text = " Mission control ",
      style = { fg = theme.accent, bg = tint(theme.accent, PILL_TINT), bold = true },
    },
    theme.dim(" › "),
    { text = variant_label(list, index), style = { fg = theme.text, bold = true } },
  }, counts_spans(list))
end

local FOOTER = {
  { "mission.leave", "leave", "action:mission.leave" },
  { "mission.right", "move", "action:mission.right" },
  { "mission.zoom", "open", "action:mission.zoom" },
  { "mission.variant", "layout", "action:mission.variant" },
}

local NEEDS_YOU_HINT = { "mission.next_blocked", "needs you", "action:mission.next_blocked" }

local PAGE_HINT = { "mission.page_down", "page", "action:mission.page_down" }

local ENGAGED_FOOTER = {
  { "mission.release", "release", "action:mission.release" },
  { "mission.toggle", "leave", "action:mission.toggle" },
}

local function footer_entry(action, label, role)
  local pill = { fg = theme.accent, bg = tint(theme.accent, PILL_TINT), bold = true }
  local chord = ui.chord(action)
  local spans = {}
  if chord then
    spans[#spans + 1] = { text = " " .. ui.short_chord(chord) .. " ", style = pill }
    spans[#spans + 1] = { text = " " .. label .. " ", style = { fg = theme.muted } }
  else
    spans[#spans + 1] = { text = " " .. label .. " ", style = pill }
  end
  return {
    type = "text",
    len = spans_width(spans) + 2,
    role = role,
    text = { spans },
  }
end

local function footer(list, index)
  local entries
  if state.engaged then
    entries = ENGAGED_FOOTER
  else
    entries = { table.unpack(FOOTER) }
    for _, session in ipairs(list) do
      if session.status == "blocked" then
        entries[#entries + 1] = NEEDS_YOU_HINT
        break
      end
    end
    if PAGE_SHAPES[variant()] then
      entries[#entries + 1] = PAGE_HINT
    end
  end
  local children = {}
  for _, entry in ipairs(entries) do
    children[#children + 1] = footer_entry(entry[1], entry[2], entry[3])
  end
  local label = { theme.dim(variant_label(list, index) .. " ") }
  children[#children + 1] = { type = "text", fill = 1, text = "" }
  children[#children + 1] = { type = "text", len = spans_width(label), text = { label } }
  return { type = "box", axis = "horizontal", len = 1, children = children }
end

local function empty(ctx)
  return {
    type = "text",
    text = ui.empty({
      title = "No sessions to watch",
      width = ctx.width,
      hint = "%s goes back",
      hint_action = "mission.toggle",
    }),
  }
end

local function body(list, index, ctx)
  local height = math.max(0, ctx.height - 2)
  local mode = variant()
  if mode == "film" then
    return film(list, index, ctx, ctx.width, height)
  end
  return grid(list, index, PAGE_SHAPES[mode], ctx, ctx.width, height)
end

local function step(delta)
  local list = sessions()
  if #list == 0 then
    return
  end
  local index = math.max(1, math.min(cursor_index(list) + delta, #list))
  state.cursor = list[index].id
end

local function columns()
  local shape = PAGE_SHAPES[variant()]
  return shape and shape.cols or 1
end

local function tiles_per_page()
  local shape = PAGE_SHAPES[variant()]
  return shape and page_size(shape) or 1
end

local function next_variant()
  local mode = variant()
  for at, name in ipairs(VARIANTS) do
    if name == mode then
      state.variant = VARIANTS[at % #VARIANTS + 1]
      return
    end
  end
  state.variant = VARIANTS[1]
end

local function hide_session_column()
  if panels.shown("sessions") then
    panels.hide("sessions")
    store[HIDDEN_SESSIONS_KEY] = true
  end
end

local function restore_session_column()
  if store[HIDDEN_SESSIONS_KEY] then
    store[HIDDEN_SESSIONS_KEY] = nil
    panels.show("sessions")
  end
end

local function release()
  state.engaged = nil
end

local function cursor_session()
  local list = sessions()
  return list[cursor_index(list)]
end

local function can_type_in_place()
  return rawget(thurbox, "focused_surfaces") == true
end

local function engage(id)
  if not can_type_in_place() then
    return
  end
  state.cursor = id
  state.engaged = id
  state["scroll:" .. id] = nil
end

local function zoom(id)
  if not id then
    return
  end
  release()
  state.cursor = id
  store.selected = id
  command("focus", { text = "agent" })
end

local function leave()
  state.cursor = nil
  release()
  command("focus", { text = "agent" })
end

local ACTIONS = {
  ["mission.toggle"] = function()
    if state.open then
      leave()
    else
      state.cursor = nil
      command("focus", { text = NAME })
    end
  end,
  ["mission.leave"] = leave,
  ["mission.first"] = function()
    local list = sessions()
    state.cursor = list[1] and list[1].id
  end,
  ["mission.last"] = function()
    local list = sessions()
    state.cursor = list[#list] and list[#list].id
  end,
  ["mission.next_blocked"] = function()
    local list = sessions()
    local from = cursor_index(list)
    for offset = 1, #list do
      local session = list[(from + offset - 1) % #list + 1]
      if session.status == "blocked" then
        state.cursor = session.id
        return
      end
    end
  end,
  ["mission.left"] = function()
    step(-1)
  end,
  ["mission.right"] = function()
    step(1)
  end,
  ["mission.up"] = function()
    step(-columns())
  end,
  ["mission.down"] = function()
    step(columns())
  end,
  ["mission.page_up"] = function()
    step(-tiles_per_page())
  end,
  ["mission.page_down"] = function()
    step(tiles_per_page())
  end,
  ["mission.variant"] = next_variant,
  ["mission.zoom"] = function()
    local session = cursor_session()
    zoom(session and session.id)
  end,
  ["mission.engage"] = function()
    local session = cursor_session()
    if session then
      engage(session.id)
    end
  end,
  ["mission.release"] = release,
}

local SESSION_ARG = { { name = "session", kind = "string", required = true } }

local ADDRESSED = {
  ["mission.select"] = function(id)
    release()
    state.cursor = id
  end,
  ["mission.engage_session"] = engage,
  ["mission.open"] = zoom,
}

local ALWAYS_HANDLED = { ["mission.toggle"] = true, ["mission.release"] = true }

local function scroll_tile(id, up)
  local moved =
    math.max(0, math.min(SCROLL_MAX, scroll_of(id) + (up and SCROLL_LINES or -SCROLL_LINES)))
  state["scroll:" .. id] = moved > 0 and moved or nil
end

local function click_tile(id, hit)
  if hit.clicks >= 2 then
    ADDRESSED["mission.open"](id)
  elseif hit.y >= 1 and can_type_in_place() then
    ADDRESSED["mission.engage_session"](id)
  else
    ADDRESSED["mission.select"](id)
  end
end

return {
  name = NAME,
  slot = "center",
  slot_mode = "switch",
  order = 30,
  focusable = true,
  input = "session",
  pure = true,

  actions = {
    {
      name = "mission.engage",
      scope = "mod",
      desc = "type into the selected tile's session",
      effect = "ui-write",
    },
    {
      name = "mission.release",
      scope = "mod",
      desc = "give the keys back to tile navigation",
      effect = "ui-write",
    },
    {
      name = "mission.select",
      scope = "mod",
      desc = "put the mission control cursor on a session (a click on its title)",
      effect = "ui-write",
      args = SESSION_ARG,
    },
    {
      name = "mission.engage_session",
      scope = "mod",
      desc = "type into a session's tile (a click in its terminal)",
      effect = "ui-write",
      args = SESSION_ARG,
    },
    {
      name = "mission.open",
      scope = "mod",
      desc = "open a session in the agent pane (a double click on its tile)",
      effect = "ui-write",
      args = SESSION_ARG,
    },
  },

  keys = {
    {
      key = "alt+o",
      action = "mission.toggle",
      desc = "mission control: every session live",
      scope = "global",
      group = "UI",
    },
    { key = "h", action = "mission.left", desc = "previous tile", group = "Mission control" },
    { key = "left", action = "mission.left", desc = "previous tile", group = "Mission control" },
    { key = "l", action = "mission.right", desc = "next tile", group = "Mission control" },
    { key = "right", action = "mission.right", desc = "next tile", group = "Mission control" },
    { key = "k", action = "mission.up", desc = "tile above", group = "Mission control" },
    { key = "up", action = "mission.up", desc = "tile above", group = "Mission control" },
    { key = "j", action = "mission.down", desc = "tile below", group = "Mission control" },
    { key = "down", action = "mission.down", desc = "tile below", group = "Mission control" },
    {
      key = "pageup",
      action = "mission.page_up",
      desc = "previous page",
      group = "Mission control",
    },
    {
      key = "pagedown",
      action = "mission.page_down",
      desc = "next page",
      group = "Mission control",
    },
    {
      key = "v",
      action = "mission.variant",
      desc = "next layout: grid, filmstrip, pages",
      group = "Mission control",
    },
    {
      key = "enter",
      action = "mission.zoom",
      desc = "open the session in the agent pane",
      group = "Mission control",
    },
    { key = "g", action = "mission.first", desc = "first tile", group = "Mission control" },
    { key = "G", action = "mission.last", desc = "last tile", group = "Mission control" },
    {
      key = "n",
      action = "mission.next_blocked",
      desc = "next session that needs you",
      group = "Mission control",
    },
    {
      key = "esc",
      action = "mission.leave",
      desc = "leave mission control",
      group = "Mission control",
    },
  },

  commands = {
    { action = "mission.toggle", desc = "mission control: every session live" },
    { action = "mission.leave", desc = "leave mission control" },
    { action = "mission.left", desc = "mission control: previous tile" },
    { action = "mission.right", desc = "mission control: next tile" },
    { action = "mission.up", desc = "mission control: tile above" },
    { action = "mission.down", desc = "mission control: tile below" },
    { action = "mission.first", desc = "mission control: first tile" },
    { action = "mission.last", desc = "mission control: last tile" },
    { action = "mission.page_up", desc = "mission control: previous page" },
    { action = "mission.page_down", desc = "mission control: next page" },
    { action = "mission.variant", desc = "mission control: next layout" },
    { action = "mission.zoom", desc = "mission control: open the session in the agent pane" },
    { action = "mission.next_blocked", desc = "mission control: next session that needs you" },
    { action = "mission.engage", desc = "mission control: type into the selected tile" },
    { action = "mission.release", desc = "mission control: give the keys back to the tiles" },
  },

  pills = { { action = "mission.toggle", label = "Mission", priority = 10 } },

  events = { "focus.pane" },

  render = function(ctx)
    local list = sessions()
    if #list == 0 then
      return {
        type = "box",
        frame = widgets.panel("Mission control", ctx.focused),
        children = { empty(ctx) },
      }
    end
    local index = cursor_index(list)
    return {
      type = "box",
      children = {
        summary(list, index),
        body(list, index, ctx),
        footer(list, index),
      },
    }
  end,

  on_event = function(name, payload)
    if name ~= "focus.pane" then
      return
    end
    if payload.to == NAME then
      state.open = true
      hide_session_column()
    elseif payload.from == NAME then
      state.open = nil
      release()
      restore_session_column()
    end
  end,

  on_action = function(action, args)
    local addressed = ADDRESSED[action]
    if addressed and args and args.session then
      addressed(args.session)
      return true
    end
    local handler = ACTIONS[action]
    if not handler or (state.engaged and not ALWAYS_HANDLED[action]) then
      return false
    end
    handler()
    return true
  end,

  on_key = function()
    return state.engaged == nil
  end,

  on_click = function(hit)
    local id = session_of_tile_id(hit.id)
    if not id then
      return false
    end
    click_tile(id, hit)
    return true
  end,

  on_scroll = function(wheel)
    local session = live_session_of_id(thurbox.hover and thurbox.hover.id)
    if not session then
      return false
    end
    scroll_tile(session, wheel.up)
    return true
  end,
}
