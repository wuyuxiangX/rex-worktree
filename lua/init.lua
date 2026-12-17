-- rex-worktree: Native Git worktree workflow for Rex terminal.
--
-- 1 Repo = 1 Session, 1 Worktree = 1 Tab.
-- Zero external TUI — uses Rex's native sidebar and rex.ui.pick.
--
-- Add to ~/.config/rex/init.lua:
--
--   require("rex-worktree").setup{}
--
-- All options with defaults:
--
--   require("rex-worktree").setup{
--     new_key = "ctrl+cmd+n",        -- Create a new Worktree Tab under the project Session (false to disable)
--     close_key = "ctrl+cmd+w",      -- Safely close & remove the current Worktree Tab (false to disable)
--     switch_key = "ctrl+cmd+p",     -- Switch / inspect / prune Worktrees of this repo (false to disable)
--     worktree_root = "~/code/worktrees",
--     branch_prefix = "feat/",
--     auto_name = true,
--     copy_files = { ".env", ".env.local", ".env.development.local" },
--     setup_cmd = nil,               -- Optional shell command run in the new worktree
--     open_command = nil,            -- Optional command table for new tab, e.g. { "claude" }
--     lang = "auto",                 -- "auto" | "en" | "zh"
--     log_file = "/tmp/rex-worktree.log",
--   }

local M = {}

local TERMINAL = "com.superlogical.terminal"
local SHELL_FLAVOR = "com.superlogical.terminal.shell"
local HOME = os.getenv("HOME") or "/"
local BINDIR = "@BINDIR@"
if BINDIR:sub(1, 1) == "@" then BINDIR = HOME .. "/.local/bin" end
local CLI = BINDIR .. "/rex-wt"

local defaults = {
  new_key = "ctrl+cmd+n",
  close_key = "ctrl+cmd+w",
  switch_key = "ctrl+cmd+p",
  worktree_root = "~/code/worktrees",
  branch_prefix = "feat/",
  auto_name = true,
  copy_files = { ".env", ".env.local", ".env.development.local" },
  setup_cmd = nil,
  open_command = nil,
  lang = "auto",
  log_file = "/tmp/rex-worktree.log",
}

local function detect_zh(lang)
  if lang == "zh" then return true end
  if lang == "en" then return false end
  local env_lang = (os.getenv("LC_ALL") or os.getenv("LC_MESSAGES") or os.getenv("LANG") or ""):lower()
  return env_lang:find("zh") ~= nil
end

local function make_strings(is_zh)
  if is_zh then
    return {
      close_hint = "按回车或 Esc 关闭提示",
      unknown_err = "未知错误",
      log_prefix = "日志详情：",
      exec_err_title = "无法执行 rex-wt",
      git_err_title = "无法读取当前项目 Git 信息",
      parse_bases_err = "解析分支列表失败",
      no_bases = "未找到可用分支",
      pick_base_title = function(repo) return "基于 " .. repo .. " 新建 Worktree（回车自动起名并打开 Tab）" end,
      pick_base_ph = "搜索基线分支（回车直接创建）…",
      create_err_title = "创建 Worktree 失败",
      parse_create_err = "解析 rex-wt 输出失败",
      new_tab_err = "在项目 Session 新建 Tab 失败（Worktree 已建好）",
      new_session_err = "创建项目 Session 失败（Worktree 已建好）",
      inspect_err = "检查 Worktree 状态失败",
      cannot_delete = "无法删除当前目录",
      not_wt = "当前不是独立 Worktree",
      risk_title = function(slug, dirty, unpushed, br)
        return string.format("⚠️「%s」有 %d 处未提交 / %d 个未推送（%s）", slug, dirty, unpushed, br)
      end,
      clean_title = function(slug, br)
        return string.format("关闭 Worktree「%s」（%s · 状态干净）", slug, br)
      end,
      cancel_rec = "取消，先回去提交或推送（推荐）",
      cancel = "取消",
      do_nothing = "什么都不做",
      close_tab_only_risk = "只关闭当前 Tab（保留磁盘 Worktree，不丢改动）",
      close_tab_only_clean = "只关闭当前 Tab（保留磁盘 Worktree 备用）",
      keep_disk_sub = "代码与目录继续留在硬盘",
      force_del_wt = "⚠️ 强制删除 Worktree 并关闭当前 Tab",
      force_del_wt_sub = function(p) return "将丢弃未提交改动 · 路径: " .. p end,
      force_del_all = "⚠️ 强制删除 Worktree + 本地分支并关闭当前 Tab",
      force_del_all_sub = function(b) return "同时强删分支 " .. b end,
      del_wt = "删除 Worktree 并关闭当前 Tab",
      del_all = "删除 Worktree + 本地分支并关闭当前 Tab",
      del_all_sub = function(b) return "同时删除分支 " .. b end,
      choose_action_ph = "选择操作（Esc 取消）…",
      remove_err = "删除 Worktree 失败（Tab 未关闭）",
      switch_title = function(repo, count) return string.format("%s — Worktrees（共 %d 个）", repo, count) end,
      switch_ph = "搜索 Worktree 切换或打开 Tab…",
      switch_err = "无法列出当前项目 Worktrees",
      new_wt_item = "+ 新建 Worktree Tab…",
      new_wt_sub = "基于指定分支创建新 Worktree 并切过去",
      prune_item = "清理过期 Worktree 记录与残留垃圾目录",
      prune_sub = "执行 git worktree prune 并清理 .deleting-* 临时目录",
      prune_done = "Worktree 清理完成",
      prune_result = function(n) return string.format("已执行 git worktree prune，清理了 %d 个残留目录", n) end,
      tag_main = "主仓",
      tag_open = "已开 Tab",
      tag_disk = "仅磁盘",
      tag_dirty = function(n) return n .. " 处改动" end,
      tag_unpushed = function(n) return n .. " 未推送" end,
      tag_prunable = "已失效",
    }
  end
  return {
    close_hint = "Press Enter or Esc to dismiss",
    unknown_err = "Unknown error",
    log_prefix = "Log: ",
    exec_err_title = "Failed to run rex-wt",
    git_err_title = "Could not inspect Git repository",
    parse_bases_err = "Failed to parse base branches",
    no_bases = "No base branches found",
    pick_base_title = function(repo) return "New Worktree from " .. repo .. " (Enter to create & open Tab)" end,
    pick_base_ph = "Filter base branch (Enter to create)…",
    create_err_title = "Failed to create Worktree",
    parse_create_err = "Failed to parse rex-wt output",
    new_tab_err = "Worktree created, but failed to open Rex Tab",
    new_session_err = "Worktree created, but failed to create Rex Session",
    inspect_err = "Failed to inspect Worktree status",
    cannot_delete = "Cannot remove current directory",
    not_wt = "Not an independent linked worktree",
    risk_title = function(slug, dirty, unpushed, br)
      return string.format("⚠️ %s has %d uncommitted / %d unpushed (%s)", slug, dirty, unpushed, br)
    end,
    clean_title = function(slug, br)
      return string.format("Close Worktree %s (%s · clean)", slug, br)
    end,
    cancel_rec = "Cancel and go commit/push first (Recommended)",
    cancel = "Cancel",
    do_nothing = "Do nothing",
    close_tab_only_risk = "Close Tab only (keep worktree on disk)",
    close_tab_only_clean = "Close Tab only (keep worktree on disk)",
    keep_disk_sub = "Files and branch remain untouched",
    force_del_wt = "⚠️ Force-delete Worktree & close Tab",
    force_del_wt_sub = function(p) return "Discards uncommitted changes · " .. p end,
    force_del_all = "⚠️ Force-delete Worktree + local branch & close Tab",
    force_del_all_sub = function(b) return "Also force-deletes branch " .. b end,
    del_wt = "Delete Worktree & close Tab",
    del_all = "Delete Worktree + local branch & close Tab",
    del_all_sub = function(b) return "Also deletes branch " .. b end,
    choose_action_ph = "Choose action (Esc to cancel)…",
    remove_err = "Failed to remove Worktree (Tab left open)",
    switch_title = function(repo, count) return string.format("%s — Worktrees (%d)", repo, count) end,
    switch_ph = "Filter worktrees to switch or open Tab…",
    switch_err = "Could not list Git worktrees",
    new_wt_item = "+ New Worktree Tab…",
    new_wt_sub = "Pick a base branch and create a new Worktree Tab",
    prune_item = "Prune stale worktrees & leftover trash",
    prune_sub = "Runs git worktree prune and removes .deleting-* folders",
    prune_done = "Worktree prune complete",
    prune_result = function(n) return string.format("Pruned git worktrees; cleaned %d leftover folder(s)", n) end,
    tag_main = "main",
    tag_open = "open tab",
    tag_disk = "disk only",
    tag_dirty = function(n) return n .. " dirty" end,
    tag_unpushed = function(n) return n .. " unpushed" end,
    tag_prunable = "stale",
  }
end

local function block_cwd(block_id)
  if not block_id or block_id == "" then return nil end
  local ok, proc = pcall(rex.block.call, TERMINAL, "process", { block_id = block_id })
  if ok and type(proc) == "table" then
    if type(proc.foreground) == "table" and proc.foreground.cwd and proc.foreground.cwd ~= "" then
      return proc.foreground.cwd
    end
    if type(proc.ancestors) == "table" then
      for _, a in ipairs(proc.ancestors) do
        if type(a) == "table" and a.cwd and a.cwd ~= "" then return a.cwd end
      end
    end
    if proc.home and proc.home ~= "" then return proc.home end
  end
  local ok2, pwd = pcall(rex.block.call, TERMINAL, "pwd", { block_id = block_id })
  if ok2 and type(pwd) == "table" and pwd.path and pwd.path ~= "" then
    return pwd.path
  end
  return nil
end

local function current_cwd(ctx)
  return (ctx and block_cwd(ctx.block_id)) or HOME
end

local function active_window_id(ctx)
  local ok, view = pcall(rex.session.view, {})
  if not ok or type(view) ~= "table" or type(view.windows) ~= "table" then return nil end
  local wid = view.active_window_id
  if ctx and ctx.block_id then
    for _, w in ipairs(view.windows) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then
            return w.window_id
          end
        end
      end
    end
  end
  return wid
end

local function find_project_session(project_label)
  local ok, slist = pcall(rex.call, "session.list")
  if ok and type(slist) == "table" and type(slist.sessions) == "table" then
    for _, s in ipairs(slist.sessions) do
      if s.label == project_label then
        return s.session_id
      end
    end
  end
  return nil
end

local function path_matches_worktree(cwd, wt_path)
  if not cwd or not wt_path or cwd == "" or wt_path == "" then return false end
  if cwd == wt_path then return true end
  return cwd:sub(1, #wt_path + 1) == (wt_path .. "/")
end

local function map_open_tabs_by_path(session_id)
  local tabs = {}
  if not session_id then return tabs end
  local ok, view = pcall(rex.call, "session.view", { session_id = session_id })
  if not ok or type(view) ~= "table" or type(view.windows) ~= "table" then return tabs end
  for _, w in ipairs(view.windows) do
    local wid = w.window_id
    local found_cwd = nil
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind == "tiled" then
        for _, b in ipairs(layer.blocks or {}) do
          local c = block_cwd(b.block_id)
          if c then
            found_cwd = c
            break
          end
        end
      end
      if found_cwd then break end
    end
    if wid and found_cwd then
      table.insert(tabs, { window_id = wid, cwd = found_cwd, label = w.label or "" })
    end
  end
  return tabs
end

local function select_session_window(ctx, session_id, window_id)
  if ctx and ctx.client_id and session_id then
    local sel = { session_id = session_id }
    if window_id then sel.window_id = window_id end
    rex.client.queue("session.select", sel)
  end
end

function M.setup(opts)
  local cfg = {}
  for k, v in pairs(defaults) do cfg[k] = v end
  if type(opts) == "table" then
    for k, v in pairs(opts) do cfg[k] = v end
  end

  local S = make_strings(detect_zh(cfg.lang))

  local function log_wt(msg)
    if not cfg.log_file or cfg.log_file == "" then return end
    local f = io.open(cfg.log_file, "a")
    if f then
      f:write(os.date("%Y-%m-%d %H:%M:%S ") .. tostring(msg) .. "\n")
      f:close()
    end
  end

  local function show_notice(title, detail)
    rex.ui.pick{
      title = title,
      placeholder = S.close_hint,
      items = {
        {
          id = "ok",
          title = tostring(detail or S.unknown_err),
          subtitle = cfg.log_file and (S.log_prefix .. cfg.log_file) or "",
          icon = "gear",
        },
      },
    }
  end

  local function show_err(title, detail)
    log_wt("ERROR: " .. tostring(title) .. " | " .. tostring(detail))
    show_notice(title, detail)
  end

  local function run_json(argv, timeout_sec)
    local res, err = rex.exec(argv, { timeout = timeout_sec or 30 })
    if not res then return nil, err or S.exec_err_title end
    if res.code ~= 0 then
      local msg = (res.stderr and res.stderr ~= "") and res.stderr or ("exit " .. tostring(res.code))
      return nil, msg
    end
    local ok, decoded = pcall(rex.json.decode, res.stdout or "")
    if not ok or type(decoded) ~= "table" then
      return nil, "invalid JSON from rex-wt"
    end
    return decoded, nil
  end

  local function open_or_focus_tab(ctx, project_label, tab_label, wt_path)
    local target_sid = find_project_session(project_label)
    if target_sid then
      local open_tabs = map_open_tabs_by_path(target_sid)
      for _, t in ipairs(open_tabs) do
        if path_matches_worktree(t.cwd, wt_path) then
          select_session_window(ctx, target_sid, t.window_id)
          return target_sid, t.window_id, true
        end
      end
    end

    local block_opts = { cwd = wt_path }
    if type(cfg.open_command) == "table" and #cfg.open_command > 0 then
      block_opts.command = cfg.open_command
    end
    local tab_layout = rex.layout.block{
      flavor = SHELL_FLAVOR,
      options = block_opts,
    }

    if target_sid then
      local win, werr = rex.call("session.new_window", {
        session_id = target_sid,
        window_label = tab_label,
        focus = true,
        layout = tab_layout,
      })
      if not win then
        show_err(S.new_tab_err, (werr or S.unknown_err) .. " · " .. tostring(wt_path))
        return nil, nil, false
      end
      select_session_window(ctx, target_sid, win.window_id)
      return target_sid, win.window_id, false
    end

    local created, cerr = rex.call("session.create", {
      label = project_label,
      initial_windows = {
        {
          window_label = tab_label,
          layout = tab_layout,
        },
      },
    })
    if not created then
      show_err(S.new_session_err, (cerr or S.unknown_err) .. " · " .. tostring(wt_path))
      return nil, nil, false
    end
    select_session_window(ctx, created.session_id, nil)
    return created.session_id, nil, false
  end

  local function run_new_worktree(ctx, args)
    local cwd = current_cwd(ctx)
    log_wt("NEW_START cwd=" .. tostring(cwd))

    local meta, meta_err = run_json({ CLI, "bases", "--repo", cwd, "--json" }, 20)
    if not meta or type(meta.bases) ~= "table" or #meta.bases == 0 then
      show_err(S.git_err_title, meta_err or S.no_bases)
      return nil
    end

    local base_ref = args and args.base or nil
    if not base_ref or base_ref == "" then
      base_ref = rex.ui.pick{
        title = S.pick_base_title(meta.repo_name or "repo"),
        placeholder = S.pick_base_ph,
        items = meta.bases,
      }
      if not base_ref or base_ref == "" then return nil end
    end

    local argv = {
      CLI, "new",
      "--repo", cwd,
      "--worktree-root", cfg.worktree_root,
      "--branch-prefix", cfg.branch_prefix,
      "--no-rex",
      "--json",
    }
    if type(cfg.copy_files) == "table" and #cfg.copy_files > 0 then
      table.insert(argv, "--copy")
      table.insert(argv, table.concat(cfg.copy_files, ","))
    end
    if type(cfg.setup_cmd) == "string" and cfg.setup_cmd ~= "" then
      table.insert(argv, "--setup-cmd")
      table.insert(argv, cfg.setup_cmd)
    end

    local name = args and args.name or nil
    if name and name ~= "" then
      table.insert(argv, name)
      table.insert(argv, base_ref)
    elseif cfg.auto_name then
      table.insert(argv, "--auto")
      table.insert(argv, base_ref)
    else
      table.insert(argv, "--auto")
      table.insert(argv, base_ref)
    end

    local info, create_err = run_json(argv, 90)
    if not info or not info.wt_path then
      show_err(S.create_err_title, create_err or S.parse_create_err)
      return nil
    end

    local project_label = info.session_label or info.repo_name
    local tab_label = info.window_label or info.slug
    local sid, wid = open_or_focus_tab(ctx, project_label, tab_label, info.wt_path)
    if not sid then return nil end

    log_wt("NEW_OK session=" .. tostring(project_label) .. " tab=" .. tostring(tab_label) .. " path=" .. tostring(info.wt_path))
    return {
      session_id = sid,
      window_id = wid,
      session_label = project_label,
      window_label = tab_label,
      wt_path = info.wt_path,
      branch = info.branch,
    }
  end

  -- 1. Create a new Worktree Tab under the project Session
  rex.action{
    name = "worktree_new",
    title = "Worktree: New Worktree Tab…",
    description = "Create a Git worktree and open it as a new Tab in this repo's Rex Session.",
    category = "Worktree",
    keywords = "git worktree new branch tab session wt rex-wt",
    args = { name = "string?", base = "string?" },
    run = run_new_worktree,
  }

  -- 2. Safely close & remove the current Worktree Tab
  rex.action{
    name = "worktree_close",
    title = "Worktree: Close & Remove Current Worktree…",
    description = "Safely remove the current Git worktree (never deletes the main repo) and close its Tab.",
    category = "Worktree",
    keywords = "git worktree close remove delete tab wt-close",
    args = { choice = "string?" },
    run = function(ctx, args)
      local cwd = current_cwd(ctx)
      local win_id = active_window_id(ctx)
      log_wt("CLOSE_START cwd=" .. tostring(cwd))

      local info, insp_err = run_json({ CLI, "inspect", "--repo", cwd, "--json" }, 15)
      if not info then
        show_err(S.inspect_err, insp_err)
        return nil
      end
      if not info.ok then
        show_err(S.cannot_delete, info.error or S.not_wt)
        return nil
      end

      local has_risk = (info.dirty or 0) > 0 or (info.unpushed or 0) > 0
      local branch_disp = (info.branch and info.branch ~= "") and info.branch or "(detached HEAD)"
      local choice = args and args.choice or nil

      if not choice or choice == "" then
        local items = {}
        local title
        if has_risk then
          title = S.risk_title(info.slug, info.dirty or 0, info.unpushed or 0, branch_disp)
          table.insert(items, { id = "cancel", title = S.cancel_rec, subtitle = info.short_path or info.wt_root, icon = "gear" })
          table.insert(items, { id = "close_tab_only", title = S.close_tab_only_risk, subtitle = S.keep_disk_sub, icon = "terminal" })
          table.insert(items, { id = "force_delete_wt", title = S.force_del_wt, subtitle = S.force_del_wt_sub(info.short_path or info.wt_root), icon = "folder" })
          if info.branch and info.branch ~= "" then
            table.insert(items, { id = "force_delete_all", title = S.force_del_all, subtitle = S.force_del_all_sub(info.branch), icon = "branch" })
          end
        else
          title = S.clean_title(info.slug, branch_disp)
          table.insert(items, { id = "delete_wt", title = S.del_wt, subtitle = info.short_path or info.wt_root, icon = "folder" })
          if info.branch and info.branch ~= "" then
            table.insert(items, { id = "delete_all", title = S.del_all, subtitle = S.del_all_sub(info.branch), icon = "branch" })
          end
          table.insert(items, { id = "close_tab_only", title = S.close_tab_only_clean, subtitle = S.keep_disk_sub, icon = "terminal" })
          table.insert(items, { id = "cancel", title = S.cancel, subtitle = S.do_nothing, icon = "gear" })
        end

        choice = rex.ui.pick{
          title = title,
          placeholder = S.choose_action_ph,
          items = items,
        }
        if not choice or choice == "" or choice == "cancel" then return nil end
      end

      if choice == "close_tab_only" then
        if win_id then
          rex.session.close_window{ window_id = win_id, undoable = true }
        end
        return { action = "close_tab_only", window_id = win_id }
      end

      local rm_argv = { CLI, "remove", "--fast", "--json", info.wt_root }
      if choice == "force_delete_wt" or choice == "force_delete_all" then
        table.insert(rm_argv, "--force")
      end
      if choice == "delete_all" or choice == "force_delete_all" then
        table.insert(rm_argv, "--delete-branch")
      end

      local rm_out, rm_err = run_json(rm_argv, 15)
      if not rm_out then
        show_err(S.remove_err, rm_err)
        return nil
      end

      log_wt("CLOSE_OK wt=" .. tostring(info.wt_root) .. " choice=" .. tostring(choice))
      if win_id then
        rex.session.close_window{ window_id = win_id }
      end
      return {
        action = choice,
        wt_root = info.wt_root,
        branch = info.branch,
        window_id = win_id,
      }
    end,
  }

  -- 3. Switch / inspect / prune Worktrees of the current repo
  rex.action{
    name = "worktree_switch",
    title = "Worktree: Switch or Manage Worktrees…",
    description = "List all Git worktrees of this repo, jump to an open Tab, open a disk worktree, or prune stale entries.",
    category = "Worktree",
    keywords = "git worktree switch list pick prune manage tab",
    run = function(ctx)
      local cwd = current_cwd(ctx)
      local data, err = run_json({ CLI, "list", "--repo", cwd, "--json" }, 20)
      if not data or type(data.worktrees) ~= "table" then
        show_err(S.switch_err, err)
        return nil
      end

      local repo_name = data.repo_name or "repo"
      local project_sid = find_project_session(repo_name)
      local open_tabs = map_open_tabs_by_path(project_sid)

      local items = {}
      local by_path = {}
      for _, w in ipairs(data.worktrees) do
        local matched_wid = nil
        for _, t in ipairs(open_tabs) do
          if path_matches_worktree(t.cwd, w.path) then
            matched_wid = t.window_id
            break
          end
        end
        by_path[w.path] = { wt = w, window_id = matched_wid }

        local badges = {}
        if w.is_main then table.insert(badges, S.tag_main) end
        table.insert(badges, matched_wid and S.tag_open or S.tag_disk)
        if (w.dirty or 0) > 0 then table.insert(badges, S.tag_dirty(w.dirty)) end
        if (w.unpushed or 0) > 0 then table.insert(badges, S.tag_unpushed(w.unpushed)) end
        if w.prunable then table.insert(badges, S.tag_prunable) end

        local dot = matched_wid and "● " or "○ "
        local br = (w.branch and w.branch ~= "") and w.branch or (w.head or "detached")
        table.insert(items, {
          id = "wt:" .. w.path,
          title = dot .. w.slug .. "  ·  " .. br,
          subtitle = "[" .. table.concat(badges, " · ") .. "]  " .. (w.short_path or w.path),
          icon = w.is_main and "folder" or "branch",
        })
      end

      table.insert(items, { id = "__new__", title = S.new_wt_item, subtitle = S.new_wt_sub, icon = "branch" })
      table.insert(items, { id = "__prune__", title = S.prune_item, subtitle = S.prune_sub, icon = "gear" })

      local chosen = rex.ui.pick{
        title = S.switch_title(repo_name, #data.worktrees),
        placeholder = S.switch_ph,
        items = items,
      }
      if not chosen or chosen == "" then return nil end

      if chosen == "__new__" then
        return run_new_worktree(ctx, {})
      end
      if chosen == "__prune__" then
        local pr, perr = run_json({ CLI, "prune", "--repo", cwd, "--worktree-root", cfg.worktree_root, "--json" }, 20)
        if not pr then
          show_err(S.switch_err, perr)
          return nil
        end
        local n = type(pr.cleaned) == "table" and #pr.cleaned or 0
        show_notice(S.prune_done, S.prune_result(n))
        return pr
      end

      local path = chosen:sub(4)
      local entry = by_path[path]
      if not entry then return nil end
      if entry.window_id and project_sid then
        select_session_window(ctx, project_sid, entry.window_id)
        return { session_id = project_sid, window_id = entry.window_id, path = path, reused = true }
      end
      local sid, wid = open_or_focus_tab(ctx, repo_name, entry.wt.slug, path)
      return { session_id = sid, window_id = wid, path = path, reused = false }
    end,
  }

  if cfg.new_key then rex.bind(cfg.new_key, "worktree_new") end
  if cfg.close_key then rex.bind(cfg.close_key, "worktree_close") end
  if cfg.switch_key then rex.bind(cfg.switch_key, "worktree_switch") end
end

return M
