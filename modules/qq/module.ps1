#Requires -Version 5.1
Set-StrictMode -Version Latest

if ((Get-Variable -Name 'MOLE_QQ_MODULE_LOADED' -Scope Script -ErrorAction SilentlyContinue) -and $script:MOLE_QQ_MODULE_LOADED) { return }
$script:MOLE_QQ_MODULE_LOADED = $true

function Get-MoleQQStatus {
    param([string]$DataRoot)

    $processes = @(Get-MoleSocialProcesses -Names @('QQ'))
    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        $candidates += $DataRoot
    }
    else {
        if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
            $candidates += (Join-Path $env:USERPROFILE 'Documents\Tencent Files')
        }
        if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            $candidates += (Join-Path $env:LOCALAPPDATA 'Tencent\QQ')
        }
        if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
            $candidates += (Join-Path $env:APPDATA 'Tencent\QQ')
        }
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

    $processPath = ''
    if ($processes.Count -gt 0) { $processPath = [string]$processes[0].Path }

    return @{
        App = 'qq'
        Installed = ($processes.Count -gt 0 -or $null -ne $rootState)
        Running = ($processes.Count -gt 0)
        ProcessCount = $processes.Count
        ProcessPath = $processPath
        DataRootCandidates = @($candidates)
        DataRoot = $selectedRoot
        DataRootExists = ($null -ne $rootState -and $rootState.Exists)
        DataRootIsReparsePoint = ($null -ne $rootState -and $rootState.IsReparsePoint)
    }
}

function Resolve-MoleQQNtRoot {
    param([string]$DataRoot)

    if ([string]::IsNullOrWhiteSpace($DataRoot)) { return '' }
    $candidates = @(
        (Join-Path $DataRoot 'nt_qq\global'),
        (Join-Path $DataRoot 'Tencent Files\nt_qq\global'),
        $DataRoot
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $candidate 'nt_data') -PathType Container) {
            return [IO.Path]::GetFullPath($candidate)
        }
    }
    return ''
}

function Get-MoleQQCleanupPlan {
    param([string]$DataRoot, [string]$ElectronRoot)

    $targets = @()
    $addTarget = {
        param([string]$Path, [string]$Description, [string]$Kind)
        $state = Get-MoleSocialPathState -Path $Path
        if (-not $state.Exists) { return }
        if ($state.IsReparsePoint) {
            $targets += [pscustomobject]@{ Path = $state.Path; Description = $Description; Kind = $Kind; Eligible = $false; Reason = 'reparse point' }
            return
        }
        $targets += [pscustomobject]@{ Path = $state.Path; Description = $Description; Kind = $Kind; Eligible = $true; Reason = '' }
    }

    if ([string]::IsNullOrWhiteSpace($ElectronRoot) -and -not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $ElectronRoot = Join-Path $env:APPDATA 'QQ'
    }
    if (-not [string]::IsNullOrWhiteSpace($ElectronRoot)) {
        foreach ($name in @('Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache')) {
            . $addTarget (Join-Path $ElectronRoot $name) "QQ $name" 'Cache'
        }
        foreach ($name in @('log', 'Crashpad')) {
            . $addTarget (Join-Path $ElectronRoot $name) "QQ $name" 'Logs'
        }
    }

    $ntRoot = Resolve-MoleQQNtRoot -DataRoot $DataRoot
    if ($ntRoot) {
        . $addTarget (Join-Path $ntRoot 'nt_data\Log') 'QQ NT logs' 'Logs'
        . $addTarget (Join-Path $ntRoot 'nt_data\WeatherBgCache') 'QQ weather cache' 'Cache'
    }

    return @($targets)
}

function Invoke-MoleQQCleanup {
    param(
        [string]$DataRoot,
        [string]$ElectronRoot,
        [switch]$DryRun
    )

    $plan = @(Get-MoleQQCleanupPlan -DataRoot $DataRoot -ElectronRoot $ElectronRoot)
    if ($plan.Count -eq 0) {
        Write-Host 'No QQ cache directories found.'
        return [pscustomobject]@{ Success = $true; Targets = 0; Message = 'No QQ cache directories found.' }
    }

    $running = @(Get-MoleSocialProcesses -Names @('QQ'))
    if ($DryRun) {
        foreach ($target in $plan) {
            if ($target.Eligible) {
                Write-DryRun "$($target.Description): $($target.Path)"
                Add-DryRunListEntries -Description $target.Description -Paths @($target.Path)
            }
            else {
                Write-DryRun "$($target.Description): skipped ($($target.Reason))"
            }
        }
        return [pscustomobject]@{ Success = $true; Targets = $plan.Count; Message = 'Dry run complete.' }
    }

    if ($running.Count -gt 0) {
        Write-Warning 'QQ is running. Close QQ and retry; no files were removed.'
        return [pscustomobject]@{ Success = $false; Targets = $plan.Count; Message = 'QQ is running.' }
    }

    Reset-CleanupStats
    Set-DryRunMode -Enabled $false
    foreach ($target in $plan) {
        if (-not $target.Eligible) { continue }
        if ($target.Kind -eq 'Cache') {
            Clear-MoleAppCache -Path $target.Path -Description $target.Description -Processes @('QQ')
        }
        else {
            Clear-MoleOwnerLogs -Path $target.Path -Description $target.Description -Processes @('QQ')
        }
    }
    $stats = Get-CleanupStats
    Write-Host "QQ cache cleanup complete: $(Format-ByteSize -Bytes ($stats.TotalSizeKB * 1024)) across $($stats.FilesCleaned) items."
    return [pscustomobject]@{ Success = $true; Targets = $plan.Count; Message = 'Cleanup complete.' }
}

function Show-MoleQQHelp {
    Write-Host ""
    Write-Host "mo qq - Inspect and clean local QQ caches"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  mo qq status [--data-root <path>] [--json]"
    Write-Host "  mo qq clean [--data-root <path>] [--electron-root <path>] [--dry-run]"
    Write-Host ""
    Write-Host "Options:"
    Write-Host "  --data-root <path>      Use a custom Tencent Files directory"
    Write-Host "  --electron-root <path>  Use a custom Electron user-data directory"
    Write-Host "  --dry-run               Preview cache cleanup without deleting"
    Write-Host "  --json                  Print machine-readable status"
    Write-Host "  --debug                 Show detailed operation logs"
    Write-Host "  --help                  Show this help"
    Write-Host ""
    Write-Host "Cleanup never reads or deletes chat databases, credentials, or profile stores."
    Write-Host ""
}

function Show-MoleQQStatus {
    param([hashtable]$Status)

    Show-MoleSocialStatus -Title 'QQ Integration Status' -Status $Status -DetailNames @('ProcessCount')
}
