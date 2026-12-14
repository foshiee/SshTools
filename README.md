# SshTools

[![CI](https://github.com/foshiee/SshTools/actions/workflows/ci.yml/badge.svg)](https://github.com/foshiee/SshTools/actions/workflows/ci.yml)
[![PowerShell Gallery](https://img.shields.io/powershellgallery/v/SshTools?label=PSGallery)](https://www.powershellgallery.com/packages/SshTools)
[![Downloads](https://img.shields.io/powershellgallery/dt/SshTools)](https://www.powershellgallery.com/packages/SshTools)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![PowerShell 5.1 | 7+](https://img.shields.io/badge/PowerShell-5.1%20%7C%207%2B-5391FE)

PowerShell commands for the everyday SSH jobs that Windows' built-in OpenSSH client leaves to you: copying keys to servers (`ssh-copy-id`), testing key login, creating and listing keys, fixing key file permissions, turning on `ssh-agent`, clearing stale host keys, and managing `~/.ssh/config`. All of it with tab completion for your host names.

```powershell
New-SshKey -CopyTo admin@10.0.0.5       # make a key and install it on a server
Add-SshHostConfig web1 10.0.0.5 -User admin
Test-SshConnection web1                  # Key login works.
ssh web1
```

## Contents

- [Requirements](#requirements)
- [Testing status](#testing-status)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Commands](#commands)
- [Common tasks](#common-tasks)
- [Tab completion](#tab-completion)
- [Windows servers](#windows-servers)
- [Troubleshooting](#troubleshooting)
- [How it works](#how-it-works)
- [Module layout](#module-layout)
- [Contributing](#contributing)
- [Changelog](#changelog)
- [License](#license)

## Requirements

- **PowerShell:** Windows PowerShell 5.1 or PowerShell 7+.
- **OpenSSH client:** `ssh.exe`, `ssh-keygen.exe` and `ssh-add.exe`. It's installed by default on current Windows 10 and 11. If it's missing, add **OpenSSH Client** under *Settings > System > Optional features*, or run this from an elevated PowerShell:

  ```powershell
  Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
  ```

- **Remote hosts:** Linux, macOS, BSD or another Unix-like system by default. Windows hosts running OpenSSH Server are supported with `-Windows` / `-Administrator` (see [Windows servers](#windows-servers)).

Most commands also work in PowerShell 7 on Linux and macOS. `Enable-SshAgent` is Windows-only.

## Testing status

Everything has been tested on Windows 11 in PowerShell 5.1 and 7, and against Linux servers. The automated tests in `tests\` run on every push. A few paths need a setup that hasn't been available yet, so they're untested against real machines:

- **Windows servers:** `Copy-SshId` / `Remove-SshId` with `-Windows` or `-Administrator`. The remote script has been run locally, but not over SSH to a real Windows server.
- **`Enable-SshAgent` from an elevated session:** the path that changes the service's startup type.

If you use one of these, please [open an issue](https://github.com/foshiee/SshTools/issues) to say whether it worked.

## Installation

### From the PowerShell Gallery (recommended)

SshTools is published on the [PowerShell Gallery](https://www.powershellgallery.com/packages/SshTools). In PowerShell 7.4 or later:

```powershell
Install-PSResource SshTools -Repository PSGallery
```

Naming the repository matters: recent versions of PSResourceGet also search the Microsoft Artifact Registry first, which doesn't have SshTools and prints a harmless `Not Found` error.

In Windows PowerShell 5.1 or older PowerShell 7 versions:

```powershell
Install-Module SshTools -Scope CurrentUser
```

If it asks about an untrusted repository, answer **Y** (that's the Gallery's default setting). To update later, run `Update-PSResource SshTools -Repository PSGallery` or `Update-Module SshTools`.

### From GitHub

Use this to get the latest changes before they're released. The module needs to end up in a folder named `SshTools` inside one of your PowerShell module folders. The first entry in `$env:PSModulePath` is your own one (for example `Documents\PowerShell\Modules` for PowerShell 7, or `Documents\WindowsPowerShell\Modules` for 5.1, under OneDrive if it backs up Documents).

#### With git

```powershell
$modules = ($env:PSModulePath -split [IO.Path]::PathSeparator)[0]
git clone https://github.com/foshiee/SshTools.git (Join-Path $modules 'SshTools')
```

To update later, run `git pull` in that folder.

#### Without git

1. Download the ZIP from the green **Code** button on GitHub.
2. Unblock it before extracting, so Windows doesn't refuse to run the scripts:

   ```powershell
   Unblock-File .\SshTools-main.zip
   ```

3. Extract it and move the folder into your module folder as `SshTools`:

   ```powershell
   $modules = ($env:PSModulePath -split [IO.Path]::PathSeparator)[0]
   Expand-Archive .\SshTools-main.zip -DestinationPath $env:TEMP -Force
   Move-Item "$env:TEMP\SshTools-main" (Join-Path $modules 'SshTools')
   ```

### Loading it

The commands load automatically the first time you use one. To load the module by hand, or to pick up changes after updating it:

```powershell
Import-Module SshTools -Force
```

If PowerShell says running scripts is disabled, allow local and signed scripts for your account (once):

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

## Quick start

**Set up a new machine and a server in four steps:**

```powershell
# 1. Create a key (asks for a passphrase)
New-SshKey

# 2. Let Windows remember the passphrase (run this one from an elevated PowerShell, once)
Enable-SshAgent

# 3. Install the key on a server (asks for the server password one last time)
Copy-SshId admin@192.168.1.50

# 4. Check it worked
Test-SshConnection admin@192.168.1.50
```

Run `Get-Help <command> -Full` for any command's full help, or `Get-Help about_SshTools` for an overview.

## Commands

| Command | Does |
|---|---|
| [`Copy-SshId`](#copy-sshid) (alias `ssh-copy-id`) | Installs your public key on a remote host |
| [`Remove-SshId`](#remove-sshid) | Removes your public key from a remote host |
| [`Test-SshConnection`](#test-sshconnection) | Checks the port is reachable and key login works |
| [`New-SshKey`](#new-sshkey) | Creates a key pair |
| [`Get-SshKey`](#get-sshkey) | Lists your keys |
| [`Repair-SshKeyPermission`](#repair-sshkeypermission) | Fixes "UNPROTECTED PRIVATE KEY FILE" errors |
| [`Enable-SshAgent`](#enable-sshagent) | Turns on the Windows ssh-agent and loads your keys |
| [`Remove-SshKnownHost`](#remove-sshknownhost) | Removes a host's saved key after it's rebuilt |
| [`Get-SshHostConfig`](#get-sshhostconfig) | Lists Host entries in `~/.ssh/config` |
| [`Add-SshHostConfig`](#add-sshhostconfig) | Adds or replaces a Host entry in `~/.ssh/config` |

Commands that change something support `-WhatIf` (show what would happen) and `-Confirm` (ask first).

Wherever a command takes a **target**, you can give a host name, an IP address, `user@host`, or a Host alias from `~/.ssh/config`. Aliases are resolved the same way `ssh` does it, including their `HostName`, `Port` and `User`.

---

### Copy-SshId

Installs your public key in the remote host's `authorized_keys`, so you can log in without a password. The PowerShell equivalent of `ssh-copy-id`.

```powershell
Copy-SshId [-Target] <string> [-IdentityFile <string>] [-Port <int>] [-Windows] [-Administrator] [-WhatIf] [-Confirm]
```

| Parameter | Description |
|---|---|
| `-Target` | Host, IP, `user@host` or config alias. Required. |
| `-IdentityFile` (`-i`) | Public key to copy. Default: the first of `id_ed25519.pub`, `id_ecdsa.pub`, `id_rsa.pub` in `~\.ssh`. A private key path works too, if its `.pub` file is next to it. |
| `-Port` (`-p`) | SSH port. Default: from `~/.ssh/config`, else 22. |
| `-Windows` | The host runs Windows OpenSSH Server. |
| `-Administrator` | The remote account is a Windows administrator. Implies `-Windows`. |

- **Remote setup:** creates the remote `~/.ssh` folder and `authorized_keys` if needed, with private permissions.
- **Safe to repeat:** if the key is already installed, it says so and doesn't add a second copy.
- **Accepted key types:** RSA, Ed25519, ECDSA and FIDO security keys (`sk-`).

```powershell
Copy-SshId 192.168.1.50
ssh-copy-id -i ~\.ssh\id_rsa.pub user@192.168.1.50 -p 2222
Copy-SshId admin@winserver01 -Administrator
```

### Remove-SshId

The opposite of `Copy-SshId`: removes the line matching your public key from the remote `authorized_keys`, leaving other keys alone.

```powershell
Remove-SshId [-Target] <string> [-IdentityFile <string>] [-Port <int>] [-Windows] [-Administrator] [-WhatIf] [-Confirm]
```

Parameters are the same as `Copy-SshId`. It asks for confirmation by default, because if it's the only key you use for that host, you'll need a password or another key to log in afterwards. Use `-Confirm:$false` to skip the prompt.

```powershell
Remove-SshId user@192.168.1.50
Remove-SshId oldserver -IdentityFile ~\.ssh\id_rsa.pub -Confirm:$false
```

### Test-SshConnection

Checks whether you can log in with a key, without ever prompting for a password. Safe to use in scripts.

```powershell
Test-SshConnection [-Target] <string[]> [-Port <int>] [-IdentityFile <string>] [-TimeoutSeconds <int>]
```

| Parameter | Description |
|---|---|
| `-Target` | One or more hosts. Accepts pipeline input. |
| `-Port` (`-p`) | SSH port. Default: from `~/.ssh/config`, else 22. |
| `-IdentityFile` (`-i`) | Test one specific private key only. |
| `-TimeoutSeconds` | How long to wait for the port and for ssh. Default 5. |

It tests in two steps: a TCP connection to the SSH port, then `exit 0` over ssh in batch mode. The port check is skipped when the host is reached through `ProxyJump` or `ProxyCommand`.

```powershell
PS> 'web1', 'web2', 'db1' | Test-SshConnection

Target PortOpen KeyAuth Message
------ -------- ------- -------
web1       True    True Key login works.
web2       True   False The server didn't accept your key. Install it with: Copy-SshId web2
db1       False   False Can't reach db1.internal on port 22.
```

Output properties: `Target`, `HostName`, `Port`, `User`, `PortOpen`, `KeyAuth`, `Message`. Use `Format-List *` to see them all.

| Message | Meaning |
|---|---|
| Key login works. | All good. |
| Can't reach *host* on port *N*. | Host down, wrong address or port, or a firewall in the way. |
| The server didn't accept your key. | The key isn't installed on that account. Run `Copy-SshId`. |
| Host key is new or has changed. | You've never connected before (connect once with `ssh` to accept the key), or the host was rebuilt (run `Remove-SshKnownHost`). |
| Anything else | The last error line from ssh. |

### New-SshKey

Creates a key pair with sensible defaults. Never overwrites an existing key.

```powershell
New-SshKey [-Type <ed25519|rsa|ecdsa>] [-Bits <int>] [-Name <string>] [-Comment <string>] [-NoPassphrase] [-CopyTo <string>] [-AddToAgent] [-WhatIf] [-Confirm]
```

| Parameter | Description |
|---|---|
| `-Type` | `ed25519` (default), `rsa` or `ecdsa`. |
| `-Bits` | RSA: default 4096, minimum 2048. ECDSA: 256 (default), 384 or 521. Ignored for Ed25519. |
| `-Name` | File name in `~\.ssh`, or a full path. Default `id_<type>`. |
| `-Comment` | Label stored in the public key. Default `user@computer`. |
| `-NoPassphrase` | Don't protect the key with a passphrase. Otherwise ssh-keygen asks for one. |
| `-CopyTo` | Install the new key on this host straight away. |
| `-AddToAgent` | Load the new key into ssh-agent. |

Returns the new key, in the same form as `Get-SshKey`.

```powershell
New-SshKey
New-SshKey -Type rsa -Name work_rsa -CopyTo admin@10.0.0.5
New-SshKey -Name deploy_ed25519 -NoPassphrase -Comment 'ci deploy key'
```

Use Ed25519 unless something you connect to doesn't support it. Older network devices and some legacy systems need RSA.

### Get-SshKey

Lists your SSH keys.

```powershell
Get-SshKey [[-Path] <string[]>]
```

`-Path` is a folder or `.pub` files to read (default `~\.ssh`). It accepts pipeline input.

```powershell
PS> Get-SshKey

Name        Type    Comment         InAgent
----        ----    -------         -------
id_ed25519  ED25519 alex@LAPTOP        True
id_rsa      RSA     alex@LAPTOP       False
```

Output properties: `Name`, `Type`, `Bits`, `Comment`, `InAgent`, `Fingerprint`, `PublicKeyPath`, `PrivateKeyPath`. `InAgent` is blank when no agent is running. Only `.pub` files are read; private keys are never opened.

```powershell
Get-SshKey | Format-List *
Get-SshKey | Where-Object Type -eq RSA | Where-Object Bits -lt 3072   # find weak RSA keys
```

### Repair-SshKeyPermission

Fixes this error, which OpenSSH gives when other users can read your private key:

```
WARNING: UNPROTECTED PRIVATE KEY FILE!
Permissions for 'C:\Users\you\.ssh\id_ed25519' are too open.
```

It also fixes `Bad permissions` errors for `~/.ssh/config`.

```powershell
Repair-SshKeyPermission [[-Path] <string[]>] [-WhatIf] [-Confirm]
```

- **No `-Path`:** fixes every private key in `~\.ssh`, plus `config` and `authorized_keys`.
- **Pipeline input:** accepts paths, `Get-ChildItem` output and `Get-SshKey` output.
- **On Windows:** removes inherited and other permissions, grants access only to you and SYSTEM, and makes you the owner if someone else is. Taking ownership may need an elevated PowerShell.
- **On Linux and macOS:** runs `chmod 600`.

```powershell
Repair-SshKeyPermission
Repair-SshKeyPermission ~\Downloads\server.pem
Get-SshKey | Repair-SshKeyPermission
```

Output: one object per file, with `Path` and `Status`.

### Enable-SshAgent

Turns on the Windows `ssh-agent` service and loads your keys, so you type each key's passphrase once rather than on every connection.

```powershell
Enable-SshAgent [-IdentityFile <string[]>] [-NoAddKeys] [-WhatIf] [-Confirm]
```

| Parameter | Description |
|---|---|
| `-IdentityFile` (`-i`) | Private keys to add. Default: your standard keys (`id_ed25519`, `id_ecdsa`, `id_rsa` and so on). |
| `-NoAddKeys` | Only enable and start the service. |

- **First run:** the service is disabled by default on Windows. The first run must be from an **elevated PowerShell** (Run as administrator) to set it to start automatically. After that, you can run it normally.
- **Stays loaded:** keys stay in the agent across reboots until you remove them with `ssh-add -d <key>` (one key) or `ssh-add -D` (all keys).
- **Other ssh builds:** the Windows agent only works with Windows OpenSSH (`C:\Windows\System32\OpenSSH`). If another `ssh.exe` comes first on your PATH, for example Git for Windows', you'll get a warning, because it uses its own agent.

```powershell
Enable-SshAgent
Enable-SshAgent -IdentityFile ~\.ssh\work_ed25519
```

### Remove-SshKnownHost

Removes a host's saved key from `~/.ssh/known_hosts`. Use it when a server you know was reinstalled or rebuilt and ssh refuses to connect with:

```
WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!
```

```powershell
Remove-SshKnownHost [-Target] <string[]> [-Port <int>] [-WhatIf] [-Confirm]
```

- **Aliases and ports:** config aliases are resolved to the real host name and port. Hosts on ports other than 22 are stored as `[host]:port`, which this handles.
- **Backup:** the previous file is kept as `known_hosts.old`.
- **Output:** one object per host, with `Target`, `Entry` and `Removed`.

```powershell
Remove-SshKnownHost 192.168.1.50
Remove-SshKnownHost web1, web2
```

> Only remove a key when you know why it changed. That warning can also mean someone is intercepting your connection.

### Get-SshHostConfig

Lists the Host entries in `~/.ssh/config`.

```powershell
Get-SshHostConfig [[-Name] <string>] [-Path <string>]
```

| Parameter | Description |
|---|---|
| `-Name` | Only hosts matching this name. Wildcards allowed. Default: all. |
| `-Path` | Config file to read. Default `~\.ssh\config`. |

Output properties: `Host`, `HostName`, `User`, `Port`, `IdentityFile`, and `Options`, which holds every setting in the block.

```powershell
Get-SshHostConfig
Get-SshHostConfig web* | Format-List *
(Get-SshHostConfig db1).Options
```

It shows what's written in each block. To see the final settings ssh will actually use for a host, including anything from `Host *`, run `ssh -G <host>`. `Match` blocks are skipped and `Include` files aren't read.

### Add-SshHostConfig

Adds a Host entry, so `ssh web1` works instead of `ssh -p 2222 admin@10.0.0.5`.

```powershell
Add-SshHostConfig [-Name] <string> [-HostName] <string> [-User <string>] [-Port <int>] [-IdentityFile <string>] [-Option <hashtable>] [-Force] [-Path <string>] [-WhatIf] [-Confirm]
```

| Parameter | Description |
|---|---|
| `-Name` | The alias you'll type. Required. |
| `-HostName` | The real host name or IP. Required. |
| `-User` | Remote user name. |
| `-Port` | SSH port. |
| `-IdentityFile` | Key to use for this host. Also sets `IdentitiesOnly yes`, so ssh doesn't try your other keys first. |
| `-Option` | Any other settings, e.g. `@{ ProxyJump = 'bastion'; ForwardAgent = 'yes' }`. |
| `-Force` | Replace an existing entry with the same name. |
| `-Path` | Config file to edit. Default `~\.ssh\config`. |

- **Placement:** ssh uses the first value it finds for each setting, so the entry goes **before** any `Host *` block, otherwise at the end of the file.
- **Kept as-is:** comments and other entries are left alone, and so are the file's line endings. The file is written without a byte-order mark.
- **Shared entries:** an entry that shares a block with other hosts (`Host web1 web2`) can't be replaced with `-Force`. Edit that one by hand.
- **Output:** returns the new entry.

```powershell
Add-SshHostConfig web1 10.0.0.5 -User admin -Port 2222
Add-SshHostConfig db1 db1.internal -User postgres -Option @{ ProxyJump = 'web1' }
Add-SshHostConfig web1 10.0.0.9 -User admin -IdentityFile ~/.ssh/work_ed25519 -Force
```

## Common tasks

**Give a new server your key and a short name:**

```powershell
Add-SshHostConfig web1 10.0.0.5 -User admin
Copy-SshId web1
Test-SshConnection web1
```

**A server was rebuilt and ssh shows "REMOTE HOST IDENTIFICATION HAS CHANGED":**

```powershell
Remove-SshKnownHost web1
ssh web1                      # check and accept the new key
Copy-SshId web1               # the rebuild wiped authorized_keys
```

**Use a key file from a cloud provider (`.pem`):**

```powershell
Repair-SshKeyPermission ~\Downloads\server.pem
Add-SshHostConfig cloud1 203.0.113.10 -User ubuntu -IdentityFile ~/Downloads/server.pem
ssh cloud1
```

**Replace an old RSA key with Ed25519 on several servers:**

```powershell
$servers = 'web1', 'web2', 'db1'
New-SshKey                                         # creates id_ed25519
$servers | ForEach-Object { Copy-SshId $_ -IdentityFile ~\.ssh\id_ed25519.pub }
$servers | Test-SshConnection -IdentityFile ~\.ssh\id_ed25519
$servers | ForEach-Object { Remove-SshId $_ -IdentityFile ~\.ssh\id_rsa.pub -Confirm:$false }
```

**Check which hosts you can reach:**

```powershell
Get-SshHostConfig | Where-Object Host -notmatch '[*?]' | ForEach-Object Host | Test-SshConnection
```

## Tab completion

Pressing Tab completes host names from your `~/.ssh/config` (entries without wildcards) and `~/.ssh/known_hosts`. It works for:

- **These commands:** `Copy-SshId`, `Remove-SshId`, `Test-SshConnection` and `Remove-SshKnownHost` (`-Target`), plus `New-SshKey` (`-CopyTo`).
- **Config commands:** `Get-SshHostConfig` and `Add-SshHostConfig` (`-Name`), using config entries only.
- **Plain `ssh`:** `ssh <Tab>` completes hosts too. After options that take a file or value, like `-i`, `-F` or `-o`, Tab completes files as usual.

If you've typed `user@`, completion keeps it: `ssh admin@we<Tab>` becomes `ssh admin@web1`.

Hashed entries in `known_hosts` (lines starting with `|1|`) can't be read, so those hosts won't appear. Add them to `~/.ssh/config` if you want them completed.

Completion for plain `ssh` is registered when the module loads. Since the module loads on first use, `ssh <Tab>` only completes hosts after you've used one of its commands in that session. To have it from the start, add `Import-Module SshTools` to your profile (`notepad $PROFILE`).

## Windows servers

Windows OpenSSH Server stores keys in different places depending on the account:

| Account | Key file | Use |
|---|---|---|
| Standard user | `C:\Users\<user>\.ssh\authorized_keys` | `-Windows` |
| Member of Administrators | `C:\ProgramData\ssh\administrators_authorized_keys` | `-Administrator` |

For administrators, Windows OpenSSH ignores the user's own `authorized_keys`, and only reads `administrators_authorized_keys` if just Administrators and SYSTEM can access it. `-Administrator` sets those permissions for you.

```powershell
Copy-SshId alice@winserver01 -Windows
Copy-SshId admin@winserver01 -Administrator
Remove-SshId admin@winserver01 -Administrator
```

This should work whether the server's default SSH shell is `cmd` or PowerShell. It hasn't been tested against a real Windows server yet; see [Testing status](#testing-status).

## Troubleshooting

**"ssh was not found" / "ssh-keygen was not found"**
Install the OpenSSH client; see [Requirements](#requirements).

**`Copy-SshId` asks for a password every time, even after copying**
- **Check the key landed:** run `Test-SshConnection <host>` and read its message.
- **Windows administrator account:** use `-Administrator`.
- **Permissions on Linux servers:** sshd ignores `authorized_keys` if the home folder or `~/.ssh` is writable by others. On the server, run `chmod go-w ~ && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys`.

**"UNPROTECTED PRIVATE KEY FILE" or "Bad permissions"**
Run `Repair-SshKeyPermission`.

**"REMOTE HOST IDENTIFICATION HAS CHANGED"**
If you know the host was rebuilt, run `Remove-SshKnownHost <host>`. If you don't know why it changed, find out before connecting.

**`Enable-SshAgent` says the service is Disabled**
Run it once from an elevated PowerShell (right-click PowerShell, then *Run as administrator*).

**ssh still asks for the passphrase after `Enable-SshAgent`**
- **Key not loaded:** check `Get-SshKey` shows `InAgent` as True for your key.
- **Different ssh.exe:** run `(Get-Command ssh).Source`. If it isn't `C:\Windows\System32\OpenSSH\ssh.exe` (for example Git's), that ssh doesn't use the Windows agent.
- **Git:** to make Git use Windows OpenSSH, run `git config --global core.sshCommand C:/Windows/System32/OpenSSH/ssh.exe`.

**`Test-SshConnection` says "Host key is new or has changed" for a new server**
That's expected the first time. Connect once with `ssh <host>`, check the fingerprint and accept it, then test again.

**Tab completion doesn't offer a host**
- **Hashed known_hosts:** hashed entries can't be read. Add the host to `~/.ssh/config`.
- **Plain ssh:** for `ssh <Tab>`, make sure the module has been loaded in this session; see [Tab completion](#tab-completion).

## How it works

- **Talking to servers:** remote changes are made by running one command over your normal `ssh` connection, so they use your usual config, keys, jump hosts and password prompts. Nothing is installed on the server.
- **Linux and Unix servers:** the command is a short POSIX `sh` script. It creates `~/.ssh` with `umask 077` and checks for an exact match with `grep -qxF` before appending. If the file doesn't end in a newline, it adds one first, so keys never get joined together. Removing a key rewrites the file in place, which keeps its owner and permissions.
- **Windows servers:** the command is a PowerShell script sent with `-EncodedCommand`, which gets through `cmd` or PowerShell intact.
- **Key text:** your key is sent as part of that command, not piped through standard input. This avoids Windows PowerShell 5.1 adding a byte-order mark or Windows line endings, which would break `authorized_keys`.
- **Host aliases:** resolved by asking ssh itself (`ssh -G`), so they match exactly what `ssh` would connect to.
- **Key passphrases:** never seen or stored by the module. `ssh-keygen` and `ssh-add` prompt for them directly.

## Module layout

```
SshTools\
├── SshTools.psd1            Manifest: version, compatibility, exported commands
├── SshTools.psm1            Loader: loads Private\ and Public\, registers tab completion
├── README.md                This file
├── CHANGELOG.md             Version history
├── LICENSE                  MIT license
├── PSScriptAnalyzerSettings.psd1   Lint settings
├── tests\                   Pester tests (not included in ZIP downloads)
├── .github\workflows\ci.yml Runs the lint and tests on every push
├── tools\Publish-Gallery.ps1   Publishes a release to the PowerShell Gallery
├── en-US\
│   └── about_SshTools.help.txt   Get-Help about_SshTools
├── Public\                  One exported command per file, named after it
│   ├── Add-SshHostConfig.ps1
│   ├── Copy-SshId.ps1
│   ├── Enable-SshAgent.ps1
│   ├── Get-SshHostConfig.ps1
│   ├── Get-SshKey.ps1
│   ├── New-SshKey.ps1
│   ├── Remove-SshId.ps1
│   ├── Remove-SshKnownHost.ps1
│   ├── Repair-SshKeyPermission.ps1
│   └── Test-SshConnection.ps1
└── Private\                 Internal helpers, not exported
    ├── Add-DefaultDisplaySet.ps1         Chooses which properties show in tables
    ├── Assert-SshCommand.ps1             Checks ssh/ssh-keygen/ssh-add are installed
    ├── Get-SshDirectory.ps1              Path to ~\.ssh
    ├── Get-SshHostCompletion.ps1         Tab-completion results
    ├── Get-SshKnownHostName.ps1          Host names from config and known_hosts
    ├── New-SshAuthorizedKeysCommand.ps1  Builds the remote add/remove command
    ├── Read-SshConfig.ps1                Parses ~/.ssh/config
    ├── Resolve-SshPublicKey.ps1          Finds and validates a public key
    ├── Resolve-SshTarget.ps1             Resolves aliases via ssh -G
    ├── Test-IsAdministrator.ps1          Is this session elevated?
    └── Test-IsWindowsPlatform.ps1        Are we on Windows?
```

**Adding a command:**

1. **Create the file:** add `Public\Verb-Noun.ps1` containing one function with the same name. Use an approved verb (`Get-Verb`) and include comment-based help.
2. **Export it:** add the name to `FunctionsToExport` in `SshTools.psd1`, so PowerShell can find it before the module is loaded.
3. **Reload:** run `Import-Module SshTools -Force` and check it with `Get-Help Verb-Noun -Full`.
4. **Test:** add tests under `tests\`. The help tests check every parameter has a `.PARAMETER` entry.

## Contributing

Issues and pull requests are welcome. Before opening a pull request, run the linter and the tests (they need [Pester](https://pester.dev) 6 and PSScriptAnalyzer, and the OpenSSH client; no server is needed):

```powershell
Install-Module Pester -MinimumVersion 6.0 -Scope CurrentUser -SkipPublisherCheck
Install-Module PSScriptAnalyzer -Scope CurrentUser

Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
Invoke-Pester .\tests
```

GitHub Actions runs both on Windows PowerShell 5.1, PowerShell 7 on Windows, and PowerShell 7 on Linux.

**Releasing (maintainer):** bump `ModuleVersion` in `SshTools.psd1`, add a `CHANGELOG.md` entry, commit and push, wait for CI to pass, then run `./tools/Publish-Gallery.ps1`. It publishes the committed HEAD, leaving out tests and dev files, and asks for the Gallery API key.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
