---
name: wt-close
description: Exit the current coding agent session and safely remove the current linked git worktree (never deletes the main repository). Use when the user invokes /wt-close or asks to finish and delete the current worktree.
---

# `/wt-close` — Exit session & safely remove current worktree

## 1. Forward explicit flags only

Forward only the flags the user explicitly requested (never add `--force` on your own):

- `-f` / `--force` — bypass dirty/unpushed checks
- `--delete-branch` — also delete the local branch
- `--keep-shell` — remove the worktree after exiting the agent, but keep the outer Rex pane open
- `-n` / `--dry-run` — preview checks without exiting or deleting

## 2. Run

```sh
rex-wt close --from-agent [flags]
```

## 3. Handle output

- **Non-zero exit** (e.g., inside the main repository, uncommitted edits, unpushed commits, or undetected agent PID): report the exact error to the user and stop. Never auto-retry with `--force` or run `rm -rf`.
- **`--dry-run` (exit 0)**: show the preview output directly.
- **Normal exit 0**: confirm in one sentence that background exit and worktree cleanup has been scheduled (include the log path) and end your turn immediately so the agent can exit cleanly.
