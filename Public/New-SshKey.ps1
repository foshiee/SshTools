<#
.SYNOPSIS
    Creates a new SSH key pair with sensible defaults.

.DESCRIPTION
    Wraps ssh-keygen. Defaults to an Ed25519 key in ~\.ssh named after its type, with a
    "user@computer" comment. ssh-keygen asks for a passphrase unless -NoPassphrase is used.
    It won't overwrite an existing key.

.PARAMETER Type
    ed25519 (default), rsa or ecdsa.

.PARAMETER Bits
    Key size. RSA defaults to 4096 (minimum 2048). ECDSA accepts 256, 384 or 521.
    Ignored for Ed25519.

.PARAMETER Name
    File name in ~\.ssh, or a full path. Defaults to id_<type>.

.PARAMETER Comment
    Text stored at the end of the public key. Defaults to user@computer.

.PARAMETER NoPassphrase
    Create the key without a passphrase.

.PARAMETER CopyTo
    Copy the new public key to this host straight away (runs Copy-SshId).

.PARAMETER AddToAgent
    Load the new key into ssh-agent (see Enable-SshAgent).

.PARAMETER WhatIf
    Shows where the key would be created without creating it.

.PARAMETER Confirm
    Asks for confirmation before creating the key.

.EXAMPLE
    PS> New-SshKey

    Creates ~\.ssh\id_ed25519 and id_ed25519.pub. ssh-keygen asks for a passphrase.

.EXAMPLE
    PS> New-SshKey -Type rsa -Name work_rsa -CopyTo admin@10.0.0.5

    Creates a 4096-bit RSA key called work_rsa and installs it on a server straight away.
    Useful for older servers or devices that don't support Ed25519.

.EXAMPLE
    PS> New-SshKey -Name deploy_ed25519 -NoPassphrase -Comment 'ci deploy key'

    Creates a key without a passphrase, e.g. for an automated job.

.INPUTS
    None. You can't pipe objects to New-SshKey.

.OUTPUTS
    The new key, as returned by Get-SshKey.

.NOTES
    A key without a passphrase can be used by anyone who gets a copy of the file. For everyday
    use, set a passphrase and load the key into ssh-agent (-AddToAgent) so you type it rarely.

.LINK
    Get-SshKey

.LINK
    Copy-SshId

.LINK
    Enable-SshAgent

.LINK
    about_SshTools
#>
function New-SshKey {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [ValidateSet('ed25519', 'rsa', 'ecdsa')]
        [string]$Type = 'ed25519',

        [int]$Bits,

        [string]$Name,

        [string]$Comment = "$([Environment]::UserName)@$([Environment]::MachineName)",

        [switch]$NoPassphrase,

        [string]$CopyTo,

        [switch]$AddToAgent
    )

    Assert-SshCommand ssh-keygen

    if (-not $Name) { $Name = "id_$Type" }
    $path = if ([IO.Path]::IsPathRooted($Name) -or $Name -match '[\\/]') {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Name)
    }
    else {
        Join-Path (Get-SshDirectory) $Name
    }

    if ((Test-Path -LiteralPath $path) -or (Test-Path -LiteralPath "$path.pub")) {
        throw "$path already exists. Choose another -Name, or delete the old key yourself if you really mean to replace it."
    }

    $keygenArgs = @('-t', $Type, '-f', $path, '-C', $Comment)
    switch ($Type) {
        'rsa' {
            if (-not $Bits) { $Bits = 4096 }
            if ($Bits -lt 2048) { throw 'RSA keys must be at least 2048 bits.' }
            $keygenArgs += '-b', $Bits
        }
        'ecdsa' {
            if (-not $Bits) { $Bits = 256 }
            if ($Bits -notin 256, 384, 521) { throw 'ECDSA keys must be 256, 384 or 521 bits.' }
            $keygenArgs += '-b', $Bits
        }
    }

    if ($NoPassphrase) {
        # Windows PowerShell 5.1 (and "Legacy" argument passing) drops empty-string arguments
        # to native programs, so ssh-keygen needs a literal "" there.
        $version = $PSVersionTable.PSVersion
        $legacy = $version.Major -lt 7 -or ($version.Major -eq 7 -and $version.Minor -lt 3) -or
            ((Get-Variable PSNativeCommandArgumentPassing -ValueOnly -ErrorAction SilentlyContinue) -eq 'Legacy')
        $keygenArgs += '-N', $(if ($legacy) { '""' } else { '' })
    }

    if (-not $PSCmdlet.ShouldProcess($path, "Create $Type key")) { return }

    $directory = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory | Out-Null
    }

    # Show ssh-keygen's messages and randomart on screen, but keep them out of the output,
    # so the command returns only the key object. Errors are judged by exit code, so native
    # stderr mustn't throw under a caller's $ErrorActionPreference = 'Stop' (Windows PowerShell 5.1).
    $ErrorActionPreference = 'Continue'
    & ssh-keygen @keygenArgs | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "ssh-keygen exited with code $LASTEXITCODE" }

    Get-SshKey -Path "$path.pub"

    if ($AddToAgent) {
        Assert-SshCommand ssh-add
        & ssh-add $path
        if ($LASTEXITCODE -ne 0) { Write-Warning "Couldn't add the key to ssh-agent. Is it running? Try Enable-SshAgent." }
    }

    if ($CopyTo) {
        Copy-SshId -Target $CopyTo -IdentityFile "$path.pub"
    }
}
