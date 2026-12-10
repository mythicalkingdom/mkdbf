#!/bin/sh
# Cross-compile xb.exe and xbrowse.exe (64 bit Windows) on Linux and build the Inno Setup installer under wine:
#   tools/mkinstaller.sh   ->  build/win64/xb.exe, build/win64/xbrowse.exe, installer/Output/mkdbf-<version>-setup.exe
# Needs what `./build.sh win` needs (the fpcupdeluxe cross compiler in $FPCUP, default ~/fpcupdeluxe, its win64 RTL,
# mingw-w64 binutils) and wine with Inno Setup 6 or 7 installed in C:\Program Files.
set -e
cd "$(dirname "$0")/.."
. tools/mkrtl.sh || exit 1   # MKRTL: the base units (sibling ../mkrtl, the submodule mkrtl, or $MKRTL)
FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
PPC=$FPCUP/fpc/bin/x86_64-linux/ppcrossx64
[ -x "$PPC" ] || { echo "no cross compiler at $PPC (set FPCUP)"; exit 1; }
[ -d "$FPCUP/fpcsrc/rtl/units/x86_64-win64" ] || { echo "the win64 RTL is not built in $FPCUP"; exit 1; }
command -v x86_64-w64-mingw32-ld > /dev/null || { echo "mingw-w64 binutils missing: apt install binutils-mingw-w64-x86-64"; exit 1; }
command -v wine64 > /dev/null || { echo "wine64 missing"; exit 1; }
ISCC=$(ls -d "$HOME"/.wine/drive_c/Program\ Files/Inno\ Setup*/ISCC.exe 2>/dev/null | tail -1)
[ -n "$ISCC" ] || { echo "Inno Setup not found under wine ($HOME/.wine)"; exit 1; }
VERSION=$(sed -n "s/^ *XBVersion = '\(.*\)';/\1/p" xbase/xbver.inc)
[ -n "$VERSION" ] || { echo "no version in xbase/xbver.inc"; exit 1; }
export WINEDEBUG=-all
BIN=build/win64
mkdir -p "$BIN"
FPC="$PPC -Twin64 -Px86_64 -XPx86_64-w64-mingw32- -Fu$FPCUP/fpcsrc/rtl/units/x86_64-win64 -B -O2 -vewn -Fusrc -Fu"$MKRTL/src" -Fi"$MKRTL/src" -Fisrc -Fuxbase -FU$BIN -FE$BIN"
$FPC xbase/xb.pas > /dev/null
$FPC xbase/xbrowse.pas > /dev/null
x86_64-w64-mingw32-strip --strip-unneeded "$BIN/xb.exe" "$BIN/xbrowse.exe"
[ "$(wine64 "$BIN/xb.exe" --version | tr -d '\r')" = "xb $VERSION" ] || { echo "xb.exe does not run under wine"; exit 1; }
(cd installer && wine64 "$ISCC" /DMyVersion="$VERSION" mkdbf.iss 2>&1 | tail -3)
echo "installer/Output/mkdbf-$VERSION-setup.exe"
