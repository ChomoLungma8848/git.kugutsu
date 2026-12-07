-- Tests for lua/git with a fake `kugutsu` global and real repositories. Run from the
-- repository root:
--   lua tests/run.lua
package.path = "./lua/?.lua;./lua/?/init.lua;./tests/?.lua;" .. package.path

local fake_kugutsu = require("fake_kugutsu")
local sandbox = require("sandbox")

-- Test runner --------------------------------------------------------------

local failures, count = 0, 0
local function test(name, fn)
  count = count + 1
  local ok, err = pcall(fn)
  if ok then
    print("ok   " .. name)
  else
    failures = failures + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

local function eq(actual, expected)
  if actual ~= expected then
    error(string.format("expected:\n%s\ngot:\n%s", tostring(expected), tostring(actual)), 2)
  end
end

local function raises(fn, pattern)
  local ok, err = pcall(fn)
  if ok then
    error("expected an error", 2)
  end
  if not tostring(err):find(pattern, 1, true) then
    error(string.format("expected error containing %q, got %q", pattern, tostring(err)), 2)
  end
end

-- Helpers ------------------------------------------------------------------

local INTERVAL = 10 * 1000
local WATCH = 2000

local fake

local function load()
  fake = fake_kugutsu.install()
  for name in pairs(package.loaded) do
    if name == "git" or name:find("^git%.") then
      package.loaded[name] = nil
    end
  end
  return require("git")
end

--- A fresh plugin on a fresh fake. `opts` is passed to setup, and the first refresh starts.
local function start(opts)
  local git = load()
  git.setup(opts)
  fake.fire(1)
  return git
end

local function shown()
  return fake.text("git")
end

--- What the plugin shows for the directory `dir` of sandbox `s`.
local function show(s, dir, opts)
  local git = load()
  fake.cwd = s.root .. "/" .. dir
  git.setup(opts)
  fake.fire(1)
  fake.run(s.execute)
  return shown()
end

--- The lines below the heading `name` up to the next heading outside a card.
local function part(text, name)
  local lines, inside = {}, false
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line:find("^# ") then
      inside = line:find("# " .. name, 1, true) == 1
    end
    if inside then
      lines[#lines + 1] = line
    end
  end
  return table.concat(lines, "\n")
end

--- A test of what is shown for real repositories.
local function repo_test(name, fn)
  test(name, function()
    sandbox.with(fn)
  end)
end

local function lines(...)
  return table.concat({ ... }, "\n")
end

-- The whole section --------------------------------------------------------

repo_test("shows the branch, changes, worktrees and commits", function(s)
  s.sh([[
    git init -q -b main repo; cd repo
    mkdir -p src; echo a >src/a.lua; echo b >b.lua; echo c >c.lua; git add .; commit First
    commit Second
    git worktree add -q -b topic ../topic
    echo x >>src/a.lua; git add src/a.lua
    echo x >>b.lua; echo n >src/new.lua
  ]])
  -- The same from a subdirectory
  for _, dir in ipairs({ "repo", "repo/src" }) do
    eq(
      show(s, dir),
      lines(
        "main",
        "# no upstream",
        "# Staged changes = 1",
        "-",
        "  # a.lua · src = M",
        "# Changes = 2",
        "-",
        "  # b.lua = M",
        "  # new.lua · src = U",
        "# Worktrees = 2",
        "-",
        "  main",
        "  # current · 3 changes",
        "  topic",
        "  # no changes",
        "# Recent commits",
        "-",
        "  Second",
        "  First"
      )
    )
    eq(fake.sections.git.title, "Git")
  end
end)

-- Branch -------------------------------------------------------------------

local function branch(text)
  return (text:gsub("\n# Staged.*", ""))
end

repo_test("shows how far the branch is ahead and behind", function(s)
  s.sh([[
    git init -q -b main up; (cd up; commit 1; commit 2)
    git clone -q up repo; cd repo
  ]])
  eq(branch(show(s, "repo")), "main\n# origin/main · up to date")
  s.sh("cd repo; git config status.aheadBehind false; commit 3")
  eq(branch(show(s, "repo")), "main\n# origin/main · 1 ahead")
  s.sh("cd repo; git reset -q --hard HEAD~2; commit 4; commit 5")
  eq(branch(show(s, "repo")), "main\n# origin/main · 2 ahead\n# 1 behind")
  s.sh("cd repo; git update-ref -d refs/remotes/origin/main")
  eq(branch(show(s, "repo")), "main\n# origin/main · upstream gone")
end)

repo_test("shows a detached HEAD", function(s)
  local id = s.sh([[
    git init -q -b main repo; cd repo; commit 1; git checkout -q --detach
    git rev-parse --short=7 HEAD
  ]])
  id = id:match("%x+")
  local text = show(s, "repo")
  eq(branch(text), "Detached HEAD\n# " .. id)
  eq(
    part(text, "Worktrees"),
    "# Worktrees = 1\n-\n  Detached HEAD\n  # repo · current · no changes"
  )
end)

repo_test("shows a repository without commits", function(s)
  s.sh("git init -q -b main repo; cd repo; echo a >a; git add a")
  eq(
    show(s, "repo"),
    lines(
      "main",
      "# no commits yet",
      "# Staged changes = 1",
      "-",
      "  # a = A",
      "# Changes = 0",
      "# Worktrees = 1",
      "-",
      "  main",
      "  # current · 1 change"
    )
  )
end)

-- Changes ------------------------------------------------------------------

repo_test("shows the state of each file", function(s)
  s.sh([[
    git init -q -b main repo; cd repo
    for f in both deleted gone old typed; do echo "$f content long enough" >$f; done
    git add .; commit 1
    echo x >>both; git add both; echo x >>both
    git rm -q deleted; rm gone; mkdir dir; git mv old dir/renamed
    rm typed; ln -s x typed
    echo n >added; git add added
    mkdir untracked; echo 1 >untracked/1; echo 2 >untracked/2
    git config status.showUntrackedFiles no
  ]])
  local text = show(s, "repo")
  eq(
    part(text, "Staged changes"),
    lines(
      "# Staged changes = 4",
      "-",
      "  # added = A",
      "  # both = M",
      "  # deleted = D",
      "  # renamed · dir = R"
    )
  )
  eq(
    part(text, "Changes"),
    lines(
      "# Changes = 5",
      "-",
      "  # both = M",
      "  # gone = D",
      "  # typed = T",
      "  # 1 · untracked = U",
      "  # 2 · untracked = U"
    )
  )
  -- `both` is one file
  assert(text:find("current · 8 changes", 1, true), text)
end)

repo_test("shows conflicts first", function(s)
  s.sh([[
    git init -q -b main repo; cd repo; echo 0 >z; echo 0 >a; git add .; commit 1
    git switch -qc other; echo 1 >z; git commit -qam 2
    git switch -q main; echo 2 >z; git commit -qam 3
    git merge -q other >/dev/null || true
    echo 1 >>a
  ]])
  local text = show(s, "repo")
  eq(part(text, "Staged"), "# Staged changes = 0")
  eq(part(text, "Changes"), "# Changes = 2\n-\n  # z = !\n  # a = M")
end)

repo_test("handles spaces, Japanese, newlines and invalid UTF-8 in names", function(s)
  s.sh([[
    git init -q -b main repo; cd repo; echo 0 >'old -> name'; git add .; commit 1
    mkdir '設計 書'; git mv 'old -> name' '設計 書/日本 語.md'
    printf 1 >"$(printf 'new\nline')"; printf 1 >"$(printf 'raw\377')"
    printf 1 >' lead'
  ]])
  local text = show(s, "repo")
  eq(part(text, "Staged"), "# Staged changes = 1\n-\n  # 日本 語.md · 設計 書 = R")
  eq(
    part(text, "Changes"),
    "# Changes = 3\n-\n  #  lead = U\n  # new\\nline = U\n  # raw\u{FFFD} = U"
  )
end)

repo_test("keeps long names within the width of the sidebar", function(s)
  s.sh([[
    git init -q -b main repo; cd repo
    mkdir -p some/quite/deep/directory/of/tree
    echo 1 >some/quite/deep/directory/of/tree/component.lua
    echo 1 >a_really_long_file_name_that_does_not_fit.test.lua
    echo 1 >とても長い日本語のファイル名です.md
  ]])
  eq(
    part(show(s, "repo"), "Changes"),
    lines(
      "# Changes = 3",
      "-",
      "  # a_really_lon…fit.test.lua = U",
      "  # component.lua = U",
      "  # …/quite/deep/directory/of/tree",
      "  # とても長い日…ル名です.md = U"
    )
  )
end)

repo_test("leaves more room for wide letters", function(s)
  s.sh("git init -q -b main repo; cd repo; echo 1 >WWWWWWWWWWWWWWWWWWWWWWWWW")
  eq(part(show(s, "repo"), "Changes"), "# Changes = 1\n-\n  # WWWWWWWW…WWWWWWWW = U")
end)

repo_test("shows 5 files of each list by default", function(s)
  s.sh("git init -q -b main repo; cd repo; for i in 1 2 3 4 5 6; do echo $i >$i; done")
  assert(show(s, "repo"):find("  # 5 = U\n  # and 1 more\n", 1, true), shown())
end)

repo_test("max_files limits each list and tells how many are left", function(s)
  s.sh([[
    git init -q -b main repo; cd repo
    for i in 1 2 3; do echo $i >s$i; done; git add .
    for i in 1 2; do echo $i >u$i; done
  ]])
  local text = show(s, "repo", { max_files = 2 })
  eq(part(text, "Staged"), "# Staged changes = 3\n-\n  # s1 = A\n  # s2 = A\n  # and 1 more")
  eq(part(text, "Changes"), "# Changes = 2\n-\n  # u1 = U\n  # u2 = U")
end)

repo_test("does not take the lock of the index or write to it", function(s)
  local index = "cksum repo/.git/index; stat -c %i repo/.git/index 2>/dev/null || true"
  s.sh("git init -q -b main repo; cd repo; echo 1 >a; git add a; commit 1; touch -d 2020-01-01 a")
  local before = s.sh(index)
  show(s, "repo")
  eq(s.sh(index), before)
  for _, command in ipairs(fake.commands) do
    local line = table.concat(command.cmd, " ")
    assert(line:find(" git --no-optional-locks ", 1, true), line)
  end
end)

-- Worktrees ----------------------------------------------------------------

--- Details of the worktree of each branch.
local function worktrees(text)
  local details = {}
  local name
  for line in part(text, "Worktrees"):gmatch("[^\n]+") do
    if line:find("^  # ") then
      details[name] = (details[name] and details[name] .. " · " or "") .. line:sub(5)
    elseif line:find("^  ") then
      name = line:sub(3)
    end
  end
  return details
end

-- A repository with a remote and worktrees in different states of their life
local LIFE = [[
  git init -q -b trunk --bare up.git
  git clone -q up.git repo 2>/dev/null; cd repo; git symbolic-ref HEAD refs/heads/trunk
  commit 1; git push -q -u origin trunk; git remote set-head origin trunk >/dev/null

  # Created before other branches were merged, without commits of its own
  git worktree add -q --no-track -b behind ../behind
  for b in merged ff squashed working; do
    git worktree add -q --no-track -b $b ../$b
    (cd ../$b; echo $b >$b; git add .; commit "$b 1"; git push -q -u origin $b)
  done
  git merge -q --ff-only ff
  git merge -q --no-ff -m 'Merge merged' merged
  git merge -q --squash squashed >/dev/null; commit 'Squash'
  git push -q origin trunk; git push -q origin --delete squashed
  # Created just now
  git worktree add -q --no-track -b fresh ../fresh
]]

repo_test("tells merged branches and gone upstreams from work in progress", function(s)
  s.sh(LIFE)
  local details = worktrees(show(s, "working"))
  eq(details.trunk, "no changes")
  eq(details.fresh, "no changes")
  eq(details.behind, "no changes")
  eq(details.working, "current · no changes")
  eq(details.merged, "no changes · merged")
  eq(details.squashed, "no changes · upstream gone")
  -- On the first-parent history, like a branch without commits of its own
  eq(details.ff, "no changes")
end)

repo_test("a merged branch can have changes and a gone upstream", function(s)
  s.sh(LIFE .. "git push -q origin --delete merged; echo 1 >../merged/new")
  eq(worktrees(show(s, "repo")).merged, "1 change · merged · upstream gone")
end)

repo_test("a merge that is not in origin/HEAD yet does not count", function(s)
  s.sh(LIFE .. "git merge -q --no-ff -m 'Merge working' working")
  eq(worktrees(show(s, "repo")).working, "no changes")
end)

repo_test("the default branch is never marked", function(s)
  s.sh(LIFE .. [[
    git update-ref -d refs/remotes/origin/trunk
    git update-ref refs/remotes/origin/next trunk
    git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/next
    git switch -q -c next; git branch -q --set-upstream-to=origin/next
    git config branch.next.merge refs/heads/none
  ]])
  eq(worktrees(show(s, "repo")).next, "current · no changes")
end)

for _, name in ipairs({ "main", "master" }) do
  repo_test("without origin/HEAD the default branch is " .. name, function(s)
    s.sh("name=" .. name .. [[

      git init -q -b $name repo; cd repo; commit 1
      # A dangling origin/HEAD is the same as none
      git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/none
      git worktree add -q -b topic ../topic; (cd ../topic; commit 2)
      git merge -q --no-ff -m Merge topic
    ]])
    local details = worktrees(show(s, "repo"))
    eq(details.topic, "no changes · merged")
    eq(details[name], "current · no changes")
  end)
end

repo_test("main is preferred to master, and no default branch marks nothing", function(s)
  s.sh([[
    git init -q -b master repo; cd repo; commit 1; git branch main
    git worktree add -q -b topic ../topic; (cd ../topic; commit 2)
    git merge -q --no-ff -m Merge topic
  ]])
  eq(worktrees(show(s, "repo")).topic, "no changes")
  s.sh("cd repo; git branch -q -D main; git branch -q -m master other")
  eq(worktrees(show(s, "repo")).topic, "no changes")
end)

repo_test("shows locked worktrees and those without a directory", function(s)
  s.sh([[
    git init -q -b main repo; cd repo; commit 1
    git worktree add -q -b locked ../locked; git worktree lock --reason 'in use' ../locked
    git worktree add -q -b removed ../removed; rm -r ../removed
    git worktree add -q -b away ../away; git worktree lock ../away; rm -r ../away
  ]])
  local details = worktrees(show(s, "repo"))
  eq(details.locked, "no changes · locked")
  eq(details.removed, "directory missing")
  eq(details.away, "changes unknown · locked")
end)

repo_test("leaves out a bare repository, and works in its worktrees", function(s)
  s.sh([[
    git init -q -b main tmp; (cd tmp; commit 1)
    git clone -q --bare tmp bare.git; git -C bare.git worktree add -q ../main main
  ]])
  eq(part(show(s, "main"), "Worktrees"), "# Worktrees = 1\n-\n  main\n  # current · no changes")
  eq(show(s, "bare.git"), "Not in a working tree")
end)

repo_test("knows the current worktree in a submodule", function(s)
  s.sh([[
    git init -q -b main lib; (cd lib; commit 1)
    git init -q -b main repo; cd repo
    git -c protocol.file.allow=always submodule --quiet add ../lib sub 2>/dev/null ||
      git -c protocol.file.allow=always submodule --quiet add "$PWD/../lib" sub
    echo 1 >sub/new
  ]])
  eq(part(show(s, "repo/sub"), "Worktrees"), "# Worktrees = 1\n-\n  main\n  # current · 1 change")
end)

-- Commits ------------------------------------------------------------------

repo_test("shows the subjects of the last 5 commits", function(s)
  s.sh([[
    git init -q -b main repo; cd repo; git config log.showSignature true
    for i in 1 2 3 4; do commit "Commit $i"; done
    commit '日本語の件名

body'
    git commit -q --allow-empty --allow-empty-message -m ''
  ]])
  eq(
    part(show(s, "repo"), "Recent"),
    "# Recent commits\n-\n  (no subject)\n  日本語の件名\n  Commit 4\n  Commit 3\n  Commit 2"
  )
end)

-- Failures -----------------------------------------------------------------

repo_test("says when the directory is not in a repository", function(s)
  s.sh("mkdir plain")
  eq(show(s, "plain"), "Not a Git repository")
end)

repo_test("says when git is not installed", function(s)
  load().setup()
  fake.cwd = s.root
  fake.fire(1)
  local cmd = { table.unpack(fake.commands[1].cmd) }
  -- The same command with a PATH without git, found through an absolute sh
  local sh = s.sh("command -v sh"):match("[^\n]+")
  cmd[1] = sh
  fake.finish(s.execute({ "env", "PATH=/nonexistent", table.unpack(cmd) }))
  eq(shown(), "git is not installed")
end)

test("other errors are shown above the last content of the same directory", function()
  sandbox.with(function(s)
    s.sh("git init -q -b main repo")
    local before = show(s, "repo")
    for _ = 1, 2 do
      fake.fire(INTERVAL)
      fake.finish({ code = 128, stderr = "\n  fatal: bad index file  \nmore\n" })
      eq(shown(), "Error: fatal: bad index file\n" .. before)
    end
    fake.cwd = "/other"
    fake.fire(WATCH)
    fake.finish({ code = 2 })
    eq(shown(), "Error: exit code 2")
  end)
end)

test("a failure of a later command is shown and does not block refreshing", function()
  start()
  fake.finish({ code = 0, stdout = "# branch.oid (initial)\0# branch.head main\0" })
  eq(#fake.commands, 2)
  fake.finish({ code = 1, stderr = "fatal: later" })
  eq(shown(), "Error: fatal: later")
  fake.fire(INTERVAL)
  eq(#fake.commands, 3)
end)

test("unexpected output is an error and does not block refreshing", function()
  start()
  fake.finish({ code = 0, stdout = "garbage" })
  eq(shown(), "Error: unexpected output of git")
  fake.fire(INTERVAL)
  eq(#fake.commands, 2)
end)

test("a command killed by a signal is an error", function()
  start()
  fake.finish({})
  eq(shown(), "Error: killed by a signal")
end)

-- Refreshing ---------------------------------------------------------------

local NO_REPOSITORY = { code = 128, stderr = "fatal: not a git repository" }

test("setup shows a placeholder and runs nothing until the options are final", function()
  load().setup()
  eq(shown(), "…")
  eq(#fake.commands, 0)
end)

test("refreshes every interval, 10 seconds by default", function()
  start()
  fake.finish(NO_REPOSITORY)
  fake.fire(INTERVAL)
  eq(#fake.commands, 2)

  start({ interval = 5000 })
  fake.finish(NO_REPOSITORY)
  fake.fire(5000)
  eq(#fake.commands, 2)
end)

test("refresh() refreshes now, unless a refresh is running", function()
  local git = start()
  git.refresh()
  eq(#fake.commands, 1)
  fake.finish(NO_REPOSITORY)
  git.refresh()
  eq(#fake.commands, 2)
end)

test("follows the active pane, also when it moves during a refresh", function()
  start()
  eq(fake.commands[1].cmd[5], "/repo")
  fake.cwd = "/other"
  fake.fire(WATCH)
  eq(#fake.commands, 1)
  fake.finish(NO_REPOSITORY)
  fake.fire(WATCH)
  eq(fake.commands[2].cmd[5], "/other")
  fake.finish(NO_REPOSITORY)
  fake.fire(WATCH)
  eq(#fake.commands, 2)
end)

test("a pane without a directory keeps the last one", function()
  start()
  fake.finish(NO_REPOSITORY)
  fake.cwd = nil
  fake.fire(WATCH)
  eq(#fake.commands, 1)
  fake.fire(INTERVAL)
  eq(fake.commands[2].cmd[5], "/repo")
end)

test("says when no directory is known yet", function()
  load().setup()
  fake.cwd = nil
  fake.fire(1)
  eq(#fake.commands, 0)
  eq(shown(), "The active pane has no directory")
end)

test("setup again stops the timers and ignores the running command", function()
  local git = start()
  local old = fake.commands[1]
  local timers = { table.unpack(fake.timers) }
  git.setup({ interval = 1000 })
  for _, timer in ipairs(timers) do
    eq(timer.stopped, true)
  end
  fake.fire(1)
  eq(#fake.commands, 2)
  old.callback({ code = 1, stdout = "", stderr = "old" })
  eq(shown(), "…")
  fake.finish(NO_REPOSITORY)
  eq(shown(), "Not a Git repository")
end)

test("toggle hides and shows the section", function()
  local git = start()
  git.toggle()
  eq(fake.hidden.git, true)
  git.toggle()
  eq(fake.hidden.git, false)
end)

-- Setup errors -------------------------------------------------------------

test("invalid options are errors", function()
  local git = start()
  for _, case in ipairs({
    { "x", "git: opts must be a table" },
    { { keymap = "<prefix>g" }, "git: unknown option 'keymap'" },
    { { interval = 0 }, "git: interval must be an integer between 1 and 2147483647" },
    { { interval = 1.5 }, "git: interval must be an integer" },
    { { max_files = "10" }, "git: max_files must be an integer between 1 and 1000" },
    { { max_files = 1001 }, "git: max_files must be an integer" },
  }) do
    raises(function()
      git.setup(case[1])
    end, case[2])
  end
end)

test("an old Kugutsu without the required API is reported", function()
  local git = start()
  kugutsu.pane = nil
  raises(function()
    git.setup()
  end, "git: kugutsu.pane is missing; update Kugutsu")
end)

test("plugin/git.lua starts with the default options", function()
  load()
  dofile("plugin/git.lua")
  eq(shown(), "…")
end)

print(string.format("\n%d tests, %d failures", count, failures))
os.exit(failures == 0 and 0 or 1)
