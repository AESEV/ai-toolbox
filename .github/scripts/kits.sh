#!/usr/bin/env bash
# Works out which kits to build or release. Run from the repository root.
#
#   kits.sh changed <base> <head>   JSON list of kits to build for these changes
#   kits.sh plan                    JSON list of {kit, version} to release
#   kits.sh notes <kit> <version>   changelog of a release, as Markdown
set -euo pipefail

first_version=0.1.0

# Print all kits, one per line. Fail unless cog.toml lists exactly these.
list_kits() {
  python3 - <<'PY'
import pathlib, sys, tomllib

root = pathlib.Path("sbx/kits")
folders = {p.name: p.as_posix() for p in root.iterdir() if p.is_dir()}
config = tomllib.loads(pathlib.Path("cog.toml").read_text())
packages = {k: v["path"] for k, v in config["monorepo"]["packages"].items()}
if folders != packages:
    sys.exit(f"cog.toml does not match sbx/kits:\n  folders:  {folders}\n  cog.toml: {packages}")
for name in folders:
    if not (root / name / f"{name}.yaml").is_file():
        sys.exit(f"missing descriptor {root / name / name}.yaml")
print(*sorted(folders), sep="\n")
PY
}

to_json() { jq -Rnc '[inputs | select(. != "")]'; }

changed() {
  local base=$1 head=$2 kits files kit
  kits=$(list_kits)
  # No usable base, such as on the first push of a branch: build everything
  if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    to_json <<<"$kits"
    return
  fi
  files=$(git diff --name-only "$base...$head")
  if grep -qE '^(\.github/|cog\.toml$)' <<<"$files"; then
    to_json <<<"$kits"
    return
  fi
  for kit in $kits; do
    if grep -q "^sbx/kits/$kit/" <<<"$files"; then echo "$kit"; fi
  done | to_json
}

plan() {
  local kits bumps kit version latest
  kits=$(list_kits)
  # Prints one <kit>/<version> line per kit with fix, feat or breaking commits
  bumps=$(cog bump --auto --dry-run)
  for kit in $kits; do
    latest=$(git for-each-ref --merged HEAD --sort=-v:refname --count=1 \
      --format='%(refname:short)' "refs/tags/$kit/*")
    if [[ -z $latest ]]; then
      version=$first_version
      # Their 0.1.0 was withdrawn. The release was immutable, so GitHub doesn't
      # accept that tag again. Has no effect once they have a new tag.
      case $kit in
        claude-no-attribution | devenv | network-allow) version=0.1.1 ;;
      esac
    elif [[ -z $(git rev-list -n 1 "$latest..HEAD" -- "sbx/kits/$kit") ]]; then
      # Cocogitto would release the same commits again if the tag is on HEAD
      continue
    else
      version=$(sed -n "s|^$kit/||p" <<<"$bumps")
      [[ -n $version ]] || continue
    fi
    if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      echo "unexpected version for $kit: $version" >&2
      return 1
    fi
    # Happens when an old run is repeated after a newer release
    if git rev-parse -q --verify "refs/tags/$kit/$version" >/dev/null; then
      echo "$kit/$version is already released; start a new run on main" >&2
      return 1
    fi
    jq -nc --arg kit "$kit" --arg version "$version" '{kit: $kit, version: $version}'
  done | jq -sc .
}

# `cog changelog` mixes the kits in a monorepo. `cog bump` separates them, so
# do the bump in a throwaway clone and take the changelog from there.
notes() {
  local kit=$1 version=$2 text
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  git clone -q --branch main . "$tmp/repo"
  git -C "$tmp/repo" config user.name release
  git -C "$tmp/repo" config user.email release@localhost
  (cd "$tmp/repo" && cog bump --package "$kit" --version "$version") >&2
  # Only the section of this version, without its heading
  text=$(awk -v heading="## $kit/$version " '
    index($0, heading) == 1 { on = 1; next }
    on && /^- - -$/ { exit }
    on' "$tmp/repo/sbx/kits/$kit/CHANGELOG.md")
  # GitHub drops the styling of this label, which would glue it to the text
  sed -E 's|<span style="[^"]*">BREAKING</span>|**BREAKING:** |' <<<"${text:-No changes listed.}"
}

case "${1:-}" in
  changed) changed "${2:?base}" "${3:?head}" ;;
  plan) plan ;;
  notes) notes "${2:?kit}" "${3:?version}" ;;
  *) sed -n '2,6s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
