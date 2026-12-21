#!/bin/sh
set -eu

repo="${REX_WORKTREE_REPO:-wuyuxiangX/rex-worktree}"
src_dir="${REX_WORKTREE_SRC:-$HOME/.local/share/rex-worktree}"
config_file="${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}"
config="$(dirname "$config_file")"
bindir="${PREFIX:-$HOME/.local}/bin"

fail() { echo "rex-worktree: $*" >&2; exit 1; }

render_lua_init() {
  awk -v bindir="$bindir" '{
    idx = index($0, "@BINDIR@")
    if (idx > 0) {
      print substr($0, 1, idx - 1) bindir substr($0, idx + 8)
    } else {
      print
    }
  }' "$1" > "$2"
}

command -v git >/dev/null 2>&1 || fail "git is required."
command -v python3 >/dev/null 2>&1 || fail "python3 is required."
command -v rex >/dev/null 2>&1 || fail "Rex and its rex command are required: https://www.superlogical.com/rex/docs/installation"

# Detect local source checkout vs. piped one-line remote install (`curl -fsSL ... | sh`).
here=""
if [ -n "${0:-}" ] && [ -f "$0" ]; then
  cand="$(cd "$(dirname "$0")" && pwd -P)"
  [ -f "$cand/bin/rex-wt" ] && [ -f "$cand/lua/init.lua" ] && here="$cand"
fi

if [ -z "$here" ]; then
  if [ -d "$src_dir/.git" ]; then
    echo "updating source in $src_dir"
    (git -C "$src_dir" fetch --depth 1 origin HEAD >/dev/null 2>&1 &&
      git -C "$src_dir" reset --hard FETCH_HEAD >/dev/null 2>&1) ||
      fail "failed to update $src_dir. Check your network connection or remove $src_dir and retry."
  else
    echo "cloning $repo into $src_dir"
    tmp_clone="$(mktemp -d "${TMPDIR:-/tmp}/rex-worktree-clone.XXXXXX")"
    if ! git clone --depth 1 "https://github.com/$repo.git" "$tmp_clone/repo" >/dev/null; then
      rm -rf "$tmp_clone"
      fail "failed to clone https://github.com/$repo. Check your network connection."
    fi
    rm -rf "$src_dir"
    mkdir -p "$(dirname "$src_dir")"
    mv "$tmp_clone/repo" "$src_dir"
    rm -rf "$tmp_clone"
  fi
  here="$src_dir"
fi

mkdir -p "$bindir" "$config/rex-worktree"
cp "$here/bin/rex-wt" "$bindir/rex-wt"
chmod +x "$bindir/rex-wt"
render_lua_init "$here/lua/init.lua" "$config/rex-worktree/init.lua"

if [ "$here" != "$src_dir" ]; then
  mkdir -p "$src_dir"
  cp "$here/uninstall.sh" "$src_dir/uninstall.sh"
  chmod +x "$src_dir/uninstall.sh"
fi

line='require("rex-worktree").setup{}'
mkdir -p "$config"
if ! grep -Eqs "require[[:space:]]*\(?[\"']rex-worktree[\"']" "$config_file" 2>/dev/null; then
  had_cfg=0
  if [ -f "$config_file" ]; then
    had_cfg=1
    cp "$config_file" "$config_file.before-rex-worktree"
  fi
  printf '\n%s\n' "$line" >> "$config_file"
  if rex config check "$config_file" >/dev/null 2>&1 || ! rex config check --help >/dev/null 2>&1; then
    echo "added $line to $config_file"
  else
    if [ "$had_cfg" -eq 1 ]; then
      cp "$config_file.before-rex-worktree" "$config_file"
    else
      rm -f "$config_file"
    fi
    fail "adding $line made $config_file invalid, so rex-worktree restored it. Add it manually, then run: rex config reload"
  fi
fi

rex config reload >/dev/null 2>&1 || echo "warning: rex config reload failed. Check with: rex config check" >&2

echo
"$bindir/rex-wt" doctor || true
echo
echo "rex-worktree is installed!"
echo "  Ctrl+Cmd+N : New Worktree Tab"
echo "  Ctrl+Cmd+W : Safely Close & Remove Current Worktree"
echo "  Ctrl+Cmd+P : Switch / Inspect / Prune Worktrees"
