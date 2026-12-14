#Requires -Modules Microsoft.PowerShell.PSResourceGet
<#
.SYNOPSIS
    Publishes the committed HEAD of SshTools to the PowerShell Gallery.
.DESCRIPTION
    Exports HEAD with git archive (which honours the export-ignore rules in .gitattributes,
    so tests and CI files are left out), validates the manifest, checks the version is not
    already on the Gallery, then publishes after you confirm. The API key is read as a
    secure string and is never written to disk.
.EXAMPLE
    ./tools/Publish-Gallery.ps1
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Interactive release script; status lines are meant for the console only.')]
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

if (git -C $repoRoot status --porcelain) {
    Write-Warning 'The working tree has uncommitted changes. Only committed HEAD is published.'
}

$stage = Join-Path ([IO.Path]::GetTempPath()) ("SshTools-publish-" + [guid]::NewGuid())
$moduleDir = Join-Path $stage 'SshTools'
New-Item -ItemType Directory -Path $moduleDir -Force | Out-Null

try {
    $zip = Join-Path $stage 'src.zip'
    git -C $repoRoot archive --format=zip -o $zip HEAD
    if ($LASTEXITCODE -ne 0) { throw 'git archive failed.' }
    Expand-Archive -Path $zip -DestinationPath $moduleDir

    $manifest = Test-ModuleManifest -Path (Join-Path $moduleDir 'SshTools.psd1')
    $version = $manifest.Version
    Write-Host "Package: SshTools $version ($((Get-ChildItem $moduleDir -Recurse -File).Count) files)"

    $existing = Find-PSResource -Name SshTools -Repository PSGallery -Version $version -ErrorAction SilentlyContinue
    if ($existing) { throw "SshTools $version is already on the Gallery. Bump ModuleVersion first." }

    $answer = Read-Host "Publish SshTools $version to the PowerShell Gallery? This cannot be undone (type yes)"
    if ($answer -ne 'yes') { Write-Host 'Cancelled.'; return }

    $secureKey = Read-Host -Prompt 'PowerShell Gallery API key' -AsSecureString
    $apiKey = [Net.NetworkCredential]::new('', $secureKey).Password
    try {
        Publish-PSResource -Path $moduleDir -Repository PSGallery -ApiKey $apiKey
    } finally {
        $apiKey = $null
    }
    Write-Host "Published. It may take a few minutes to appear at https://www.powershellgallery.com/packages/SshTools/$version"
} finally {
    Remove-Item -Path $stage -Recurse -Force -ErrorAction SilentlyContinue
}
