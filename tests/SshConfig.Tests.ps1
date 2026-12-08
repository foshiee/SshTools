[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force

    $sample = @(
        '# my hosts'
        'Host web1'
        '    HostName 10.0.0.5'
        '    User admin'
        '    Port 2222'
        ''
        'Host db1 db2'
        '    HostName=10.0.0.6'
        '    IdentityFile "~/.ssh/my key"'
        ''
        'Match host *.internal'
        '    User ignored'
        ''
        '# defaults'
        'Host *'
        '    ServerAliveInterval 60'
        '    User fallback'
    )

    function New-ConfigFile {
        param([string[]]$Lines = $sample, [string]$Newline = "`n")
        $path = Join-Path (New-TestDirectory) 'config'
        [IO.File]::WriteAllText($path, ($Lines -join $Newline) + $Newline)
        $path
    }
}

Describe 'Get-SshHostConfig' {
    It 'reads Host blocks and their options' {
        $web = Get-SshHostConfig web1 -Path (New-ConfigFile)
        $web.HostName | Should -Be '10.0.0.5'
        $web.User | Should -Be 'admin'
        $web.Port | Should -Be '2222'
    }

    It 'supports Key=Value syntax and quoted values' {
        $db = Get-SshHostConfig db1 -Path (New-ConfigFile)
        $db.Host | Should -Be 'db1 db2'
        $db.HostName | Should -Be '10.0.0.6'
        $db.IdentityFile | Should -Be '~/.ssh/my key'
    }

    It "doesn't attribute Match block options to the previous Host" {
        (Get-SshHostConfig db1 -Path (New-ConfigFile)).User | Should -BeNullOrEmpty
    }

    It 'filters with wildcards and returns everything by default' {
        $path = New-ConfigFile
        @(Get-SshHostConfig -Path $path) | Should -HaveCount 3
        @(Get-SshHostConfig 'db*' -Path $path) | Should -HaveCount 1
    }

    It 'returns nothing for a missing file' {
        Get-SshHostConfig -Path (Join-Path $TestDrive 'nope') | Should -BeNullOrEmpty
    }
}

Describe 'Add-SshHostConfig' {
    It 'inserts the new block above Host * and its comment' {
        $path = New-ConfigFile
        Add-SshHostConfig web2 10.0.0.7 -User deploy -Port 2200 -Path $path | Out-Null
        $lines = Get-Content $path
        $at = [array]::IndexOf($lines, 'Host web2')
        $at | Should -BeLessThan ([array]::IndexOf($lines, '# defaults'))
        $lines[$at..($at + 3)] | Should -Be @('Host web2', '    HostName 10.0.0.7', '    User deploy', '    Port 2200')
    }

    It 'appends when there is no Host * block' {
        $path = New-ConfigFile -Lines @('Host a', '    HostName 1.2.3.4')
        Add-SshHostConfig b 5.6.7.8 -Path $path | Out-Null
        Get-Content $path | Should -Be @('Host a', '    HostName 1.2.3.4', '', 'Host b', '    HostName 5.6.7.8')
    }

    It 'creates the file and folder if needed' {
        $path = Join-Path (New-TestDirectory) 'sub\config'
        Add-SshHostConfig new 1.1.1.1 -Path $path | Out-Null
        Get-Content $path | Should -Be @('Host new', '    HostName 1.1.1.1')
    }

    It 'adds IdentitiesOnly with an IdentityFile, and other options' {
        $path = New-ConfigFile -Lines @()
        $result = Add-SshHostConfig k 1.1.1.1 -IdentityFile '~/.ssh/work key' -Option @{ ForwardAgent = 'no' } -Path $path
        $result.IdentityFile | Should -Be '~/.ssh/work key'
        $result.Options['IdentitiesOnly'] | Should -Be 'yes'
        $result.Options['ForwardAgent'] | Should -Be 'no'
        Get-Content $path | Should -Contain '    IdentityFile "~/.ssh/work key"'
    }

    It 'refuses to replace an existing host without -Force' {
        { Add-SshHostConfig web1 10.0.0.9 -Path (New-ConfigFile) } | Should -Throw '*already in*'
    }

    It 'replaces an existing host with -Force' {
        $path = New-ConfigFile
        Add-SshHostConfig web1 10.0.0.9 -Force -Path $path | Out-Null
        $web = Get-SshHostConfig web1 -Path $path
        $web.HostName | Should -Be '10.0.0.9'
        $web.User | Should -BeNullOrEmpty
        @(Get-SshHostConfig -Path $path) | Should -HaveCount 3
    }

    It 'refuses to replace a block shared with other hosts' {
        { Add-SshHostConfig db1 10.0.0.9 -Force -Path (New-ConfigFile) } | Should -Throw '*shares an entry*'
    }

    It 'keeps Windows line endings and writes no byte-order mark' {
        $path = New-ConfigFile -Newline "`r`n"
        Add-SshHostConfig web2 10.0.0.7 -Path $path | Out-Null
        $bytes = [IO.File]::ReadAllBytes($path)
        $bytes[0] | Should -Not -Be 0xEF
        $text = [Text.Encoding]::UTF8.GetString($bytes)
        ($text -replace "`r`n", '') | Should -Not -Match "`n"
    }

    It 'changes nothing with -WhatIf' {
        $path = New-ConfigFile
        $before = [IO.File]::ReadAllText($path)
        Add-SshHostConfig web2 10.0.0.7 -Path $path -WhatIf
        [IO.File]::ReadAllText($path) | Should -BeExactly $before
    }
}
