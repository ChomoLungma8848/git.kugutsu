-- Reads the state of a repository with git. Nothing here changes the repository or uses the
-- network.
local command = require("git.command")
local parse = require("git.parse")

local M = {}

local COMMITS = 5
local HEADS = "refs/heads/"
local ORIGIN = "refs/remotes/origin/"

--- Message for the failures of git that are not errors, or nil.
local function explain(result)
  local function says(text)
    return result.stderr:find(text, 1, true) ~= nil
  end
  if result.code == 127 then
    return "git is not installed"
  elseif says("not a git repository") then
    return "Not a Git repository"
  elseif says("must be run in a work tree") then
    return "Not in a working tree"
  end
end

--- Git commands never take locks that they can do without: `git status` would otherwise lock
--- the index to refresh it, and a git command of an agent could fail at that moment.
local function git(...)
  return { "git", "--no-optional-locks", ... }
end

-- The options override the configuration of the user where it changes the content
local STATUS =
  git("status", "--porcelain=v2", "--branch", "--ahead-behind", "--untracked-files=all", "-z")

--- The default branch as { name, oid }, or nil. `refs` is the result of `parse.refs`.
local function default_branch(refs)
  local head = refs[ORIGIN .. "HEAD"]
  if head and head.symref:sub(1, #ORIGIN) == ORIGIN then
    return { name = head.symref:sub(#ORIGIN + 1), oid = head.oid }
  end
  for _, name in ipairs({ "main", "master" }) do
    local ref = refs[HEADS .. name]
    if ref then
      return { name = name, oid = ref.oid }
    end
  end
end

--- Whether `tip`, an ancestor of `default`, is on the first-parent history of `default`.
local function on_first_parents(dir, tip, default)
  local range = tip .. ".." .. default
  local output = command.output(dir, git("rev-list", "--first-parent", "--parents", range))
  -- The walk from `default` stops at the first commit that is reachable from `tip`, which is
  -- `tip` itself if it is on the way. Without output `tip` is `default`.
  local last
  for line in output:gmatch("[^\n]+") do
    last = line
  end
  return last == nil or last:match("^%x+ (%x+)") == tip
end

--- Set `merged` and `gone` of the worktrees that have a branch other than the default one.
local function mark(dir, worktrees)
  local patterns = { ORIGIN .. "HEAD", HEADS .. "main", HEADS .. "master" }
  for _, worktree in ipairs(worktrees) do
    if worktree.branch then
      patterns[#patterns + 1] = HEADS .. worktree.branch
    end
  end
  local format = "--format=" .. parse.REF_FORMAT
  local refs = parse.refs(command.output(dir, git("for-each-ref", format, table.unpack(patterns))))
  local default = default_branch(refs)

  local merged = {}
  if default then
    local args = { "--merged=" .. default.oid, format, table.unpack(patterns) }
    merged = parse.refs(command.output(dir, git("for-each-ref", table.unpack(args))))
  end
  for _, worktree in ipairs(worktrees) do
    local name = worktree.branch and HEADS .. worktree.branch
    -- A branch without commits has no ref
    if refs[name] and not (default and worktree.branch == default.name) then
      worktree.gone = refs[name].gone
      worktree.merged = merged[name] ~= nil
        and not on_first_parents(dir, merged[name].oid, default.oid)
    end
  end
end

--- All worktrees, in the order of git: the main one first.
---   path, branch (nil if detached), current, locked, missing (no directory), merged, gone
---   count  number of changed files, or nil if unknown
local function read_worktrees(dir, status)
  -- Only the newline that git adds is removed: the path can end with one, too
  local top = command.output(dir, git("rev-parse", "--show-toplevel")):gsub("\n$", "")
  local list = parse.worktrees(command.output(dir, git("worktree", "list", "--porcelain", "-z")))
  local current = list[1]
  for _, entry in ipairs(list) do
    if entry.worktree == top then
      current = entry
    end
  end
  -- In a submodule, git lists its git directory instead of the main worktree
  current.worktree = top

  local worktrees = {}
  for _, entry in ipairs(list) do
    if not entry.bare then
      worktrees[#worktrees + 1] = {
        path = entry.worktree,
        branch = entry.branch and entry.branch:sub(#HEADS + 1),
        current = entry == current,
        locked = entry.locked ~= nil,
        missing = entry.prunable ~= nil,
      }
    end
  end
  mark(dir, worktrees)
  for _, worktree in ipairs(worktrees) do
    if worktree.current then
      worktree.count = status.count
    elseif not worktree.missing then
      -- One broken worktree does not hide the others
      local result = command.try(worktree.path, STATUS)
      worktree.count = result.code == 0 and parse.status(result.stdout).count or nil
    end
  end
  return worktrees
end

local function read_commits(dir)
  local log = git(
    "log",
    "--max-count=" .. COMMITS,
    "--no-show-signature",
    "--encoding=UTF-8",
    "--format=%s",
    "-z"
  )
  local subjects = {}
  for subject in command.output(dir, log):gmatch("([^\0]*)\0") do
    subjects[#subjects + 1] = subject
  end
  return subjects
end

--- Read the repository of `dir` and call `done` (see `command.sequence`) with
--- { status = <see parse.status>, worktrees = <see read_worktrees>, commits = <subjects> }.
function M.read(dir, done)
  command.sequence("git", explain, function()
    local status = parse.status(command.output(dir, STATUS))
    return {
      status = status,
      worktrees = read_worktrees(dir, status),
      commits = status.oid and read_commits(dir) or {},
    }
  end, done)
end

return M
