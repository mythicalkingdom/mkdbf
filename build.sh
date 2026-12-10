#!/bin/sh
# Build the MKDBF unit and the test tools with Free Pascal.
#   ./build.sh           compile everything into build/
#   ./build.sh test      build, then dump every sample in private-samples/
#                        (read only; checks the files are left unchanged),
#                        then run the NDX index test in private-samples/ndx
#   ./build.sh win       cross-compile everything for 64 bit Windows into build/win64 and run the same
#                        tests under wine (needs ppcrossx64 with the win64 RTL, see FPCUP below, the
#                        mingw-w64 binutils and wine64)
#   ./build.sh clean     remove build/ output
set -e
cd "$(dirname "$0")"
. tools/mkrtl.sh || exit 1   # MKRTL: the base units (sibling ../mkrtl, the submodule mkrtl, or $MKRTL)
mkdir -p build

case "$1" in
  clean)
    rm -f build/* build/win64/*
    exit 0 ;;
esac

# which compiler and where the programs go: the native ones, or the Windows ones run under wine
BIN=build; EXE=; RUN=
FPC="fpc -B -vewn -Fusrc -Fu"$MKRTL/src" -Fi"$MKRTL/src" -Fisrc -Fuxbase -FUbuild -FEbuild"
if [ "$1" = "win" ]; then
  FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
  PPC=$FPCUP/fpc/bin/x86_64-linux/ppcrossx64
  [ -x "$PPC" ] || { echo "no cross compiler at $PPC (set FPCUP)"; exit 1; }
  [ -d "$FPCUP/fpcsrc/rtl/units/x86_64-win64" ] || { echo "the win64 RTL is not built in $FPCUP"; exit 1; }
  command -v x86_64-w64-mingw32-ld >/dev/null || { echo "mingw-w64 binutils missing: apt install binutils-mingw-w64-x86-64"; exit 1; }
  command -v wine64 >/dev/null || { echo "wine64 missing"; exit 1; }
  BIN=build/win64; EXE=.exe; RUN=wine64
  export WINEDEBUG=-all
  mkdir -p "$BIN"
  FPC="$PPC -Twin64 -Px86_64 -XPx86_64-w64-mingw32- -Fu$FPCUP/fpcsrc/rtl/units/x86_64-win64 -Fu$FPCUP/fpcsrc/packages/hash/src -Fu$FPCUP/fpcsrc/packages/fcl-base/src -Fu$FPCUP/fpcsrc/packages/regexpr/src -B -vewn -Fusrc -Fu"$MKRTL/src" -Fi"$MKRTL/src" -Fisrc -Fuxbase -FU$BIN -FE$BIN"
fi

# -B rebuilds every unit, so a stale .ppu can never hide a source change.
$FPC tests/dumpdbf.pas
$FPC tests/testndx.pas
$FPC tests/testmdx.pas
$FPC tests/testdbf.pas
$FPC tests/testcdx.pas
$FPC tests/testntx.pas
$FPC tests/testnsx.pas
$FPC tests/testabs.pas
$FPC tests/testsort.pas
$FPC xbase/xb.pas
$FPC xbase/xbrowse.pas
$FPC tests/testmemo.pas
$FPC tests/dumpcdx.pas

if [ "$1" = "test" ] || [ "$1" = "win" ]; then
  [ -d private-samples ] || { echo "no private-samples/ folder"; exit 1; }
  # dumpdbf opens read only; prove it by checksumming the samples around the run
  before=$(find private-samples -type f -exec md5sum {} + | sort)
  ok=0; bad=0
  for f in $(find private-samples -iname '*.dbf' | sort); do
    if $RUN $BIN/dumpdbf$EXE "$f" 1 >/dev/null 2>&1; then
      ok=$((ok+1)); printf 'ok    %s\n' "$f"
    else
      bad=$((bad+1)); printf 'FAIL  %s  (%s)\n' "$f" "$($RUN $BIN/dumpdbf$EXE "$f" 1 2>&1 | head -1)"
    fi
  done
  echo "$ok opened, $bad rejected"
  if [ -d private-samples/ndx ]; then
    # testndx builds and edits indexes in its working directory, so run it
    # in a scratch folder; 'keep' leaves the indexes it made for ndxcheck.py
    root=$(pwd)
    scratch=$(mktemp -d)
    cp tests/xbase/*.dbf "$scratch"/
    (cd "$scratch" && $RUN "$root"/$BIN/testndx$EXE "$root"/private-samples/ndx keep) || { rm -rf "$scratch"; exit 1; }
    if command -v python3 >/dev/null 2>&1; then
      # real dBase / Alpha Four files: structure only; ours: also half-full rule
      python3 tests/ndxcheck.py private-samples/ndx/*.ndx private-samples/alpha4v2/*.NDX > "$scratch"/ref.txt
      # (the copy of ndx-num with keys added keeps dBase's own under-full node)
      ours=$(ls "$scratch"/testndx_keep_*.ndx | grep -v dbase-copy-ins)
      echo "$ours" | tr '\n' '\0' | xargs -0 python3 tests/ndxcheck.py --minfill > "$scratch"/ours.txt
      python3 tests/ndxcheck.py "$scratch"/testndx_keep_dbase-copy-ins.ndx >> "$scratch"/ours.txt
      echo "$(cat "$scratch"/ref.txt "$scratch"/ours.txt | grep -c ' OK$') index files pass the independent structure check"
      if grep -q PROBLEMS "$scratch"/ref.txt "$scratch"/ours.txt; then
        grep -A3 PROBLEMS "$scratch"/ref.txt "$scratch"/ours.txt; rm -rf "$scratch"; exit 1
      fi
    fi
    rm -rf "$scratch"
  fi
  # the xBase interpreter: programs in tests/xbase against their expected output
  root=$(pwd)
  scratch=$(mktemp -d)
  cp tests/xbase/*.prg tests/xbase/*.dbf tests/xbase/*.ch tests/xbase/*.frm tests/xbase/*.lbl "$scratch"/
  for t in tests/xbase/*.out; do
    n=$(basename "$t" .out)
    cp tests/xbase/*.dbf "$scratch"/
    (cd "$scratch" && $RUN "$root"/$BIN/xb$EXE $n.prg 2>&1 | tr -d '\r' > $n.got)
    if ! diff "$t" "$scratch/$n.got" > "$scratch/$n.diff"; then
      echo "xb $n.prg: output differs from $t"; head -20 "$scratch/$n.diff"; rm -rf "$scratch"; exit 1
    fi
    echo "xb $n.prg: ok"
  done
  rm -rf "$scratch"
  # the text-mode browser: keys fed to it, the screen and the changed table read back
  BIN=$BIN EXE=$EXE RUN=$RUN tests/xbrowse/run.sh || exit 1
  # the external sorter the index writers share (in memory and through temporary files)
  root=$(pwd)
  scratch=$(mktemp -d)
  (cd "$scratch" && $RUN "$root"/$BIN/testsort$EXE) || { rm -rf "$scratch"; exit 1; }
  rm -rf "$scratch"
  # the abstract index object: the same checks through AbsIdxPtr on every format
  root=$(pwd)
  scratch=$(mktemp -d)
  (cd "$scratch" && $RUN "$root"/$BIN/testabs$EXE) || { rm -rf "$scratch"; exit 1; }
  rm -rf "$scratch"
  # memo files: the real .DBT and .FPT files, Harbour's, and what MKDBF writes
  if [ -d private-samples/memo ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    (cd "$scratch" && $RUN "$root"/$BIN/testmemo$EXE "$root"/private-samples/memo "$root"/private-samples) || { rm -rf "$scratch"; exit 1; }
    rm -rf "$scratch"
  fi
  # DBF dialects (dBase III, Visual FoxPro, dBase for Windows / Level 7)
  root=$(pwd)
  scratch=$(mktemp -d)
  (cd "$scratch" && $RUN "$root"/$BIN/testdbf$EXE "$root"/private-samples) || { rm -rf "$scratch"; exit 1; }
  rm -rf "$scratch"
  # MDX: the two real files, plus a made-up one with branch pages
  if [ -d private-samples/Data ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    synth=""
    if command -v python3 >/dev/null 2>&1; then
      python3 tests/make_test_mdx.py "$scratch" >/dev/null && synth="$scratch"
    fi
    (cd "$scratch" && $RUN "$root"/$BIN/testmdx$EXE "$root"/private-samples/Data "${synth:--}" keep) || { rm -rf "$scratch"; exit 1; }
    if command -v python3 >/dev/null 2>&1; then
      python3 tests/mdxcheck.py private-samples/Data/*.MDX | grep -c ' OK$' | sed 's/$/ real MDX files pass the independent structure check/'
      python3 tests/mdxcheck.py --strict "$scratch"/testmdx_keep_[0-9]*.MDX | grep -c ' OK$' | sed 's/$/ MDX files written by MKIdxMdxW pass it too/'
      python3 tests/mdxcheck.py private-samples/Data/*.MDX "$scratch"/testmdx_keep_[0-9]*.MDX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
      # files changed key by key leave unused pages behind, so no --strict
      python3 tests/mdxcheck.py "$scratch"/testmdx_keep_ed*.MDX | grep -c ' OK$' | sed 's/$/ MDX files edited key by key pass it too/'
      python3 tests/mdxcheck.py "$scratch"/testmdx_keep_ed*.MDX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
    fi
    rm -rf "$scratch"
  fi
  # NTX: ntx-char.ntx (made by Clipper), and files MKIdxNtxW writes
  if [ -d private-samples/ntx ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    (cd "$scratch" && $RUN "$root"/$BIN/testntx$EXE "$root"/private-samples/ntx keep) || { rm -rf "$scratch"; exit 1; }
    if command -v python3 >/dev/null 2>&1; then
      python3 -I tests/ntxcheck.py private-samples/ntx/*.ntx private-samples/ntx/harbour/*.ntx | grep -c ' OK ' | sed 's/$/ real NTX file passes the independent structure check/'
      python3 -I tests/ntxcheck.py "$scratch"/testntx_keep_*.NTX | grep -c ' OK ' | sed 's/$/ NTX files written by MKIdxNtxW pass it too/'
      python3 -I tests/ntxcheck.py private-samples/ntx/*.ntx private-samples/ntx/harbour/*.ntx "$scratch"/testntx_keep_*.NTX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
      # files changed key by key keep every page at least half full
      python3 -I tests/ntxcheck.py --minfill "$scratch"/testntx_keep_ed*.NTX | grep -c ' OK ' | sed 's/$/ NTX files edited key by key pass it with --minfill/'
      python3 -I tests/ntxcheck.py --minfill "$scratch"/testntx_keep_ed*.NTX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
    fi
    rm -rf "$scratch"
  fi
  # NSX: indexes made by Harbour 3.0.0
  if [ -d private-samples/nsx ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    (cd "$scratch" && $RUN "$root"/$BIN/testnsx$EXE "$root"/private-samples/nsx keep) || { rm -rf "$scratch"; exit 1; }
    if command -v python3 >/dev/null 2>&1; then
      python3 -I tests/nsxcheck.py private-samples/nsx/*.nsx | grep -c ' OK ' | sed 's/$/ real NSX files pass the independent structure check/'
      python3 -I tests/nsxcheck.py "$scratch"/testnsx_keep_*.NSX | grep -c ' OK ' | sed 's/$/ NSX files written or edited by MKIdxNsxW and MKIdxNsx pass it too/'
      python3 -I tests/nsxcheck.py private-samples/nsx/*.nsx "$scratch"/testnsx_keep_*.NSX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
    fi
    rm -rf "$scratch"
  fi
  # CDX: rooms.cdx and the real Visual FoxPro files, plus a
  # made-up one with branch pages and numeric keys
  if [ -d private-samples/cdx ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    synth=""
    if command -v python3 >/dev/null 2>&1; then
      python3 tests/make_test_cdx.py "$scratch" >/dev/null && synth="$scratch"
    fi
    (cd "$scratch" && $RUN "$root"/$BIN/testcdx$EXE "$root"/private-samples/cdx "${synth:--}" keep) || { rm -rf "$scratch"; exit 1; }
    if command -v python3 >/dev/null 2>&1; then
      # the real files, then every file MKIdxCdxW wrote (no unreachable pages allowed)
      real=$(find private-samples/cdx -iname '*.cdx' | sort)
      echo "$real" | tr '\n' '\0' | xargs -0 python3 tests/cdxcheck.py | grep -c ' OK$' | sed 's/$/ real CDX files pass the independent structure check/'
      echo "$real" | tr '\n' '\0' | xargs -0 python3 tests/cdxcheck.py | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
      python3 tests/cdxcheck.py --strict "$scratch"/testcdx_keep_[0-9]*.CDX | grep -c ' OK$' | sed 's/$/ CDX files written by MKIdxCdxW pass it too/'
      python3 tests/cdxcheck.py --strict "$scratch"/testcdx_keep_[0-9]*.CDX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
      # files changed key by key leave unused pages behind, so no --strict
      python3 tests/cdxcheck.py "$scratch"/testcdx_keep_ed*.CDX | grep -c ' OK$' | sed 's/$/ CDX files edited key by key pass it too/'
      python3 tests/cdxcheck.py "$scratch"/testcdx_keep_ed*.CDX | grep PROBLEMS && { rm -rf "$scratch"; exit 1; }
    fi
    rm -rf "$scratch"
  fi
  after=$(find private-samples -type f -exec md5sum {} + | sort)
  [ "$before" = "$after" ] && echo "samples unchanged" || { echo "SAMPLES WERE MODIFIED"; exit 1; }
fi
