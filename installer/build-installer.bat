@echo off
rem Build the Windows installer: installer\Output\mkdbf-<version>-setup.exe   (see installer\README.md)
setlocal
cd /d "%~dp0\.."
for /f "tokens=2 delims='" %%v in ('findstr /c:"XBVersion = " xbase\xbver.inc') do set VERSION=%%v
where fpc >nul 2>nul
if errorlevel 1 (
  echo fpc was not found on the PATH; add the 64 bit Free Pascal bin folder to the PATH.
  exit /b 1
)
if not exist build\win64 mkdir build\win64
fpc -B -O2 -vewn -Fusrc -Fisrc -Fuxbase -FUbuild\win64 -FEbuild\win64 xbase\xb.pas
if errorlevel 1 exit /b 1
fpc -B -O2 -vewn -Fusrc -Fisrc -Fuxbase -FUbuild\win64 -FEbuild\win64 xbase\xbrowse.pas
if errorlevel 1 exit /b 1
where iscc >nul 2>nul
if errorlevel 1 (
  echo iscc.exe from Inno Setup 6 or 7 was not found on the PATH.  Install it with: winget install JRSoftware.InnoSetup
  exit /b 1
)
iscc /DMyVersion=%VERSION% installer\mkdbf.iss
endlocal
