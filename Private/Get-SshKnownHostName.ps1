function Get-SshKnownHostName {
    # Host names for tab completion: Host entries in ~/.ssh/config (no wildcards)
    # plus hosts in ~/.ssh/known_hosts (hashed entries can't be read and are skipped).
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $names = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    foreach ($block in (Read-SshConfig).Blocks) {
        foreach ($pattern in $block.Patterns) {
            if ($pattern -notmatch '[*?!]') { [void]$names.Add($pattern) }
        }
    }

    $knownHosts = Join-Path (Get-SshDirectory) 'known_hosts'
    if (Test-Path -LiteralPath $knownHosts) {
        foreach ($line in Get-Content -LiteralPath $knownHosts) {
            $fields = @("$line".Trim() -split '\s+')
            $hostField = $fields[0]
            if (-not $hostField -or $hostField.StartsWith('#')) { continue }
            if ($hostField.StartsWith('@')) { $hostField = $fields[1] }   # @cert-authority / @revoked
            if (-not $hostField -or $hostField.StartsWith('|')) { continue }

            foreach ($name in $hostField -split ',') {
                if ($name -match '^\[(.+)\]:\d+$') { $name = $Matches[1] }
                if ($name -and $name -notmatch '[*?!]') { [void]$names.Add($name) }
            }
        }
    }

    $names | Sort-Object
}
