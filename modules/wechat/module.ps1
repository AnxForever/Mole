#Requires -Version 5.1
Set-StrictMode -Version Latest

if ((Get-Variable -Name 'MOLE_WECHAT_MODULE_LOADED' -Scope Script -ErrorAction SilentlyContinue) -and $script:MOLE_WECHAT_MODULE_LOADED) { return }
$script:MOLE_WECHAT_MODULE_LOADED = $true

$script:MoleWeChatModuleRoot = $PSScriptRoot

function Get-MoleWeChatStatus {
    param([string]$DataRoot)

    $processes = @(Get-MoleSocialProcesses -Names @('Weixin', 'WeChat'))
    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        $candidates += $DataRoot
    }
    elseif (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        $candidates += (Join-Path $env:USERPROFILE 'Documents\xwechat_files')
    }

    $selectedRoot = ''
    $rootState = $null
    foreach ($candidate in $candidates) {
        $state = Get-MoleSocialPathState -Path $candidate
        if ($state.Exists) {
            $selectedRoot = $state.Path
            $rootState = $state
            break
        }
    }

    $accounts = @()
    if ($null -ne $rootState -and $rootState.Exists -and $rootState.IsDirectory -and -not $rootState.IsReparsePoint) {
        $accounts = @(Get-ChildItem -LiteralPath $rootState.Path -Directory -Filter 'wxid_*' -Force -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Name } | Sort-Object)
    }

    $processPath = ''
    if ($processes.Count -gt 0) { $processPath = [string]$processes[0].Path }
    $python = Get-MoleSocialCommandPath -Names @('python', 'python3', 'py')
    $wxlens = Join-Path $script:MoleWeChatModuleRoot 'core\wxlens'

    return @{
        App = 'wechat'
        Installed = ($processes.Count -gt 0 -or $null -ne $rootState)
        Running = ($processes.Count -gt 0)
        ProcessCount = $processes.Count
        ProcessPath = $processPath
        DataRootCandidates = @($candidates)
        DataRoot = $selectedRoot
        DataRootExists = ($null -ne $rootState -and $rootState.Exists)
        DataRootIsReparsePoint = ($null -ne $rootState -and $rootState.IsReparsePoint)
        AccountNames = @($accounts)
        PythonPath = $python
        WxLensPath = $wxlens
        WxLensAvailable = (Test-Path -LiteralPath $wxlens)
    }
}

function Show-MoleWeChatHelp {
    Write-Host ""
    Write-Host "mo wechat - Inspect the local WeChat integration"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  mo wechat status [--data-root <path>] [--json]"
    Write-Host ""
    Write-Host "Options:"
    Write-Host "  --data-root <path>  Use a custom xwechat_files directory"
    Write-Host "  --json              Print machine-readable status"
    Write-Host "  --debug             Show detailed operation logs"
    Write-Host "  --help              Show this help"
    Write-Host ""
    Write-Host "M0 is read-only: it does not read databases, acquire keys, or delete files."
    Write-Host ""
}

function Show-MoleWeChatStatus {
    param([hashtable]$Status)

    Show-MoleSocialStatus -Title 'WeChat Integration Status' -Status $Status -DetailNames @(
        'ProcessCount', 'AccountNames', 'PythonPath', 'WxLensAvailable'
    )
}
