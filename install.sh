#!/usr/bin/env bash
# Installs KeepAwake for the current user. No admin rights; safe to re-run.
#  - ~/.local/bin/awake -> this folder's awake
#  - %LOCALAPPDATA%\KeepAwake\keepawake-tray.ps1 and a Start Menu shortcut "KeepAwake"
# PowerShell code is written in single quotes on purpose: bash must not expand its $variables.
# shellcheck disable=SC2016
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
die() { echo "install: $*" >&2; exit 1; }

if ! command -v powershell.exe >/dev/null || ! command -v wslpath >/dev/null; then
  die "powershell.exe not found: run this inside WSL with Windows interop on"
fi

# Runs PowerShell code; Windows paths travel as environment variables, never inside the code.
winps() {
  KA_DIR=${win_dir:-} KA_LNK=${win_lnk:-} KA_PS=${win_ps:-} WSLENV="KA_DIR:KA_LNK:KA_PS:${WSLENV:-}" \
    powershell.exe -NoProfile -NonInteractive -Command "[Console]::OutputEncoding = New-Object Text.UTF8Encoding \$false
      \$ErrorActionPreference = 'Stop'; $1" | tr -d '\r'
}
# A shortcut is KeepAwake's only if it runs Windows PowerShell with -File "<installed tray script>".
ours='function Test-Ours($l) { $l.TargetPath -ieq $env:KA_PS -and
  $l.Arguments.IndexOf("-File `"$env:KA_DIR\keepawake-tray.ps1`"", [StringComparison]::OrdinalIgnoreCase) -ge 0 }'

# Windows paths
mapfile -t win < <(winps '$env:LOCALAPPDATA; [Environment]::GetFolderPath("Programs"); "$PSHOME\powershell.exe"')
[[ ${#win[@]} -eq 3 && -n ${win[0]} && -n ${win[1]} ]] || die "could not read the Windows profile paths"
win_dir="${win[0]}\\KeepAwake"
win_lnk="${win[1]}\\KeepAwake.lnk"
win_ps=${win[2]}
lin_dir=$(wslpath -u "$win_dir")
[[ -d $(dirname "$lin_dir") ]] || die "LOCALAPPDATA not found: ${win[0]}"

# Collision checks before changing anything
link=~/.local/bin/awake
if [[ -e $link || -L $link ]] && [[ $(readlink -f "$link") != "$here/awake" ]]; then
  die "$link exists and is not this folder's awake (an older clone's link? then remove it: rm $link)"
fi
other=$(winps "$ours"'
  if (Test-Path -LiteralPath $env:KA_LNK) {
    $l = (New-Object -ComObject WScript.Shell).CreateShortcut($env:KA_LNK)
    if (-not (Test-Ours $l)) { "$($l.TargetPath) $($l.Arguments)" } }')
[[ -z $other ]] || die "a Start Menu shortcut KeepAwake.lnk that isn't KeepAwake's already exists (it runs: $other)"

# WSL command
mkdir -p ~/.local/bin
ln -sfn "$here/awake" "$link"
echo "installed $link"

# Tray script and Start Menu shortcut
mkdir -p "$lin_dir"
cp "$here/keepawake-tray.ps1" "$lin_dir/"
echo "installed $win_dir\\keepawake-tray.ps1"
winps '$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:KA_LNK)
  $s.TargetPath = $env:KA_PS
  $s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$env:KA_DIR\keepawake-tray.ps1`""
  $s.Description = "Keep Windows awake (the screen still locks)"
  $s.Save()' || die "could not create the Start Menu shortcut"
echo "installed Start Menu shortcut: KeepAwake"

if [[ :$PATH: != *":$HOME/.local/bin:"* ]]; then
  echo
  echo "$HOME/.local/bin is not on your PATH yet. New terminals usually pick it up; for this one run:"
  echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi
echo
echo "Done. Try: awake true"
