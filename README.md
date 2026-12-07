# git.kugutsu

Show the state of the Git repository you are working in, in the right sidebar of [Kugutsu](https://github.com/myuron/kugutsu): what is changed where, and which worktrees may be cleaned up.

```
Git
feat/search
origin/feat/search · 1 ahead
Staged changes                 2
╭──────────────────────────────╮
│ manual.md · docs           R │
│ main.lua · src             M │
╰──────────────────────────────╯
Changes                        7
╭──────────────────────────────╮
│ README.md                  M │
│ button.lua                 M │
│ src/components/controls      │
│ notes.md                   U │
│ n1.lua · src               U │
│ n2.lua · src               U │
│ and 2 more                   │
╰──────────────────────────────╯
Worktrees                      4
╭──────────────────────────────╮
│ main                         │
│ no changes                   │
│ fix/crash                    │
│ no changes · upstream gone   │
│ feat/login                   │
│ no changes · merged          │
│ feat/search                  │
│ current · 9 changes          │
╰──────────────────────────────╯
Recent commits
╭──────────────────────────────╮
│ Add the search box           │
│ Initial commit               │
╰──────────────────────────────╯
```

- The repository is the one of the directory of the active pane. The section follows within a few seconds when you move to another pane or directory. A pane without a directory, such as a chat view, keeps the last repository.
- Files are shown with their name, directory and state: `M` modified, `A` added, `D` deleted, `R` renamed, `C` copied, `T` type changed, `U` untracked, `!` conflict.
- The last 5 commits are listed, newest first.
- The plugin only reads. It runs `git` with `--no-optional-locks`, so it does not lock the index while you or an agent use Git.

## Requirements

- Kugutsu with `kugutsu.sidebar` items, `kugutsu.timer`, `kugutsu.system` and `kugutsu.pane`
- `git` 2.36 or newer (tested with 2.56.1) on `PATH`

## Installation

Add the plugin to `~/.config/kugutsu/init.lua`:

```lua
kugutsu.plugins.setup({ "ChomoLungma8848/git.kugutsu" })
```

Then resolve and clone it:

```sh
kugutsu lock
kugutsu install
```

Reload the configuration with `Ctrl-b` `r` (or restart Kugutsu).

## Options

```lua
kugutsu.plugins.setup({
  { "ChomoLungma8848/git.kugutsu", opts = { interval = 30 * 1000, max_files = 10 } },
})
```

| Option | Default | Description |
| --- | --- | --- |
| `interval` | `10000` | Refresh interval in milliseconds. A refresh is skipped while the previous one is still in progress |
| `max_files` | `5` | Number of files shown in each of "Staged changes" and "Changes", up to 1000. The number of the remaining files is shown below them |

Unknown options and invalid values are errors.

## Key mappings

The plugin does not map any key. Map the functions yourself:

```lua
kugutsu.keymap.set("<prefix>g", function()
  require("git").toggle()
end, { desc = "Toggle Git" })

kugutsu.keymap.set("<prefix>shift-g", function()
  require("git").refresh()
end, { desc = "Refresh Git" })
```

A hidden section keeps being refreshed.

## Worktrees

| Note | Meaning |
| --- | --- |
| `current` | The worktree of the active pane |
| `3 changes` | Number of changed files, including untracked ones |
| `merged` | The branch was merged into the default branch with a merge commit |
| `upstream gone` | The branch has an upstream, but its remote-tracking branch no longer exists. This is typical after a squash merge that deleted the branch, but it does not mean that the branch was merged |
| `locked` | Locked with `git worktree lock` |
| `directory missing` | The directory was removed without `git worktree remove` |
| `changes unknown` | `git status` failed in the worktree |

- `merged` and `upstream gone` only use what is in the local repository. The plugin never runs `git fetch`; run `git fetch --prune` to update them.
- The default branch is the one `origin/HEAD` points to, or else the local `main` or `master`. It is never marked. Set `origin/HEAD` with `git remote set-head origin --auto`.
- `merged` is only shown when the tip of the branch is in the default branch but not on its first-parent history. A new branch without commits is therefore not shown as merged, and neither is a branch merged by fast-forward, squash or rebase.
- Check the number of changes before you remove a worktree: a merged branch can have uncommitted changes.

## Messages

| Message | Meaning |
| --- | --- |
| `git is not installed` | `git` is not on the `PATH` of Kugutsu |
| `Not a Git repository` | The directory is not in a Git repository |
| `Not in a working tree` | The directory is a bare repository or inside `.git` |
| `The active pane has no directory` | No directory has been found since Kugutsu started |
| `Error: ...` | Any other failure. The last content stays below it, and the next refresh tries again |

## Development

```sh
nix develop          # or direnv allow
lua tests/run.lua    # tests with a fake kugutsu API and real repositories
nix flake check      # tests and formatting
nix fmt
```

Inside the devShell, `KUGUTSU_CONFIG` points to `./init.lua` (ignored by Git). Load this checkout there with `{ dir = "." }`.

`repository.lua` runs `git`, `parse.lua` reads its output and `render.lua` turns it into sidebar items. `section.lua` (refreshing and errors), `options.lua`, `command.lua`, `headings.lua` and `tests/fake_kugutsu.lua` do not depend on Git.

## License

[MIT](LICENSE)
