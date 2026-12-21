# Started by `awake`. Holds the system awake until its stdin closes, then releases.
$ProgressPreference = 'SilentlyContinue'
Add-Type -Namespace KeepAwake -Name Power -MemberDefinition @'
public const uint ES_CONTINUOUS      = 0x80000000u;
public const uint ES_SYSTEM_REQUIRED = 0x00000001u;
[DllImport("kernel32.dll", SetLastError = true)]
public static extern uint SetThreadExecutionState(uint esFlags);
'@
$P = [KeepAwake.Power]

if ($P::SetThreadExecutionState($P::ES_CONTINUOUS -bor $P::ES_SYSTEM_REQUIRED) -eq 0) {
    [Console]::Out.WriteLine('error: SetThreadExecutionState refused'); exit 1
}
[Console]::Out.WriteLine("ready $PID")
try {
    while ($null -ne [Console]::In.ReadLine()) { }
} finally {
    [void]$P::SetThreadExecutionState($P::ES_CONTINUOUS)
}
