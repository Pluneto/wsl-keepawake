# KeepAwake tray icon. Right-click: keep the system awake until turned off or
# for 1/2/4 hours, or Off. The screen still turns off and locks as usual.
# Green = holding, grey = off, orange = the hold was lost and could not be renewed.
# The hold is checked every 10 s and renewed if needed (see KeepHeld).
# -TestSeconds n makes every timer last n seconds (for testing expiry).
# Lint: the functions below are internal to the tray, so -WhatIf support would add nothing.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Scope = 'Function', Target = '*')]
# Lint: TestSeconds is used inside Set-On, which the analyzer does not follow.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'TestSeconds')]
param([int]$TestSeconds = 0)
$ProgressPreference = 'SilentlyContinue'

# One tray per user session.
$mutex = New-Object System.Threading.Mutex($false, 'Local\KeepAwakeTray')
if (-not $mutex.WaitOne(0)) { exit 0 }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace KeepAwake -Name Power -MemberDefinition @'
public const uint ES_CONTINUOUS      = 0x80000000u;
public const uint ES_SYSTEM_REQUIRED = 0x00000001u;
[DllImport("kernel32.dll", SetLastError = true)]
public static extern uint SetThreadExecutionState(uint esFlags);
[DllImport("powrprof.dll")]
static extern uint CallNtPowerInformation(int level, System.IntPtr inBuf, uint inLen, out uint state, uint outLen);
// True if Windows has a system-required request from any program (16 = SystemExecutionState).
public static bool IsHeld() {
    uint state;
    return CallNtPowerInformation(16, System.IntPtr.Zero, 0, out state, 4) == 0 && (state & ES_SYSTEM_REQUIRED) != 0;
}
// Windows can cancel a request (after a while on battery, or on lid close) without
// telling us, and does not give it back when plugged in again. So replace a lost one.
// This does not get past the battery limit: tested, it still sleeps after about 8 min.
// Clear first, so that it counts as a new request. Call on the holding thread.
public static bool KeepHeld() {
    if (!IsHeld()) {
        SetThreadExecutionState(ES_CONTINUOUS);
        SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED);
    }
    return IsHeld();
}
'@
$P = [KeepAwake.Power]

function New-DotIcon([System.Drawing.Color]$color) {
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $color), 1, 1, 14, 14)
    $g.DrawEllipse((New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 1.5), 1, 1, 14, 14)
    $g.Dispose()
    [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}
$iconOn  = New-DotIcon ([System.Drawing.Color]::FromArgb(46, 160, 67))   # green
$iconLost = New-DotIcon ([System.Drawing.Color]::FromArgb(230, 140, 0)) # orange
$iconOff = New-DotIcon ([System.Drawing.Color]::FromArgb(128, 128, 128)) # grey

$tray  = New-Object System.Windows.Forms.NotifyIcon
$menu  = New-Object System.Windows.Forms.ContextMenuStrip
$timer = New-Object System.Windows.Forms.Timer
$watch = New-Object System.Windows.Forms.Timer
$watch.Interval = 10000
$script:onText = ''

function Set-Off {
    $timer.Stop()
    $watch.Stop()
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
    $tray.Icon = $iconOff
    $tray.Text = 'KeepAwake: off'
    foreach ($i in $menu.Items) { if ($i -is [System.Windows.Forms.ToolStripMenuItem]) { $i.Checked = $false } }
    $itemOff.Checked = $true
}

# Renew the hold if needed, and show whether Windows really has it.
function Update-Hold {
    if ($P::KeepHeld()) {
        $tray.Icon = $iconOn
        $tray.Text = $script:onText
    } else {
        $tray.Icon = $iconLost
        $tray.Text = 'KeepAwake: hold lost, retrying'
    }
}

function Set-On($item, [int]$hours) {
    $timer.Stop()
    if ($P::SetThreadExecutionState($P::ES_CONTINUOUS -bor $P::ES_SYSTEM_REQUIRED) -eq 0) {
        Set-Off
        $tray.ShowBalloonTip(5000, 'KeepAwake', 'Windows refused the keep-awake request.', 'Error')
        return
    }
    if ($hours -gt 0) {
        $seconds = if ($TestSeconds -gt 0) { $TestSeconds } else { $hours * 3600 }
        $timer.Interval = $seconds * 1000
        $timer.Start()
        $script:onText = 'KeepAwake: on until ' + (Get-Date).AddSeconds($seconds).ToString('HH:mm')
    } else {
        $script:onText = 'KeepAwake: on until turned off'
    }
    $tray.Icon = $iconOn
    $tray.Text = $script:onText
    $watch.Start()
    foreach ($i in $menu.Items) { if ($i -is [System.Windows.Forms.ToolStripMenuItem]) { $i.Checked = $false } }
    $item.Checked = $true
}

function Add-Item([string]$text, [scriptblock]$action) {
    $item = New-Object System.Windows.Forms.ToolStripMenuItem $text
    $item.add_Click($action)
    [void]$menu.Items.Add($item)
    $item
}

[void](Add-Item 'Keep awake until turned off' { Set-On $this 0 })
[void](Add-Item 'Keep awake for 1 hour'       { Set-On $this 1 })
[void](Add-Item 'Keep awake for 2 hours'      { Set-On $this 2 })
[void](Add-Item 'Keep awake for 4 hours'      { Set-On $this 4 })
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$itemOff = Add-Item 'Off' { Set-Off }
[void](Add-Item 'Exit' { [System.Windows.Forms.Application]::Exit() })

$timer.add_Tick({
    Set-Off
    $tray.ShowBalloonTip(5000, 'KeepAwake', 'Timer ended. Normal sleep settings apply again.', 'Info')
})

$watch.add_Tick({ Update-Hold })

$tray.ContextMenuStrip = $menu
$tray.Visible = $true
Set-Off

try {
    [System.Windows.Forms.Application]::Run()
} finally {
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
    $timer.Dispose()
    $watch.Dispose()
    $tray.Visible = $false
    $tray.Dispose()
    $mutex.ReleaseMutex()
}
