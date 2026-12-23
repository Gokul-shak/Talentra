# Continuous backup (WAL archiving) for a local PostgreSQL server on Windows.
#
#   powershell -File scripts\continuous_backup.ps1 -Configure    # writes the settings; restart PostgreSQL after it
#   powershell -File scripts\continuous_backup.ps1 -BaseBackup   # full backup, needed before the archive can restore anything
#   powershell -File scripts\continuous_backup.ps1 -Status
#
# Restart from an administrator PowerShell window: Restart-Service postgresql-x64-19
# Each -BaseBackup keeps the newest two full backups, and deletes archived log files that
# neither of them needs. Run it weekly: until then the archive keeps growing.
# Undo with: ALTER SYSTEM RESET archive_mode; (also archive_command, archive_timeout), then restart.
#
# Backups are on the same disk as the database, so they do not survive a disk failure.
param(
    [switch]$Configure, [switch]$BaseBackup, [switch]$Status,
    [string]$Folder = "$env:ProgramData\Talentra\backup",
    [string]$ServiceAccount = 'NT AUTHORITY\NETWORK SERVICE',
    [string]$HostName = 'localhost', [int]$Port = 5432, [string]$User = 'postgres',
    [string]$Bin = "$env:ProgramFiles\PostgreSQL\19\bin"
)
$ErrorActionPreference = 'Stop'
if ($Folder -match "\s|'") { throw 'The backup folder path must not contain spaces or quotes.' }
$wal = Join-Path $Folder 'wal'
$base = Join-Path $Folder 'base'
$connection = @('-w', '-h', $HostName, '-p', $Port, '-U', $User)

function Invoke-Sql([string]$Sql) {
    $result = $Sql | & "$Bin\psql.exe" -X -At -v ON_ERROR_STOP=1 @connection -d postgres
    if ($LASTEXITCODE) { throw 'psql failed.' }
    $result
}

if ($Configure) {
    New-Item -ItemType Directory -Force $wal, $base | Out-Null
    # The files hold every change to the database, so only you, the server and administrators may open them.
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    & icacls $Folder /inheritance:r /grant:r "${me}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' "${ServiceAccount}:(OI)(CI)M" | Out-Null
    if ($LASTEXITCODE) { throw 'Could not set the folder permissions.' }
    & compact /c "/s:$Folder" | Out-Null  # mostly empty log files take little space this way

    # Succeeds only if the file is stored, or an identical copy already is. Never overwrites.
    $command = "if exist `"$wal\%f`" (fc /b `"%p`" `"$wal\%f`" >nul) else (copy /b `"%p`" `"$wal\%f.tmp`" >nul && move /y `"$wal\%f.tmp`" `"$wal\%f`" >nul)"
    Invoke-Sql @"
ALTER SYSTEM SET archive_mode = 'on';
ALTER SYSTEM SET archive_timeout = '300s';
ALTER SYSTEM SET archive_command = '$command';
"@ | Out-Null
    Write-Output "Settings saved. Restart PostgreSQL, then run -BaseBackup. Archive: $wal"
}

if ($BaseBackup) {
    if ((Invoke-Sql 'SHOW archive_mode') -ne 'on') { throw 'archive_mode is off. Run -Configure and restart PostgreSQL first.' }
    $target = Join-Path $base (Get-Date -Format 'yyyyMMdd_HHmmss')
    & "$Bin\pg_basebackup.exe" @connection -D $target -X none -c fast
    if ($LASTEXITCODE) { throw 'pg_basebackup failed.' }
    & "$Bin\pg_verifybackup.exe" -n $target
    if ($LASTEXITCODE) { throw "The backup in $target did not verify." }

    $all = @(Get-ChildItem $base -Directory | Where-Object Name -match '^\d{8}_\d{6}$' | Sort-Object Name -Descending)
    $all | Select-Object -Skip 2 | Remove-Item -Recurse -Force
    $oldest = ($all | Select-Object -First 2 | Select-Object -Last 1).FullName
    $start = Select-String -Path "$oldest\backup_label" -Pattern 'START WAL LOCATION: .*\(file ([0-9A-F]{24})\)'
    & "$Bin\pg_archivecleanup.exe" $wal $start.Matches[0].Groups[1].Value
    if ($LASTEXITCODE) { throw 'pg_archivecleanup failed.' }
    Write-Output "Full backup verified: $target"
}

if ($Status) {
    Invoke-Sql "SELECT 'archive_mode: ' || current_setting('archive_mode') || chr(10) || 'archived: ' || archived_count || ', failed: ' || failed_count || chr(10) || 'last archived: ' || coalesce(last_archived_wal || ' at ' || last_archived_time, 'none') || chr(10) || 'last failure: ' || coalesce(last_failed_time::text, 'none') FROM pg_stat_archiver"
}
