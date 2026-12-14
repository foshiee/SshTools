# Changelog

All notable changes to SshTools. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Published to the [PowerShell Gallery](https://www.powershellgallery.com/packages/SshTools) (1.1.2 was the first version there).
- `tools\Publish-Gallery.ps1` release script (not part of the package).

### Changed

- README: installing from the Gallery is now the recommended method; added Gallery badges and release steps.

## [1.1.2] - 2026-12-08

### Added

- MIT license.
- Pester tests (`tests\`) and a PSScriptAnalyzer settings file, run by GitHub Actions on Windows PowerShell 5.1, PowerShell 7 on Windows, and PowerShell 7 on Linux.

### Changed

- Manifest: author, license and project links, and gallery tags.
- README: install from GitHub with git or as a ZIP, and a testing-status section.

### Fixed

- `New-SshKey` returned ssh-keygen's messages and randomart as strings along with the key object. They're now shown on screen only, so it returns just the key.
- In Windows PowerShell 5.1 with `$ErrorActionPreference = 'Stop'`, `Copy-SshId`, `Remove-SshId`, `New-SshKey` and `Enable-SshAgent` could throw ssh's raw error text (for example "Connection refused") instead of their own message. They now judge ssh by its exit code.

## [1.1.1] - 2026-12-07

### Fixed

- `Test-SshConnection` could stall after a successful login when run from an interactive console. It now runs ssh with `-n`, so ssh doesn't wait for console input.

## [1.1.0] - 2026-12-07

### Added

- `Remove-SshId`: removes your public key from a remote host.
- `Test-SshConnection`: checks the SSH port and whether key login works, without prompting.
- `New-SshKey`: creates Ed25519, RSA or ECDSA keys, with `-CopyTo` and `-AddToAgent`.
- `Get-SshKey`: lists keys with type, size, fingerprint, comment and agent status.
- `Repair-SshKeyPermission`: fixes "UNPROTECTED PRIVATE KEY FILE" and "Bad permissions" errors.
- `Enable-SshAgent`: enables and starts the Windows ssh-agent service and loads keys.
- `Remove-SshKnownHost`: removes a host's saved key from known_hosts.
- `Get-SshHostConfig` and `Add-SshHostConfig`: read and add Host entries in `~/.ssh/config`.
- Tab completion of host names for the module's commands and for plain `ssh`.
- `Copy-SshId -Windows` and `-Administrator` for Windows OpenSSH servers.
- Full comment-based help, an `about_SshTools` help topic, and a README.

### Changed

- `Copy-SshId` no longer forces port 22, so the port from `~/.ssh/config` is used.
- `Copy-SshId -IdentityFile` accepts a private key path when its `.pub` file is next to it.

### Fixed

- `Copy-SshId` no longer joins the new key onto the last line of an `authorized_keys` file that doesn't end with a newline.

## [1.0.0] - 2026-12-07

### Added

- `Copy-SshId` (alias `ssh-copy-id`): copies a public key to a remote host's `authorized_keys`, creating `~/.ssh` if needed and skipping keys that are already present.
- Automatic key selection (`id_ed25519.pub`, then `id_ecdsa.pub`, then `id_rsa.pub`) and key type validation, including RSA keys.
