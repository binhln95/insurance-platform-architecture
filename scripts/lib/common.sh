#!/usr/bin/env bash
# Shared helpers for the platform scripts. Source this file; do not run it.
#
# Compatible with bash 3.2 (macOS default) and needs only POSIX tools
# (awk, sed, tsort) — no yq or other YAML parser.
#
# Environment overrides:
#   WORKSPACE_DIR    Where platform repositories live.
#                    Default: this repository itself. Clones go under it
#                    (e.g. Backend/Services/) and are hidden by .gitignore.
#   GITHUB_ORG       Overrides `organization` from config/repositories.yaml.
#   GIT_REMOTE_BASE  Clone URL prefix. Default: git@<git_host>:<organization>,
#                    both read from config/repositories.yaml.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_DIR="$ROOT_DIR/config"
REPOS_FILE="$CONFIG_DIR/repositories.yaml"
DEPS_FILE="$CONFIG_DIR/dependencies.yaml"
VERSIONS_FILE="$CONFIG_DIR/versions.yaml"
WORKSPACE_DIR="${WORKSPACE_DIR:-$ROOT_DIR}"

ORG_PLACEHOLDER="YOUR_GITHUB_ORG"
ALLOWED_TYPES="management infrastructure contracts service gateway frontend observability"

# --- output ------------------------------------------------------------------

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'; C_RESET=$'\033[0m'
else
  C_RED=""; C_GREEN=""; C_YELLOW=""; C_BOLD=""; C_DIM=""; C_RESET=""
fi

log_info()  { printf '%s\n' "$*"; }
log_step()  { printf '%s==>%s %s\n' "$C_BOLD" "$C_RESET" "$*"; }
log_ok()    { printf '%s✔%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
log_skip()  { printf '%s-%s %s\n' "$C_DIM" "$C_RESET" "$*"; }
log_warn()  { printf '%s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
log_error() { printf '%s✘%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
die()       { log_error "$*"; exit 1; }

require_file() { [ -f "$1" ] || die "Missing file: ${1#"$ROOT_DIR"/}"; }

# --- config readers ----------------------------------------------------------

# Prints a top-level scalar from repositories.yaml (empty if absent).
repos_setting() {
  require_file "$REPOS_FILE"
  awk -v k="$1" '$0 ~ "^" k ":" {
      sub("^" k ":[ \t]*", ""); sub(/[ \t]*#.*$/, "")
      gsub(/["\047]/, ""); gsub(/[ \t]+$/, ""); print; exit
    }' "$REPOS_FILE"
}

# Prints the GitHub organization (GITHUB_ORG wins over the config file).
get_organization() { local org; org="$(repos_setting organization)"; printf '%s\n' "${GITHUB_ORG:-$org}"; }

# Prints the SSH host for clone URLs (default github.com).
get_git_host() { local host; host="$(repos_setting git_host)"; printf '%s\n' "${host:-github.com}"; }

# Prints one "<name> <type>" line per repository, in file order.
list_repositories() {
  require_file "$REPOS_FILE"
  awk '
    function clean(s) { sub(/#.*/, "", s); gsub(/["\047]/, "", s); gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    function flush() { if (name != "") print name, (type == "" ? "unknown" : type); name = ""; type = "" }
    /^[ \t]*#/ { next }
    /^[ \t]*-[ \t]*name:/ { flush(); s = $0; sub(/^[ \t]*-[ \t]*name:/, "", s); name = clean(s); next }
    /^[ \t]+type:/ && name != "" { s = $0; sub(/^[ \t]+type:/, "", s); type = clean(s); next }
    END { flush() }
  ' "$REPOS_FILE"
}

# Prints repository names only.
list_repository_names() { list_repositories | awk '{ print $1 }'; }

# Prints the type of one repository (empty if unknown).
repository_type() { list_repositories | awk -v n="$1" '$1 == n { print $2; exit }'; }

# Prints one "<repository> <dependency>" line per declared dependency.
list_dependencies() {
  require_file "$DEPS_FILE"
  awk '
    function clean(s) { sub(/#.*/, "", s); gsub(/["\047]/, "", s); gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    /^[ \t]*#/ || /^[ \t]*$/ { next }
    /^dependencies:/ { in_deps = 1; next }
    /^[^ \t]/ { in_deps = 0; next }
    in_deps && /^[ \t]+[^ \t-][^:]*:[ \t]*(#.*)?$/ { s = $0; sub(/:[ \t]*(#.*)?$/, "", s); repo = clean(s); next }
    in_deps && /^[ \t]+-/ && repo != "" { s = $0; sub(/^[ \t]+-[ \t]*/, "", s); s = clean(s); if (s != "") print repo, s }
  ' "$DEPS_FILE"
}

# Prints all repositories, dependencies before dependents.
# Writes tsort's cycle report to stderr if the graph has a cycle.
build_order() {
  {
    list_repository_names | awk '{ print $1, $1 }'   # include repos without dependencies
    list_dependencies | awk '{ print $2, $1 }'       # "dependency dependent"
  } | tsort
}

# --- repository locations ----------------------------------------------------

# This checkout: the repository with `type: management` in repositories.yaml.
MANAGEMENT_REPO="$(list_repositories | awk '$2 == "management" { print $1; exit }')"

# Prints one "<type> <folder>" line per entry in the `paths:` section.
list_type_paths() {
  require_file "$REPOS_FILE"
  awk '
    /^[ \t]*#/ || /^[ \t]*$/ { next }
    /^[^ \t]/ { in_paths = ($0 ~ /^paths:/); next }
    in_paths && /^[ \t]+[^ \t:]+:/ {
      k = $0; sub(/^[ \t]+/, "", k); sub(/:.*/, "", k)
      v = $0; sub(/^[^:]*:[ \t]*/, "", v); sub(/[ \t]*#.*$/, "", v)
      gsub(/["\047]/, "", v); gsub(/[ \t]+$/, "", v); sub(/\/+$/, "", v)
      print k, v
    }
  ' "$REPOS_FILE"
}

# Folder (relative to WORKSPACE_DIR) for a repository type; empty = workspace root.
type_path() { list_type_paths | awk -v t="$1" '$1 == t { print $2; exit }'; }

# Local path of a repository. The management repository is this checkout,
# whatever its folder is called; others follow the `paths:` mapping.
repo_dir() {
  if [ "$1" = "$MANAGEMENT_REPO" ]; then
    printf '%s\n' "$ROOT_DIR"
    return
  fi
  local sub
  sub="$(type_path "$(repository_type "$1")")"
  if [ -n "$sub" ]; then
    printf '%s/%s/%s\n' "$WORKSPACE_DIR" "$sub" "$1"
  else
    printf '%s/%s\n' "$WORKSPACE_DIR" "$1"
  fi
}

is_cloned() { [ -d "$(repo_dir "$1")/.git" ]; }

remote_url() {
  local base="${GIT_REMOTE_BASE:-git@$(get_git_host):$(get_organization)}"
  printf '%s/%s.git\n' "${base%/}" "$1"
}

# True if the working tree has uncommitted or untracked changes.
is_dirty() { [ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]; }

# Padding helper for aligned table output.
pad() { printf "%-${2}s" "$1"; }
