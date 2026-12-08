[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $noSsh = -not (Test-SshClientInstalled)
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force
}

Describe 'Test-SshConnection' -Skip:$noSsh {
    It 'reports a closed port without trying to log in' {
        $result = Test-SshConnection 127.0.0.1 -Port 1 -TimeoutSeconds 2

        $result.HostName | Should -Be '127.0.0.1'
        $result.Port | Should -Be 1
        $result.PortOpen | Should -BeFalse
        $result.KeyAuth | Should -BeFalse
        $result.Message | Should -BeLike "Can't reach 127.0.0.1 on port 1*"
    }

    It 'splits user@host' {
        (Test-SshConnection alex@127.0.0.1 -Port 1 -TimeoutSeconds 2).User | Should -Be 'alex'
    }

    It 'takes several targets from the pipeline' {
        @('127.0.0.1', 'localhost' | Test-SshConnection -Port 1 -TimeoutSeconds 2) | Should -HaveCount 2
    }
}

Describe 'Copy-SshId and Remove-SshId' -Skip:$noSsh {
    It 'Copy-SshId -WhatIf contacts nothing' {
        $dir = New-TestDirectory
        New-SshKey -Name (Join-Path $dir id_ed25519) -Comment t -NoPassphrase | Out-Null
        Mock -ModuleName SshTools ssh { throw 'ssh should not run' }
        { Copy-SshId nobody@127.0.0.1 -IdentityFile (Join-Path $dir 'id_ed25519.pub') -WhatIf } | Should -Not -Throw
        Should -Invoke -ModuleName SshTools ssh -Times 0
    }

    It 'Remove-SshId -WhatIf contacts nothing' {
        $dir = New-TestDirectory
        New-SshKey -Name (Join-Path $dir id_ed25519) -Comment t -NoPassphrase | Out-Null
        Mock -ModuleName SshTools ssh { throw 'ssh should not run' }
        { Remove-SshId nobody@127.0.0.1 -IdentityFile (Join-Path $dir 'id_ed25519.pub') -WhatIf } | Should -Not -Throw
        Should -Invoke -ModuleName SshTools ssh -Times 0
    }

    It 'Copy-SshId fails clearly when ssh fails' {
        $dir = New-TestDirectory
        New-SshKey -Name (Join-Path $dir id_ed25519) -Comment t -NoPassphrase | Out-Null
        { Copy-SshId nobody@127.0.0.1 -Port 1 -IdentityFile (Join-Path $dir 'id_ed25519.pub') 6>$null 2>$null } |
            Should -Throw 'ssh exited with code*'
    }
}
