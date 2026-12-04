#Requires -Version 5.1
Set-StrictMode -Version Latest

if ((Get-Variable -Name 'MOLE_SOCIAL_COMMON_LOADED' -Scope Script -ErrorAction SilentlyContinue) -and $script:MOLE_SOCIAL_COMMON_LOADED) { return }
$script:MOLE_SOCIAL_COMMON_LOADED = $true

function Get-MoleSocialProcesses {
    param([string[]]$Names)

    $result = @()
    foreach ($name in $Names) {
        $result += @(Get-Process -Name $name -ErrorAction SilentlyContinue | ForEach-Object {
            [pscustomobject]@{
                Name = $_.ProcessName
                Id = $_.Id
                Path = $_.Path
            }
        })
    }
    return @($result | Sort-Object Name, Id)
}

function Get-MoleSocialPathState {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return [pscustomobject]@{ Path = ''; Exists = $false; IsDirectory = $false; IsReparsePoint = $false }
    }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        return [pscustomobject]@{
            Path = $item.FullName
            Exists = $true
            IsDirectory = [bool]$item.PSIsContainer
            IsReparsePoint = (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)
        }
    }
    catch {
        return [pscustomobject]@{ Path = $Path; Exists = $false; IsDirectory = $false; IsReparsePoint = $false }
    }
}

function Get-MoleSocialCommandPath {
    param([string[]]$Names)

    foreach ($name in $Names) {
        $command = Get-Command -Name $name -CommandType Application,ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $command) { return $command.Source }
    }
    return ''
}

function Show-MoleSocialStatus {
    param(
        [string]$Title,
        [hashtable]$Status,
        [string[]]$DetailNames = @()
    )

    Write-Host ""
    Write-Host $Title
    Write-Host ('=' * $Title.Length)
    Write-Host "Installed: $(if ($Status.Installed) { 'yes' } else { 'no' })"
    Write-Host "Running: $(if ($Status.Running) { 'yes' } else { 'no' })"
    if ($Status.ProcessPath) { Write-Host "Process path: $($Status.ProcessPath)" }
    if ($Status.DataRoot) { Write-Host "Data root: $($Status.DataRoot)" }
    Write-Host "Data root found: $(if ($Status.DataRootExists) { 'yes' } else { 'no' })"
    if ($Status.DataRootIsReparsePoint) { Write-Host "Data root is a reparse point: yes" }
    foreach ($name in $DetailNames) {
        if ($Status.ContainsKey($name) -and $null -ne $Status[$name]) {
            Write-Host "${name}: $($Status[$name])"
        }
    }
    Write-Host ""
}
