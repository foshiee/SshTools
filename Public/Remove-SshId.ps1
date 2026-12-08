<#
.SYNOPSIS
    Removes your SSH public key from a remote host's authorized_keys (the opposite of Copy-SshId).

.DESCRIPTION
    Connects over ssh and deletes the exact line matching your public key from authorized_keys.
    Other keys are left alone. If this is the only way you can log in to the host, you'll need a
    password or another key afterwards.

.PARAMETER Target
    Host, IP, user@host, or a Host alias from ~/.ssh/config.

.PARAMETER IdentityFile
    Public key to remove. Defaults to the same key Copy-SshId would pick.

.PARAMETER Port
    SSH port. If omitted, ssh uses the port from ~/.ssh/config, or 22.

.PARAMETER Windows
    The remote host runs Windows OpenSSH.

.PARAMETER Administrator
    The remote account is a Windows administrator (implies -Windows). The key is removed from
    C:\ProgramData\ssh\administrators_authorized_keys.

.PARAMETER WhatIf
    Shows which key would be removed, and from where, without connecting.

.PARAMETER Confirm
    Asks for confirmation first. This is on by default because removing a key can lock you out;
    use -Confirm:$false to skip the prompt.

.EXAMPLE
    PS> Remove-SshId user@192.168.1.50

    Asks for confirmation, then removes your default key from the host.

.EXAMPLE
    PS> Remove-SshId oldserver -IdentityFile ~\.ssh\id_rsa.pub -Confirm:$false

    Removes a specific RSA key without prompting, for example when retiring an old key.

.INPUTS
    None. You can't pipe objects to Remove-SshId.

.OUTPUTS
    None. The remote result ("Key removed." or "Key not present.") is written to the host.

.NOTES
    Only the line that exactly matches your public key is removed. Running it when the key
    isn't there is harmless. Throws if ssh exits with an error.

.LINK
    Copy-SshId

.LINK
    about_SshTools
#>
function Remove-SshId {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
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
    $remote = New-SshAuthorizedKeysCommand -Action Remove -Key $publicKey.Key -Windows:$Windows -Administrator:$Administrator

    $sshArgs = @()
    if ($PSBoundParameters.ContainsKey('Port')) { $sshArgs += '-p', $Port }

    if ($PSCmdlet.ShouldProcess($Target, "Remove $($publicKey.Type) key ($($publicKey.Path)) from authorized_keys")) {
        $ErrorActionPreference = 'Continue'   # see Copy-SshId: keep ssh's stderr from throwing in 5.1
        & ssh @sshArgs $Target $remote
        if ($LASTEXITCODE -ne 0) {
            throw "ssh exited with code $LASTEXITCODE"
        }
    }
}
