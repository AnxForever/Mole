#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status', 'clean')]
    [string]$Action = 'status',

    [Alias('data-root')]
    [string]$DataRoot,

    [Alias('electron-root')]
    [string]$ElectronRoot,

    [Alias('dry-run')]
    [switch]$DryRun,

    [switch]$Json,

    [Alias('h')]
    [switch]$ShowHelp,

    [Alias('d')]
    [switch]$DebugMode
)

Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$root\modules\social\common.ps1"
. "$root\modules\qq\module.ps1"

if ($ShowHelp) {
    Show-MoleQQHelp
    exit 0
}

if ($Action -eq 'clean') {
    . "$root\lib\core\base.ps1"
    . "$root\lib\core\log.ps1"
    . "$root\lib\core\file_ops.ps1"
    . "$root\lib\clean\cache_guard.ps1"
    $script:ExportListFile = Join-Path $script:Config.ConfigPath 'qq-clean-list.txt'
    $result = Invoke-MoleQQCleanup -DataRoot $DataRoot -ElectronRoot $ElectronRoot -DryRun:$DryRun
    if (-not $result.Success) { exit 1 }
    exit 0
}

$status = Get-MoleQQStatus -DataRoot $DataRoot
if ($Json) {
    $status | ConvertTo-Json -Depth 6
}
else {
    Show-MoleQQStatus -Status $status
}
exit 0
