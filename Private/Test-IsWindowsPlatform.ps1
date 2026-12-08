function Test-IsWindowsPlatform {
    # True on Windows PowerShell 5.1 and on PowerShell 7 running on Windows.
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    ($PSVersionTable.PSEdition -eq 'Desktop') -or [bool]$IsWindows
}
