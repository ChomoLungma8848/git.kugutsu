-- Runs commands in a directory, one after another. Nothing here is specific to Git.
local M = {}

-- kugutsu.system has no working directory option, so a shell changes it. LC_ALL=C keeps
-- messages that are matched by their text in English.
local IN_DIRECTORY = 'cd -- "$1" && shift && export LC_ALL=C && exec "$@"'

--- Short reason why a command failed: the first line of stderr or the exit code.
local function failure(result)
  local line = result.stderr:match("[^\n]*%S[^\n]*")
  if line then
    return line:match("^%s*(.-)%s*$")
  elseif result.code then
    return "exit code " .. result.code
  end
  return "killed by a signal"
end

--- Run `cmd` in `dir` and return its result (see kugutsu.system), whether it failed or not.
--- Only works in the function given to `M.sequence`, which waits here without blocking.
function M.try(dir, cmd)
  local thread = coroutine.running()
  local full = { "sh", "-c", IN_DIRECTORY, "sh", dir, table.unpack(cmd) }
  kugutsu.system(full, function(result)
    local ok, err = coroutine.resume(thread, result)
    if not ok then
      error(err, 0)
    end
  end)
  return coroutine.yield()
end

--- Like `M.try`, but return the output. A failure ends the sequence.
function M.output(dir, cmd)
  local result = M.try(dir, cmd)
  if result.code ~= 0 then
    error({ result = result })
  end
  return result.stdout
end

--- Call `fn`, which can run commands, and then `done` once with one of:
---   { value = <what fn returned> }
---   { message = <string> }  a command failed and `explain(result)` returned a message
---   { error = <string> }    any other failure. An error raised by `fn` itself means that
---                           the output of `name` has an unexpected shape
function M.sequence(name, explain, fn, done)
  local thread = coroutine.create(function()
    local ok, value = pcall(fn)
    if ok then
      done({ value = value })
    elseif type(value) == "table" and value.result then
      local message = explain(value.result)
      done(message and { message = message } or { error = failure(value.result) })
    else
      done({ error = "unexpected output of " .. name })
    end
  end)
  local ok, err = coroutine.resume(thread)
  if not ok then
    error(err, 0)
  end
end

return M
