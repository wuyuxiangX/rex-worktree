# rex-worktree

**Native Git worktree workflow for [Rex](https://www.superlogical.com/rex) — 1 Repo = 1 Session, 1 Worktree = 1 Tab.**

[中文说明](README.zh-CN.md) · [Agent CLI Guide](AGENTS.md) · [Agent Skill (`wt-close`)](skills/wt-close/SKILL.md)

---

## Why rex-worktree

Running parallel coding agents in Git worktrees shouldn't require a separate TUI switcher or risky `rm -rf` commands. `rex-worktree` maps worktrees straight onto Rex's native sidebar and `rex.ui.pick`:

- **1 Repo = 1 Session, 1 Worktree = 1 Tab** — press `Ctrl-Cmd-N` inside any repo (even while Claude, Codex, Gemini, or agy is running), pick a base branch, and get a fresh worktree tab under that project's Rex Session immediately.
- **Zero-friction naming** — press Enter and get a unique two-word codename (`amber-fox`, `cedar-wren`, …) automatically, or pass an explicit name/branch from CLI.
- **Sub-millisecond safe removal for huge repos** — `Ctrl-Cmd-W` guards against ever deleting the main repository, surfaces dirty/unpushed counts first (putting Cancel on top when risky), and atomically moves large worktrees (`node_modules`, 17k+ files) aside in `<1ms` before removing them asynchronously in the background.
- **Switch, inspect & prune from one picker** — `Ctrl-Cmd-P` lists every worktree of the current repo with live `open tab` / `disk only` / `dirty` / `unpushed` badges, jumps to existing tabs without duplicates, and cleans stale entries.
- **`.env` copy & setup hooks** — automatically copies untracked `.env` / `.env.local` files from your main repo into every new worktree, with optional setup/startup commands.
- **Zero compile step** — pure Rex Lua + standard-library Python 3 CLI (`rex-wt`), works on both macOS and Linux.

## Install

Requires `git`, `python3`, and [Rex](https://www.superlogical.com/rex/docs/installation).

```sh
curl -fsSL https://raw.githubusercontent.com/wuyuxiangX/rex-worktree/main/install.sh | sh
```

*(Or clone and run `./install.sh`; uninstall anytime with `~/.local/share/rex-worktree/uninstall.sh`.)*

## Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl-Cmd-N` | Create a new Worktree Tab under the project Session |
| `Ctrl-Cmd-W` | Safely inspect & remove the current Worktree + close Tab |
| `Ctrl-Cmd-P` | Switch between worktrees, open disk worktrees, or prune stale entries |

## Configuration

Customize in `~/.config/rex/init.lua`:

```lua
require("rex-worktree").setup{
  new_key = "ctrl+cmd+n",        -- false to disable
  close_key = "ctrl+cmd+w",      -- false to disable
  switch_key = "ctrl+cmd+p",     -- false to disable
  worktree_root = "~/code/worktrees",
  branch_prefix = "feat/",
  copy_files = { ".env", ".env.local", ".env.development.local" },
  setup_cmd = nil,               -- e.g. "pnpm install"
  open_command = nil,            -- e.g. { "claude" }
  lang = "auto",                 -- "auto" | "en" | "zh"
}
```

## CLI Quick Start

```sh
rex-wt new --auto origin/main          # auto-named worktree + Rex Tab
rex-wt new fix-nav origin/release      # feat/fix-nav + Rex Tab
rex-wt list                            # list all worktrees with git status
rex-wt inspect                         # check main-repo guard, dirty & unpushed counts
rex-wt remove --fast --delete-branch   # sub-ms move + background delete
rex-wt prune                           # git worktree prune + clean .deleting-* trash
rex-wt doctor                          # verify setup
```

## License

MIT © [wuyuxiangX](https://github.com/wuyuxiangX)
