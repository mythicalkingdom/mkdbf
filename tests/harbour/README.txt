Harbour 3.0.0 programs (build with: hbmk2 file.prg -static):

make_samples.prg  makes the num_* tables and their NTX / CDX / NSX indexes (400 records;
                  numeric, integer, date and character fields) in the current folder.
open_ntx.prg      run in a folder with num_ntx.dbf and w_c1.ntx, w_n1.ntx, w_i1.ntx,
                  w_d1.ntx, w_nc.ntx written by MKNTXW: Harbour opens each one, walks it
                  and seeks, and compares the order with an index it makes itself.
open_cdx.prg      the same for num_cdx.cdx written by MKCDXW from the Harbour table.

Not part of ./build.sh test (needs Harbour). Last run: all five NTX files and all five CDX
tags were accepted, in the same order as Harbour's own, with no failed seeks.
