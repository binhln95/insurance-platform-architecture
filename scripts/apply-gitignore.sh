#!/usr/bin/env bash
# Copy templates/service/.gitignore into every cloned service repository
# (type: service in config/repositories.yaml).
#
# A service without a .gitignore gets the template. One whose .gitignore
# already matches is left alone. One with a different .gitignore is skipped
# and reported, unless --force is given. Nothing is committed.
#
# Usage: scripts/apply-gitignore.sh [--force]

source "$(dirname "$0")/lib/common.sh"

force=false
case "${1:-}" in
  --force) force=true ;;
  -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

TEMPLATE="$ROOT_DIR/templates/service/.gitignore"
require_file "$TEMPLATE"

added=0; updated=0; unchanged=0; skipped=0
while read -r name type <&3; do
  [ "$type" = "service" ] || continue
  dir="$(repo_dir "$name")"
  target="$dir/.gitignore"

  if ! is_cloned "$name"; then
    log_skip "$name (not cloned)"
    skipped=$((skipped + 1))
  elif [ ! -f "$target" ]; then
    cp "$TEMPLATE" "$target"
    log_ok "$name (added)"
    added=$((added + 1))
  elif cmp -s "$TEMPLATE" "$target"; then
    log_skip "$name (up to date)"
    unchanged=$((unchanged + 1))
  elif [ "$force" = true ]; then
    cp "$TEMPLATE" "$target"
    log_ok "$name (replaced)"
    updated=$((updated + 1))
  else
    log_warn "$name: has a different .gitignore, skipped (use --force to replace)"
    skipped=$((skipped + 1))
  fi
done 3< <(list_repositories)

echo
log_info "Added: $added  Replaced: $updated  Up to date: $unchanged  Skipped: $skipped"
