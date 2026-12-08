function Assert-SshCommand {
    # Throws a helpful error if an OpenSSH executable (ssh, ssh-keygen, ssh-add) isn't installed.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not (Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)) {
        throw "$Name was not found. Install the OpenSSH client (Settings > System > Optional features > OpenSSH Client)."
    }
}
