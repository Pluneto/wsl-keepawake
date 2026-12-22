# Started by `awake`. Holds the system awake until its stdin closes, then releases.
# Every 10 s it checks the hold and renews it if needed (see KeepHeld).
$ProgressPreference = 'SilentlyContinue'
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

if ($P::SetThreadExecutionState($P::ES_CONTINUOUS -bor $P::ES_SYSTEM_REQUIRED) -eq 0) {
    [Console]::Out.WriteLine('error: SetThreadExecutionState refused'); exit 1
}
[Console]::Out.WriteLine("ready $PID")
try {
    $stdin = [Console]::OpenStandardInput()
    $buffer = New-Object byte[] 256
    do {
        $read = $stdin.ReadAsync($buffer, 0, $buffer.Length)
        while (-not $read.Wait(10000)) { [void]$P::KeepHeld() }
    } while ($read.Result -gt 0)
} finally {
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
}
