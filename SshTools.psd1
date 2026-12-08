@{
    RootModule           = 'SshTools.psm1'
    ModuleVersion        = '1.1.2'
    CompatiblePSEditions = 'Desktop', 'Core'
    GUID                 = '634f3d33-ef52-469f-8dcc-4e6624dcd5fb'
    Author               = 'foshiee'
    CompanyName          = 'foshiee'
    Copyright            = '(c) 2026 foshiee. Released under the MIT License.'
    Description          = 'SSH helpers for Windows: copy, remove and test keys (ssh-copy-id), create and list keys, fix key permissions, enable ssh-agent, manage known_hosts and ssh config, with host name tab completion.'
    PowerShellVersion    = '5.1'

    FunctionsToExport    = @(
        'Add-SshHostConfig'
        'Copy-SshId'
        'Enable-SshAgent'
        'Get-SshHostConfig'
        'Get-SshKey'
        'New-SshKey'
        'Remove-SshId'
        'Remove-SshKnownHost'
        'Repair-SshKeyPermission'
        'Test-SshConnection'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = 'ssh-copy-id'

    FileList             = @(
        'SshTools.psd1'
        'SshTools.psm1'
        'LICENSE'
        'README.md'
        'CHANGELOG.md'
        'en-US\about_SshTools.help.txt'
    )

    PrivateData          = @{
        PSData = @{
            Tags         = 'ssh', 'openssh', 'ssh-copy-id', 'ssh-keygen', 'ssh-agent', 'Windows', 'PSEdition_Desktop', 'PSEdition_Core'
            LicenseUri   = 'https://github.com/foshiee/SshTools/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/foshiee/SshTools'
            ReleaseNotes = 'https://github.com/foshiee/SshTools/blob/main/CHANGELOG.md'
        }
    }
}
