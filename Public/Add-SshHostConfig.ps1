<#
.SYNOPSIS
    Adds a Host entry to your ssh config, so "ssh web1" works instead of "ssh -p 2222 admin@10.0.0.5".

.DESCRIPTION
    Writes a Host block to ~/.ssh/config. ssh uses the first value it finds for each setting,
    so the new block goes before any "Host *" block, otherwise at the end. An existing entry
    with the same name is only replaced with -Force. Comments and other entries are kept.

.PARAMETER Name
    The alias you'll type, e.g. web1.

.PARAMETER HostName
    The real host name or IP.

.PARAMETER User
    Remote user name.

.PARAMETER Port
    SSH port.

.PARAMETER IdentityFile
    Private key to use for this host. Also sets IdentitiesOnly yes, so ssh doesn't try other keys first.

.PARAMETER Option
    Any other settings, e.g. @{ ForwardAgent = 'yes'; ProxyJump = 'bastion' }.

.PARAMETER Force
    Replace an existing entry with the same name.

.PARAMETER Path
    Config file to edit. Defaults to ~\.ssh\config.

.PARAMETER WhatIf
    Shows which file would be changed without writing it.

.PARAMETER Confirm
    Asks for confirmation before writing the file.

.EXAMPLE
    PS> Add-SshHostConfig web1 10.0.0.5 -User admin -Port 2222

    Adds this entry, so "ssh web1" connects to admin@10.0.0.5 on port 2222:

        Host web1
            HostName 10.0.0.5
            User admin
            Port 2222

.EXAMPLE
    PS> Add-SshHostConfig db1 db1.internal -User postgres -Option @{ ProxyJump = 'bastion' }

    Adds a host that's reached through another host called bastion.

.EXAMPLE
    PS> Add-SshHostConfig web1 10.0.0.9 -User admin -IdentityFile ~/.ssh/work_ed25519 -Force

    Replaces the existing web1 entry with a new address and a specific key.

.INPUTS
    None. You can't pipe objects to Add-SshHostConfig.

.OUTPUTS
    The new entry, as returned by Get-SshHostConfig.

.NOTES
    Creates the config file (and ~\.ssh) if needed. The file is written as UTF-8 without a
    byte-order mark, keeping its existing line endings. Entries that share a block with other
    hosts (e.g. "Host web1 web2") can't be replaced with -Force; edit those by hand.

.LINK
    Get-SshHostConfig

.LINK
    about_SshTools
#>
function Add-SshHostConfig {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidatePattern('^[^\s#]+$')]
        [string]$Name,

        [Parameter(Mandatory, Position = 1)]
        [string]$HostName,

        [string]$User,

        [ValidateRange(1, 65535)]
        [int]$Port,

        [string]$IdentityFile,

        [hashtable]$Option,

        [switch]$Force,

        [string]$Path = (Join-Path (Get-SshDirectory) 'config')
    )

    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $config = Read-SshConfig -Path $Path
    $lines = [System.Collections.Generic.List[string]]::new([string[]]@($config.Lines))

    $newBlock = @("Host $Name", "    HostName $HostName")
    if ($User) { $newBlock += "    User $User" }
    if ($PSBoundParameters.ContainsKey('Port')) { $newBlock += "    Port $Port" }
    if ($IdentityFile) {
        $identityValue = if ($IdentityFile -match '\s') { "`"$IdentityFile`"" } else { $IdentityFile }
        $newBlock += "    IdentityFile $identityValue"
        $newBlock += '    IdentitiesOnly yes'
    }
    if ($Option) {
        foreach ($key in $Option.Keys) { $newBlock += "    $key $($Option[$key])" }
    }

    $existing = $config.Blocks | Where-Object { $_.Patterns -contains $Name } | Select-Object -First 1
    if ($existing) {
        if (-not $Force) {
            throw "Host '$Name' is already in $Path. Use -Force to replace it."
        }
        if ($existing.Patterns.Count -gt 1) {
            throw "Host '$Name' shares an entry with other hosts ('Host $($existing.Patterns -join ' ')'). Edit $Path by hand to change it."
        }
        $lines.RemoveRange($existing.StartLine, $existing.EndLine - $existing.StartLine + 1)
        $lines.InsertRange($existing.StartLine, [string[]]$newBlock)
    }
    else {
        $wildcard = $config.Blocks | Where-Object { $_.Patterns -contains '*' } | Select-Object -First 1
        if ($wildcard) {
            # Insert above "Host *" and any comment lines directly above it.
            $at = $wildcard.StartLine
            while ($at -gt 0 -and "$($lines[$at - 1])".Trim().StartsWith('#')) { $at-- }
            $lines.InsertRange($at, [string[]]($newBlock + ''))
        }
        else {
            if ($lines.Count -gt 0 -and "$($lines[$lines.Count - 1])".Trim()) { $lines.Add('') }
            $lines.AddRange([string[]]$newBlock)
        }
    }

    if (-not $PSCmdlet.ShouldProcess($Path, "Write Host $Name")) { return }

    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory | Out-Null
    }

    $newline = [Environment]::NewLine
    if (Test-Path -LiteralPath $Path) {
        $raw = [IO.File]::ReadAllText($Path)
        if ($raw.Contains("`r`n")) { $newline = "`r`n" } elseif ($raw.Contains("`n")) { $newline = "`n" }
    }
    # No byte-order mark: OpenSSH doesn't expect one.
    [IO.File]::WriteAllText($Path, ($lines -join $newline) + $newline, [Text.UTF8Encoding]::new($false))

    Get-SshHostConfig -Name $Name -Path $Path
}
