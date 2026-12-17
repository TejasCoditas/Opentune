#!/usr/bin/env bash
# Auto-fills CHANGELOG.md's "## [Unreleased]" section, ordered breaking > features > fixes >
# everything else, from commit subjects since the previous release tag — but only when that
# section is still empty. A person who already wrote something there is left alone.
#
# Usage: gen-changelog-notes.sh [--changelog PATH] [--previous-tag TAG]
set -euo pipefail

changelog="CHANGELOG.md"
previous_tag=""

while [ $# -gt 0 ]; do
  case "$1" in
    --changelog)
      changelog="${2:-}"
      shift 2
      ;;
    --previous-tag)
      previous_tag="${2:-}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--changelog PATH] [--previous-tag TAG]" >&2
      exit 1
      ;;
  esac
done

[ -f "$changelog" ] || exit 0

# Non-empty already (a person curated it, or an earlier run already filled it): leave it alone.
existing="$(awk '/^## \[Unreleased\]/ { found = 1; next } /^## \[/ { found = 0 } found' "$changelog" | tr -d '[:space:]')"
[ -z "$existing" ] || exit 0

range="HEAD"
[ -n "$previous_tag" ] && range="${previous_tag}..HEAD"
subjects="$(git log --no-merges --format='%s' $range | grep -viE '\[skip (release|ci)\]' || true)"
[ -n "$subjects" ] || exit 0

bullets=""
add() { # regex
  local items
  items="$(echo "$subjects" | grep -iE "$1" || true)"
  if [ -n "$items" ]; then
    bullets="${bullets}$(echo "$items" | sed 's/^/- /')"$'\n'
  fi
  return 0
}
add '^[A-Za-z]+(\([^)]*\))?!:|breaking'
add '^(feat|feature|add|new|implement)\b'
add '^(fix|bug|hotfix|patch|revert)\b'
add '^(perf|refactor|improve|update)\b'

[ -n "$bullets" ] || exit 0

tmp="$(mktemp)"
awk -v bullets="$bullets" '
  /^## \[Unreleased\]/ && !done {
    print
    print ""
    printf "%s", bullets
    done = 1
    next
  }
  { print }
' "$changelog" > "$tmp"
mv "$tmp" "$changelog"
