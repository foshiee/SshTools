<#
.SYNOPSIS
    Lists the Host entries in your ssh config file.

.DESCRIPTION
    Reads ~/.ssh/config and returns one object per Host block, with the common settings as
    properties and every setting in Options. Match blocks are skipped and Include directives
    aren't followed.

.PARAMETER Name
    Only return hosts whose name matches. Wildcards allowed. Defaults to all.

.PARAMETER Path
    Config file to read. Defaults to ~\.ssh\config.

.EXAMPLE
    PS> Get-SshHostConfig

    Host HostName  User  Port
    ---- --------  ----  ----
    web1 10.0.0.5  admin 2222
    *

.EXAMPLE
    PS> Get-SshHostConfig web* | Format-List *

    Shows every host whose name starts with "web", including IdentityFile and all settings.

.EXAMPLE
    PS> (Get-SshHostConfig db1).Options

    Lists every setting in the db1 entry, such as ProxyJump or ForwardAgent.

.INPUTS
    None. You can't pipe objects to Get-SshHostConfig.

.OUTPUTS
    PSCustomObject with Host, HostName, User, Port, IdentityFile and Options (an ordered
    dictionary of every setting in the block, with case-insensitive keys).

.NOTES
    Shows what's written in each block, not the final settings ssh would use. Settings can also
    come from "Host *" or other matching blocks. To see exactly what ssh will use for a host,
    run: ssh -G <host>

.LINK
    Add-SshHostConfig

.LINK
    about_SshTools
#>
function Get-SshHostConfig {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Name = '*',

        [string]$Path = (Join-Path (Get-SshDirectory) 'config')
    )

    $config = Read-SshConfig -Path $Path

    foreach ($block in $config.Blocks) {
        if (-not @($block.Patterns | Where-Object { $_ -like $Name }).Count) { continue }

        $options = $block.Options
        [pscustomobject]@{
            Host         = $block.Patterns -join ' '
            HostName     = $options['HostName']
            User         = $options['User']
            Port         = $options['Port']
            IdentityFile = $options['IdentityFile']
            Options      = $options
        } | Add-DefaultDisplaySet -Property Host, HostName, User, Port
    }
}
