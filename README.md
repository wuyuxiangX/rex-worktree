<div align="center">

<img src="docs/icon.png" width="88" height="88" alt="rex-worktree icon" />

# rex-worktree

**Native Git worktree workflow for [Rex](https://www.superlogical.com/rex) — 1 Repo = 1 Session, 1 Worktree = 1 Tab.**

[中文说明](README.zh-CN.md) · [Agent CLI Guide](AGENTS.md)

</div>

<br />

<img src="docs/preview.png" alt="rex-worktree native Rex pickers for creating and safely closing worktrees." />

## Why rex-worktree

Running parallel coding agents in Git worktrees shouldn't require a separate TUI switcher or risky `rm -rf` commands. `rex-worktree` maps worktrees straight onto Rex's native sidebar and `rex.ui.pick`:

- **1 Repo = 1 Session, 1 Worktree = 1 Tab** — Press `Ctrl-Cmd-N` inside any repo (even while Claude, Codex, Gemini, or agy is running), pick a base branch, and get a fresh worktree tab under that project's Rex Session immediately.
- **Zero-friction naming** — Press Enter and get a unique two-word codename (`amber-fox`, `teal-river`, …) automatically, or pass an explicit name/branch from CLI.
- **Sub-millisecond safe removal & service cleanup** — `Ctrl-Cmd-W` refuses to ever delete the main repository, surfaces dirty/unpushed counts first (putting Cancel on top when risky), automatically stops dev servers and child processes running inside the worktree (`SIGTERM` + safe `SIGKILL` fallback), and atomically moves large worktrees (`node_modules`, 17k+ files) aside in `<1ms` before removing them asynchronously in the background.
- **Switch, inspect & prune from one picker** — `Ctrl-Cmd-P` lists every worktree of the current repo with live `open tab` / `disk only` / `dirty` / `unpushed` badges, jumps to existing tabs without duplicates, and cleans stale entries.
- **`.env` copy & setup hooks** — Automatically copies untracked `.env` / `.env.local` files from your main repo into every new worktree, with optional setup/startup commands.
- **Cross-host remote servers** — Use `Ctrl-Cmd-N / W / P` from one Mac (or iPad/iPhone) to create, switch, and remove worktrees on another remote Mac or Linux Rex Server seamlessly (`rex.ui.pick` stays local with zero timeout while `rex-wt` runs on the session's host).
- **Zero compile step & Rex 1.1+ ready** — Pure Rex Lua + standard-library Python 3 CLI (`rex-wt`), works on both macOS and Linux. Automatically uses Rex 1.1+ `rex.exec.login_path()`, `rex.log`, `rex.fs`, and file-browser CWD detection when available, with seamless fallback on Rex 1.0.x.

## Install

Requires `git`, `python3`, and [Rex](https://www.superlogical.com/rex/docs/installation).

```sh
curl -fsSL https://raw.githubusercontent.com/wuyuxiangX/rex-worktree/main/install.sh | sh
```

*(Update anytime with `rex-wt update` (or `rex-wt update --check`); uninstall anytime with `~/.local/share/rex-worktree/uninstall.sh`.)*

## Shortcuts

| Shortcut | Action |
| --- | --- |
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
rex-wt update                          # update to the latest version (--check to inspect)
```

## Rex Plugin Suite

- **[RexStage](https://github.com/wuyuxiangX/rexstage)** — Native rich-media preview workspace beside Rex (Web, HTML, offline Markdown/Mermaid/KaTeX, Image Diff, Video 206, PDF, Remote Hub)
- **[rex-worktree](https://github.com/wuyuxiangX/rex-worktree)** — Native Git worktree workflow (`1 Repo = 1 Session, 1 Worktree = 1 Tab`)
- **[rex-agent-resume](https://github.com/wuyuxiangX/rex-agent-resume)** — Restore AI coding agent sessions across Rex restarts exactly as you left them

## License

MIT © [wuyuxiangX](https://github.com/wuyuxiangX)
