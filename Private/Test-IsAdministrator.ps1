function Test-IsAdministrator {
    # True when the current PowerShell session is elevated (Windows only).
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    if (-not (Test-IsWindowsPlatform)) { return $false }
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
