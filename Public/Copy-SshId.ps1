<#
.SYNOPSIS
    Copies your SSH public key to a remote host's authorized_keys (like ssh-copy-id).

.DESCRIPTION
    Reads a local public key and appends it to authorized_keys on the remote host over ssh.
    Creates the .ssh folder if needed and skips the append if the key is already present.

    Linux/Unix hosts are the default. For Windows hosts use -Windows. For Windows accounts in
    the Administrators group use -Administrator: Windows OpenSSH ignores their own
    authorized_keys and reads C:\ProgramData\ssh\administrators_authorized_keys instead.

.PARAMETER Target
    Host, IP, user@host, or a Host alias from ~/.ssh/config.

.PARAMETER IdentityFile
    Public key to copy. Defaults to the first of id_ed25519.pub, id_ecdsa.pub and id_rsa.pub
    in ~\.ssh. A private key path also works if its .pub file is next to it.

.PARAMETER Port
    SSH port. If omitted, ssh uses the port from ~/.ssh/config, or 22.

.PARAMETER Windows
    The remote host runs Windows OpenSSH.

.PARAMETER Administrator
    The remote account is a Windows administrator (implies -Windows). The key is written to
    C:\ProgramData\ssh\administrators_authorized_keys and that file's permissions are reset to
    Administrators and SYSTEM only, as Windows OpenSSH requires.

.PARAMETER WhatIf
    Shows which key would be copied, and where, without connecting.

.PARAMETER Confirm
    Asks for confirmation before connecting.

.EXAMPLE
    PS> Copy-SshId 192.168.1.50

    Copies your default key (id_ed25519.pub, else id_ecdsa.pub, else id_rsa.pub) to the host,
    logging in as your local user name. ssh asks for the password once.

.EXAMPLE
    PS> ssh-copy-id -i ~\.ssh\id_rsa.pub user@192.168.1.50 -p 2222

    Copies a specific RSA key to a host on port 2222, using the familiar ssh-copy-id style.

.EXAMPLE
    PS> Copy-SshId admin@winserver01 -Administrator

    Installs your key for an administrator account on a Windows server.

.EXAMPLE
    PS> Copy-SshId web1; Test-SshConnection web1

    Copies your key to the host aliased "web1" in ~\.ssh\config, then checks that key login works.

.INPUTS
    None. You can't pipe objects to Copy-SshId.

.OUTPUTS
    None. Progress and the remote result ("Key added." or "Key already present.") are written to the host.

.NOTES
    Needs the OpenSSH client (ssh.exe). Running it twice is safe: a key that's already present isn't added again.
    Throws if ssh exits with an error, for example a wrong password or an unreachable host.

.LINK
    Remove-SshId

.LINK
    Test-SshConnection

.LINK
    New-SshKey

.LINK
    about_SshTools
#>
function Copy-SshId {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Coloured progress and next-step hints for the person at the console, like ssh-copy-id prints. The command returns no objects.')]
    [CmdletBinding(SupportsShouldProcess)]
    [Alias('ssh-copy-id')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Target,

        [Alias('i')]
        [string]$IdentityFile,

        [Alias('p')]
        [ValidateRange(1, 65535)]
        [int]$Port,

        [switch]$Windows,

        [switch]$Administrator
    )

    Assert-SshCommand ssh
    $publicKey = Resolve-SshPublicKey -IdentityFile $IdentityFile
    $remote = New-SshAuthorizedKeysCommand -Action Add -Key $publicKey.Key -Windows:$Windows -Administrator:$Administrator

    $sshArgs = @()
    if ($PSBoundParameters.ContainsKey('Port')) { $sshArgs += '-p', $Port }

    Write-Host "Copying $($publicKey.Type) key from $($publicKey.Path)" -ForegroundColor Cyan

    if ($PSCmdlet.ShouldProcess($Target, "Add $($publicKey.Path) to authorized_keys")) {
        # Windows PowerShell 5.1 turns redirected native stderr into error records; with a
        # caller's $ErrorActionPreference = 'Stop' those would throw before the exit code is checked.
        $ErrorActionPreference = 'Continue'
        & ssh @sshArgs $Target $remote
        if ($LASTEXITCODE -ne 0) {
            throw "ssh exited with code $LASTEXITCODE"
        }
        $portText = if ($PSBoundParameters.ContainsKey('Port')) { " -Port $Port" } else { '' }
        Write-Host "Check it with: Test-SshConnection $Target$portText" -ForegroundColor Green
    }
}
