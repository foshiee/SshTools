<#
.SYNOPSIS
    Removes a host's saved key from known_hosts, e.g. after the host was rebuilt.

.DESCRIPTION
    Fixes "WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!" for a host you know was
    reinstalled. Host aliases from ~/.ssh/config are resolved to the real host name and port.
    A backup of the old file is kept as known_hosts.old.

    Only remove a key when you know why it changed: that warning can also mean someone is
    intercepting the connection.

.PARAMETER Target
    Host, IP, user@host, or a Host alias from ~/.ssh/config.

.PARAMETER Port
    Port, if the host isn't on 22 and it isn't set in ~/.ssh/config. Hosts on other ports are
    saved in known_hosts as [host]:port, so the port matters.

.PARAMETER WhatIf
    Shows which known_hosts entry would be removed without changing the file.

.PARAMETER Confirm
    Asks for confirmation before each removal.

.EXAMPLE
    PS> Remove-SshKnownHost 192.168.1.50

    Removes the saved key for 192.168.1.50. The next ssh connection asks you to accept the new key.

.EXAMPLE
    PS> Remove-SshKnownHost web1, web2

    Removes the saved keys for two hosts aliased in ~\.ssh\config.

.INPUTS
    System.String. Host names can be piped in.

.OUTPUTS
    PSCustomObject with Target, Entry (the known_hosts entry searched for) and Removed (True if
    an entry was found and removed).

.NOTES
    Wraps ssh-keygen -R. Hashed known_hosts entries are matched too. If you connected by IP
    address as well as by name, remove both. Use -Verbose to see ssh-keygen's own output.

.LINK
    Test-SshConnection

.LINK
    about_SshTools
#>
function Remove-SshKnownHost {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string[]]$Target,

        [Alias('p')]
        [ValidateRange(1, 65535)]
        [int]$Port
    )

    begin {
        Assert-SshCommand ssh
        Assert-SshCommand ssh-keygen
        $ErrorActionPreference = 'Continue'
        $knownHosts = Join-Path (Get-SshDirectory) 'known_hosts'
    }

    process {
        if (-not (Test-Path -LiteralPath $knownHosts)) {
            Write-Warning "There's no known_hosts file at $knownHosts."
            return
        }

        foreach ($item in $Target) {
            $resolved = Resolve-SshTarget -Target $item -Port $Port
            $entry = if ($resolved.Port -eq 22) { $resolved.HostName } else { "[$($resolved.HostName)]:$($resolved.Port)" }

            if (-not $PSCmdlet.ShouldProcess($knownHosts, "Remove host key for $entry")) { continue }

            $output = @(& ssh-keygen -R $entry -f $knownHosts 2>&1 | ForEach-Object { "$_" })
            $output | ForEach-Object { Write-Verbose $_ }

            [pscustomobject]@{
                Target  = $item
                Entry   = $entry
                Removed = [bool]($output -match 'found: line')
            }
        }
    }
}
