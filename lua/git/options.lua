-- Checks `opts` against a spec of integer options. Nothing here is specific to Git.
local M = {}

--- Return `opts` with the defaults filled in. `spec` maps each option to
--- `{ default = <integer>, max = <integer> }`; the minimum is 1.
--- Errors start with `name` and point to the caller of the caller (`setup`).
function M.resolve(name, spec, opts)
  local function fail(message, ...)
    error(name .. ": " .. string.format(message, ...), 4)
  end
  if opts == nil then
    opts = {}
  elseif type(opts) ~= "table" then
    fail("opts must be a table")
  end
  for key in pairs(opts) do
    if spec[key] == nil then
      fail("unknown option '%s'", tostring(key))
    end
  end
  local resolved = {}
  for key, option in pairs(spec) do
    local value = opts[key]
    if value == nil then
      value = option.default
    elseif math.type(value) ~= "integer" or value < 1 or value > option.max then
      fail("%s must be an integer between 1 and %d", key, option.max)
    end
    resolved[key] = value
  end
  return resolved
end

return M
