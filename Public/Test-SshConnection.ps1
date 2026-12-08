<#
.SYNOPSIS
    Checks that a host's SSH port is reachable and that key login works without a password.

.DESCRIPTION
    First tries a TCP connection to the SSH port (skipped if the host goes through a
    ProxyJump or ProxyCommand), then runs "exit 0" over ssh in BatchMode, which never prompts
    for a password. KeyAuth is True only if key login succeeded. Message says what to do if not.

.PARAMETER Target
    Host, IP, user@host, or a Host alias from ~/.ssh/config. Accepts several.

.PARAMETER Port
    SSH port. If omitted, ssh uses the port from ~/.ssh/config, or 22.

.PARAMETER IdentityFile
    Test one specific private key only.

.PARAMETER TimeoutSeconds
    How long to wait for the port and for ssh. Default 5.

.EXAMPLE
    PS> Test-SshConnection 192.168.1.50

    Target       PortOpen KeyAuth Message
    ------       -------- ------- -------
    192.168.1.50     True    True Key login works.

.EXAMPLE
    PS> 'web1', 'web2', 'db1' | Test-SshConnection

    Checks several hosts at once, for example after rolling out a new key.

.EXAMPLE
    PS> Test-SshConnection web1 -IdentityFile ~\.ssh\work_ed25519 | Format-List *

    Checks that one specific key works, and shows every property, including the resolved
    host name, port and user.

.INPUTS
    System.String. Host names can be piped in.

.OUTPUTS
    PSCustomObject with Target, HostName, Port, User, PortOpen, KeyAuth and Message.
    PortOpen is blank when the host is reached through ProxyJump or ProxyCommand.

.NOTES
    Never prompts for a password or to accept a host key, so it's safe in scripts. A host
    that's never been connected to before reports "Host key is new or has changed": connect
    once with ssh to accept its key.

.LINK
    Copy-SshId

.LINK
    Remove-SshKnownHost

.LINK
    about_SshTools
#>
function Test-SshConnection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string[]]$Target,

        [Alias('p')]
        [ValidateRange(1, 65535)]
        [int]$Port,

        [Alias('i')]
        [string]$IdentityFile,

        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 5
    )

    begin {
        Assert-SshCommand ssh
        $ErrorActionPreference = 'Continue'
    }

    process {
        foreach ($item in $Target) {
            $resolved = Resolve-SshTarget -Target $item -Port $Port

            # 1. Is the port reachable? (Not meaningful when ssh connects through a proxy.)
            $portOpen = $null
            if (-not $resolved.Proxy) {
                $client = [System.Net.Sockets.TcpClient]::new()
                try {
                    $portOpen = $client.ConnectAsync($resolved.HostName, $resolved.Port).Wait($TimeoutSeconds * 1000) -and $client.Connected
                }
                catch {
                    $portOpen = $false
                }
                finally {
                    $client.Dispose()
                }
            }

            # 2. Does key login work?
            $keyAuth = $false
            if ($portOpen -eq $false) {
                $message = "Can't reach $($resolved.HostName) on port $($resolved.Port)."
            }
            else {
                # -n: don't read the console. Windows OpenSSH otherwise keeps waiting on console
                # input after the remote command has finished when its output is captured.
                $sshArgs = @('-n', '-o', 'BatchMode=yes', '-o', "ConnectTimeout=$TimeoutSeconds")
                if ($Port) { $sshArgs += '-p', $Port }
                if ($IdentityFile) {
                    $sshArgs += '-i', $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($IdentityFile), '-o', 'IdentitiesOnly=yes'
                }

                $output = @(& ssh @sshArgs $item 'exit 0' 2>&1 | ForEach-Object { "$_" })
                $exitCode = $LASTEXITCODE

                if ($exitCode -eq 0) {
                    $keyAuth = $true
                    $message = 'Key login works.'
                }
                elseif ($output -match 'Host key verification failed') {
                    $message = 'Host key is new or has changed. Connect once with ssh to accept it, or run Remove-SshKnownHost if the host was rebuilt.'
                }
                elseif ($output -match 'Permission denied') {
                    $message = "The server didn't accept your key. Install it with: Copy-SshId $item"
                }
                else {
                    $message = $output | Where-Object { $_ } | Select-Object -Last 1
                    if (-not $message) { $message = "ssh exited with code $exitCode." }
                }
            }

            [pscustomobject]@{
                Target   = $item
                HostName = $resolved.HostName
                Port     = $resolved.Port
                User     = $resolved.User
                PortOpen = $portOpen
                KeyAuth  = $keyAuth
                Message  = $message
            } | Add-DefaultDisplaySet -Property Target, PortOpen, KeyAuth, Message
        }
    }
}
