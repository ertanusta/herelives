#!/bin/sh
# Publishes a release: tags the version in Sources/CLI/main.swift and uploads the installer to GitHub.
# First raise the version there and commit, then: scripts/release.sh "Release notes"
set -eu
cd "$(dirname "$0")/.."
version=$(sed -n 's/^let version = "\(.*\)"/\1/p' Sources/CLI/main.swift)
tag="v$version"
notes=${1:?"Write the release notes: scripts/release.sh \"What changed\""}
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first."; exit 1; }
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "$tag already exists; raise the version in Sources/CLI/main.swift."; exit 1; }
scripts/test.sh
scripts/build.sh
git tag -a "$tag" -m "Here Lives $version"
git push origin HEAD "$tag"
gh release create "$tag" "dist/HereLives-$version.dmg" --title "Here Lives $version" --notes "$notes"
