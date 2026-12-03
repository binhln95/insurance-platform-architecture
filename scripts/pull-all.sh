#!/usr/bin/env bash
# Fast-forward pull every cloned platform repository.
#
# Repositories with uncommitted changes, without an upstream branch, or that
# cannot fast-forward are skipped and reported — nothing is merged or rebased.
# This management repository is not pulled by the script; pull it yourself.
#
# Usage: scripts/pull-all.sh

source "$(dirname "$0")/lib/common.sh"

case "${1:-}" in
  -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

log_step "Pulling repositories in $WORKSPACE_DIR"

updated=0; skipped=0; failed=0
while read -r name _type <&3; do
  [ "$name" = "$MANAGEMENT_REPO" ] && continue
  dir="$(repo_dir "$name")"

  if ! is_cloned "$name"; then
    log_skip "$name (not cloned)"
    skipped=$((skipped + 1)); continue
  fi
  if is_dirty "$dir"; then
    log_warn "$name: uncommitted changes, skipped"
    skipped=$((skipped + 1)); continue
  fi
  if ! git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
    log_warn "$name: no upstream branch, skipped"
    skipped=$((skipped + 1)); continue
  fi

  before="$(git -C "$dir" rev-parse HEAD)"
  if git -C "$dir" pull --ff-only --quiet; then
    if [ "$before" = "$(git -C "$dir" rev-parse HEAD)" ]; then
      log_skip "$name (up to date)"
    else
      log_ok "$name (updated)"
      updated=$((updated + 1))
    fi
  else
    log_error "$name: pull failed (diverged from upstream?)"
    failed=$((failed + 1))
  fi
done 3< <(list_repositories)

echo
log_info "Updated: $updated  Skipped: $skipped  Failed: $failed"
[ "$failed" -eq 0 ]
