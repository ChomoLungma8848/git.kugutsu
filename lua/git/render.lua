-- Turns the state of a repository into sidebar items.
local headings = require("git.headings")

local M = {}

local function append(items, more)
  table.move(more, 1, #more, #items + 1, items)
end

local function text(value)
  return { type = "text", text = headings.clean(value) }
end

local function branch(status)
  local details = {}
  if not status.branch then
    details[1] = status.oid:sub(1, 7)
  elseif not status.oid then
    details[1] = "no commits yet"
  elseif not status.upstream then
    details[1] = "no upstream"
  else
    details[1] = status.upstream
    if not status.ahead then
      details[2] = "upstream gone"
    elseif status.ahead == 0 and status.behind == 0 then
      details[2] = "up to date"
    end
    if (status.ahead or 0) > 0 then
      details[#details + 1] = status.ahead .. " ahead"
    end
    if (status.behind or 0) > 0 then
      details[#details + 1] = status.behind .. " behind"
    end
  end
  local items = { text(status.branch or "Detached HEAD") }
  append(items, headings.wrap(details))
  return items
end

--- A heading with the number of files, and a card with at most `max` of them.
local function changes(title, files, max)
  local items = { { type = "heading", text = title, value = tostring(#files) } }
  if #files > 0 then
    local rows = {}
    for i = 1, math.min(#files, max) do
      local directory, name = files[i].path:match("^(.*)/([^/]+)$")
      append(rows, headings.row(name or files[i].path, directory, files[i].state))
    end
    if #files > max then
      rows[#rows + 1] = { type = "heading", text = string.format("and %d more", #files - max) }
    end
    items[2] = { type = "card", items = rows }
  end
  return items
end

local function worktree_details(worktree)
  local details = {}
  local function add(condition, detail)
    if condition then
      details[#details + 1] = detail
    end
  end
  add(not worktree.branch, worktree.path:match("[^/]+$"))
  add(worktree.current, "current")
  if worktree.missing then
    add(true, "directory missing")
  elseif not worktree.count then
    add(true, "changes unknown")
  elseif worktree.count == 0 then
    add(true, "no changes")
  else
    add(true, worktree.count .. (worktree.count == 1 and " change" or " changes"))
  end
  add(worktree.locked, "locked")
  add(worktree.merged, "merged")
  add(worktree.gone, "upstream gone")
  return details
end

local function worktrees(list)
  local rows = {}
  for _, worktree in ipairs(list) do
    rows[#rows + 1] = text(worktree.branch or "Detached HEAD")
    append(rows, headings.wrap(worktree_details(worktree)))
  end
  return {
    { type = "heading", text = "Worktrees", value = tostring(#list) },
    { type = "card", items = rows },
  }
end

local function commits(subjects)
  if #subjects == 0 then
    return {}
  end
  local rows = {}
  for i, subject in ipairs(subjects) do
    rows[i] = text(subject ~= "" and subject or "(no subject)")
  end
  return { { type = "heading", text = "Recent commits" }, { type = "card", items = rows } }
end

--- Sidebar items for `repository` (see repository.lua), with at most `max_files` files in each
--- list of changes.
function M.items(repository, max_files)
  local status = repository.status
  local items = branch(status)
  append(items, changes("Staged changes", status.staged, max_files))
  append(items, changes("Changes", status.unstaged, max_files))
  append(items, worktrees(repository.worktrees))
  append(items, commits(repository.commits))
  return items
end

return M
