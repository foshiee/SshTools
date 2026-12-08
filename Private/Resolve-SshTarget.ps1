function Resolve-SshTarget {
    # Works out the real host name, port and user for a target, applying ~/.ssh/config
    # (so aliases like "web1" resolve) by asking ssh itself with "ssh -G".
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [int]$Port
    )

    $ErrorActionPreference = 'Continue'

    $sshArgs = @('-G')
    if ($Port) { $sshArgs += '-p', $Port }
    $sshArgs += $Target

    $settings = @{}
    $output = & ssh @sshArgs 2>$null
    if ($LASTEXITCODE -eq 0) {
        foreach ($line in $output) {
            $name, $value = "$line" -split ' ', 2
            if (-not $settings.ContainsKey($name)) { $settings[$name] = $value }
        }
    }

    $hostName = $settings['hostname']
    $user = $settings['user']
    if (-not $hostName) {
        $hostName = $Target
        if ($Target -match '^(.+)@(.+)$') {
            $user = $Matches[1]
            $hostName = $Matches[2]
        }
    }

    $resolvedPort = $settings['port']
    if (-not $resolvedPort) { $resolvedPort = if ($Port) { $Port } else { 22 } }

    $proxy = $null
    foreach ($name in 'proxyjump', 'proxycommand') {
        if ($settings[$name] -and $settings[$name] -ne 'none') { $proxy = $settings[$name] }
    }

    [pscustomobject]@{
        HostName = $hostName
        Port     = [int]$resolvedPort
        User     = $user
        Proxy    = $proxy
    }
}
