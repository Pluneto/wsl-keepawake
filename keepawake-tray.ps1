# KeepAwake tray icon. Right-click: keep the system awake until turned off or
# for 1/2/4 hours, or Off. The screen still turns off and locks as usual.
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
$iconOff = New-DotIcon ([System.Drawing.Color]::FromArgb(128, 128, 128)) # grey

$tray  = New-Object System.Windows.Forms.NotifyIcon
$menu  = New-Object System.Windows.Forms.ContextMenuStrip
$timer = New-Object System.Windows.Forms.Timer

function Set-Off {
    $timer.Stop()
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
    $tray.Icon = $iconOff
    $tray.Text = 'KeepAwake: off'
    foreach ($i in $menu.Items) { if ($i -is [System.Windows.Forms.ToolStripMenuItem]) { $i.Checked = $false } }
    $itemOff.Checked = $true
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
        $tray.Text = 'KeepAwake: on until ' + (Get-Date).AddSeconds($seconds).ToString('HH:mm')
    } else {
        $tray.Text = 'KeepAwake: on until turned off'
    }
    $tray.Icon = $iconOn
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

$tray.ContextMenuStrip = $menu
$tray.Visible = $true
Set-Off

try {
    [System.Windows.Forms.Application]::Run()
} finally {
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
    $timer.Dispose()
    $tray.Visible = $false
    $tray.Dispose()
    $mutex.ReleaseMutex()
}
