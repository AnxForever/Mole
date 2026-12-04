#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status')]
    [string]$Action = 'status',

    [Alias('data-root')]
    [string]$DataRoot,

    [switch]$Json,

    [Alias('h')]
    [switch]$ShowHelp,

    [Alias('d')]
    [switch]$DebugMode
)

Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$root\modules\social\common.ps1"
. "$root\modules\wechat\module.ps1"

if ($ShowHelp) {
    Show-MoleWeChatHelp
    exit 0
}

$status = Get-MoleWeChatStatus -DataRoot $DataRoot
if ($Json) {
    $status | ConvertTo-Json -Depth 6
}
else {
    Show-MoleWeChatStatus -Status $status
}
exit 0
