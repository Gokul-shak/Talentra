# Registers a daily Windows task that loads the analytics tables and refreshes the reports.
#
#   powershell -File scripts\schedule_report_refresh.ps1              # every day at 02:00
#   powershell -File scripts\schedule_report_refresh.ps1 -At 23:30
#   powershell -File scripts\schedule_report_refresh.ps1 -Remove
#
# The task runs as you, while you are signed in, and starts late if the computer was off.
# It reads the password from %APPDATA%\postgresql\pgpass.conf. Needs database/analytics_refresh.sql.
param(
    [string]$At = '02:00',
    [string]$HostName = 'localhost',
    [int]$Port = 5432,
    [string]$User = 'postgres',
    [string]$Database = 'talentra',
    [string]$Psql,
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'
$taskName = 'Talentra report refresh'

if ($Remove) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    Write-Output "Removed '$taskName'."
    return
}

if (-not $Psql) {
    $found = Get-Command psql.exe -ErrorAction SilentlyContinue
    if ($found) { $Psql = $found.Source }
    else {
        $Psql = Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe" |
            Sort-Object { [double]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty FullName
    }
}
if (-not $Psql -or -not (Test-Path $Psql)) { throw 'psql.exe was not found. Pass its path with -Psql.' }

$logFolder = Join-Path $env:LOCALAPPDATA 'Talentra'
New-Item -ItemType Directory -Force $logFolder | Out-Null
$log = Join-Path $logFolder 'report_refresh.log'

$arguments = "-X -w -h $HostName -p $Port -U $User -d $Database -v ON_ERROR_STOP=1 -L `"$log`" " +
    '-c "SELECT now() AS refreshed_at, * FROM analytics.fn_refresh_reports()"'
$action = New-ScheduledTaskAction -Execute $Psql -Argument $arguments
$trigger = New-ScheduledTaskTrigger -Daily -At $At
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2)
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Force `
    -Description 'Loads the Talentra analytics tables and refreshes the three report views.' | Out-Null
Write-Output "Scheduled '$taskName' every day at $At. Log: $log"
