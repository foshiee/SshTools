[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force
    $commands = @((Get-Module SshTools).ExportedFunctions.Keys | Sort-Object)
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module $ModuleManifest -Force
    $root = Split-Path -Parent $ModuleManifest
    $manifest = Import-PowerShellDataFile $ModuleManifest
}

Describe 'Module manifest' {
    It 'is valid' {
        { Test-ModuleManifest $ModuleManifest -ErrorAction Stop } | Should -Not -Throw
    }

    It 'exports exactly the functions in Public\' {
        $files = Get-ChildItem (Join-Path $root 'Public') -Filter *.ps1 | ForEach-Object BaseName | Sort-Object
        @($manifest.FunctionsToExport | Sort-Object) | Should -Be @($files)
    }

    It 'exports those functions when imported, and no private helpers' {
        $exported = @((Get-Module SshTools).ExportedFunctions.Keys | Sort-Object)
        $exported | Should -Be @($manifest.FunctionsToExport | Sort-Object)
        Get-ChildItem (Join-Path $root 'Private') -Filter *.ps1 | ForEach-Object {
            $exported | Should -Not -Contain $_.BaseName
        }
    }

    It 'exports the ssh-copy-id alias for Copy-SshId' {
        (Get-Command ssh-copy-id).ResolvedCommand.Name | Should -Be 'Copy-SshId'
    }

    It 'lists only files that exist' {
        foreach ($file in $manifest.FileList) {
            Join-Path $root $file | Should -Exist
        }
    }

    It 'has a version matching the newest CHANGELOG entry' {
        $changelog = Get-Content (Join-Path $root 'CHANGELOG.md') -Raw
        $changelog -match '(?m)^## \[(\d+\.\d+\.\d+)\]' | Should -BeTrue
        $Matches[1] | Should -Be $manifest.ModuleVersion
    }

    It 'points LicenseUri and ProjectUri at the repository' {
        $manifest.PrivateData.PSData.ProjectUri | Should -Match '^https://github\.com/'
        $manifest.PrivateData.PSData.LicenseUri | Should -Match '/LICENSE$'
    }
}

Describe 'Help for <_>' -ForEach $commands {
    BeforeAll {
        $command = $_
        $help = Get-Help $command -Full
        $common = [System.Management.Automation.PSCmdlet]::CommonParameters +
            [System.Management.Automation.PSCmdlet]::OptionalCommonParameters
        $parameters = @((Get-Command $command).Parameters.Keys | Where-Object { $_ -notin $common })
    }

    It 'has a synopsis' {
        "$($help.Synopsis)".Trim() | Should -Not -BeNullOrEmpty
        "$($help.Synopsis)".Trim() | Should -Not -BeLike "$command *"   # not the auto-generated syntax line
    }

    It 'has a description' {
        ($help.Description | Out-String).Trim() | Should -Not -BeNullOrEmpty
    }

    It 'has at least one example' {
        @($help.Examples.Example).Count | Should -BeGreaterThan 0
    }

    It 'documents every parameter' {
        foreach ($name in $parameters) {
            $parameterHelp = $help.Parameters.Parameter | Where-Object Name -EQ $name
            ($parameterHelp.Description | Out-String).Trim() | Should -Not -BeNullOrEmpty -Because "-$name needs a .PARAMETER entry"
        }
    }
}
