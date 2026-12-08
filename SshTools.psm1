# Loads helpers from .\Private and commands from .\Public (one function per file, named
# after it), exports the public ones, and registers tab completion for host names.

$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter *.ps1 -ErrorAction SilentlyContinue)
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter *.ps1 -ErrorAction SilentlyContinue)

foreach ($file in $private + $public) {
    try {
        . $file.FullName
    }
    catch {
        Write-Error "Failed to load $($file.FullName): $_"
    }
}

# Host names from ~/.ssh/config and known_hosts.
$hostCompleter = {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    Get-SshHostCompletion -WordToComplete $wordToComplete
}
Register-ArgumentCompleter -CommandName Copy-SshId, Remove-SshId, Test-SshConnection, Remove-SshKnownHost -ParameterName Target -ScriptBlock $hostCompleter
Register-ArgumentCompleter -CommandName New-SshKey -ParameterName CopyTo -ScriptBlock $hostCompleter

# Host aliases from ~/.ssh/config only.
Register-ArgumentCompleter -CommandName Get-SshHostConfig, Add-SshHostConfig -ParameterName Name -ScriptBlock {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    @((Read-SshConfig).Blocks | ForEach-Object { $_.Patterns }) |
        Where-Object { $_ -notmatch '[*?!]' -and $_ -like "$wordToComplete*" } |
        Sort-Object -Unique |
        ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
}

# Plain "ssh <Tab>" too. Options that take a file or value fall back to normal completion.
Register-ArgumentCompleter -Native -CommandName ssh -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    if ($wordToComplete -like '-*') { return }
    $wordStart = $cursorPosition - $wordToComplete.Length
    $previous = @($commandAst.CommandElements | Where-Object { $_.Extent.EndOffset -lt $wordStart }) | Select-Object -Last 1
    if ($previous -and "$previous" -cmatch '^-[bcDEeFIiLlmOoQRSWw]$') { return }
    Get-SshHostCompletion -WordToComplete $wordToComplete
}

Export-ModuleMember -Function $public.BaseName -Alias *
