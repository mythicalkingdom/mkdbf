Harbour 3.0.0 programs (build with: hbmk2 file.prg -static):

make_samples.prg  makes the num_* tables and their NTX / CDX / NSX indexes (400 records;
                  numeric, integer, date and character fields) in the current folder.
open_ntx.prg      run in a folder with num_ntx.dbf and w_c1.ntx, w_n1.ntx, w_i1.ntx,
                  w_d1.ntx, w_nc.ntx written by MKIdxNtxW: Harbour opens each one, walks it
                  and seeks, and compares the order with an index it makes itself.
open_cdx.prg      the same for num_cdx.cdx written by MKIdxCdxW from the Harbour table.

Not part of ./build.sh test (needs Harbour). Last run: all five NTX files and all five CDX
tags were accepted, in the same order as Harbour's own, with no failed seeks.

open_nsx.prg      NSX: `open_nsx table out.txt` opens table.dbf with its table.nsx in Harbour,
                  walks every tag and seeks every 17th key, and writes the record order and the
                  number of failed seeks. Run it once on the Harbour-made file and once on the
                  file MKIdxNsxW wrote from the same DBF (copy testnsx_keep_N.NSX to table.nsx) and
                  compare the two out.txt files: they are identical for num_nsx and bigsx.
make_big_nsx.prg  makes bigsx.dbf/.nsx (6000 records), see the NSX notes in the README.

check_cdx_order.prg  `check_cdx_order table out.txt`: opens table.dbf with table.cdx in Harbour, walks
                  every tag checking the keys ascend, seeks every 7th key, writes the counts. Used on
                  the CDX files MKIdxCdx changed key by key (testcdx keep leaves testcdx_keep_ed*.CDX;
                  copy one to testcdx_ed.cdx next to testcdx_ed.dbf): all nine were accepted, with
                  the expected key counts, no disorder and no failed seeks.

check_ntx_order.prg  `check_ntx_order table index out.txt`: opens table.dbf with the NTX file `index`
                  in Harbour, walks it checking the keys ascend, seeks every 7th key, writes the
                  counts. Used on the NTX files MKIdxNtx changed key by key (testntx keep leaves
                  testntx_keep_ed*.NTX; the table is testntx_ed.dbf): all ten were accepted,
                  including the emptied one.

check_nsx_order.prg  `check_nsx_order table index out.txt`: the same walk-and-seek check for an NSX file.
                  Used on the NSX files MKIdxNsx changed key by key (testnsx keep leaves
                  testnsx_keep_ed*.NSX with table testnsx_ed.dbf): all ten were accepted. The
                  edited copy of the Harbour made bigsx.nsx (testnsx_keep_he_end.NSX) was also run
                  through open_nsx.prg against the original: the two out.txt files are identical.

read_memo.prg     `read_memo table rdd mode out.txt` (rdd DBFNTX, DBFCDX or DBFNSX): reads all eleven memos of
                  a table in Harbour and compares them byte for byte with what testmemo wrote. Mode h:
                  the Harbour tables whose memos MKDBF rewrote (testmemo keep leaves testmemo_h_*.dbf and
                  .dbt/.fpt/.smt); mode a: tmemo_a, the dBase III table MKDBF made itself. All four were
                  read correctly. make_memo.prg makes the Harbour memo tables the tests start from.
