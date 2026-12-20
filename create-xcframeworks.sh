#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE="$ROOT/Nuke"
PATCH="$ROOT/nuke-14.0.1-ios15.patch"
OUTPUT="$ROOT/.build/compat-artifacts"
UPSTREAM="5cc9c4bc99d57b54c9cbf6bbaa284396390e3206"
RELEASE_TAG="${1:-}"

if [[ $# -gt 1 ]]; then
  printf 'Usage: %s [existing-release-tag]\n' "$0" >&2
  exit 1
fi
if [[ "$(git -C "$SOURCE" rev-parse HEAD)" != "$UPSTREAM" ]]; then
  printf 'The patch requires the Nuke 14.0.1 submodule.\n' >&2
  exit 1
fi

if [[ -n "$RELEASE_TAG" ]]; then
  git check-ref-format "refs/tags/$RELEASE_TAG"
  git -C "$ROOT" ls-files --error-unmatch \
    create-xcframeworks.sh project.yml nuke-14.0.1-ios15.patch Nuke >/dev/null
  git -C "$ROOT" diff --quiet --ignore-submodules=dirty HEAD -- \
    create-xcframeworks.sh project.yml nuke-14.0.1-ios15.patch Nuke
  COMMIT="$(git -C "$ROOT" rev-parse HEAD)"
  TAG_COMMIT="$(git -C "$ROOT" rev-parse "refs/tags/$RELEASE_TAG^{commit}")"
  REMOTE_TAG="$(git -C "$ROOT" ls-remote origin "refs/tags/$RELEASE_TAG^{}" | awk '{print $1}')"
  if [[ -z "$REMOTE_TAG" ]]; then
    REMOTE_TAG="$(git -C "$ROOT" ls-remote origin "refs/tags/$RELEASE_TAG" | awk '{print $1}')"
  fi
  if [[ "$TAG_COMMIT" != "$COMMIT" || "$REMOTE_TAG" != "$COMMIT" ]]; then
    printf 'The local and remote release tag must point to the current commit.\n' >&2
    exit 1
  fi
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/nuke-compat.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Nuke" "$OUTPUT"
git -C "$SOURCE" archive "$UPSTREAM" | tar -x -C "$WORK/Nuke"
git -C "$WORK/Nuke" apply --check "$PATCH"
git -C "$WORK/Nuke" apply "$PATCH"
cp "$ROOT/project.yml" "$WORK/project.yml"
xcodegen generate --spec "$WORK/project.yml" --project "$WORK"

FRAMEWORK="Products/Library/Frameworks/Nuke.framework"
for PLATFORM in "iOS" "iOS Simulator" "macOS,variant=Mac Catalyst"; do
  xcodebuild archive \
    -project "$WORK/NukeCompat.xcodeproj" -scheme Nuke \
    -destination "generic/platform=$PLATFORM" \
    -archivePath "$WORK/$PLATFORM.xcarchive" \
    MERGEABLE_LIBRARY=YES SKIP_INSTALL=NO BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
    SUPPORTS_MACCATALYST=YES TARGETED_DEVICE_FAMILY="1,2" \
    DEBUG_INFORMATION_FORMAT=DWARF MACH_O_TYPE=staticlib CODE_SIGNING_ALLOWED=NO
done

xcodebuild -create-xcframework \
  -framework "$WORK/iOS.xcarchive/$FRAMEWORK" \
  -framework "$WORK/iOS Simulator.xcarchive/$FRAMEWORK" \
  -framework "$WORK/macOS,variant=Mac Catalyst.xcarchive/$FRAMEWORK" \
  -output "$WORK/Nuke.xcframework"

PATCH_HASH="$(shasum -a 256 "$PATCH" | awk '{print substr($1, 1, 12)}')"
NAME="nuke-14.0.1-ios15-$PATCH_HASH-$(date +%s).zip"
(cd "$WORK" && zip -qryX "$WORK/$NAME" Nuke.xcframework)
CHECKSUM="$(swift package compute-checksum "$WORK/$NAME")"
mv -n "$WORK/$NAME" "$OUTPUT/$NAME"
if [[ -e "$WORK/$NAME" ]]; then
  printf 'Output already exists: %s\n' "$OUTPUT/$NAME" >&2
  exit 1
fi
printf 'Artifact: %s\nChecksum: %s\n' "$OUTPUT/$NAME" "$CHECKSUM"

if [[ -n "$RELEASE_TAG" ]]; then
  REPO="exception7601/Nuke"
  URL="https://github.com/$REPO/releases/download/$RELEASE_TAG/$NAME"
  ATTRIBUTION='*Posted by Claude (Opus 4.6) on behalf of @exception7601 with approval.*'
  FENCE="$(printf '\140\140\140')"
  printf -v NOTES 'SPM binaryTarget\n\n%sswift\n.binaryTarget(\n    name: "Nuke",\n    url: "%s",\n    checksum: "%s"\n)\n%s\n\n%s' \
    "$FENCE" "$URL" "$CHECKSUM" "$FENCE" "$ATTRIBUTION"
  gh release create "$RELEASE_TAG" "$OUTPUT/$NAME" \
    --repo "$REPO" --title "$RELEASE_TAG" --notes "$NOTES" --verify-tag
  printf '%s\n' "$NOTES"
fi
