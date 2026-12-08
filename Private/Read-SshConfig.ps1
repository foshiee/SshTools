function Read-SshConfig {
    # Parses an ssh config file into Host blocks, keeping line numbers so blocks can be edited.
    # Match blocks are skipped; Include directives aren't followed.
    [CmdletBinding()]
    param(
        [string]$Path = (Join-Path (Get-SshDirectory) 'config')
    )

    $lines = @()
    if (Test-Path -LiteralPath $Path) { $lines = @(Get-Content -LiteralPath $Path) }

    $blocks = [System.Collections.Generic.List[object]]::new()
    $current = $null

    for ($i = 0; $i -lt $lines.Count; $i++) {
        $text = "$($lines[$i])".Trim()
        if (-not $text -or $text.StartsWith('#')) { continue }
        if ($text -notmatch '^(\S+?)(?:\s*=\s*|\s+)(.*)$') { continue }

        $keyword = $Matches[1]
        $value = $Matches[2].Trim()

        if ($keyword -eq 'Host') {
            $current = [pscustomobject]@{
                Patterns  = @($value -split '\s+' | ForEach-Object { $_.Trim('"') } | Where-Object { $_ })
                StartLine = $i
                EndLine   = $i
                Options   = [System.Collections.Specialized.OrderedDictionary]::new([StringComparer]::OrdinalIgnoreCase)
            }
            $blocks.Add($current)
        }
        elseif ($keyword -eq 'Match') {
            $current = $null
        }
        elseif ($current) {
            $current.EndLine = $i
            # ssh uses the first value it sees for each option.
            if (-not $current.Options.Contains($keyword)) { $current.Options[$keyword] = $value.Trim('"') }
        }
    }

    [pscustomobject]@{
        Path   = $Path
        Lines  = $lines
        Blocks = $blocks.ToArray()
    }
}
