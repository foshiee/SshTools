function New-SshAuthorizedKeysCommand {
    # Builds the remote command that adds or removes a public key in authorized_keys.
    #
    # Linux/Unix: a POSIX sh one-liner. It deliberately contains no double quotes, because
    # Windows PowerShell 5.1 doesn't escape embedded double quotes when calling ssh.exe.
    #
    # Windows: a PowerShell script sent with -EncodedCommand, which survives both cmd and
    # PowerShell as the remote default shell. Administrators' keys go in
    # %ProgramData%\ssh\administrators_authorized_keys, which Windows OpenSSH requires to be
    # writable only by Administrators and SYSTEM.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only builds and returns a command string; it changes nothing. Callers handle ShouldProcess.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Add', 'Remove')]
        [string]$Action,

        [Parameter(Mandatory)]
        [string]$Key,

        [switch]$Windows,

        [switch]$Administrator
    )

    if ($Windows -or $Administrator) {
        $common = @'
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$key = '__KEY__'
if (__ADMIN__) {
    $file = Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'
} else {
    $dir = Join-Path $env:USERPROFILE '.ssh'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $file = Join-Path $dir 'authorized_keys'
}

'@
        $add = @'
$lines = @()
if (Test-Path -LiteralPath $file) { $lines = @(Get-Content -LiteralPath $file) }
if ($lines -ccontains $key) {
    'Key already present.'
} else {
    $prefix = ''
    if (Test-Path -LiteralPath $file) {
        $raw = [IO.File]::ReadAllText($file)
        if ($raw.Length -gt 0 -and -not $raw.EndsWith("`n")) { $prefix = "`r`n" }
    }
    [IO.File]::AppendAllText($file, $prefix + $key + "`r`n")
    'Key added.'
}
if (__ADMIN__) {
    icacls.exe $file /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls couldn't set permissions on $file" }
}
'@
        $remove = @'
if (-not (Test-Path -LiteralPath $file)) { 'Key not present.'; return }
$lines = @(Get-Content -LiteralPath $file)
$keep = @($lines | Where-Object { $_ -cne $key })
if ($keep.Count -eq $lines.Count) {
    'Key not present.'
} else {
    [IO.File]::WriteAllLines($file, [string[]]$keep)
    'Key removed.'
}
'@
        $body = if ($Action -eq 'Add') { $add } else { $remove }
        $adminLiteral = if ($Administrator) { '$true' } else { '$false' }
        $script = ($common + $body).Replace('__KEY__', ($Key -replace "'", "''")).Replace('__ADMIN__', $adminLiteral)
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
        return "powershell -NoProfile -NonInteractive -EncodedCommand $encoded"
    }

    $quotedKey = "'" + ($Key -replace "'", "'\''") + "'"
    $command = if ($Action -eq 'Add') {
        'umask 077; mkdir -p ~/.ssh && touch ~/.ssh/authorized_keys || exit 1; f=~/.ssh/authorized_keys; ' +
        'if grep -qxF __KEY__ $f; then echo ''Key already present.''; ' +
        'else { if [ -s $f ] && [ $(tail -c1 $f | wc -l) -eq 0 ]; then echo; fi; printf ''%s\n'' __KEY__; } >> $f && echo ''Key added.''; fi'
    } else {
        'umask 077; f=~/.ssh/authorized_keys; ' +
        'if [ -f $f ] && grep -qxF __KEY__ $f; then grep -vxF __KEY__ $f > $f.tmp; cat $f.tmp > $f && rm -f $f.tmp && echo ''Key removed.''; ' +
        'else echo ''Key not present.''; fi'
    }
    $command.Replace('__KEY__', $quotedKey)
}
