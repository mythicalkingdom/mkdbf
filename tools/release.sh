#!/bin/sh
# Build everything for a release on this machine and publish it on GitHub:
#   tools/release.sh -n    dry run: run the tests, build the .deb and the Windows installer, publish nothing
#   tools/release.sh       the same, then tag v<VERSION>, push the tag and create the GitHub release with both files
# VERSION is the one in xbase/xbver.inc. Run it from a clean main that has been pushed. Needs what ./build.sh test,
# tools/mkdeb.sh and tools/mkinstaller.sh need (see installer/README.md) and the `gh` command (logged in).
set -e
cd "$(dirname "$0")/.."
DRY=no
[ "$1" = "-n" ] && DRY=yes
VERSION=$(sed -n "s/^ *XBVersion = '\(.*\)';/\1/p" xbase/xbver.inc)
[ -n "$VERSION" ] || { echo "no version in xbase/xbver.inc"; exit 1; }
TAG=v$VERSION
ARCH=$(dpkg --print-architecture)
DEB=build/mkdbf_${VERSION}_${ARCH}.deb
SETUP=installer/Output/mkdbf-${VERSION}-setup.exe

if [ "$DRY" = no ]; then
  command -v gh > /dev/null || { echo "the gh command is needed"; exit 1; }
  [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || { echo "not on main"; exit 1; }
  [ -z "$(git status --porcelain)" ] || { echo "uncommitted changes: commit them first"; exit 1; }
  git fetch -q origin main --tags
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "main is not the same as origin/main: push (or pull) first"; exit 1; }
  if git rev-parse -q --verify "refs/tags/$TAG" > /dev/null; then echo "tag $TAG exists: bump XBVersion in xbase/xbver.inc"; exit 1; fi
fi

echo "== version $VERSION ($TAG)"
./build.sh test > /dev/null
rm -f "$DEB" "$SETUP"
tools/mkdeb.sh > /dev/null
tools/mkinstaller.sh > /dev/null
[ -f "$DEB" ] || { echo "missing $DEB"; exit 1; }
[ -f "$SETUP" ] || { echo "missing $SETUP"; exit 1; }
ls -l "$DEB" "$SETUP"

if [ "$DRY" = yes ]; then echo "dry run: nothing published"; exit 0; fi
git tag -a "$TAG" -m "mkdbf $VERSION"
git push origin "$TAG"
gh release create "$TAG" "$DEB" "$SETUP" --title "$TAG" --generate-notes
echo "published $TAG"
