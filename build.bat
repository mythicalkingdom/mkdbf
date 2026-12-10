@echo off
rem Build the MKDBF test programs with Free Pascal on Windows (the counterpart of build.sh).
rem   build.bat           compile everything into build\
rem   build.bat test      build, then run every test (needs the private-samples folder)
rem   build.bat clean     empty build\
rem fpc must be on the PATH.  The Python structure checks (tests\*check.py) run when python is on the PATH.
rem Set NOBUILD=1 to run the tests on the programs already in build\.
setlocal enableextensions enabledelayedexpansion
cd /d "%~dp0"
if not defined MKRTL if exist ..\mkrtl\src\MKFile.pas set "MKRTL=..\mkrtl"
if not defined MKRTL set "MKRTL=mkrtl"
if not exist "%MKRTL%\src\MKFile.pas" (
  echo MKFile.pas was not found in %MKRTL%\src: run git submodule update --init, put the project mkrtl next to this one, or set MKRTL.
  exit /b 1
)
set "ROOT=%~dp0"
if /i "%1"=="clean" (
  if exist build del /q build\* 2>nul
  exit /b 0
)
if not exist build mkdir build

if defined NOBUILD goto :built
where fpc >nul 2>nul
if errorlevel 1 (
  echo fpc was not found on the PATH; add the Free Pascal bin folder to the PATH.
  exit /b 1
)
rem -B rebuilds every unit, so a stale .ppu can never hide a source change.
for %%P in (dumpdbf testndx testmdx testdbf testcdx testntx testnsx testabs testsort testmemo dumpcdx) do (
  fpc -B -vewn -Fusrc -Fu%MKRTL%\src -Fi%MKRTL%\src -Fisrc -FUbuild -FEbuild tests\%%P.pas
  if errorlevel 1 exit /b 1
)
fpc -B -vewn -Fusrc -Fu%MKRTL%\src -Fi%MKRTL%\src -Fisrc -Fuxbase -FUbuild -FEbuild xbase\xb.pas
if errorlevel 1 exit /b 1
fpc -B -vewn -Fusrc -Fu%MKRTL%\src -Fi%MKRTL%\src -Fisrc -Fuxbase -FUbuild -FEbuild xbase\xbrowse.pas
if errorlevel 1 exit /b 1
:built
if /i not "%1"=="test" exit /b 0
if not exist private-samples (
  echo no private-samples folder
  exit /b 1
)

set "PY="
where python >nul 2>nul && set "PY=python"
if not defined PY echo python was not found, so the independent structure checks are skipped

rem dumpdbf opens read only; prove it by listing the samples (name, size, time) before and after the run
set "TMPB=%TEMP%\mkdbf_%RANDOM%%RANDOM%"
mkdir "%TMPB%"
call :listing "%TMPB%\before.txt"

set /a OK=0
set /a BAD=0
for /r private-samples %%F in (*.dbf) do (
  build\dumpdbf.exe "%%F" 1 >nul 2>&1
  if errorlevel 1 (
    set /a BAD+=1
    echo FAIL  %%F
  ) else (
    set /a OK+=1
  )
)
echo !OK! opened, !BAD! rejected

if exist private-samples\ndx (
  call :scratch
  pushd "!SCR!"
  "%ROOT%build\testndx.exe" "%ROOT%private-samples\ndx" keep || goto :failed
  popd
  if defined PY (
    call :pychk ndxcheck "" private-samples\ndx\*.ndx private-samples\alpha4v2\*.NDX
    set "SKIP=testndx_keep_dbase-copy-ins"
    pushd "!SCR!" & call :pychk ndxcheck --minfill testndx_keep_*.ndx & popd
    set "SKIP="
    pushd "!SCR!" & call :pychk ndxcheck "" testndx_keep_dbase-copy-ins.ndx & popd
  )
  call :unscratch
)

call :scratch
pushd "!SCR!"
"%ROOT%build\testabs.exe" || goto :failed
"%ROOT%build\testsort.exe" || goto :failed
popd
call :unscratch

rem the xBase interpreter: each program in tests\xbase against its expected output (line ends ignored)
call :scratch
pushd "!SCR!"
for %%T in ("%ROOT%tests\xbase\*.out") do (
  copy /y "%ROOT%tests\xbase\*.dbf" . >nul
  copy /y "%ROOT%tests\xbase\*.ch" . >nul
  copy /y "%ROOT%tests\xbase\*.frm" . >nul
  copy /y "%ROOT%tests\xbase\*.lbl" . >nul
  copy /y "%ROOT%tests\xbase\%%~nT.prg" . >nul
  "%ROOT%build\xb.exe" %%~nT.prg > %%~nT.got 2>&1
  powershell -NoProfile -Command "if ((Get-Content '%%~nT.got' -Raw).Replace([string][char]13,'') -ceq (Get-Content '%%T' -Raw).Replace([string][char]13,'')) { exit 0 } else { exit 1 }"
  if errorlevel 1 (
    echo xb %%~nT.prg: output differs from %%T
    goto :failed
  )
  echo xb %%~nT.prg: ok
)
popd
call :unscratch

if exist private-samples\memo (
  call :scratch
  pushd "!SCR!"
  "%ROOT%build\testmemo.exe" "%ROOT%private-samples\memo" "%ROOT%private-samples" || goto :failed
  popd
  call :unscratch
)

call :scratch
pushd "!SCR!"
"%ROOT%build\testdbf.exe" "%ROOT%private-samples" || goto :failed
popd
call :unscratch

if exist private-samples\Data (
  call :scratch
  set "SYNTH=-"
  if defined PY (
    call %PY% "%ROOT%tests\make_test_mdx.py" "!SCR!" >nul && set "SYNTH=!SCR!"
  )
  pushd "!SCR!"
  "%ROOT%build\testmdx.exe" "%ROOT%private-samples\Data" "!SYNTH!" keep || goto :failed
  popd
  if defined PY (
    call :pychk mdxcheck "" private-samples\Data\*.MDX
    set "SKIP=testmdx_keep_ed"
    pushd "!SCR!" & call :pychk mdxcheck --strict testmdx_keep_*.MDX & popd
    set "SKIP="
    pushd "!SCR!" & call :pychk mdxcheck "" testmdx_keep_ed*.MDX & popd
  )
  call :unscratch
)

if exist private-samples\ntx (
  call :scratch
  pushd "!SCR!"
  "%ROOT%build\testntx.exe" "%ROOT%private-samples\ntx" keep || goto :failed
  popd
  if defined PY (
    call :pychk ntxcheck "" private-samples\ntx\*.ntx private-samples\ntx\harbour\*.ntx
    pushd "!SCR!" & call :pychk ntxcheck "" testntx_keep_*.NTX & popd
    pushd "!SCR!" & call :pychk ntxcheck --minfill testntx_keep_ed*.NTX & popd
  )
  call :unscratch
)

if exist private-samples\nsx (
  call :scratch
  pushd "!SCR!"
  "%ROOT%build\testnsx.exe" "%ROOT%private-samples\nsx" keep || goto :failed
  popd
  if defined PY (
    call :pychk nsxcheck "" private-samples\nsx\*.nsx
    pushd "!SCR!" & call :pychk nsxcheck "" testnsx_keep_*.NSX & popd
  )
  call :unscratch
)

if exist private-samples\cdx (
  call :scratch
  set "SYNTH=-"
  if defined PY (
    call %PY% "%ROOT%tests\make_test_cdx.py" "!SCR!" >nul && set "SYNTH=!SCR!"
  )
  pushd "!SCR!"
  "%ROOT%build\testcdx.exe" "%ROOT%private-samples\cdx" "!SYNTH!" keep || goto :failed
  popd
  if defined PY (
    set "REAL="
    for /r private-samples\cdx %%F in (*.cdx) do set REAL=!REAL! "%%F"
    call :pychkl cdxcheck "" "!REAL!"
    set "SKIP=testcdx_keep_ed"
    pushd "!SCR!" & call :pychk cdxcheck --strict testcdx_keep_*.CDX & popd
    set "SKIP="
    pushd "!SCR!" & call :pychk cdxcheck "" testcdx_keep_ed*.CDX & popd
  )
  call :unscratch
)

if defined PYFAIL (
  echo the independent structure checks failed
  exit /b 1
)
call :listing "%TMPB%\after.txt"
fc "%TMPB%\before.txt" "%TMPB%\after.txt" >nul
if errorlevel 1 (
  echo SAMPLES WERE MODIFIED
  rd /s /q "%TMPB%"
  exit /b 1
)
echo samples unchanged
rd /s /q "%TMPB%"
exit /b 0

:listing
if exist "%~1" del "%~1"
for /r private-samples %%F in (*) do echo %%F %%~zF %%~tF >> "%~1"
exit /b 0

:failed
popd
echo a test failed
exit /b 1

rem ---- a scratch folder for one test program (they write indexes and tables in their working folder) ----
:scratch
set "SCR=%TEMP%\mkdbf_t_%RANDOM%%RANDOM%"
mkdir "!SCR!"
exit /b 0

:unscratch
rd /s /q "!SCR!"
exit /b 0

rem ---- :pychk script option pattern [pattern]   run tests\script.py on the files, "" = no option; the patterns have no quotes and are relative to the current folder ----
:pychk
set "FILES="
for %%F in (%3 %4) do (
  set "ADD=1"
  if defined SKIP (echo %%~nxF| findstr /b /i /c:"!SKIP!" >nul && set "ADD=")
  if defined ADD set FILES=!FILES! "%%~fF"
)
call :pyrun %1 %2
exit /b %errorlevel%

rem ---- :pychkl script option "list of quoted files" ----
:pychkl
set "FILES=%~3"
call :pyrun %1 %2
exit /b %errorlevel%

:pyrun
call %PY% -I "%ROOT%tests\%1.py" %~2 !FILES! > "%TMPB%\chk.txt" 2>&1
findstr /c:"PROBLEMS" "%TMPB%\chk.txt" >nul
if not errorlevel 1 (
  type "%TMPB%\chk.txt"
  echo %1 found problems
  set "PYFAIL=1"
  exit /b 0
)
set /a NOK=0
for /f "delims=" %%L in ('findstr /c:" OK" "%TMPB%\chk.txt"') do set /a NOK+=1
echo !NOK! files pass %1 %~2
exit /b 0
