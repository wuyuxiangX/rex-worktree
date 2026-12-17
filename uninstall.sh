#!/bin/sh
set -eu

config_file="${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}"
config="$(dirname "$config_file")"
bindir="${PREFIX:-$HOME/.local}/bin"

rm -f "$bindir/rex-wt"
rm -rf "$config/rex-worktree"

if [ -f "$config_file" ] && grep -Eqs "require[[:space:]]*\(?[\"']rex-worktree[\"']" "$config_file"; then
  backup="$(mktemp)"
  cp "$config_file" "$backup"
  awk '
    BEGIN { skip = 0; depth = 0 }
    {
      if (!skip && $0 ~ /require[[:space:]]*\(?["'\'']rex-worktree["'\'']/) {
        line = $0
        opens = gsub(/\{/, "{", line)
        closes = gsub(/\}/, "}", line)
        if (opens > closes) {
          skip = 1
          depth = opens - closes
        }
        next
      }
      if (skip) {
        line = $0
        opens = gsub(/\{/, "{", line)
        closes = gsub(/\}/, "}", line)
        depth += opens - closes
        if (depth <= 0) skip = 0
        next
      }
      print
    }
  ' "$backup" > "$config_file"
  if command -v rex >/dev/null 2>&1 && rex config check --help >/dev/null 2>&1 && ! rex config check "$config_file" >/dev/null 2>&1; then
    cp "$backup" "$config_file"
    echo "warning: couldn't safely edit $config_file automatically; remove require(\"rex-worktree\") manually." >&2
  fi
  rm -f "$backup"
fi

rex config reload >/dev/null 2>&1 || true
echo "removed rex-worktree (your existing Git worktrees on disk were left untouched)."
