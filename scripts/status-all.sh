#!/usr/bin/env bash
# Show branch, working-tree state and ahead/behind counts for every
# platform repository, including this management repository.
#
# Usage: scripts/status-all.sh [--fetch]
#   --fetch   Run `git fetch` first so ahead/behind counts are current.

source "$(dirname "$0")/lib/common.sh"

fetch=false
case "${1:-}" in
  --fetch) fetch=true ;;
  -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

printf '%s%s %s %s %s%s\n' "$C_BOLD" "$(pad REPOSITORY 36)" "$(pad BRANCH 24)" "$(pad CHANGES 10)" "UPSTREAM" "$C_RESET"

while read -r name _type <&3; do
  dir="$(repo_dir "$name")"

  if ! is_cloned "$name"; then
    printf '%s%s %s%s\n' "$C_DIM" "$(pad "$name" 36)" "not cloned" "$C_RESET"
    continue
  fi

  if [ "$fetch" = true ]; then
    git -C "$dir" fetch --quiet 2>/dev/null || true
  fi

  branch="$(git -C "$dir" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "(detached)")"

  changes="$(git -C "$dir" status --porcelain 2>/dev/null | grep -c . || true)"
  if [ "$changes" -eq 0 ]; then
    changes_col="${C_GREEN}$(pad clean 10)${C_RESET}"
  else
    changes_col="${C_YELLOW}$(pad "$changes" 10)${C_RESET}"
  fi

  if ! git -C "$dir" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    upstream="empty repository"
  elif counts="$(git -C "$dir" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)"; then
    behind="${counts%%[[:space:]]*}"; ahead="${counts##*[[:space:]]}"
    if [ "$ahead" -eq 0 ] && [ "$behind" -eq 0 ]; then
      upstream="in sync"
    else
      upstream="↑$ahead ↓$behind"
    fi
  else
    upstream="no upstream"
  fi

  printf '%s %s %s %s\n' "$(pad "$name" 36)" "$(pad "$branch" 24)" "$changes_col" "$upstream"
done 3< <(list_repositories)
