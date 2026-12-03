#!/usr/bin/env bash
# Build every cloned platform repository in dependency order
# (from config/dependencies.yaml).
#
# The build is chosen from the files in each repository:
#   *.sln / *.slnx   ->  dotnet build -c Release
#   package.json     ->  npm ci (or npm install) && npm run build --if-present
# Repositories with neither are skipped. All builds run even if one fails.
#
# Usage: scripts/build-all.sh

source "$(dirname "$0")/lib/common.sh"

case "${1:-}" in
  -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) die "Unknown option: $1" ;;
esac

# Refuse to build on a cyclic graph; validate-config.sh explains the cycle.
order="$(build_order 2>/dev/null)" ; cycle="$(build_order 2>&1 >/dev/null || true)"
[ -z "$cycle" ] || die "Dependency cycle in config/dependencies.yaml; run scripts/validate-config.sh"

build_dotnet() {
  local dir="$1" sln
  command -v dotnet >/dev/null || { log_error "dotnet SDK not found"; return 1; }
  sln="$(find "$dir" -maxdepth 1 \( -name '*.sln' -o -name '*.slnx' \) | sort | head -n 1)"
  dotnet build "$sln" -c Release --nologo
}

build_node() {
  local dir="$1"
  command -v npm >/dev/null || { log_error "npm not found"; return 1; }
  if [ -f "$dir/package-lock.json" ]; then
    (cd "$dir" && npm ci --no-audit --no-fund)
  else
    (cd "$dir" && npm install --no-audit --no-fund)
  fi
  (cd "$dir" && npm run build --if-present)
}

built=0; skipped=0; failed=0; failed_names=""
for name in $order; do
  [ "$name" = "$MANAGEMENT_REPO" ] && continue
  dir="$(repo_dir "$name")"

  if ! is_cloned "$name"; then
    log_skip "$name (not cloned)"
    skipped=$((skipped + 1)); continue
  fi

  if [ -n "$(find "$dir" -maxdepth 1 \( -name '*.sln' -o -name '*.slnx' \) | head -n 1)" ]; then
    kind="dotnet"
  elif [ -f "$dir/package.json" ]; then
    kind="node"
  else
    log_skip "$name (nothing to build)"
    skipped=$((skipped + 1)); continue
  fi

  log_step "Building $name ($kind)"
  if "build_$kind" "$dir"; then
    log_ok "$name"
    built=$((built + 1))
  else
    log_error "$name: build failed"
    failed=$((failed + 1)); failed_names="$failed_names $name"
  fi
done

echo
log_info "Built: $built  Skipped: $skipped  Failed: $failed"
[ "$failed" -eq 0 ] || die "Failed:$failed_names"
