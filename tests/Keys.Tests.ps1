[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
# Key creation, listing, permissions, known_hosts and tab completion. These need the OpenSSH
# client but no server. ~/.ssh is redirected to a temporary folder by mocking Get-SshDirectory.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $noSsh = -not (Test-SshClientInstalled)
    $notWindows = -not $OnWindows
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force

    function Use-FakeSshDirectory {
        $env:SSHTOOLS_TEST_SSHDIR = New-TestDirectory
        Mock -ModuleName SshTools Get-SshDirectory { $env:SSHTOOLS_TEST_SSHDIR }
        $env:SSHTOOLS_TEST_SSHDIR
    }
}

AfterAll {
    Remove-Item Env:\SSHTOOLS_TEST_SSHDIR -ErrorAction SilentlyContinue
}

Describe 'New-SshKey and Get-SshKey' -Skip:$noSsh {
    It 'creates an <Type> key without a passphrase and returns it' -ForEach @(
        @{ Type = 'ed25519'; Bits = 0; ExpectedType = 'ED25519'; ExpectedBits = 256 }
        @{ Type = 'rsa'; Bits = 2048; ExpectedType = 'RSA'; ExpectedBits = 2048 }
        @{ Type = 'ecdsa'; Bits = 384; ExpectedType = 'ECDSA'; ExpectedBits = 384 }
    ) {
        $path = Join-Path (New-TestDirectory) "id_$Type"
        $splat = @{ Type = $Type; Name = $path; Comment = 'test@sshtools'; NoPassphrase = $true }
        if ($Bits) { $splat.Bits = $Bits }

        $key = @(New-SshKey @splat)

        $key | Should -HaveCount 1
        $key[0].Type | Should -Be $ExpectedType
        $key[0].Bits | Should -Be $ExpectedBits
        $key[0].Comment | Should -Be 'test@sshtools'
        $key[0].PublicKeyPath | Should -Be "$path.pub"
        $key[0].PrivateKeyPath | Should -Be $path
        $path | Should -Exist
    }

    It 'puts the key in ~/.ssh when -Name is a plain name' {
        $sshDir = Use-FakeSshDirectory
        New-SshKey -Name custom_key -Comment t -NoPassphrase | Out-Null
        Join-Path $sshDir 'custom_key.pub' | Should -Exist
    }

    It 'refuses to overwrite an existing key' {
        $path = Join-Path (New-TestDirectory) 'id_ed25519'
        New-SshKey -Name $path -Comment t -NoPassphrase | Out-Null
        { New-SshKey -Name $path -Comment t -NoPassphrase } | Should -Throw '*already exists*'
    }

    It 'rejects weak or invalid sizes' {
        $dir = New-TestDirectory
        { New-SshKey -Type rsa -Bits 1024 -Name (Join-Path $dir a) -NoPassphrase } | Should -Throw '*at least 2048*'
        { New-SshKey -Type ecdsa -Bits 300 -Name (Join-Path $dir b) -NoPassphrase } | Should -Throw '*256, 384 or 521*'
    }

    It 'creates nothing with -WhatIf' {
        $path = Join-Path (New-TestDirectory) 'id_ed25519'
        New-SshKey -Name $path -NoPassphrase -WhatIf
        $path | Should -Not -Exist
    }

    It 'lists the keys in a folder and skips files that are not keys' {
        $dir = New-TestDirectory
        New-SshKey -Name (Join-Path $dir one) -Comment t -NoPassphrase | Out-Null
        New-SshKey -Name (Join-Path $dir two) -Comment t -NoPassphrase | Out-Null
        Set-Content (Join-Path $dir 'junk.pub') 'not a key'
        @(Get-SshKey $dir).Name | Sort-Object | Should -Be @('one', 'two')
    }
}

Describe 'Resolve-SshPublicKey' -Skip:$noSsh {
    BeforeAll {
        $dir = New-TestDirectory
        New-SshKey -Name (Join-Path $dir id_rsa) -Type rsa -Bits 2048 -Comment t -NoPassphrase | Out-Null
        New-SshKey -Name (Join-Path $dir id_ed25519) -Comment t -NoPassphrase | Out-Null

        function Resolve-Key([string]$IdentityFile) {
            InModuleScope SshTools -Parameters @{ IdentityFile = $IdentityFile } {
                param($IdentityFile)
                Resolve-SshPublicKey -IdentityFile $IdentityFile
            }
        }
    }

    It 'prefers id_ed25519 over id_rsa by default' {
        $env:SSHTOOLS_TEST_SSHDIR = $dir
        Mock -ModuleName SshTools Get-SshDirectory { $env:SSHTOOLS_TEST_SSHDIR }
        (Resolve-Key '').Type | Should -Be 'ssh-ed25519'
    }

    It 'accepts the private key path and uses the .pub beside it' {
        $result = Resolve-Key (Join-Path $dir id_rsa)
        $result.Path | Should -Be (Join-Path $dir 'id_rsa.pub')
        $result.Type | Should -Be 'ssh-rsa'
    }

    It 'refuses a file that is not a .pub' {
        $file = Join-Path $dir 'secret.txt'
        Set-Content $file 'x'
        { Resolve-Key $file } | Should -Throw '*doesn''t look like a public key*'
    }

    It 'refuses a file with more than one line' {
        $file = Join-Path $dir 'two.pub'
        Set-Content $file "ssh-ed25519 AAAA a`nssh-ed25519 BBBB b"
        { Resolve-Key $file } | Should -Throw '*more than one line*'
    }

    It 'refuses an unknown key type' {
        $file = Join-Path $dir 'odd.pub'
        Set-Content $file 'ssh-dss AAAA old'
        { Resolve-Key $file } | Should -Throw '*Unrecognized key type*'
    }

    It 'says how to create a key when there is none' {
        $env:SSHTOOLS_TEST_SSHDIR = New-TestDirectory
        Mock -ModuleName SshTools Get-SshDirectory { $env:SSHTOOLS_TEST_SSHDIR }
        { Resolve-Key '' } | Should -Throw '*New-SshKey*'
    }
}

Describe 'Repair-SshKeyPermission' {
    It 'leaves only you and SYSTEM with access, without inheritance' -Skip:$notWindows {
        $file = Join-Path (New-TestDirectory) 'key'
        Set-Content $file 'x'
        icacls.exe $file /grant '*S-1-1-0:R' | Out-Null   # Everyone: read

        (Repair-SshKeyPermission $file).Status | Should -Be 'Fixed'

        $acl = Get-Acl $file
        $acl.AreAccessRulesProtected | Should -BeTrue
        $sids = @($acl.Access | ForEach-Object {
                $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
            } | Sort-Object -Unique)
        $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $sids | Should -Be @(@($me, 'S-1-5-18') | Sort-Object)
    }

    It 'sets mode 600' -Skip:$OnWindows {
        $file = Join-Path (New-TestDirectory) 'key'
        Set-Content $file 'x'
        chmod 644 $file
        (Repair-SshKeyPermission $file).Status | Should -Be 'Fixed'
        (Get-Item $file).UnixMode | Should -Be '-rw-------'
    }

    It 'finds private keys, config and authorized_keys in ~/.ssh by default' -Skip:$noSsh {
        $sshDir = Use-FakeSshDirectory
        New-SshKey -Name id_ed25519 -Comment t -NoPassphrase | Out-Null
        Set-Content (Join-Path $sshDir config) 'Host x'
        Set-Content (Join-Path $sshDir notes.txt) 'hello'

        $fixed = @(Repair-SshKeyPermission | ForEach-Object { Split-Path -Leaf $_.Path } | Sort-Object)

        $fixed | Should -Be @('config', 'id_ed25519')
    }

    It 'changes nothing with -WhatIf' {
        $file = Join-Path (New-TestDirectory) 'key'
        Set-Content $file 'x'
        Repair-SshKeyPermission $file -WhatIf | Should -BeNullOrEmpty
    }
}

Describe 'Remove-SshKnownHost' -Skip:$noSsh {
    BeforeEach {
        $sshDir = Use-FakeSshDirectory
        $keyPath = Join-Path (New-TestDirectory) 'hostkey'
        New-SshKey -Name $keyPath -Comment t -NoPassphrase | Out-Null
        $hostKey = ((Get-Content "$keyPath.pub") -split ' ')[0..1] -join ' '
        $knownHosts = Join-Path $sshDir 'known_hosts'
        Set-Content $knownHosts @(
            "keep.example $hostKey"
            "gone.example $hostKey"
            "[gone.example]:2222 $hostKey"
        )
    }

    It 'removes the entry for a host on port 22' {
        $result = Remove-SshKnownHost gone.example
        $result.Entry | Should -Be 'gone.example'
        $result.Removed | Should -BeTrue
        Get-Content $knownHosts | Should -Be @("keep.example $hostKey", "[gone.example]:2222 $hostKey")
    }

    It 'removes the [host]:port entry with -Port' {
        $result = Remove-SshKnownHost gone.example -Port 2222
        $result.Entry | Should -Be '[gone.example]:2222'
        $result.Removed | Should -BeTrue
        Get-Content $knownHosts | Should -Be @("keep.example $hostKey", "gone.example $hostKey")
    }

    It 'reports a host that is not in the file' {
        (Remove-SshKnownHost missing.example).Removed | Should -BeFalse
        @(Get-Content $knownHosts) | Should -HaveCount 3
    }
}

Describe 'Host name tab completion' {
    BeforeAll {
        $sshDir = Use-FakeSshDirectory
        Set-Content (Join-Path $sshDir config) @(
            'Host web1 web2'
            '    HostName 10.0.0.5'
            'Host *.example !bad'
            '    User x'
        )
        Set-Content (Join-Path $sshDir known_hosts) @(
            'plain.example,10.0.0.9 ssh-ed25519 AAAA'
            '[ported.example]:2222 ssh-ed25519 AAAA'
            '|1|hashedsalt=|hashedhost= ssh-ed25519 AAAA'
            '@cert-authority *.corp ssh-ed25519 AAAA'
            '# comment'
        )

        function Complete-Host([string]$Word) {
            InModuleScope SshTools -Parameters @{ Word = $Word } {
                param($Word)
                @(Get-SshHostCompletion -WordToComplete $Word | ForEach-Object CompletionText)
            }
        }
    }

    It 'offers config aliases and known_hosts names, skipping wildcards and hashed entries' {
        Complete-Host '' | Should -Be @('10.0.0.9', 'plain.example', 'ported.example', 'web1', 'web2')
    }

    It 'filters by what has been typed' {
        Complete-Host 'we' | Should -Be @('web1', 'web2')
    }

    It 'keeps a user@ prefix' {
        Complete-Host 'admin@pl' | Should -Be @('admin@plain.example')
    }

    It 'is registered for -Target' {
        $completions = (TabExpansion2 -inputScript 'Test-SshConnection web' -cursorColumn 22).CompletionMatches
        $completions.CompletionText | Should -Contain 'web1'
    }
}
