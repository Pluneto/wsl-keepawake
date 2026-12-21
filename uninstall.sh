#!/usr/bin/env bash
# Removes what install.sh installed, only where it is KeepAwake's. Safe to re-run.
# PowerShell code is written in single quotes on purpose: bash must not expand its $variables.
# shellcheck disable=SC2016
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
die() { echo "uninstall: $*" >&2; exit 1; }

if ! command -v powershell.exe >/dev/null || ! command -v wslpath >/dev/null; then
  die "powershell.exe not found: run this inside WSL with Windows interop on"
fi

# Same paths and ownership check as install.sh.
winps() {
  KA_DIR=${win_dir:-} KA_LNK=${win_lnk:-} KA_PS=${win_ps:-} WSLENV="KA_DIR:KA_LNK:KA_PS:${WSLENV:-}" \
    powershell.exe -NoProfile -NonInteractive -Command "[Console]::OutputEncoding = New-Object Text.UTF8Encoding \$false
      \$ErrorActionPreference = 'Stop'; $1" | tr -d '\r'
}
ours='function Test-Ours($l) { $l.TargetPath -ieq $env:KA_PS -and
  $l.Arguments.IndexOf("-File `"$env:KA_DIR\keepawake-tray.ps1`"", [StringComparison]::OrdinalIgnoreCase) -ge 0 }'

mapfile -t win < <(winps '$env:LOCALAPPDATA; [Environment]::GetFolderPath("Programs"); "$PSHOME\powershell.exe"')
[[ ${#win[@]} -eq 3 && -n ${win[0]} && -n ${win[1]} ]] || die "could not read the Windows profile paths"
win_dir="${win[0]}\\KeepAwake"
win_lnk="${win[1]}\\KeepAwake.lnk"
win_ps=${win[2]}
lin_dir=$(wslpath -u "$win_dir")

# WSL command
link=~/.local/bin/awake
if [[ -L $link && $(readlink -f "$link") == "$here/awake" ]]; then
  rm "$link"; echo "removed $link"
elif [[ -e $link || -L $link ]]; then
  echo "kept $link: it is not this folder's awake"
fi

# Stop a running tray (exiting releases its hold), then the Start Menu shortcut
winps "$ours"'
  $script = "$env:KA_DIR\keepawake-tray.ps1"
  Get-CimInstance Win32_Process | Where-Object { $_.Name -eq "powershell.exe" -and $_.CommandLine -and
      $_.CommandLine.IndexOf($script, [StringComparison]::OrdinalIgnoreCase) -ge 0 } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue; Wait-Process -Id $_.ProcessId -ErrorAction SilentlyContinue
                     "stopped the KeepAwake tray" }
  if (Test-Path -LiteralPath $env:KA_LNK) {
    if (Test-Ours ((New-Object -ComObject WScript.Shell).CreateShortcut($env:KA_LNK))) {
      Remove-Item -LiteralPath $env:KA_LNK; "removed Start Menu shortcut: KeepAwake"
    } else { "kept Start Menu shortcut KeepAwake.lnk: it belongs to something else" } }'

# Tray script, and its folder if nothing else is in it
if [[ -e $lin_dir/keepawake-tray.ps1 ]]; then
  rm "$lin_dir/keepawake-tray.ps1"; echo "removed $win_dir\\keepawake-tray.ps1"
fi
if [[ -d $lin_dir ]]; then
  rmdir "$lin_dir" 2>/dev/null && echo "removed $win_dir" || echo "kept $win_dir: it holds other files"
fi
echo "Done."
