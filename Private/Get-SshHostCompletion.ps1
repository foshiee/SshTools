function Get-SshHostCompletion {
    # Tab-completion results for a host argument. Keeps a "user@" prefix if one was typed.
    [CmdletBinding()]
    param(
        [string]$WordToComplete
    )

    $word = $WordToComplete -replace '^[''"]|[''"]$', ''
    $prefix = ''
    if ($word -match '^(.*@)(.*)$') {
        $prefix = $Matches[1]
        $word = $Matches[2]
    }

    Get-SshKnownHostName |
        Where-Object { $_ -like "$word*" } |
        ForEach-Object {
            $text = "$prefix$_"
            [System.Management.Automation.CompletionResult]::new($text, $text, 'ParameterValue', $text)
        }
}
