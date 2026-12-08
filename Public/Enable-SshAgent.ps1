<#
.SYNOPSIS
    Turns on the Windows ssh-agent service and loads your keys into it.

.DESCRIPTION
    The Windows ssh-agent service is disabled by default, so ssh-add fails until it's enabled.
    This sets the service to start automatically, starts it, then runs ssh-add.

    Changing the service's startup type needs an elevated PowerShell (Run as administrator),
    but only the first time. Once it's set to Automatic, you can run this without elevation.

    Keys in the Windows agent are used by Windows OpenSSH (C:\Windows\System32\OpenSSH).
    Other ssh builds, such as the one bundled with Git for Windows, use their own agent.

.PARAMETER IdentityFile
    Private keys to add. If omitted, ssh-add adds your default keys (id_ed25519, id_ecdsa, id_rsa...).

.PARAMETER NoAddKeys
    Only enable and start the service; don't run ssh-add.

.PARAMETER WhatIf
    Shows what would change (startup type, starting the service, adding keys) without doing it.

.PARAMETER Confirm
    Asks for confirmation before each change.

.EXAMPLE
    PS> Enable-SshAgent

    Run once from an elevated PowerShell: enables and starts the service, then adds your
    default keys. ssh-add asks for each key's passphrase.

.EXAMPLE
    PS> Enable-SshAgent -IdentityFile ~\.ssh\work_ed25519

    Starts the agent if needed and adds one specific key.

.EXAMPLE
    PS> Enable-SshAgent -NoAddKeys

    Only makes sure the service is enabled and running.

.INPUTS
    None. You can't pipe objects to Enable-SshAgent.

.OUTPUTS
    None. ssh-add's messages are written to the host.

.NOTES
    Windows only. Keys added to the agent stay loaded across reboots until you remove them
    with ssh-add -d (one key) or ssh-add -D (all keys).

.LINK
    Get-SshKey

.LINK
    New-SshKey

.LINK
    about_SshTools
#>
function Enable-SshAgent {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Alias('i')]
        [string[]]$IdentityFile,

        [switch]$NoAddKeys
    )

    if (-not (Test-IsWindowsPlatform)) {
        throw 'Enable-SshAgent manages the Windows ssh-agent service. On Linux or macOS run: eval "$(ssh-agent -s)"; ssh-add'
    }

    $service = Get-Service -Name ssh-agent -ErrorAction SilentlyContinue
    if (-not $service) {
        throw 'The ssh-agent service was not found. Install the OpenSSH client (Settings > System > Optional features > OpenSSH Client).'
    }

    $ssh = Get-Command ssh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ssh -and $ssh.Source -notlike "$env:SystemRoot\System32\OpenSSH\*") {
        Write-Warning "ssh on your PATH is $($ssh.Source), not Windows OpenSSH. It won't use keys loaded into the Windows ssh-agent."
    }

    if ($service.StartType -ne 'Automatic') {
        if (-not (Test-IsAdministrator)) {
            throw "The ssh-agent service is set to $($service.StartType). Run Enable-SshAgent once from an elevated PowerShell (Run as administrator) to turn it on."
        }
        if ($PSCmdlet.ShouldProcess('ssh-agent service', 'Set startup type to Automatic')) {
            Set-Service -Name ssh-agent -StartupType Automatic
        }
    }

    if ($service.Status -ne 'Running') {
        if ($PSCmdlet.ShouldProcess('ssh-agent service', 'Start')) {
            try {
                Start-Service -Name ssh-agent -ErrorAction Stop
            }
            catch {
                throw "Couldn't start ssh-agent: $($_.Exception.Message) Try again from an elevated PowerShell."
            }
        }
    }

    if ($NoAddKeys) { return }

    Assert-SshCommand ssh-add
    $ErrorActionPreference = 'Continue'   # judge ssh-add by exit code; don't let its stderr throw in 5.1
    if ($IdentityFile) {
        foreach ($file in $IdentityFile) {
            $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($file)
            if ($PSCmdlet.ShouldProcess($resolved, 'Add key to ssh-agent')) {
                & ssh-add $resolved
                if ($LASTEXITCODE -ne 0) { Write-Warning "ssh-add couldn't add $resolved." }
            }
        }
    }
    elseif ($PSCmdlet.ShouldProcess('default keys', 'Add to ssh-agent')) {
        & ssh-add
        if ($LASTEXITCODE -ne 0) { Write-Warning 'ssh-add found no keys to add, or failed to add them.' }
    }
}
