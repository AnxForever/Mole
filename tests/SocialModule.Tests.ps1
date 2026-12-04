BeforeAll {
    $script:WindowsDir = Split-Path -Parent $PSScriptRoot
    . "$script:WindowsDir\modules\social\common.ps1"
    . "$script:WindowsDir\modules\wechat\module.ps1"
    . "$script:WindowsDir\modules\qq\module.ps1"
    . "$script:WindowsDir\lib\core\base.ps1"
    . "$script:WindowsDir\lib\core\log.ps1"
    . "$script:WindowsDir\lib\core\file_ops.ps1"
    . "$script:WindowsDir\lib\clean\cache_guard.ps1"
}

Describe 'Social module M0 status' {
    BeforeEach {
        Mock Get-Process { @() }
    }

    It 'Discovers a custom WeChat data root and account directories without reading files' {
        $root = Join-Path $TestDrive 'xwechat_files'
        New-Item -ItemType Directory -Path (Join-Path $root 'wxid_test_001') -Force | Out-Null
        $canary = Join-Path $root 'wxid_test_001\keep.bin'
        Set-Content -LiteralPath $canary -Value 'unchanged'

        $status = Get-MoleWeChatStatus -DataRoot $root

        $status.Running | Should -BeFalse
        $status.DataRootExists | Should -BeTrue
        $status.AccountNames | Should -Contain 'wxid_test_001'
        Get-Content -LiteralPath $canary | Should -Be 'unchanged'
    }

    It 'Reports a running WeChat process and its path' {
        Mock Get-Process { [pscustomobject]@{ ProcessName = 'Weixin'; Id = 42; Path = 'D:\Weixin\Weixin.exe' } } -ParameterFilter { $Name -eq 'Weixin' }

        $status = Get-MoleWeChatStatus -DataRoot (Join-Path $TestDrive 'missing')

        $status.Running | Should -BeTrue
        $status.ProcessCount | Should -Be 1
        $status.ProcessPath | Should -Be 'D:\Weixin\Weixin.exe'
    }

    It 'Reports QQ status from a custom Tencent Files root' {
        $root = Join-Path $TestDrive 'Tencent Files'
        New-Item -ItemType Directory -Path $root -Force | Out-Null

        $status = Get-MoleQQStatus -DataRoot $root

        $status.App | Should -Be 'qq'
        $status.Running | Should -BeFalse
        $status.DataRootExists | Should -BeTrue
        $status.DataRoot | Should -Be $root
    }

    It 'Marks a reparse-point data root without traversing it' {
        $target = Join-Path $TestDrive 'qq-target'
        $link = Join-Path $TestDrive 'qq-link'
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        New-Item -ItemType Junction -Path $link -Target $target | Out-Null

        $status = Get-MoleQQStatus -DataRoot $link

        $status.DataRootExists | Should -BeTrue
        $status.DataRootIsReparsePoint | Should -BeTrue
    }

    It 'Produces machine-readable status without mutating the data root' {
        $root = Join-Path $TestDrive 'wechat-json'
        New-Item -ItemType Directory -Path (Join-Path $root 'wxid_json') -Force | Out-Null

        $json = Get-MoleWeChatStatus -DataRoot $root | ConvertTo-Json -Depth 6
        $decoded = $json | ConvertFrom-Json

        $decoded.app | Should -Be 'wechat'
        $decoded.DataRootExists | Should -BeTrue
        $decoded.AccountNames | Should -Contain 'wxid_json'
    }
}

Describe 'QQ cache cleanup' {
    BeforeEach {
        $script:SavedQQWhitelist = $script:Config.WhitelistFile
        $script:Config.WhitelistFile = Join-Path $TestDrive 'qq-whitelist.txt'
        Set-Content -LiteralPath $script:Config.WhitelistFile -Value '# no exclusions'
        $script:ExportListFile = Join-Path $TestDrive 'qq-clean-list.txt'
        Mock Get-Process { @() }
        Set-DryRunMode -Enabled $true
    }
    AfterEach {
        $script:Config.WhitelistFile = $script:SavedQQWhitelist
        Set-DryRunMode -Enabled $true
    }

    It 'Plans only exact cache and log targets, never databases or profile stores' {
        $root = Join-Path $TestDrive 'qq-plan'
        $electron = Join-Path $TestDrive 'qq-electron'
        $nt = Join-Path $root 'Tencent Files\nt_qq\global'
        New-Item -ItemType Directory -Path (Join-Path $electron 'Cache'), (Join-Path $electron 'Local Storage'), (Join-Path $nt 'nt_data\Log'), (Join-Path $nt 'nt_data\WeatherBgCache'), (Join-Path $nt 'nt_db') -Force | Out-Null

        $plan = @(Get-MoleQQCleanupPlan -DataRoot $root -ElectronRoot $electron)

        $plan.Path | Should -Contain (Join-Path $electron 'Cache')
        $plan.Path | Should -Contain (Join-Path $nt 'nt_data\WeatherBgCache')
        $plan.Path | Should -Not -Contain (Join-Path $electron 'Local Storage')
        $plan.Path | Should -Not -Contain (Join-Path $nt 'nt_db')
    }

    It 'Dry-run lists the plan without deleting canaries' {
        $root = Join-Path $TestDrive 'qq-dry'
        $electron = Join-Path $TestDrive 'qq-dry-electron'
        New-Item -ItemType Directory -Path (Join-Path $electron 'Cache') -Force | Out-Null
        $canary = Join-Path $electron 'Cache\keep.bin'
        Set-Content -LiteralPath $canary -Value 'keep'

        $result = Invoke-MoleQQCleanup -DataRoot $root -ElectronRoot $electron -DryRun

        $result.Success | Should -BeTrue
        Test-Path -LiteralPath $canary | Should -BeTrue
    }

    It 'Real cleanup removes cache contents but preserves profile stores and databases' {
        $root = Join-Path $TestDrive 'qq-real'
        $electron = Join-Path $TestDrive 'qq-real-electron'
        $nt = Join-Path $root 'Tencent Files\nt_qq\global'
        New-Item -ItemType Directory -Path (Join-Path $electron 'Cache'), (Join-Path $electron 'Local Storage'), (Join-Path $nt 'nt_data\Log'), (Join-Path $nt 'nt_db') -Force | Out-Null
        $cacheFile = Join-Path $electron 'Cache\cache.bin'
        $profileFile = Join-Path $electron 'Local Storage\keep.bin'
        $databaseFile = Join-Path $nt 'nt_db\login.db'
        $oldLog = Join-Path $nt 'nt_data\Log\old.log'
        $newLog = Join-Path $nt 'nt_data\Log\new.log'
        foreach ($path in @($cacheFile, $profileFile, $databaseFile, $oldLog, $newLog)) { Set-Content -LiteralPath $path -Value 'x' }
        (Get-Item -LiteralPath $oldLog).LastWriteTime = (Get-Date).AddDays(-30)
        (Get-Item -LiteralPath $oldLog).CreationTime = (Get-Date).AddDays(-30)

        $result = Invoke-MoleQQCleanup -DataRoot $root -ElectronRoot $electron

        $result.Success | Should -BeTrue
        Test-Path -LiteralPath $cacheFile | Should -BeFalse
        Test-Path -LiteralPath $oldLog | Should -BeFalse
        Test-Path -LiteralPath $newLog | Should -BeTrue
        Test-Path -LiteralPath $profileFile | Should -BeTrue
        Test-Path -LiteralPath $databaseFile | Should -BeTrue
    }

    It 'Refuses real cleanup while QQ is running' {
        $root = Join-Path $TestDrive 'qq-running'
        $electron = Join-Path $TestDrive 'qq-running-electron'
        New-Item -ItemType Directory -Path (Join-Path $electron 'Cache') -Force | Out-Null
        $canary = Join-Path $electron 'Cache\keep.bin'
        Set-Content -LiteralPath $canary -Value 'keep'
        Mock Get-Process { [pscustomobject]@{ ProcessName = 'QQ'; Id = 42; Path = 'D:\QQ.exe' } } -ParameterFilter { $Name -eq 'QQ' }

        $result = Invoke-MoleQQCleanup -DataRoot $root -ElectronRoot $electron

        $result.Success | Should -BeFalse
        Test-Path -LiteralPath $canary | Should -BeTrue
    }
}
