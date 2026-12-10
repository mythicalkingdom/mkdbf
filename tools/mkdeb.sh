#!/bin/sh
# Build a Debian package of xb and xbrowse:  tools/mkdeb.sh   ->  build/mkdbf_<version>_<arch>.deb
# Compiles the two programs natively (Free Pascal), strips them and packs them with the manual pages, the README,
# the licence, a menu entry for xbrowse and a few sample tables.  Needs fpc, fakeroot and dpkg-deb.
set -e
cd "$(dirname "$0")/.."
. tools/mkrtl.sh || exit 1   # MKRTL: the base units (sibling ../mkrtl, the submodule mkrtl, or $MKRTL)
VERSION=$(sed -n "s/^ *XBVersion = '\(.*\)';/\1/p" xbase/xbver.inc)
[ -n "$VERSION" ] || { echo "no version in xbase/xbver.inc"; exit 1; }
ARCH=$(dpkg --print-architecture)
STAGE=build/deb-stage
OUT=build/mkdbf_${VERSION}_${ARCH}.deb
mkdir -p build
fpc -B -O2 -vewn -Fusrc -Fu"$MKRTL/src" -Fi"$MKRTL/src" -Fisrc -Fuxbase -FUbuild -FEbuild xbase/xb.pas > /dev/null
fpc -B -O2 -vewn -Fusrc -Fu"$MKRTL/src" -Fi"$MKRTL/src" -Fisrc -Fuxbase -FUbuild -FEbuild xbase/xbrowse.pas > /dev/null
[ -d "$STAGE" ] && rm -r "$STAGE"
install -d "$STAGE/usr/bin" "$STAGE/usr/share/man/man1" "$STAGE/usr/share/doc/mkdbf/examples" "$STAGE/usr/share/applications" "$STAGE/usr/share/lintian/overrides"
install -m 755 build/xb build/xbrowse "$STAGE/usr/bin/"
strip --strip-unneeded "$STAGE/usr/bin/xb" "$STAGE/usr/bin/xbrowse"
for m in xb xbrowse; do gzip -9n < packaging/$m.1 > "$STAGE/usr/share/man/man1/$m.1.gz"; done
# Free Pascal programs make their system calls themselves: they are static on purpose
echo "mkdbf: statically-linked-binary" > "$STAGE/usr/share/lintian/overrides/mkdbf"
install -m 644 packaging/xbrowse.desktop "$STAGE/usr/share/applications/xbrowse.desktop"
gzip -9n < README.md > "$STAGE/usr/share/doc/mkdbf/README.md.gz"
install -m 644 tests/xbase/emp.dbf tests/xbrowse/dept.dbf tests/xbrowse/notes.dbf tests/xbrowse/notes.dbt \
  tests/xbase/rep1.frm tests/xbase/lab1.lbl "$STAGE/usr/share/doc/mkdbf/examples/"
cat > "$STAGE/usr/share/doc/mkdbf/copyright" <<EOT
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: mkdbf
Source: https://github.com/mythicalkingdom/mkdbf

Files: *
Copyright: 2026 The mkdbf authors
License: GPL-3+
 This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
 Public License as published by the Free Software Foundation, either version 3 of the License, or (at your
 option) any later version.
 .
 On Debian systems the full text of the GNU General Public License version 3 is in
 /usr/share/common-licenses/GPL-3.
EOT
MAINT="${DEBFULLNAME:-mkdbf} <${DEBEMAIL:-noreply@users.noreply.github.com}>"
cat > "$STAGE/usr/share/doc/mkdbf/changelog" <<EOT
mkdbf ($VERSION) unstable; urgency=low

  * Release $VERSION.

 -- $MAINT  $(date -R)
EOT
gzip -9n "$STAGE/usr/share/doc/mkdbf/changelog"
SIZE=$(du -sk "$STAGE" | cut -f1)
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOT
Package: mkdbf
Version: $VERSION
Section: database
Priority: optional
Architecture: $ARCH
Installed-Size: $SIZE
Maintainer: $MAINT
Description: xBase interpreter and text-mode table browser
 xb runs xBase (dBase, Clipper, Harbour style) programs and has a dot prompt.
 xbrowse is a text-mode browser for dBase tables: grid and form views,
 editing, find, sort, filters, related tables, memo editing, reports and
 labels, and export. Both read and write DBF tables with DBT and FPT memos and
 NDX, MDX, CDX, NTX and NSX indexes.
EOT
find "$STAGE" -type d -exec chmod 755 {} +
find "$STAGE/usr/share" -type f -exec chmod 644 {} +
fakeroot dpkg-deb --build --root-owner-group "$STAGE" "$OUT" > /dev/null
rm -r "$STAGE"
echo "$OUT"
dpkg-deb --info "$OUT" | grep -E "Package|Version|Architecture|Depends|Installed"
