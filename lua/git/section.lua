-- A sidebar section about the directory of the active pane: refreshing, errors and
-- toggling. Nothing here is specific to Git.
local M = {}

-- Kugutsu does not tell when the active pane or its directory changes, so it is checked
-- this often (milliseconds). Reading the directory is cheap; `fetch` only runs on a change.
local WATCH_INTERVAL = 2000

local Section = {}
Section.__index = Section

--- `spec` has the `id` and `title` of the section, and `fetch(dir, opts, done)`, which
--- calls `done` once with one of:
---   { items = <sidebar items> }
---   { message = <string> }  a state that replaces the items, e.g. "Not a Git repository"
---   { error = <string> }    a failure shown above the last items of the same directory
function M.new(spec)
  return setmetatable({
    spec = spec,
    -- Changes on every start, so results of commands of an earlier start are ignored
    generation = 0,
    timers = {},
  }, Section)
end

function Section:show(items)
  kugutsu.sidebar.set(self.spec.id, { title = self.spec.title, items = items })
end

function Section:show_result(result)
  if result.items then
    self.items = result.items
    self:show(result.items)
  elseif result.message then
    self.items = nil
    self:show({ { type = "text", text = result.message } })
  else
    local items = { { type = "text", text = "Error: " .. result.error } }
    table.move(self.items or {}, 1, #(self.items or {}), 2, items)
    self:show(items)
  end
end

--- Fetch and show the section once. Skipped while the previous fetch is in progress.
function Section:refresh()
  if self.running then
    return
  end
  -- A pane without a directory (e.g. a chat view) keeps the last one
  local dir = kugutsu.pane.cwd() or self.dir
  if not dir then
    self:show_result({ message = "The active pane has no directory" })
    return
  end
  if dir ~= self.dir then
    self.dir = dir
    -- Still shown until the result arrives, but not below an error of the new directory
    self.items = nil
  end
  local generation = self.generation
  self.running = true
  self.spec.fetch(dir, self.opts, function(result)
    if generation == self.generation then
      self.running = false
      self:show_result(result)
    end
  end)
end

function Section:toggle()
  kugutsu.sidebar.toggle(self.spec.id)
end

--- Start refreshing every `opts.interval` milliseconds. `opts` is passed to `fetch`.
--- Calling it again replaces the previous options.
function Section:start(opts)
  for _, timer in ipairs(self.timers) do
    timer:stop()
  end
  self.generation = self.generation + 1
  self.running = false
  self.opts = opts
  self.dir = nil
  self.items = nil
  self:show({ { type = "text", text = "…" } })

  local function refresh()
    self:refresh()
  end
  self.timers = {
    -- `plugin/*.lua` calls setup() and the plugin spec may call setup(opts) right after, so
    -- the first run waits for the final options. kugutsu.pane.cwd() is nil until then, too.
    kugutsu.timer.after(1, refresh),
    kugutsu.timer.every(opts.interval, refresh),
    kugutsu.timer.every(WATCH_INTERVAL, function()
      local dir = kugutsu.pane.cwd()
      if dir and dir ~= self.dir then
        self:refresh()
      end
    end),
  }
end

--- Raise an error that asks to update Kugutsu if it lacks an API used by these modules.
function M.check_api(name)
  for _, api in ipairs({ "sidebar", "timer", "system", "pane" }) do
    if kugutsu[api] == nil then
      error(
        string.format("%s: kugutsu.%s is missing; update Kugutsu to a newer version", name, api),
        3
      )
    end
  end
end

return M
