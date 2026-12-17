# rex-worktree (`rex-wt` CLI) for coding agents

`rex-worktree` manages Git worktrees natively inside [Rex](https://www.superlogical.com/rex)
using the **1 Repo = 1 Session, 1 Worktree = 1 Tab** model.

## CLI reference

```sh
rex-wt list [--repo DIR] [--json]               # list all worktrees with branch, dirty, unpushed status
rex-wt bases [--repo DIR] [--json]              # list candidate base branches
rex-wt new [NAME] [BASE] [--auto] [--copy .env] # create worktree & open a Rex Tab under the repo Session
rex-wt inspect [--repo DIR] [--json]            # check main-repo guard, dirty files, and unpushed commits
rex-wt remove [PATH] [--fast] [--delete-branch] # safely remove a linked worktree (never deletes main repo)
rex-wt close --from-agent [--delete-branch]     # exit current coding agent & remove its linked worktree
rex-wt prune [--repo DIR] [--dry-run] [--json]  # prune stale git metadata and leftover .deleting-* trash
rex-wt doctor [--json]                          # verify git, rex, rex-wt, and Lua plugin setup
```

## Safety rules

- `rex-wt inspect`, `remove`, and `close` **always refuse** to delete the main repository, `/` or `$HOME`.
- Never pass `--force` unless the user explicitly asks to discard uncommitted edits or unpushed commits.
- Prefer `--fast` on large repositories (with `node_modules` / build artifacts) — it atomically moves the worktree aside in `<1ms`, runs `git worktree prune`, and deletes the directory tree asynchronously in the background.
