-- Parsers of the machine-readable output of git.
local M = {}

local function records(text)
  return text:gmatch("([^\0]*)\0")
end

-- Number of fields before the path in each kind of entry of `git status --porcelain=v2`
local FIELDS = { ["1"] = 8, ["2"] = 9, u = 10 }

--- Parse `git status --porcelain=v2 --branch -z`:
---   oid       commit of HEAD, or nil without commits
---   branch    or nil when HEAD is detached
---   upstream  or nil
---   ahead, behind  or nil when there is no upstream or it is gone
---   staged, unstaged  lists of { path, state }, conflicts first
---   count     number of changed files. A file in both lists counts once
function M.status(text)
  local status = { staged = {}, count = 0 }
  local conflicts, others = {}, {}
  local headers = {}
  local next_record = records(text)
  for record in next_record do
    local kind = record:sub(1, 1)
    if kind == "#" then
      local key, value = record:match("^# (%S+) (.*)$")
      headers[key] = value
    elseif kind == "?" then
      status.count = status.count + 1
      others[#others + 1] = { path = record:sub(3), state = "U" }
    else
      local fields = assert(FIELDS[kind], "unknown entry")
      local path = assert(record:match("^" .. ("%S+ "):rep(fields) .. "(.+)$"))
      status.count = status.count + 1
      if kind == "u" then
        conflicts[#conflicts + 1] = { path = path, state = "!" }
      else
        local staged, unstaged = record:match("^. (.)(.)")
        if staged ~= "." then
          status.staged[#status.staged + 1] = { path = path, state = staged }
        end
        if unstaged ~= "." then
          others[#others + 1] = { path = path, state = unstaged }
        end
      end
      if kind == "2" then
        next_record() -- the path before the rename
      end
    end
  end
  status.unstaged = table.move(others, 1, #others, #conflicts + 1, conflicts)

  local oid = assert(headers["branch.oid"], "no branch.oid")
  local head = assert(headers["branch.head"], "no branch.head")
  status.oid = oid ~= "(initial)" and oid or nil
  status.branch = head ~= "(detached)" and head or nil
  status.upstream = headers["branch.upstream"]
  local ahead, behind = (headers["branch.ab"] or ""):match("^%+(%d+) %-(%d+)$")
  status.ahead, status.behind = math.tointeger(ahead), math.tointeger(behind)
  return status
end

--- Parse `git worktree list --porcelain -z` into a list of tables with the attributes of each
--- worktree, e.g. { worktree = <path>, HEAD = <oid>, branch = <ref>, locked = <reason or ""> }.
function M.worktrees(text)
  local worktrees = {}
  local current
  for record in records(text) do
    if record == "" then
      current = nil
    else
      if not current then
        current = {}
        worktrees[#worktrees + 1] = current
      end
      local key, value = record:match("^(%S+) ?(.*)$")
      current[key] = value
    end
  end
  return worktrees
end

M.REF_FORMAT = "%(refname)%00%(objectname)%00%(symref)%00%(upstream:track)%00"

--- Parse `git for-each-ref` with `REF_FORMAT` into a table by the full name of the ref.
function M.refs(text)
  local refs = {}
  for name, oid, symref, track in text:gmatch("([^\0]+)\0([^\0]*)\0([^\0]*)\0([^\0]*)\0\n") do
    refs[name] = { oid = oid, symref = symref, gone = track == "[gone]" }
  end
  return refs
end

return M
