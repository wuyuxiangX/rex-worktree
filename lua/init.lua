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
local FS_BROWSER = "com.superlogical.fs.browser"
local HOME = os.getenv("HOME") or "/"
local BINDIR = "@BINDIR@"
if BINDIR:sub(1, 1) == "@" then BINDIR = HOME .. "/.local/bin" end
local CLI = BINDIR .. "/rex-wt"

local cached_login_path = nil
local function get_login_path()
  if cached_login_path ~= nil then
    return cached_login_path ~= "" and cached_login_path or nil
  end
  local ok_fn, fn = pcall(function() return rex.exec and rex.exec.login_path end)
  if ok_fn and type(fn) == "function" then
    local ok, lp = pcall(fn)
    if ok and type(lp) == "string" and lp ~= "" then
      cached_login_path = lp
      return lp
    end
  end
  cached_login_path = ""
  return nil
end

local function path_exists(p)
  if type(p) ~= "string" or p == "" then return false end
  local ok_fs, stat_fn = pcall(function() return rex.fs and rex.fs.stat end)
  if ok_fs and type(stat_fn) == "function" then
    local ok, st = pcall(stat_fn, p)
    if ok and st ~= nil then return true end
  end
  local f = io.open(p, "r")
  if f then
    f:close()
    return true
  end
  return false
end

local function resolve_cli()
  if path_exists(CLI) then return CLI end
  return "rex-wt"
end

local function server_log(level, msg)
  local ok_fn, fn = pcall(function() return rex.log end)
  if ok_fn and type(fn) == "function" then
    pcall(fn, level or "info", "[rex-worktree] " .. tostring(msg))
  end
end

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
      pick_base_title = function(repo) return "新建 Worktree · " .. repo end,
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
      remote_missing = function(host)
        return string.format("远端主机「%s」尚未安装或升级 rex-worktree v0.1.3+", tostring(host))
      end,
      remote_missing_hint = "请先在远端主机执行 rex-wt update（或运行一键安装脚本）",
      remote_err = function(host)
        return string.format("调用远端主机「%s」失败", tostring(host))
      end,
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
    pick_base_title = function(repo) return "New Worktree · " .. repo end,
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
    remote_missing = function(host)
      return string.format("Remote host %q needs rex-worktree v0.1.3+", tostring(host))
    end,
    remote_missing_hint = "Run `rex-wt update` (or the 1-line installer) on that remote host first.",
    remote_err = function(host)
      return string.format("Remote rex-worktree call failed on %q", tostring(host))
    end,
  }
end

local function remote_server(ctx)
  if ctx and type(ctx.server) == "string" and ctx.server ~= "" and type(rex.server) == "function" then
    local ok, srv = pcall(rex.server, ctx.server)
    if ok and type(srv) == "table" then return srv end
  end
  return nil
end

local function api_call(ctx, method, params)
  local srv = remote_server(ctx)
  if srv then
    if params ~= nil then return srv.call(method, params) end
    return srv.call(method)
  end
  if params ~= nil then return rex.call(method, params) end
  return rex.call(method)
end

local function block_call(ctx, creator, method, params)
  local srv = remote_server(ctx)
  if srv and srv.block and srv.block.call then
    return srv.block.call(creator, method, params)
  end
  return rex.block.call(creator, method, params)
end

local function block_cwd(ctx, session_id, block_id)
  if not block_id or block_id == "" then return nil end
  local req = { block_id = block_id }
  if session_id and session_id ~= "" then req.session_id = session_id end
  local ok, proc = pcall(block_call, ctx, TERMINAL, "process", req)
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
  local ok2, pwd = pcall(block_call, ctx, TERMINAL, "pwd", req)
  if ok2 and type(pwd) == "table" and pwd.path and pwd.path ~= "" then
    return pwd.path
  end
  -- Rex 1.1.0+ native file browser block support (com.superlogical.fs.browser)
  local ok3, fs_info = pcall(block_call, ctx, FS_BROWSER, "pwd", req)
  if ok3 and type(fs_info) == "table" then
    local fp = fs_info.path or fs_info.cwd or fs_info.dir
    if type(fp) == "string" and fp ~= "" then return fp end
  end
  return nil
end

local function get_session_view(ctx, session_id)
  if session_id and session_id ~= "" then
    local ok, view = pcall(api_call, ctx, "session.view", { session_id = session_id })
    if ok and type(view) == "table" and type(view.windows) == "table" then
      return view
    end
    local ok2, attached = pcall(api_call, ctx, "session.attach", { session_id = session_id })
    if ok2 and type(attached) == "table" and type(attached.view) == "table" then
      return attached.view
    end
    return nil
  end
  local ok, view = pcall(rex.session.view, {})
  if ok and type(view) == "table" and type(view.windows) == "table" then
    return view
  end
  return nil
end

local function active_window_id(ctx)
  local view = get_session_view(ctx, ctx and ctx.session_id or nil)
  if type(view) ~= "table" or type(view.windows) ~= "table" then return nil end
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

local function current_cwd(ctx)
  local cwd = ctx and block_cwd(ctx, ctx.session_id, ctx.block_id) or nil
  if cwd and cwd ~= "" and cwd ~= "/" then
    return cwd
  end
  -- If focused pane is a helper/preview pane (e.g. RexStage with cwd "/"), check sibling panes in the same tab.
  if ctx and ctx.session_id and ctx.session_id ~= "" then
    local view = get_session_view(ctx, ctx.session_id)
    local target_wid = active_window_id(ctx)
    if type(view) == "table" and type(view.windows) == "table" then
      for _, w in ipairs(view.windows) do
        if not target_wid or w.window_id == target_wid then
          for _, layer in ipairs(w.layers or {}) do
            if layer.kind == "tiled" then
              for _, b in ipairs(layer.blocks or {}) do
                if b.block_id ~= ctx.block_id then
                  local c = block_cwd(ctx, ctx.session_id, b.block_id)
                  if c and c ~= "" and c ~= "/" then
                    return c
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  return cwd or HOME
end

local function find_project_session(ctx, project_label)
  local ok, slist = pcall(api_call, ctx, "session.list")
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

local function tab_matches_worktree(tab, wt_path)
  if type(tab) ~= "table" then return false end
  if type(tab.cwds) == "table" then
    for _, c in ipairs(tab.cwds) do
      if path_matches_worktree(c, wt_path) then return true end
    end
  end
  return path_matches_worktree(tab.cwd, wt_path)
end

local function map_open_tabs_by_path(ctx, session_id)
  local tabs = {}
  if not session_id then return tabs end
  local view = get_session_view(ctx, session_id)
  if type(view) ~= "table" or type(view.windows) ~= "table" then return tabs end
  for _, w in ipairs(view.windows) do
    local wid = w.window_id
    local cwds = {}
    local primary_cwd = nil
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        local c = block_cwd(ctx, session_id, b.block_id)
        if c and c ~= "" then
          table.insert(cwds, c)
          if not primary_cwd or (primary_cwd == "/" and c ~= "/") then
            primary_cwd = c
          end
        end
      end
    end
    if wid and #cwds > 0 then
      table.insert(tabs, { window_id = wid, cwd = primary_cwd, cwds = cwds, label = w.label or "" })
    end
  end
  return tabs
end

local function close_window_local(session_id, win_id, undoable)
  if session_id and session_id ~= "" then
    local req = { session_id = session_id }
    if win_id and win_id ~= "" then req.window_id = win_id end
    if undoable then req.undoable = true end
    local ok, res, err = pcall(rex.call, "session.close_window", req)
    if not ok then return false, tostring(res) end
    if res == nil then return false, tostring(err or "session.close_window returned nil") end
    return true, nil
  end
  if not win_id or win_id == "" then return false, "missing session_id and window_id" end
  local ok, res, err = pcall(rex.session.close_window, { window_id = win_id, undoable = undoable })
  if not ok then return false, tostring(res) end
  if res == nil and err ~= nil then return false, tostring(err) end
  return true, nil
end

local function find_remote_app_client_id(ctx, srv)
  local local_label, local_platform
  if ctx and ctx.client_id then
    local ok, res = pcall(rex.call, "client.inspect", { client_id = ctx.client_id })
    if ok and type(res) == "table" then
      local c = type(res.client) == "table" and res.client or res
      local info = type(c.info) == "table" and c.info or c
      if type(info.label) == "string" and info.label ~= "" then local_label = info.label end
      if type(info.platform) == "string" and info.platform ~= "" then local_platform = info.platform end
    end
  end

  local ok, listed = pcall(srv.call, "client.list", {})
  if not ok or type(listed) ~= "table" then return nil end
  local clients = listed.clients or listed
  if type(clients) ~= "table" then return nil end

  local fallback = nil
  local non_unix_apps = 0
  for _, c in ipairs(clients) do
    if type(c) == "table" and c.connection_state == "connected" and type(c.info) == "table" and c.info.kind == "app" then
      local transport = type(c.principal) == "table" and c.principal.transport or ""
      if local_label and c.info.label == local_label
        and (not local_platform or c.info.platform == local_platform) then
        return c.client_id
      end
      if transport ~= "unix" then
        non_unix_apps = non_unix_apps + 1
        fallback = c.client_id
      end
    end
  end
  if non_unix_apps == 1 then
    return fallback
  end
  return nil
end

local function select_session_window(ctx, session_id, window_id)
  if not (ctx and session_id and session_id ~= "") then return end
  local srv = remote_server(ctx)
  if not srv then
    if ctx.client_id then
      local sel = { session_id = session_id }
      if window_id then sel.window_id = window_id end
      rex.client.queue("session.select", sel)
    end
    return
  end

  -- Cross-host remote session: never call local rex.client.queue("session.select", ...),
  -- which attributes the remote session_id to the local server and triggers
  -- "Action failed: Go to Session could not be completed. session ... was not found on this server".
  if window_id and window_id ~= "" then
    pcall(srv.call, "session.focus_window", {
      session_id = session_id,
      window_id = window_id,
    })
  end

  -- Already viewing this remote session: focus_window / new_window(focus=true) is enough.
  if ctx.session_id == session_id then
    return
  end

  -- Cross-session jump or newly created session on the remote host: ask the remote server
  -- to run session.select on our matching desktop app client connection.
  local remote_cid = find_remote_app_client_id(ctx, srv)
  if remote_cid then
    local sel = { session_id = session_id }
    if window_id and window_id ~= "" then sel.window_id = window_id end
    pcall(srv.call, "client.perform", {
      client_id = remote_cid,
      action = "session.select",
      args = sel,
      origin = "lua",
      timeout_ms = 2000,
    })
  end
end

function M.setup(opts)
  local cfg = {}
  for k, v in pairs(defaults) do cfg[k] = v end
  if type(opts) == "table" then
    for k, v in pairs(opts) do cfg[k] = v end
  end

  local S = make_strings(detect_zh(cfg.lang))

  local function log_wt(msg, level)
    server_log(level or "info", msg)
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
    log_wt("ERROR: " .. tostring(title) .. " | " .. tostring(detail), "warn")
    show_notice(title, detail)
  end

  local function run_json(argv, timeout_sec)
    local exec_opts = { timeout = timeout_sec or 30 }
    local lp = get_login_path()
    if lp then
      exec_opts.env = { PATH = lp }
    end
    local res, err = rex.exec(argv, exec_opts)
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

  local function exec_local_op(op, params)
    params = params or {}
    local cli = resolve_cli()
    local argv
    local timeout_sec = 20

    if op == "bases" then
      argv = { cli, "bases", "--repo", params.repo or HOME, "--json" }
    elseif op == "list" then
      argv = { cli, "list", "--repo", params.repo or HOME, "--json" }
    elseif op == "inspect" then
      argv = { cli, "inspect", "--repo", params.repo or HOME, "--json" }
      timeout_sec = 15
    elseif op == "new" then
      argv = {
        cli, "new",
        "--repo", params.repo or HOME,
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
      local name = params.name
      local base_ref = params.base
      if name and name ~= "" then
        table.insert(argv, name)
        if base_ref and base_ref ~= "" then table.insert(argv, base_ref) end
      else
        table.insert(argv, "--auto")
        if base_ref and base_ref ~= "" then table.insert(argv, base_ref) end
      end
      timeout_sec = 90
    elseif op == "remove" then
      argv = { cli, "remove", "--fast", "--json" }
      if params.force then table.insert(argv, "--force") end
      if params.delete_branch then table.insert(argv, "--delete-branch") end
      table.insert(argv, params.path or params.repo or HOME)
      timeout_sec = 15
    elseif op == "prune" then
      argv = { cli, "prune", "--repo", params.repo or HOME, "--worktree-root", cfg.worktree_root, "--json" }
    else
      return nil, "unsupported worktree_exec op: " .. tostring(op), nil
    end

    local data, err = run_json(argv, timeout_sec)
    if not data then return nil, err, nil end
    return data, nil, cfg.open_command
  end

  local function run_wt_op(ctx, op, params)
    local srv = remote_server(ctx)
    if not srv then
      if op == "close_window" then
        local ok, cerr = close_window_local(params and params.session_id, params and params.window_id, params and params.undoable)
        if not ok then return nil, cerr, nil end
        return { closed = true }, nil, nil
      end
      return exec_local_op(op, params)
    end
    local rpc_args = { op = op }
    if type(params) == "table" then
      for _, k in ipairs({ "repo", "path", "base", "name", "force", "delete_branch", "session_id", "window_id", "undoable" }) do
        if params[k] ~= nil then rpc_args[k] = params[k] end
      end
    end
    local resp, err = srv.call("client.action", {
      action = "worktree_exec",
      args = rpc_args,
      origin = "api",
    })
    if not resp then
      local msg = tostring(err or S.unknown_err)
      if msg:find("not_found") or msg:find("defines no action") then
        return nil, S.remote_missing(ctx.server) .. " — " .. S.remote_missing_hint, nil
      end
      return nil, S.remote_err(ctx.server) .. ": " .. msg, nil
    end
    local res = type(resp) == "table" and resp.result or nil
    if type(res) ~= "table" then
      return nil, S.remote_err(ctx.server) .. ": empty response", nil
    end
    if not res.ok then
      return nil, tostring(res.error or S.unknown_err), nil
    end
    return res.data, nil, res.open_command
  end

  local function close_target_window(ctx, session_id, win_id, undoable)
    local sid = (session_id and session_id ~= "") and session_id or (ctx and ctx.session_id or "")
    local srv = remote_server(ctx)
    if not srv then
      local ok, cerr = close_window_local(sid, win_id, undoable)
      log_wt("CLOSE_WIN local sid=" .. tostring(sid) .. " wid=" .. tostring(win_id) .. " ok=" .. tostring(ok) .. (cerr and (" err=" .. cerr) or ""))
      return ok, cerr
    end

    if sid ~= "" then
      local req = { session_id = sid }
      if win_id and win_id ~= "" then req.window_id = win_id end
      if undoable then req.undoable = true end
      local ok, res, err = pcall(srv.call, "session.close_window", req)
      if ok and res ~= nil then
        log_wt("CLOSE_WIN remote_rpc sid=" .. tostring(sid) .. " wid=" .. tostring(win_id) .. " ok=true")
        return true, nil
      end
      local primary_err = not ok and tostring(res) or tostring(err or "nil")
      -- Fallback: ask the remote host's own Rex Server to close the window directly via worktree_exec.
      local fb, fberr = run_wt_op(ctx, "close_window", {
        session_id = sid,
        window_id = (win_id and win_id ~= "") and win_id or nil,
        undoable = undoable == true,
      })
      if fb then
        log_wt("CLOSE_WIN remote_fallback sid=" .. tostring(sid) .. " wid=" .. tostring(win_id) .. " ok=true primary_err=" .. primary_err)
        return true, nil
      end
      log_wt("CLOSE_WIN remote_failed sid=" .. tostring(sid) .. " wid=" .. tostring(win_id) .. " primary_err=" .. primary_err .. " fallback_err=" .. tostring(fberr))
      return false, tostring(fberr or primary_err)
    end
    log_wt("CLOSE_WIN skipped missing session_id wid=" .. tostring(win_id))
    return false, "missing session_id"
  end

  local function collect_worktree_windows(ctx, wt_root, repo_name, primary_sid, primary_wid)
    local others = {}
    local seen = {}
    local primary_key = (primary_sid and primary_wid) and (primary_sid .. "|" .. primary_wid) or nil

    local scan_sids = {}
    local seen_sids = {}
    local function add_sid(sid)
      if sid and sid ~= "" and not seen_sids[sid] then
        seen_sids[sid] = true
        table.insert(scan_sids, sid)
      end
    end
    add_sid(primary_sid)
    if repo_name and repo_name ~= "" then
      add_sid(find_project_session(ctx, repo_name))
    end

    for _, sid in ipairs(scan_sids) do
      local tabs = map_open_tabs_by_path(ctx, sid)
      for _, t in ipairs(tabs) do
        if tab_matches_worktree(t, wt_root) then
          local key = sid .. "|" .. t.window_id
          if key ~= primary_key and not seen[key] then
            seen[key] = true
            table.insert(others, { session_id = sid, window_id = t.window_id })
          end
        end
      end
    end

    -- Close sibling tabs in the same worktree first, and the triggering tab last.
    if primary_sid and primary_sid ~= "" then
      if primary_wid and primary_wid ~= "" then
        table.insert(others, { session_id = primary_sid, window_id = primary_wid })
      elseif #others == 0 then
        table.insert(others, { session_id = primary_sid, window_id = nil })
      end
    end
    return others
  end

  -- Internal fast non-interactive RPC endpoint invoked when a remote Rex desktop client
  -- manages worktrees on this host (keeps rex.ui.pick on the caller with zero 10s RPC timeout).
  rex.action{
    name = "worktree_exec",
    title = "Worktree: Remote CLI Helper",
    description = "Internal non-interactive rex-wt helper used when a remote Rex client manages worktrees on this host.",
    args = {
      op = "string",
      repo = "string?",
      path = "string?",
      base = "string?",
      name = "string?",
      force = "boolean?",
      delete_branch = "boolean?",
      session_id = "string?",
      window_id = "string?",
      undoable = "boolean?",
    },
    run = function(_ctx, args)
      if type(args) ~= "table" or type(args.op) ~= "string" then
        return { ok = false, error = "missing op" }
      end
      if args.op == "close_window" then
        local ok, cerr = close_window_local(args.session_id, args.window_id, args.undoable == true)
        if not ok then
          return { ok = false, error = tostring(cerr or S.unknown_err) }
        end
        return { ok = true, data = { closed = true } }
      end
      local data, err, open_cmd = exec_local_op(args.op, args)
      if not data then
        return { ok = false, error = tostring(err or S.unknown_err) }
      end
      local out = { ok = true, data = data }
      if type(open_cmd) == "table" and #open_cmd > 0 then
        out.open_command = open_cmd
      end
      return out
    end,
  }

  local function open_or_focus_tab(ctx, project_label, tab_label, wt_path, open_cmd)
    local target_sid = find_project_session(ctx, project_label)
    if target_sid then
      local open_tabs = map_open_tabs_by_path(ctx, target_sid)
      for _, t in ipairs(open_tabs) do
        if tab_matches_worktree(t, wt_path) then
          select_session_window(ctx, target_sid, t.window_id)
          return target_sid, t.window_id, true
        end
      end
    end

    local block_opts = { cwd = wt_path }
    local cmd_to_run = open_cmd
    if cmd_to_run == nil and not remote_server(ctx) then
      cmd_to_run = cfg.open_command
    end
    if type(cmd_to_run) == "table" and #cmd_to_run > 0 then
      block_opts.command = cmd_to_run
    end
    local tab_layout = rex.layout.block{
      flavor = SHELL_FLAVOR,
      options = block_opts,
    }

    if target_sid then
      local win, werr = api_call(ctx, "session.new_window", {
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

    local created, cerr = api_call(ctx, "session.create", {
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
    log_wt("NEW_START server=" .. tostring(ctx and ctx.server or "local") .. " cwd=" .. tostring(cwd))

    local meta, meta_err = run_wt_op(ctx, "bases", { repo = cwd })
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

    local name = args and args.name or nil
    local info, create_err, open_cmd = run_wt_op(ctx, "new", {
      repo = cwd,
      base = base_ref,
      name = (name and name ~= "") and name or nil,
    })
    if not info or not info.wt_path then
      show_err(S.create_err_title, create_err or S.parse_create_err)
      return nil
    end

    local project_label = info.session_label or info.repo_name
    local tab_label = info.window_label or info.slug
    local sid, wid = open_or_focus_tab(ctx, project_label, tab_label, info.wt_path, open_cmd)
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
      log_wt("CLOSE_START server=" .. tostring(ctx and ctx.server or "local") .. " cwd=" .. tostring(cwd))

      local info, insp_err = run_wt_op(ctx, "inspect", { repo = cwd })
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
        close_target_window(ctx, ctx and ctx.session_id, win_id, true)
        return { action = "close_tab_only", window_id = win_id }
      end

      -- Collect ALL tabs open in this worktree BEFORE remove renames the folder to .deleting-*
      local windows_to_close = collect_worktree_windows(ctx, info.wt_root, info.repo_name, ctx and ctx.session_id, win_id)

      local rm_out, rm_err = run_wt_op(ctx, "remove", {
        path = info.wt_root,
        force = (choice == "force_delete_wt" or choice == "force_delete_all"),
        delete_branch = (choice == "delete_all" or choice == "force_delete_all"),
      })
      if not rm_out then
        show_err(S.remove_err, rm_err)
        return nil
      end

      log_wt("CLOSE_OK wt=" .. tostring(info.wt_root) .. " choice=" .. tostring(choice) .. " tabs=" .. tostring(#windows_to_close))
      local closed_ids = {}
      for _, target in ipairs(windows_to_close) do
        close_target_window(ctx, target.session_id, target.window_id, false)
        if target.window_id then table.insert(closed_ids, target.window_id) end
      end
      return {
        action = choice,
        wt_root = info.wt_root,
        branch = info.branch,
        window_id = win_id,
        closed_window_ids = closed_ids,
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
      local data, err, open_cmd = run_wt_op(ctx, "list", { repo = cwd })
      if not data or type(data.worktrees) ~= "table" then
        show_err(S.switch_err, err)
        return nil
      end

      local repo_name = data.repo_name or "repo"
      local project_sid = find_project_session(ctx, repo_name)
      local open_tabs = map_open_tabs_by_path(ctx, project_sid)

      local items = {}
      local by_path = {}
      for _, w in ipairs(data.worktrees) do
        local matched_wid = nil
        for _, t in ipairs(open_tabs) do
          if tab_matches_worktree(t, w.path) then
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
          subtitle = w.short_path or w.path,
          detail = table.concat(badges, " · "),
          icon = w.is_main and "folder" or "branch",
        })
      end

      table.insert(items, { id = "__new__", title = S.new_wt_item, subtitle = S.new_wt_sub, icon = "plus" })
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
        local pr, perr = run_wt_op(ctx, "prune", { repo = cwd })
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
      local sid, wid = open_or_focus_tab(ctx, repo_name, entry.wt.slug, path, open_cmd)
      return { session_id = sid, window_id = wid, path = path, reused = false }
    end,
  }

  if cfg.new_key then rex.bind(cfg.new_key, "worktree_new") end
  if cfg.close_key then rex.bind(cfg.close_key, "worktree_close") end
  if cfg.switch_key then rex.bind(cfg.switch_key, "worktree_switch") end
end

return M
