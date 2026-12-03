#!/usr/bin/env bash
# Get the latest code of every platform repository into this repository:
# clone the ones that are missing (services go to Backend/Services/), then
# fast-forward pull the rest. All clones are hidden by .gitignore.
#
# Repositories with uncommitted changes, without an upstream branch, or that
# cannot fast-forward are skipped and reported — nothing is merged or rebased.
# This management repository is not pulled by the script; pull it yourself.
#
# Usage: scripts/pull-all.sh

source "$(dirname "$0")/lib/common.sh"

case "${1:-}" in
  -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

# 1. Clone anything not yet present (already-cloned repositories are skipped).
clone_failed=false
"$(dirname "$0")/clone-all.sh" || clone_failed=true
echo

# 2. Fast-forward everything that is cloned.
log_step "Pulling repositories"

updated=0; skipped=0; failed=0
while read -r name _type <&3; do
  [ "$name" = "$MANAGEMENT_REPO" ] && continue
  dir="$(repo_dir "$name")"

  if ! is_cloned "$name"; then
    log_skip "$name (not cloned)"
    skipped=$((skipped + 1)); continue
  fi
  if ! git -C "$dir" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    # Empty remote: nothing to pull yet. Retry once something is pushed.
    if git -C "$dir" fetch --quiet 2>/dev/null && git -C "$dir" rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
      git -C "$dir" merge --ff-only --quiet '@{u}' && log_ok "$name (first commits pulled)" && updated=$((updated + 1)) && continue
    fi
    log_skip "$name (empty repository)"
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
[ "$clone_failed" = false ] || log_warn "Some repositories could not be cloned (see above)"
[ "$failed" -eq 0 ] && [ "$clone_failed" = false ]
