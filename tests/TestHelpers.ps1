[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between BeforeAll/BeforeDiscovery and It blocks.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helpers that only create temporary test data.')]
param()
# Shared helpers for the Pester tests. Dot-source from BeforeDiscovery and/or BeforeAll.

$script:ModuleManifest = Join-Path (Split-Path -Parent $PSScriptRoot) 'SshTools.psd1'
$script:OnWindows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT

function Find-PosixShell {
    # A POSIX sh to run the Linux authorized_keys commands against. On Windows, Git for
    # Windows' sh (never WSL's bash.exe, which runs in a different file system).
    if (-not $script:OnWindows) { return '/bin/sh' }
    $candidates = @()
    $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($git) { $candidates += Join-Path (Split-Path -Parent (Split-Path -Parent $git.Source)) 'bin\sh.exe' }
    if ($env:ProgramFiles) { $candidates += Join-Path $env:ProgramFiles 'Git\bin\sh.exe' }
    $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}

function Test-SshClientInstalled {
    [bool](Get-Command ssh-keygen -CommandType Application -ErrorAction SilentlyContinue) -and
    [bool](Get-Command ssh -CommandType Application -ErrorAction SilentlyContinue)
}

function New-TestDirectory {
    param([string]$Root = $TestDrive)
    $path = Join-Path $Root ([guid]::NewGuid().ToString('n'))
    New-Item -ItemType Directory -Path $path | Out-Null
    $path
}
