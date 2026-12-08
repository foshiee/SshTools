function Get-SshDirectory {
    # The current user's .ssh folder.
    [CmdletBinding()]
    [OutputType([string])]
    param()

    Join-Path $HOME '.ssh'
}
