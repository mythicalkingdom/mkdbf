# Windows installer

An [Inno Setup](https://jrsoftware.org/isinfo.php) installer (6 or 7) for the 64 bit Windows builds of `xb` and
`xbrowse`: the two console programs, the README and licence, example tables (`examples\`), Start menu entries (the
table browser, the interpreter, and the browser opened on the examples) and an optional desktop shortcut for
`xbrowse`. A task, on by default, adds the install folder to the `PATH` (the user's, or the machine's for an all
users install) so that `xb` and `xbrowse` run from any command prompt; the uninstaller removes it again. It
installs for the current user by default (no administrator needed).

## Building it

* **On Windows:** 64 bit Free Pascal on the PATH (`fpc -iTP` prints `x86_64`) and Inno Setup
  (`winget install JRSoftware.InnoSetup`), then `installer\build-installer.bat`.
* **On Linux:** `tools/mkinstaller.sh` cross-compiles both programs with the fpcupdeluxe cross compiler
  (`FPCUP`, default `~/fpcupdeluxe`, needs `binutils-mingw-w64-x86-64`), checks that `xb.exe --version` runs under
  wine and compiles `mkdbf.iss` with the Inno Setup installed under wine.

Either way the result is `installer\Output\mkdbf-<version>-setup.exe`. The version is in `xbase\xbver.inc`.

The installer is unsigned, so SmartScreen may warn on first run ("More info", "Run anyway").

## Tried

Under wine: silent install into a folder, `xb.exe --version`, the Start menu shortcuts, the `PATH` entry, silent
uninstall (folder and `PATH` entry gone). Not tried on Windows itself, and `xbrowse` needs a console that understands
ANSI sequences (Windows 10 and later; the programs switch that on).

## Releasing

Bump `XBVersion` in `xbase/xbver.inc`, commit and push, then `tools/release.sh -n` (tests and both packages, nothing published) or
`tools/release.sh`: it also tags `v<VERSION>`, pushes the tag and creates the GitHub release with the `.deb` and the installer attached
(needs the `gh` command, logged in).
