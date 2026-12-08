function Resolve-SshPublicKey {
    # Finds and validates a public key file. Returns its path, the key text and the key type.
    # With no file given, uses the first of id_ed25519.pub, id_ecdsa.pub, id_rsa.pub in ~/.ssh.
    # A private key path is accepted if the matching .pub file sits next to it.
    [CmdletBinding()]
    param(
        [string]$IdentityFile
    )

    if (-not $IdentityFile) {
        $sshDir = Get-SshDirectory
        $IdentityFile = 'id_ed25519.pub', 'id_ecdsa.pub', 'id_rsa.pub' |
            ForEach-Object { Join-Path $sshDir $_ } |
            Where-Object { Test-Path -LiteralPath $_ } |
            Select-Object -First 1
        if (-not $IdentityFile) {
            throw "No public key found in $sshDir (looked for id_ed25519.pub, id_ecdsa.pub, id_rsa.pub). Create one with: New-SshKey"
        }
    }

    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($IdentityFile)
    if ($path -notlike '*.pub' -and (Test-Path -LiteralPath "$path.pub")) {
        $path = "$path.pub"
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Public key not found: $path (create one with: New-SshKey)"
    }
    if ($path -notlike '*.pub') {
        throw "Refusing to copy '$path' - it doesn't look like a public key (.pub)."
    }

    $key = "$(Get-Content -Raw -LiteralPath $path)".Trim()
    if (-not $key) { throw "Public key file is empty: $path" }
    if ($key -match "[\r\n]") { throw "$path contains more than one line; expected a single public key." }

    # RSA, Ed25519, ECDSA and FIDO security-key (sk-) keys.
    $type = ($key -split '\s+')[0]
    if ($type -notmatch '^(ssh-rsa|ssh-ed25519|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)$') {
        throw "Unrecognized key type '$type' in $path. Expected an OpenSSH-format public key."
    }

    [pscustomobject]@{
        Path = $path
        Key  = $key
        Type = $type
    }
}
