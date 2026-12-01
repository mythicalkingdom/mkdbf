#!/bin/sh
# Build the MKDBF unit and the test tools with Free Pascal.
#   ./build.sh           compile everything into build/
#   ./build.sh test      build, then dump every sample in private-samples/
#                        (read only; checks the files are left unchanged),
#                        then run the NDX index test in private-samples/ndx
#   ./build.sh clean     remove build/ output
set -e
cd "$(dirname "$0")"
mkdir -p build

case "$1" in
  clean)
    rm -f build/*
    exit 0 ;;
esac

# -B rebuilds every unit, so a stale .ppu can never hide a source change.
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/dumpdbf.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testndx.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testmdx.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testdbf.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testcdx.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testntx.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testnsx.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testabs.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/testmemo.pas
fpc -B -vewn -Fusrc -Fisrc -FUbuild -FEbuild tests/dumpcdx.pas

if [ "$1" = "test" ]; then
  [ -d private-samples ] || { echo "no private-samples/ folder"; exit 1; }
  # dumpdbf opens read only; prove it by checksumming the samples around the run
  before=$(find private-samples -type f -exec md5sum {} + | sort)
  ok=0; bad=0
  for f in $(find private-samples -iname '*.dbf' | sort); do
    if build/dumpdbf "$f" 1 >/dev/null 2>&1; then
      ok=$((ok+1)); printf 'ok    %s\n' "$f"
    else
      bad=$((bad+1)); printf 'FAIL  %s  (%s)\n' "$f" "$(build/dumpdbf "$f" 1 2>&1 | head -1)"
    fi
  done
  echo "$ok opened, $bad rejected"
  if [ -d private-samples/ndx ]; then
    # testndx builds and edits indexes in its working directory, so run it
    # in a scratch folder; 'keep' leaves the indexes it made for ndxcheck.py
    root=$(pwd)
    scratch=$(mktemp -d)
    (cd "$scratch" && "$root"/build/testndx "$root"/private-samples/ndx keep) || { rm -rf "$scratch"; exit 1; }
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
  # the abstract index object: the same checks through AbsIdxPtr on every format
  root=$(pwd)
  scratch=$(mktemp -d)
  (cd "$scratch" && "$root"/build/testabs) || { rm -rf "$scratch"; exit 1; }
  rm -rf "$scratch"
  # memo files: the real .DBT and .FPT files, Harbour's, and what MKDBF writes
  if [ -d private-samples/memo ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    (cd "$scratch" && "$root"/build/testmemo "$root"/private-samples/memo "$root"/private-samples) || { rm -rf "$scratch"; exit 1; }
    rm -rf "$scratch"
  fi
  # DBF dialects (dBase III, Visual FoxPro, dBase for Windows / Level 7)
  root=$(pwd)
  scratch=$(mktemp -d)
  (cd "$scratch" && "$root"/build/testdbf "$root"/private-samples) || { rm -rf "$scratch"; exit 1; }
  rm -rf "$scratch"
  # MDX: the two real files, plus a made-up one with branch pages
  if [ -d private-samples/Data ]; then
    root=$(pwd)
    scratch=$(mktemp -d)
    synth=""
    if command -v python3 >/dev/null 2>&1; then
      python3 tests/make_test_mdx.py "$scratch" >/dev/null && synth="$scratch"
    fi
    (cd "$scratch" && "$root"/build/testmdx "$root"/private-samples/Data "${synth:--}" keep) || { rm -rf "$scratch"; exit 1; }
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
    (cd "$scratch" && "$root"/build/testntx "$root"/private-samples/ntx keep) || { rm -rf "$scratch"; exit 1; }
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
    (cd "$scratch" && "$root"/build/testnsx "$root"/private-samples/nsx keep) || { rm -rf "$scratch"; exit 1; }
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
    (cd "$scratch" && "$root"/build/testcdx "$root"/private-samples/cdx "${synth:--}" keep) || { rm -rf "$scratch"; exit 1; }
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
