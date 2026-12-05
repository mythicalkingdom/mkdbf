#!/bin/sh
# [BIN=dir EXE=.exe RUN=wine64] run.sh [name]: the xbrowse tests.  A .run file has the table to open (or empty) and the keys to feed;
# an optional .chk is an xb program run afterwards on the changed table.  The screen at the end (and the .chk
# output) must be what the .out file says.  Not Harbour: the screens were read by hand.
root=$(cd "$(dirname "$0")/../.." && pwd)
bin="$root/${BIN:-build}"; EXE=${EXE:-}; RUN=${RUN:-}
for t in "$root"/tests/xbrowse/${1:-*}.run; do
  n=$(basename "$t" .run)
  scratch=$(mktemp -d)
  cp "$root"/tests/xbase/emp.dbf "$scratch/w.dbf"; cp "$root"/tests/xbrowse/*.db? "$root"/tests/xbase/rep1.frm "$root"/tests/xbase/lab1.lbl "$scratch"/ 2>/dev/null
  (cd "$scratch" && export XBROWSE_INI="$scratch/xbrowse.ini" && start=$(sed -n 1p "$root/tests/xbrowse/$n.run") && keys=$(sed -n 2p "$root/tests/xbrowse/$n.run") &&
     { if [ -n "$start" ]; then $RUN "$bin/xbrowse$EXE" "$start" -k "$keys"; else $RUN "$bin/xbrowse$EXE" -k "$keys"; fi;
       if [ -f "$root/tests/xbrowse/$n.chk" ]; then echo "--"; cp "$root/tests/xbrowse/$n.chk" chk.prg; $RUN "$bin/xb$EXE" chk.prg; fi; } 2>&1 | tr -d '\r' | sed -E 's#^(\| +)[0-9]{2}/[0-9]{2}/20[2-9][0-9] +\|#\1<date> |#; 1s|^( [A-Za-z0-9_ ]+  in ).*$|\1<dir>|' > "$n.got")
  if [ "$UPDATE" = 1 ]; then cp "$scratch/$n.got" "$root/tests/xbrowse/$n.out"; fi
  if ! diff "$scratch/$n.got" "$root/tests/xbrowse/$n.out" > "$scratch/$n.diff"; then
    echo "xbrowse $n: screen differs from tests/xbrowse/$n.out"; head -20 "$scratch/$n.diff"; rm -rf "$scratch"; exit 1
  fi
  echo "xbrowse $n: ok"
  rm -rf "$scratch"
done
