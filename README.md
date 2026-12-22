# wsl-keepawake

[![lint](https://github.com/Pluneto/wsl-keepawake/actions/workflows/lint.yml/badge.svg)](https://github.com/Pluneto/wsl-keepawake/actions/workflows/lint.yml)

Keeps a Windows PC awake while your WSL commands run, so long jobs, builds and
AI coding agents keep going even when you lock the screen with Win+L. Plugged
in, a locked PC stays awake and online for as long as you hold it.

It needs no admin rights and changes no settings: it uses Windows' own
keep-awake request (`SetThreadExecutionState`, system only). The screen still
turns off and locks as normal, and the hold ends as soon as your command
exits.

## Requirements

- Windows 11 with WSL (tested on Windows 11 with Modern Standby)
- WSL interop on, so `powershell.exe` runs from WSL (the default)
- `git`
- For the tray icon only: PowerShell scripts not blocked by Group Policy

## Install

```bash
git clone https://github.com/Pluneto/wsl-keepawake.git
cd wsl-keepawake
./install.sh
```

This links `~/.local/bin/awake` to the clone (so keep the folder), copies the
tray script to `%LOCALAPPDATA%\KeepAwake` and adds **KeepAwake** to the Start
Menu. It refuses to overwrite a `~/.local/bin/awake` or `KeepAwake.lnk` that isn't
this tool's. If it says `~/.local/bin` is not on your PATH, run the line it
prints or open a new terminal.

To update: `git pull`, then `./install.sh` again.

## Use

From WSL, hold the PC awake exactly while a command runs:

```bash
awake claude                 # an interactive session; Ctrl+C inside it is fine
awake ./long-job.sh --flag   # any command; its exit code is passed through
awake                        # hold until Ctrl+C
```

From Windows: Start Menu → **KeepAwake**, then right-click the tray dot
(grey = off, green = holding, orange = hold lost): Keep awake until turned off / for 1 hour /
2 hours / 4 hours / Off / Exit. A notification appears when a timer ends.
Windows 11 may hide the dot behind the **^** arrow in the taskbar; drag it onto
the taskbar to keep it in view.

## Uninstall

```bash
./uninstall.sh
```

It stops the tray if it is running and removes `~/.local/bin/awake`, the tray
script (and its folder, if empty) and the Start Menu shortcut, each only if it
is KeepAwake's. Then delete the clone.

## What it can't do

- **The power button, Start > Sleep and closing the lid still sleep.**
  Windows doesn't let apps block sleep that you start yourself. See
  [Closing the lid](#closing-the-lid) to change that, plugged in.
- **On battery, Windows ends the hold after a few minutes.** On Modern Standby
  PCs Windows cancels keep-awake requests on battery 5 minutes after the sleep
  timeout. Plugged in, it holds indefinitely. Keep the PC plugged in for long
  runs. KeepAwake checks its hold every 10 seconds and renews a lost one, but
  that does not get past this limit.
- **It never keeps the screen on**, and the screen still locks.
- **The tray can be blocked by Group Policy.** The Start Menu shortcut runs
  the tray with `-ExecutionPolicy Bypass`, which works on PCs where scripts are
  off by default, but an execution policy set by Group Policy wins. `awake`
  still works there.

## Closing the lid

Closing the lid usually means "sleep", and Windows drops every keep-awake
request when it does. If you want to close the lid while plugged in, you can
set the plugged-in lid action to "Do nothing" yourself (no admin needed).
This changes a power setting, so check that you are allowed to, and note the
old value first so you can put it back. From WSL:

```bash
powercfg.exe /getactivescheme                       # note the GUID it shows
powercfg.exe /q <GUID> SUB_BUTTONS LIDACTION        # note "Current AC Power Setting Index"
powercfg.exe /setacvalueindex <GUID> SUB_BUTTONS LIDACTION 0   # 0 = Do nothing
powercfg.exe /setactive <GUID>
```

To undo, set the value you noted (0x00000001 is 1 = Sleep) on that same GUID:

```bash
powercfg.exe /setacvalueindex <GUID> SUB_BUTTONS LIDACTION <old value>
powercfg.exe /setactive <GUID>
```

- **Press Win+L before closing the lid**: closing it may no longer lock the PC.
- On battery, closing the lid still sleeps.
- With nothing holding it awake, the normal idle sleep still applies.

## What runs

Nothing is hidden or compiled; read the scripts before you run them.

| File | What it is |
|---|---|
| `awake` | WSL command; starts `awake-helper.ps1` (passed with `-EncodedCommand`) and holds until the command exits |
| `awake-helper.ps1` | Holds the keep-awake request until its input closes, so the hold ends even if `awake` is killed |
| `keepawake-tray.ps1` | The tray icon with timers |
| `install.sh`, `uninstall.sh` | Per-user install and removal |
| `test.sh` | Automated checks for `awake` (exit codes, release on exit, Ctrl+C and kill, terminal input) |

Some security tools flag hidden PowerShell started with `-ExecutionPolicy
Bypass` or `-EncodedCommand`; this is what they would see.

## Alternatives

[PowerToys Awake](https://learn.microsoft.com/windows/powertoys/awake) does
the same from Windows, with options such as keeping the screen on, if you can
install PowerToys.

## Licence

[MIT](LICENSE)
