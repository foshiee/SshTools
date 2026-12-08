<#
.SYNOPSIS
    Fixes "UNPROTECTED PRIVATE KEY FILE" and "Bad permissions" errors.

.DESCRIPTION
    OpenSSH refuses to use a private key (or ~/.ssh/config) that other users can read.
    On Windows this removes inherited permissions and grants access only to you and SYSTEM,
    and makes you the owner if someone else is. On Linux/macOS it runs chmod 600.

    With no -Path, it fixes every private key in ~\.ssh plus config and authorized_keys.

.PARAMETER Path
    Files to fix. Accepts pipeline input, including the output of Get-SshKey (its
    PrivateKeyPath property) and of Get-ChildItem.

.PARAMETER WhatIf
    Lists the files that would be changed without changing them.

.PARAMETER Confirm
    Asks for confirmation before changing each file.

.EXAMPLE
    PS> Repair-SshKeyPermission

    Fixes every private key in ~\.ssh, plus config and authorized_keys.

.EXAMPLE
    PS> Repair-SshKeyPermission ~\Downloads\server.pem

    Fixes a key file downloaded from a cloud provider, so ssh -i will accept it.

.EXAMPLE
    PS> Get-SshKey | Repair-SshKeyPermission

    Fixes the private key of every key pair Get-SshKey finds.

.INPUTS
    System.String. Paths, or objects with a FullName or PrivateKeyPath property.

.OUTPUTS
    PSCustomObject with Path and Status ("Fixed", or "Failed (exit code N)").

.NOTES
    On Windows this uses icacls.exe. If someone else owns the file, taking ownership may need an
    elevated PowerShell; you'll get a warning if it fails. Private keys are recognised by their
    "-----BEGIN ... PRIVATE KEY-----" first line.

.LINK
    Get-SshKey

.LINK
    about_SshTools
#>
function Repair-SshKeyPermission {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'PrivateKeyPath')]
        [string[]]$Path
    )

    begin {
        $onWindows = Test-IsWindowsPlatform
        if ($onWindows) {
            $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $userSid = $identity.User.Value
            $userName = $identity.Name
        }
        $files = [System.Collections.Generic.List[string]]::new()
        $pathGiven = $false
    }

    process {
        foreach ($item in $Path) {
            if (-not $item) { continue }
            $pathGiven = $true
            $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($item)
            if (Test-Path -LiteralPath $resolved -PathType Leaf) {
                $files.Add($resolved)
            }
            else {
                Write-Error "File not found: $resolved"
            }
        }
    }

    end {
        if (-not $pathGiven) {
            $sshDir = Get-SshDirectory
            if (Test-Path -LiteralPath $sshDir) {
                Get-ChildItem -LiteralPath $sshDir -File |
                    Where-Object {
                        $_.Name -in 'config', 'authorized_keys' -or
                        ("$(Get-Content -LiteralPath $_.FullName -TotalCount 1 -ErrorAction SilentlyContinue)" -match '^-----BEGIN .*PRIVATE KEY-----')
                    } |
                    ForEach-Object { $files.Add($_.FullName) }
            }
            if ($files.Count -eq 0) {
                Write-Warning "No private keys found in $sshDir."
                return
            }
        }

        foreach ($file in $files) {
            if (-not $PSCmdlet.ShouldProcess($file, 'Restrict access to the current user')) { continue }

            if ($onWindows) {
                $owner = (Get-Acl -LiteralPath $file).Owner
                if ($owner -ne $userName) {
                    icacls.exe $file /setowner "*$userSid" | Out-Null
                    if ($LASTEXITCODE -ne 0) {
                        Write-Warning "Couldn't make you the owner of $file (owner: $owner). Run this again from an elevated PowerShell to fix ownership."
                    }
                }
                # Drop explicit entries, then inherited ones, then grant only you and SYSTEM.
                icacls.exe $file /reset | Out-Null
                icacls.exe $file /inheritance:r /grant:r "*${userSid}:F" /grant:r '*S-1-5-18:F' | Out-Null
            }
            else {
                chmod 600 $file
            }

            [pscustomobject]@{
                Path   = $file
                Status = if ($LASTEXITCODE -eq 0) { 'Fixed' } else { "Failed (exit code $LASTEXITCODE)" }
            }
        }
    }
}
