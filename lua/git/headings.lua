-- Sidebar headings that fit the width of the sidebar. Nothing here is specific to Git.
local M = {}

-- Kugutsu wraps `text` items but cuts off a `heading` that is too long. The sidebar has a
-- fixed width, and about this many columns of small text fit in a card.
local COLUMNS = 30
-- Columns left for the text of a heading with a value of one character
local ROW_COLUMNS = 25
local SEPARATOR = " · "
local ELLIPSIS = "…"

--- `text` on one line and in valid UTF-8, which the functions below need: control characters
--- are written as escapes, e.g. "\\n", and invalid bytes as U+FFFD.
function M.clean(text)
  local parts = {}
  local start = 1
  while true do
    local length, invalid = utf8.len(text, start)
    parts[#parts + 1] = text:sub(start, length and #text or invalid - 1)
    if length then
      break
    end
    parts[#parts + 1] = "\u{FFFD}"
    start = invalid + 1
  end
  return (
    table.concat(parts):gsub("%c", function(char)
      return ({ ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" })[char]
        or string.format("\\x%02x", char:byte())
    end)
  )
end

--- Columns of `text`, counting CJK characters and emoji as 2. The font is proportional, so
--- capitals and other wide letters count as 1.5.
local function width(text)
  local columns = 0
  for _, code in utf8.codes(text) do
    if code >= 0x2E80 then
      columns = columns + 2
    elseif code < 0x80 and string.char(code):find("[A-Zmw@%%]") then
      columns = columns + 1.5
    else
      columns = columns + 1
    end
  end
  return columns
end

--- Split `text` into its longest start that fits in `max` columns and the rest.
local function split(text, max)
  local columns = 0
  for position, code in utf8.codes(text) do
    columns = columns + width(utf8.char(code))
    if columns > max then
      return text:sub(1, position - 1), text:sub(position)
    end
  end
  return text, ""
end

--- The longest end of `text` that fits in `max` columns.
local function tail(text, max)
  local start = #text + 1
  while start > 1 do
    local previous = utf8.offset(text, -1, start)
    if width(text:sub(previous)) > max then
      break
    end
    start = previous
  end
  return text:sub(start)
end

--- `text` in `max` columns, with "…" for what is left out after the first `head` columns.
local function shorten(text, max, head)
  if width(text) <= max then
    return text
  end
  local start = split(text, head)
  return start .. ELLIPSIS .. tail(text, max - head - width(ELLIPSIS))
end

--- Headings for a file: its name and directory (optional) on the left and `value`, one
--- character, on the right. A directory that does not fit goes on a second line.
function M.row(name, directory, value)
  name = M.clean(name)
  directory = directory and M.clean(directory)
  local line = directory and name .. SEPARATOR .. directory or name
  if width(line) <= ROW_COLUMNS then
    return { { type = "heading", text = line, value = value } }
  end
  -- The end of a name has its extension, and the end of a directory is the most specific
  local items = {
    { type = "heading", text = shorten(name, ROW_COLUMNS, ROW_COLUMNS // 2), value = value },
  }
  if directory then
    items[2] = { type = "heading", text = shorten(directory, COLUMNS, 0) }
  end
  return items
end

--- Headings with `parts` joined by " · ", on as few lines as fit.
function M.wrap(parts)
  local items = {}
  local line
  local function flush()
    if line then
      items[#items + 1] = { type = "heading", text = line }
      line = nil
    end
  end
  for _, part in ipairs(parts) do
    part = M.clean(part)
    if line and width(line .. SEPARATOR .. part) <= COLUMNS then
      line = line .. SEPARATOR .. part
    else
      flush()
      local start, rest = split(part, COLUMNS)
      while rest ~= "" do
        items[#items + 1] = { type = "heading", text = start }
        start, rest = split(rest, COLUMNS)
      end
      line = start
    end
  end
  flush()
  return items
end

return M
