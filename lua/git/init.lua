-- Show the state of the Git repository of the active pane in Kugutsu's right sidebar.
local options = require("git.options")
local render = require("git.render")
local repository = require("git.repository")
local section = require("git.section")

local M = {}

local NAME = "git"

local OPTIONS = {
  -- Refresh interval in milliseconds, up to the maximum of kugutsu.timer
  interval = { default = 10 * 1000, max = 2147483647 },
  -- Number of files shown in each of the two lists of changes
  max_files = { default = 5, max = 1000 },
}

local sidebar = section.new({
  id = NAME,
  title = "Git",
  fetch = function(dir, opts, done)
    repository.read(dir, function(result)
      if result.value then
        result = { items = render.items(result.value, opts.max_files) }
      end
      done(result)
    end)
  end,
})

--- Refresh now. Map it to a key in your init.lua.
function M.refresh()
  sidebar:refresh()
end

--- Hide or show the section. Map it to a key in your init.lua.
function M.toggle()
  sidebar:toggle()
end

--- Start refreshing. Calling it again replaces the previous options.
function M.setup(opts)
  section.check_api(NAME)
  sidebar:start(options.resolve(NAME, OPTIONS, opts))
end

return M
