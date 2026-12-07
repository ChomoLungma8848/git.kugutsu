-- Real git repositories in a temporary directory.
local M = {}

-- Independent of the configuration of the user, and of the time
local ENV = table.concat({
  "env",
  "-u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE",
  "GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1",
  "GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com",
  "GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com",
  "GIT_AUTHOR_DATE='2026-01-01T00:00:00Z' GIT_COMMITTER_DATE='2026-01-01T00:00:00Z'",
}, " ")

local function quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function read(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("a")
  file:close()
  return text
end

--- Call `fn(sandbox)` with a new sandbox and remove it afterwards.
function M.with(fn)
  local pipe = io.popen('cd "$(mktemp -d)" && pwd -P')
  local root = pipe:read("l")
  pipe:close()
  assert(root and root:find("^/.+"), "mktemp failed")
  local sandbox = { root = root }

  --- Run `cmd` like kugutsu.system does, and return its result.
  function sandbox.execute(cmd)
    local words = {}
    for i, word in ipairs(cmd) do
      words[i] = quote(word)
    end
    local out, err = root .. "/.stdout", root .. "/.stderr"
    local line = string.format("%s %s >%s 2>%s </dev/null", ENV, table.concat(words, " "), out, err)
    local _, how, code = os.execute(line)
    return { code = how == "exit" and code or nil, stdout = read(out), stderr = read(err) }
  end

  --- Run a shell script in the root of the sandbox. `commit <message>` makes an empty commit.
  function sandbox.sh(script)
    local result = sandbox.execute({
      "sh",
      "-ec",
      'cd "$1"\ncommit() { git commit -q --allow-empty -m "$1"; }\n' .. script,
      "sh",
      root,
    })
    assert(result.code == 0, "script failed: " .. result.stderr)
    return result.stdout
  end

  local ok, err = pcall(fn, sandbox)
  os.execute("rm -rf " .. quote(root))
  if not ok then
    error(err, 0)
  end
end

return M
