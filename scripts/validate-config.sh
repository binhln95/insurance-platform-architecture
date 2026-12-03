#!/usr/bin/env bash
# Validate config/*.yaml: repository names and types, dependency references,
# dependency cycles and required version keys.
#
# Usage: scripts/validate-config.sh [--strict]
#   --strict   Treat warnings (e.g. placeholder organization) as errors.

source "$(dirname "$0")/lib/common.sh"

strict=false
case "${1:-}" in
  --strict) strict=true ;;
  "") ;;
  -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) die "Unknown option: $1" ;;
esac

errors=0
warnings=0
err()  { log_error "$*"; errors=$((errors + 1)); }
warn() { log_warn "$*"; warnings=$((warnings + 1)); }

for f in "$REPOS_FILE" "$DEPS_FILE" "$VERSIONS_FILE"; do
  [ -f "$f" ] || err "Missing file: ${f#"$ROOT_DIR"/}"
done
[ "$errors" -eq 0 ] || exit 1

# --- repositories.yaml -------------------------------------------------------
log_step "Checking config/repositories.yaml"

org="$(get_organization)"
if [ -z "$org" ]; then
  err "organization is not set"
elif [ "$org" = "$ORG_PLACEHOLDER" ]; then
  warn "organization is still the placeholder '$ORG_PLACEHOLDER' (set it, or export GITHUB_ORG)"
fi

repos="$(list_repositories)"
names="$(printf '%s\n' "$repos" | awk 'NF { print $1 }')"

[ -n "$names" ] || err "No repositories defined"

while read -r name type; do
  [ -n "$name" ] || continue
  if ! printf '%s\n' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$'; then
    err "Invalid repository name '$name' (use lowercase kebab-case)"
  fi
  case " $ALLOWED_TYPES " in
    *" $type "*) ;;
    *) err "Repository '$name' has invalid type '$type' (allowed: $ALLOWED_TYPES)" ;;
  esac
done <<EOF
$repos
EOF

dupes="$(printf '%s\n' "$names" | sort | uniq -d)"
for d in $dupes; do err "Duplicate repository: $d"; done

mgmt_count="$(printf '%s\n' "$repos" | awk '$2 == "management"' | grep -c . || true)"
[ "$mgmt_count" -eq 1 ] \
  || err "Exactly one repository must have type 'management' (found $mgmt_count)"

while read -r ptype ppath; do
  [ -n "$ptype" ] || continue
  case " $ALLOWED_TYPES " in
    *" $ptype "*) ;;
    *) err "paths: unknown repository type '$ptype'" ;;
  esac
  [ "$ptype" != "management" ] || warn "paths: 'management' is ignored (this checkout is never moved)"
  case "$ppath" in
    "") err "paths: empty folder for type '$ptype'" ;;
    /*|..|../*|*/..|*/../*) err "paths: '$ppath' must be relative to the workspace and must not contain '..'" ;;
  esac
done <<EOF
$(list_type_paths)
EOF

log_info "  $(printf '%s\n' "$names" | grep -c .) repositories"

# --- dependencies.yaml -------------------------------------------------------
log_step "Checking config/dependencies.yaml"

deps="$(list_dependencies)"
while read -r repo dep; do
  [ -n "$repo" ] || continue
  printf '%s\n' "$names" | grep -qxF "$repo" || err "Unknown repository '$repo' in dependencies.yaml"
  printf '%s\n' "$names" | grep -qxF "$dep"  || err "'$repo' depends on unknown repository '$dep'"
  [ "$repo" != "$dep" ] || err "'$repo' depends on itself"
done <<EOF
$deps
EOF

dupe_edges="$(printf '%s\n' "$deps" | awk 'NF' | sort | uniq -d)"
if [ -n "$dupe_edges" ]; then
  while read -r repo dep; do warn "Duplicate dependency: $repo -> $dep"; done <<EOF
$dupe_edges
EOF
fi

cycle_report="$(build_order 2>&1 >/dev/null || true)"
if [ -n "$cycle_report" ]; then
  err "Dependency cycle detected:"
  printf '%s\n' "$cycle_report" | sed 's/^/    /' >&2
fi

log_info "  $(printf '%s\n' "$deps" | grep -c .) dependency edges"

# --- versions.yaml -----------------------------------------------------------
log_step "Checking config/versions.yaml"

# section:key pairs that must be present.
required="runtime:dotnet infrastructure:language infrastructure:framework graphql:federation graphql:gateway messaging:broker messaging:consumer"
for pair in $required; do
  section="${pair%%:*}"; key="${pair#*:}"
  value="$(awk -v s="$section" -v k="$key" '
      /^[^ \t#]/ { cur = $0; sub(/:.*/, "", cur); next }
      cur == s && $0 ~ "^[ \t]+" k ":" { v = $0; sub(/^[^:]*:[ \t]*/, "", v); sub(/[ \t]*#.*$/, "", v); gsub(/["\047]/, "", v); print v; exit }
    ' "$VERSIONS_FILE")"
  [ -n "$value" ] || err "Missing or empty '$section.$key'"
done

# --- result ------------------------------------------------------------------
echo
if [ "$errors" -gt 0 ]; then
  log_error "Validation failed: $errors error(s), $warnings warning(s)"
  exit 1
elif [ "$warnings" -gt 0 ] && [ "$strict" = true ]; then
  log_error "Validation failed in strict mode: $warnings warning(s)"
  exit 1
elif [ "$warnings" -gt 0 ]; then
  log_ok "Configuration valid with $warnings warning(s)"
else
  log_ok "Configuration valid"
fi
