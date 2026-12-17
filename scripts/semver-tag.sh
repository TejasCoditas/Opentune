#!/usr/bin/env bash
# A language-agnostic semver tag and release-notes flow: given a plain version string, it
# validates the string against semver (X.Y.Z, with an optional pre-release/build suffix), says
# whether "v$version" is already released, and keeps CHANGELOG.md in Keep a Changelog shape by
# turning its "## [Unreleased]" section into the new version's dated section, with a fresh,
# empty Unreleased section left above it.
#
# It knows nothing about any particular language, package manager or build tool: the caller
# works out the version string however its own project does (a Gradle file, package.json, a
# VERSION file, ...) and passes it in with --version. That keeps this script reusable by any
# project's release workflow, not only this one's Android build.
#
# Usage: semver-tag.sh --version X.Y.Z [--changelog PATH] [--github-output]
#
# Prints (or appends to $GITHUB_OUTPUT with --github-output):
#   tag=vX.Y.Z
#   skip=true|false          (true when that tag is already released)
#   notes_file=PATH          (the new version's changelog section, extracted to a temp file;
#                              empty when skip=true or there is no CHANGELOG.md)
set -euo pipefail

usage() {
  echo "Usage: $0 --version X.Y.Z [--changelog PATH] [--github-output]" >&2
  exit 1
}

version=""
changelog="CHANGELOG.md"
github_output=0

while [ $# -gt 0 ]; do
  case "$1" in
    --version)
      version="${2:-}"
      shift 2
      ;;
    --changelog)
      changelog="${2:-}"
      shift 2
      ;;
    --github-output)
      github_output=1
      shift
      ;;
    *)
      usage
      ;;
  esac
done

[ -n "$version" ] || usage

semver_re='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'
if ! [[ "$version" =~ $semver_re ]]; then
  echo "::error::'$version' is not a valid semver version (expected X.Y.Z)." >&2
  exit 1
fi

tag="v$version"

skip=false
if command -v gh > /dev/null 2>&1 && [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]; then
  if gh release view "$tag" > /dev/null 2>&1; then
    skip=true
  fi
elif git rev-parse -q --verify "refs/tags/$tag" > /dev/null 2>&1; then
  skip=true
fi

if [ "$skip" = "true" ]; then
  echo "$tag is already released." >&2
fi

notes_file=""
if [ "$skip" != "true" ] && [ -f "$changelog" ]; then
  notes_file="$(mktemp)"
  today="$(date -u +%Y-%m-%d)"
  tmp_changelog="$(mktemp)"
  awk -v version="$version" -v date="$today" -v notes_file="$notes_file" '
    BEGIN { state = "before" }
    state == "before" && /^## \[Unreleased\]/ {
      print "## [Unreleased]"
      print ""
      print "## [" version "] - " date
      state = "collecting"
      next
    }
    state == "collecting" && /^## \[/ {
      state = "after"
    }
    state == "collecting" {
      print >> notes_file
    }
    { print }
  ' "$changelog" > "$tmp_changelog"
  mv "$tmp_changelog" "$changelog"
  # Trim the leading and trailing blank lines the section's own spacing leaves behind.
  if [ -s "$notes_file" ]; then
    sed -i -e '/./,$!d' "$notes_file"
    tac "$notes_file" | sed -e '/./,$!d' | tac > "$notes_file.trimmed"
    mv "$notes_file.trimmed" "$notes_file"
  fi
fi

if [ "$github_output" = "1" ] && [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "tag=$tag"
    echo "skip=$skip"
    echo "notes_file=$notes_file"
  } >> "$GITHUB_OUTPUT"
else
  echo "tag=$tag"
  echo "skip=$skip"
  echo "notes_file=$notes_file"
fi
