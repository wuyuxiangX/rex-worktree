<div align="center">

<img src="docs/icon.png" width="88" height="88" alt="rex-worktree 图标" />

# rex-worktree

**面向 [Rex](https://www.superlogical.com/rex) 终端的原生 Git Worktree 插件 —— 1 项目 = 1 Session，1 Worktree = 1 Tab。**

[English](README.md) · [Agent CLI 指南](AGENTS.md)

</div>

<br />

<img src="docs/preview.png" alt="rex-worktree 新建与安全关闭 Worktree 的 Rex 原生界面。" />

## 核心价值

用 Coding Agent 并行开多条需求分支时，不需要另学一套外挂 TUI，也不用提心吊胆地手工 `rm -rf`。`rex-worktree` 直接把 Git Worktree 映射成 Rex 原生侧边栏和 `rex.ui.pick`：

- **1 项目 = 1 Session，1 Worktree = 1 Tab** — 在任意项目目录或正在跑 Claude / Codex / Gemini / agy 的终端里按 `Ctrl+Cmd+N`，选完基线分支回车即建，自动归口到同名项目 Session 下新开 Tab 并切过去。
- **回车即建，零起名摩擦** — 默认自动生成不重名随机双词代号（如 `amber-fox`、`teal-river`），不打断心流；CLI 也支持显式指定需求名或完整分支名。
- **大仓库 `<1ms` 安全秒删 + 自动停服务** — `Ctrl+Cmd+W` 双重防呆**绝不删主仓库**；有未提交或未推送改动时自动把「取消」置顶；删除时自动优雅停止该 Worktree 目录下的开发服务与派生子进程（先 `SIGTERM` 留 2 秒优雅退出，残留再安全 `SIGKILL`），并 `<1ms` 原子 `rename` 移出 + `prune` + 立刻关 Tab，再后台异步 `rm -rf`，绝不卡死超时也不留僵尸端口。
- **单面板切换 / 巡检 / 清理** — `Ctrl+Cmd+P` 一键查看当前项目所有 Worktree（实时标出「已开 Tab / 仅磁盘 / 未提交 / 未推送」），回车直跳已有 Tab 不重复开页，顺手一键 `prune` 过期目录。
- **自动带 `.env` 与初始化钩子** — 新建 Worktree 时自动从主仓库复制 `.env` / `.env.local` 等未追踪配置，支持可选的初始化脚本与启动命令。
- **跨机远程宿主机无缝操作** — 在一台 Mac（或 iPad/iPhone）上远程连接另一台 Mac / Linux Rex Server 时，直接按 `Ctrl+Cmd+N / W / P` 即可在目标宿主机上新建、切换、删除 Worktree（交互面板留在当前端无超时，底层 `rex-wt` 自动代理到目标宿主机执行）。
- **零编译、跨平台、全面兼容 Rex 1.0 / 1.1+** — 纯 Rex Lua + Python 3 标准库 CLI（`rex-wt`），macOS 与 Linux 开箱即用；检测到 Rex 1.1+ 时自动启用 `rex.exec.login_path()`、`rex.log`、`rex.fs` 及文件浏览器 CWD 识别，在 1.0.x 上自动无缝回退。

## 一键安装

需要 `git`、`python3` 和 [Rex](https://www.superlogical.com/rex/docs/installation)。

```sh
curl -fsSL https://raw.githubusercontent.com/wuyuxiangX/rex-worktree/main/install.sh | sh
```

*（后续直接运行 `rex-wt update` 即可升级，或 `rex-wt update --check` 检查更新；卸载运行 `~/.local/share/rex-worktree/uninstall.sh`。）*

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `Ctrl+Cmd+N` | 基于当前项目新建 Worktree Tab 并切过去 |
| `Ctrl+Cmd+W` | 安全检查并删除当前 Worktree + 关闭 Tab（绝不删主仓库） |
| `Ctrl+Cmd+P` | 切换 / 巡检当前项目所有 Worktree，或清理过期目录 |

## 配置项

在 `~/.config/rex/init.lua` 中按需覆盖：

```lua
require("rex-worktree").setup{
  new_key = "ctrl+cmd+n",        -- 设为 false 禁用快捷键
  close_key = "ctrl+cmd+w",      -- 设为 false 禁用快捷键
  switch_key = "ctrl+cmd+p",     -- 设为 false 禁用快捷键
  worktree_root = "~/code/worktrees",
  branch_prefix = "feat/",
  copy_files = { ".env", ".env.local", ".env.development.local" },
  setup_cmd = nil,               -- 可选：新建后执行的初始化命令，如 "pnpm install"
  open_command = nil,            -- 可选：新 Tab 默认启动命令，如 { "claude" }
  lang = "auto",                 -- "auto" | "en" | "zh"
}
```

## 常用 CLI

```sh
rex-wt new --auto origin/main          # 自动代号建 Worktree + 开 Rex Tab
rex-wt new fix-nav origin/release      # 建 feat/fix-nav + 开 Rex Tab
rex-wt list                            # 列出当前仓库全部 Worktree 与状态
rex-wt inspect                         # 检查主仓防呆、未提交与未推送数
rex-wt remove --fast --delete-branch   # <1ms 原子移出 + 后台删除 + 删本地分支
rex-wt prune                           # 清理失效 worktree 与残留 .deleting-*
rex-wt doctor                          # 环境自检
rex-wt update                          # 一键更新到最新版本（加 --check 仅检查）
```

## Rex 插件三件套

- **[RexStage](https://github.com/wuyuxiangX/rexstage)** — 终端旁原生富媒体预览舞台（Web / HTML / 离线 Markdown / 图片 Diff / 视频 206 / PDF / 手机远程看）
- **[rex-worktree](https://github.com/wuyuxiangX/rex-worktree)** — 原生 Git Worktree 工作流（1 项目 = 1 Session，1 Worktree = 1 Tab）
- **[rex-agent-resume](https://github.com/wuyuxiangX/rex-agent-resume)** — Rex 重启后 AI Coding Agent 会话原样恢复

## 协议

MIT © [wuyuxiangX](https://github.com/wuyuxiangX)
