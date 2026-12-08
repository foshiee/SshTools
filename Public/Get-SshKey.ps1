<#
.SYNOPSIS
    Lists your SSH keys with their type, size, fingerprint and comment.

.DESCRIPTION
    Reads each public key (.pub) file with ssh-keygen. InAgent shows whether the key is loaded
    in ssh-agent (blank if no agent is running). Use Format-List * to see every property,
    including the fingerprint and file paths.

.PARAMETER Path
    Folders or .pub files to read. Defaults to ~\.ssh.

.EXAMPLE
    PS> Get-SshKey

    Name        Type    Comment         InAgent
    ----        ----    -------         -------
    id_ed25519  ED25519 alex@LAPTOP        True
    id_rsa      RSA     alex@LAPTOP       False

.EXAMPLE
    PS> Get-SshKey | Format-List *

    Shows every property, including Bits, Fingerprint, PublicKeyPath and PrivateKeyPath.

.EXAMPLE
    PS> Get-SshKey | Where-Object Type -eq RSA | Where-Object Bits -lt 3072

    Finds RSA keys that are smaller than currently recommended.

.INPUTS
    System.String. Folder or file paths can be piped in.

.OUTPUTS
    PSCustomObject with Name, Type, Bits, Comment, InAgent, Fingerprint (SHA256),
    PublicKeyPath and PrivateKeyPath (blank if there's no matching private key file).

.NOTES
    Only .pub files are read; private keys are never opened. Files that aren't valid public
    keys are skipped (use -Verbose to see which).

.LINK
    New-SshKey

.LINK
    Repair-SshKeyPermission

.LINK
    about_SshTools
#>
function Get-SshKey {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline)]
        [string[]]$Path = (Get-SshDirectory)
    )

    begin {
        Assert-SshCommand ssh-keygen
        $ErrorActionPreference = 'Continue'

        # Fingerprints loaded in ssh-agent: exit code 1 = agent running with no keys, 2 = no agent.
        $agentFingerprints = $null
        if (Get-Command ssh-add -CommandType Application -ErrorAction SilentlyContinue) {
            $agentOutput = & ssh-add -l 2>$null
            if ($LASTEXITCODE -eq 0) {
                $agentFingerprints = @($agentOutput | ForEach-Object { ("$_" -split '\s+')[1] })
            }
            elseif ($LASTEXITCODE -eq 1) {
                $agentFingerprints = @()
            }
        }
    }

    process {
        foreach ($item in $Path) {
            $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($item)
            if (Test-Path -LiteralPath $resolved -PathType Container) {
                $files = @(Get-ChildItem -LiteralPath $resolved -Filter *.pub -File)
            }
            elseif (Test-Path -LiteralPath $resolved -PathType Leaf) {
                $files = @(Get-Item -LiteralPath $resolved)
            }
            else {
                Write-Error "Not found: $resolved"
                continue
            }

            foreach ($file in $files) {
                $line = & ssh-keygen -l -f $file.FullName 2>$null | Select-Object -First 1
                if (-not ("$line" -match '^(\d+)\s+(\S+)\s+(.*)\s+\(([^)]+)\)$')) {
                    Write-Verbose "Skipping $($file.FullName): not a public key."
                    continue
                }

                $fingerprint = $Matches[2]
                $privatePath = $file.FullName.Substring(0, $file.FullName.Length - 4)

                [pscustomobject]@{
                    Name           = $file.BaseName
                    Type           = $Matches[4]
                    Bits           = [int]$Matches[1]
                    Comment        = $Matches[3]
                    InAgent        = if ($null -eq $agentFingerprints) { $null } else { $agentFingerprints -contains $fingerprint }
                    Fingerprint    = $fingerprint
                    PublicKeyPath  = $file.FullName
                    PrivateKeyPath = if (Test-Path -LiteralPath $privatePath) { $privatePath } else { $null }
                } | Add-DefaultDisplaySet -Property Name, Type, Comment, InAgent
            }
        }
    }
}
