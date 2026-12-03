#!/usr/bin/env bash
# Clone every repository in config/repositories.yaml into $WORKSPACE_DIR
# (default: the parent folder of this repository). Repositories that are
# already cloned are skipped.
#
# Usage: scripts/clone-all.sh
# Env:   WORKSPACE_DIR, GITHUB_ORG, GIT_REMOTE_BASE (see scripts/lib/common.sh)

source "$(dirname "$0")/lib/common.sh"

case "${1:-}" in
  -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

if [ -z "${GIT_REMOTE_BASE:-}" ] && [ "$(get_organization)" = "$ORG_PLACEHOLDER" ]; then
  die "Set 'organization' in config/repositories.yaml, or export GITHUB_ORG or GIT_REMOTE_BASE."
fi

mkdir -p "$WORKSPACE_DIR"
log_step "Cloning into $WORKSPACE_DIR"

cloned=0; skipped=0; failed=0
while read -r name _type <&3; do
  [ "$name" = "$MANAGEMENT_REPO" ] && continue
  dir="$(repo_dir "$name")"

  if is_cloned "$name"; then
    log_skip "$name (already cloned)"
    skipped=$((skipped + 1))
  elif [ -e "$dir" ]; then
    log_warn "$name: $dir exists but is not a git repository"
    failed=$((failed + 1))
  elif mkdir -p "$(dirname "$dir")" && git clone --quiet "$(remote_url "$name")" "$dir"; then
    log_ok "$name"
    cloned=$((cloned + 1))
  else
    log_error "$name: clone failed ($(remote_url "$name"))"
    failed=$((failed + 1))
  fi
done 3< <(list_repositories)

echo
log_info "Cloned: $cloned  Skipped: $skipped  Failed: $failed"
[ "$failed" -eq 0 ]
