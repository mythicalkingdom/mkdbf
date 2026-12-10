@echo off
rem Build the Windows installer: installer\Output\mkdbf-<version>-setup.exe   (see installer\README.md)
setlocal
cd /d "%~dp0\.."
if not defined MKRTL if exist ..\mkrtl\src\MKFile.pas set "MKRTL=..\mkrtl"
if not defined MKRTL set "MKRTL=mkrtl"
if not exist "%MKRTL%\src\MKFile.pas" (
  echo MKFile.pas was not found in %MKRTL%\src: run git submodule update --init, put the project mkrtl next to this one, or set MKRTL.
  exit /b 1
)
for /f "tokens=2 delims='" %%v in ('findstr /c:"XBVersion = " xbase\xbver.inc') do set VERSION=%%v
where fpc >nul 2>nul
if errorlevel 1 (
  echo fpc was not found on the PATH; add the 64 bit Free Pascal bin folder to the PATH.
  exit /b 1
)
if not exist build\win64 mkdir build\win64
fpc -B -O2 -vewn -Fusrc -Fu%MKRTL%\src -Fi%MKRTL%\src -Fisrc -Fuxbase -FUbuild\win64 -FEbuild\win64 xbase\xb.pas
if errorlevel 1 exit /b 1
fpc -B -O2 -vewn -Fusrc -Fu%MKRTL%\src -Fi%MKRTL%\src -Fisrc -Fuxbase -FUbuild\win64 -FEbuild\win64 xbase\xbrowse.pas
if errorlevel 1 exit /b 1
where iscc >nul 2>nul
if errorlevel 1 (
  echo iscc.exe from Inno Setup 6 or 7 was not found on the PATH.  Install it with: winget install JRSoftware.InnoSetup
  exit /b 1
)
iscc /DMyVersion=%VERSION% installer\mkdbf.iss
endlocal
