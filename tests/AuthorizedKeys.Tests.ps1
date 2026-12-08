[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
# Runs the remote commands that Copy-SshId and Remove-SshId send, against a local fake home
# directory: the Linux one through a real POSIX sh, the Windows one through powershell.exe.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $noShell = -not (Find-PosixShell)
    $notWindows = -not $OnWindows
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force

    $key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeKeyForTestsOnly alex@laptop'
    $otherKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAnotherFakeKey sam@desktop'
    $sh = Find-PosixShell

    function New-RemoteCommand {
        param([string]$Action, [string]$Key, [switch]$Windows)
        InModuleScope SshTools -Parameters @{ Action = $Action; Key = $Key; Windows = [bool]$Windows } {
            param($Action, $Key, $Windows)
            New-SshAuthorizedKeysCommand -Action $Action -Key $Key -Windows:$Windows
        }
    }

    function Invoke-PosixRemote {
        param([string]$Command, [string]$HomeDirectory)
        $oldHome = $env:HOME
        $env:HOME = $HomeDirectory -replace '\\', '/'
        try {
            $output = & $sh -c $Command
            [pscustomobject]@{ Output = "$output".Trim(); ExitCode = $LASTEXITCODE }
        }
        finally {
            $env:HOME = $oldHome
        }
    }

    function Invoke-WindowsRemote {
        param([string]$Command, [string]$ProfileDirectory)
        $encoded = ($Command -split ' ')[-1]
        $oldProfile = $env:USERPROFILE
        $env:USERPROFILE = $ProfileDirectory
        try {
            $output = & powershell.exe -NoProfile -NonInteractive -EncodedCommand $encoded
            [pscustomobject]@{ Output = "$output".Trim(); ExitCode = $LASTEXITCODE }
        }
        finally {
            $env:USERPROFILE = $oldProfile
        }
    }
}

Describe 'Linux authorized_keys command' -Skip:$noShell {
    BeforeEach {
        $fakeHome = New-TestDirectory
        $file = Join-Path $fakeHome '.ssh/authorized_keys'
    }

    It 'contains no double quotes (Windows PowerShell 5.1 would mangle them)' {
        New-RemoteCommand Add $key | Should -Not -Match '"'
        New-RemoteCommand Remove $key | Should -Not -Match '"'
    }

    It 'creates ~/.ssh/authorized_keys and adds the key' {
        $result = Invoke-PosixRemote (New-RemoteCommand Add $key) $fakeHome
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Be 'Key added.'
        [IO.File]::ReadAllText($file) | Should -BeExactly "$key`n"
    }

    It "doesn't add the same key twice" {
        Invoke-PosixRemote (New-RemoteCommand Add $key) $fakeHome | Out-Null
        $result = Invoke-PosixRemote (New-RemoteCommand Add $key) $fakeHome
        $result.Output | Should -Be 'Key already present.'
        @(Get-Content $file) | Should -HaveCount 1
    }

    It "starts a new line when the file doesn't end with one" {
        New-Item -ItemType Directory (Split-Path $file) | Out-Null
        [IO.File]::WriteAllText($file, $otherKey)
        Invoke-PosixRemote (New-RemoteCommand Add $key) $fakeHome | Out-Null
        [IO.File]::ReadAllText($file) | Should -BeExactly "$otherKey`n$key`n"
    }

    It 'handles a single quote in the key comment' {
        $quoted = "$key o'brien"
        (Invoke-PosixRemote (New-RemoteCommand Add $quoted) $fakeHome).Output | Should -Be 'Key added.'
        (Invoke-PosixRemote (New-RemoteCommand Add $quoted) $fakeHome).Output | Should -Be 'Key already present.'
        (Invoke-PosixRemote (New-RemoteCommand Remove $quoted) $fakeHome).Output | Should -Be 'Key removed.'
    }

    It 'removes only the matching key' {
        New-Item -ItemType Directory (Split-Path $file) | Out-Null
        [IO.File]::WriteAllText($file, "$otherKey`n$key`n")
        $result = Invoke-PosixRemote (New-RemoteCommand Remove $key) $fakeHome
        $result.Output | Should -Be 'Key removed.'
        [IO.File]::ReadAllText($file) | Should -BeExactly "$otherKey`n"
    }

    It "reports a key that isn't there" {
        (Invoke-PosixRemote (New-RemoteCommand Remove $key) $fakeHome).Output | Should -Be 'Key not present.'
    }
}

Describe 'Windows authorized_keys command' -Skip:$notWindows {
    BeforeEach {
        $profileDir = New-TestDirectory
        $file = Join-Path $profileDir '.ssh\authorized_keys'
    }

    It 'is sent as an encoded PowerShell command' {
        New-RemoteCommand Add $key -Windows | Should -Match '^powershell -NoProfile -NonInteractive -EncodedCommand [A-Za-z0-9+/=]+$'
    }

    It 'creates .ssh\authorized_keys and adds the key' {
        $result = Invoke-WindowsRemote (New-RemoteCommand Add $key -Windows) $profileDir
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Be 'Key added.'
        [IO.File]::ReadAllText($file) | Should -BeExactly "$key`r`n"
    }

    It "doesn't add the same key twice" {
        Invoke-WindowsRemote (New-RemoteCommand Add $key -Windows) $profileDir | Out-Null
        (Invoke-WindowsRemote (New-RemoteCommand Add $key -Windows) $profileDir).Output | Should -Be 'Key already present.'
        @(Get-Content $file) | Should -HaveCount 1
    }

    It "starts a new line when the file doesn't end with one" {
        New-Item -ItemType Directory (Split-Path $file) | Out-Null
        [IO.File]::WriteAllText($file, $otherKey)
        Invoke-WindowsRemote (New-RemoteCommand Add $key -Windows) $profileDir | Out-Null
        @(Get-Content $file) | Should -Be @($otherKey, $key)
    }

    It 'handles a single quote in the key comment' {
        $quoted = "$key o'brien"
        (Invoke-WindowsRemote (New-RemoteCommand Add $quoted -Windows) $profileDir).Output | Should -Be 'Key added.'
        Get-Content $file | Should -Be $quoted
    }

    It 'removes only the matching key' {
        New-Item -ItemType Directory (Split-Path $file) | Out-Null
        [IO.File]::WriteAllText($file, "$otherKey`r`n$key`r`n")
        (Invoke-WindowsRemote (New-RemoteCommand Remove $key -Windows) $profileDir).Output | Should -Be 'Key removed.'
        @(Get-Content $file) | Should -Be @($otherKey)
    }

    It "reports a key that isn't there" {
        (Invoke-WindowsRemote (New-RemoteCommand Remove $key -Windows) $profileDir).Output | Should -Be 'Key not present.'
    }
}
