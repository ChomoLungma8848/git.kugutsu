-- A fake `kugutsu` global for tests. Nothing here is specific to this plugin.
local M = {}

-- Checks sidebar items like Kugutsu does (README "Items"), so a shape Kugutsu rejects
-- fails here too. Only the types used by the plugin are listed.
local ITEM_KEYS = {
  card = { items = "table" },
  heading = { text = "string", value = "string" },
  text = { text = "string" },
}

local OPTIONAL = { value = true }

local function check_items(items, path, in_card)
  assert(type(items) == "table", path .. " must be a list")
  for i, item in ipairs(items) do
    local p = string.format("%s[%d]", path, i)
    local keys = assert(ITEM_KEYS[item.type], p .. ".type is unknown: " .. tostring(item.type))
    for key in pairs(item) do
      assert(key == "type" or keys[key], p .. ": unknown key " .. tostring(key))
    end
    for key, expected in pairs(keys) do
      assert(
        type(item[key]) == expected or (OPTIONAL[key] and item[key] == nil),
        string.format("%s.%s must be a %s", p, key, expected)
      )
    end
    if item.type == "heading" then
      -- Kugutsu does not wrap headings: about 30 columns fit in a card, the rest is cut off.
      -- The value is larger and has a gap before it: 3 columns and 1.5 per character
      local columns = 0
      for _, code in utf8.codes(item.text) do
        columns = columns + (code >= 0x2E80 and 2 or 1)
      end
      if item.value then
        columns = columns + 3 + math.ceil(1.5 * utf8.len(item.value))
      end
      assert(columns <= 30, p .. ".text is cut off: " .. item.text)
    elseif item.type == "card" then
      assert(not in_card, p .. ": a card cannot be inside a card")
      check_items(item.items, p .. ".items", true)
    end
  end
end

--- Replace the `kugutsu` global and return the state the fake records:
--- `cwd` (set it to move the active pane), `sections`, `hidden`, `timers` and `commands`.
function M.install()
  local fake = { cwd = "/repo", sections = {}, hidden = {}, timers = {}, commands = {} }
  --- Run the callbacks of the active timers started with `ms`.
  function fake.fire(ms)
    local fired = false
    for _, timer in ipairs(fake.timers) do
      if timer.ms == ms and not timer.stopped then
        fired = true
        timer.stopped = timer.kind == "after"
        timer.fn()
      end
    end
    assert(fired, "no active timer of " .. ms .. " ms")
  end

  --- Finish the last started command.
  function fake.finish(result)
    local command = fake.commands[#fake.commands]
    command.callback({
      code = result.code,
      stdout = result.stdout or "",
      stderr = result.stderr or "",
    })
  end

  --- Finish the last started command, and those started after it, with the results of
  --- `execute(cmd)` until no new command is started.
  function fake.run(execute)
    local finished
    repeat
      finished = #fake.commands
      fake.finish(execute(fake.commands[finished].cmd))
    until #fake.commands == finished
  end

  --- The shown section as lines: cards are indented, headings start with "# " and end with
  --- " = " and their value.
  function fake.text(id)
    local lines = {}
    local function add(items, indent)
      for _, item in ipairs(items) do
        if item.type == "card" then
          lines[#lines + 1] = indent .. "-"
          add(item.items, indent .. "  ")
        else
          lines[#lines + 1] = indent
            .. (item.type == "heading" and "# " or "")
            .. item.text
            .. (item.value and " = " .. item.value or "")
        end
      end
    end
    add(fake.sections[id].items, "")
    return table.concat(lines, "\n")
  end

  local function timer(kind)
    return function(ms, fn)
      assert(math.type(ms) == "integer" and ms >= 1 and ms <= 2147483647, "ms is out of range")
      local t = { kind = kind, ms = ms, fn = fn, stopped = false }
      function t:stop()
        self.stopped = true
      end
      fake.timers[#fake.timers + 1] = t
      return t
    end
  end

  kugutsu = {
    sidebar = {
      set = function(id, section)
        assert(type(section.title) == "string", "title must be a string")
        check_items(section.items, "items", false)
        fake.sections[id] = section
      end,
      toggle = function(id)
        assert(fake.sections[id], "unknown section " .. id)
        fake.hidden[id] = not fake.hidden[id]
      end,
    },
    timer = { after = timer("after"), every = timer("every") },
    system = function(cmd, callback)
      for _, arg in ipairs(cmd) do
        assert(type(arg) == "string", "cmd must be a list of strings")
      end
      fake.commands[#fake.commands + 1] = { cmd = cmd, callback = callback }
    end,
    pane = {
      cwd = function()
        return fake.cwd
      end,
    },
  }
  return fake
end

return M
